import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_pty/flutter_pty.dart';
import 'package:xterm/xterm.dart';

import '../config/app_paths.dart';

/// One real terminal: xterm.dart renders it, flutter_pty runs the shell on a
/// PTY. On Android the shell is bash inside the proot Ubuntu container; the
/// raw /system/bin/sh is the fallback.
class TermSession extends ChangeNotifier {
  TermSession(this.title, {this.label = 'sh', int maxLines = 10000})
    : terminal = Terminal(maxLines: maxLines.clamp(500, 100000).toInt());

  final String title;
  final String label;

  /// Scrollback depth follows the terminal setting (was always 10 000 before,
  /// which made the "Scrollback lines" setting a no-op).
  final Terminal terminal;
  final TerminalController controller = TerminalController();
  Pty? _pty;
  bool ctrl = false;
  bool alive = false;
  int? exitCode;
  DateTime? _syncSince;

  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Starts [argv] (executable + arguments) on a PTY in [cwd].
  void start({
    required List<String> argv,
    required String cwd,
    Map<String, String> env = const {},
  }) {
    if (!supported) {
      terminal.write('The terminal runs on the Android build.\r\n');
      return;
    }
    try {
      final home = AppPaths.available ? AppPaths.homeDir : cwd;
      final pty = Pty.start(
        argv.first,
        arguments: argv.skip(1).toList(),
        workingDirectory: Directory(cwd).existsSync() ? cwd : home,
        columns: terminal.viewWidth,
        rows: terminal.viewHeight,
        environment: {
          'TERM': 'xterm-256color',
          'COLORTERM': 'truecolor',
          'HOME': home,
          'LANG': 'en_US.UTF-8',
          'PATH':
              '/system/bin:/system/xbin:/vendor/bin:${Platform.environment['PATH'] ?? ''}',
          ...env,
        },
      );
      _pty = pty;
      alive = true;
      pty.output
          .cast<List<int>>()
          .transform(const Utf8Decoder(allowMalformed: true))
          .listen((data) {
        // a pending restore waits for exactly this: the shell's first
        // output (its prompt). Replay now and the erase/replay always
        // lands on the prompt's line, never below it.
        if (_pendingRestore != null) _flushPendingRestore();
        terminal.write(data);
      });
      pty.exitCode.then((code) {
        alive = false;
        exitCode = code;
        terminal.write('\r\n[process exited with code $code]\r\n');
        notifyListeners();
      });
      terminal.onOutput = _onOutput;
      terminal.onResize = _onResize;
    } catch (e) {
      terminal.write('Could not start the shell: $e\r\n');
    }
    notifyListeners();
  }

  /// xterm resized the view (layout change, drawer drag, font size change).
  /// flutter_pty's resize only updates the kernel window size, so SIGWINCH is
  /// sent manually — without it the shell keeps wrapping lines at the old
  /// width and earlier typed lines seem to disappear.
  void _onResize(int w, int h, int pw, int ph) {
    _syncSince = DateTime.now();
    _pty?.resize(h, w);
    _pty?.kill(ProcessSignal.sigwinch);
  }

  /// Pushes the current view size to the pty and wakes the shell. Called
  /// after the first frame: the view width is only correct once laid out
  /// (the default 80 columns causes the wrap bug otherwise).
  void syncSize() {
    final last = _syncSince;
    if (last != null && DateTime.now().difference(last).inMilliseconds < 16)
      return;
    _syncSince = DateTime.now();
    final p = _pty;
    if (p == null || !alive) return;
    p.resize(terminal.viewHeight, terminal.viewWidth);
    p.kill(ProcessSignal.sigwinch);
  }

  void _onOutput(String data) {
    var d = data;
    if (ctrl && d.length == 1) {
      final u = d.toUpperCase().codeUnitAt(0);
      if (u >= 64 && u <= 95) d = String.fromCharCode(u - 64);
      ctrl = false;
      notifyListeners();
    }
    _pty?.write(Uint8List.fromList(utf8.encode(d)));
  }

  /// Replays a saved snapshot AFTER the fresh shell has printed its first
  /// output. A plain "restore now" races the shell: the prompt arrives
  /// 100–500 ms after spawn, so whether it lands before or after the
  /// replay is luck — the prompt then appears one line below where it
  /// belongs. Waiting for the first output makes the order deterministic:
  /// the erase + replay always overwrite the prompt's line.
  void restoreAfterFirstOutput(String text) {
    // a pending restore is armed; the pty's first output (the shell's
    // prompt) or a 3s timeout flushes it (see the pty output listener)
    _pendingRestore = text;
    _restoreTimer?.cancel();
    _restoreTimer = Timer(const Duration(seconds: 3), () {
      // no output came (dead shell path): replay anyway so the history
      // is never silently dropped
      _flushPendingRestore();
    });
  }

  String? _pendingRestore;
  Timer? _restoreTimer;

  void _flushPendingRestore() {
    final text = _pendingRestore;
    _pendingRestore = null;
    _restoreTimer?.cancel();
    _restoreTimer = null;
    if (text == null || text.isEmpty) return;
    restoreSnapshot(text);
  }

  /// Test hook: injects "pty output" without a real pty, driving the same
  /// first-output path a live shell takes (the pending restore flushes
  /// before the bytes land).
  @visibleForTesting
  void testSimulatePtyOutput(String data) {
    if (_pendingRestore != null) _flushPendingRestore();
    terminal.write(data);
  }

  void toggleCtrl() {
    ctrl = !ctrl;
    notifyListeners();
  }

  void key(TerminalKey k, {bool withCtrl = false}) =>
      terminal.keyInput(k, ctrl: withCtrl);

  void text(String s) => terminal.textInput(s);

  /// Send a command line as if typed.
  void run(String line) => terminal.textInput('$line\r');

  void interrupt() => terminal.keyInput(TerminalKey.keyC, ctrl: true);

  String? get selectedText {
    final sel = controller.selection;
    return sel == null ? null : terminal.buffer.getText(sel);
  }

  bool get hasSelection => controller.selection != null;

  /// Selects the whole buffer (visible screen + scrollback), like the editor.
  void selectAll() {
    final buffer = terminal.buffer;
    final height = buffer.height;
    if (height == 0) return;
    final lastLine = buffer.lines[height - 1];
    controller.setSelection(
      buffer.createAnchor(0, 0),
      buffer.createAnchor(lastLine.length, height - 1),
    );
    notifyListeners();
  }

  void clearSelection() {
    controller.clearSelection();
    notifyListeners();
  }

  /// Plain text of the whole buffer, for restoring a session after the app
  /// was closed (the processes themselves cannot survive that).
  String snapshot() => terminal.buffer.getText();

  /// Replays a saved scrollback snapshot into a fresh terminal (the old
  /// engine's shell is gone; this restores what was on screen). ANSI
  /// escapes are kept: colours replay cleanly. Two fixes for the old
  /// "scattered" replay: the fresh prompt the new shell just printed is
  /// erased first (the replay used to append to it), and bare line feeds
  /// become CRLF — xterm reads a lone \n as a pure line feed (no
  /// carriage return), which stair-cased each restored line one column
  /// to the right.
  void restoreSnapshot(String text) {
    if (text.isEmpty) return;
    terminal.write('\r\x1b[2K'); // column 0, prompt line erased
    terminal.write(normalizeSnapshotText(text));
    if (!text.endsWith('\n')) terminal.write('\r\n');
  }

  /// \r\n stays, a lone \n becomes \r\n (see [restoreSnapshot]); pure
  /// enough to unit-test.
  static String normalizeSnapshotText(String text) =>
      text.replaceAll('\r\n', '\n').replaceAll('\n', '\r\n');

  @override
  void dispose() {
    _restoreTimer?.cancel();
    _pendingRestore = null;
    _pty?.kill();
    super.dispose();
  }
}
