import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// One git object: `blob` / `tree` / `commit` / `tag`.
class GitObject {
  GitObject(this.type, this.data);
  final String type;
  final Uint8List data;

  /// `<type> <len>\x00<data>`: the bytes the SHA-1 is computed over.
  Uint8List get fullBytes {
    final h = ascii.encode('$type ${data.length}\x00');
    final out = Uint8List(h.length + data.length);
    out.setRange(0, h.length, h);
    out.setRange(h.length, out.length, data);
    return out;
  }

  String get sha => sha1.convert(fullBytes).toString();
}

class ObjStore {
  ObjStore(this.gitDir);
  final String gitDir;

  String _loosePath(String sha) =>
      '$gitDir/objects/${sha.substring(0, 2)}/${sha.substring(2)}';

  bool hasLoose(String sha) => File(_loosePath(sha)).existsSync();

  void writeLoose(GitObject obj) {
    final sha = obj.sha;
    final f = File(_loosePath(sha));
    if (f.existsSync()) return;
    f.parent.createSync(recursive: true);
    final compressed = ZLibEncoder(level: 6).convert(obj.fullBytes);
    final tmp = File('${f.path}.tmp$pid');
    tmp.writeAsBytesSync(compressed, flush: true);
    tmp.renameSync(f.path);
  }

  /// Reads a loose object. Returns null when not present as loose.
  GitObject? readLoose(String sha) {
    final f = File(_loosePath(sha));
    if (!f.existsSync()) return null;
    final raw = ZLibDecoder().convert(f.readAsBytesSync());
    final nul = raw.indexOf(0);
    if (nul < 0) throw const FormatException('bad loose object');
    final header = ascii.decode(raw.sublist(0, nul));
    final sp = header.indexOf(' ');
    final type = header.substring(0, sp);
    final len = int.parse(header.substring(sp + 1));
    final data = Uint8List.fromList(raw.sublist(nul + 1));
    if (data.length != len)
      throw const FormatException('loose object size mismatch');
    return GitObject(type, data);
  }

  void writeBlobBytes(List<int> bytes) =>
      writeLoose(GitObject('blob', Uint8List.fromList(bytes)));

  String blobSha(List<int> bytes) {
    final h = ascii.encode('blob ${bytes.length}\x00');
    final d = h + bytes;
    return sha1.convert(d).toString();
  }
}

// ------------------------------------------------------------------ tree

class TreeEntry {
  TreeEntry(this.mode, this.name, this.sha);
  final String mode; // "100644", "100755", "120000", "40000", "160000"
  final String name;
  final String sha;

  bool get isDir => mode == '40000' || mode == '040000';
  bool get isSubmodule => mode == '160000';
}

Uint8List buildTreeBytes(List<TreeEntry> entries) {
  entries.sort((a, b) => _treeSort(a).compareTo(_treeSort(b)));
  final out = BytesBuilder(copy: false);
  for (final e in entries) {
    out.add(ascii.encode('${e.mode} ${e.name}\x00'));
    final shaBytes = <int>[];
    for (var i = 0; i < 40; i += 2) {
      shaBytes.add(int.parse(e.sha.substring(i, i + 2), radix: 16));
    }
    out.add(shaBytes);
  }
  return out.takeBytes();
}

/// Git sorts tree entries as if dirs had a trailing "/".
String _treeSort(TreeEntry e) => e.isDir ? '${e.name}/' : e.name;

List<TreeEntry> parseTreeBytes(Uint8List data) {
  final out = <TreeEntry>[];
  var i = 0;
  while (i < data.length) {
    final sp = data.indexOf(0x20, i);
    final nul = data.indexOf(0, sp + 1);
    final mode = ascii.decode(data.sublist(i, sp));
    final name = utf8.decode(data.sublist(sp + 1, nul), allowMalformed: true);
    var modeFixed = mode;
    if (modeFixed == '40000') modeFixed = '040000';
    final sha = data
        .sublist(nul + 1, nul + 21)
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    out.add(TreeEntry(modeFixed, name, sha));
    i = nul + 21;
  }
  return out;
}

// ------------------------------------------------------------------ commit

class CommitInfo {
  CommitInfo({
    required this.tree,
    required this.parents,
    required this.author,
    required this.committer,
    required this.message,
  });
  final String tree;
  final List<String> parents;
  final GitIdent author;
  final GitIdent committer;
  final String message;

  String get subject {
    final l = message.split('\n');
    return l.isEmpty ? '' : l.first;
  }

  static CommitInfo parse(Uint8List data) {
    final text = utf8.decode(data, allowMalformed: true);
    var tree = '';
    final parents = <String>[];
    GitIdent author = GitIdent('', '', 0, 0);
    GitIdent committer = GitIdent('', '', 0, 0);
    var i = 0;
    final lines = const LineSplitter().convert(text);
    var msgStart = text.length;
    for (; i < lines.length; i++) {
      final l = lines[i];
      if (l.isEmpty) {
        msgStart = _offsetAfterLine(text, i);
        break;
      }
      final sp = l.indexOf(' ');
      if (sp < 0) continue;
      final key = l.substring(0, sp);
      final val = l.substring(sp + 1);
      switch (key) {
        case 'tree':
          tree = val;
        case 'parent':
          parents.add(val);
        case 'author':
          author = _ident(val);
        case 'committer':
          committer = _ident(val);
      }
    }
    final message = text.substring(msgStart);
    return CommitInfo(
      tree: tree,
      parents: parents,
      author: author,
      committer: committer,
      message: message,
    );
  }

  static int _offsetAfterLine(String text, int lineIndex) {
    var off = 0;
    for (var i = 0; i <= lineIndex; i++) {
      off = text.indexOf('\n', off) + 1;
      if (off == 0) return text.length;
    }
    return off;
  }

  static GitIdent _ident(String v) {
    final lt = v.lastIndexOf('<');
    final gt = v.lastIndexOf('>');
    final name = v.substring(0, lt).trim();
    final email = v.substring(lt + 1, gt);
    final ts = v.substring(gt + 1).trim().split(' ');
    return GitIdent(
      name,
      email,
      int.tryParse(ts.isNotEmpty ? ts[0] : '0') ?? 0,
      int.tryParse(ts.length > 1 ? ts[1] : '0') ?? 0,
    );
  }
}

class GitIdent {
  GitIdent(this.name, this.email, this.time, this.tzOffsetMinutes);
  final String name;
  final String email;
  final int time; // seconds since epoch
  final int tzOffsetMinutes; // e.g. +60 for UTC+1

  String get header => '$name <$email> $time ${_tzString()}';

  String _tzString() {
    final sign = tzOffsetMinutes < 0 ? '-' : '+';
    final a = tzOffsetMinutes.abs();
    return '$sign${(a ~/ 60).toString().padLeft(2, '0')}${(a % 60).toString().padLeft(2, '0')}';
  }

  DateTime get localTime => DateTime.fromMillisecondsSinceEpoch(time * 1000);

  static GitIdent now(String name, String email) => GitIdent(
    name,
    email,
    DateTime.now().millisecondsSinceEpoch ~/ 1000,
    DateTime.now().timeZoneOffset.inMinutes,
  );
}

Uint8List buildCommitBytes({
  required String tree,
  required List<String> parents,
  required GitIdent author,
  required GitIdent committer,
  required String message,
}) {
  final b = StringBuffer();
  b.write('tree $tree\n');
  for (final p in parents) {
    b.write('parent $p\n');
  }
  b.write('author ${author.header}\n');
  b.write('committer ${committer.header}\n');
  b.write('\n');
  b.write(message.endsWith('\n') || message.isEmpty ? message : '$message\n');
  return Uint8List.fromList(utf8.encode(b.toString()));
}
