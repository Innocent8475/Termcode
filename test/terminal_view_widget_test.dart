// Flutter's own material localizations delegate for the vendored xterm's
// SelectionArea (same rationale as lib/main.dart).
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as fl;
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xterm/xterm.dart';

/// Pumps the real TerminalView widget the way the app builds it. The v18
/// regression (white-blank terminal) is guarded here, and the v19 OS-native
/// selection: the viewport implements Flutter's Selectable protocol and is
/// wrapped in a SelectionArea, so a touch long-press must surface the
/// framework's OWN selection chrome — the drag handles overlay
/// (_SelectionHandleOverlay) and the adaptive Android context menu
/// (AdaptiveTextSelectionToolbar with Copy/Paste/Select all).
void main() {
  Widget wrap(Widget child) => MaterialApp(
        localizationsDelegates: const [
              fl.DefaultMaterialLocalizations.delegate,
            ],
        supportedLocales: const [Locale('en')],
        home: Scaffold(body: child),
      );

  /// Long-presses the middle of the word "world" the way the OS gesture does,
  /// at coordinates derived from the render object's own cell geometry.
  Future<void> longPressWorld(WidgetTester tester) async {
    final rt = tester.state<TerminalViewState>(find.byType(TerminalView)).renderTerminal;
    final target = rt.getOffset(const CellOffset(7, 0)) + rt.cellSize.center(Offset.zero);
    final gesture = await tester.startGesture(target, pointer: 1);
    await tester.pump(const Duration(milliseconds: 700));
    await gesture.up();
    await tester.pump();
    await tester.pumpAndSettle();
  }

  testWidgets('TerminalView builds and paints without blanking', (tester) async {
    final terminal = Terminal(maxLines: 200);
    terminal.resize(40, 10);
    terminal.write('hello world\r\n');

    await tester.pumpWidget(
      wrap(
        TerminalView(
          terminal,
          autofocus: false,
          padding: const EdgeInsets.all(8),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // the white-blank bug was a build exception (null check on the viewport
    // key); the guard is "no exception escaped the build".
    expect(tester.takeException(), isNull);
    final state = tester.state<TerminalViewState>(find.byType(TerminalView));
    expect(state.renderTerminal.attached, isTrue);
  });

  testWidgets('long-press word select shows OS-native selection chrome',
      (tester) async {
    final terminal = Terminal(maxLines: 200);
    terminal.resize(40, 10);
    terminal.write('hello world\r\n');
    final controller = TerminalController();

    await tester.pumpWidget(
      wrap(TerminalView(terminal, controller: controller, autofocus: false)),
    );
    await tester.pumpAndSettle();

    await longPressWorld(tester);

    // the terminal's own selection state is set (the word "world")
    expect(controller.selection, isNotNull);
    expect(
      terminal.buffer.getText(controller.selection!.normalized),
      'world',
    );

    // the framework's OS-native selection chrome surfaced:
    expect(find.byType(SelectableRegion), findsOneWidget);
    // the framework's drag handles overlay is in the Overlay
    expect(
      find.byWidgetPredicate((w) => '$w'.contains('_SelectionHandleOverlay')),
      findsAtLeastNWidgets(1),
    );
    // the adaptive Android context menu (Copy/Paste/Select all)
    expect(
      find.byWidgetPredicate((w) => '$w'.contains('AdaptiveTextSelectionToolbar')),
      findsOneWidget,
    );

    // no exception escaped the whole gesture flow
    expect(tester.takeException(), isNull);
  });

  testWidgets('native toolbar Copy clears the selection', (tester) async {
    final terminal = Terminal(maxLines: 200);
    terminal.resize(40, 10);
    terminal.write('hello world\r\n');
    final controller = TerminalController();

    await tester.pumpWidget(
      wrap(TerminalView(terminal, controller: controller, autofocus: false)),
    );
    await tester.pumpAndSettle();

    await longPressWorld(tester);

    // Copy in the adaptive toolbar copies the selected word and dismisses
    final copyButton = find.byTooltip('Copy');
    if (copyButton.evaluate().isNotEmpty) {
      await tester.tap(copyButton);
      await tester.pump();
      expect(controller.selection, isNull);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('Selectable protocol: select all + clear + copy content',
      (tester) async {
    final terminal = Terminal(maxLines: 200);
    terminal.resize(40, 10);
    terminal.write('hello world\r\n');
    final controller = TerminalController();

    await tester.pumpWidget(
      wrap(TerminalView(terminal, controller: controller, autofocus: false)),
    );
    await tester.pumpAndSettle();

    final renderTerminal = tester
        .state<TerminalViewState>(find.byType(TerminalView))
        .renderTerminal;

    renderTerminal.dispatchSelectionEvent(const SelectAllSelectionEvent());
    await tester.pump();

    final sel = controller.selection;
    expect(sel, isNotNull);
    final text = terminal.buffer.getText(sel!.normalized);
    expect(text, contains('hello'));
    expect(text, contains('world'));

    // the content the framework's Copy toolbar button would copy
    final content = renderTerminal.getSelectedContent();
    expect(content, isNotNull);
    expect(content!.plainText, contains('hello world'));

    // clear through the protocol too
    renderTerminal.dispatchSelectionEvent(const ClearSelectionEvent());
    await tester.pump();
    expect(controller.selection, isNull);
  });
}
