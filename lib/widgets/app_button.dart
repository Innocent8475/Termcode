import 'package:material_ui/material_ui.dart';

import '../config/app_config.dart';
import '../theme/app_colors.dart';
import '../theme/app_text.dart';
import 'pressable.dart';

enum AppButtonKind { primary, secondary }

/// design.md §6.1/6.2: full-width pill. Primary = btnBg, secondary = chip.
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    this.onTap,
    this.kind = AppButtonKind.primary,
    this.icon,
    this.destructive = false,
  });

  final String label;
  final VoidCallback? onTap;
  final AppButtonKind kind;
  final IconData? icon;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final primary = kind == AppButtonKind.primary;
    final disabled = onTap == null;
    return Pressable(
      onTap: onTap,
      scale: 0.99,
      builder: (context, pressed) {
        final Color fill = primary
            ? (disabled
                  ? c.disabled
                  : destructive
                  ? c.danger
                  : c.btnBg)
            : (pressed ? c.chipActive : c.chip);
        final Color fg = primary
            ? (destructive ? Colors.white : c.btnFg)
            : c.ink;
        return AnimatedContainer(
          duration: context.cfg.motion('fast'),
          height: context.sz('button'),
          width: double.infinity,
          decoration: BoxDecoration(
            color: fill,
            borderRadius: context.rad('button'),
          ),
          alignment: Alignment.center,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 20.8, color: fg),
                const SizedBox(width: 10),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.buttonSm.copyWith(color: fg),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// design.md §6.6 dialog action button (small radius).
class DialogButton extends StatelessWidget {
  const DialogButton({
    super.key,
    required this.label,
    required this.onTap,
    this.primary = false,
    this.destructive = false,
  });

  final String label;
  final VoidCallback? onTap;
  final bool primary;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Pressable(
      onTap: onTap,
      scale: 0.97,
      builder: (context, pressed) {
        final fill = primary ? (destructive ? c.danger : c.btnBg) : c.surface;
        final fg = primary ? (destructive ? Colors.white : c.btnFg) : c.ink;
        return Container(
          height: context.sz('buttonSmall'),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: context.rad('smallElement'),
            border: primary ? null : Border.all(color: c.border),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: AppText.buttonSm.copyWith(fontSize: 16.5, color: fg),
          ),
        );
      },
    );
  }
}

/// Small chip used for filters and choices (selected = btnBg).
class ChoiceChipButton extends StatelessWidget {
  const ChoiceChipButton({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Pressable(
      scale: 0.96,
      onTap: onTap,
      builder: (_, _) => AnimatedContainer(
        duration: context.cfg.motion('base'),
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: selected ? c.btnBg : c.chip,
          borderRadius: context.rad('chip'),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 18, color: selected ? c.btnFg : c.ink),
              const SizedBox(width: 8),
            ],
            Text(
              label,
              style: AppText.chip.copyWith(
                fontSize: 15,
                color: selected ? c.btnFg : c.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
