import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../config/app_paths.dart';
import 'tar_extract.dart';

/// States of the built-in Ubuntu (proot) container.
enum UbuntuState { missing, installing, ready, failed }

/// One-time setup + launcher for the Ubuntu rootfs that the terminal uses.
///
/// proot + loader (+ libtalloc, libandroid-shmem) ship inside the APK as
/// jniLibs (extracted by the system, executable). The Ubuntu rootfs is
/// downloaded on first use (~30 MB) and unpacked into the app's internal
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

  /// The Ubuntu release the container runs. Must match the image actually
  /// downloaded (see [_imageFile]) — os-release inside the rootfs is what
  /// `cat /etc/os-release` reports, so a bump here goes with an image bump.
  static const ubuntuVersion = '24.04.5';
  static const ubuntuCodename = 'noble';

  /// Image file name per abi on cdimage.ubuntu.com (ubuntu-base releases).
  static const _imageBuild = '24.04.5-base';

  /// SHA-256 of each published image, straight from the release's
  /// SHA256SUMS. A hardcoded value makes first-use verification work even
  /// when the checksum list itself cannot be fetched; the fetched list
  /// still wins when available (image revision changes).
  static const _imageSha256 = {
    'arm64': 'a91d5a93010193712d346d761372b7c9db6dfcf093893161c64ca107f05914f2',
    'armhf': '4fcee4d278f1c5232e085a021a85e4c6cef3853557a88d98ff380b5e5d5841bb',
    'amd64': 'e77b6f10c2590cef872b33ee9f635a0e3fd1f57fb074c0e52b5c7f56147a0c86',
  };

  String get _root => '${AppPaths.root}/ubuntu';
  String get rootfs => '$_root/rootfs';

  /// The default working directory of a terminal session: a fresh /home/dev
  /// the installer creates (never /root or / — a project workspace, like
  /// any Ubuntu desktop user home). Only the terminal defaults here; the
  /// editor and the file manager keep their own folders.
  static const devHome = '/home/dev';

  /// The login home on the HOST side (the pty's working directory):
  /// rootfs/home/dev, which the installer guarantees to exist.
  String get home => '$rootfs$devHome';

  /// The whole container filesystem — the file manager browses it from its
  /// `/`, like any Linux file browser, not just the home folder.
  String get systemRoot => rootfs;

  String get tools => '$_root/tools';
  String get marker => '$_root/.ready';

  /// Remote rootfs (per abi). Users can override via prefs 'ubuntuMirror'.
  String get _rootfsUrl =>
      'https://cdimage.ubuntu.com/ubuntu-base/releases/'
      '24.04/release/$_imageFile';

  String get abiUrl => switch (abi) {
    'arm64' => 'arm64',
    'arm' => 'armhf',
    _ => 'amd64',
  };

  /// The published image name for the current abi.
  String get _imageFile => 'ubuntu-base-$_imageBuild-$abiUrl.tar.gz';

  /// The image file the installer downloads for the current device abi —
  /// public so the tests can pin the exact artifact.
  String get imageFileName => _imageFile;

  /// The published SHA-256 for the image of [abi] ('arm64' | 'armhf' |
  /// 'amd64'), or null when unknown. Public for the tests.
  String? sha256ForImage(String abi) => _imageSha256[abi];

  bool get ready => File(marker).existsSync();

  static final UbuntuService instance = UbuntuService();

  /// Quick startup check without any IO on the UI thread.
  void init({String? nativeLibraryDir, String? deviceAbi}) {
    if (deviceAbi != null && deviceAbi.isNotEmpty) abi = deviceAbi;
    _nativeDir = nativeLibraryDir;
    if (ready) {
      if (_markerIsHealthy) {
        state = UbuntuState.ready;
        notifyListeners();
      } else {
        // a marker without a working rootfs is the fingerprint of a damaged
        // installation (a partial/broken unpack): offer a clean reinstall
        // instead of launching a broken container
        state = UbuntuState.missing;
        notifyListeners();
      }
    }
  }

  /// Cheap marker sanity check: the files the terminal, dpkg and apt need
  /// must exist. A damaged rootfs should not be treated as "ready".
  bool get _markerIsHealthy {
    const needed = [
      'usr/bin/bash',
      'usr/bin/env',
      'usr/bin/dpkg',
      'usr/bin/apt-get',
      'var/lib/dpkg/status',
      // Noble: the archive moved to the deb822 file; apt is dead without it
      'etc/apt/sources.list.d/ubuntu.sources',
    ];
    for (final n in needed) {
      if (FileSystemEntity.typeSync('$rootfs/$n') ==
          FileSystemEntityType.notFound) {
        return false;
      }
    }
    return true;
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
  String? get _loader32OrNull =>
      File(_loader32).existsSync() ? _loader32 : null;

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
      // installing (re)invalidates any previous installation: a crash midway
      // must leave a clean "not ready" state, not a damaged-but-marked one
      final markerFile = File(marker);
      if (markerFile.existsSync()) markerFile.deleteSync();

      // download the rootfs (or reuse a previous, complete download)
      final tgz = File(_downloadFile);
      if (!tgz.existsSync() || !_tgzLooksComplete(tgz)) {
        if (tgz.existsSync()) tgz.deleteSync();
        _setProgress('Downloading Ubuntu $ubuntuVersion…');
        await _download(_rootfsUrl, tgz);
      }

      // integrity: SHA256SUMS when Ubuntu's list can be fetched, the
      // published value baked into the build otherwise — either way a
      // truncated or tampered download never gets unpacked
      _setProgress('Verifying download…');
      final want = await _expectedSha256() ?? _imageSha256[abiUrl];
      if (want != null) {
        final got = await _sha256Of(tgz);
        if (got != want) {
          try {
            tgz.deleteSync();
          } catch (_) {}
          throw 'The download is corrupted (checksum mismatch). Please retry.';
        }
      }

      // never unpack on top of an older (possibly damaged) attempt
      _setProgress('Extracting Ubuntu…');
      await _wipeDir(rootfs);
      final ok = await _extractTarGz(tgz.path, rootfs);
      if (!ok) {
        throw 'The Ubuntu image could not be unpacked.';
      }

      _setProgress('Verifying Ubuntu…');
      final problems = await _rootfsProblems(rootfs, scanAll: true);
      if (problems != null) {
        throw 'The Ubuntu image is incomplete ($problems).';
      }

      _setProgress('Finishing setup…');
      Directory('${AppPaths.root}/tmp').createSync(recursive: true);
      await _configure();
      await ensureAndroidGroups();

      File(marker).writeAsStringSync(DateTime.now().toIso8601String());
      // keep the tarball around? It is ~30 MB; delete to save space.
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

  /// A gzip that does not decode cleanly is a truncated/failed download —
  /// redownload instead of failing to unpack forever.
  bool _tgzLooksComplete(File tgz) {
    try {
      final len = tgz.lengthSync();
      if (len < 1024 * 1024) return false;
      // cheap structural check: gzip magic + the final CRC/size trailer,
      // which is only present when the stream reached its real end.
      final raf = tgz.openSync();
      try {
        raf.setPositionSync(0);
        final head = raf.readSync(2);
        if (head.length < 2 || head[0] != 0x1f || head[1] != 0x8b) {
          return false;
        }
        raf.setPositionSync(len - 8);
        final trailer = raf.readSync(8);
        if (trailer.length < 8) return false;
        final size =
            trailer[4] |
            (trailer[5] << 8) |
            (trailer[6] << 16) |
            (trailer[7] << 24);
        return size > 0 && size % 512 == 0; // tar archives are 512-aligned
      } finally {
        raf.closeSync();
      }
    } catch (_) {
      return false;
    }
  }

  void _setProgress(String s) {
    progress = s;
    // a new phase invalidates the old percentage: the bar goes back to
    // indeterminate until this phase reports its own progress
    progressValue = null;
    notifyListeners();
  }

  /// Checksum list that Ubuntu publishes next to the image.
  String get _sumsUrl =>
      '${_rootfsUrl.substring(0, _rootfsUrl.lastIndexOf('/') + 1)}SHA256SUMS';

  /// SHA-256 of the image from SHA256SUMS, or null when the list cannot be
  /// fetched or does not name this file (then the check is skipped).
  Future<String?> _expectedSha256() async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    try {
      final req = await client.getUrl(Uri.parse(_sumsUrl));
      req.headers.set('User-Agent', 'TermCode/1.0');
      final res = await req.close();
      if (res.statusCode != 200) return null;
      final text = await res.transform(utf8.decoder).join();
      final name = _rootfsUrl.substring(_rootfsUrl.lastIndexOf('/') + 1);
      for (final line in const LineSplitter().convert(text)) {
        final m = RegExp(r'^([0-9a-fA-F]{64})\s+\*?(.+)$')
            .firstMatch(line.trim());
        if (m != null && m.group(2) == name) return m.group(1)!.toLowerCase();
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      client.close();
    }
  }

  Future<String> _sha256Of(File f) async =>
      (await sha256.bind(f.openRead()).first).toString();

  /// Downloads [url] into [dest]. The transfer goes to `<dest>.part` and is
  /// resumed with an HTTP Range request after an interruption; the file is
  /// renamed only when it is complete.
  Future<void> _download(String url, File dest, {bool retried = false}) async {
    final part = File('${dest.path}.part');
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 30);
    try {
      var have = part.existsSync() ? part.lengthSync() : 0;
      final req = await client.getUrl(Uri.parse(url));
      req.headers.set('User-Agent', 'TermCode/1.0');
      if (have > 0) req.headers.set('Range', 'bytes=$have-');
      final res = await req.close();
      if (res.statusCode == 416 && !retried) {
        // the partial file does not fit the server copy: start over
        await res.drain<void>();
        if (part.existsSync()) part.deleteSync();
        client.close();
        await _download(url, dest, retried: true);
        return;
      }
      final resumed = res.statusCode == 206;
      if (res.statusCode != 200 && !resumed) {
        throw 'Download failed (HTTP ${res.statusCode}).';
      }
      if (!resumed) have = 0;
      final remaining = res.contentLength;
      // ~30 MB Noble image; the exact size arrives with the response headers
      final total = remaining > 0 ? have + remaining : 29936675;
      final sink = part.openSync(
        mode: resumed ? FileMode.append : FileMode.write,
      );
      var got = have;
      try {
        await for (final chunk in res) {
          sink.writeFromSync(chunk);
          got += chunk.length;
          progressValue = (got / total).clamp(0.0, 1.0).toDouble();
          progress =
              'Downloading Ubuntu… ${(got / 1048576).toStringAsFixed(1)} MB';
          notifyListeners();
        }
      } finally {
        sink.flushSync();
        sink.closeSync();
      }
      if (remaining > 0 && got != total) {
        // keep the partial file: the next try continues from here
        throw 'Download stopped early ($got of $total bytes). Retry to resume.';
      }
      part.renameSync(dest.path);
      progressValue = null;
    } finally {
      client.close();
    }
  }

  /// Unpacks the rootfs: a real tar binary when the device has one (fast
  /// and exact), then the pure-Dart extractor in a background isolate.
  /// Every path is validated afterwards — a tar that leaves junk like
  /// "PaxHeaders" directories or misses dpkg's database is not accepted,
  /// and the next candidate gets a clean slate.
  Future<bool> _extractTarGz(String tgz, String dest) async {
    Directory(dest).createSync(recursive: true);

    // Candidate tar invocations: toybox (Android's busybox-style
    // multi-binary) under its known paths, then whatever "tar" is on PATH.
    // --no-same-owner: an Android app cannot chown anyway, and a tar that
    // fails hard on that produces a broken extraction.
    final candidates = <List<String>>[
      ['/system/bin/toybox', 'tar', '--no-same-owner', '-xzf', tgz, '-C', dest],
      ['/system/bin/toybox', 'tar', '-xzf', tgz, '-C', dest],
      [
        '/system/bin/busybox',
        'tar',
        '--no-same-owner',
        '-xzf',
        tgz,
        '-C',
        dest,
      ],
      ['tar', '--no-same-owner', '-xzf', tgz, '-C', dest],
      ['tar', '-xzf', tgz, '-C', dest],
    ];
    for (final cmd in candidates) {
      try {
        final r = await Process.run(cmd.first, cmd.sublist(1));
        if (r.exitCode != 0) continue;
        final problems = await _rootfsProblems(dest, scanAll: true);
        if (problems == null) return true;
        debugPrint('tar ${cmd.first}: $problems');
      } catch (_) {}
      // half-extracted (or junk-extracted): reset before trying the next
      await _wipeDir(dest);
    }

    // Pure-Dart fallback: correct tar semantics (PAX/GNU records, links,
    // modes) in a background isolate, with progress reported to the UI.
    try {
      final report = await _runExtractorIsolate(tgz, dest);
      debugPrint('tar extract: $report');
      return report.ok;
    } catch (e) {
      debugPrint('tar extract failed: $e');
      return false;
    }
  }

  /// Runs [TarExtractor] in a background isolate so the UI keeps running
  /// while ~20 000 entries are unpacked (the old version froze the app,
  /// which made the install look stuck and prompted re-downloads).
  Future<TarExtractReport> _runExtractorIsolate(String tgz, String dest) async {
    final port = ReceivePort();
    final completer = Completer<TarExtractReport>();
    Isolate? isolate;
    await Isolate.spawn(
      (List<Object> args) async {
        final send = args[2] as SendPort;
        final extractor = TarExtractor(
          args[1] as String,
          onProgress: (entries, bytes) => send.send([entries, bytes]),
        );
        try {
          send.send(await extractor.extractGzFile(args[0] as String));
        } catch (e) {
          send.send('$e');
        }
      },
      [tgz, dest, port.sendPort],
      onError: port.sendPort,
      onExit: port.sendPort,
    ).then<void>((i) => isolate = i);
    late final StreamSubscription sub;
    sub = port.listen((msg) {
      if (msg is TarExtractReport) {
        if (!completer.isCompleted) completer.complete(msg);
      } else if (msg is String) {
        if (!completer.isCompleted) completer.completeError(StateError(msg));
      } else if (msg is List && msg[0] is int) {
        // progress update: [entries, bytes]
        progress = 'Extracting Ubuntu… ${msg[0]} entries';
        notifyListeners();
      } else if (msg is List) {
        // onError payload: [error, stackTrace]
        if (!completer.isCompleted)
          completer.completeError(StateError('${msg[0]}'));
      } else if (msg is int) {
        // the isolate exited without delivering a report: fatal either way
        if (!completer.isCompleted) {
          completer.completeError(StateError('extractor exited with $msg'));
        }
      }
      if (completer.isCompleted) {
        sub.cancel();
        port.close();
        isolate?.kill(priority: Isolate.immediate);
      }
    });
    return completer.future;
  }

  /// Deletes a directory tree through the shell: rm -rf is dramatically
  /// faster than Dart's recursive delete on ~20 000 files.
  Future<void> _wipeDir(String path) async {
    if (!Directory(path).existsSync()) return;
    for (final shell in const ['/system/bin/sh', '/bin/sh']) {
      try {
        final r = await Process.run(shell, ['-c', 'rm -rf "\$1"', 'rm', path]);
        if (r.exitCode == 0) return;
      } catch (_) {}
    }
    // fallback (and for tests on the desktop): Dart's own delete
    Directory(path).deleteSync(recursive: true);
  }

  /// Returns null when the rootfs looks complete and clean, or a short
  /// description of what is wrong. [scanAll] also walks the whole tree for
  /// "PaxHeaders" junk — the signature of an extractor that treats PAX
  /// metadata records as real files (the previous bug).
  static Future<String?> _rootfsProblems(
    String rootfs, {
    bool scanAll = false,
  }) async {
    List<String> checkDir(String rel, List<String> names) {
      final out = <String>[];
      for (final n in names) {
        final p = '$rootfs/$rel/$n';
        final t = FileSystemEntity.typeSync(p);
        if (t == FileSystemEntityType.notFound) out.add(n);
      }
      return out;
    }

    final missing = <String>[
      ...checkDir('', ['usr', 'etc', 'var', 'bin', 'root']),
      ...checkDir('usr/bin', ['bash', 'env', 'dpkg', 'apt-get']),
      ...checkDir('var/lib/dpkg', ['status']),
      ...checkDir('etc/dpkg', ['dpkg.cfg']),
      // the container must really be Noble 24.04.5 — not an older image
      // renamed to look like it
      ...checkDir('etc/apt/sources.list.d', ['ubuntu.sources']),
    ];
    if (missing.isNotEmpty) return 'missing ${missing.take(3).join(', ')}';
    final osr = _readGuestFile('$rootfs/etc/os-release');
    if (!osr.contains('VERSION="24.04.5 LTS (Noble Numbat)"') ||
        !osr.contains('VERSION_CODENAME=noble')) {
      return 'not Ubuntu 24.04.5 (os-release mismatch)';
    }
    if (!scanAll) return null;
    try {
      final junk = await Isolate.run(() {
        var found = 0;
        final it = Directory(rootfs)
            .listSync(recursive: true, followLinks: false);
        for (final e in it) {
          final n = e.path.split('/').last;
          if (n.startsWith('PaxHeaders') || n.startsWith('@PaxHeader')) found++;
        }
        return found;
      });
      if (junk > 0) return 'PaxHeaders junk x$junk';
    } catch (_) {}
    return null;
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

    // apt drops privileges to the _apt user; PRoot cannot honour that, so tell
    // apt to stay root (otherwise `apt update` prints sandbox/setgroups errors).
    try {
      final aptDir = Directory('$rootfs/etc/apt/apt.conf.d')
        ..createSync(recursive: true);
      File('${aptDir.path}/99termcode').writeAsStringSync(
        'APT::Sandbox::User "root";\nAcquire::Retries "3";\n',
      );
    } catch (_) {}

    // login home (/home/dev) and the storage links
    await _setupDevHome();
    ensureStorageLinks();
  }

  // ------------------------------------------------------ the login account

  /// The prompt + aliases every interactive root shell gets. The prompt is
  /// plain `root@ubuntu:~$` — no command counter, no colors: exactly what
  /// a stock Ubuntu shell shows for root (with ~ for the home directory),
  /// and PRoot cannot host real privilege separation (no setuid binaries),
  /// so the login shell is root and `apt install …` works without any
  /// wrapper.
  static const rootBashrc = r'''
# TermCode Ubuntu prompt (root)
case "$-" in *i*)
  PS1='\u@ubuntu:\w\$ '
  alias ll='ls -alF'
  alias la='ls -A'
  alias l='ls -CF'
  alias update='apt update && apt upgrade -y'
  export PATH="$HOME/bin:$PATH"
;; esac
''';

  static const _profile =
      r'''[ -n "$BASH_VERSION" ] && [ -f "$HOME/.bashrc" ] && . "$HOME/.bashrc"
''';

  /// Creates the default working directory, /home/dev, and its shell files.
  /// Fresh installs only — the container ships empty and this is the whole
  /// "user setup" there is. Runs on every install; idempotent.
  Future<void> _setupDevHome() async {
    try {
      Directory('$rootfs$devHome/bin').createSync(recursive: true);
      _writeTextFile('$rootfs$devHome/.bashrc', rootBashrc);
      _writeTextFile('$rootfs$devHome/.profile', _profile);
      // a login shell as root: HOME must match the directory it starts in
      _writeTextFile('$rootfs/root/.bashrc', rootBashrc);
      _writeTextFile('$rootfs/root/.profile', _profile);
    } catch (_) {}
  }

  /// Reads a small file inside the rootfs (used by the os-release check).
  static String _readGuestFile(String path) {
    try {
      final f = File(path);
      return f.existsSync() ? f.readAsStringSync() : '';
    } catch (_) {
      return '';
    }
  }

  /// Writes only when the content differs — the bashrcs are rewritten on
  /// every setup, but must not lose their mtime when unchanged.
  void _writeTextFile(String path, String content) {
    try {
      final f = File(path);
      if (f.existsSync() && f.readAsStringSync() == content) return;
      f.parent.createSync(recursive: true);
      f.writeAsStringSync(content);
    } catch (_) {}
  }

  /// Termux-style storage links inside the container — real symlinks in the
  /// rootfs, not just proot bind mounts, so they show up in the in-app file
  /// browser AND git / node / anything installed with apt resolves them:
  ///   /sdcard                 -> /storage/emulated/0   (Termux's path)
  ///   /storage/self/primary   -> /storage/emulated/0   (Android's canonical)
  ///   /shared                 -> /storage/emulated/0   (TermCode's shortcut)
  ///   ~/storage/shared|downloads|dcim|pictures|music|movies
  /// Created in the login home (/home/dev) and root's — the two homes a
  /// shell can start in.
  /// Because the app itself lives on the same filesystem, the links even
  /// resolve on the host side — browsing the Ubuntu home in the file manager
  /// shows the real phone folders through them.
  void ensureStorageLinks() {
    if (!ready) return;
    createStorageLinks(rootfs, devHome.substring(1)); // home/dev
    createStorageLinks(rootfs, 'root');
  }

  /// Creates/repairs the link layout inside [rootfs] for the home at [home]
  /// (e.g. 'home/user'). Standalone (and unit-tested) so the exact set of
  /// links is pinned down.
  static void createStorageLinks(String rootfs, String home) {
    void link(String path, String target) {
      try {
        final l = Link(path);
        final t = FileSystemEntity.typeSync(path, followLinks: false);
        if (t == FileSystemEntityType.notFound) {
          l.createSync(target);
        } else if (t == FileSystemEntityType.link && l.targetSync() != target) {
          // stale target (layout changed between versions): fix it
          l.deleteSync();
          l.createSync(target);
        }
      } catch (_) {}
    }

    // ~/shared duplicates ~/storage/shared one level up: useless, remove it
    try {
      final old = '$rootfs/$home/shared';
      if (FileSystemEntity.typeSync(old, followLinks: false) ==
          FileSystemEntityType.link) {
        Link(old).deleteSync();
      }
    } catch (_) {}

    link('$rootfs/sdcard', '/storage/emulated/0');
    link('$rootfs/shared', '/storage/emulated/0');
    try {
      Directory('$rootfs/storage/self').createSync(recursive: true);
      link('$rootfs/storage/self/primary', '/storage/emulated/0');
    } catch (_) {}
    try {
      Directory('$rootfs/$home/storage').createSync(recursive: true);
    } catch (_) {}
    link('$rootfs/$home/storage/shared', '/storage/emulated/0');
    for (final d in const [
      'downloads',
      'dcim',
      'pictures',
      'music',
      'movies',
    ]) {
      final dir = switch (d) {
        'downloads' => 'Download',
        'dcim' => 'DCIM',
        _ => d[0].toUpperCase() + d.substring(1),
      };
      link('$rootfs/$home/storage/$d', '/storage/emulated/0/$dir');
    }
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
      final dst = File('$_root/hostlibs/libtalloc.so.2');
      final src = File('$native/libtalloc.so');
      if (!dst.existsSync() || dst.lengthSync() != src.lengthSync()) {
        dst.parent.createSync(recursive: true);
        src.copySync(dst.path);
      }
    } catch (_) {}
  }

  /// Builds the argv for flutter_pty to start Ubuntu bash via proot.
  /// [cwd] is the host directory to start in (mapped inside the container).
  List<String> launchArgs({String? cwd, Map<String, String> env = const {}}) {
    // Android shared storage keeps its normal path inside the container
    // (what Termux users expect when they cd around); ~/storage links to it.
    final binds = [
      '-b',
      '/dev',
      '-b',
      '/proc',
      '-b',
      '/sys',
      '-b',
      '/system',
      '-b',
      '/storage/emulated/0:/storage/emulated/0',
    ];
    // start in the opened folder: shared storage keeps its own path, a
    // folder inside the rootfs maps to its path within the container; with
    // nothing opened the shell starts in the default working directory
    var workDir = devHome;
    if (cwd != null) {
      if (cwd.startsWith('/storage/emulated/0')) {
        workDir = cwd;
      } else if (cwd.startsWith(rootfs)) {
        final sub = cwd.substring(rootfs.length);
        workDir = sub.isEmpty ? '/' : sub;
      }
    }
    return [
      _prootBin,
      '--kill-on-exit',
      // Android's SELinux policy denies link(2)/linkat(2) to every app
      // ("do not allow untrusted_app to hard link to any files"), so dpkg's
      // status backup — link("/var/lib/dpkg/status", "…/status-old") — fails
      // with EACCES even though touch/cp/mv work. --link2symlink makes proot
      // rewrite guest hard links into copy+symlink pairs, which dpkg, apt
      // and coreutils see through completely.
      '--link2symlink',
      '-r', rootfs,
      // Log in as root (proot-distro's default). PRoot has no setuid
      // binaries, so no privilege elevation exists inside the container
      // — a normal user could never become root, and faking it would
      // mean a second proot layer bound into the guest that can fail at
      // exec. With -0 the shell IS root and `apt install` just works.
      '-0',
      '-w', workDir,
      ...binds,
      '/usr/bin/env',
      '-i',
      'HOME=$devHome',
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
    final hostLibsOk = File('$_root/hostlibs/libtalloc.so.2').existsSync();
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
    try {
      // v14: the gids come from /proc/self/status first — a plain file
      // read. `id -G` through a shell failed on some devices (and the
      // old one-shot latch then suppressed every retry, so the errors
      // stayed). The shell call stays as a fallback; the well-known
      // Android gids are always merged in so even a total enumeration
      // failure covers the usual suspects.
      final gids = <int>{..._gidsFromProc, ..._androidGroups.keys};
      gids.addAll(await _gidsFromId());
      if (gids.isEmpty) return;
      final groupFile = File('$rootfs/etc/group');
      final text = groupFile.existsSync() ? groupFile.readAsStringSync() : '';
      final merged = mergeGroups(text, gids);
      if (merged != text) {
        groupFile.writeAsStringSync(merged, flush: true);
      }
      _groupsSynced = true; // set only after the file really has them all
    } catch (_) {
      _groupsSynced = false; // retry on the next session
    }
  }

  /// Appends a group line for every gid that has no name in [groupText]
  /// yet (the rest of the file stays untouched). Static so the merge is
  /// unit-testable.
  static String mergeGroups(String groupText, Set<int> gids) {
    final known = <int>{};
    for (final line in groupText.split('\n')) {
      final parts = line.split(':');
      if (parts.length >= 3) {
        final g = int.tryParse(parts[2]);
        if (g != null) known.add(g);
      }
    }
    final missing = gids.where((g) => !known.contains(g)).toList()..sort();
    if (missing.isEmpty) return groupText;
    final buf = StringBuffer(
      groupText.endsWith('\n') || groupText.isEmpty ? '' : '\n',
    );
    for (final g in missing) {
      buf.write('${_androidGroups[g] ?? 'android_$g'}:x:$g:\n');
    }
    return groupText + buf.toString();
  }

  /// The app's supplementary group ids straight from the kernel: /proc is
  /// a plain file, no shell involved — works on every device.
  Set<int> get _gidsFromProc {
    try {
      final status = File('/proc/self/status').readAsStringSync();
      final m = RegExp(r'^Groups:\s*(.*)$', multiLine: true).firstMatch(status);
      if (m == null) return const {};
      final out = <int>{};
      for (final t in m.group(1)!.trim().split(RegExp(r'\s+'))) {
        final g = int.tryParse(t);
        if (g != null) out.add(g);
      }
      return out;
    } catch (_) {
      return const {};
    }
  }

  /// Same ids via the shell — kept as a fallback for exotic /proc setups.
  Future<Set<int>> _gidsFromId() async {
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
    return gids;
  }

  /// The welcome text shown once per terminal session.
  /// The welcome text shown once per terminal session — plain lines in the
  /// user's specified wording and layout, with a bold header and dim/colored
  /// accents that keep it readable on the terminal background.
  String get welcome {
    const b = '\x1b[1m', d = '\x1b[1;34m', r = '\x1b[0m', m = '\x1b[2m';
    return '${b}Welcome to Ubuntu $ubuntuVersion LTS in TermCode!$r\r\n'
        'You are logged in as root — apt just works.\r\n'
        '\r\n'
        'Your phone storage: $d~/storage$r also $d/sdcard$r\r\n'
        'The editor and this terminal use the\r\n'
        'same files — drop scripts in $d~/bin$r to run them from anywhere.\r\n'
        '\r\n'
        'Get started:\r\n'
        '\r\n'
        'First run:  ${d}apt update$r\r\n'
        'Tools:      ${d}apt install git nano curl$r\r\n'
        'Languages:  ${d}apt install python3 nodejs$r\r\n'
        'Search:     ${d}apt search <query>$r\r\n'
        'Remove:     ${d}apt remove <package>$r\r\n'
        'Your files: ${d}cd ~/storage/downloads$r\r\n'
        '\r\n'
        "${m}root@ubuntu:~\$$r\r\n"
        '\r\n';
  }

  /// Wipes the container (used from settings).
  Future<void> uninstall() async {
    try {
      if (Directory(_root).existsSync()) {
        await Process.run('/system/bin/sh', [
          '-c',
          'rm -rf "\$1"',
          'rm',
          _root,
        ]);
      }
    } catch (_) {}
    state = UbuntuState.missing;
    progress = '';
    error = null;
    notifyListeners();
  }
}
