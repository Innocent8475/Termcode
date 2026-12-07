import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';

// ------------------------------------------------------------------ pkt-line

const kFlushPkt = '0000';

Uint8List pktLineBytes(List<int> payload) {
  final len = payload.length + 4;
  return Uint8List.fromList([
    ...ascii.encode(len.toRadixString(16).padLeft(4, '0').toUpperCase()),
    ...payload,
  ]);
}

Uint8List pktLine(String s) => pktLineBytes(utf8.encode(s));

class PktReader {
  PktReader(this.data);
  Uint8List data;
  int pos = 0;

  bool get atEnd => pos >= data.length;

  /// Returns null on flush-pkt, an empty buffer for a delim-pkt.
  Uint8List? read() {
    if (pos + 4 > data.length) {
      pos = data.length;
      return null;
    }
    final lenHex = ascii.decode(data.sublist(pos, pos + 4));
    final len = int.tryParse(lenHex, radix: 16);
    if (len == null) throw FormatException('bad pkt-line "$lenHex"');
    if (len == 0) {
      pos += 4;
      return null; // flush
    }
    if (len < 4 || pos + len > data.length) {
      throw FormatException('truncated pkt-line "$lenHex"');
    }
    final out = Uint8List.sublistView(data, pos + 4, pos + len);
    pos += len;
    return out;
  }
}

/// Splits a fetch response: ACK/NAK pkt-lines first, then the raw pack.
/// Servers may emit several ACK lines (one per common "have"); the pack
/// follows immediately, with no flush-pkt in between.
(String, Uint8List) splitFetchResponse(Uint8List body) {
  var pos = 0;
  var ack = '';
  while (pos + 4 <= body.length) {
    final hexLen = ascii.decode(body.sublist(pos, pos + 4), allowInvalid: true);
    final len = int.tryParse(hexLen, radix: 16);
    if (len == null) {
      // not a pkt-line anymore: the pack starts here
      if (body.length - pos > 4 && body[pos] == 0x50 && body[pos + 1] == 0x41) {
        return (ack, Uint8List.sublistView(body, pos));
      }
      throw GitNetworkError('Unexpected data in server response.');
    }
    if (len == 0) {
      pos += 4; // flush
      continue;
    }
    if (len < 4 || pos + len > body.length) {
      throw GitNetworkError('Truncated server response.');
    }
    final s = utf8
        .decode(body.sublist(pos + 4, pos + len), allowMalformed: true)
        .trimRight();
    pos += len;
    if (s.startsWith('ACK') || s.startsWith('NAK')) {
      ack = s;
      continue;
    }
    // "shallow ..." etc: keep scanning
  }
  return (ack, Uint8List.sublistView(body, body.length));
}

/// Parses receive-pack status lines. Returns per-ref results.
class PushStatus {
  PushStatus(this.unpacked, this.results);
  final String unpacked; // "ok" or error
  final Map<String, String> results; // ref -> "ok" or error
  bool get allOk => unpacked == 'ok' && results.values.every((v) => v == 'ok');
}

PushStatus parsePushResponse(Uint8List body) {
  final r = PktReader(body);
  var unpacked = '';
  final results = <String, String>{};
  while (!r.atEnd) {
    final line = r.read();
    if (line == null) continue;
    final s = utf8.decode(line, allowMalformed: true).trimRight();
    if (s.startsWith('unpack ')) {
      unpacked = s.substring(7);
    } else if (s.startsWith('ok ')) {
      results[s.substring(3)] = 'ok';
    } else if (s.startsWith('ng ')) {
      final rest = s.substring(3);
      final sp = rest.indexOf(' ');
      results[rest.substring(0, sp < 0 ? rest.length : sp)] = sp < 0
          ? 'failed'
          : rest.substring(sp + 1);
    }
  }
  return PushStatus(unpacked, results);
}

// ------------------------------------------------------------------- auth

class GitAuth {
  GitAuth({
    this.username,
    this.password,
    this.privateKeyPem,
    this.keyPassphrase,
    this.acceptBadCert = false,
    this.acceptAnyHostKey = true,
    this.hostKeyFingerprint,
  });
  final String? username;
  final String? password;
  final String? privateKeyPem;
  final String? keyPassphrase;
  final bool acceptBadCert;
  final bool acceptAnyHostKey;

  /// `SHA256:<base64>` as printed by ssh-keygen -l. Null: accept any.
  final String? hostKeyFingerprint;
}

// -------------------------------------------------------------------- urls

class GitUrl {
  GitUrl.http(this.httpUrl, {this.auth})
    : isHttp = true,
      host = '',
      port = 0,
      path = '',
      user = null;

  GitUrl.ssh({
    required this.host,
    required this.port,
    required this.path,
    this.auth,
    this.user,
  }) : isHttp = false,
       httpUrl = '';

  final bool isHttp;
  final String httpUrl;
  final String host;
  final int port;
  final String path;
  final String? user;
  final GitAuth? auth;

  static GitUrl parse(String url, {GitAuth? auth}) {
    if (url.startsWith('http://') || url.startsWith('https://')) {
      return GitUrl.http(url, auth: auth);
    }
    if (url.startsWith('ssh://')) {
      var rest = url.substring('ssh://'.length);
      String? user;
      final at = rest.indexOf('@');
      if (at > 0) {
        user = rest.substring(0, at);
        rest = rest.substring(at + 1);
      }
      var port = 22;
      var hostpart = rest;
      var path = '';
      final slash = rest.indexOf('/');
      if (slash >= 0) {
        hostpart = rest.substring(0, slash);
        // keep the leading "/": git servers need absolute paths
        path = rest.substring(slash);
      } else {
        final colon = rest.indexOf(':');
        if (colon >= 0) {
          hostpart = rest.substring(0, colon);
          path = rest.substring(colon + 1);
        }
      }
      final colon = hostpart.indexOf(':');
      if (colon > 0) {
        port = int.tryParse(hostpart.substring(colon + 1)) ?? 22;
        hostpart = hostpart.substring(0, colon);
      }
      while (path.endsWith('/')) {
        path = path.substring(0, path.length - 1);
      }
      return GitUrl.ssh(
        host: hostpart,
        port: port,
        path: path,
        auth: auth,
        user: user,
      );
    }
    // scp style: git@github.com:owner/repo.git
    final m = RegExp(r'^([^@/:]+)@([^:]+):(.+)$').firstMatch(url);
    if (m != null) {
      return GitUrl.ssh(
        host: m.group(2)!,
        port: 22,
        path: m.group(3)!,
        auth: auth,
        user: m.group(1),
      );
    }
    throw FormatException(
      'Unsupported git URL: $url (use https://…, ssh://user@host:port/path or git@host:path)',
    );
  }

  /// Strips a trailing "/.git" etc. for display.
  String get displayName {
    if (isHttp) return httpUrl;
    return '$host/$path';
  }

  @override
  String toString() =>
      isHttp ? httpUrl : 'ssh://${user ?? 'git'}@$host:$port/$path';
}

// ---------------------------------------------------------- ref advertisement

class RemoteRef {
  RemoteRef(this.sha, this.name);
  final String sha;
  final String name;
}

class RefAdvertisement {
  RefAdvertisement(this.refs, this.capabilities);
  final List<RemoteRef> refs;
  final Set<String> capabilities;

  String? get head {
    for (final r in refs) {
      if (r.name == 'HEAD') return r.sha;
    }
    return null;
  }
}

RefAdvertisement parseAdvertisement(Uint8List data) {
  final caps = <String>{};
  final refs = <RemoteRef>[];
  final r = PktReader(data);
  var first = true;
  while (!r.atEnd) {
    final line = r.read();
    if (line == null) continue;
    var s = utf8.decode(line, allowMalformed: true).trimRight();
    if (s.startsWith('version ')) continue; // v2 line, unused
    if (s.startsWith('#')) continue;
    final nul = s.indexOf('\x00');
    if (nul >= 0) {
      caps.addAll(s.substring(nul + 1).split(' ').where((c) => c.isNotEmpty));
      s = s.substring(0, nul);
    }
    final sp = s.indexOf(' ');
    if (sp < 40) continue;
    final sha = s.substring(0, sp);
    var name = s.substring(sp + 1).trim();
    if (first && name == 'capabilities^{}') {
      first = false;
      continue;
    }
    first = false;
    if (name.isNotEmpty && RegExp(r'^[0-9a-f]{40}$').hasMatch(sha)) {
      refs.add(RemoteRef(sha, name));
    }
  }
  return RefAdvertisement(refs, caps);
}

// -------------------------------------------------------------------- session

/// One server conversation: advertisement + one request/response exchange.
/// Works for HTTPS (two HTTP calls, stateless-rpc) and SSH (classic
/// exec flow: advertisement, request on stdin, response until EOF).
abstract class GitSession {
  static GitSession open(GitUrl url) =>
      url.isHttp ? HttpGitSession(url) : SshGitSession(url);

  Future<RefAdvertisement> startUploadPack();
  Future<RefAdvertisement> startReceivePack();

  /// [request] for upload-pack: want/flush/have/done. For receive-pack:
  /// command pkt-lines + flush + raw pack. Returns the full response body.
  Future<Uint8List> send(Uint8List request);

  Future<void> close();
}

class GitNetworkError implements Exception {
  GitNetworkError(this.message);
  final String message;
  @override
  String toString() => message;
}

// ---------------------------------------------------------------------- http

class HttpGitSession implements GitSession {
  HttpGitSession(this.url);
  final GitUrl url;

  RefAdvertisement? _adv;
  String _service = '';
  HttpClient? _client;

  HttpClient get _http => _client ??= HttpClient()
    ..connectionTimeout = const Duration(seconds: 20)
    ..badCertificateCallback = url.auth?.acceptBadCert == true
        ? (cert, host, port) => true
        : null;

  String get _base {
    var u = url.httpUrl;
    while (u.endsWith('/')) {
      u = u.substring(0, u.length - 1);
    }
    return u;
  }

  Map<String, String> get _headers {
    final h = <String, String>{'User-Agent': 'git/2.43.0 (TermCode)'};
    final a = url.auth;
    if (a != null && (a.username != null || a.password != null)) {
      final token = base64Encode(
        utf8.encode('${a.username ?? 'git'}:${a.password ?? ''}'),
      );
      h['Authorization'] = 'Basic $token';
    }
    return h;
  }

  @override
  Future<RefAdvertisement> startUploadPack() => _advertise('git-upload-pack');

  @override
  Future<RefAdvertisement> startReceivePack() => _advertise('git-receive-pack');

  Future<RefAdvertisement> _advertise(String service) async {
    _service = service;
    final req = await _http.getUrl(
      Uri.parse('$_base/info/refs?service=$service'),
    );
    _headers.forEach(req.headers.set);
    final res = await req.close();
    final body = await _collect(res);
    if (res.statusCode != 200) {
      throw GitNetworkError(
        'HTTP ${res.statusCode} fetching refs'
        '${res.statusCode == 401 ? ' (login failed or missing)' : ''}.',
      );
    }
    if (body.length < 9) {
      throw GitNetworkError('Not a git repository (no smart HTTP response).');
    }
    _adv = parseAdvertisement(body);
    return _adv!;
  }

  @override
  Future<Uint8List> send(Uint8List request) async {
    final service = _service.isEmpty ? 'git-upload-pack' : _service;
    final req = await _http.postUrl(Uri.parse('$_base/$service'));
    _headers.forEach(req.headers.set);
    req.headers.set('Content-Type', 'application/x-$service-request');
    req.headers.set('Accept', 'application/x-$service-result');
    // CGI git servers need a fixed length (chunked input is not supported)
    req.contentLength = request.length;
    req.add(request);
    final res = await req.close();
    final body = await _collect(res);
    if (res.statusCode != 200) {
      throw GitNetworkError('HTTP ${res.statusCode} during $service.');
    }
    return body;
  }

  Future<Uint8List> _collect(HttpClientResponse res) async {
    final b = BytesBuilder(copy: false);
    await for (final chunk in res) {
      b.add(chunk);
    }
    return b.takeBytes();
  }

  @override
  Future<void> close() async {
    _client?.close();
    _client = null;
  }
}

// ----------------------------------------------------------------------- ssh

/// Byte pipe fed by one subscription on the session stdout. Data is kept
/// until consumed; [readPos] tracks how much was read.
class _SshPipe {
  final _buf = BytesBuilder(copy: false);
  final _waiters = <Completer<void>>[];
  bool closed = false;
  int readPos = 0;

  void add(List<int> d) {
    _buf.add(d);
    _wake();
  }

  void close() {
    closed = true;
    _wake();
  }

  void _wake() {
    final ws = List.of(_waiters);
    _waiters.clear();
    for (final w in ws) {
      if (!w.isCompleted) w.complete();
    }
  }

  Uint8List get all => _buf.toBytes();

  int get unreadLength => all.length - readPos;

  Uint8List readAll() {
    final d = all;
    final out = Uint8List.sublistView(d, readPos);
    readPos = d.length;
    return out;
  }

  /// Resolves when unread data grows past [currentLength] or the stream ends.
  Future<void> wait(int currentLength) {
    if (closed || unreadLength > currentLength) return Future.value();
    final c = Completer<void>();
    _waiters.add(c);
    return c.future;
  }
}

class SshGitSession implements GitSession {
  SshGitSession(this.url);
  final GitUrl url;

  SSHClient? _client;
  SSHSession? _session;
  _SshPipe? _pipe;

  Future<SSHClient> _connect() async {
    final existing = _client;
    if (existing != null && !existing.isClosed) return existing;
    final a = url.auth;
    final socket = await SSHSocket.connect(
      url.host,
      url.port,
      timeout: const Duration(seconds: 20),
    );
    List<SSHKeyPair>? identities;
    if (a?.privateKeyPem != null && a!.privateKeyPem!.contains('PRIVATE KEY')) {
      try {
        identities = SSHKeyPair.fromPem(a.privateKeyPem!, a.keyPassphrase);
      } catch (e) {
        throw GitNetworkError('Could not read the private key: $e');
      }
    }
    final client = SSHClient(
      socket,
      username: url.user ?? a?.username ?? 'git',
      identities: identities,
      onPasswordRequest: (a?.password == null && identities != null)
          ? null
          : () => a!.password ?? '',
      onVerifyHostKey: _verifyHostKey,
      keepAliveInterval: const Duration(seconds: 15),
      handshakeTimeout: const Duration(seconds: 20),
      authTimeout: const Duration(seconds: 20),
    );
    try {
      await client.authenticated.timeout(const Duration(seconds: 25));
    } on TimeoutException {
      client.close();
      throw GitNetworkError('SSH login to ${url.host} timed out.');
    } catch (e) {
      client.close();
      throw GitNetworkError('SSH login failed: $e');
    }
    _client = client;
    return client;
  }

  bool _verifyHostKey(String type, Uint8List fingerprint) {
    final want = url.auth?.hostKeyFingerprint;
    if (want == null || want.isEmpty) return url.auth?.acceptAnyHostKey ?? true;
    final got = utf8.decode(fingerprint, allowMalformed: true);
    return got.replaceAll('=', '') == want.replaceAll('=', '');
  }

  String _quote(String p) => p.replaceAll("'", "'\\''");

  Future<void> _exec(String service) async {
    final c = await _connect();
    final path = url.path;
    // classic SSH flow: advertisement first, then request on stdin
    final p = path.startsWith('/') || path.isEmpty ? path : '/$path';
    final cmd = p.isEmpty ? service : '$service \'${_quote(p)}\'';
    final s = await c.execute(cmd);
    final pipe = _SshPipe();
    s.stdout.listen(
      pipe.add,
      onError: (Object e) => pipe.close(),
      onDone: pipe.close,
    );
    _pipe = pipe;
    _session = s;
  }

  @override
  Future<RefAdvertisement> startUploadPack() => _advertise('git-upload-pack');

  @override
  Future<RefAdvertisement> startReceivePack() => _advertise('git-receive-pack');

  /// dartssh2 reports "channel closed" noise as unhandled zone errors once
  /// the server ends the session while stdin is still piping; the response
  /// itself is collected by the pipe listeners, so those errors are dropped.
  Future<T> _guard<T>(Future<T> Function() body) {
    return runZonedGuarded<Future<T>>(() => body(), (e, st) {})!;
  }

  Future<RefAdvertisement> _advertise(String service) => _guard(() async {
    await _exec(service);
    return _readAdvertisement();
  });

  /// Reads the ref advertisement (refs then flush-pkt) from the pipe.
  Future<RefAdvertisement> _readAdvertisement() async {
    final pipe = _pipe!;
    final deadline = DateTime.now().add(const Duration(seconds: 30));
    while (true) {
      final end = _advertisementEnd(pipe.all, pipe.readPos);
      if (end > 0) {
        final advBytes = Uint8List.sublistView(pipe.all, pipe.readPos, end);
        pipe.readPos = end;
        return parseAdvertisement(advBytes);
      }
      if (pipe.closed) {
        throw GitNetworkError(
          'The git server closed the connection'
          '${pipe.unreadLength == 0 ? ' before sending any refs.' : '.'}',
        );
      }
      final left = deadline.difference(DateTime.now());
      if (left.isNegative) {
        throw GitNetworkError('The git server did not send any refs.');
      }
      await pipe.wait(pipe.unreadLength).timeout(left, onTimeout: () {});
    }
  }

  /// Offset just past the advertisement flush-pkt, or 0 when incomplete.
  static int _advertisementEnd(Uint8List data, int start) {
    var pos = start;
    var sawRef = false;
    while (pos + 4 <= data.length) {
      final hexLen = String.fromCharCodes(data.sublist(pos, pos + 4));
      final len = int.tryParse(hexLen, radix: 16);
      if (len == null) return 0; // garbage: wait for more
      if (len == 0) {
        return sawRef ? pos + 4 : pos + 4; // flush ends the advertisement
      }
      if (len < 4 || pos + len > data.length) return 0; // truncated
      sawRef = true;
      pos += len;
    }
    return 0;
  }

  @override
  Future<Uint8List> send(Uint8List request) => _guard(() async {
    final s = _session;
    if (s == null) throw StateError('startUploadPack/startReceivePack first');
    s.stdin.add(request);
    // git reads the request until its end marker, so no stdin EOF is
    // needed; closing stdin would tear down the whole channel in dartssh2.
    final pipe = _pipe!;
    while (!pipe.closed) {
      await pipe.wait(pipe.unreadLength);
    }
    return pipe.readAll();
  });

  @override
  Future<void> close() async {
    _client?.close();
    _client = null;
  }
}

// ----------------------------------------------------------------------- ssh
