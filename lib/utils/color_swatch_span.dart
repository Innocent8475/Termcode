import 'package:material_ui/material_ui.dart';
import 'package:re_editor/re_editor.dart';

import 'color_swatch.dart';

/// The editor's color decorators, VS Code style: a colored swatch glyph
/// rendered directly beside every color value the line contains —
/// `#FF5733` gets a little orange square, `rgb(255, 87, 51)` the same,
/// `hsl(11, 100%, 60%)` and named colors (`chartreuse`) too.
///
/// This plugs into re_editor's official [CodeLineSpanBuilder] hook: the
/// syntax-highlighted spans of a line are post-processed here, and every
/// color literal is wrapped with a swatch span. The swatch is a filled
/// unicode square colored with the parsed value — it stays inline in the
/// text flow, so it can never drift out of place while scrolling/editing,
/// and it works on every platform without touching the render pipeline.
///
/// The caret/selection indexes would shift if the swatch were inserted
/// INTO the text — it is not: this only builds the RENDER span tree, the
/// underlying code text is untouched, so editing, find & replace and the
/// cursor behave exactly as before.
class ColorSwatchSpanBuilder {
  const ColorSwatchSpanBuilder(this.baseStyle);

  /// The editor's base text style (for the swatch's own font size and
  /// family — it must sit on the same line metrics as the code).
  final TextStyle baseStyle;

  TextSpan build({
    required BuildContext context,
    required int index,
    required CodeLine codeLine,
    required TextSpan textSpan,
    required TextStyle style,
  }) {
    return _transform(textSpan);
  }

  /// Walks the highlight span tree; any plain-text leaf (a highlight node)
  /// has its color literals wrapped with swatch spans.
  TextSpan _transform(TextSpan span) {
    final text = span.text;
    if (text != null && text.isNotEmpty) {
      return _swatchText(span, text);
    }
    final children = span.children;
    if (children == null || children.isEmpty) return span;
    var changed = false;
    final out = <InlineSpan>[];
    for (final c in children) {
      if (c is TextSpan) {
        final t = _transform(c);
        changed = changed || !identical(t, c);
        out.add(t);
      } else {
        out.add(c);
      }
    }
    if (!changed) return span;
    return TextSpan(style: span.style, children: out);
  }

  TextSpan _swatchText(TextSpan span, String text) {
    List<InlineSpan>? out;

    void plain(int from, int to) {
      (out ??= []).add(
        TextSpan(text: text.substring(from, to), style: span.style),
      );
    }

    var i = 0;
    var last = 0;
    while (i < text.length) {
      final lit = matchColorLiteral(text, i);
      if (lit == null) {
        i++;
        continue;
      }
      // A color literal in code must not sit inside an identifier or a
      // longer hex blob (e.g. the middle of "0xFF5733"): it starts either
      // at the beginning of the line or after a non-word character.
      if (i > 0 && _isWord(text.codeUnitAt(i - 1))) {
        i = lit.end; // skip past, no decoration
        continue;
      }
      if (last < i) plain(last, i);
      (out ??= []).addAll(
        _swatchSpans(span, text.substring(i, lit.end), lit.color),
      );
      i = last = lit.end;
    }
    if (out == null) return span; // no colors on this leaf
    if (last < text.length) plain(last, text.length);
    return TextSpan(children: out, style: span.style);
  }

  static bool _isWord(int c) =>
      (c >= 0x30 && c <= 0x39) ||
      (c >= 0x41 && c <= 0x5a) ||
      (c >= 0x61 && c <= 0x7a) ||
      c == 0x5f; // digits, letters, underscore

  /// `[value][space][swatch]` — swatch directly beside the value.
  List<InlineSpan> _swatchSpans(TextSpan span, String literal, Color color) {
    final base = span.style ?? baseStyle;
    return [
      TextSpan(text: literal, style: span.style),
      TextSpan(text: ' ', style: span.style), // visual gap before the swatch
      TextSpan(
        text: '■',
        style: base.copyWith(
          color: color,
          fontSize: (base.fontSize ?? 14) * 0.72,
          height: base.height,
          fontFamily: base.fontFamily,
          fontWeight: FontWeight.w600,
          // baseline keeps the square aligned with the value's midline
          textBaseline: TextBaseline.alphabetic,
        ),
      ),
    ];
  }
}
