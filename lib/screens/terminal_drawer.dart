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
import '../widgets/sheets.dart';

/// Real terminal drawer between the editor and the footer: square top edge,
/// resizable by dragging the header, several sessions, extra keys row.
/// The shell is bash inside the built-in Ubuntu (proot) container; until
/// that is installed the drawer shows the installer instead.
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
            ? _Panel(
                onDrag: (dy) => app.setTerminalFraction(app.terminalFraction - dy / availH),
                onDragState: (v) => setState(() => _dragging = v),
              )
            : const SizedBox.shrink(),
      ),
    );
  }
}

class _Panel extends StatefulWidget {
  const _Panel({required this.onDrag, required this.onDragState});
  final ValueChanged<double> onDrag;
  final ValueChanged<bool> onDragState;
  @override
  State<_Panel> createState() => _PanelState();
}

class _PanelState extends State<_Panel> {
  bool _promptShown = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _afterFrame());
  }

  @override
  void didUpdateWidget(covariant _Panel old) {
    super.didUpdateWidget(old);
    WidgetsBinding.instance.addPostFrameCallback((_) => _afterFrame());
  }

  /// After every layout pass: sync the pty size with the real view size
  /// (fixes lines disappearing when a typed command wraps) and start a
  /// session / the Ubuntu installer when the drawer just opened.
  void _afterFrame() {
    if (!mounted) return;
    final app = AppScope.read(context);
    if (!app.terminalOpen) return;
    if (app.ubuntu.ready) {
      if (app.terms.isEmpty) app.newTerminal();
      app.currentTerm?.syncSize();
      return;
    }
    if (_promptShown) return;
    _promptShown = true;
    _showUbuntuIntro();
  }

  /// "The download will begin now" popup on the first terminal open.
  Future<void> _showUbuntuIntro() async {
    final app = AppScope.read(context);
    final start = await showAppDialog<bool>(
      context,
      builder: (ctx) => Column(mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          Icon(IconsaxPlusBroken.cpu, size: 30, color: ctx.c.ink),
          const SizedBox(width: 12),
          Expanded(
              child: Text('Ubuntu is not installed yet',
                  style: AppText.pageTitle.copyWith(color: ctx.c.ink))),
        ]),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: Text(
            'TermCode\'s terminal runs Ubuntu 22.04 through proot. '
            'The download (about 26 MB) will begin now — the terminal '
            'stays available for everything else meanwhile.',
            style: AppText.small.copyWith(color: ctx.c.muted),
          ),
        ),
        const SizedBox(height: 20),
        Row(children: [
          Expanded(
              child: DialogButton(
                  label: 'Not now', onTap: () => Navigator.pop(ctx, false))),
          const SizedBox(width: 10),
          Expanded(
              child: DialogButton(
                  label: 'Download',
                  primary: true,
                  onTap: () => Navigator.pop(ctx, true))),
        ]),
      ]),
    );
    if (start == true) app.ubuntu.install();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final app = AppScope.of(context);
    final cur = app.currentTerm;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ubuntu = app.ubuntu;

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(top: BorderSide(color: c.border, width: 1)),
      ),
      child: Column(children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onVerticalDragStart: (_) => widget.onDragState(true),
          onVerticalDragUpdate: (d) => widget.onDrag(d.delta.dy),
          onVerticalDragEnd: (_) => widget.onDragState(false),
          child: SizedBox(
            height: 42,
            child: Row(children: [
              Expanded(
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  children: [
                    for (var i = 0; i < app.terms.length; i++)
                      _TermTab(
                        label: '${app.terms[i].label} ${app.terms[i].title}',
                        active: i == app.activeTerm,
                        onTap: () => app.setActiveTerm(i),
                        onClose: () => app.closeTerminalTab(i),
                      ),
                    _HBtn(IconsaxPlusBroken.add, 'New terminal', () { app.newTerminal(); }),
                  ],
                ),
              ),
              _HBtn(IconsaxPlusBroken.copy, 'Copy selection', () {
                final t = cur?.selectedText;
                if (t != null && t.isNotEmpty) Clipboard.setData(ClipboardData(text: t));
              }),
              _HBtn(IconsaxPlusBroken.clipboard_text, 'Paste', () async {
                final d = await Clipboard.getData(Clipboard.kTextPlain);
                if (d?.text != null) cur?.terminal.paste(d!.text!);
              }),
              _HBtn(IconsaxPlusBroken.maximize_4, 'Resize', () {
                app.setTerminalFraction(app.terminalFraction > 0.55 ? 0.4 : 0.75);
              }),
              _HBtn(IconsaxPlusBroken.arrow_down_1, 'Hide', () => app.toggleTerminal(false)),
              const SizedBox(width: 4),
            ]),
          ),
        ),
        Container(height: 1, color: c.divider),
        Expanded(
          child: !ubuntu.ready
              ? _UbuntuInstaller(ubuntu: ubuntu)
                  : (cur == null
                      ? const SizedBox.shrink()
                      : TerminalView(
                      cur.terminal,
                      key: ObjectKey(cur),
                      controller: cur.controller,
                      theme: terminalThemeFor(c, dark),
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
                    )),
        ),
        if (cur != null && app.settings.b('termExtraKeys')) _ExtraKeys(session: cur),
      ]),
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
                    : 'Terminal is unavailable until Ubuntu is installed.',
                textAlign: TextAlign.center,
                style: AppText.small.copyWith(color: failed ? c.danger : c.muted),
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
                    child: Text(ubuntu.progress,
                        style: AppText.caption.copyWith(color: c.muted)),
                  ),
                ] else
                  AppButton(
                    label: failed ? 'Retry' : 'Download Ubuntu',
                    icon: failed ? IconsaxPlusBroken.refresh : IconsaxPlusBroken.document_download,
                    destructive: failed,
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
  const _TermTab({required this.label, required this.active, required this.onTap, required this.onClose});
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
          child: Row(children: [
            Icon(IconsaxPlusBroken.command_square, size: 17, color: active ? c.ink : c.muted),
            const SizedBox(width: 8),
            Text(label, style: AppText.label.copyWith(color: active ? c.ink : c.muted, fontSize: 14.5)),
            if (active)
              Pressable(
                scale: 0.9,
                onTap: onClose,
                builder: (_, _) => Padding(
                  padding: const EdgeInsets.all(6),
                  child: Icon(IconsaxPlusBroken.close_circle, size: 17, color: c.muted),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

class _HBtn extends StatelessWidget {
  const _HBtn(this.icon, this.label, this.onTap);
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Pressable(
        scale: 0.9,
        semanticLabel: label,
        onTap: onTap,
        builder: (_, pressed) => Container(
          width: 38,
          height: 38,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: pressed ? context.c.neutralActive : context.c.neutral,
            borderRadius: context.rad('smallElement'),
          ),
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
        Widget key(Widget child, VoidCallback f, {bool on = false, double w = 40}) => Padding(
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
                        fontWeight: FontWeight.w500),
                    child: IconTheme(
                        data: IconThemeData(color: on ? c.btnFg : c.ink, size: 18), child: child),
                  ),
                ),
              ),
            );
        Widget txt(String s) => key(Text(s), () => session.text(s), w: 34);
        return Container(
          height: 44,
          decoration: BoxDecoration(border: Border(top: BorderSide(color: c.divider))),
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(8, 5, 4, 5),
            children: [
              key(const Text('ESC'), () => session.key(TerminalKey.escape)),
              key(const Text('TAB'), () => session.key(TerminalKey.tab)),
              key(const Text('CTRL'), session.toggleCtrl, on: session.ctrl, w: 48),
              key(const Icon(IconsaxPlusBroken.arrow_up_2), () => session.key(TerminalKey.arrowUp)),
              key(const Icon(IconsaxPlusBroken.arrow_down_1), () => session.key(TerminalKey.arrowDown)),
              key(const Icon(IconsaxPlusBroken.arrow_left_2), () => session.key(TerminalKey.arrowLeft)),
              key(const Icon(IconsaxPlusBroken.arrow_right_3), () => session.key(TerminalKey.arrowRight)),
              key(const Text('HOME'), () => session.key(TerminalKey.home), w: 52),
              key(const Text('END'), () => session.key(TerminalKey.end), w: 46),
              key(const Text('PGUP'), () => session.key(TerminalKey.pageUp), w: 50),
              key(const Text('PGDN'), () => session.key(TerminalKey.pageDown), w: 50),
              key(const Text('^C'), session.interrupt),
              key(const Text('^D'), () => session.key(TerminalKey.keyD, withCtrl: true)),
              key(const Text('^Z'), () => session.key(TerminalKey.keyZ, withCtrl: true)),
              key(const Text('^L'), () => session.key(TerminalKey.keyL, withCtrl: true)),
              for (final s in ['|', '/', '-', '~', r'$', '&', '*', '"', "'", r'\', '_', '=', ':', ';', '>', '<'])
                txt(s),
            ],
          ),
        );
      },
    );
  }
}
