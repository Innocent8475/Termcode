import '../utils/paths.dart';
import 'file_service.dart';
import 'fs_entry.dart';

/// Copy a file or folder between any two services (local <-> FTP both ways).
Future<void> copyAcross(
  FileService from,
  String src,
  FileService to,
  String dest,
) async {
  if (identical(from, to)) {
    await from.copy(src, dest);
    return;
  }
  final st = await from.stat(src);
  if (st == null) throw FsException('Source not found.');
  if (st.isDir) {
    await to.createDir(dest);
    for (final c in await from.list(src)) {
      await copyAcross(from, c.path, to, joinPath(dest, c.name));
    }
  } else {
    await to.writeBytes(dest, await from.readBytes(src));
  }
}
