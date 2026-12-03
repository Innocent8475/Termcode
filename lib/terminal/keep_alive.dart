import 'dart:io';

import 'package:flutter/services.dart';

/// Talks to the Android foreground service (MainActivity.kt): while a
/// terminal session is running, a quiet notification keeps the app process
/// — and with it every proot shell — alive when the app is backgrounded or
/// swiped away by accident. The Dart side owns the service's lifetime.
class TermKeepAlive {
  static const _channel = MethodChannel('termcode/keepalive');

  static bool _running = false;
  static bool _broken = false;

  /// Reflects the terminal state into the service: [anyAlive] is true while
  /// at least one shell is running. Call after every session change.
  static Future<void> sync(bool anyAlive) async {
    if (_broken) return;
    if (anyAlive == _running) return;
    try {
      await _channel.invokeMethod(anyAlive ? 'start' : 'stop');
      _running = anyAlive;
    } catch (_) {
      // No Android side (desktop/tests): remember and stop trying.
      _broken = true;
      _running = false;
    }
  }

  /// Whether the service survived an app-process restart (the process was
  /// kept alive, but the previous engine — and its terminal UI — is gone).
  static Future<bool> wasRunning() async {
    try {
      return await _channel.invokeMethod<bool>('isRunning') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Called once at startup: when the keep-alive service is still running
  /// from a previous engine, that engine's shells are headless now — their
  /// PTYs cannot be re-attached — so they are cleaned up here.
  static Future<void> recoverAfterRestart() async {
    if (!await wasRunning()) return;
    try {
      // Only our own uid's processes are visible to pkill.
      await Process.run('/system/bin/sh', ['-c', 'pkill -f libproot.so']);
    } catch (_) {}
    _running = true; // let the next sync() stop the service
  }
}
