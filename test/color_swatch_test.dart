import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:termcode/utils/color_swatch.dart';

/// The color-decorator parser, pinned down: every web color format the
/// editor decorates with a swatch, and the non-colors it must NOT match
/// (a hex blob in the middle of a number, a CSS property, a URL path…).
void main() {
  Color? matchOne(String text) {
    final m = matchColorLiteral(text, 0);
    return m?.color;
  }

  group('hex colors', () {
    test('#RRGGBB', () {
      expect(matchOne('#FF5733'), const Color(0xFFFF5733));
      expect(matchOne('#ff5733'), const Color(0xFFFF5733)); // case-insensitive
    });
    test('#RGB shorthand', () {
      expect(matchOne('#F53'), const Color(0xFFFF5533));
    });
    test('#RRGGBBAA', () {
      expect(matchOne('#FF573380'), const Color(0x80FF5733));
    });
    test('#RGBA shorthand', () {
      expect(matchOne('#F538'), const Color(0x88FF5533));
    });
    test('incomplete hex is not a color', () {
      expect(matchOne('#FF573'), isNull); // 5 digits
      expect(matchOne('#'), isNull);
    });
  });

  group('rgb()/rgba()', () {
    test('rgb(255, 87, 51)', () {
      expect(matchOne('rgb(255, 87, 51)'), const Color(0xFFFF5733));
    });
    test('rgba with alpha', () {
      expect(matchOne('rgba(255, 87, 51, 0.5)'), const Color(0x80FF5733));
    });
    test('percent components', () {
      expect(matchOne('rgb(100%, 34%, 20%)'), const Color(0xFFFF5733));
    });
    test('unterminated function is not a color', () {
      expect(matchOne('rgb(255, 87'), isNull);
    });
    test('too few components is not a color', () {
      expect(matchOne('rgb(255, 87)'), isNull);
    });
  });

  group('hsl()/hsla()', () {
    test('hsl(11, 100%, 60%) — the user\'s example', () {
      // verified with python colorsys and the standard chroma method:
      // C=0.8, X=0.1467, m=0.2 → 255, 88, 51
      expect(matchOne('hsl(11, 100%, 60%)'), const Color(0xFFFF5833));
    });
    test('hsla with alpha', () {
      expect(matchOne('hsla(11, 100%, 60%, 0.5)'), const Color(0x80FF5833));
    });
    test('hsl(0, 100%, 50%) is red', () {
      expect(matchOne('hsl(0, 100%, 50%)'), const Color(0xFFFF0000));
    });
    test('hsl(120, 100%, 25%) is dark green', () {
      expect(matchOne('hsl(120, 100%, 25%)'), const Color(0xFF008000));
    });
    test('degrees suffix', () {
      expect(matchOne('hsl(120deg, 100%, 25%)'), const Color(0xFF008000));
    });
  });

  group('named colors', () {
    test('chartreuse', () {
      expect(matchOne('chartreuse'), const Color(0xFF7FFF00));
    });
    test('case-insensitive', () {
      expect(matchOne('CHARTREUSE'), const Color(0xFF7FFF00));
    });
    test('rebeccapurple', () {
      expect(matchOne('rebeccapurple'), const Color(0xFF663399));
    });
    test('an unknown word is not a color', () {
      expect(matchOne('chartreusey'), isNull);
      expect(matchOne('background'), isNull);
    });
  });

  group('embedded in code (matchColorLiteral at offset)', () {
    test('a literal inside a longer word is skipped', () {
      // "background: #FF5733" — the # is still found at its own index
      final text = 'color: #FF5733;';
      final m = matchColorLiteral(text, text.indexOf('#'));
      expect(m?.color, const Color(0xFFFF5733));
      expect(m?.end, text.indexOf(';'));
    });
    test('0xFF5733 (Dart constant) is not decorated', () {
      final text = 'Color(0xFF5733)';
      // scanning from the F of FF5733: preceded by 'x', a word char → skip
      final m = matchColorLiteral(text, text.indexOf('FF5733'));
      expect(m, isNull);
    });
    test('a css property never half-matches', () {
      expect(matchColorLiteral('background: red', 0), isNull);
      expect(
        matchColorLiteral('background: red', 'background: '.length)?.color,
        const Color(0xFFFF0000),
      );
    });
  });
}
