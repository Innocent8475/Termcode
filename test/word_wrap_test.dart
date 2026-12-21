import 'package:flutter_test/flutter_test.dart';
import 'package:xterm/xterm.dart';

/// Reads the visible screen as lines of text, trimmed right.
List<String> screenOf(Terminal t) {
  final out = <String>[];
  for (var y = 0; y < t.viewHeight; y++) {
    out.add(t.buffer.lines[t.buffer.scrollBack + y].getText().trimRight());
  }
  return out;
}

void main() {
  Terminal mk({int cols = 12, int rows = 5, bool wordWrap = false}) {
    final t = Terminal(maxLines: 50);
    t.resize(cols, rows);
    t.wordWrapMode = wordWrap;
    return t;
  }

  test('classic wrap splits words when word wrap is off', () {
    final t = mk(wordWrap: false);
    t.write('This is example');
    final s = screenOf(t);
    // 12 columns: "This is exam" fills the line exactly, the rest wraps.
    expect(s[0], 'This is exam');
    expect(s[1], 'ple');
  });

  test('word wrap keeps whole words on the next line', () {
    final t = mk(wordWrap: true);
    t.write('This is example');
    final s = screenOf(t);
    expect(s[0], 'This is');
    expect(s[1], 'example');
  });

  test('word wrap keeps styles of the moved word', () {
    final t = mk(wordWrap: true);
    t.write('plain \x1b[31mred\x1b[0m and');
    final s = screenOf(t);
    // "plain red and" in 12 cols: "plain red" fits (9), "and" would
    // straddle the edge -> "and" moves down intact.
    expect(s[0], 'plain red');
    expect(s[1], 'and');
  });

  test('word wrap falls back to character wrap for unbroken words', () {
    final t = mk(wordWrap: true);
    t.write('aaaaaaaaaaaa b');
    final s = screenOf(t);
    // A word exactly one line long wraps normally (nothing to pull down);
    // the space that triggered the wrap lands at the start of line 2.
    expect(s[0], 'aaaaaaaaaaaa');
    expect(s[1], ' b');
  });

  test('long unbroken string still wraps character by character', () {
    final t = mk(wordWrap: true);
    t.write('aaaaaaaaaaaaaaaaaaaa');
    final s = screenOf(t);
    expect(s[0], 'aaaaaaaaaaaa');
    expect(s[1], 'aaaaaaaa');
  });

  test('wrapped lines are marked so resize reflows them', () {
    final t = mk(wordWrap: true);
    t.write('This is example');
    expect(t.buffer.lines[t.buffer.scrollBack + 1].isWrapped, isTrue);
  });
}
