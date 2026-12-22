import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:termcode/state/app_state.dart';
import 'package:termcode/state/settings.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('v24: Graphite theme', () {
    test('ships with the exact given colours', () async {
      final raw = await rootBundle.loadString('assets/themes/graphite.json');
      final t = jsonDecode(raw) as Map;
      expect(t['id'], 'graphite');
      expect(t['name'], 'Graphite');
      expect(t['brightness'], 'dark');
      final colors = t['colors'] as Map;
      expect(colors['bg'], '#17191C');
      expect(colors['surface'], '#1D2024');
      expect(colors['ink'], '#E6E8EB');
      expect(colors['btnBg'], '#426F9F');
      expect(colors['danger'], '#F16B70');
      expect(colors['handle'], '#79A9E8');
      expect(colors['lineHighlight'], '#12FFFFFF');
      final syntax = t['syntax'] as Map;
      expect(syntax['keyword'], '#80A9E8');
      expect(syntax['type'], '#70C7C0');
      expect(syntax['string'], '#A5C98B');
      expect(syntax['number'], '#D9AC78');
      expect(syntax['comment'], '#777F89');
      expect(syntax['meta'], '#C39AE6');
      expect(syntax['literal'], '#80A9E8');
      // every colour is a real hex (or argb hex) value
      for (final v in [...colors.values, ...syntax.values]) {
        expect(v is String, isTrue);
        expect(
          RegExp(r'^#([0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$').hasMatch(v as String),
          isTrue,
          reason: '$v is not a hex colour',
        );
      }
    });
  });

  group('v24: App settings', () {
    test('confirmExit exists and defaults on', () {
      expect(Settings.defaults['confirmExit'], isTrue);
    });

    test('the text scale setting exists with a default of 1.0', () {
      expect(Settings.defaults['textScale'], 1.0);
    });
  });

  group('v24: per-file navigation state', () {
    test('TabNav carries line, column and scroll', () {
      final n = TabNav.of(12, 4, 34.5);
      expect(n.line, 12);
      expect(n.col, 4);
      expect(n.scroll, 34.5);
    });
  });

  group('v24: changelog rewritten with app versions', () {
    test('no internal version markers remain', () async {
      final raw = await rootBundle.loadString('assets/changelog.md');
      expect(raw, isNot(contains('v6 project')));
      expect(raw, isNot(contains(RegExp(r'^## v\d+'))),
          reason: 'headings must use app versions, not internal v-numbers');
      expect(raw, contains('## 0.9.8'));
      expect(raw, contains('## 0.8.0'));
      expect(raw, contains('## 0.6.0'));
      expect(raw, contains('## 0.5.x / 0.4.x — Foundations'));
    });
  });

  group('v24: licenses still ship', () {
    test('the bundled licenses.json parses into real entries', () async {
      final raw = await rootBundle.loadString('assets/licenses.json');
      final list = jsonDecode(raw) as List;
      expect(list, isNotEmpty);
    });
  });
}
