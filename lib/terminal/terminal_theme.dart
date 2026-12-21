import 'package:material_ui/material_ui.dart';
import 'package:xterm/xterm.dart';

import '../theme/app_colors.dart';

/// ANSI palette that follows the active theme.
/// Terminal palette anchored to Nord's colors when dark (fg ECEFF4, blue
/// 81A1C1, cyan 8FBCBB, red BF616A…): distinct hues on one lightness
/// band, so ls output, prompts and syntax-colored text read well.
TerminalTheme terminalThemeFor(AppColors c, bool dark) {
  if (dark) {
    return TerminalTheme(
      cursor: c.ink,
      selection: c.handle.fade(0.35),
      foreground: c.ink,
      background: c.surface,
      black: const Color(0xFF3B4252),
      red: const Color(0xFFBF616A),
      green: const Color(0xFFA3BE8C),
      yellow: const Color(0xFFEBCB8B),
      blue: const Color(0xFF81A1C1),
      magenta: const Color(0xFFB48EAD),
      cyan: const Color(0xFF8FBCBB),
      white: const Color(0xFFD8DEE9),
      brightBlack: const Color(0xFF4C566A),
      brightRed: const Color(0xFFD18679),
      brightGreen: const Color(0xFFC5D3A8),
      brightYellow: const Color(0xFFF2E3B0),
      brightBlue: const Color(0xFFA9C1E0),
      brightMagenta: const Color(0xFFCBAAC2),
      brightCyan: const Color(0xFFA7C4C2),
      brightWhite: const Color(0xFFECEFF4),
      searchHitBackground: const Color(0xFFEBCB8B),
      searchHitBackgroundCurrent: const Color(0xFFD08770),
      searchHitForeground: const Color(0xFF2E3440),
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
