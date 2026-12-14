import 'dart:io';

/// Minimal git config (INI) reader/writer: enough for [remote "origin"],
/// user.name / user.email and core settings.
class GitConfig {
  GitConfig.empty();
  GitConfig.load(String path) {
    _path = path;
    final f = File(path);
    if (!f.existsSync()) return;
    var section = '';
    for (var line in f.readAsAsStrings()) {
      line = line.trim();
      if (line.isEmpty || line.startsWith('#') || line.startsWith(';'))
        continue;
      if (line.startsWith('[')) {
        var s = line.substring(1, line.indexOf(']')).trim();
        final q = s.indexOf('"');
        if (q > 0) {
          final sub = s.substring(0, q).trim();
          final name = s.substring(q + 1, s.lastIndexOf('"'));
          section = '$sub.$name';
        } else {
          section = s.toLowerCase();
        }
        continue;
      }
      final eq = line.indexOf('=');
      if (eq < 0) continue;
      final key = line.substring(0, eq).trim().toLowerCase();
      var val = line.substring(eq + 1).trim();
      // strip inline comments outside quotes (git allows "#..." comments)
      if (val.contains(' #')) val = val.substring(0, val.indexOf(' #')).trim();
      if (val.startsWith('"') && val.endsWith('"') && val.length > 1) {
        val = val.substring(1, val.length - 1);
      }
      final full = '$section.$key';
      if (!_map.containsKey(full)) _order.add(full);
      _map[full] = val;
    }
  }

  String? _path;
  final Map<String, String> _map = {};
  final List<String> _order = [];

  String? get(String key) => _map[key.toLowerCase()];

  /// Section names are normalised: 'remote "origin"' and 'remote.origin'
  /// are the same section.
  static String _normSection(String section) =>
      section.toLowerCase().replaceAll('"', '').trim().replaceAll(' ', '.');

  void set(String section, String key, String value) {
    final full = '${_normSection(section)}.${key.toLowerCase()}';
    if (!_map.containsKey(full)) _order.add(full);
    _map[full] = value;
  }

  void removeSection(String section) {
    section = _normSection(section);
    _map.removeWhere((k, _) => k.startsWith('$section.'));
    _order.removeWhere((k) => k.startsWith('$section.'));
  }

  /// Writes the file back, preserving nothing fancy (our own writes only).
  void save() {
    if (_path == null) return;
    // 'remote.origin.url' is the key remote.origin.url: sections with a
    // second dot are subsections and must be written as [remote "origin"].
    final sections = <String, Map<String, String>>{};
    for (final full in _order) {
      final dot = full.indexOf('.');
      var sect = full.substring(0, dot);
      var key = full.substring(dot + 1);
      final sub = key.indexOf('.');
      if (sub >= 0) {
        sect = '$sect.${key.substring(0, sub)}';
        key = key.substring(sub + 1);
      }
      sections.putIfAbsent(sect, () => {});
      sections[sect]![key] = _map[full]!;
    }
    final b = StringBuffer();
    for (final sect in sections.keys) {
      final dot = sect.indexOf('.');
      if (dot > 0) {
        b.writeln('[${sect.substring(0, dot)} "${sect.substring(dot + 1)}"]');
      } else {
        b.writeln('[$sect]');
      }
      sections[sect]!.forEach((k, v) => b.writeln('\t$k = $v'));
      b.writeln();
    }
    File(_path!).writeAsStringSync(b.toString(), flush: true);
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
