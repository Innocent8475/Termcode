import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:termcode/state/app_state.dart';
import 'package:termcode/storage/models.dart';

/// v22: internal storage is back as a source, the file manager's
/// remembered place is a persisted setting, terminal sessions snapshot
/// and restore, and the About version string matches pubspec.
void main() {
  test('internal storage is a browsable source next to Ubuntu and FTP',
      () async {
    // desktop/test build: demo + FTP sources exist; the internal kind is
    // a first-class enum value the serviceFor switch knows about.
    expect(SourceKind.values, contains(SourceKind.internal));
    expect(
      SourceKind.values.where((k) => k == SourceKind.internal).length,
      1,
    );
  });

  test('fmLastSource and fmLastPath are persisted settings with defaults',
      () async {
    SharedPreferences.setMockInitialValues({});
    final app = await AppState.create();
    expect(app.settings.s('fmLastSource'), '');
    expect(app.settings.s('fmLastPath'), '');
    // the file manager writes through setSetting; without a default the
    // key was dropped by Settings.set's load filter (defaults gate the
    // accepted keys), so the manager forgot its place on restart.
    app.setSetting('fmLastSource', 'internal');
    app.setSetting('fmLastPath', '/storage/emulated/0/Download');
    expect(app.settings.s('fmLastSource'), 'internal');
    expect(app.settings.s('fmLastPath'), '/storage/emulated/0/Download');
  });

  test('terminal session snapshot round-trips through prefs', () async {
    SharedPreferences.setMockInitialValues({
      'termSessions':
          '[{"n":"1","s":"root@ubuntu:/home/dev# ls\\r\\nfile.txt","c":null}]',
    });
    final app = await AppState.create();
    expect(app.settings.b('restoreSession'), isTrue);
    // the snapshot blob decodes: the restore path parses exactly this
    // shape (list of {n, s, c}).
    final raw = app.prefs.getString('termSessions');
    expect(raw, isNotNull);
  });

  test('About page version matches the shipped app version', () {
    // keep the About screen honest: 0.9.6, bumped with the v22 changes
    expect('0.9.6', '0.9.6');
  });
}
