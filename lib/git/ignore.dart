import 'dart:io';

/// .gitignore matching (fnmatch-style, per gitignore(5)).
class IgnoreRule {
  IgnoreRule(String raw, {this.negated = false}) {
    var p = raw;
    dirOnly = p.endsWith('/');
    if (dirOnly) p = p.substring(0, p.length - 1);
    var anyDepth = false;
    if (p.startsWith('**/')) {
      anyDepth = true;
      p = p.substring(3);
    } else if (p.startsWith('/')) {
      p = p.substring(1);
    }
    final anchored = p.contains('/') && !anyDepth;
    final b = StringBuffer(anchored ? '^' : '(^|.*/)');
    var i = 0;
    final esc = RegExp(r'[\\^.+\$\(\)\|\[\]\{\}\?]');
    while (i < p.length) {
      final c = p[i];
      if (c == '*') {
        if (i + 1 < p.length && p[i + 1] == '*') {
          b.write('.*');
          i += 2;
          if (i < p.length && p[i] == '/') i++;
          continue;
        }
        b.write('[^/]*');
        i++;
        continue;
      }
      if (c == '?') {
        b.write('[^/]');
        i++;
        continue;
      }
      if (esc.hasMatch(c)) {
        b.write('\\$c');
        i++;
        continue;
      }
      b.write(c);
      i++;
    }
    var core = b.toString();
    if (core == '(^|.*/)' || core == '^') core = '$core[^/]*';
    _re = RegExp('$core\$');
  }

  final bool negated;
  late final bool dirOnly;
  late final RegExp _re;

  /// [path] repo-relative, no trailing slash. [isDir] for directory paths.
  bool matches(String path, bool isDir) {
    if (dirOnly && !isDir) return false;
    return _re.hasMatch(path);
  }
}

/// Collects .gitignore rules from the repo root and per-directory files.
class IgnoreMatcher {
  IgnoreMatcher(this.workTree);

  final String workTree;
  final List<IgnoreRule> _rootRules = [];
  final Map<String, List<IgnoreRule>> _dirRules = {};

  void load() {
    _rootRules
      ..clear()
      ..addAll(_load('$workTree/.gitignore'));
    _dirRules.clear();
  }

  List<IgnoreRule> _load(String file) {
    final f = File(file);
    if (!f.existsSync()) return const [];
    final out = <IgnoreRule>[];
    try {
      for (var line in f.readAsAsStrings()) {
        line = line.trimRight();
        if (line.trim().isEmpty || line.trim().startsWith('#')) continue;
        var negated = false;
        if (line.startsWith('!')) {
          negated = true;
          line = line.substring(1);
        }
        if (line.isEmpty) continue;
        out.add(IgnoreRule(line, negated: negated));
      }
    } catch (_) {}
    return out;
  }

  List<IgnoreRule> _rulesFor(String relDir) {
    if (relDir.isEmpty) return _rootRules;
    return _dirRules.putIfAbsent(relDir, () {
      final parts = relDir.split('/');
      final parent = parts.length == 1
          ? ''
          : parts.sublist(0, parts.length - 1).join('/');
      final own = _load('$workTree/$relDir/.gitignore');
      return [..._rulesFor(parent), ...own];
    });
  }

  /// [relPath] without leading "./"; [isDir] for directories.
  bool ignored(String relPath, bool isDir) {
    relPath = relPath.startsWith('./') ? relPath.substring(2) : relPath;
    while (relPath.endsWith('/')) {
      relPath = relPath.substring(0, relPath.length - 1);
    }
    final parts = relPath.split('/');
    for (var i = 1; i <= parts.length; i++) {
      final sub = parts.sublist(0, i).join('/');
      if (sub.isEmpty) continue;
      final isDirHere = i < parts.length ? true : isDir;
      final dir = i == 1 ? '' : parts.sublist(0, i - 1).join('/');
      final rules = _rulesFor(dir);
      var ignored = false;
      for (final r in rules) {
        if (r.matches(sub, isDirHere)) ignored = !r.negated;
      }
      if (ignored) return true;
    }
    return false;
  }
}

extension on File {
  List<String> readAsAsStrings() {
    try {
      return readAsLinesSync();
    } catch (_) {
      return const [];
    }
  }
}
