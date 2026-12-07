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

/// Real terminal in two placements (Settings → Terminal → "Open terminal as"):
/// - `TerminalDrawer`: the bottom drawer under the editor, resizable,
/// - `TerminalSurface`: a full editor-area view, like an open file tab.
///
/// Both render the same `_TerminalPane` (the Ubuntu shell via proot). Hiding
/// either one only minimizes it — the shells keep running; sessions end via
/// their tab's ×, "Close all" or a container reinstall.

class TerminalDrawer extends StatefulWidget {
  const TerminalDrawer({super.key});
  @override
  State<TerminalDrawer> createState() => _TerminalDrawerState();
}

class _TerminalDrawerState extends State<TerminalDrawer> {
  bool _dragging = false;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    // Height is a fraction of the space actually available for the panel —
    // with the keyboard open that is less, so the drawer (and the extra keys
    // row at its bottom) shrink instead of being cut off behind the keyboard.
    final m = MediaQuery.of(context);
    final availH = m.size.height - m.viewInsets.bottom - m.padding.top;
    final full = availH * app.terminalFraction;
    return AnimatedContainer(
      duration: _dragging ? Duration.zero : context.cfg.motion('base'),
      curve: Curves.easeOutCubic,
      height: app.terminalOpen ? full : 0,
      clipBehavior: Clip.hardEdge,
      decoration: const BoxDecoration(),
      child: OverflowBox(
        alignment: Alignment.topCenter,
        minHeight: full,
        maxHeight: full,
        child: app.terminalOpen
            ? _DrawerPanel(
                onDrag: (dy) =>
                    app.setTerminalFraction(app.terminalFraction - dy / availH),
                onDragState: (v) => setState(() => _dragging = v),
              )
            : const SizedBox.shrink(),
      ),
    );
  }
}

/// The drawer placement: header with session tabs (drag to resize) + pane.
class _DrawerPanel extends StatefulWidget {
  const _DrawerPanel({required this.onDrag, required this.onDragState});
  final ValueChanged<double> onDrag;
  final ValueChanged<bool> onDragState;
  @override
  State<_DrawerPanel> createState() => _DrawerPanelState();
}

class _DrawerPanelState extends State<_DrawerPanel> {
  AppState? _listening;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final app = AppScope.read(context);
    if (!identical(_listening, app)) {
      _listening?.ubuntu.removeListener(_onUbuntuChanged);
      _listening?.removeListener(_onUbuntuChanged);
      _listening = app;
      // The Ubuntu service is a separate ChangeNotifier: the drawer must
      // react when an install finishes so the terminal replaces the
      // installer right away (it used to need an app restart).
      app.ubuntu.addListener(_onUbuntuChanged);
      app.addListener(_onUbuntuChanged);
      // install already finished while the drawer was closed: start now
      if (app.ubuntu.ready && app.terms.isEmpty) app.newTerminal();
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
    // install just finished: start the first session right away
    final app = _listening!;
    if (app.ubuntu.ready && app.terms.isEmpty) app.newTerminal();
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
      child: Column(
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onVerticalDragStart: (_) => widget.onDragState(true),
            onVerticalDragUpdate: (d) => widget.onDrag(d.delta.dy),
            onVerticalDragEnd: (_) => widget.onDragState(false),
            child: SizedBox(
              height: 44,
              child: Row(
                children: [
                  Expanded(
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 6,
                      ),
                      children: [
                        for (var i = 0; i < app.terms.length; i++)
                          _TermTab(
                            label:
                                '${app.terms[i].label} ${app.terms[i].title}',
                            active: i == app.activeTerm,
                            onTap: () => app.setActiveTerm(i),
                            onClose: () => app.closeTerminalTab(i),
                          ),
                        // "New terminal" is a chip, not a tiny icon: concurrent
                        // sessions are the point of the tab row.
                        _NewTermTab(
                          onTap: app.terms.isEmpty || app.ubuntu.ready
                              ? () => app.newTerminal()
                              : null,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  // paste without selecting text first — the clipboard button
                  // every terminal app has; copy lives in the selection toolbar
                  _HBtn(IconsaxPlusBroken.clipboard_text, 'Paste', () {
                    final t = app.currentTerm;
                    Clipboard.getData(Clipboard.kTextPlain).then((d) {
                      final text = d?.text;
                      if (t != null && text != null && text.isNotEmpty) {
                        t.terminal.paste(text);
                      }
                    });
                  }),
                  const SizedBox(width: 6),
                  _HBtn(IconsaxPlusBroken.maximize_4, 'Resize', () {
                    app.setTerminalFraction(
                      app.terminalFraction > 0.55 ? 0.4 : 0.75,
                    );
                  }),
                  const SizedBox(width: 6),
                  // Hide minimizes; the shells keep running in the background.
                  _HBtn(
                    IconsaxPlusBroken.arrow_down_1,
                    'Minimize',
                    () => app.toggleTerminal(false),
                  ),
                  const SizedBox(width: 8),
                ],
              ),
            ),
          ),
          Container(height: 1, color: c.divider),
          Expanded(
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
          ),
        ],
      ),
    );
  }
}

/// The tab placement: fills the editor area like an open file. A slim
/// toolbar instead of the drawer's session row (the editor tab bar holds
/// one pill per session); everything else is the shared pane.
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
      if (app.ubuntu.ready && app.terms.isEmpty) app.newTerminal();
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
    if (app.ubuntu.ready && app.terms.isEmpty) app.newTerminal();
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
      child: Column(
        children: [
          SizedBox(
            height: 44,
            child: Row(
              children: [
                const SizedBox(width: 8),
                _NewTermTab(
                  onTap: app.terms.isEmpty || app.ubuntu.ready
                      ? () => app.newTerminal()
                      : null,
                ),
                const Spacer(),
                // paste without selecting text first; copy lives in the
                // selection toolbar
                _HBtn(IconsaxPlusBroken.clipboard_text, 'Paste', () {
                  final t = app.currentTerm;
                  Clipboard.getData(Clipboard.kTextPlain).then((d) {
                    final text = d?.text;
                    if (t != null && text != null && text.isNotEmpty) {
                      t.terminal.paste(text);
                    }
                  });
                }),
                const SizedBox(width: 6),
                // Hide minimizes; the shells keep running in the background.
                _HBtn(
                  IconsaxPlusBroken.arrow_down_1,
                  'Minimize',
                  () => app.toggleTerminal(false),
                ),
                const SizedBox(width: 8),
              ],
            ),
          ),
          Container(height: 1, color: c.divider),
          Expanded(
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
          ),
        ],
      ),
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

/// Shown instead of the terminal while Ubuntu is not installed: the
/// terminal itself stays blocked until setup finished.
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
                    : ubuntu.state == UbuntuState.installing
                    ? 'Setting up Ubuntu…'
                    : 'Ubuntu is not installed yet',
                style: AppText.bodyMedium.copyWith(color: c.ink),
              ),
              const SizedBox(height: 6),
              Text(
                failed
                    ? (ubuntu.error ?? 'Something went wrong.')
                    : ubuntu.state == UbuntuState.installing
                    ? 'The terminal opens as soon as the download and setup are done.'
                    : 'Terminal is unavailable until Ubuntu is installed. Close and reopen it to set up.',
                textAlign: TextAlign.center,
                style: AppText.small.copyWith(
                  color: failed ? c.danger : c.muted,
                ),
              ),
              const SizedBox(height: 18),
              if (ubuntu.state == UbuntuState.installing) ...[
                SizedBox(
                  width: 220,
                  child: LinearProgressIndicator(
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
                  onTap: () => ubuntu.install(),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _TermTab extends StatelessWidget {
  const _TermTab({
    required this.label,
    required this.active,
    required this.onTap,
    required this.onClose,
  });
  final String label;
  final bool active;
  final VoidCallback onTap, onClose;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Pressable(
        scale: 0.97,
        onTap: onTap,
        builder: (_, _) => Container(
          padding: EdgeInsets.only(left: 12, right: active ? 4 : 12),
          decoration: BoxDecoration(
            color: active ? c.neutralActive : Colors.transparent,
            borderRadius: context.rad('tab'),
          ),
          child: Row(
            children: [
              Icon(
                IconsaxPlusBroken.command_square,
                size: 17,
                color: active ? c.ink : c.muted,
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: AppText.label.copyWith(
                  color: active ? c.ink : c.muted,
                  fontSize: 14.5,
                ),
              ),
              if (active)
                Pressable(
                  scale: 0.9,
                  onTap: onClose,
                  builder: (_, _) => Padding(
                    padding: const EdgeInsets.all(6),
                    child: Icon(
                      IconsaxPlusBroken.close_circle,
                      size: 17,
                      color: c.muted,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The "new terminal" chip: a full tab-shaped button so it reads as another
/// session, and disabled while the container is being installed.
class _NewTermTab extends StatelessWidget {
  const _NewTermTab({this.onTap});
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final enabled = onTap != null;
    return Padding(
      padding: const EdgeInsets.only(right: 2),
      child: Pressable(
        scale: 0.97,
        onTap: onTap,
        builder: (_, _) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: c.neutral,
            borderRadius: context.rad('tab'),
          ),
          child: Row(
            children: [
              Icon(
                IconsaxPlusBroken.add,
                size: 17,
                color: enabled ? c.ink : c.hint,
              ),
              const SizedBox(width: 6),
              Text(
                'New',
                style: AppText.label.copyWith(
                  color: enabled ? c.ink : c.hint,
                  fontSize: 14.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HBtn extends StatelessWidget {
  const _HBtn(this.icon, this.label, this.onTap);
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Pressable(
    scale: 0.9,
    semanticLabel: label,
    onTap: onTap,
    builder: (_, _) => SizedBox(
      width: 38,
      height: 38,
      child: Icon(icon, size: 20, color: context.c.icon),
    ),
  );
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
          decoration: BoxDecoration(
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
