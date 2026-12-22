import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:material_ui/material_ui.dart';

import '../../config/app_config.dart';
import '../../config/app_paths.dart';
import '../../state/app_state.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_text.dart';
import '../../theme/app_theme.dart';
import '../../widgets/pressable.dart';
import '../../widgets/toast.dart';
import 'settings_widgets.dart';
import 'theme_import.dart';

/// Every theme JSON found in assets/themes and TermCode/themes.
class ThemesPage extends StatelessWidget {
  const ThemesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = context.c;
    final st = s.settings;
    final follow = st.b('followSystem');

    bool isSelected(AppThemeDef t) => follow
        ? (t.id ==
              (t.brightness == Brightness.dark
                  ? st.s('darkThemeId')
                  : st.s('lightThemeId')))
        : t.id == st.s('themeId');

    Widget card(AppThemeDef t) {
      final sel = isSelected(t);
      final p = t.colors;
      return Pressable(
        scale: 0.99,
        onTap: () => s.selectTheme(t),
        builder: (_, pressed) => AnimatedContainer(
          duration: context.cfg.motion('fast'),
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: context.rad('card'),
            border: Border.all(
              color: sel ? c.ink : Colors.transparent,
              width: 1.4,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 74,
                height: 56,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: p.bg,
                  borderRadius: context.rad('smallCard'),
                  border: Border.all(color: p.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      height: 5,
                      width: 40,
                      decoration: BoxDecoration(
                        color: p.syntax.keyword,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Container(
                      height: 5,
                      width: 30,
                      decoration: BoxDecoration(
                        color: p.syntax.string,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Container(
                      height: 5,
                      width: 48,
                      decoration: BoxDecoration(
                        color: p.ink,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.name,
                      style: AppText.bodyMedium.copyWith(color: c.ink),
                    ),
                    Text(
                      '${t.brightness == Brightness.dark ? 'Dark' : 'Light'} · ${t.source}',
                      style: AppText.small.copyWith(color: c.muted),
                    ),
                  ],
                ),
              ),
              if (sel)
                Icon(IconsaxPlusBroken.tick_circle, size: 24, color: c.ink),
            ],
          ),
        ),
      );
    }

    return SettingsScaffold(
      title: 'Appearance',
      children: [
        SGroup(
          rows: [
            SToggle(
              icon: IconsaxPlusBroken.mobile,
              title: 'Follow system',
              subtitle: 'Pick a light and a dark theme, the phone chooses',
              value: follow,
              onChanged: (v) => s.setSetting('followSystem', v),
            ),
          ],
        ),
        SGroup(
          label: 'Text size',
          footer: 'Moves the whole app together - menus, buttons, lists. '
              'The code editor and terminal keep their own font sizes.',
          rows: [
            SSlider(
              icon: IconsaxPlusBroken.text,
              title: 'App text size',
              value: st.d('textScale'),
              min: 0.85,
              max: 1.3,
              divisions: 9,
              format: (v) =>
                  v == 1.0 ? 'Default' : '${((v - 1) * 100).round()}%',
              onChanged: (v) => s.setSetting('textScale', v),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 26, 16, 10),
          child: Text(
            follow ? 'Tap a theme to use it for its brightness' : 'Themes',
            style: AppText.small.copyWith(fontSize: 15.5, color: c.muted),
          ),
        ),
        for (final t in s.themes) card(t),
        SGroup(
          footer:
              'Add a theme JSON file to assets/themes/ (needs a rebuild) or to:\n${AppPaths.themesDir}\nthen reload. _template.json there is a ready example.',
          rows: [
            SRow(
              icon: IconsaxPlusBroken.import_1,
              title: 'Import theme',
              subtitle: 'Pick a theme JSON from any storage',
              onTap: () => importThemeFlow(context),
            ),
            SRow(
              icon: IconsaxPlusBroken.refresh,
              title: 'Reload themes',
              onTap: () async {
                await s.reloadConfig();
                if (context.mounted)
                  showToast(context, '${s.themes.length} themes loaded');
              },
            ),
          ],
        ),
        if (s.configErrors.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Text(
              s.configErrors.join('\n'),
              style: AppText.caption.copyWith(color: c.danger),
            ),
          ),
      ],
    );
  }
}
