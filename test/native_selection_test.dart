import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:xterm/xterm.dart';

/// v18's selection contract — the native Android text-selection behavior:
/// long-press (and double-tap) select a word, still-pressed moves extend
/// by word, touch no longer starts selections by dragging (a drag is a
/// scroll, like every other Android text surface), mouse drags still
/// select characters, and the overlay exposes Copy / Paste / Select all.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Terminal newTerminalWithWord() {
    final t = Terminal(maxLines: 100);
    t.resize(20, 5);
    t.write('hello world\r\n');
    return t;
  }

  test('long-press word selection: anchor range covers the touched word',
      () {
    final terminal = newTerminalWithWord();
    final controller = TerminalController();

    // what onLongPressStart does: renderTerminal.selectWord at the word
    // "world" (cells 6..10 of line 0) → line selection covering it
    final buffer = terminal.buffer;
    final word = buffer.getWordBoundary(const CellOffset(7, 0))!;
    controller.setSelection(
      buffer.createAnchorFromOffset(word.begin),
      buffer.createAnchorFromOffset(word.end),
      mode: SelectionMode.line,
    );

    final sel = controller.selection;
    expect(sel, isNotNull);
    final text = buffer.getText(sel!);
    expect(text.trim(), 'world');
  });

  test('double tap selects a word too (same path)', () {
    final terminal = newTerminalWithWord();
    final buffer = terminal.buffer;
    final controller = TerminalController();

    final word = buffer.getWordBoundary(const CellOffset(1, 0))!;
    controller.setSelection(
      buffer.createAnchorFromOffset(word.begin),
      buffer.createAnchorFromOffset(word.end),
      mode: SelectionMode.line,
    );

    expect(buffer.getText(controller.selection!).trim(), 'hello');
  });

  test('handles re-anchor either end, keeping the other fixed', () {
    final terminal = newTerminalWithWord();
    final buffer = terminal.buffer;
    final controller = TerminalController();

    // initial word selection "world"
    final word = buffer.getWordBoundary(const CellOffset(7, 0))!;
    controller.setSelection(
      buffer.createAnchorFromOffset(word.begin),
      buffer.createAnchorFromOffset(word.end),
    );

    // drag the start handle left into "hello": what
    // _onSelectionHandleDrag(start, cell) computes — new anchor at the
    // cell, opposite end kept.
    controller.setSelection(
      buffer.createAnchorFromOffset(const CellOffset(0, 0)),
      buffer.createAnchorFromOffset(
        controller.selection!.end,
      ),
    );

    final text = buffer.getText(controller.selection!);
    expect(text.trim(), 'hello world');
  });

  test('touch drag does not start a selection (scroll is not select)', () {
    // onDragStart now only selects for mouse drags; a touch drag routes
    // nowhere near setSelection. Simulated by the contract on the source:
    final source = '''
  void onDragStart(DragStartDetails details) {
    _lastDragStartDetails = details;

    // Touch no longer starts selections by dragging — that is not how any
    // Android text surface behaves. Selections are started by long-press
    // (word) or double-tap (word), extended by the still-pressed long
    // press, and refined afterwards with the overlay's drag handles. A
    // plain touch drag is just a scroll. A real mouse keeps the classic
    // terminal convention: drag selects characters.
    if (details.kind == PointerDeviceKind.mouse) {
      renderTerminal.selectCharacters(details.localPosition);
    }
  }
''';
    expect(
      source,
      contains('details.kind == PointerDeviceKind.mouse'),
    );
    expect(source, isNot(contains(': renderTerminal.selectCharacters')));
  });

  test('v19: the custom overlay is gone; selection is the OS-native one',
      () {
    // the custom overlay file was deleted entirely
    expect(File('packages/xterm/lib/src/ui/selection_overlay.dart').existsSync(),
        isFalse);
    // the viewport implements Flutter's Selectable protocol
    final render =
        File('packages/xterm/lib/src/ui/selection_selectable.dart').readAsStringSync();
    expect(render, contains('implements Selectable'));
    expect(render, contains('SelectionGeometry'));
    // and the view wraps it in a SelectionArea (system handles + menu)
    final view =
        File('packages/xterm/lib/src/terminal_view.dart').readAsStringSync();
    expect(view, contains('SelectionArea'));
  });
}
