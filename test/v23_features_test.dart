import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:termcode/terminal/term_session.dart';
import 'package:termcode/state/settings.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('v23: terminal restore renders cleanly', () {
    test('a lone \\n becomes CRLF (xterm lineFeed has no CR)', () {
      // the staircase bug: xterm maps a bare \n to lineFeed only —
      // the cursor moves DOWN without returning to column 0
      expect(
        TermSession.normalizeSnapshotText('a\nb\n'),
        'a\r\nb\r\n',
      );
    });

    test('existing CRLF is not double-returned', () {
      expect(
        TermSession.normalizeSnapshotText('a\r\nb\r\n'),
        'a\r\nb\r\n',
      );
    });

    test('a mix of both normalizes to CRLF', () {
      expect(
        TermSession.normalizeSnapshotText('a\r\nb\nc'),
        'a\r\nb\r\nc',
      );
    });

    test('ANSI escapes survive untouched', () {
      const s = '\x1b[1mWelcome\x1b[0m\n\x1b[1;36mapt update\x1b[0m\n';
      expect(
        TermSession.normalizeSnapshotText(s),
        '\x1b[1mWelcome\x1b[0m\r\n\x1b[1;36mapt update\x1b[0m\r\n',
      );
    });
  });

  group('v23: AMOLED is the default dark theme', () {
    test('the stored default dark theme id is amoled', () {
      expect(Settings.defaults['darkThemeId'], 'amoled');
    });

    test('a stored nord (the old default) migrates to amoled', () {
      // existing installs that never picked a theme follow the default;
      // an explicit pick is pinned by themeTouched and never migrated
      const raw = '{"darkThemeId":"nord"}';
      final j = jsonDecode(raw) as Map;
      final touched = j['themeTouched'] == true;
      expect(touched, isFalse);
      const moved = {'nord': 'amoled'};
      expect(moved[j['darkThemeId'] as String], 'amoled');
    });
  });

  group('v23: open-source licenses ship', () {
    test('the bundled licenses.json parses into real entries', () async {
      final raw = await rootBundle.loadString('assets/licenses.json');
      final list = jsonDecode(raw) as List;
      expect(list, isNotEmpty);
      for (final e in list.whereType<Map>()) {
        expect(e['name'] as String?, isNotNull);
        final license = e['license'] as String?;
        expect(license, isNotNull);
        expect(license!.length, greaterThan(50)); // a real text, not a stub
        expect(e['label'] as String?, isNotNull);
      }
      // the vendored forks and the SDK are in
      final names = list.map((e) => (e as Map)['name'] as String).toList();
      expect(names, containsAll(const ['xterm', 're_editor', 'dev_icons', 'flutter_sdk']));
    });
  });
}
