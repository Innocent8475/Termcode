/// Color literal parsing for the editor's color decorators — the same
/// formats the web accepts: #RGB/#RRGGBB/#RRGGBBAA, rgb()/rgba(),
/// hsl()/hsla() and the 147 CSS named colors (a red, a green, a chartreuse
/// — the full CSS Color Module list).
///
/// Used by the editor's span builder: a recognized literal gets a small
/// colored swatch rendered right beside the value, VS Code style.
library;

import 'dart:ui';

/// A color literal found in [text] starting at [start]: the literal's end
/// index and its parsed [Color], or null when nothing matches there.
class ColorLiteral {
  const ColorLiteral(this.end, this.color);
  final int end;
  final Color color;
}

/// Whether [name] is a CSS named color (case-insensitive).
bool isNamedColor(String name) => _namedColors.containsKey(name.toLowerCase());

/// Scans [text] for a color literal starting at [start]. Returns the match
/// (end index + parsed color) or null when [start] does not begin one.
///
/// A named color only matches when it ends at a word boundary and is NOT
/// part of an identifier (a CSS property like `background:` must never
/// half-match `back`…); hex/rgb()/hsl() must start after a non-word char.
ColorLiteral? matchColorLiteral(String text, int start) {
  final n = text.length;
  if (start >= n) return null;
  final c = text.codeUnitAt(start);

  // #hex
  if (c == 0x23) {
    var i = start + 1;
    while (i < n && _isHex(text.codeUnitAt(i))) {
      i++;
    }
    final digits = i - start - 1;
    final color = switch (digits) {
      3 => _hex3(text.substring(start + 1, i)),
      4 => _hex4(text.substring(start + 1, i)),
      6 => _hex6(text.substring(start + 1, i)),
      8 => _hex8(text.substring(start + 1, i)),
      _ => null,
    };
    if (color != null) return ColorLiteral(i, color);
    return null;
  }

  // rgb()/rgba()/hsl()/hsla() — and named colors
  if (_isAlpha(c)) {
    var i = start;
    while (i < n && _isAlnum(text.codeUnitAt(i))) {
      i++;
    }
    final word = text.substring(start, i).toLowerCase();
    final fun =
        word == 'rgb' || word == 'rgba' || word == 'hsl' || word == 'hsla';
    if (fun) {
      final m = _matchFunc(text, i, word);
      if (m != null) return m;
      return null;
    }
    final named = _namedColors[word];
    if (named != null && !_isAlnum(i < n ? text.codeUnitAt(i) : 0)) {
      return ColorLiteral(i, named);
    }
  }
  return null;
}

/// Matches the "(…)" part of rgb()/rgba()/hsl()/hsla() after the function
/// name; [i] points just past the name.
ColorLiteral? _matchFunc(String text, int i, String word) {
  final n = text.length;
  while (i < n && (text[i] == ' ' || text[i] == '\t')) {
    i++;
  }
  if (i >= n || text[i] != '(') return null;
  var depth = 1;
  final argsStart = ++i;
  while (i < n && depth > 0) {
    final ch = text[i];
    if (ch == '(') depth++;
    if (ch == ')') depth--;
    i++;
  }
  if (depth != 0) return null;
  final args = text
      .substring(argsStart, i - 1)
      .split(',')
      .map((s) => s.trim())
      .toList();
  if (args.length < 3) return null;
  final isHsl = word.startsWith('hsl');
  final alphaArg = args.length > 3 ? args[3] : null;
  final color = isHsl
      ? _hsl(args[0], args[1], args[2], alphaArg)
      : _rgb(args[0], args[1], args[2], alphaArg);
  if (color == null) return null;
  // the literal only counts when followed by a boundary, not an identifier
  if (i < n && _isAlnum(text.codeUnitAt(i))) return null;
  return ColorLiteral(i, color);
}

Color? _rgb(String r, String g, String b, String? a) {
  final rr = _percent(r), gg = _percent(g), bb = _percent(b);
  if (rr == null || gg == null || bb == null) return null;
  final alpha = a == null ? 255.0 : _alpha(a);
  if (alpha == null) return null;
  return Color.fromARGB(
    alpha.round().clamp(0, 255),
    rr.round().clamp(0, 255),
    gg.round().clamp(0, 255),
    bb.round().clamp(0, 255),
  );
}

Color? _hsl(String h, String s, String l, String? a) {
  final deg = _angle(h);
  final sat = _pct100(s), lig = _pct100(l);
  if (deg == null || sat == null || lig == null) return null;
  final alpha = a == null ? 255.0 : _alpha(a);
  if (alpha == null) return null;

  final satN = sat / 100, ligN = lig / 100;
  final c = (1 - (2 * ligN - 1).abs()) * satN;
  final hp = (deg % 360) / 60;
  final x = c * (1 - (hp % 2 - 1).abs());
  final (r1, g1, b1) = switch (hp) {
    < 1 => (c, x, 0.0),
    < 2 => (x, c, 0.0),
    < 3 => (0.0, c, x),
    < 4 => (0.0, x, c),
    < 5 => (x, 0.0, c),
    _ => (c, 0.0, x),
  };
  final m = ligN - c / 2;
  int scale(double v) => ((v + m).clamp(0.0, 1.0) * 255).round();
  return Color.fromARGB(
    alpha.round().clamp(0, 255),
    scale(r1),
    scale(g1),
    scale(b1),
  );
}

/// An argument like "255" or "80%" in 0…255 (percents scale to 255).
double? _percent(String s) {
  final v = double.tryParse(s);
  if (v != null) return v.clamp(-255, 255);
  if (s.endsWith('%')) {
    final p = double.tryParse(s.substring(0, s.length - 1));
    if (p != null) return (p / 100 * 255).clamp(-255, 255);
  }
  return null;
}

/// An hsl saturation/lightness argument like "100%" or "0.6" in 0…100.
double? _pct100(String s) {
  final v = double.tryParse(s);
  if (v != null) return v.clamp(0, 1) * 100;
  if (s.endsWith('%')) {
    final p = double.tryParse(s.substring(0, s.length - 1));
    if (p != null) return p.clamp(0, 100);
  }
  return null;
}

/// An hsl hue: "120", "120deg", "0.5turn" → degrees.
double? _angle(String s) {
  final v = double.tryParse(s);
  if (v != null) return v;
  if (s.endsWith('deg')) return double.tryParse(s.substring(0, s.length - 3));
  if (s.endsWith('turn')) {
    final t = double.tryParse(s.substring(0, s.length - 4));
    if (t != null) return t * 360;
  }
  if (s.endsWith('rad')) {
    final r = double.tryParse(s.substring(0, s.length - 3));
    if (r != null) return r * 57.29577951308232;
  }
  return null;
}

/// An alpha argument: "0.5" or "50%" → 0…255.
double? _alpha(String s) {
  final v = double.tryParse(s);
  if (v != null) return v.clamp(0, 1) * 255;
  if (s.endsWith('%')) {
    final p = double.tryParse(s.substring(0, s.length - 1));
    if (p != null) return (p / 100 * 255).clamp(0, 255);
  }
  return null;
}

Color? _hex3(String h) => Color.fromARGB(
  255,
  int.parse(h.substring(0, 1) * 2, radix: 16),
  int.parse(h.substring(1, 2) * 2, radix: 16),
  int.parse(h.substring(2, 3) * 2, radix: 16),
);

Color? _hex4(String h) => Color.fromARGB(
  int.parse(h.substring(3, 4) * 2, radix: 16),
  int.parse(h.substring(0, 1) * 2, radix: 16),
  int.parse(h.substring(1, 2) * 2, radix: 16),
  int.parse(h.substring(2, 3) * 2, radix: 16),
);

Color? _hex6(String h) => Color.fromARGB(
  255,
  int.parse(h.substring(0, 2), radix: 16),
  int.parse(h.substring(2, 4), radix: 16),
  int.parse(h.substring(4, 6), radix: 16),
);

Color? _hex8(String h) => Color.fromARGB(
  int.parse(h.substring(6, 8), radix: 16),
  int.parse(h.substring(0, 2), radix: 16),
  int.parse(h.substring(2, 4), radix: 16),
  int.parse(h.substring(4, 6), radix: 16),
);

bool _isHex(int c) =>
    (c >= 0x30 && c <= 0x39) ||
    (c >= 0x61 && c <= 0x66) ||
    (c >= 0x41 && c <= 0x46);
bool _isAlpha(int c) => (c >= 0x61 && c <= 0x7a) || (c >= 0x41 && c <= 0x5a);
bool _isAlnum(int c) =>
    (c >= 0x30 && c <= 0x39) ||
    (c >= 0x61 && c <= 0x7a) ||
    (c >= 0x41 && c <= 0x5a) ||
    c == 0x5f;

/// The 147 CSS named colors with their hex values (from the CSS Color
/// Module Level 3 named-colors table). Keyed lowercase.
final _namedColors = <String, Color>{
  for (final e in [
    ('aliceblue', 0xF0F8FF),
    ('antiquewhite', 0xFAEBD7),
    ('aqua', 0x00FFFF),
    ('aquamarine', 0x7FFFD4),
    ('azure', 0xF0FFFF),
    ('beige', 0xF5F5DC),
    ('bisque', 0xFFE4C4),
    ('black', 0x000000),
    ('blanchedalmond', 0xFFEBCD),
    ('blue', 0x0000FF),
    ('blueviolet', 0x8A2BE2),
    ('brown', 0xA52A2A),
    ('burlywood', 0xDEB887),
    ('cadetblue', 0x5F9EA0),
    ('chartreuse', 0x7FFF00),
    ('chocolate', 0xD2691E),
    ('coral', 0xFF7F50),
    ('cornflowerblue', 0x6495ED),
    ('cornsilk', 0xFFF8DC),
    ('crimson', 0xDC143C),
    ('cyan', 0x00FFFF),
    ('darkblue', 0x00008B),
    ('darkcyan', 0x008B8B),
    ('darkgoldenrod', 0xB8860B),
    ('darkgray', 0xA9A9A9),
    ('darkgreen', 0x006400),
    ('darkgrey', 0xA9A9A9),
    ('darkkhaki', 0xBDB76B),
    ('darkmagenta', 0x8B008B),
    ('darkolivegreen', 0x556B2F),
    ('darkorange', 0xFF8C00),
    ('darkorchid', 0x9932CC),
    ('darkred', 0x8B0000),
    ('darksalmon', 0xE9967A),
    ('darkseagreen', 0x8FBC8F),
    ('darkslateblue', 0x483D8B),
    ('darkslategray', 0x2F4F4F),
    ('darkslategrey', 0x2F4F4F),
    ('darkturquoise', 0x00CED1),
    ('darkviolet', 0x9400D3),
    ('deeppink', 0xFF1493),
    ('deepskyblue', 0x00BFFF),
    ('dimgray', 0x696969),
    ('dimgrey', 0x696969),
    ('dodgerblue', 0x1E90FF),
    ('firebrick', 0xB22222),
    ('floralwhite', 0xFFFAF0),
    ('forestgreen', 0x228B22),
    ('fuchsia', 0xFF00FF),
    ('gainsboro', 0xDCDCDC),
    ('ghostwhite', 0xF8F8FF),
    ('gold', 0xFFD700),
    ('goldenrod', 0xDAA520),
    ('gray', 0x808080),
    ('green', 0x008000),
    ('greenyellow', 0xADFF2F),
    ('grey', 0x808080),
    ('honeydew', 0xF0FFF0),
    ('hotpink', 0xFF69B4),
    ('indianred', 0xCD5C5C),
    ('indigo', 0x4B0082),
    ('ivory', 0xFFFFF0),
    ('khaki', 0xF0E68C),
    ('lavender', 0xE6E6FA),
    ('lavenderblush', 0xFFF0F5),
    ('lawngreen', 0x7CFC00),
    ('lemonchiffon', 0xFFFACD),
    ('lightblue', 0xADD8E6),
    ('lightcoral', 0xF08080),
    ('lightcyan', 0xE0FFFF),
    ('lightgoldenrodyellow', 0xFAFAD2),
    ('lightgray', 0xD3D3D3),
    ('lightgreen', 0x90EE90),
    ('lightgrey', 0xD3D3D3),
    ('lightpink', 0xFFB6C1),
    ('lightsalmon', 0xFFA07A),
    ('lightseagreen', 0x20B2AA),
    ('lightskyblue', 0x87CEFA),
    ('lightslategray', 0x778899),
    ('lightslategrey', 0x778899),
    ('lightsteelblue', 0xB0C4DE),
    ('lightyellow', 0xFFFFE0),
    ('lime', 0x00FF00),
    ('limegreen', 0x32CD32),
    ('linen', 0xFAF0E6),
    ('magenta', 0xFF00FF),
    ('maroon', 0x800000),
    ('mediumaquamarine', 0x66CDAA),
    ('mediumblue', 0x0000CD),
    ('mediumorchid', 0xBA55D3),
    ('mediumpurple', 0x9370DB),
    ('mediumseagreen', 0x3CB371),
    ('mediumslateblue', 0x7B68EE),
    ('mediumspringgreen', 0x00FA9A),
    ('mediumturquoise', 0x48D1CC),
    ('mediumvioletred', 0xC71585),
    ('midnightblue', 0x191970),
    ('mintcream', 0xF5FFFA),
    ('mistyrose', 0xFFE4E1),
    ('moccasin', 0xFFE4B5),
    ('navajowhite', 0xFFDEAD),
    ('navy', 0x000080),
    ('oldlace', 0xFDF5E6),
    ('olive', 0x808000),
    ('olivedrab', 0x6B8E23),
    ('orange', 0xFFA500),
    ('orangered', 0xFF4500),
    ('orchid', 0xDA70D6),
    ('palegoldenrod', 0xEEE8AA),
    ('palegreen', 0x98FB98),
    ('paleturquoise', 0xAFEEEE),
    ('palevioletred', 0xDB7093),
    ('papayawhip', 0xFFEFD5),
    ('peachpuff', 0xFFDAB9),
    ('peru', 0xCD853F),
    ('pink', 0xFFC0CB),
    ('plum', 0xDDA0DD),
    ('powderblue', 0xB0E0E6),
    ('purple', 0x800080),
    ('rebeccapurple', 0x663399),
    ('red', 0xFF0000),
    ('rosybrown', 0xBC8F8F),
    ('royalblue', 0x4169E1),
    ('saddlebrown', 0x8B4513),
    ('salmon', 0xFA8072),
    ('sandybrown', 0xF4A460),
    ('seagreen', 0x2E8B57),
    ('seashell', 0xFFF5EE),
    ('sienna', 0xA0522D),
    ('silver', 0xC0C0C0),
    ('skyblue', 0x87CEEB),
    ('slateblue', 0x6A5ACD),
    ('slategray', 0x708090),
    ('slategrey', 0x708090),
    ('snow', 0xFFFAFA),
    ('springgreen', 0x00FF7F),
    ('steelblue', 0x4682B4),
    ('tan', 0xD2B48C),
    ('teal', 0x008080),
    ('thistle', 0xD8BFD8),
    ('tomato', 0xFF6347),
    ('turquoise', 0x40E0D0),
    ('violet', 0xEE82EE),
    ('wheat', 0xF5DEB3),
    ('white', 0xFFFFFF),
    ('whitesmoke', 0xF5F5F5),
    ('yellow', 0xFFFF00),
    ('yellowgreen', 0x9ACD32),
  ])
    e.$1: Color(0xFF000000 | e.$2),
};
