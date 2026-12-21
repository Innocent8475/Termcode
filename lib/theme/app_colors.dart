import 'package:material_ui/material_ui.dart';

/// Colour roles from design.md §2.1. Values come from a theme JSON in assets/themes/.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.bg,
    required this.surface,
    required this.neutral,
    required this.neutralActive,
    required this.chip,
    required this.chipActive,
    required this.ink,
    required this.muted,
    required this.hint,
    required this.icon,
    required this.disabled,
    required this.border,
    required this.divider,
    required this.danger,
    required this.btnBg,
    required this.btnFg,
    required this.scrim,
    required this.shadow,
    required this.handle,
    required this.lineHighlight,
    required this.syntax,
  });

  final Color bg,
      surface,
      neutral,
      neutralActive,
      chip,
      chipActive,
      ink,
      muted,
      hint,
      icon,
      disabled,
      border,
      divider,
      danger,
      btnBg,
      btnFg,
      scrim,
      shadow,
      handle,
      lineHighlight;
  final SyntaxColors syntax;

  static const light = AppColors(
    bg: Color(0xFFFAF8F5),
    surface: Color(0xFFFFFFFF),
    neutral: Color(0xFFF3F0EB),
    neutralActive: Color(0xFFEAE6DF),
    chip: Color(0xFFF0ECE6),
    chipActive: Color(0xFFE7E2DA),
    ink: Color(0xFF1F1D1A),
    muted: Color(0xFF7A7570),
    hint: Color(0xFFA9A39C),
    icon: Color(0xFF57534E),
    disabled: Color(0xFFBDB7AF),
    border: Color(0xFFE9E5DE),
    divider: Color(0xFFEFEBE5),
    danger: Color(0xFFD92D20),
    btnBg: Color(0xFF1F1D1A),
    btnFg: Color(0xFFFFFFFF),
    scrim: Color(0x66000000),
    shadow: Color(0x0A000000),
    handle: Color(0xFF2F7BF6),
    lineHighlight: Color(0x0A000000),
    syntax: SyntaxColors(
      keyword: Color(0xFF1F5FD9),
      type: Color(0xFF1A7BB5),
      string: Color(0xFF3F7F12),
      number: Color(0xFF9A5B00),
      comment: Color(0xFFA9A39C),
      meta: Color(0xFF3F7F12),
      literal: Color(0xFF1F5FD9),
    ),
  );

  static const dark = AppColors(
    bg: Color(0xFF0F0E0D),
    surface: Color(0xFF181715),
    neutral: Color(0xFF1E1C1A),
    neutralActive: Color(0xFF292623),
    chip: Color(0xFF272422),
    chipActive: Color(0xFF322F2C),
    ink: Color(0xFFF4F1EC),
    muted: Color(0xFFA39E96),
    hint: Color(0xFF77726B),
    icon: Color(0xFFBDB8B0),
    disabled: Color(0xFF4D4944),
    border: Color(0xFF2B2825),
    divider: Color(0xFF24211F),
    danger: Color(0xFFFF6B61),
    btnBg: Color(0xFFF4F1EC),
    btnFg: Color(0xFF0F0E0D),
    scrim: Color(0xB3000000),
    shadow: Color(0x40000000),
    handle: Color(0xFF5C9BFF),
    lineHighlight: Color(0x0DFFFFFF),
    syntax: SyntaxColors(
      keyword: Color(0xFF7BA8FF),
      type: Color(0xFF6CC4E4),
      string: Color(0xFFA6D98B),
      number: Color(0xFFE8A862),
      comment: Color(0xFF77726B),
      meta: Color(0xFFA6D98B),
      literal: Color(0xFF7BA8FF),
    ),
  );

  /// Parse `#RGB`, `#RRGGBB` or `#AARRGGBB`.
  static Color? parseColor(Object? v) {
    if (v is! String) return null;
    var s = v.trim().replaceFirst('#', '');
    if (s.length == 3) s = s.split('').map((e) => '$e$e').join();
    if (s.length == 6) s = 'FF$s';
    if (s.length != 8) return null;
    final n = int.tryParse(s, radix: 16);
    return n == null ? null : Color(n);
  }

  /// Missing or invalid keys fall back to [base].
  factory AppColors.fromJson(Map<String, dynamic> json, AppColors base) {
    final c = json['colors'] is Map ? json['colors'] as Map : const {};
    final s = json['syntax'] is Map ? json['syntax'] as Map : const {};
    Color p(Map m, String k, Color fb) => parseColor(m[k]) ?? fb;
    return AppColors(
      bg: p(c, 'bg', base.bg),
      surface: p(c, 'surface', base.surface),
      neutral: p(c, 'neutral', base.neutral),
      neutralActive: p(c, 'neutralActive', base.neutralActive),
      chip: p(c, 'chip', base.chip),
      chipActive: p(c, 'chipActive', base.chipActive),
      ink: p(c, 'ink', base.ink),
      muted: p(c, 'muted', base.muted),
      hint: p(c, 'hint', base.hint),
      icon: p(c, 'icon', base.icon),
      disabled: p(c, 'disabled', base.disabled),
      border: p(c, 'border', base.border),
      divider: p(c, 'divider', base.divider),
      danger: p(c, 'danger', base.danger),
      btnBg: p(c, 'btnBg', base.btnBg),
      btnFg: p(c, 'btnFg', base.btnFg),
      scrim: p(c, 'scrim', base.scrim),
      shadow: p(c, 'shadow', base.shadow),
      handle: p(c, 'handle', base.handle),
      lineHighlight: p(c, 'lineHighlight', base.lineHighlight),
      syntax: SyntaxColors(
        keyword: p(s, 'keyword', base.syntax.keyword),
        type: p(s, 'type', base.syntax.type),
        string: p(s, 'string', base.syntax.string),
        number: p(s, 'number', base.syntax.number),
        comment: p(s, 'comment', base.syntax.comment),
        meta: p(s, 'meta', base.syntax.meta),
        literal: p(s, 'literal', base.syntax.literal),
      ),
    );
  }

  @override
  AppColors copyWith() => this;

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) =>
      other is AppColors ? (t < 0.5 ? this : other) : this;
}

@immutable
class SyntaxColors {
  const SyntaxColors({
    required this.keyword,
    required this.type,
    required this.string,
    required this.number,
    required this.comment,
    required this.meta,
    required this.literal,
  });
  final Color keyword, type, string, number, comment, meta, literal;
}

extension AppColorsX on BuildContext {
  AppColors get c => Theme.of(this).extension<AppColors>()!;
}

extension ColorAlpha on Color {
  Color fade(double alpha) => withValues(alpha: alpha);
}
