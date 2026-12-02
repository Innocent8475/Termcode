import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';

/// "All files access" for the real internal storage (Android only).
class StoragePermission {
  static bool get needed =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<bool> granted() async {
    if (!needed) return true;
    return Permission.manageExternalStorage.isGranted;
  }

  /// Opens the system "All files access" screen when needed.
  static Future<bool> request() async {
    if (!needed) return true;
    final s = await Permission.manageExternalStorage.request();
    if (s.isGranted) return true;
    if (s.isPermanentlyDenied) await openAppSettings();
    return Permission.manageExternalStorage.isGranted;
  }
}
