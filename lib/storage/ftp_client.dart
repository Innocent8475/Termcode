import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'fs_entry.dart';

/// How TLS is used on an FTP connection.
enum FtpSecurity {
  /// Plain FTP, no TLS.
  plain,

  /// FTPS: connect in the clear, then upgrade with AUTH TLS (default port 21).
  explicit,

  /// FTPS: TLS from the first byte (legacy port 990).
  implicit,
}

class FtpReply {
  FtpReply(this.code, this.text);
  final int code;
  final String text;
  bool get ok => code >= 200 && code < 300;
  bool get preliminary => code >= 100 && code < 200;
  bool get intermediate => code >= 300 && code < 400;
  @override
  String toString() => '$code $text';
}

/// Small FTP(S) client over dart:io sockets: passive mode, binary, UTF-8,
/// explicit/implicit TLS. All commands take absolute paths, so there is no
/// hidden working directory state. Calls are serialised through an internal
/// queue and reconnect once if the server dropped an idle connection.
class FtpClient {
  FtpClient({
    required this.host,
    this.port = 21,
    this.user = 'anonymous',
    this.password = '',
    this.timeout = const Duration(seconds: 15),
    this.security = FtpSecurity.plain,
    this.acceptBadCertificate = false,
  });

  final String host;
  final int port;
  final String user;
  final String password;
  final Duration timeout;
  final FtpSecurity security;

  /// Accept self-signed / mismatched certificates.
  final bool acceptBadCertificate;

  Socket? _ctl;
  StreamSubscription<Uint8List>? _ctlSub;

  /// Shared TLS context: lets the data channel resume the control channel's
  /// TLS session, which servers like Rebex require (and is faster anyway).
  static final SecurityContext _tlsContext = SecurityContext();
  final _buf = BytesBuilder(copy: false);
  final List<FtpReply> _replies = [];
  Completer<void>? _waiter;
  String? _multi; // reply code of an open multiline reply
  final _multiText = StringBuffer();
  bool _mlsd = true;
  bool _mlst = true;
  bool _utf8 = false;
  Future<void> _tail = Future.value();
  bool _dataProtected = false;

  bool get connected => _ctl != null;

  // ------------------------------------------------------------------ queue
  Future<T> _run<T>(Future<T> Function() op) {
    final done = Completer<T>();
    _tail = _tail.catchError((_) {}).then((_) async {
      try {
        try {
          await _ensure();
          done.complete(await op());
        } on _Dropped {
          _drop();
          await _ensure();
          done.complete(await op());
        }
      } on SocketException catch (e) {
        done.completeError(
          FsException('Connection problem: ${e.osError?.message ?? e.message}'),
        );
        _drop();
      } on TimeoutException {
        done.completeError(FsException('The server did not answer in time.'));
        _drop();
      } catch (e, st) {
        done.completeError(e, st);
      }
    });
    return done.future;
  }

  // ------------------------------------------------------------- connection
  /// One listener per socket object for its whole lifetime. TLS upgrades
  /// replace the socket (and thus the listener).
  void _attach(Socket s) {
    _buf.clear();
    _replies.clear();
    _multi = null;
    _dataProtected = security != FtpSecurity.plain;
    _ctlSub = s.cast<Uint8List>().listen(
      _onData,
      onDone: _onClosed,
      onError: (_) => _onClosed(),
      cancelOnError: true,
    );
  }

  void _onData(Uint8List d) {
    _buf.add(d);
    _drainLines();
  }

  void _drainLines() {
    // split on \r\n (tolerate bare \n)
    while (true) {
      final bytes = _buf.toBytes();
      var idx = -1;
      var sepLen = 0;
      for (var i = 0; i < bytes.length; i++) {
        if (bytes[i] == 0x0A) {
          idx = i;
          sepLen = i > 0 && bytes[i - 1] == 0x0D ? 2 : 1;
          break;
        }
      }
      if (idx < 0) return;
      final line = utf8.decode(
        bytes.sublist(0, idx + 1 - sepLen),
        allowMalformed: true,
      );
      final rest = Uint8List.fromList(bytes.sublist(idx + 1));
      _buf.clear();
      if (rest.isNotEmpty) _buf.add(rest);
      _onLine(line);
    }
  }

  void _onClosed() {
    _ctl = null;
    _ctlSub = null;
    _notify();
  }

  void _onLine(String line) {
    if (line.length >= 4 && int.tryParse(line.substring(0, 3)) != null) {
      final code = line.substring(0, 3);
      final sep = line[3];
      if (_multi == null) {
        if (sep == '-') {
          _multi = code;
          _multiText
            ..clear()
            ..write(line.substring(4));
        } else {
          _replies.add(
            FtpReply(int.parse(code), line.length > 4 ? line.substring(4) : ''),
          );
          _notify();
        }
        return;
      }
      if (code == _multi && sep == ' ') {
        _multiText.write('\n${line.substring(4)}');
        _replies.add(FtpReply(int.parse(code), _multiText.toString()));
        _multi = null;
        _notify();
        return;
      }
    }
    if (_multi != null) _multiText.write('\n$line');
  }

  void _notify() {
    final w = _waiter;
    if (w != null && !w.isCompleted) w.complete();
  }

  Future<void> _ensure() async {
    if (_ctl != null) return;
    try {
      Socket s;
      if (security == FtpSecurity.implicit) {
        s = await SecureSocket.connect(
          host,
          port,
          timeout: timeout,
          context: _tlsContext,
          onBadCertificate: acceptBadCertificate ? (_) => true : null,
        );
      } else {
        s = await Socket.connect(host, port, timeout: timeout);
      }
      s.setOption(SocketOption.tcpNoDelay, true);
      _ctl = s;
      _attach(s);
    } on SocketException catch (e) {
      throw FsException(
        'Cannot reach $host:$port (${e.osError?.message ?? e.message}).',
      );
    } on TimeoutException {
      throw FsException('Connection to $host:$port timed out.');
    }
    final hello = await _read();
    if (hello.code != 220) {
      _drop();
      throw FsException('Server said: $hello');
    }
    if (security == FtpSecurity.explicit) {
      final tls = await _cmd('AUTH TLS');
      if (!tls.ok) {
        _drop();
        throw FsException(
          'The server does not support FTPS (AUTH TLS): ${tls.text}',
        );
      }
      final ctl = _ctl!;
      try {
        // Pause the text listener, detach the raw socket, upgrade, re-listen.
        _ctlSub?.pause();
        final secured = await SecureSocket.secure(
          ctl,
          host: host,
          context: _tlsContext,
          onBadCertificate: acceptBadCertificate ? (_) => true : null,
        );
        await _ctlSub?.cancel();
        _ctlSub = null;
        _ctl = secured;
        _attach(secured);
      } catch (e) {
        _drop();
        throw FsException('TLS handshake failed: $e');
      }
      await _cmd('PBSZ 0');
      final prot = await _cmd('PROT P');
      if (!prot.ok) {
        _drop();
        throw FsException('The server refused encrypted transfers (PROT P).');
      }
    }
    var r = await _cmd('USER $user');
    if (r.intermediate) {
      r = await _cmd('PASS $password');
    }
    if (!r.ok) {
      _drop();
      throw FsException('Login failed: ${r.text}');
    }
    await _cmd('TYPE I');
    if (security == FtpSecurity.implicit) {
      // implicit TLS servers still expect the protection negotiation
      await _cmd('PBSZ 0');
      await _cmd('PROT P');
    }
    final o = await _cmd('OPTS UTF8 ON');
    _utf8 = o.ok;
  }

  void _drop() {
    _ctlSub?.cancel();
    _ctlSub = null;
    _ctl?.destroy();
    _ctl = null;
  }

  Future<FtpReply> _read() async {
    final end = DateTime.now().add(timeout);
    while (_replies.isEmpty) {
      if (_ctl == null) throw _Dropped();
      final left = end.difference(DateTime.now());
      if (left.isNegative)
        throw FsException('The server did not answer in time.');
      _waiter = Completer<void>();
      await _waiter!.future.timeout(left, onTimeout: () {});
    }
    return _replies.removeAt(0);
  }

  Future<FtpReply> _cmd(String c) async {
    final s = _ctl;
    if (s == null) throw _Dropped();
    try {
      s.add(utf8.encode('$c\r\n'));
      await s.flush();
    } catch (_) {
      throw _Dropped();
    }
    return _read();
  }

  FsException _fail(FtpReply r, String what) {
    final t = r.text.isEmpty ? '$r' : r.text;
    if (r.code == 550) return FsException('$what: not found or not allowed.');
    return FsException('$what: $t');
  }

  // ----------------------------------------------------------- data channel
  /// Opens the passive data connection. TLS is layered on right after the
  /// TCP connect, before the transfer command (required by many FTPS
  /// servers); the shared context lets the data channel resume the control
  /// channel's TLS session.
  Future<Socket> _openData() async {
    var r = await _cmd('EPSV');
    Socket? data;
    if (r.code == 229) {
      final m = RegExp(r'\(\|\|\|(\d+)\|\)').firstMatch(r.text);
      if (m != null) {
        data = await Socket.connect(
          host,
          int.parse(m.group(1)!),
          timeout: timeout,
        );
      }
    }
    data ??= await () async {
      r = await _cmd('PASV');
      if (r.code != 227) throw _fail(r, 'Passive mode');
      final m = RegExp(r'(\d+),(\d+),(\d+),(\d+),(\d+),(\d+)')
          .firstMatch(r.text);
      if (m == null) throw FsException('Bad passive reply: ${r.text}');
      var h = '${m.group(1)}.${m.group(2)}.${m.group(3)}.${m.group(4)}';
      final p = int.parse(m.group(5)!) * 256 + int.parse(m.group(6)!);
      // Servers behind NAT often report a private address: keep using the control host.
      if (h.startsWith('0.') ||
          h.startsWith('10.') ||
          h.startsWith('192.168.') ||
          h.startsWith('172.')) {
        h = host;
      }
      return Socket.connect(h, p, timeout: timeout);
    }();
    if (_dataProtected) {
      try {
        data = await SecureSocket.secure(
          data,
          host: host,
          context: _tlsContext,
          onBadCertificate: acceptBadCertificate ? (_) => true : null,
        );
      } catch (e) {
        data?.destroy();
        throw FsException('TLS on the data channel failed: $e');
      }
    }
    return data;
  }

  String _p(String path) => _utf8 ? path : path;

  Future<Uint8List> _download(String command) async {
    final data = await _openData();
    final r = await _cmd(command);
    if (!r.preliminary) {
      data.destroy();
      throw _fail(r, 'Transfer');
    }
    final chunks = BytesBuilder(copy: false);
    final done = Completer<void>();
    data.listen(
      chunks.add,
      onDone: done.complete,
      onError: done.completeError,
      cancelOnError: true,
    );
    await done.future.timeout(const Duration(minutes: 5));
    data.destroy();
    final end = await _read();
    if (!end.ok) throw _fail(end, 'Transfer');
    return chunks.takeBytes();
  }

  Future<void> _upload(String command, List<int> bytes) async {
    final data = await _openData();
    final r = await _cmd(command);
    if (!r.preliminary) {
      data.destroy();
      throw _fail(r, 'Upload');
    }
    data.add(bytes);
    await data.flush();
    await data.close();
    data.destroy();
    final end = await _read();
    if (!end.ok) throw _fail(end, 'Upload');
  }

  // --------------------------------------------------------------- commands
  Future<void> connect() => _run(() async {});

  Future<void> disconnect() async {
    try {
      if (_ctl != null) await _cmd('QUIT');
    } catch (_) {}
    _drop();
  }

  Future<String> pwd() => _run(() async {
    final r = await _cmd('PWD');
    final m = RegExp(r'"(.*)"').firstMatch(r.text);
    return m?.group(1) ?? '/';
  });

  Future<List<FsEntry>> list(String path) => _run(() async {
    final base = path.endsWith('/') ? path : '$path/';
    if (_mlsd) {
      try {
        final raw = await _download('MLSD ${_p(path)}');
        return _parseMlsd(utf8.decode(raw, allowMalformed: true), base);
      } on FsException {
        _mlsd = false; // server has no MLSD: use LIST from now on
      }
    }
    final raw = await _download('LIST ${_p(path)}');
    return _parseList(utf8.decode(raw, allowMalformed: true), base);
  });

  List<FsEntry> _parseMlsd(String text, String base) {
    final out = <FsEntry>[];
    for (final line in const LineSplitter().convert(text)) {
      if (line.trim().isEmpty) continue;
      final sp = line.indexOf(' ');
      if (sp < 0) continue;
      final facts = line.substring(0, sp).split(';');
      final name = line.substring(sp + 1);
      if (name == '.' || name == '..') continue;
      final m = <String, String>{};
      for (final f in facts) {
        final i = f.indexOf('=');
        if (i > 0) m[f.substring(0, i).toLowerCase()] = f.substring(i + 1);
      }
      final type = (m['type'] ?? '').toLowerCase();
      if (type == 'cdir' || type == 'pdir') continue;
      // "os.unix" facts carry the entry's raw mode: S_IFLNK (0xA000 = a
      // symlink) means the entry is a link — open it like a folder (the
      // LIST parser below already treats links as dirs).
      final mode = int.tryParse(m['unix.mode'] ?? '', radix: 16);
      final isLink = mode != null && (mode & 0xF000) == 0xA000;
      out.add(
        FsEntry(
          path: '$base$name',
          name: name,
          isDir: type == 'dir' || isLink,
          size: int.tryParse(m['size'] ?? ''),
          isSymlink: isLink,
          modified: _parseTime(m['modify']),
        ),
      );
    }
    return out;
  }

  DateTime? _parseTime(String? t) {
    if (t == null || t.length < 14) return null;
    try {
      return DateTime.utc(
        int.parse(t.substring(0, 4)),
        int.parse(t.substring(4, 6)),
        int.parse(t.substring(6, 8)),
        int.parse(t.substring(8, 10)),
        int.parse(t.substring(10, 12)),
        int.parse(t.substring(12, 14)),
      ).toLocal();
    } catch (_) {
      return null;
    }
  }

  static final _unixLine = RegExp(
    r'^([\-dlbcps])[rwxsStT\-]{9}[+@.]?\s+\d+\s+\S+\s+\S+\s+(\d+)\s+(\w{3}\s+\d{1,2}\s+[\d:]{4,5})\s+(.+)$',
  );

  List<FsEntry> _parseList(String text, String base) {
    final out = <FsEntry>[];
    for (final line in const LineSplitter().convert(text)) {
      final m = _unixLine.firstMatch(line.trimRight());
      if (m == null) continue;
      var name = m.group(4)!;
      final isLink = m.group(1) == 'l';
      if (isLink && name.contains(' -> ')) name = name.split(' -> ').first;
      if (name == '.' || name == '..') continue;
      out.add(
        FsEntry(
          path: '$base$name',
          name: name,
          isDir: m.group(1) == 'd' || isLink,
          size: int.tryParse(m.group(2)!),
          isSymlink: isLink,
        ),
      );
    }
    return out;
  }

  Future<int?> size(String path) => _run(() async {
    final r = await _cmd('SIZE ${_p(path)}');
    if (r.code == 213) return int.tryParse(r.text.trim());
    return null;
  });

  /// True when [path] exists (file or directory).
  Future<bool> exists(String path) => _run(() async {
    if (_mlst) {
      final r = await _cmd('MLST ${_p(path)}');
      if (r.code == 250) return true;
      if (r.code == 550) return false;
      _mlst = false;
    }
    final s = await _cmd('SIZE ${_p(path)}');
    if (s.code == 213) return true;
    final c = await _cmd('CWD ${_p(path)}');
    return c.ok;
  });

  Future<Uint8List> read(String path) =>
      _run(() => _download('RETR ${_p(path)}'));

  Future<void> write(String path, List<int> bytes) =>
      _run(() => _upload('STOR ${_p(path)}', bytes));

  Future<void> mkdir(String path) => _run(() async {
    final r = await _cmd('MKD ${_p(path)}');
    if (!r.ok) throw _fail(r, 'Create folder');
  });

  Future<void> deleteFile(String path) => _run(() async {
    final r = await _cmd('DELE ${_p(path)}');
    if (!r.ok) throw _fail(r, 'Delete');
  });

  Future<void> rmdir(String path) => _run(() async {
    final r = await _cmd('RMD ${_p(path)}');
    if (!r.ok) throw _fail(r, 'Delete folder');
  });

  Future<void> rename(String from, String to) => _run(() async {
    var r = await _cmd('RNFR ${_p(from)}');
    if (!r.intermediate) throw _fail(r, 'Rename');
    r = await _cmd('RNTO ${_p(to)}');
    if (!r.ok) throw _fail(r, 'Rename');
  });

  Future<void> noop() => _run(() async {
    await _cmd('NOOP');
  });
}

class _Dropped implements Exception {}
