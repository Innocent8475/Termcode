import 'package:material_ui/material_ui.dart';
import 'package:xterm/xterm.dart';

import '../theme/app_colors.dart';

/// ANSI palette that follows the active theme.
TerminalTheme terminalThemeFor(AppColors c, bool dark) {
  if (dark) {
    return TerminalTheme(
      cursor: c.ink,
      selection: c.handle.fade(0.35),
      foreground: c.ink,
      background: c.surface,
      black: const Color(0xFF2B2825),
      red: const Color(0xFFFF6B61),
      green: const Color(0xFFA6D98B),
      yellow: const Color(0xFFE8C86B),
      blue: const Color(0xFF7BA8FF),
      magenta: const Color(0xFFD4A0F5),
      cyan: const Color(0xFF6CC4E4),
      white: const Color(0xFFD8D4CD),
      brightBlack: const Color(0xFF77726B),
      brightRed: const Color(0xFFFF8F86),
      brightGreen: const Color(0xFFC2EBA8),
      brightYellow: const Color(0xFFF5DC8E),
      brightBlue: const Color(0xFFA3C3FF),
      brightMagenta: const Color(0xFFE4BEFA),
      brightCyan: const Color(0xFF93D9F0),
      brightWhite: const Color(0xFFF4F1EC),
      searchHitBackground: const Color(0xFFE8C86B),
      searchHitBackgroundCurrent: const Color(0xFFFF9F43),
      searchHitForeground: const Color(0xFF000000),
    );
  }
  return TerminalTheme(
    cursor: c.ink,
    selection: c.handle.fade(0.25),
    foreground: c.ink,
    background: c.surface,
    black: const Color(0xFF1F1D1A),
    red: const Color(0xFFC0392B),
    green: const Color(0xFF2E7D32),
    yellow: const Color(0xFF9A6A00),
    blue: const Color(0xFF1F5FD9),
    magenta: const Color(0xFF8E3FB5),
    cyan: const Color(0xFF0E7490),
    white: const Color(0xFF7A7570),
    brightBlack: const Color(0xFF57534E),
    brightRed: const Color(0xFFE5483A),
    brightGreen: const Color(0xFF43A047),
    brightYellow: const Color(0xFFB88200),
    brightBlue: const Color(0xFF3F7BF0),
    brightMagenta: const Color(0xFFA855D1),
    brightCyan: const Color(0xFF1596B8),
    brightWhite: const Color(0xFFA9A39C),
    searchHitBackground: const Color(0xFFF5DC8E),
    searchHitBackgroundCurrent: const Color(0xFFFFB454),
    searchHitForeground: const Color(0xFF000000),
  );
}
