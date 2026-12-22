import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:material_ui/material_ui.dart';

/// The shared-storage ("Internal storage") permission.
///
/// Honesty rules for this class:
///   1. `granted` starts UNKNOWN (null) — never true by default. Nothing
///      may display "granted" before a real check ran.
///   2. On Android 11+ the check is the actual system state
///      (isExternalStorageManager), read fresh on every call.
///   3. On Android <= 10 the check is the real WRITE_EXTERNAL_STORAGE
///      grant (checkSelfPermission) — never an assumption.
///   4. Coming back from the system settings screen re-reads the state:
///      a denied grant is never shown as granted.
class StoragePermissions {
  StoragePermissions._();

  static const _ch = MethodChannel('termcode/storage');

  /// Tri-state: null = never checked, do not claim anything.
  static bool? _granted;

  /// The last REAL check's result. Null before the first check — callers
  /// must treat null as "unknown", not as granted.
  static bool? get granted => _granted;

  /// True when there is no Android side (tests, desktop, web): in that
  /// world the shared storage is genuinely accessible, so a check may
  /// settle to granted. On a device the channel always exists.
  static bool get _noAndroidSide =>
      kIsWeb || !Platform.isAndroid;

  /// Reads the real grant state from the Android side ('has' mirrors the
  /// exact check the platform makes). Cheap — call it whenever the
  /// question matters: entering internal storage, resuming from settings,
  /// rebuilding the onboarding step.
  static Future<bool> has() async {
    if (_noAndroidSide) {
      _granted = true;
      return true;
    }
    try {
      final ok = await _ch.invokeMethod<bool>('has') ?? false;
      _granted = ok;
      return ok;
    } catch (_) {
      // channel missing despite a device: do not assume granted; the
      // honest answer is "unknown, and the flow could not run"
      rethrow;
    }
  }

  /// Reads the state; when not granted, runs the system flow (All-files
  /// access screen on Android 11+, runtime dialog on <= 10) and returns
  /// the REAL state afterwards.
  static Future<bool> ensure(BuildContext context) async {
    if (await has()) return true;
    try {
      final ok = await _ch.invokeMethod<bool>('request') ?? false;
      _granted = ok;
      return ok;
    } catch (_) {
      if (_noAndroidSide) {
        _granted = true;
        return true;
      }
      rethrow;
    }
  }
}
