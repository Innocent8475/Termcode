import 'dart:math';

import 'package:re_editor/re_editor.dart';

CodeLineSelection _lines(CodeLineEditingController c, int a, int b) => CodeLineSelection(
      baseIndex: a,
      baseOffset: 0,
      extentIndex: b,
      extentOffset: c.codeLines[b].text.length,
    );

(int, int) selectedLines(CodeLineEditingController c) {
  final s = c.selection;
  return (min(s.baseIndex, s.extentIndex), max(s.baseIndex, s.extentIndex));
}

/// Comment / uncomment the selected lines with [prefix] (e.g. `//`).
bool toggleComment(CodeLineEditingController c, String prefix) {
  if (prefix.isEmpty) return false;
  final (a, b) = selectedLines(c);
  final lines = [for (var i = a; i <= b; i++) c.codeLines[i].text];
  final body = lines.where((l) => l.trim().isNotEmpty);
  final all = body.isNotEmpty && body.every((l) => l.trimLeft().startsWith(prefix));
  final out = lines.map((l) {
    if (l.trim().isEmpty) return l;
    final indent = l.length - l.trimLeft().length;
    if (all) {
      var rest = l.substring(indent + prefix.length);
      if (rest.startsWith(' ')) rest = rest.substring(1);
      return l.substring(0, indent) + rest;
    }
    return '${l.substring(0, indent)}$prefix ${l.substring(indent)}';
  }).toList();
  c.selection = _lines(c, a, b);
  c.replaceSelection(out.join('\n'));
  c.selection = _lines(c, a, b);
  return true;
}

/// Duplicate the selected lines below themselves.
void duplicateLines(CodeLineEditingController c) {
  final (a, b) = selectedLines(c);
  final block = [for (var i = a; i <= b; i++) c.codeLines[i].text].join('\n');
  c.selection = CodeLineSelection.collapsed(index: b, offset: c.codeLines[b].text.length);
  c.replaceSelection('\n$block');
}

/// Trim trailing whitespace on all lines.
void trimTrailingWhitespace(CodeLineEditingController c) {
  final t = c.text.split('\n').map((l) => l.replaceFirst(RegExp(r'[ \t]+$'), '')).join('\n');
  if (t == c.text) return;
  c.selectAll();
  c.replaceSelection(t);
}
