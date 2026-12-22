import 'dart:io';

import 'package:flutter/services.dart';

import '../utils/paths.dart';
import 'file_service.dart';
import 'fs_entry.dart';

/// Reports cross-storage copy progress to an Android notification (the
/// termcode/progress channel): a REAL progress bar — the source tree is
/// measured first (a fast stat/list walk), then every landed file adds to
/// the byte count. The notification is removed when the transfer ends or
/// fails. Without an Android side (tests, desktop) every call is a no-op,
/// so copies stay quiet and identical there.
class TransferProgress {
  TransferProgress._();
  static const _ch = MethodChannel('termcode/progress');
  static bool _broken = false;
  static int _seq = 0;

  /// Starts a transfer's notification; -1 when the channel is unavailable.
  static int begin() {
    if (_broken) return -1;
    final id = ++_seq;
    try {
      _ch.invokeMethod('begin', {'id': id});
    } catch (_) {
      _broken = true;
    }
    return id;
  }

  /// [done] = bytes landed so far, [total] = the measured grand total.
  static void update(int id, int done, int total) {
    if (_broken || id < 0) return;
    try {
      _ch.invokeMethod('update', {'id': id, 'done': done, 'total': total});
    } catch (_) {
      _broken = true;
    }
  }

  /// Ends the transfer's notification (finished OR failed: never a
  /// notification left behind on an error).
  static void end(int id) {
    if (_broken || id < 0) return;
    try {
      _ch.invokeMethod('end', {'id': id});
    } catch (_) {
      _broken = true;
    }
  }
}

/// Total bytes of the tree at [path] (files only; the walk itself does not
/// count). Used once, before a copy, to size the progress bar.
Future<int> measureTree(FileService f, String path) async {
  final st = await f.stat(path);
  if (st == null) return 0;
  if (!st.isDir) return st.size ?? 0;
  var total = 0;
  try {
    for (final c in await f.list(path)) {
      total += await measureTree(f, c.path);
    }
  } catch (_) {
    // unreadable subtree: the bar just under-reports, never blocks
  }
  return total;
}

/// Copy a file or folder between any two services (local <-> FTP both
/// ways). Same-service copies delegate to the service's own copy; real
/// cross-storage copies on Android report their actual byte progress.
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
  final id = Platform.isAndroid ? TransferProgress.begin() : -1;
  try {
    final total = id >= 0 ? await measureTree(from, src) : 0;
    final done = _Counter();
    await _copyCounted(from, src, to, dest, id: id, total: total, done: done);
  } finally {
    if (id >= 0) TransferProgress.end(id);
  }
}

class _Counter {
  int bytes = 0;
}

/// The counting copy: recurses like the plain copy, adding every written
/// file's size to the counter and pushing the notification along.
Future<void> _copyCounted(
  FileService from,
  String src,
  FileService to,
  String dest, {
  required int id,
  required int total,
  required _Counter done,
}) async {
  final st = await from.stat(src);
  if (st == null) throw FsException('Source not found.');
  if (st.isDir) {
    await to.createDir(dest);
    for (final c in await from.list(src)) {
      await _copyCounted(
        from,
        c.path,
        to,
        joinPath(dest, c.name),
        id: id,
        total: total,
        done: done,
      );
    }
  } else {
    await to.writeBytes(dest, await from.readBytes(src));
    done.bytes += st.size ?? 0;
    TransferProgress.update(id, done.bytes, total);
  }
}
