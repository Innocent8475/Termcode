import 'package:material_ui/material_ui.dart';

import '../config/app_config.dart';
import '../theme/app_colors.dart';
import 'pressable.dart';

/// design.md §6.4 round icon button. Size and corner radius come from app_config.json
/// (`size.iconButton`, `radius.iconButton`); pressed fill one step darker.
class RoundButton extends StatelessWidget {
  const RoundButton({
    super.key,
    this.icon,
    this.child,
    this.onTap,
    this.size,
    this.iconSize = 22,
    this.selected = false,
    this.filled = false,
    this.accent = false,
    this.flat = false,
    this.color,
    this.semanticLabel,
  });

  final IconData? icon;
  final Widget? child;
  final VoidCallback? onTap;
  final double? size;
  final double iconSize;
  final bool selected;

  /// Dark ink fill (btnBg/btnFg).
  final bool filled;

  /// Accent fill (the app's blue) — the "run / preview" action.
  final bool accent;
  final bool flat;
  final Color? color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = size ?? context.sz('iconButton');
    final radius = context.cfg.br('iconButton');
    return Pressable(
      onTap: onTap,
      scale: 0.94,
      semanticLabel: semanticLabel,
      builder: (context, pressed) {
        Color fill;
        Border? border;
        Color fg = color ?? c.ink;
        if (accent) {
          fill = pressed ? c.handle.fade(0.85) : c.handle;
          fg = Colors.white;
        } else if (filled) {
          fill = pressed ? c.btnBg.fade(0.85) : c.btnBg;
          fg = c.btnFg;
        } else if (selected) {
          fill = c.neutralActive;
          border = Border.all(color: c.border, width: 0.6);
        } else if (flat) {
          fill = pressed ? c.neutralActive : c.neutral;
        } else {
          fill = pressed ? c.neutral : c.surface;
          border = Border.all(color: c.border, width: 0.6);
        }
        return AnimatedContainer(
          duration: context.cfg.motion('fast'),
          width: s,
          height: s,
          decoration: BoxDecoration(
            color: fill,
            borderRadius: radius,
            border: border,
          ),
          alignment: Alignment.center,
          child: IconTheme(
            data: IconThemeData(color: fg, size: iconSize),
            child: child ?? Icon(icon, color: fg, size: iconSize),
          ),
        );
      },
    );
  }
}
