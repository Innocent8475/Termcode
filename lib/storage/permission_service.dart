import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';

/// Storage access for the real internal storage (Android only).
///
/// "All files access" (MANAGE_EXTERNAL_STORAGE) is the primary grant — it
/// gives full read/write access through direct file paths on every Android
/// version, which is what the file browser and the editor need. On Android 10
/// and older, where that special grant does not exist, the classic
/// WRITE_EXTERNAL_STORAGE runtime permission is used instead.
class StoragePermission {
  static bool get needed =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<bool> granted() async {
    if (!needed) return true;
    return await Permission.manageExternalStorage.isGranted ||
        await Permission.storage.isGranted;
  }

  /// Opens the system "All files access" screen; legacy runtime permission
  /// as the fallback for Android 10-.
  static Future<bool> request() async {
    if (!needed) return true;
    final m = await Permission.manageExternalStorage.request();
    if (m.isGranted) return true;
    final s = await Permission.storage.request();
    if (s.isGranted) return true;
    if (m.isPermanentlyDenied && s.isPermanentlyDenied) {
      await openAppSettings();
    }
    return granted();
  }
}
