import 'dart:io';

/// HEAD, `refs/heads/*`, `refs/tags/*` and packed-refs.
class GitRefs {
  GitRefs(this.gitDir);
  final String gitDir;

  File _headFile() => File('$gitDir/HEAD');

  /// `refs/heads/main` for a normal branch, null when detached (`<sha>`).
  String? get headSymbolic {
    final t = _headFile().readAsStringSync().trim();
    if (t.startsWith('ref: ')) return t.substring(5).trim();
    return null;
  }

  String? get headDetachedSha {
    final t = _headFile().readAsStringSync().trim();
    return t.startsWith('ref: ') ? null : t;
  }

  void setHeadBranch(String branch) =>
      _headFile().writeAsStringSync('ref: refs/heads/$branch\n');

  void setHeadDetached(String sha) => _headFile().writeAsStringSync('$sha\n');

  File _refFile(String ref) => File('$gitDir/$ref');

  String? readRef(String ref) {
    final f = _refFile(ref);
    if (f.existsSync()) return f.readAsStringSync().trim();
    // packed-refs
    final p = File('$gitDir/packed-refs');
    if (p.existsSync()) {
      for (final line in p.readAsAsStrings()) {
        if (line.startsWith('#') || line.startsWith('^')) continue;
        final i = line.indexOf(' ');
        if (i > 0 && line.substring(i + 1).trim() == ref)
          return line.substring(0, i);
      }
    }
    return null;
  }

  void writeRef(String ref, String sha) {
    final f = _refFile(ref);
    f.parent.createSync(recursive: true);
    f.writeAsStringSync('$sha\n');
  }

  void deleteRef(String ref) {
    final f = _refFile(ref);
    if (f.existsSync()) f.deleteSync();
  }

  /// All refs/heads/* -> sha. Branch name (without prefix) -> sha.
  Map<String, String> branches() {
    final out = <String, String>{};
    final dir = Directory('$gitDir/refs/heads');
    if (dir.existsSync()) {
      for (final e in _walk(dir)) {
        if (e is! File) continue;
        final name = e.path
            .substring(dir.path.length + 1)
            .replaceAll('\\', '/');
        final sha = e.readAsStringSync().trim();
        if (sha.isNotEmpty) out[name] = sha;
      }
    }
    final packed = _packedRefs();
    packed.forEach((ref, sha) {
      if (ref.startsWith('refs/heads/')) {
        final name = ref.substring('refs/heads/'.length);
        out.putIfAbsent(name, () => sha);
      }
    });
    return out;
  }

  List<String> tags() {
    final out = <String>[];
    final dir = Directory('$gitDir/refs/tags');
    if (dir.existsSync()) {
      for (final e in _walk(dir)) {
        if (e is! File) continue;
        out.add(e.path.substring(dir.path.length + 1).replaceAll('\\', '/'));
      }
    }
    _packedRefs().forEach((ref, _) {
      if (ref.startsWith('refs/tags/'))
        out.add(ref.substring('refs/tags/'.length));
    });
    return out;
  }

  Map<String, String> _packedRefs() {
    final out = <String, String>{};
    final p = File('$gitDir/packed-refs');
    if (p.existsSync()) {
      for (final line in p.readAsAsStrings()) {
        if (line.startsWith('#') || line.startsWith('^')) continue;
        final i = line.indexOf(' ');
        if (i > 0) out[line.substring(i + 1).trim()] = line.substring(0, i);
      }
    }
    return out;
  }

  Iterable<FileSystemEntity> _walk(Directory d) sync* {
    for (final e in d.listSync(recursive: true, followLinks: false)) {
      yield e;
    }
  }
}

extension _ReadAsStrings on File {
  List<String> readAsAsStrings() {
    try {
      return readAsLinesSync();
    } catch (_) {
      return const [];
    }
  }
}
