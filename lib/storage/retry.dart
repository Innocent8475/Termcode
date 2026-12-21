import 'dart:async';

import '../state/settings.dart';

/// One automatic retry of a failed remote operation, when the user has it
/// on (Settings > Files & explorer > Retry when a transfer fails). The
/// wait is short — the usual cause is a dropped keep-alive, and the next
/// attempt reconnects.
Future<T> withRetry<T>(Future<T> Function() op) async {
  try {
    return await op();
  } catch (e) {
    if (!Settings.retryRemote || e is! Exception) rethrow;
    await Future<void>.delayed(const Duration(milliseconds: 700));
    return await op();
  }
}
