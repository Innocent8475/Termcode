import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../config/app_paths.dart';

/// States of the built-in Ubuntu (proot) container.
enum UbuntuState { missing, installing, ready, failed }

/// One-time setup + launcher for the Ubuntu rootfs that the terminal uses.
///
/// proot + loader (+ libtalloc, libandroid-shmem) ship inside the APK as
/// jniLibs (extracted by the system, executable). The Ubuntu rootfs is
/// downloaded on first use (~26 MB) and unpacked into the app's internal
/// storage (/data/data/…): unlike the shared external app folder it is
/// case-sensitive and — thanks to the API 28 target — executable, so the
/// container actually runs. Only this app can see those files; the Ubuntu
/// home is exposed in the file browser through [home].
class UbuntuService extends ChangeNotifier {
  UbuntuState state = UbuntuState.missing;
  String progress = '';
  double? progressValue;
  String? error;

  /// Architecture of the device (arm64 / arm / x86_64); set from the
  /// platform channel at boot, defaults to arm64.
  String abi = 'arm64';

  static const _ubuntuVersion = '22.04';
  static const _ubuntuBuild = '22.04-base';

  String get _root => '${AppPaths.root}/ubuntu';
  String get rootfs => '$_root/rootfs';

  /// The container's home (/root). Shown in the file browser under
  /// "Open from → Ubuntu" — app-private, so only TermCode can browse it.
  String get home => '$rootfs/root';

  String get tools => '$_root/tools';
  String get marker => '$_root/.ready';

  /// Remote rootfs (per abi). Users can override via prefs 'ubuntuMirror'.
  String get _rootfsUrl => 'https://cdimage.ubuntu.com/ubuntu-base/releases/'
      '$_ubuntuVersion/release/ubuntu-base-$_ubuntuBuild-$abiUrl.tar.gz';

  String get abiUrl => switch (abi) {
        'arm64' => 'arm64',
        'arm' => 'armhf',
        _ => 'amd64',
      };

  bool get ready => File(marker).existsSync();

  static final UbuntuService instance = UbuntuService();

  /// Quick startup check without any IO on the UI thread.
  void init({String? nativeLibraryDir, String? deviceAbi}) {
    if (deviceAbi != null && deviceAbi.isNotEmpty) abi = deviceAbi;
    _nativeDir = nativeLibraryDir;
    if (ready) {
      state = UbuntuState.ready;
      notifyListeners();
    }
  }

  String? _nativeDir;
  String? get nativeDir => _nativeDir;

  // ------------------------------------------------------------- file paths

  /// Everything runs straight out of the APK's native library folder:
  /// Android 10+ forbids executing files from app data, so nothing is copied
  /// out. Renames that jniLibs forces (`lib<name>.so`) are undone with env:
  ///   bin/proot        -> libproot.so          (executed directly)
  ///   libexec/.../loader   -> libproot_loader.so     (PROOT_LOADER)
  ///   libexec/.../loader32 -> libproot_loader32.so   (PROOT_LOADER_32)
  String get _prootBin => '$_nativeDir/libproot.so';
  String get _loader => '$_nativeDir/libproot_loader.so';
  String get _loader32 => '$_nativeDir/libproot_loader32.so';
  String get _downloadFile => '$_root/rootfs.tar.gz';

  /// The bundled proot tools are present (jniLibs packaged + extracted).
  bool get toolsPresent {
    final native = _nativeDir;
    if (native == null) return false;
    return File(_prootBin).existsSync() && File(_loader).existsSync();
  }

  /// Which loader variant exists for this architecture (arm has no 32-bit one).
  String? get _loader32OrNull => File(_loader32).existsSync() ? _loader32 : null;

  // ------------------------------------------------------------- install

  /// Full one-time install: download + extract rootfs. The proot binaries
  /// stay in the APK's native library folder and are never copied out.
  Future<bool> install() async {
    if (state == UbuntuState.installing) return false;
    state = UbuntuState.installing;
    error = null;
    _setProgress('Preparing…');
    try {
      if (!toolsPresent) {
        throw 'proot binaries are missing from this build '
            '(rebuild the APK so jniLibs are packaged).';
      }
      Directory(_root).createSync(recursive: true);

      // download the rootfs (or reuse a previous download)
      final tgz = File(_downloadFile);
      if (!tgz.existsSync() || tgz.lengthSync() < 1024 * 1024) {
        _setProgress('Downloading Ubuntu $_ubuntuVersion…');
        await _download(_rootfsUrl, tgz);
      }

      _setProgress('Extracting Ubuntu…');
      Directory(rootfs).createSync(recursive: true);
      final ok = await _extractTarGz(tgz.path, rootfs);
      if (!ok || !Directory('$rootfs/usr/bin').existsSync()) {
        throw 'The Ubuntu image could not be unpacked.';
      }

      _setProgress('Finishing setup…');
      Directory('${AppPaths.root}/tmp').createSync(recursive: true);
      await _configure();
      await ensureAndroidGroups();

      File(marker).writeAsStringSync(DateTime.now().toIso8601String());
      // keep the tarball around? It is ~26 MB; delete to save space.
      if (tgz.existsSync()) tgz.deleteSync();
      state = UbuntuState.ready;
      _setProgress('Ready');
      notifyListeners();
      return true;
    } catch (e) {
      state = UbuntuState.failed;
      error = e.toString();
      _setProgress('');
      notifyListeners();
      return false;
    }
  }

  void _setProgress(String s) {
    progress = s;
    notifyListeners();
  }

  Future<void> _download(String url, File dest) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 30);
    try {
      final req = await client.getUrl(Uri.parse(url));
      req.headers.set('User-Agent', 'TermCode/1.0');
      final res = await req.close();
      if (res.statusCode != 200) {
        throw 'Download failed (HTTP ${res.statusCode}).';
      }
      final total = res.contentLength > 0 ? res.contentLength : 27660560;
      final sink = dest.openSync(mode: FileMode.write);
      var got = 0;
      try {
        await for (final chunk in res) {
          sink.writeFromSync(chunk);
          got += chunk.length;
          progressValue = got / total;
          progress = 'Downloading Ubuntu… ${(got / 1048576).toStringAsFixed(1)} MB';
          notifyListeners();
        }
      } finally {
        sink.flushSync();
        sink.closeSync();
      }
      progressValue = null;
    } finally {
      client.close();
    }
  }

  /// Native tar first (fast, keeps symlinks + exec bits), Dart fallback.
  Future<bool> _extractTarGz(String tgz, String dest) async {
    for (final shell in const ['/system/bin/sh', '/bin/sh']) {
      try {
        final r = await Process.run(
            shell, ['-c', 'tar -xzf "\$1" -C "\$2"', 'tar', tgz, dest]);
        if (r.exitCode == 0 && Directory('$dest/usr/bin').existsSync()) {
          return true;
        }
      } catch (_) {}
    }
    // pure Dart fallback (symlinks may materialise as files on some devices)
    try {
      final bytes = File(tgz).readAsBytesSync();
      final tarBytes = GZipCodec().decode(bytes);
      var pos = 0;
      while (pos + 512 <= tarBytes.length) {
        final header = tarBytes.sublist(pos, pos + 512);
        if (header.every((b) => b == 0)) break;
        var name = _tarString(header, 0, 100);
        final prefix = _tarString(header, 345, 155);
        if (prefix.isNotEmpty) name = '$prefix/$name';
        final size = int.parse(_tarString(header, 124, 12).trim().isEmpty
            ? '0'
            : _tarString(header, 124, 12).trim(), radix: 8);
        final type = header[156];
        final link = _tarString(header, 157, 100);
        final mode = int.tryParse(_tarString(header, 100, 8).trim(), radix: 8) ?? 0;
        pos += 512;
        final dataEnd = pos + size;
        final path = '$dest/$name';
        if (name.isEmpty) {
          pos = dataEnd;
          continue;
        }
        try {
          if (type == 0x32 || type == 0x31) {
            // '2' symlink / '1' hardlink
            final l = Link(path);
            if (FileSystemEntity.typeSync(path, followLinks: false) ==
                FileSystemEntityType.notFound) {
              l.createSync(link, recursive: false);
            }
          } else if (type == 0x35) {
            // '5' directory
            Directory(path).createSync(recursive: true);
          } else {
            // '0' / '\0' regular file (and anything else with data)
            File(path).parent.createSync(recursive: true);
            File(path).writeAsBytesSync(tarBytes.sublist(pos, dataEnd), flush: true);
            if ((mode & 73) != 0) await _chmod(path, '755');
          }
        } catch (_) {}
        pos = (dataEnd + 511) ~/ 512 * 512;
      }
      return Directory('$dest/usr/bin').existsSync();
    } catch (_) {
      return false;
    }
  }

  String _tarString(List<int> b, int start, int len) {
    var end = start;
    final stop = start + len;
    while (end < stop && b[end] != 0) {
      end++;
    }
    return utf8.decode(b.sublist(start, end), allowMalformed: true);
  }

  /// Shell chmod for the pure-Dart tar fallback (exec bits keep binaries
  /// runnable inside the container).
  Future<void> _chmod(String path, String mode) async {
    try {
      await Process.run(
          '/system/bin/sh', ['-c', 'chmod $mode "\$1"', 'chmod', path]);
    } catch (_) {}
  }

  /// DNS + shell niceties inside the container.
  Future<void> _configure() async {
    // resolv.conf: try the system DNS first, fall back to public resolvers.
    var dns = 'nameserver 8.8.8.8\nnameserver 1.1.1.1\n';
    try {
      final r = await Process.run('/system/bin/sh', ['-c', 'getprop net.dns1']);
      final out = (r.stdout as String).trim();
      if (RegExp(r'^\d+\.\d+\.\d+\.\d+$').hasMatch(out)) {
        dns = 'nameserver $out\nnameserver 8.8.8.8\n';
      }
    } catch (_) {}
    try {
      File('$rootfs/etc/resolv.conf').writeAsStringSync(dns);
    } catch (_) {}

    // a friendly prompt + handy aliases
    const bashrc = r'''
# TermCode Ubuntu prompt
case "$-" in *i*)
  PS1='\[\e[1;32m\]\u@ubuntu\[\e[0m\]:\[\e[1;34m\]\w\[\e[0m\]\$ '
  alias ll='ls -alF'
  alias la='ls -A'
  alias l='ls -CF'
  alias update='apt update && apt upgrade -y'
;; esac
''';
    try {
      File('$rootfs/root/.bashrc').writeAsStringSync(bashrc);
      File('$rootfs/root/.profile').writeAsStringSync(
          '[ -n "\$BASH_VERSION" ] && [ -f \$HOME/.bashrc ] && . \$HOME/.bashrc\n');
    } catch (_) {}
  }

  // ------------------------------------------------------------- launching

  /// Copies the bundled libtalloc to the path proot actually links against.
  ///
  /// libproot.so declares `NEEDED libtalloc.so.2` (SONAME), but jniLibs files
  /// must be named `lib<x>.so`, so the file in the native library folder is
  /// `libtalloc.so`. The app data dir is writable, so a copy under the real
  /// name lives in `<app>/hostlibs` and LD_LIBRARY_PATH finds it — no
  /// LD_PRELOAD needed. (LD_PRELOAD used to leak into the container, where
  /// Ubuntu's glibc printed an "cannot be preloaded" error on every shell.)
  void _ensureHostLibs() {
    final native = _nativeDir;
    if (native == null) return;
    try {
      final src = File('$native/libtalloc.so');
      final dstDir = Directory('$_root/hostlibs');
      dstDir.createSync(recursive: true);
      final dst = File('${dstDir.path}/libtalloc.so.2');
      if (!dst.existsSync() ||
          dst.lengthSync() != (src.existsSync() ? src.lengthSync() : -1)) {
        src.copySync(dst.path);
      }
    } catch (_) {}
  }

  /// Builds the argv for flutter_pty to start Ubuntu bash via proot.
  /// [cwd] is the host directory to start in (mapped inside the container).
  List<String> launchArgs({String? cwd, Map<String, String> env = const {}}) {
    // Android shared storage is reachable at /shared inside the container.
    final binds = [
      '-b', '/dev',
      '-b', '/proc',
      '-b', '/sys',
      '-b', '/system',
      '-b', '/storage/emulated/0:/shared',
    ];
    // start in the opened folder: shared storage maps to /shared, a folder
    // inside the rootfs maps to its own path within the container
    var workDir = '/root';
    if (cwd != null) {
      if (cwd.startsWith('/storage/emulated/0')) {
        final sub = cwd.substring('/storage/emulated/0'.length);
        workDir = '/shared${sub.isEmpty ? '' : sub}';
      } else if (cwd.startsWith(rootfs)) {
        final sub = cwd.substring(rootfs.length);
        workDir = sub.isEmpty ? '/' : sub;
      }
    }
    return [
      _prootBin,
      '--kill-on-exit',
      '-r', rootfs,
      '-0',
      '-w', workDir,
      ...binds,
      '/usr/bin/env',
      '-i',
      'HOME=/root',
      'TERM=xterm-256color',
      'COLORTERM=truecolor',
      'LANG=C.UTF-8',
      'PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin',
      ...env.entries.map((e) => '${e.key}=${e.value}'),
      '/bin/bash',
      '--login',
    ];
  }

  /// Environment for the proot process itself.
  ///
  /// libproot.so needs libtalloc.so.2 (SONAME); jniLibs files must be named
  /// `lib<x>.so`, so [_ensureHostLibs] copies it under its real name into
  /// the app's hostlibs dir and LD_LIBRARY_PATH finds it. If that copy
  /// cannot be made, fall back to the LD_PRELOAD trick.
  Map<String, String> prootEnv() {
    final l32 = _loader32OrNull;
    _ensureHostLibs();
    final hostLibsOk =
        File('$_root/hostlibs/libtalloc.so.2').existsSync();
    return {
      'PROOT_LOADER': _loader,
      'PROOT_LOADER_32': ?l32,
      'PROOT_NO_SECCOMP': '1',
      'PROOT_TMP_DIR': '${AppPaths.root}/tmp',
      'LD_LIBRARY_PATH': hostLibsOk
          ? '$_root/hostlibs:$_nativeDir:/system/lib64:/system/lib'
          : '$_nativeDir:/system/lib64:/system/lib',
      if (!hostLibsOk) 'LD_PRELOAD': '$_nativeDir/libtalloc.so',
      'TMPDIR': '${AppPaths.root}/tmp',
      'PATH': '/system/bin:/system/xbin',
    };
  }

  // --------------------------------------------------------------- guest ids

  /// Known Android group names (getent-style), kept readable in the guest.
  static const _androidGroups = <int, String>{
    3001: 'aid_bluetooth',
    3002: 'aid_net_bt',
    3003: 'aid_inet',
    3004: 'aid_net_bw_acct',
    3005: 'aid_net_bw_stats',
    3006: 'aid_readproc',
    3007: 'aid_wake_lock',
    3008: 'aid_uinput',
    3009: 'aid_net_admin',
    3010: 'aid_net_raw',
    9997: 'aid_everybody',
    1013: 'aid_media',
    1023: 'aid_media_rw',
    1077: 'aid_ext_data_rw',
    1078: 'aid_ext_obb_rw',
  };

  bool _groupsSynced = false;

  /// Adds the app's Android group IDs to the container's /etc/group so bash
  /// stops printing `groups: cannot find name for group ID …` on startup.
  /// The Android process carries supplementary groups (inet, everybody, app
  /// instance groups …) that the Ubuntu image knows nothing about.
  Future<void> ensureAndroidGroups() async {
    if (_groupsSynced || !ready) return;
    _groupsSynced = true;
    try {
      final gids = <int>{};
      for (final shell in const ['/system/bin/sh', '/bin/sh']) {
        try {
          final r = await Process.run(shell, ['-c', 'id -G']);
          if (r.exitCode == 0) {
            for (final t in (r.stdout as String).trim().split(RegExp(r'\s+'))) {
              final g = int.tryParse(t);
              if (g != null) gids.add(g);
            }
            break;
          }
        } catch (_) {}
      }
      if (gids.isEmpty) return;
      final groupFile = File('$rootfs/etc/group');
      var text = '';
      if (groupFile.existsSync()) text = groupFile.readAsStringSync();
      final known = <int>{};
      for (final line in text.split('\n')) {
        final parts = line.split(':');
        if (parts.length >= 3) {
          final g = int.tryParse(parts[2]);
          if (g != null) known.add(g);
        }
      }
      final buf = StringBuffer(text.endsWith('\n') || text.isEmpty ? '' : '\n');
      for (final g in gids.where((g) => !known.contains(g))) {
        final name = _androidGroups[g] ?? 'android_$g';
        buf.write('$name:x:$g:\n');
      }
      if (buf.isNotEmpty) {
        groupFile.writeAsStringSync(text + buf.toString(), flush: true);
      }
    } catch (_) {
      _groupsSynced = false;
    }
  }

  /// The welcome text shown once per terminal session.
  String get welcome {
    return '\x1b[1;32mTermCode Ubuntu $_ubuntuVersion LTS\x1b[0m \x1b[2m(proot on '
        'Android)\x1b[0m\r\n'
        '\r\n'
        'This is a real Ubuntu userland. Your Android storage is mounted at '
        '\x1b[1m/shared\x1b[0m.\r\n'
        'Your Ubuntu home is in the file browser: \x1b[1mOpen from → Ubuntu\x1b[0m.\r\n'
        'Useful commands:\r\n'
        '  \x1b[1mapt update && apt upgrade -y\x1b[0m   refresh packages\r\n'
        '  \x1b[1mapt install <package>\x1b[0m          install software (python3, nodejs, git…)\r\n'
        '  \x1b[1mcd /shared\x1b[0m                    jump to Android storage\r\n'
        '  \x1b[1mexit\x1b[0m                          close this shell\r\n'
        '\r\n';
  }

  /// Wipes the container (used from settings).
  Future<void> uninstall() async {
    try {
      if (Directory(_root).existsSync()) {
        await Process.run(
            '/system/bin/sh', ['-c', 'rm -rf "\$1"', 'rm', _root]);
      }
    } catch (_) {}
    state = UbuntuState.missing;
    progress = '';
    error = null;
    notifyListeners();
  }
}
