import 'dart:typed_data';

import 'fs_entry.dart';

/// The seam every storage backend implements (internal, FTP, Termux/SFTP later).
/// All paths are absolute POSIX paths inside the backend.
abstract class FileService {
  String get id;
  String get label;
  String get rootPath;

  Future<List<FsEntry>> list(String path);
  Future<FsEntry?> stat(String path);
  Future<String> readText(String path);
  Future<Uint8List> readBytes(String path);
  Future<void> writeBytes(String path, List<int> bytes);
  Future<void> writeText(String path, String text);
  Future<void> createFile(String path);
  Future<void> createDir(String path);
  Future<void> rename(String from, String to);
  Future<void> delete(String path);

  /// Recursive copy of a file or folder to [to] (which must not exist).
  Future<void> copy(String from, String to);
  Future<void> move(String from, String to);
  Future<bool> exists(String path);

  /// Release connections. Local services do nothing.
  Future<void> close();
}
