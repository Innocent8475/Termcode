import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// App-private folders in the app's *internal* storage
/// (/data/data/(package)/files on the phone). Config, themes, the terminal
/// home and the Ubuntu rootfs live here on purpose: the internal storage is
/// case-sensitive and — with the API 28 target — executable, none of which
/// is true for the shared external app folder (Android/data/…), where the
/// proot container could not start at all. Nothing here is visible to
/// other apps; the Ubuntu home is reachable through the in-app file
/// browser instead.
class AppPaths {
  AppPaths._();

  static String? _root;

  static bool get available => _root != null;
  static String get root => _root ?? '';
  static String get configDir => '$root/config';
  static String get themesDir => '$root/themes';
  static String get homeDir => '$root/home';
  static String get previewDir => '$root/preview';

  static Future<void> init() async {
    if (kIsWeb) return;
    try {
      _root = (await getApplicationSupportDirectory()).path;
      if (defaultTargetPlatform == TargetPlatform.android) {
        await _migrateLegacyExternal();
      }
      for (final p in [configDir, themesDir, homeDir]) {
        await Directory(p).create(recursive: true);
      }
    } catch (_) {
      _root = null;
    }
  }

  /// One-time move away from the old shared-storage location
  /// (Android/data/(package)/files): user config and theme files are carried
  /// over, and the Ubuntu container that was unpacked there is deleted — it
  /// could never run from shared storage (noexec, case-insensitive), so it
  /// only wasted ~100 MB.
  static Future<void> _migrateLegacyExternal() async {
    try {
      final legacy = await getExternalStorageDirectory();
      final old = legacy?.path;
      if (old == null || old.isEmpty || old == _root) return;
      if (!Directory(old).existsSync()) return;

      for (final sub in const ['config', 'themes', 'home']) {
        final from = Directory('$old/$sub');
        if (!from.existsSync()) continue;
        await for (final e in from.list(followLinks: false)) {
          if (e is! File) continue;
          final dest = File('$_root/$sub/${e.path.split('/').last}');
          if (!dest.existsSync()) {
            try {
              dest.parent.createSync(recursive: true);
              await e.copy(dest.path);
            } catch (_) {}
          }
        }
      }
      for (final junk in const ['ubuntu', 'tmp', 'preview']) {
        final d = Directory('$old/$junk');
        if (d.existsSync()) {
          try {
            await d.delete(recursive: true);
          } catch (_) {}
        }
      }
    } catch (_) {
      // legacy folder unreadable or gone — nothing to carry over
    }
  }
}
