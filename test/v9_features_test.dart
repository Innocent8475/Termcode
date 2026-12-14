import 'package:flutter_test/flutter_test.dart';
import 'package:re_editor/re_editor.dart';
import 'package:termcode/storage/fs_entry.dart';
import 'package:termcode/utils/editor_ops.dart';

/// v9: the shared file-manager sort and the new editor commands.
void main() {
  FsEntry e(
    String name, {
    bool dir = false,
    int? size,
    DateTime? mod,
    String ext = '',
  }) => FsEntry(
    path: '/x/$name',
    name: name,
    isDir: dir,
    size: size,
    modified: mod,
  );

  test('compareFsEntries: folders first, then name', () {
    final l = [
      e('a.txt'),
      e('zdir', dir: true),
      e('b.txt'),
      e('adir', dir: true),
    ];
    l.sort((a, b) => compareFsEntries(a, b, 'name'));
    expect(l.map((x) => x.name).toList(), ['adir', 'zdir', 'a.txt', 'b.txt']);
  });

  test('compareFsEntries: size and date order, name tie-break', () {
    final big = e('big.txt', size: 100);
    final small = e('small.txt', size: 5);
    expect(compareFsEntries(big, small, 'size') < 0, isTrue); // biggest first
    final old = e('old.txt', mod: DateTime(2020));
    final newf = e('new.txt', mod: DateTime(2026));
    expect(compareFsEntries(newf, old, 'modified') < 0, isTrue); // newest first
    expect(compareFsEntries(e('a.x'), e('b.x'), 'type'), lessThan(0));
  });

  CodeLineEditingController ctl(String text) =>
      CodeLineEditingController.fromText(text);

  test('changeCase works on the selection and restores it', () {
    final c = ctl('hello world');
    c.selection = const CodeLineSelection(
      baseIndex: 0,
      baseOffset: 0,
      extentIndex: 0,
      extentOffset: 5,
    );
    expect(changeCase(c, CaseMode.upper), isTrue);
    expect(c.text, 'HELLO world');
    c.selection = const CodeLineSelection(
      baseIndex: 0,
      baseOffset: 0,
      extentIndex: 0,
      extentOffset: 11,
    );
    expect(changeCase(c, CaseMode.title), isTrue);
    expect(c.text, 'Hello World');
    expect(changeCase(c, CaseMode.lower), isTrue);
    expect(c.text, 'hello world');
  });

  test('sortLines sorts the selection, leaves the rest alone', () {
    final c = ctl('c\nb\na\nz');
    // select the first three lines (indices 0..2)
    c.selection = const CodeLineSelection(
      baseIndex: 0,
      baseOffset: 0,
      extentIndex: 2,
      extentOffset: 1,
    );
    sortLines(c);
    expect(c.text, 'a\nb\nc\nz');
  });
}
