package com.example.termcode

import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Small env shim: tells Dart where the APK's native libraries were
        // extracted to (proot and its loader run from there) and which ABI
        // the device runs, so the matching Ubuntu rootfs is downloaded.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "termcode/env")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "env" -> result.success(
                        mapOf(
                            "nativeLibraryDir" to applicationInfo.nativeLibraryDir,
                            "abi" to (Build.SUPPORTED_ABIS.firstOrNull() ?: ""),
                            "is64Bit" to (Build.SUPPORTED_64_BIT_ABIS.isNotEmpty()),
                        )
                    )
                    else -> result.notImplemented()
                }
            }
    }
}
