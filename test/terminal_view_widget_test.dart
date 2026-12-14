import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xterm/xterm.dart';

/// Pumps the real TerminalView widget the way the app builds it: this is
/// the regression test for the blank-white terminal — the v18 selection
/// overlay once called TerminalViewState.renderTerminal (a null-assert on
/// the viewport key) during the FIRST build, before the viewport was
/// mounted, killing the whole terminal subtree.
void main() {
  testWidgets('TerminalView builds and paints without blanking', (tester) async {
    final terminal = Terminal(maxLines: 200);
    terminal.resize(40, 10);
    terminal.write('hello world\r\n');

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TerminalView(
            terminal,
            autofocus: false,
            padding: const EdgeInsets.all(8),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // the white-blank bug was a build exception (null check on the viewport
    // key); the guard is "no exception escaped the build".
    expect(tester.takeException(), isNull);
    // and the terminal subtree really mounted: the viewport's render
    // object exists and is attached.
    final state =
        tester.state<TerminalViewState>(find.byType(TerminalView));
    expect(state.renderTerminal.attached, isTrue);
  });

  testWidgets('selection overlay appears on a word selection', (tester) async {
    final terminal = Terminal(maxLines: 200);
    terminal.resize(40, 10);
    terminal.write('hello world\r\n');

    final controller = TerminalController();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TerminalView(
            terminal,
            controller: controller,
            autofocus: false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // select the word "world" the way long-press does
    final buffer = terminal.buffer;
    final word = buffer.getWordBoundary(const CellOffset(7, 0))!;
    controller.setSelection(
      buffer.createAnchorFromOffset(word.begin),
      buffer.createAnchorFromOffset(word.end),
    );
    await tester.pump();

    // the overlay's toolbar buttons are on screen, not a blank
    expect(find.byIcon(Icons.copy), findsOneWidget);
    expect(find.byIcon(Icons.select_all), findsOneWidget);

    // Copy clears the selection afterwards
    await tester.tap(find.byIcon(Icons.copy));
    await tester.pump();
    expect(controller.selection, isNull);
  });
}
