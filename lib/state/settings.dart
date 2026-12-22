import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Every user setting, persisted as one JSON blob. Defaults live here.
class Settings {
  Settings._(this._prefs, this._m);

  /// Whether remote transfers get one automatic retry (Files & explorer).
  /// AppState refreshes this; the storage services read it without a
  /// BuildContext.
  static bool retryRemote = true;

  final SharedPreferences _prefs;
  final Map<String, Object?> _m;

  static const Map<String, Object?> defaults = {
    // appearance (v23: the default dark theme is AMOLED — pure black)
    'themeId': 'warm_light',
    'followSystem': true,
    'lightThemeId': 'warm_light',
    'darkThemeId': 'amoled',
    // a deliberate theme pick pins the stored ids; default migrations
    // (Nord → AMOLED) then leave them alone
    'themeTouched': false,
    // editor
    'editorFont': 'CascadiaCode',
    'editorFontWeight': 'normal',
    'fontSize': 14,
    'lineHeight': 1.5,
    'tabSize': 2,
    'wordWrap': true,
    'lineNumbers': true,
    'folding': true,
    'autocomplete': true,
    'autoClose': true,
    'highlightLine': true,
    'autoSave': false,
    'trimTrailing': false,
    'finalNewline': false,
    'confirmClose': true,
    'keyRow': true,
    'previewLive': false,
    'pinchZoom': false,
    // v20 editor additions
    'indentGuides': false,
    'formatOnSave': false,
    // v21 additions
    'textScale': 1.0,
    'rememberFiles': true,
    'rememberFolder': true,
    'retryRemote': true,
    'confirmExit': true,
    'confirmCloseTerminal': true,
    // files
    'showHidden': false,
    'fmLastSource': '',
    'fmLastPath': '',
    'confirmDelete': true,
    'sortBy': 'name',
    'restoreSession': true,
    // terminal (always a tab in the editor area; no drawer placement)
    'termFontSize': 12,
    'termUseAppFont': true,
    'termFont': 'IBMPlexMono',
    'termFontWeight': 'normal',
    'termWordWrap': true,
    'termScrollback': 1000,
    'termExtraKeys': true,
    // git (identity used for commits; auth for push/pull)
    'gitName': 'TermCode',
    'gitEmail': 'termcode@localhost',
    'gitUser': '',
    'gitPass': '',
    'gitKey': '',
    'gitKeyPass': '',
  };

  /// Values the defaults moved away from: a stored value that still equals
  /// an old default moves to the new one, so existing installs pick up the
  /// new font sizes (a deliberate 14.5 stays 14.5).
  static final Map<String, Map<double, double>> _defaultMigrations = {
    'fontSize': {14.5: 14},
    'termFontSize': {13.5: 12},
  };

  /// String defaults that moved: a stored value still equal to an old
  /// default follows the new one — but only until the user picks a theme
  /// themselves ('themeTouched'); an explicit choice is never migrated.
  /// v23: the dark default moved Nord → AMOLED.
  static const Map<String, Map<String, String>> _stringDefaultMigrations = {
    'darkThemeId': {'nord': 'amoled'},
  };

  static Future<Settings> load(
    SharedPreferences prefs, {
    Map<String, Object?> extra = const {},
  }) async {
    final m = <String, Object?>{...defaults, ...extra};
    final raw = prefs.getString('settings');
    if (raw != null) {
      try {
        final j = jsonDecode(raw);
        if (j is Map) {
          final touched = j['themeTouched'] == true;
          j.forEach((k, v) {
            if (k is String && defaults.containsKey(k) && v != null) {
              if (v is num && _defaultMigrations[k]?[v.toDouble()] != null) {
                v = _defaultMigrations[k]![v.toDouble()];
              }
              if (v is String && !touched) {
                final moved = _stringDefaultMigrations[k]?[v];
                if (moved != null) v = moved;
              }
              m[k] = v;
            }
          });
        }
      } catch (_) {}
    }
    return Settings._(prefs, m);
  }

  bool b(String k) =>
      _m[k] is bool ? _m[k] as bool : (defaults[k] as bool? ?? false);
  double d(String k) => _m[k] is num
      ? (_m[k] as num).toDouble()
      : ((defaults[k] as num?)?.toDouble() ?? 0);
  int i(String k) => d(k).round();
  String s(String k) =>
      _m[k] is String ? _m[k] as String : (defaults[k] as String? ?? '');

  void set(String k, Object v) {
    _m[k] = v;
    _prefs.setString('settings', jsonEncode(_m));
  }

  void reset() {
    _m
      ..clear()
      ..addAll(defaults);
    _prefs.remove('settings');
  }
}
