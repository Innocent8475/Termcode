import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';

/// Storage access for the real internal storage (Android only).
///
/// The app targets API 28 so the Ubuntu rootfs under /data/data can be
/// executed (Android 10+ blocks that for API 29+ targets). With that legacy
/// target the classic WRITE_EXTERNAL_STORAGE runtime permission still grants
/// full shared-storage access on every Android version, so it is tried first
/// (a single tap); "All files access" (MANAGE_EXTERNAL_STORAGE) remains the
/// fallback on Android 11+.
class StoragePermission {
  static bool get needed =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<bool> granted() async {
    if (!needed) return true;
    return await Permission.manageExternalStorage.isGranted ||
        await Permission.storage.isGranted;
  }

  /// Legacy storage dialog first, then the system "All files access" screen.
  static Future<bool> request() async {
    if (!needed) return true;
    final s = await Permission.storage.request();
    if (s.isGranted) return true;
    final m = await Permission.manageExternalStorage.request();
    if (m.isGranted) return true;
    if (s.isPermanentlyDenied && m.isPermanentlyDenied) {
      await openAppSettings();
    }
    return granted();
  }
}
