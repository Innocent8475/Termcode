import 'package:flutter/services.dart';

import 'package:material_ui/material_ui.dart';

/// Asks for the phone storage permission on first entry into "Internal
/// storage". Android 11+ uses the All-files-access settings screen
/// (MANAGE_EXTERNAL_STORAGE); older versions the legacy runtime dialog.
/// On desktop/web everything is granted (there is nothing to ask).
class StoragePermissions {
  StoragePermissions._();

  static const _ch = MethodChannel('termcode/storage');

  /// Last known state of the grant (updated by ensure()); true by
  /// default everywhere the channel does not exist (desktop/web/tests).
  static bool granted = true;

  /// True when the app may read/write the shared storage right now.
  static Future<bool> ensure(BuildContext context) async {
    try {
      final ok = await _ch.invokeMethod<bool>('request') ?? false;
      granted = ok;
      return ok;
    } catch (_) {
      granted = true; // no Android side (tests, desktop): assume granted
      return true;
    }
  }
}
