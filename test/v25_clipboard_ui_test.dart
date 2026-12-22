import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:termcode/main.dart';
import 'package:termcode/state/app_state.dart';
import 'package:termcode/storage/memory_file_service.dart';

/// Reproduces the real UI path of copy/paste: sidebar tree long-press →
/// sheet menu → Copy; folder row long-press → Paste. Green here means the
/// whole UI→state→fs chain works; on-device failure would then point at
/// the Android storage permission, not this layer.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Copy via sheet menu fills the clipboard for real', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'onboarded': true, // skip onboarding: straight to the workspace
    });
    final state = await AppState.create();
    final svc = MemoryFileService();
    await svc.createDir('/demo/proj');
    await svc.writeText('/demo/proj/README.md', 'hello');
    await svc.createDir('/demo/proj/lib');
    await state.openProject(svc, '/demo/proj');
    addTearDown(state.dispose);

    await tester.pumpWidget(
      TermCodeApp(state: state),
    );
    await tester.pumpAndSettle();

    // open the drawer: the sidebar (files tree) sits behind the editor
    // card and only receives touches while the drawer is open
    await tester.tap(find.bySemanticsLabel('Files'));
    await tester.pumpAndSettle();

    // the sidebar tree shows the project files
    expect(find.text('README.md'), findsOneWidget);
    expect(find.text('lib'), findsOneWidget);

    // long-press the file row → entry sheet → Copy
    await tester.longPress(find.text('README.md'));
    await tester.pumpAndSettle();
    expect(find.text('Copy'), findsOneWidget);
    await tester.tap(find.text('Copy'));
    await tester.pumpAndSettle();

    expect(state.clip, isNotNull, reason: 'Copy must fill the clipboard');
    expect(state.clip!.paths, ['/demo/proj/README.md']);
    expect(state.clip!.cut, isFalse);

    // long-press the lib folder → Paste: the file lands inside
    await tester.longPress(find.text('lib'));
    await tester.pumpAndSettle();
    expect(find.text('Paste'), findsOneWidget);
    await tester.tap(find.text('Paste'));
    await tester.pumpAndSettle();
    expect(state.clip, isNull, reason: 'a copy is consumed by pasting');
    expect(await svc.readText('/demo/proj/lib/README.md'), 'hello');
  });
}
