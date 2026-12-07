import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:material_ui/material_ui.dart';

import '../../config/app_config.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_text.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_slider.dart';
import '../../widgets/app_switch.dart';
import '../../widgets/pressable.dart';
import '../../widgets/round_button.dart';

/// Page frame: solid header (back button, centred title) with a hairline
/// divider, scrolling body. Same layout as the old veiled header — only the
/// background is solid now: the colour fills the status-bar area, the row
/// keeps its normal inset, the body keeps its top padding.
class SettingsScaffold extends StatelessWidget {
  const SettingsScaffold({
    super.key,
    required this.title,
    required this.children,
    this.action,
  });
  final String title;
  final List<Widget> children;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final m = MediaQuery.of(context);
    final g = context.gutter;
    return Scaffold(
      backgroundColor: c.bg,
      body: Stack(
        children: [
          Positioned.fill(
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                g,
                76 + m.padding.top,
                g,
                40 + m.padding.bottom,
              ),
              children: children,
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Container(
              decoration: BoxDecoration(
                color: c.bg,
                border: Border(bottom: BorderSide(color: c.divider, width: 1)),
              ),
              padding: EdgeInsets.fromLTRB(g, m.padding.top + 8, g, 14),
              child: Row(
                children: [
                  RoundButton(
                    icon: IconsaxPlusBroken.arrow_left_1,
                    onTap: () => Navigator.pop(context),
                    semanticLabel: 'Back',
                  ),
                  Expanded(
                    child: Text(
                      title,
                      textAlign: TextAlign.center,
                      style: AppText.headerTitle.copyWith(color: c.ink),
                    ),
                  ),
                  SizedBox(width: context.sz('iconButton'), child: action),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// design.md §9: label above a white card with inset dividers.
class SGroup extends StatelessWidget {
  const SGroup({super.key, this.label, required this.rows, this.footer});
  final String? label;
  final List<Widget> rows;
  final String? footer;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (label != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 26, 16, 10),
            child: Text(
              label!,
              style: AppText.small.copyWith(fontSize: 15.5, color: c.muted),
            ),
          )
        else
          const SizedBox(height: 16),
        Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: context.rad('card'),
          ),
          child: Column(
            children: [
              for (var i = 0; i < rows.length; i++) ...[
                rows[i],
                if (i < rows.length - 1)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Container(height: 1, color: c.divider),
                  ),
              ],
            ],
          ),
        ),
        if (footer != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: Text(
              footer!,
              style: AppText.caption.copyWith(color: c.muted),
            ),
          ),
      ],
    );
  }
}

class SRow extends StatelessWidget {
  const SRow({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.danger = false,
  });
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Pressable(
      scale: 1,
      onTap: onTap,
      builder: (_, pressed) => AnimatedContainer(
        duration: context.cfg.motion('fast'),
        color: pressed ? c.neutralActive : Colors.transparent,
        padding: const EdgeInsets.fromLTRB(20, 14, 16, 14),
        child: Row(
          children: [
            Icon(icon, size: 24, color: danger ? c.danger : c.ink),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppText.settingsItem.copyWith(
                      color: danger ? c.danger : c.ink,
                    ),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      style: AppText.small.copyWith(color: c.muted),
                    ),
                ],
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

class SNav extends StatelessWidget {
  const SNav({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.value,
    required this.onTap,
  });
  final IconData icon;
  final String title;
  final String? subtitle;
  final String? value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return SRow(
      icon: icon,
      title: title,
      subtitle: subtitle,
      onTap: onTap,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (value != null)
            Text(value!, style: AppText.small.copyWith(color: c.muted)),
          const SizedBox(width: 6),
          Icon(IconsaxPlusBroken.arrow_right_3, size: 20, color: c.ink),
        ],
      ),
    );
  }
}

class SToggle extends StatelessWidget {
  const SToggle({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });
  final IconData icon;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => SRow(
    icon: icon,
    title: title,
    subtitle: subtitle,
    onTap: () => onChanged(!value),
    trailing: AppSwitch(value: value, onChanged: onChanged),
  );
}

class SInfo extends StatelessWidget {
  const SInfo({
    super.key,
    required this.icon,
    required this.title,
    required this.value,
  });
  final IconData icon;
  final String title, value;
  @override
  Widget build(BuildContext context) => SRow(
    icon: icon,
    title: title,
    trailing: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 190),
      child: Text(
        value,
        maxLines: 2,
        textAlign: TextAlign.right,
        overflow: TextOverflow.ellipsis,
        style: AppText.small.copyWith(color: context.c.muted),
      ),
    ),
  );
}

class SSlider extends StatelessWidget {
  const SSlider({
    super.key,
    required this.icon,
    required this.title,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.divisions,
    this.format,
  });
  final IconData icon;
  final String title;
  final double value, min, max;
  final int? divisions;
  final String Function(double)? format;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
      child: Column(
        children: [
          Row(
            children: [
              Icon(icon, size: 24, color: c.ink),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  title,
                  style: AppText.settingsItem.copyWith(color: c.ink),
                ),
              ),
              Text(
                format?.call(value) ?? value.toStringAsFixed(1),
                style: AppText.small.copyWith(color: c.muted),
              ),
            ],
          ),
          const SizedBox(height: 4),
          AppSlider(
            value: value,
            min: min,
            max: max,
            divisions: divisions,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

class SChoice extends StatelessWidget {
  const SChoice({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    required this.options,
    required this.selected,
    required this.onChanged,
  });
  final IconData icon;
  final String title;
  final String? subtitle;
  final List<(String, String)> options; // (value, label)
  final String selected;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 24, color: c.ink),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: AppText.settingsItem.copyWith(color: c.ink),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        style: AppText.small.copyWith(color: c.muted),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (v, l) in options)
                ChoiceChipButton(
                  label: l,
                  selected: selected == v,
                  onTap: () => onChanged(v),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
