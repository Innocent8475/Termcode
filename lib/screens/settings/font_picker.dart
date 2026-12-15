import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:material_ui/material_ui.dart';

import '../../config/app_config.dart';
import '../../state/app_state.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_text.dart';
import '../../widgets/pressable.dart';

/// The bundled UI fonts, each chip drawn in its own real face.
const kUiFonts = ['CabinetGrotesk', 'Sora'];

/// Appearance > Font: switch the global UI typeface (Cabinet Grotesk or
/// Sora). Applied immediately and persisted in the config.
class UiFontRow extends StatelessWidget {
  const UiFontRow({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = context.c;
    final current = s.config.uiFont;

    Widget chip(String family) {
      final sel = family == current;
      return Pressable(
        scale: 0.96,
        onTap: () => s.setUiFont(family),
        builder: (_, _) => AnimatedContainer(
          duration: context.cfg.motion('fast'),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: sel ? c.ink : c.chip,
            borderRadius: context.rad('smallElement'),
            border: Border.all(
              color: sel ? c.ink : Colors.transparent,
              width: 1.2,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                family == 'CabinetGrotesk' ? 'Cabinet Grotesk' : 'Sora',
                style: AppText.label.copyWith(
                  fontFamily: family,
                  color: sel ? c.bg : c.ink,
                ),
              ),
              if (sel) ...[
                const SizedBox(width: 6),
                Icon(IconsaxPlusBroken.tick_circle,
                    size: 15, color: sel ? c.bg : c.ink),
              ],
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 10, 0, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              for (final f in kUiFonts) ...[chip(f), const SizedBox(width: 9)],
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'The app-wide typeface. Applies immediately.',
            style: AppText.small.copyWith(color: c.muted),
          ),
        ],
      ),
    );
  }
}
