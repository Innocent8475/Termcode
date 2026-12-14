import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// One row of .git/index (v2).
class IndexEntry {
  IndexEntry({
    required this.ctimeSec,
    required this.ctimeNsec,
    required this.mtimeSec,
    required this.mtimeNsec,
    required this.dev,
    required this.ino,
    required this.mode,
    required this.uid,
    required this.gid,
    required this.size,
    required this.sha,
    required this.flags,
    required this.path,
  });

  factory IndexEntry.fromFile(
    String absPath,
    String relPath,
    String sha,
    int mode,
  ) {
    final st = FileStat.statSync(absPath);
    // Android storage: stat fields like dev/ino may be 0. Fine.
    return IndexEntry(
      ctimeSec: st.changed.millisecondsSinceEpoch ~/ 1000,
      ctimeNsec: 0,
      mtimeSec: st.modified.millisecondsSinceEpoch ~/ 1000,
      mtimeNsec: 0,
      dev: 0,
      ino: 0,
      mode: mode,
      uid: 0,
      gid: 0,
      size: st.size,
      sha: sha,
      flags: 0,
      path: relPath,
    );
  }

  factory IndexEntry.synthetic(String relPath, String sha, int mode) =>
      IndexEntry(
        ctimeSec: 0,
        ctimeNsec: 0,
        mtimeSec: 0,
        mtimeNsec: 0,
        dev: 0,
        ino: 0,
        mode: mode,
        uid: 0,
        gid: 0,
        size: 0,
        sha: sha,
        flags: 0,
        path: relPath,
      );

  int ctimeSec, ctimeNsec, mtimeSec, mtimeNsec, dev, ino, mode, uid, gid, size;
  String sha;
  int flags;
  String path;

  int get stage => (flags >> 12) & 0x3;

  bool get isSymlink => (mode & 0xF000) == 0xA000;
}

/// Reader/writer for the .git/index staging file (format v2, no extensions).
class GitIndex {
  GitIndex(this.gitDir) {
    _load();
  }

  final String gitDir;
  final List<IndexEntry> entries = [];

  static const _sig = [0x44, 0x49, 0x52, 0x43]; // "DIRC"

  void _load() {
    entries.clear();
    final f = File('$gitDir/index');
    if (!f.existsSync()) return;
    final data = f.readAsBytesSync();
    if (data.length < 12) return;
    if (data[0] != _sig[0] ||
        data[1] != _sig[1] ||
        data[2] != _sig[2] ||
        data[3] != _sig[3]) {
      throw const FormatException('unsupported .git/index signature');
    }
    final version = _u32(data, 4);
    if (version != 2) {
      throw FormatException(
        'unsupported .git/index version $version (v2 only)',
      );
    }
    final count = _u32(data, 8);
    var i = 12;
    for (var n = 0; n < count; n++) {
      final start = i;
      final ctimeSec = _u32(data, i);
      final ctimeNsec = _u32(data, i + 4);
      final mtimeSec = _u32(data, i + 8);
      final mtimeNsec = _u32(data, i + 12);
      final dev = _u32(data, i + 16);
      final ino = _u32(data, i + 20);
      final mode = _u32(data, i + 24);
      final uid = _u32(data, i + 28);
      final gid = _u32(data, i + 32);
      final size = _u32(data, i + 36);
      final sha = data
          .sublist(i + 40, i + 60)
          .map((b) => b.toRadixString(16).padLeft(2, '0'))
          .join();
      final flags = _u16(data, i + 60);
      final pathLen = flags & 0xFFF;
      var pathEnd = i + 62 + pathLen;
      if (pathLen == 0xFFF) {
        // v3+ pathlen escape; also v4 has varint. v2 keeps flags small.
        pathEnd = data.indexOf(0, i + 62);
      }
      final path = utf8.decode(
        data.sublist(i + 62, pathEnd),
        allowMalformed: true,
      );
      entries.add(
        IndexEntry(
          ctimeSec: ctimeSec,
          ctimeNsec: ctimeNsec,
          mtimeSec: mtimeSec,
          mtimeNsec: mtimeNsec,
          dev: dev,
          ino: ino,
          mode: mode,
          uid: uid,
          gid: gid,
          size: size,
          sha: sha,
          flags: flags,
          path: path,
        ),
      );
      // entry size padded to 8 bytes (with at least one NUL terminator)
      var len = pathEnd + 1 - start;
      if (len % 8 != 0) len += 8 - (len % 8);
      i = start + len;
    }
    // (extensions + trailing sha are ignored on read)
  }

  static int _u32(Uint8List d, int o) =>
      ByteData.sublistView(d).getUint32(o, Endian.big);
  static int _u16(Uint8List d, int o) =>
      ByteData.sublistView(d).getUint16(o, Endian.big);

  IndexEntry? find(String path) {
    for (final e in entries) {
      if (e.path == path) return e;
    }
    return null;
  }

  void upsert(IndexEntry e) {
    final i = entries.indexWhere((x) => x.path == e.path);
    if (i >= 0) {
      entries[i] = e;
    } else {
      entries.add(e);
      entries.sort((a, b) => a.path.compareTo(b.path));
    }
  }

  void removePath(String path) =>
      entries.removeWhere((e) => e.path == path || e.path.startsWith('$path/'));

  void clear() => entries.clear();

  void save() {
    entries.sort((a, b) => a.path.compareTo(b.path));
    final b = BytesBuilder(copy: false);
    final head = ByteData(12);
    head.setUint32(0, 0x44495243, Endian.big); // DIRC
    head.setUint32(4, 2, Endian.big);
    head.setUint32(8, entries.length, Endian.big);
    b.add(head.buffer.asUint8List());
    for (final e in entries) {
      final eb = BytesBuilder(copy: false);
      final d = ByteData(40);
      d.setUint32(0, e.ctimeSec & 0xFFFFFFFF, Endian.big);
      d.setUint32(4, e.ctimeNsec & 0xFFFFFFFF, Endian.big);
      d.setUint32(8, e.mtimeSec & 0xFFFFFFFF, Endian.big);
      d.setUint32(12, e.mtimeNsec & 0xFFFFFFFF, Endian.big);
      d.setUint32(16, e.dev & 0xFFFFFFFF, Endian.big);
      d.setUint32(20, e.ino & 0xFFFFFFFF, Endian.big);
      d.setUint32(24, e.mode, Endian.big);
      d.setUint32(28, e.uid & 0xFFFFFFFF, Endian.big);
      d.setUint32(32, e.gid & 0xFFFFFFFF, Endian.big);
      d.setUint32(36, e.size & 0xFFFFFFFF, Endian.big);
      eb.add(d.buffer.asUint8List());
      final shaBytes = <int>[];
      for (var i = 0; i < 40; i += 2) {
        shaBytes.add(int.parse(e.sha.substring(i, i + 2), radix: 16));
      }
      eb.add(shaBytes);
      final pathBytes = utf8.encode(e.path);
      final assumeValid = 0;
      final flags =
          (assumeValid << 15) | (e.stage << 12) | (pathBytes.length & 0xFFF);
      final f = ByteData(2);
      f.setUint16(0, flags, Endian.big);
      eb.add(f.buffer.asUint8List());
      eb.add(pathBytes);
      var len = 62 + pathBytes.length;
      const entryAlign = 8;
      final paddedLen =
          ((len + 8) ~/ entryAlign) * entryAlign; // at least one NUL
      final pad = paddedLen - len;
      eb.add(Uint8List(pad));
      b.add(eb.takeBytes());
      len = 0;
    }
    final body = b.takeBytes();
    final digest = sha1.convert(body).toString();
    final tail = <int>[];
    for (var i = 0; i < 40; i += 2) {
      tail.add(int.parse(digest.substring(i, i + 2), radix: 16));
    }
    final f = File('$gitDir/index');
    f.parent.createSync(recursive: true);
    f.writeAsBytesSync([...body, ...tail], flush: true);
  }
}
