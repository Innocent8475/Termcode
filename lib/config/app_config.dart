import 'package:material_ui/material_ui.dart';

/// JSON driven design config (assets/config/app_config.json).
/// Radii, sizes, spacing and motion are all looked up by name so new keys can be
/// added to the JSON and used in code without touching this class.
class AppConfig extends ThemeExtension<AppConfig> {
  const AppConfig(this.raw);
  final Map<String, dynamic> raw;

  /// Built-in fallback, mirrors assets/config/app_config.json.
  static const Map<String, dynamic> fallback = {
    'radius': {
      'iconButton': 12,
      'button': 12,
      'pill': 100,
      'chip': 10,
      'tab': 10,
      'toolbar': 12,
      'switch': 6,
      'input': 12,
      'card': 18,
      'smallCard': 14,
      'row': 10,
      'smallElement': 8,
      'sheet': 20,
      'dialog': 16,
      'toast': 12,
      'editorCard': 18,
    },
    'size': {
      'iconButton': 44,
      'button': 48,
      'buttonSmall': 44,
      'tab': 40,
      'treeRow': 42,
      'toolRow': 46,
      'actionBar': 44,
      'listRow': 56,
      'sheetRow': 54,
      'composer': 46,
      'field': 44,
      'icon': 22,
    },
    'space': {
      'gutter': 16,
      'gutterWide': 24,
      'drawerFraction': 0.74,
      'drawerMin': 290,
      'drawerMax': 380,
      'terminalFraction': 0.4,
    },
    'motion': {'fast': 120, 'base': 200, 'slow': 260},
    'editor': {
      'fontSize': 14.5,
      'fontHeight': 1.5,
      'tabSize': 2,
      'minFontSize': 10,
      'maxFontSize': 24,
    },
    'fonts': {'ui': 'CabinetGrotesk', 'mono': 'JetBrainsMono'},
  };

  static const AppConfig defaults = AppConfig(fallback);

  /// Deep merge [over] on top of [base].
  static Map<String, dynamic> merge(
    Map<String, dynamic> base,
    Map<String, dynamic> over,
  ) {
    final out = Map<String, dynamic>.from(base);
    over.forEach((k, v) {
      final b = out[k];
      if (b is Map<String, dynamic> && v is Map<String, dynamic>) {
        out[k] = merge(b, v);
      } else {
        out[k] = v;
      }
    });
    return out;
  }

  factory AppConfig.merged(Map<String, dynamic> json) =>
      AppConfig(merge(fallback, json));

  double val(String group, String key, [double fb = 0]) {
    final g = raw[group];
    if (g is Map) {
      final v = g[key];
      if (v is num) return v.toDouble();
    }
    final f = fallback[group];
    if (f is Map && f[key] is num) return (f[key] as num).toDouble();
    return fb;
  }

  String str(String group, String key, [String fb = '']) {
    final g = raw[group];
    if (g is Map && g[key] is String) return g[key] as String;
    final f = fallback[group];
    if (f is Map && f[key] is String) return f[key] as String;
    return fb;
  }

  double radius(String key) => val('radius', key, 14);
  BorderRadius br(String key) => BorderRadius.circular(radius(key));
  double size(String key) => val('size', key, 48);
  double space(String key) => val('space', key, 20);
  Duration motion(String key) =>
      Duration(milliseconds: val('motion', key, 200).round());

  String get uiFont => str('fonts', 'ui', 'CabinetGrotesk');
  String get monoFont => str('fonts', 'mono', 'JetBrainsMono');

  @override
  AppConfig copyWith() => this;

  @override
  AppConfig lerp(ThemeExtension<AppConfig>? other, double t) =>
      other is AppConfig ? (t < 0.5 ? this : other) : this;
}

extension AppConfigX on BuildContext {
  AppConfig get cfg => Theme.of(this).extension<AppConfig>()!;
  BorderRadius rad(String key) => cfg.br(key);
  double sz(String key) => cfg.size(key);
  double get gutter => MediaQuery.sizeOf(this).width >= 600
      ? cfg.space('gutterWide')
      : cfg.space('gutter');
}
