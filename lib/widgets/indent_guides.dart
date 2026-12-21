import 'package:flutter/material.dart';
import 'package:material_ui/material_ui.dart';
import 'package:re_editor/re_editor.dart';

import '../theme/app_colors.dart';

/// Indent guides for the editor gutter: one vertical hairline per indent
/// level of each visible line, drawn over the code area (Settings >
/// Gutter and cursor > Indent guides).
///
/// re_editor's indicator builder hands us the editing controller; we derive
/// each line's indent from the line text itself and paint the columns with
/// a CustomPainter, aligned to the code font's space width.
class IndentGuides extends StatelessWidget {
  const IndentGuides({
    super.key,
    required this.controller,
    required this.notifier,
    required this.fontSize,
    required this.fontFamily,
    required this.tabSize,
  });

  final CodeLineEditingController controller;
  final CodeIndicatorValueNotifier notifier;
  final double fontSize;
  final String fontFamily;
  final int tabSize;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return ValueListenableBuilder<CodeIndicatorValue?>(
      valueListenable: notifier,
      builder: (context, value, _) {
        if (value == null) return const SizedBox.shrink();
        // one space's width in this font, measured once per build
        final spaceW = _measureSpaceWidth();
        final unit = spaceW * (tabSize <= 0 ? 2 : tabSize);
        if (unit <= 0) return const SizedBox.shrink();

        return IgnorePointer(
          child: CustomPaint(
            size: Size(double.infinity, double.infinity),
            painter: _IndentGuidesPainter(
              paragraphs: value.paragraphs,
              controller: controller,
              unit: unit,
              color: c.border.fade(0.45),
              lineH: fontSize * 1.5,
            ),
          ),
        );
      },
    );
  }

  double _measureSpaceWidth() {
    // the space advance of the editor font at its size; falls back to a
    // sane monospace estimate if the font is unavailable
    final style = TextStyle(fontFamily: fontFamily, fontSize: fontSize);
    final tp = TextPainter(
      text: TextSpan(text: '    ', style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    return tp.width / 4;
  }
}

class _IndentGuidesPainter extends CustomPainter {
  _IndentGuidesPainter({
    required this.paragraphs,
    required this.controller,
    required this.unit,
    required this.color,
    required this.lineH,
  });

  final List<CodeLineRenderParagraph> paragraphs;
  final CodeLineEditingController controller;
  final double unit;
  final Color color;
  final double lineH;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final lines = controller.codeLines;
    for (final p in paragraphs) {
      if (p.index < 0 || p.index >= lines.length) continue;
      final text = lines[p.index].text;
      // leading whitespace width in characters (a tab counts as the unit)
      var w = 0;
      var levels = 0;
      for (var i = 0; i < text.length; i++) {
        final ch = text[i];
        if (ch == ' ') {
          w++;
        } else if (ch == '\t') {
          w = (w ~/ unit + 1) * unit.toInt();
        } else {
          break;
        }
        if (w >= (levels + 1) * unit) levels++;
      }
      for (var lv = 1; lv <= levels; lv++) {
        final x = lv * unit;
        final y0 = p.top;
        final y1 = p.bottom;
        if (y1 <= 0 || y0 >= size.height) continue;
        canvas.drawLine(Offset(x, y0), Offset(x, y1), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_IndentGuidesPainter old) =>
      old.paragraphs != paragraphs ||
      old.unit != unit ||
      old.controller != controller;
}
