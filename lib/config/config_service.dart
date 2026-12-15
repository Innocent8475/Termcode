import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';
import 'app_config.dart';
import 'app_paths.dart';

class LoadedConfig {
  LoadedConfig(this.config, this.themes, this.errors);
  final AppConfig config;
  final List<AppThemeDef> themes;
  final List<String> errors;
}

/// Loads app_config.json and every theme JSON. Copies in the app folder
/// (`config/app_config.json`, `themes/*.json`) override or extend the bundled ones.
class ConfigService {
  static Future<LoadedConfig> load() async {
    final errors = <String>[];
    var json = <String, dynamic>{};
    String? bundledConfig;
    String? bundledTheme;

    try {
      bundledConfig = await rootBundle.loadString(
        'assets/config/app_config.json',
      );
      json = Map<String, dynamic>.from(jsonDecode(bundledConfig) as Map);
    } catch (e) {
      errors.add('assets/config/app_config.json: $e');
    }

    final themes = <String, AppThemeDef>{};
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      final files =
          manifest
              .listAssets()
              .where(
                (a) => a.startsWith('assets/themes/') && a.endsWith('.json'),
              )
              .toList()
            ..sort();
      for (final f in files) {
        try {
          final raw = await rootBundle.loadString(f);
          bundledTheme ??= raw;
          final t = AppThemeDef.fromJson(
            Map<String, dynamic>.from(jsonDecode(raw) as Map),
          );
          themes[t.id] = t;
        } catch (e) {
          errors.add('$f: $e');
        }
      }
    } catch (e) {
      errors.add('theme manifest: $e');
    }

    if (!kIsWeb && AppPaths.available) {
      // first run: drop editable copies in the app folder
      try {
        final cf = File('${AppPaths.configDir}/app_config.json');
        if (!await cf.exists() && bundledConfig != null)
          await cf.writeAsString(bundledConfig);
        final tf = File('${AppPaths.themesDir}/_template.json');
        if (!await tf.exists() && bundledTheme != null) {
          await tf.writeAsString(
            bundledTheme
                .replaceFirst(RegExp(r'"id":\s*"[^"]*"'), '"id": "my_theme"')
                .replaceFirst(
                  RegExp(r'"name":\s*"[^"]*"'),
                  '"name": "My Theme"',
                ),
          );
        }
      } catch (_) {}

      try {
        final f = File('${AppPaths.configDir}/app_config.json');
        if (await f.exists()) {
          final o = Map<String, dynamic>.from(
            jsonDecode(await f.readAsString()) as Map,
          );
          json = AppConfig.merge(json, o);
        }
      } catch (e) {
        errors.add('config/app_config.json: $e');
      }
      try {
        await for (final e in Directory(AppPaths.themesDir).list()) {
          if (e is File && e.path.endsWith('.json')) {
            try {
              final m = Map<String, dynamic>.from(
                jsonDecode(await e.readAsString()) as Map,
              );
              final t = AppThemeDef.fromJson(m, source: 'app folder');
              themes[t.id] = t;
            } catch (err) {
              errors.add('${e.path.split('/').last}: $err');
            }
          }
        }
      } catch (_) {}
    }

    if (themes.isEmpty) {
      themes[AppThemeDef.fallbackLight.id] = AppThemeDef.fallbackLight;
      themes[AppThemeDef.fallbackDark.id] = AppThemeDef.fallbackDark;
    }
    return LoadedConfig(AppConfig.merged(json), themes.values.toList(), errors);
  }
}
