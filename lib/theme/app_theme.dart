import 'package:material_ui/material_ui.dart';

import '../config/app_config.dart';
import 'app_colors.dart';
import 'app_text.dart';

/// A theme loaded from JSON (assets/themes/*.json or TermCode/themes on the phone).
class AppThemeDef {
  const AppThemeDef({
    required this.id,
    required this.name,
    required this.brightness,
    required this.colors,
    this.source = 'built-in',
  });
  final String id;
  final String name;
  final Brightness brightness;
  final AppColors colors;
  final String source;

  factory AppThemeDef.fromJson(
    Map<String, dynamic> j, {
    String source = 'built-in',
  }) {
    final id = j['id'];
    if (id is! String || id.isEmpty)
      throw const FormatException('missing "id"');
    final b = j['brightness'] == 'dark' ? Brightness.dark : Brightness.light;
    final base = b == Brightness.dark ? AppColors.dark : AppColors.light;
    return AppThemeDef(
      id: id,
      name: (j['name'] as String?) ?? id,
      brightness: b,
      colors: AppColors.fromJson(j, base),
      source: source,
    );
  }

  static const fallbackLight = AppThemeDef(
    id: 'warm_light',
    name: 'Warm Light',
    brightness: Brightness.light,
    colors: AppColors.light,
  );
  static const fallbackDark = AppThemeDef(
    id: 'warm_dark',
    name: 'Warm Dark',
    brightness: Brightness.dark,
    colors: AppColors.dark,
  );
}

/// design.md §17: NoSplash, transparent highlight/hover, transparent bottom sheet theme.
class AppTheme {
  AppTheme._();

  static ThemeData build(AppThemeDef def, AppConfig cfg) {
    final c = def.colors;
    final b = def.brightness;
    final base = b == Brightness.light ? ThemeData.light() : ThemeData.dark();
    return base.copyWith(
      scaffoldBackgroundColor: c.bg,
      canvasColor: c.bg,
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      hoverColor: Colors.transparent,
      splashColor: Colors.transparent,
      extensions: [c, cfg],
      colorScheme: ColorScheme(
        brightness: b,
        primary: c.btnBg,
        onPrimary: c.btnFg,
        secondary: c.btnBg,
        onSecondary: c.btnFg,
        error: c.danger,
        onError: Colors.white,
        surface: c.surface,
        onSurface: c.ink,
      ),
      textTheme: base.textTheme.apply(
        fontFamily: AppText.family,
        bodyColor: c.ink,
        displayColor: c.ink,
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: c.ink,
        selectionHandleColor: c.handle,
        selectionColor: c.handle.fade(0.25),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.transparent,
        modalBackgroundColor: Colors.transparent,
        elevation: 0,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: c.btnBg,
        contentTextStyle: AppText.input.copyWith(
          color: c.btnFg,
          fontSize: 15.5,
        ),
        shape: RoundedRectangleBorder(borderRadius: cfg.br('toast')),
        insetPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      ),
    );
  }
}
