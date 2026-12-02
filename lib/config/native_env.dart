import 'package:flutter/services.dart';

/// Platform channel to the tiny shim in MainActivity: hands Dart the APK's
/// native library folder (where the proot binaries are extracted to) and the
/// device ABI. Android only; everything stays null elsewhere and the Ubuntu
/// terminal shows its setup notice instead.
class NativeEnv {
  NativeEnv._();

  static const _ch = MethodChannel('termcode/env');

  static String? nativeLibraryDir;
  static String? abi;

  /// Android ABI ("arm64-v8a") mapped to the Ubuntu rootfs arch
  /// ("arm64" / "arm" / "x86_64").
  static String? get ubuntuAbi => switch (abi) {
        'arm64-v8a' => 'arm64',
        'armeabi-v7a' => 'arm',
        'x86_64' => 'x86_64',
        null => null,
        final a => a,
      };

  static Future<void> init() async {
    try {
      final r = await _ch.invokeMethod<Object?>('env');
      if (r is Map) {
        nativeLibraryDir = r['nativeLibraryDir'] as String?;
        abi = r['abi'] as String?;
      }
    } catch (_) {
      // Not Android, or the shim is missing: callers degrade gracefully.
    }
  }
}
