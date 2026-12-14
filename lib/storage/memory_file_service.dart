import 'dart:convert';
import 'dart:typed_data';

import 'fs_entry.dart';
import 'file_service.dart';
import '../utils/paths.dart';

/// In-memory demo storage. Used where real storage does not exist
/// (web preview, desktop). Not shown on the Android build.
class MemoryFileService implements FileService {
  MemoryFileService() {
    _seed();
  }

  @override
  String get id => 'demo';
  @override
  String get label => 'Demo storage';
  @override
  String get rootPath => '/demo';

  final Map<String, String?> _nodes = {}; // path -> content (null = directory)

  void _dir(String p) => _nodes[p] = null;
  void _file(String p, String c) => _nodes[p] = c;

  void _seed() {
    _dir('/demo');
    _dir('/demo/hello_app');
    _dir('/demo/hello_app/lib');
    _dir('/demo/hello_app/docs');
    _file('/demo/hello_app/lib/main.dart', _main);
    _file(
      '/demo/hello_app/lib/util.dart',
      'String shout(String s) => s.toUpperCase();\n',
    );
    _file('/demo/hello_app/pubspec.yaml', 'name: hello_app\nversion: 1.0.0\n');
    _file(
      '/demo/hello_app/README.md',
      '# hello_app\n\nA demo project in memory.\n',
    );
    _file('/demo/hello_app/docs/notes.txt', 'Notes\n');
    _dir('/demo/Downloads');
    _file('/demo/Downloads/sample.json', '{\n  "hello": "world"\n}\n');
  }

  @override
  Future<List<FsEntry>> list(String path) async {
    if (_nodes[path] != null || !_nodes.containsKey(path)) {
      throw FsException('Folder not found');
    }
    final prefix = path == '/' ? '/' : '$path/';
    final out = <FsEntry>[];
    _nodes.forEach((p, c) {
      if (p.startsWith(prefix) &&
          !p.substring(prefix.length).contains('/') &&
          p != path) {
        out.add(
          FsEntry(
            path: p,
            name: baseName(p),
            isDir: c == null,
            size: c?.length,
            modified: DateTime.now(),
          ),
        );
      }
    });
    return out;
  }

  @override
  Future<FsEntry?> stat(String path) async {
    if (!_nodes.containsKey(path)) return null;
    final c = _nodes[path];
    return FsEntry(
      path: path,
      name: baseName(path),
      isDir: c == null,
      size: c?.length,
    );
  }

  @override
  Future<String> readText(String path) async {
    final c = _nodes[path];
    if (c == null) throw FsException('File not found');
    return c;
  }

  @override
  Future<Uint8List> readBytes(String path) async =>
      Uint8List.fromList(utf8.encode(await readText(path)));

  @override
  Future<void> writeBytes(String path, List<int> bytes) async =>
      _nodes[path] = utf8.decode(bytes, allowMalformed: true);

  @override
  Future<void> close() async {}

  @override
  Future<void> writeText(String path, String text) async => _nodes[path] = text;

  @override
  Future<void> createFile(String path) async => _nodes[path] = '';

  @override
  Future<void> createDir(String path) async => _nodes[path] = null;

  @override
  Future<void> rename(String from, String to) async => _moveTree(from, to);

  void _moveTree(String from, String to) {
    final keys = _nodes.keys.where((k) => isInside(k, from)).toList();
    for (final k in keys) {
      final v = _nodes.remove(k);
      _nodes[to + k.substring(from.length)] = v;
    }
  }

  @override
  Future<void> delete(String path) async =>
      _nodes.removeWhere((k, _) => isInside(k, path));

  @override
  Future<void> copy(String from, String to) async {
    final keys = _nodes.keys.where((k) => isInside(k, from)).toList();
    for (final k in keys) {
      _nodes[to + k.substring(from.length)] = _nodes[k];
    }
  }

  @override
  Future<void> move(String from, String to) async => _moveTree(from, to);

  @override
  Future<bool> exists(String path) async => _nodes.containsKey(path);
}

const _main = r'''import 'package:flutter/material.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      home: Scaffold(body: Center(child: Text('Hello'))),
    );
  }
}
''';
