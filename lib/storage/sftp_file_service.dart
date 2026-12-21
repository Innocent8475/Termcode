import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';

import 'file_service.dart';
import 'fs_entry.dart';
import 'retry.dart';

/// One SSH connection to a server, shared by the SFTP service.
class SshConnection {
  SshConnection({
    required this.host,
    this.port = 22,
    required this.user,
    this.password = '',
    this.privateKeyPem,
    this.keyPassphrase,
    this.acceptAnyHostKey = true,
    this.hostKeyFingerprint,
    this.onHostKeySeen,
  });

  final String host;
  final int port;
  final String user;
  final String password;
  final String? privateKeyPem;
  final String? keyPassphrase;
  final bool acceptAnyHostKey;
  final String? hostKeyFingerprint;

  /// Called with `SHA256:<base64>` the first time a host is seen (trust on first use).
  final void Function(String fingerprint)? onHostKeySeen;
  bool _keyMismatch = false;

  SSHClient? _client;
  SftpClient? _sftp;
  bool _sftpBroken = false;
  Timer? _keepAlive;
  String? _fingerprintSeen;

  String? get fingerprintSeen => _fingerprintSeen;

  Future<SSHClient> connect() async {
    final existing = _client;
    if (existing != null && !existing.isClosed) return existing;
    if (password.isEmpty && (privateKeyPem == null || privateKeyPem!.isEmpty)) {
      throw FsException(
        'No password or private key saved for $user@$host — open '
        'Connections and add one.',
      );
    }
    final socket = await SSHSocket.connect(
      host,
      port,
      timeout: const Duration(seconds: 15),
    );
    List<SSHKeyPair>? identities;
    if (privateKeyPem != null && privateKeyPem!.contains('PRIVATE KEY')) {
      try {
        identities = SSHKeyPair.fromPem(privateKeyPem!, keyPassphrase);
      } catch (e) {
        throw FsException('Could not read the private key: $e');
      }
    }
    final client = SSHClient(
      socket,
      username: user,
      identities: identities,
      onPasswordRequest: password.isEmpty ? null : () => password,
      // v14: many servers (Termux's sshd with PAM among them) only accept
      // keyboard-interactive and reject the plain "password" method —
      // clients that speak it (Material Files, ssh) connect, we died with
      // "permission denied". Answer the hidden prompts with the saved
      // password, exactly what ssh does for a password login.
      onUserInfoRequest: password.isEmpty
          ? null
          : (req) => answerPrompts(req.prompts, password),
      onVerifyHostKey: _verify,
      keepAliveInterval: const Duration(seconds: 15),
      handshakeTimeout: const Duration(seconds: 15),
      authTimeout: const Duration(seconds: 15),
    );
    try {
      await client.authenticated.timeout(const Duration(seconds: 20));
    } on TimeoutException {
      client.close();
      throw FsException('SSH login to $host timed out.');
    } catch (e) {
      client.close();
      if (_keyMismatch) {
        throw FsException(
          'The host key of $host changed. If the server was reinstalled, open the connection and tap Forget host key.',
        );
      }
      if (_clean(e).contains('authentication methods failed')) {
        throw FsException(
          'Login rejected for $user@$host — check the username, the '
          'password and the key.',
        );
      }
      throw FsException('SSH login failed: ${_clean(e)}');
    }
    _client = client;
    return client;
  }

  bool _verify(String type, Uint8List fingerprint) {
    final seen = utf8Decode(fingerprint);
    _fingerprintSeen = seen;
    _keyMismatch = false;
    final want = hostKeyFingerprint;
    if (want == null || want.isEmpty) {
      onHostKeySeen?.call(seen); // first contact: remember this key
      return true;
    }
    if (seen.replaceAll('=', '') == want.replaceAll('=', '')) return true;
    _keyMismatch = true;
    return acceptAnyHostKey; // a changed key is only accepted when allowed
  }

  static String utf8Decode(Uint8List b) => String.fromCharCodes(b);

  Future<SftpClient> sftp() async {
    if (_sftp != null && !_sftpBroken) return _sftp!;
    final client = await connect();
    try {
      final fresh = await client.sftp();
      _sftp = fresh;
      _sftpBroken = false;
      return fresh;
    } catch (e) {
      throw FsException('SFTP is not available on this server: ${_clean(e)}');
    }
  }

  void markSftpBroken() => _sftpBroken = true;

  void startKeepAlive() {
    _keepAlive ??= Timer.periodic(const Duration(seconds: 30), (_) {
      final c = _client;
      if (c != null && !c.isClosed) {
        c.ping().catchError((_) {});
      }
    });
  }

  Future<void> close() async {
    _keepAlive?.cancel();
    _keepAlive = null;
    try {
      await _sftp?.close();
    } catch (_) {}
    _sftp = null;
    _client?.close();
    _client = null;
  }

  static String _clean(Object e) {
    var m = e.toString();
    if (m.startsWith('Exception: ')) m = m.substring(11);
    return m;
  }

  /// Answers a keyboard-interactive request the way ssh does for a
  /// password login: every hidden prompt gets the password, echoed ones
  /// (usernames and the like) get an empty answer.
  static List<String> answerPrompts(
    List<SSHUserInfoPrompt> prompts,
    String password,
  ) => [
    for (final p in prompts)
      if (!p.echo) password else '',
  ];
}

/// FileService over SFTP (SSH File Transfer Protocol).
class SftpFileService implements FileService {
  SftpFileService(this.connection);

  final SshConnection connection;

  @override
  String get id => 'sftp:${connection.host}:${connection.port}';

  @override
  String get label => '${connection.user}@${connection.host}';

  @override
  String get rootPath => '/';

  Future<T> _run<T>(Future<T> Function(SftpClient sftp) op) async {
    connection.startKeepAlive();
    try {
      final sftp = await connection.sftp();
      return await op(sftp);
    } on FsException {
      rethrow;
    } on SftpStatusError catch (e) {
      throw FsException(_statusMessage(e));
    } on SftpAbortError {
      connection.markSftpBroken();
      rethrow;
    } on SSHError catch (e) {
      connection.close();
      throw FsException('SSH problem: ${SshConnection._clean(e)}');
    } on SocketException catch (e) {
      connection.close();
      throw FsException(
        'Cannot reach ${connection.host}:${connection.port}: '
        '${e.osError?.message ?? e.message}',
      );
    } on TimeoutException {
      connection.close();
      throw FsException('The server did not answer in time.');
    } catch (e) {
      connection.close();
      throw FsException(SshConnection._clean(e));
    }
  }

  String _statusMessage(SftpStatusError e) {
    switch (e.code) {
      case SftpStatusCode.noSuchFile:
        return 'Not found.';
      case SftpStatusCode.permissionDenied:
        return 'Permission denied.';
      case SftpStatusCode.failure:
        return 'Operation failed.';
      case SftpStatusCode.noConnection:
        return 'Not connected.';
      default:
        return e.message.isEmpty ? 'SFTP error ${e.code}.' : e.message;
    }
  }

  @override
  Future<List<FsEntry>> list(String path) => _run((s) async {
    List<SftpName> names;
    var base = path.endsWith('/') ? path : '$path/';
    try {
      names = await s.listdir(path);
    } on SftpStatusError catch (e) {
      // Some servers refuse to list their root ("/") while the user's home
      // is fine — file managers that start at home (Material Files, ssh)
      // simply never notice. Fall back to the home directory for the root
      // only, and only on an explicit permission denied.
      if (path == '/' && e.code == SftpStatusCode.permissionDenied) {
        final home = await s.absolute('.');
        names = await s.listdir(home);
        base = home.endsWith('/') ? home : '$home/';
      } else {
        rethrow;
      }
    }
    final out = <FsEntry>[];
    for (final n in names) {
      if (n.filename == '.' || n.filename == '..') continue;
      var isDir = n.attr.isDirectory || n.longname.startsWith('d');
      final isLink = n.longname.startsWith('l');
      if (isLink && !isDir) {
        // A symlink's readdir attrs describe the LINK, not its target —
        // so a folder reached through a link looks like a file and refuses
        // to open. Follow the link: stat() resolves the target by default.
        try {
          final t = await s.stat('$base${n.filename}');
          isDir = t.isDirectory;
        } catch (_) {
          // broken link: keep it as a file — opening it fails with a
          // clear message instead of silently hiding it
        }
      }
      out.add(
        FsEntry(
          path: '$base${n.filename}',
          name: n.filename,
          isDir: isDir,
          size: n.attr.size,
          isSymlink: isLink,
          modified: n.attr.modifyTime == null
              ? null
              : DateTime.fromMillisecondsSinceEpoch(n.attr.modifyTime! * 1000),
        ),
      );
    }
    out.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return out;
  });

  @override
  Future<FsEntry?> stat(String path) => _run((s) async {
    try {
      final a = await s.stat(path, followLink: false);
      final resolved = a.isSymbolicLink
          ? await s.stat(path) // follows the link
          : a;
      return FsEntry(
        path: path,
        name: path.split('/').last,
        isDir: resolved.isDirectory,
        size: resolved.size,
        isSymlink: a.isSymbolicLink,
        modified: a.modifyTime == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(a.modifyTime! * 1000),
      );
    } on SftpStatusError catch (e) {
      if (e.code == SftpStatusCode.noSuchFile) return null;
      rethrow;
    }
  });

  @override
  Future<Uint8List> readBytes(String path) =>
      withRetry(() => _run((s) async {
        final f = await s.open(path, mode: SftpFileOpenMode.read);
        try {
          final data = await f.readBytes();
          return Uint8List.fromList(data);
        } finally {
          await f.close();
        }
      }));

  @override
  Future<String> readText(String path) async {
    final b = await readBytes(path);
    try {
      return utf8.decode(b);
    } on FormatException {
      throw const FormatException('This file is not UTF-8 text.');
    }
  }

  @override
  Future<void> writeBytes(String path, List<int> bytes) =>
      withRetry(() => _run((s) async {
        final f = await s.open(
          path,
          mode:
              SftpFileOpenMode.write |
              SftpFileOpenMode.create |
              SftpFileOpenMode.truncate,
        );
        try {
          await f.writeBytes(Uint8List.fromList(bytes));
        } finally {
          await f.close();
        }
      }));

  @override
  Future<void> writeText(String path, String text) =>
      writeBytes(path, utf8.encode(text));

  @override
  Future<void> createFile(String path) => writeBytes(path, const []);

  @override
  Future<void> createDir(String path) => _run((s) async {
    final parts = path.split('/').where((p) => p.isNotEmpty).toList();
    var cur = '';
    for (final p in parts) {
      cur = '$cur/$p';
      try {
        await s.stat(cur);
      } on SftpStatusError catch (e) {
        if (e.code == SftpStatusCode.noSuchFile) {
          await s.mkdir(cur);
        } else {
          rethrow;
        }
      }
    }
  });

  @override
  Future<void> rename(String from, String to) => _run((s) async {
    await s.rename(from, to);
  });

  @override
  Future<void> move(String from, String to) => rename(from, to);

  @override
  Future<void> delete(String path) => _run((s) async {
    final st = await stat(path);
    if (st == null) return;
    if (st.isDir) {
      for (final child in await list(path)) {
        await delete(child.path);
      }
      await s.rmdir(path);
    } else {
      await s.remove(path);
    }
  });

  @override
  Future<void> copy(String from, String to) async {
    final st = await stat(from);
    if (st == null) throw FsException('Source not found.');
    if (st.isDir) {
      await createDir(to);
      for (final child in await list(from)) {
        await copy(
          child.path,
          to.endsWith('/') ? '$to${child.name}' : '$to/${child.name}',
        );
      }
    } else {
      await writeBytes(to, await readBytes(from));
    }
  }

  @override
  Future<bool> exists(String path) async {
    return await stat(path) != null;
  }

  @override
  Future<void> close() => connection.close();
}
