class OutlineItem {
  const OutlineItem(this.name, this.kind, this.line, this.depth);
  final String name, kind;
  final int line;
  final int depth;
}

final _dartType = RegExp(
  r'^\s*(?:abstract\s+|base\s+|final\s+|sealed\s+|interface\s+)*(class|mixin|enum|extension)\s+(\w+)',
);
final _dartFn = RegExp(
  r'^\s{0,4}(?:static\s+)?(?:Future<[^>]*>|Stream<[^>]*>|void|[A-Za-z_][\w<>?,\[\] ]*)\s+(\w+)\s*\([^;]*\)\s*(?:async\*?\s*)?(?:\{|=>)',
);
final _jsFn = RegExp(
  r'^\s*(?:export\s+)?(?:async\s+)?(?:function\*?\s+(\w+)|class\s+(\w+)|const\s+(\w+)\s*=\s*(?:async\s*)?\()',
);
final _pyDef = RegExp(r'^(\s*)(?:async\s+)?(def|class)\s+(\w+)');
final _md = RegExp(r'^(#{1,6})\s+(.*)$');
const _skip = {'if', 'for', 'while', 'switch', 'catch', 'return', 'else'};

/// Cheap regex outline (classes, functions, headings). Not a parser.
List<OutlineItem> outlineOf(String text, String ext) {
  final out = <OutlineItem>[];
  final lines = text.split('\n');
  for (var i = 0; i < lines.length; i++) {
    final l = lines[i];
    switch (ext) {
      case 'dart':
        final t = _dartType.firstMatch(l);
        if (t != null) {
          out.add(OutlineItem(t.group(2)!, t.group(1)!, i, 0));
          continue;
        }
        final f = _dartFn.firstMatch(l);
        if (f != null && !_skip.contains(f.group(1))) {
          out.add(
            OutlineItem(f.group(1)!, 'fn', i, l.startsWith('  ') ? 1 : 0),
          );
        }
      case 'md':
        final m = _md.firstMatch(l);
        if (m != null)
          out.add(
            OutlineItem(
              m.group(2)!,
              'h${m.group(1)!.length}',
              i,
              m.group(1)!.length - 1,
            ),
          );
      case 'js':
      case 'ts':
        final m = _jsFn.firstMatch(l);
        if (m != null) {
          final name = m.group(1) ?? m.group(2) ?? m.group(3)!;
          out.add(OutlineItem(name, m.group(2) != null ? 'class' : 'fn', i, 0));
        }
      case 'py':
        final m = _pyDef.firstMatch(l);
        if (m != null)
          out.add(
            OutlineItem(m.group(3)!, m.group(2)!, i, m.group(1)!.length ~/ 4),
          );
    }
  }
  return out;
}
