import 'dart:io';
import 'dart:typed_data';

import 'fs_entry.dart';
import 'file_service.dart';
import '../utils/paths.dart';

/// Real device storage through dart:io. The default instance is the shared
/// internal storage (needs storage permission); rooted at the Ubuntu
/// container home it needs no permission at all (app-private files).
class LocalFileService implements FileService {
  LocalFileService({
    this.rootPath = '/storage/emulated/0',
    this.id = 'internal',
    this.label = 'Internal storage',
  });

  @override
  final String rootPath;
  @override
  final String id;
  @override
  final String label;

  @override
  Future<List<FsEntry>> list(String path) async {
    try {
      final out = <FsEntry>[];
      await for (final e in Directory(path).list(followLinks: false)) {
        final name = baseName(e.path);
        if (e is Directory) {
          out.add(FsEntry(path: e.path, name: name, isDir: true));
        } else if (e is Link) {
          // Symlinks must be visible too (Ubuntu is full of them). Broken
          // links count as files: opening them fails with a clear message
          // instead of silently hiding them.
          final resolved = FileSystemEntity.typeSync(e.path);
          out.add(
            FsEntry(
              path: e.path,
              name: name,
              isDir: resolved == FileSystemEntityType.directory,
              isSymlink: true,
            ),
          );
        } else if (e is File) {
          int? size;
          DateTime? mod;
          try {
            final st = await e.stat();
            size = st.size;
            mod = st.modified;
          } catch (_) {}
          out.add(
            FsEntry(
              path: e.path,
              name: name,
              isDir: false,
              size: size,
              modified: mod,
            ),
          );
        }
      }
      return out;
    } on FileSystemException catch (e) {
      throw FsException(_friendly(e, path));
    }
  }

  String _friendly(FileSystemException e, String path) {
    final os = e.osError?.errorCode;
    if (os == 13 || os == 1) {
      return 'Android does not let apps write here — allow "All files '
          'access" for TermCode in the system settings, then try again.';
    }
    if (os == 2) return 'This folder no longer exists.';
    return e.osError?.message ?? e.message;
  }

  @override
  Future<FsEntry?> stat(String path) async {
    final st = await FileStat.stat(path);
    if (st.type == FileSystemEntityType.notFound) return null;
    return FsEntry(
      path: path,
      name: baseName(path),
      isDir: st.type == FileSystemEntityType.directory,
      size: st.size,
      modified: st.modified,
    );
  }

  @override
  Future<String> readText(String path) async {
    try {
      return await File(path).readAsString();
    } on FileSystemException catch (e) {
      throw FsException(_friendly(e, path));
    } on FormatException {
      throw FsException('This file is not UTF-8 text.');
    }
  }

  @override
  Future<Uint8List> readBytes(String path) async {
    try {
      return await File(path).readAsBytes();
    } on FileSystemException catch (e) {
      throw FsException(_friendly(e, path));
    }
  }

  @override
  Future<void> writeBytes(String path, List<int> bytes) async {
    try {
      await File(path).writeAsBytes(bytes, flush: true);
    } on FileSystemException catch (e) {
      throw FsException(_friendly(e, path));
    }
  }

  @override
  Future<void> close() async {}

  @override
  Future<void> writeText(String path, String text) async {
    try {
      await File(path).writeAsString(text, flush: true);
    } on FileSystemException catch (e) {
      throw FsException(_friendly(e, path));
    }
  }

  @override
  Future<void> createFile(String path) async {
    try {
      await File(path).create(recursive: true);
    } on FileSystemException catch (e) {
      throw FsException(_friendly(e, path));
    }
  }

  @override
  Future<void> createDir(String path) async {
    try {
      await Directory(path).create(recursive: true);
    } on FileSystemException catch (e) {
      throw FsException(_friendly(e, path));
    }
  }

  @override
  Future<void> rename(String from, String to) async {
    try {
      final t = await FileSystemEntity.type(from);
      if (t == FileSystemEntityType.directory) {
        await Directory(from).rename(to);
      } else {
        await File(from).rename(to);
      }
    } on FileSystemException catch (e) {
      throw FsException(_friendly(e, from));
    }
  }

  @override
  Future<void> delete(String path) async {
    try {
      final t = await FileSystemEntity.type(path);
      if (t == FileSystemEntityType.directory) {
        await Directory(path).delete(recursive: true);
      } else {
        await File(path).delete();
      }
    } on FileSystemException catch (e) {
      throw FsException(_friendly(e, path));
    }
  }

  @override
  Future<void> copy(String from, String to) async {
    try {
      final t = await FileSystemEntity.type(from);
      if (t == FileSystemEntityType.directory) {
        await Directory(to).create(recursive: true);
        await for (final e in Directory(from).list(followLinks: false)) {
          await copy(e.path, joinPath(to, baseName(e.path)));
        }
      } else {
        await File(from).copy(to);
      }
    } on FileSystemException catch (e) {
      throw FsException(_friendly(e, from));
    }
  }

  @override
  Future<void> move(String from, String to) async {
    try {
      await rename(from, to);
    } on FsException {
      // rename fails across volumes: copy then delete
      await copy(from, to);
      await delete(from);
    }
  }

  @override
  Future<bool> exists(String path) async =>
      await FileSystemEntity.type(path) != FileSystemEntityType.notFound;
}
