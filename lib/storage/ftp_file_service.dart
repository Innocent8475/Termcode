import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'file_service.dart';
import 'fs_entry.dart';
import 'ftp_client.dart';
import 'models.dart';
import '../utils/paths.dart';
import 'retry.dart';

/// FileService backed by [FtpClient]. Same surface as local storage, so the
/// whole editor works on a remote folder.
class FtpFileService implements FileService {
  FtpFileService(this.connection)
    : _client = FtpClient(
        host: connection.host,
        port: connection.port,
        user: connection.user,
        password: connection.password,
        security: switch (connection.kind) {
          RemoteKind.ftp => FtpSecurity.plain,
          RemoteKind.ftpsExplicit => FtpSecurity.explicit,
          RemoteKind.ftpsImplicit => FtpSecurity.implicit,
          _ => FtpSecurity.plain,
        },
        acceptBadCertificate: connection.acceptBadCertificate,
      );

  final FtpConnection connection;
  final FtpClient _client;
  Timer? _keepAlive;

  @override
  String get id => 'ftp:${connection.id}';
  @override
  String get label => connection.name;
  @override
  String get rootPath =>
      connection.rootPath.isEmpty ? '/' : connection.rootPath;

  Future<void> connect() async {
    await _client.connect();
    _keepAlive ??= Timer.periodic(const Duration(seconds: 45), (_) {
      _client.noop().catchError((_) {});
    });
  }

  @override
  Future<List<FsEntry>> list(String path) async {
    await connect();
    return _client.list(path);
  }

  @override
  Future<FsEntry?> stat(String path) async {
    await connect();
    if (!await _client.exists(path)) return null;
    final parent = dirName(path);
    try {
      final siblings = await _client.list(parent);
      for (final e in siblings) {
        if (e.path == path || e.name == baseName(path)) return e;
      }
    } catch (_) {}
    return FsEntry(
      path: path,
      name: baseName(path),
      isDir: false,
      size: await _client.size(path),
    );
  }

  @override
  Future<String> readText(String path) async {
    final b = await readBytes(path);
    try {
      return utf8.decode(b);
    } on FormatException {
      throw FsException('This file is not UTF-8 text.');
    }
  }

  @override
  Future<Uint8List> readBytes(String path) =>
      withRetry(() async {
        await connect();
        return _client.read(path);
      });

  @override
  Future<void> writeText(String path, String text) =>
      writeBytes(path, utf8.encode(text));

  @override
  Future<void> writeBytes(String path, List<int> bytes) =>
      withRetry(() async {
        await connect();
        await _client.write(path, bytes);
      });

  @override
  Future<void> createFile(String path) => writeBytes(path, const []);

  @override
  Future<void> createDir(String path) async {
    await connect();
    // create missing parents, like `mkdir -p`
    final parts = path.split('/').where((p) => p.isNotEmpty).toList();
    var cur = '';
    for (var i = 0; i < parts.length; i++) {
      cur = '$cur/${parts[i]}';
      if (i < parts.length - 1 && await _client.exists(cur)) continue;
      if (i == parts.length - 1) {
        await _client.mkdir(cur);
      } else {
        try {
          await _client.mkdir(cur);
        } on FsException {
          // already there or not allowed: the last mkdir reports real errors
        }
      }
    }
  }

  @override
  Future<void> rename(String from, String to) async {
    await connect();
    await _client.rename(from, to);
  }

  @override
  Future<void> move(String from, String to) => rename(from, to);

  @override
  Future<void> delete(String path) async {
    await connect();
    final st = await stat(path);
    if (st == null) return;
    if (!st.isDir) {
      await _client.deleteFile(path);
      return;
    }
    for (final c in await _client.list(path)) {
      await delete(c.path);
    }
    await _client.rmdir(path);
  }

  @override
  Future<void> copy(String from, String to) async {
    final st = await stat(from);
    if (st == null) throw FsException('Source not found.');
    if (st.isDir) {
      await createDir(to);
      for (final c in await _client.list(from)) {
        await copy(c.path, joinPath(to, c.name));
      }
    } else {
      await writeBytes(to, await readBytes(from));
    }
  }

  @override
  Future<bool> exists(String path) async {
    await connect();
    return _client.exists(path);
  }

  @override
  Future<void> close() async {
    _keepAlive?.cancel();
    _keepAlive = null;
    await _client.disconnect();
  }
}
