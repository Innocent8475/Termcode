import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

/// Talks to the Android foreground service (MainActivity.kt): while a
/// terminal session is running, a quiet notification keeps the app process
/// — and with it every proot shell — alive when the app is backgrounded or
/// swiped away by accident. The Dart side owns the service's lifetime.
///
/// The notification itself carries two actions that come back to Dart here:
/// **Exit** ([onExit]) closes every session and stops the service, and
/// **Acquire wakelock** holds a real PARTIAL_WAKE_LOCK so shell jobs keep
/// running with the screen off ([setWakelock] — also usable from the UI).
class TermKeepAlive {
  static const _channel = MethodChannel('termcode/keepalive');
  static const _events = MethodChannel('termcode/keepalive/events');

  static bool _running = false;
  static bool _broken = false;
  static bool _wakelock = false;
  static bool _eventsBound = false;

  /// Called by the notification's Exit action (and the terminal UI): close
  /// all sessions and stop the service. Wired in AppState; null until then.
  static void Function()? onExit;

  /// Reflects the terminal state into the service: [anyAlive] is true while
  /// at least one shell is running. Call after every session change.
  static Future<void> sync(bool anyAlive) async {
    _bindEvents();
    if (_broken) return;
    if (anyAlive == _running) return;
    try {
      await _channel.invokeMethod(anyAlive ? 'start' : 'stop');
      _running = anyAlive;
      if (!anyAlive) await setWakelock(false); // no shells: no reason to hold
    } catch (_) {
      // No Android side (desktop/tests): remember and stop trying.
      _broken = true;
      _running = false;
    }
  }

  /// Subscribes to the service's notification actions. Bound once, on the
  /// first sync — before that no terminal exists, so nothing can Exit.
  static void _bindEvents() {
    if (_eventsBound || _broken) return;
    _eventsBound = true;
    _events.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'onExit':
          // the service is already stopping on the native side; Dart now
          // closes every session so pty children die with the service
          onExit?.call();
        case 'onWakelockAcquired':
          _wakelock = true;
        case 'onWakelockReleased':
          _wakelock = false;
      }
      return null;
    });
  }

  /// Holds/releases the CPU wakelock. True while a PARTIAL_WAKE_LOCK is
  /// held (Android keeps running with the screen off — shell jobs keep
  /// going, at battery cost; the notification action toggles it too).
  static Future<bool> setWakelock(bool on) async {
    if (_broken) return false;
    try {
      final held = await _channel.invokeMethod<bool>('wakelock', on);
      _wakelock = held ?? false;
    } catch (_) {
      _broken = true;
      _wakelock = false;
    }
    return _wakelock;
  }

  /// Whether the wakelock is currently held (asks the native side once at
  /// startup; afterwards tracked from the toggles).
  static bool get wakelockHeld => _wakelock;

  /// Whether the service survived an app-process restart (the process was
  /// kept alive, but the previous engine — and its terminal UI — is gone).
  static Future<bool> wasRunning() async {
    try {
      return await _channel.invokeMethod<bool>('isRunning') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Whether the native side holds the wakelock right now (fresh value).
  static Future<bool> wasWakelockHeld() async {
    if (_broken) return false;
    try {
      final held = await _channel.invokeMethod<bool>('isWakelockHeld');
      _wakelock = held ?? false;
      return _wakelock;
    } catch (_) {
      return false;
    }
  }

  /// Called once at startup: when the keep-alive service is still running
  /// from a previous engine, that engine's shells are headless now — their
  /// PTYs cannot be re-attached — so they are cleaned up here.
  static Future<void> recoverAfterRestart() async {
    await wasWakelockHeld();
    if (!await wasRunning()) return;
    try {
      // Only our own uid's processes are visible to pkill.
      await Process.run('/system/bin/sh', ['-c', 'pkill -f libproot.so']);
    } catch (_) {}
    _running = true; // let the next sync() stop the service
  }
}
