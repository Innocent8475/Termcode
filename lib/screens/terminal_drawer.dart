import 'package:flutter/services.dart';
import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xterm/xterm.dart';

import '../config/app_config.dart';
import '../state/app_state.dart';
import '../terminal/term_session.dart';
import '../terminal/terminal_theme.dart';
import '../terminal/ubuntu_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_text.dart';
import '../theme/editor_fonts.dart';
import '../widgets/app_button.dart';
import '../widgets/pressable.dart';
import 'file_actions.dart';

/// The terminal as a tab: a full editor-area view, like an open file. One
/// `_TerminalPane` per session; the session pills live in the editor tab
/// strip. Hiding the terminal only minimizes it — the shells keep running;
/// sessions end via their pill's ×, "close all" or a container reinstall.
class TerminalSurface extends StatefulWidget {
  const TerminalSurface({super.key});
  @override
  State<TerminalSurface> createState() => _TerminalSurfaceState();
}

class _TerminalSurfaceState extends State<TerminalSurface> {
  AppState? _listening;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final app = AppScope.read(context);
    if (!identical(_listening, app)) {
      _listening?.ubuntu.removeListener(_onUbuntuChanged);
      _listening?.removeListener(_onUbuntuChanged);
      _listening = app;
      app.ubuntu.addListener(_onUbuntuChanged);
      app.addListener(_onUbuntuChanged);
      if (app.ubuntu.ready && app.showTermTab && app.terms.isEmpty) {
        app.newTerminal();
      }
    }
  }

  @override
  void dispose() {
    _listening?.ubuntu.removeListener(_onUbuntuChanged);
    _listening?.removeListener(_onUbuntuChanged);
    super.dispose();
  }

  void _onUbuntuChanged() {
    if (!mounted) return;
    final app = _listening!;
    // only while the terminal view is actually on screen: closing the last
    // session sets showTermTab = false, and that notify used to land here
    // FIRST — spawning a fresh shell over the user's close, every time
    if (app.ubuntu.ready && app.showTermTab && app.terms.isEmpty) {
      app.newTerminal();
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final app = AppScope.of(context);
    final cur = app.currentTerm;
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(top: BorderSide(color: c.border, width: 1)),
      ),
      child: !app.ubuntu.ready
          ? _UbuntuInstaller(ubuntu: app.ubuntu)
          : (cur == null
                ? Center(
                    child: Text(
                      'Starting the shell…',
                      style: AppText.small.copyWith(color: c.muted),
                    ),
                  )
                : _TerminalPane(key: ObjectKey(cur), session: cur)),
    );
  }
}

// ----------------------------------------------------------------- the pane

/// Terminal view + editor-style floating selection toolbar + extra keys.
/// One instance per session: it re-syncs the pty size after the first frame
/// (the default 80 columns wrap typed commands otherwise).
class _TerminalPane extends StatefulWidget {
  const _TerminalPane({super.key, required this.session});
  final TermSession session;
  @override
  State<_TerminalPane> createState() => _TerminalPaneState();
}

class _TerminalPaneState extends State<_TerminalPane> {
  @override
  void initState() {
    super.initState();
    _syncAfterFrame();
  }

  @override
  void didUpdateWidget(covariant _TerminalPane old) {
    super.didUpdateWidget(old);
    if (!identical(old.session, widget.session)) _syncAfterFrame();
  }

  /// After the first layout pass: push the real view size into the pty and
  /// wake the shell (fixes lines disappearing when a typed command wraps).
  void _syncAfterFrame() {
    final s = widget.session;
    WidgetsBinding.instance.addPostFrameCallback((_) => s.syncSize());
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final t = widget.session;
    return Column(
      children: [
        Expanded(
          child: Stack(
            children: [
              TerminalView(
                t.terminal,
                controller: t.controller,
                theme: terminalThemeFor(context.c, dark),
                textStyle: TerminalStyle(
                  fontSize: app.settings.d('termFontSize'),
                  fontFamily: app.settings.b('termUseAppFont')
                      ? AppText.mono
                      : editorFontById(app.settings.s('termFont')).family,
                  fontWeight: fontWeightById(app.settings.s('termFontWeight')),
                  height: 1.25,
                ),
                padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
                autofocus: true,
                keyboardType: TextInputType.text,
                keyboardAppearance: dark ? Brightness.dark : Brightness.light,
              ),
              // editor-style selection toolbar, floating at the top of the terminal
              const Positioned(
                left: 0,
                right: 0,
                top: 6,
                child: _SelectionToolbar(),
              ),
            ],
          ),
        ),
        // the keys row sits under the view, never over the last shell lines
        if (app.settings.b('termExtraKeys')) _ExtraKeys(session: t),
      ],
    );
  }
}

/// Appears while text is selected in the terminal — the same dark floating
/// toolbar the editor shows on a selection (copy / paste / select all /
/// clear), not a bottom bar. Resolves its session from the scope; the pane
/// is keyed to the current session so they always match.
class _SelectionToolbar extends StatelessWidget {
  const _SelectionToolbar();

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = AppScope.of(context).currentTerm;
    if (s == null) return const SizedBox.shrink();
    return AnimatedBuilder(
      animation: s.controller,
      builder: (context, _) {
        if (!s.hasSelection) return const SizedBox.shrink();
        Widget btn(IconData icon, String label, VoidCallback fn) =>
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: fn,
              child: SizedBox(
                width: 46,
                height: 44,
                child: Center(child: Icon(icon, size: 21, color: c.btnFg)),
              ),
            );
        return Center(
          child: Container(
            decoration: BoxDecoration(
              color: c.btnBg,
              borderRadius: context.rad('toolbar'),
              boxShadow: const [
                BoxShadow(color: Color(0x33000000), blurRadius: 14),
              ],
            ),
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                btn(IconsaxPlusBroken.copy, 'Copy', () {
                  final t = s.selectedText;
                  if (t != null && t.isNotEmpty)
                    Clipboard.setData(ClipboardData(text: t));
                }),
                btn(IconsaxPlusBroken.clipboard_text, 'Paste', () async {
                  final d = await Clipboard.getData(Clipboard.kTextPlain);
                  if (d?.text != null) s.terminal.paste(d!.text!);
                }),
                // Select: clears the old selection so the next touch-drag
                // starts a fresh one exactly where the finger lands (same
                // gesture the editor uses — drag selects characters,
                // long-press selects a word).
                btn(IconsaxPlusBroken.text, 'Select', s.clearSelection),
                btn(IconsaxPlusBroken.menu_1, 'Select all', s.selectAll),
                Container(
                  width: 1,
                  height: 22,
                  margin: const EdgeInsets.symmetric(vertical: 11),
                  color: c.btnFg.fade(0.25),
                ),
                btn(IconsaxPlusBroken.close_circle, 'Clear', s.clearSelection),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Shown instead of the terminal while Ubuntu is not installed: the setup
/// runs right here — "Set up Ubuntu" asks for consent, then the terminal
/// replaces this page as soon as the container is ready.
class _UbuntuInstaller extends StatelessWidget {
  const _UbuntuInstaller({required this.ubuntu});
  final UbuntuService ubuntu;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return AnimatedBuilder(
      animation: ubuntu,
      builder: (context, _) {
        final failed = ubuntu.state == UbuntuState.failed;
        final installing = ubuntu.state == UbuntuState.installing;
        return Container(
          width: double.infinity,
          color: c.surface,
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Icon(
                failed ? IconsaxPlusBroken.warning_2 : IconsaxPlusBroken.cpu,
                size: 40,
                color: failed ? c.danger : c.muted,
              ),
              const SizedBox(height: 14),
              Text(
                failed
                    ? 'Ubuntu setup failed'
                    : installing
                    ? 'Setting up Ubuntu…'
                    : 'Ubuntu is not installed yet',
                style: AppText.bodyMedium.copyWith(color: c.ink),
              ),
              const SizedBox(height: 6),
              Text(
                failed
                    ? (ubuntu.error ?? 'Something went wrong.')
                    : installing
                    ? 'The terminal opens as soon as the download and setup are done.'
                    : 'The terminal runs Ubuntu 24.04 on your phone. About '
                          '30 MB are downloaded, checked and unpacked once.',
                textAlign: TextAlign.center,
                style: AppText.small.copyWith(
                  color: failed ? c.danger : c.muted,
                ),
              ),
              const SizedBox(height: 18),
              if (installing) ...[
                SizedBox(
                  width: 220,
                  child: LinearProgressIndicator(
                    // null = indeterminate: the current phase has no percentage
                    value: ubuntu.progressValue,
                    minHeight: 4,
                    color: c.ink,
                    backgroundColor: c.neutral,
                  ),
                ),
                if (ubuntu.progress.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      ubuntu.progress,
                      style: AppText.caption.copyWith(color: c.muted),
                    ),
                  ),
              ] else if (failed)
                AppButton(
                  label: 'Retry',
                  icon: IconsaxPlusBroken.refresh,
                  destructive: true,
                  onTap: () => openTerminalFlow(context),
                )
              else
                AppButton(
                  label: 'Set up Ubuntu',
                  icon: IconsaxPlusBroken.document_download,
                  onTap: () => openTerminalFlow(context),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Esc / Tab / Ctrl / arrows / symbols that phone keyboards lack.
class _ExtraKeys extends StatelessWidget {
  const _ExtraKeys({required this.session});
  final TermSession session;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return AnimatedBuilder(
      animation: session,
      builder: (context, _) {
        Widget key(
          Widget child,
          VoidCallback f, {
          bool on = false,
          double w = 40,
        }) => Padding(
          padding: const EdgeInsets.only(right: 5),
          child: Pressable(
            scale: 0.94,
            onTap: f,
            builder: (_, pressed) => Container(
              width: w,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: on ? c.btnBg : (pressed ? c.neutralActive : c.neutral),
                borderRadius: context.rad('smallElement'),
              ),
              child: DefaultTextStyle(
                style: TextStyle(
                  fontFamily: AppText.mono,
                  fontSize: 12.5,
                  color: on ? c.btnFg : c.ink,
                  fontWeight: FontWeight.w500,
                ),
                child: IconTheme(
                  data: IconThemeData(color: on ? c.btnFg : c.ink, size: 18),
                  child: child,
                ),
              ),
            ),
          ),
        );
        Widget txt(String s) => key(Text(s), () => session.text(s), w: 34);
        return Container(
          height: 44,
          // a solid surface, not just a top border: without a color the
          // terminal visibly scrolls behind the keys and bleeds through
          decoration: BoxDecoration(
            color: c.surface,
            border: Border(top: BorderSide(color: c.divider)),
          ),
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(8, 5, 4, 5),
            children: [
              key(const Text('ESC'), () => session.key(TerminalKey.escape)),
              key(const Text('TAB'), () => session.key(TerminalKey.tab)),
              key(
                const Text('CTRL'),
                session.toggleCtrl,
                on: session.ctrl,
                w: 48,
              ),
              key(
                const Icon(IconsaxPlusBroken.arrow_up_2),
                () => session.key(TerminalKey.arrowUp),
              ),
              key(
                const Icon(IconsaxPlusBroken.arrow_down_1),
                () => session.key(TerminalKey.arrowDown),
              ),
              key(
                const Icon(IconsaxPlusBroken.arrow_left_2),
                () => session.key(TerminalKey.arrowLeft),
              ),
              key(
                const Icon(IconsaxPlusBroken.arrow_right_3),
                () => session.key(TerminalKey.arrowRight),
              ),
              key(
                const Text('HOME'),
                () => session.key(TerminalKey.home),
                w: 52,
              ),
              key(const Text('END'), () => session.key(TerminalKey.end), w: 46),
              key(
                const Text('PGUP'),
                () => session.key(TerminalKey.pageUp),
                w: 50,
              ),
              key(
                const Text('PGDN'),
                () => session.key(TerminalKey.pageDown),
                w: 50,
              ),
              key(const Text('^C'), session.interrupt),
              key(
                const Text('^D'),
                () => session.key(TerminalKey.keyD, withCtrl: true),
              ),
              key(
                const Text('^Z'),
                () => session.key(TerminalKey.keyZ, withCtrl: true),
              ),
              key(
                const Text('^L'),
                () => session.key(TerminalKey.keyL, withCtrl: true),
              ),
              for (final s in [
                '|',
                '/',
                '-',
                '~',
                r'$',
                '&',
                '*',
                '"',
                "'",
                r'\',
                '_',
                '=',
                ':',
                ';',
                '>',
                '<',
              ])
                txt(s),
            ],
          ),
        );
      },
    );
  }
}
