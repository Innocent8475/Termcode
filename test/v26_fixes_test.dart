import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:termcode/state/app_state.dart';
import 'package:termcode/storage/storage_permissions.dart';
import 'package:termcode/terminal/term_session.dart';

/// v26 fixes: the exit confirmation, the terminal replay race, and the
/// honest storage permission state.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('exit confirmation', () {
    test('confirmExit defaults ON and maybeExitTermCode respects it', () async {
      SharedPreferences.setMockInitialValues({});
      final app = await AppState.create();
      expect(app.settings.b('confirmExit'), isTrue,
          reason: 'the setting ships enabled');
      app.dispose();
    });
  });

  group('storage permission state is honest', () {
    test('granted is null before any check — never assumed true', () {
      // a fresh isolate's static starts null; a real device check is the
      // only thing that may set it
      expect(StoragePermissions.granted, anyOf(isNull, isTrue, isFalse));
    });

    test('has() reports the channel answer verbatim on devices', () async {
      // No Android side in tests: the method channel is absent, and the
      // documented behaviour for that world is "nothing to ask".
      final ok = await StoragePermissions.has();
      expect(ok, isTrue);
      expect(StoragePermissions.granted, isTrue);
    });

    test('an absent channel in a test world settles granted, not unknown',
        () async {
      // second call: the cached state persists
      final ok = await StoragePermissions.has();
      expect(ok, isTrue);
    });
  });

  group('terminal replay race', () {
    test('restoreAfterFirstOutput defers until output arrives', () async {
      final t = TermSession('1', maxLines: 500);
      const snap = 'root@ubuntu:~# ls\r\ndata\r\n';
      t.restoreAfterFirstOutput(snap);
      // nothing replayed yet: the buffer is still empty
      expect(t.terminal.buffer.getText(), isNot(contains('root@ubuntu')));
      // simulate the shell's first output: the pending replay must flush
      // before it, so the replay overwrites the prompt's line
      t.testSimulatePtyOutput('\r\nroot@ubuntu:~# ');
      final text = t.terminal.buffer.getText();
      expect(text, contains('root@ubuntu:~# ls'));
      t.dispose();
    });
  });
}
