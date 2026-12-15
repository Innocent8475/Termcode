import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// Material switch, medium size (scaled down a little), themed from the JSON colours.
class AppSwitch extends StatelessWidget {
  const AppSwitch({super.key, required this.value, required this.onChanged});
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return SizedBox(
      width: 50,
      height: 32,
      child: Transform.scale(
        scale: 0.86,
        child: Switch(
          value: value,
          onChanged: onChanged,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          thumbColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? c.btnFg : c.muted,
          ),
          trackColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? c.btnBg : c.chipActive,
          ),
          // Off state keeps a visible outline so the switch reads as a control.
          trackOutlineColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected)
                ? Colors.transparent
                : c.border,
          ),
          trackOutlineWidth: const WidgetStatePropertyAll(1.4),
        ),
      ),
    );
  }
}
