import 'package:material_ui/material_ui.dart';

import '../config/app_config.dart';
import '../theme/app_colors.dart';

/// design.md §11.3 plain value slider: 6 high track, white pill thumb 28x22.
class AppSlider extends StatelessWidget {
  const AppSlider({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.divisions,
  });

  final double value, min, max;
  final int? divisions;
  final ValueChanged<double> onChanged;

  static const _thumbW = 28.0;
  static const _thumbH = 22.0;

  double _snap(double v) {
    var x = v.clamp(min, max).toDouble();
    if (divisions != null) {
      final step = (max - min) / divisions!;
      x = min + ((x - min) / step).round() * step;
    }
    return x;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final r = context.cfg.br('switch');
    return LayoutBuilder(
      builder: (context, box) {
        final trackW = box.maxWidth - _thumbW;
        final frac = ((value - min) / (max - min)).clamp(0.0, 1.0).toDouble();
        final thumbX = frac * trackW;

        void update(Offset local) {
          final f = ((local.dx - _thumbW / 2) / trackW)
              .clamp(0.0, 1.0)
              .toDouble();
          onChanged(_snap(min + f * (max - min)));
        }

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => update(d.localPosition),
          onHorizontalDragUpdate: (d) => update(d.localPosition),
          child: SizedBox(
            height: 36,
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                Container(
                  height: 6,
                  decoration: BoxDecoration(
                    color: c.chipActive,
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
                Container(
                  height: 6,
                  width: thumbX + _thumbW / 2,
                  decoration: BoxDecoration(
                    color: c.btnBg,
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
                Positioned(
                  left: thumbX,
                  child: Container(
                    width: _thumbW,
                    height: _thumbH,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: r,
                      boxShadow: const [
                        BoxShadow(color: Color(0x1F000000), blurRadius: 3),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
