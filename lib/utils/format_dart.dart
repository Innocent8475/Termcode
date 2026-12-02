/// Basic brace-depth re-indenter. Not a real formatter (no line wrapping);
/// it is the stand-in for `dart format` until the real engine is hooked in.
String reindent(String src, {int tab = 2}) {
  var depth = 0;
  final out = <String>[];
  for (final raw in src.split('\n')) {
    final line = raw.trim();
    if (line.isEmpty) {
      out.add('');
      continue;
    }
    var lead = 0;
    while (lead < line.length && ')]}'.contains(line[lead])) {
      lead++;
    }
    final d = (depth - lead).clamp(0, 1000).toInt();
    out.add('${' ' * (d * tab)}$line');
    depth = (depth + _delta(line)).clamp(0, 1000).toInt();
  }
  return out.join('\n');
}

int _delta(String line) {
  var d = 0;
  String? q;
  for (var i = 0; i < line.length; i++) {
    final ch = line[i];
    if (q != null) {
      if (ch == r'\') {
        i++;
        continue;
      }
      if (ch == q) q = null;
      continue;
    }
    if (ch == "'" || ch == '"') {
      q = ch;
      continue;
    }
    if (ch == '/' && i + 1 < line.length && line[i + 1] == '/') break;
    if ('([{'.contains(ch)) {
      d++;
    } else if (')]}'.contains(ch)) {
      d--;
    }
  }
  return d;
}
