import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// App-private folders (Android/data/(package)/files on the phone). Config,
/// themes and the terminal home live here, not in shared storage.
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
      Directory? d;
      if (defaultTargetPlatform == TargetPlatform.android) {
        d = await getExternalStorageDirectory();
      }
      d ??= await getApplicationSupportDirectory();
      _root = d.path;
      for (final p in [configDir, themesDir, homeDir]) {
        await Directory(p).create(recursive: true);
      }
    } catch (_) {
      _root = null;
    }
  }
}
