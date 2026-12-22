import 'dart:io';

import 'package:flutter/services.dart';
import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:material_ui/material_ui.dart';
import 'package:re_editor/re_editor.dart';
import 'package:video_player/video_player.dart';

import '../config/app_config.dart';
import '../config/app_paths.dart';
import '../state/app_state.dart';
import '../storage/local_file_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_text.dart';
import '../theme/editor_fonts.dart';
import '../utils/editor_ops.dart';
import '../widgets/indent_guides.dart';
import '../utils/language.dart';
import '../utils/nav.dart';
import '../utils/paths.dart';
import '../widgets/fs_icon.dart';
import '../widgets/pressable.dart';
import '../widgets/round_button.dart';
import '../widgets/sheets.dart';
import '../widgets/toast.dart';
import 'file_actions.dart';
import 'palette.dart';
import 'preview_screen.dart';
import 'settings/settings_home.dart';
import 'settings/themes_page.dart';
import 'status_row.dart';
import '../state/code_scroll_registry.dart';
import 'terminal_drawer.dart';

class EditorView extends StatelessWidget {
  const EditorView({super.key, required this.onMenu, required this.drawerT});
  final VoidCallback onMenu;
  final double drawerT;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = context.c;
    final m = MediaQuery.of(context);
    final tab = s.active;
    final g = context.gutter;
    final keyboard = m.viewInsets.bottom > 0;
    // the terminal is always a tab: shown even while Ubuntu installs or no
    // session exists yet (the pane then shows the installer / a hint)
    final showTerm = s.showTermTab;
    final previewable =
        tab != null && AppState.canPreview(tab.path) && !showTerm;
    final isMd = tab != null && const {'md', 'markdown'}.contains(tab.ext);
    final dur = context.cfg.motion('base');

    return Padding(
      padding: EdgeInsets.only(bottom: m.viewInsets.bottom),
      child: Column(
        children: [
          // ---- header ----
          Opacity(
            opacity: (1 - drawerT * 1.6).clamp(0.0, 1.0).toDouble(),
            child: Padding(
              padding: EdgeInsets.fromLTRB(g - 4, m.padding.top + 8, g - 4, 8),
              child: Row(
                children: [
                  RoundButton(
                    icon: IconsaxPlusBroken.sidebar_left,
                    onTap: onMenu,
                    semanticLabel: 'Files',
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Pressable(
                      scale: 0.99,
                      onTap: () => showCommandPalette(context),
                      builder: (_, _) => Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            tab?.name ?? 'TermCode',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.headerTitle.copyWith(color: c.ink),
                          ),
                          Text(
                            s.hasProject ? s.activeSubtitle : 'No folder open',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.small.copyWith(color: c.muted),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (previewable) ...[
                    RoundButton(
                      icon: isMd
                          ? IconsaxPlusBroken.eye
                          : IconsaxPlusBroken.play,
                      onTap: () => openPreview(context, tab.path),
                      semanticLabel: isMd ? 'Preview' : 'Run',
                    ),
                    const SizedBox(width: 8),
                  ],
                  RoundButton(
                    icon: IconsaxPlusBroken.more,
                    onTap: () => showEditorMenu(context),
                    semanticLabel: 'More',
                  ),
                ],
              ),
            ),
          ),
          if (s.tabs.isNotEmpty || s.terms.isNotEmpty) _TabBar(gutter: g),
          // ---- editor ----
          Expanded(
            child: showTerm
                ? const TerminalSurface()
                : tab == null
                ? const _EmptyState()
                : tab.isMedia
                ? _MediaView(key: ValueKey('media|${tab.path}'), tab: tab)
                : _CodeArea(
                    key: ValueKey(
                      '${tab.path}|${s.settings.b('folding')}|'
                      '${s.settings.i('tabSize')}|${s.settings.b('wordWrap')}|'
                      '${s.settings.d('fontSize')}|${s.settings.s('editorFont')}',
                    ),
                    tab: tab,
                  ),
          ),
          // ---- footer: status slides away with the keyboard, keys away with the terminal ----
          AnimatedSize(
            duration: dur,
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: keyboard || showTerm
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: EdgeInsets.symmetric(horizontal: g),
                    child: const SizedBox(height: 32, child: StatusRow()),
                  ),
          ),
          AnimatedSize(
            duration: dur,
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: (s.termVisible || !s.settings.b('keyRow'))
                ? SizedBox(
                    width: double.infinity,
                    height: keyboard ? 0 : m.padding.bottom + 8,
                  )
                : Padding(
                    padding: EdgeInsets.only(
                      bottom: keyboard ? 6 : 10 + m.padding.bottom,
                      top: 2,
                    ),
                    child: _ActionBar(tab: tab),
                  ),
          ),
        ],
      ),
    );
  }
}

/// The editor header's ⋮ menu: the actions for the file in front of you
/// and the app-level ones. "Terminal" shows the terminal tab like any
/// other tab; more sessions come from "New terminal session" (or a pill's
/// long-press).
void showEditorMenu(BuildContext context) {
  final s = AppScope.read(context);
  final tab = s.active;
  final dir = tab != null ? dirName(tab.path) : s.root;
  showAppSheet<void>(
    context,
    builder: (ctx) {
      void run(VoidCallback fn) {
        Navigator.pop(ctx);
        fn();
      }

      return SheetList(
        children: [
          if (tab != null) ...[
            SheetLabel(tab.name),
            SheetItem(
              icon: IconsaxPlusBroken.save_2,
              label: tab.dirty ? 'Save — unsaved changes' : 'Save',
              onTap: () => run(() => guard(context, () => s.saveTab(tab))),
            ),
            if (s.tabs.length > 1)
              SheetItem(
                icon: IconsaxPlusBroken.save_add,
                label: 'Save all',
                onTap: () => run(() => guard(context, s.saveAll)),
              ),
            if (AppState.canPreview(tab.path))
              SheetItem(
                icon: IconsaxPlusBroken.play,
                label: 'Run / preview',
                subtitle: 'HTML, Markdown, SVG',
                onTap: () => run(() => openPreview(context, tab.path)),
              ),
            SheetItem(
              icon: IconsaxPlusBroken.search_normal_1,
              label: 'Find in file',
              onTap: () => run(() => findFlow(context)),
            ),
          ],
          if (dir != null)
            SheetItem(
              icon: IconsaxPlusBroken.add,
              label: 'New file',
              onTap: () => run(() => newFileFlow(context, dir)),
            ),
          SheetItem(
            icon: IconsaxPlusBroken.element,
            label: 'New terminal session',
            subtitle: 'Ubuntu bash tab, opens or resumes',
            onTap: () => run(() => openTerminalFlow(context, newSession: true)),
          ),
          SheetItem(
            icon: IconsaxPlusBroken.command_square,
            label: 'Command palette',
            onTap: () => run(() => showCommandPalette(context)),
          ),
          SheetItem(
            icon: IconsaxPlusBroken.setting_2,
            label: 'Settings',
            onTap: () => run(() => pushPage(context, const SettingsHome())),
          ),
          SheetItem(
            icon: IconsaxPlusBroken.close_circle,
            label: 'Exit TermCode',
            danger: true,
            // the same exit the back button takes: with the confirm
            // setting on, the dialog asks first — a raw pop would kill
            // the app (and its shells) with no chance to save
            onTap: () => run(() => maybeExitTermCode(context)),
          ),
        ],
      );
    },
  );
}

// ------------------------------------------------------------------ tab bar

/// The tab strip scrolls horizontally; the active (last opened) tab is
/// scrolled into view automatically.
class _TabBar extends StatefulWidget {
  const _TabBar({required this.gutter});
  final double gutter;

  @override
  State<_TabBar> createState() => _TabBarState();
}

class _TabBarState extends State<_TabBar> {
  final List<GlobalKey> _keys = [];
  final GlobalKey _termKey = GlobalKey();

  @override
  void didUpdateWidget(covariant _TabBar old) {
    super.didUpdateWidget(old);
    final app = AppScope.of(context);
    // A new tab was opened or the active tab changed: keep it visible.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (app.showTermTab) {
        final ctx = _termKey.currentContext;
        if (ctx != null) {
          Scrollable.ensureVisible(
            ctx,
            alignment: 0.5,
            duration: const Duration(milliseconds: 220),
          );
        }
      } else if (app.activeIndex >= 0 && app.activeIndex < _keys.length) {
        final ctx = _keys[app.activeIndex].currentContext;
        if (ctx != null) {
          Scrollable.ensureVisible(
            ctx,
            alignment: 0.5,
            duration: const Duration(milliseconds: 220),
          );
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = context.c;
    while (_keys.length < s.tabs.length) {
      _keys.add(GlobalKey());
    }
    _keys.removeRange(s.tabs.length.clamp(0, _keys.length), _keys.length);
    return SizedBox(
      height: context.sz('tab') + 8,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(
          horizontal: widget.gutter - 4,
          vertical: 4,
        ),
        children: [
          for (var i = 0; i < s.tabs.length; i++)
            KeyedSubtree(
              key: _keys[i],
              child: _TabPill(index: i),
            ),
          // terminal sessions live as pills in the same strip, like open files
          for (var i = 0; i < s.terms.length; i++)
            KeyedSubtree(
              key: i == s.activeTerm ? _termKey : null,
              child: _TermPill(index: i),
            ),
          Pressable(
            scale: 0.92,
            semanticLabel: 'New file',
            onTap: () {
              final dir = s.active != null
                  ? s.active!.path.substring(0, s.active!.path.lastIndexOf('/'))
                  : s.root;
              if (dir != null) newFileFlow(context, dir.isEmpty ? '/' : dir);
            },
            builder: (_, _) => SizedBox(
              width: context.sz('tab'),
              height: context.sz('tab'),
              child: Icon(IconsaxPlusBroken.add, size: 22, color: c.ink),
            ),
          ),
        ],
      ),
    );
  }
}

/// A terminal session as a tab pill (the "terminal as a tab" placement):
/// tap opens it, long-press offers session actions, the pill's × closes it —
/// exactly like the file pills.
class _TermPill extends StatelessWidget {
  const _TermPill({required this.index});
  final int index;

  /// Closes one/all terminal sessions, asking first while shells are
  /// alive and the confirm setting is on.
  static Future<void> _closeTerm(
    BuildContext context,
    AppState s,
    VoidCallback close,
  ) async {
    if (!s.settings.b('confirmCloseTerminal')) {
      close();
      return;
    }
    final ok = await confirmDialog(
      context,
      title: 'Close terminal?',
      message: 'The shell session stops running.',
      confirmLabel: 'Close',
      destructive: true,
    );
    if (ok) close();
  }

  void _menu(BuildContext context, AppState s) {
    showAppSheet<void>(
      context,
      builder: (ctx) {
        void run(VoidCallback f) {
          Navigator.pop(ctx);
          f();
        }

        return SheetList(
          children: [
            const SheetLabel('Terminal'),
            SheetItem(
              icon: IconsaxPlusBroken.add,
              label: 'New terminal session',
              subtitle: 'Another Ubuntu shell tab',
              onTap: () => run(() => s.newTerminal()),
            ),
            SheetItem(
              icon: IconsaxPlusBroken.close_circle,
              label: 'Close this session',
              onTap: () => run(() =>
                  _closeTerm(context, s, () => s.closeTerminalTab(index))),
            ),
            if (s.terms.length > 1)
              SheetItem(
                icon: IconsaxPlusBroken.close_square,
                label: 'Close all sessions',
                danger: true,
                onTap: () => run(() =>
                    _closeTerm(context, s, s.closeAllTerminals)),
              ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = context.c;
    if (index >= s.terms.length) return const SizedBox.shrink();
    final t = s.terms[index];
    final active = s.showTermTab && index == s.activeTerm;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Pressable(
        scale: 0.97,
        onTap: () => s.setActiveTerm(index),
        onLongPress: () => _menu(context, s),
        builder: (_, _) => AnimatedContainer(
          duration: context.cfg.motion('base'),
          height: context.sz('tab'),
          padding: EdgeInsets.only(left: 12, right: active ? 4 : 12),
          decoration: BoxDecoration(
            color: active ? c.surface : Colors.transparent,
            borderRadius: context.rad('tab'),
            border: Border.all(
              color: active ? c.border : Colors.transparent,
              width: 0.8,
            ),
          ),
          child: Row(
            children: [
              Icon(
                IconsaxPlusBroken.command_square,
                size: 18,
                color: t.alive ? (active ? c.ink : c.muted) : c.hint,
              ),
              const SizedBox(width: 9),
              Text(
                '${t.label} ${t.title}',
                style: AppText.bodyMedium.copyWith(
                  color: active ? c.ink : c.muted,
                  fontSize: 16,
                ),
              ),
              if (active)
                Pressable(
                  scale: 0.9,
                  semanticLabel: 'Close terminal',
                  onTap: () => _closeTerm(
                    context,
                    s,
                    () => s.closeTerminalTab(index),
                  ),
                  builder: (_, _) => Padding(
                    padding: const EdgeInsets.all(8),
                    child: Icon(
                      IconsaxPlusBroken.close_circle,
                      size: 19,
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

class _TabPill extends StatelessWidget {
  const _TabPill({required this.index});
  final int index;

  void _menu(BuildContext context, AppState s) {
    final tab = s.tabs[index];
    showAppSheet<void>(
      context,
      builder: (ctx) {
        void run(VoidCallback f) {
          Navigator.pop(ctx);
          f();
        }

        return SheetList(
          children: [
            SheetLabel(tab.name),
            SheetItem(
              icon: IconsaxPlusBroken.save_2,
              label: 'Save',
              onTap: () => run(() => guard(context, () => s.saveTab(tab))),
            ),
            SheetItem(
              icon: IconsaxPlusBroken.close_circle,
              label: 'Close',
              onTap: () => run(() => closeTabFlow(context, index)),
            ),
            SheetItem(
              icon: IconsaxPlusBroken.close_square,
              label: 'Close others',
              disabled: s.tabs.length < 2,
              onTap: () => run(() => s.closeOthers(index)),
            ),
            SheetItem(
              icon: IconsaxPlusBroken.trash,
              label: 'Close all',
              onTap: () => run(s.closeAllTabs),
            ),
            SheetItem(
              icon: IconsaxPlusBroken.link_2,
              label: 'Copy path',
              onTap: () => run(() {
                Clipboard.setData(ClipboardData(text: tab.path));
                showToast(context, 'Path copied');
              }),
            ),
            if (tab.preview)
              SheetItem(
                icon: IconsaxPlusBroken.tick_circle,
                label: 'Keep open',
                subtitle: 'Stop this tab making room for the next file',
                onTap: () => run(() => s.pinTab(tab)),
              ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = context.c;
    final tab = s.tabs[index];
    // while the terminal is on screen no file tab is "in front" — exactly
    // one pill may look active at a time
    final active = index == s.activeIndex && !s.showTermTab;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Pressable(
        scale: 0.97,
        onTap: () => s.setActive(index),
        onLongPress: () => _menu(context, s),
        builder: (_, _) => AnimatedContainer(
          duration: context.cfg.motion('base'),
          height: context.sz('tab'),
          padding: EdgeInsets.only(left: 12, right: active ? 4 : 12),
          decoration: BoxDecoration(
            color: active ? c.surface : Colors.transparent,
            borderRadius: context.rad('tab'),
            border: Border.all(
              color: active ? c.border : Colors.transparent,
              width: 0.8,
            ),
          ),
          child: Row(
            children: [
              FsIcon(isDir: false, ext: tab.ext, size: 19, name: tab.name),
              const SizedBox(width: 9),
              Text(
                tab.name,
                style: AppText.bodyMedium.copyWith(
                  color: active ? c.ink : c.muted,
                  fontSize: 16,
                  // a preview tab (it makes room for the next opened file)
                  // is italic, like in desktop editors
                  fontStyle: tab.preview ? FontStyle.italic : null,
                ),
              ),
              if (tab.dirty) ...[
                const SizedBox(width: 8),
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: c.ink.fade(0.55),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ],
              if (active)
                Pressable(
                  scale: 0.9,
                  semanticLabel: 'Close tab',
                  onTap: () => closeTabFlow(context, index),
                  builder: (_, _) => Padding(
                    padding: const EdgeInsets.all(8),
                    child: Icon(
                      IconsaxPlusBroken.close_circle,
                      size: 19,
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

// ---------------------------------------------------------------- code area

/// re_editor requires a PreferredSizeWidget from findBuilder, but find &
/// replace is the popup dialog (findFlow) — this renders nothing at all.
class _HiddenFindPanel extends StatelessWidget implements PreferredSizeWidget {
  const _HiddenFindPanel();

  @override
  Size get preferredSize => Size.zero;

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

class _CodeArea extends StatefulWidget {
  const _CodeArea({super.key, required this.tab});
  final EditorTab tab;
  @override
  State<_CodeArea> createState() => _CodeAreaState();
}

class _CodeAreaState extends State<_CodeArea> {
  late final CodeFindController _find;
  final CodeScrollController _scroll = CodeScrollController();
  VoidCallback? _unbind;

  @override
  void initState() {
    super.initState();
    _find = CodeFindController(widget.tab.controller);
    widget.tab.find = _find;
    // the live scroller registers under the tab's path: AppState reads
    // it to remember/restore where the user was in this file
    _unbind = CodeScroll.bind(widget.tab.path, _scroll.verticalScroller);
    _restoreScrollAfterFrame();
  }

  void _restoreScrollAfterFrame() {
    final nav = widget.tab.nav;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final sc = _scroll.verticalScroller;
      if (sc.hasClients && nav.scroll > 0) {
        final max = sc.position.maxScrollExtent;
        if (max > 0) sc.position.jumpTo(nav.scroll.clamp(0, max));
      }
    });
  }

  @override
  void dispose() {
    widget.tab.find = null;
    _find.dispose();
    _unbind?.call();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = context.c;
    final st = s.settings;
    final tab = widget.tab;
    final lang = langForName(tab.name);
    final folding = st.b('folding');
    final lineNumbers = st.b('lineNumbers');
    final indentGuides = st.b('indentGuides');
    final editor = CodeEditor(
      controller: tab.controller,
      scrollController: _scroll,
      findController: _find,
      // find & replace lives as a popup dialog (findFlow); the built-in bar
      // above the code stays hidden
      findBuilder: (context, controller, readOnly) => const _HiddenFindPanel(),
      wordWrap: st.b('wordWrap'),
      autocompleteSymbols: st.b('autoClose'),
      chunkAnalyzer: folding
          ? const DefaultCodeChunkAnalyzer()
          : const NonCodeChunkAnalyzer(),
      commentFormatter: lang.comment.isEmpty
          ? null
          : DefaultCodeCommentFormatter(singleLinePrefix: lang.comment),
      padding: const EdgeInsets.only(top: 6, bottom: 28, right: 16),
      style: CodeEditorStyle(
        fontSize: st.d('fontSize'),
        fontFamily: st.s('editorFont'),
        fontWeight: fontWeightById(st.s('editorFontWeight')),
        fontHeight: st.d('lineHeight').clamp(1.0, 3.0).toDouble(),
        textColor: c.ink,
        backgroundColor: Colors.transparent,
        selectionColor: c.handle.fade(0.22),
        cursorColor: c.ink,
        cursorWidth: 2,
        cursorLineColor: st.b('highlightLine') ? c.lineHighlight : null,
        chunkIndicatorColor: c.hint,
        codeTheme: highlightThemeFor(lang, c),
      ),
      indicatorBuilder: (lineNumbers || folding || indentGuides)
          ? (context, editing, chunk, notifier) => Stack(
              children: [
                if (indentGuides)
                  Positioned.fill(
                    child: IndentGuides(
                      controller: editing,
                      notifier: notifier,
                      fontSize: st.d('fontSize'),
                      fontFamily: st.s('editorFont'),
                      tabSize: st.i('tabSize'),
                    ),
                  ),
                Row(
                  children: [
                    if (lineNumbers)
                      Padding(
                        padding: EdgeInsets.only(
                            left: 12, right: folding ? 4 : 12),
                        child: DefaultCodeLineNumber(
                          controller: editing,
                          notifier: notifier,
                          minNumberCount: 2,
                        ),
                      ),
                    if (folding)
                      DefaultCodeChunkIndicator(
                        width: 18,
                        controller: chunk,
                        notifier: notifier,
                      ),
                  ],
                ),
              ],
            )
          : null,
      // slim mobile-style scrollbars (Acode-like): 3 px thumbs that fade in
      // while scrolling, instead of the long always-on desktop bars
      scrollbarBuilder: (context, child, details) => _EditorScrollbar(
        controller: details.controller,
        horizontal: details.direction == AxisDirection.right,
        child: child,
      ),
      toolbarController: MobileSelectionToolbarController(
        builder:
            ({
              required context,
              required anchors,
              required controller,
              required onDismiss,
              required onRefresh,
            }) => _SelectionToolbar(
              anchors: anchors,
              controller: controller,
              onDismiss: onDismiss,
              lang: lang,
            ),
      ),
    );

    if (st.b('autocomplete') && lang.mode != null) {
      final withPrompts = CodeAutocomplete(
        viewBuilder: (context, notifier, onSelected) =>
            _PromptList(notifier: notifier, onSelected: onSelected),
        promptsBuilder: DefaultCodeAutocompletePromptsBuilder(
          language: lang.mode,
          keywordPrompts: promptsFor(lang),
          relatedPrompts: relatedFor(lang),
        ),
        child: editor,
      );
      // pinch zoom is opt-in (Settings → Editor): with it off, the raw
      // pointer listener is not even in the tree
      return st.b('pinchZoom')
          ? EditorPinchZoom(child: withPrompts)
          : withPrompts;
    }
    return st.b('pinchZoom') ? EditorPinchZoom(child: editor) : editor;
  }
}

/// Opt-in (Settings → Editor) pinch to zoom the code font (10–24 pt, the
/// same range as the setting). Uses a raw pointer listener — it never
/// enters the gesture arena, so the editor keeps its taps, drags and
/// selections untouched; only a real two-finger pinch is interpreted.
class EditorPinchZoom extends StatefulWidget {
  const EditorPinchZoom({super.key, required this.child});
  final Widget child;

  @override
  State<EditorPinchZoom> createState() => _EditorPinchZoomState();
}

class _EditorPinchZoomState extends State<EditorPinchZoom> {
  final Map<int, Offset> _pts = {};
  double? _startDist;
  double _startFont = 0;

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (e) => _pts[e.pointer] = e.position,
      onPointerUp: (e) => _pts.remove(e.pointer),
      onPointerCancel: (e) => _pts.remove(e.pointer),
      onPointerMove: _onMove,
      child: widget.child,
    );
  }

  void _onMove(PointerEvent e) {
    _pts[e.pointer] = e.position;
    if (_pts.length != 2) {
      _startDist = null;
      return;
    }
    final a = _pts.values.elementAt(0);
    final b = _pts.values.elementAt(1);
    final d = (a - b).distance;
    if (d < 18) return; // fingers on top of each other: noise
    final base = _startDist;
    final app = AppScope.read(context);
    final font = app.settings.d('fontSize');
    if (base == null || base < 18) {
      _startDist = d;
      _startFont = font;
      return;
    }
    final zoomed = (_startFont * d / base).clamp(10.0, 24.0).toDouble();
    if ((zoomed - font).abs() >= 0.1) app.setSetting('fontSize', zoomed);
  }
}

class _PromptList extends StatefulWidget implements PreferredSizeWidget {
  const _PromptList({required this.notifier, required this.onSelected});
  final ValueNotifier<CodeAutocompleteEditingValue> notifier;
  final ValueChanged<CodeAutocompleteResult> onSelected;

  static const double item = 38;

  @override
  Size get preferredSize => Size(
    240,
    (item * notifier.value.prompts.length).clamp(0, 190).toDouble() + 2,
  );

  @override
  State<_PromptList> createState() => _PromptListState();
}

class _PromptListState extends State<_PromptList> {
  final ScrollController _ctl = ScrollController();

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  void _reveal(int i) {
    if (!_ctl.hasClients) return;
    final top = i * _PromptList.item;
    final view = _ctl.position.viewportDimension;
    if (top < _ctl.offset) {
      _ctl.jumpTo(top);
    } else if (top + _PromptList.item > _ctl.offset + view) {
      _ctl.jumpTo(top + _PromptList.item - view);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return ValueListenableBuilder<CodeAutocompleteEditingValue>(
      valueListenable: widget.notifier,
      builder: (context, v, _) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(v.index));
        return Container(
          constraints: BoxConstraints.loose(widget.preferredSize),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: context.rad('smallCard'),
            border: Border.all(color: c.border),
            boxShadow: const [
              BoxShadow(color: Color(0x22000000), blurRadius: 12),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: ListView.builder(
            controller: _ctl,
            padding: EdgeInsets.zero,
            itemExtent: _PromptList.item,
            itemCount: v.prompts.length,
            itemBuilder: (context, i) {
              final p = v.prompts[i];
              final on = i == v.index;
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () =>
                    widget.onSelected(v.copyWith(index: i).autocomplete),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  alignment: Alignment.centerLeft,
                  color: on ? c.neutralActive : Colors.transparent,
                  child: Text(
                    p.word,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppText.mono,
                      fontSize: 14,
                      color: c.ink,
                      fontWeight: on ? FontWeight.w500 : FontWeight.w400,
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class _SelectionToolbar extends StatelessWidget {
  const _SelectionToolbar({
    required this.anchors,
    required this.controller,
    required this.onDismiss,
    required this.lang,
  });
  final TextSelectionToolbarAnchors anchors;
  final CodeLineEditingController controller;
  final VoidCallback onDismiss;
  final Lang lang;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    Widget btn(IconData icon, VoidCallback fn, {bool rotate = false}) =>
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: fn,
          child: SizedBox(
            width: 46,
            height: 44,
            child: Center(
              child: RotatedBox(
                quarterTurns: rotate ? 1 : 0,
                child: Icon(icon, size: 21, color: c.btnFg),
              ),
            ),
          ),
        );
    return TextSelectionToolbar(
      anchorAbove: anchors.primaryAnchor,
      anchorBelow: anchors.secondaryAnchor ?? anchors.primaryAnchor,
      toolbarBuilder: (context, child) => Container(
        decoration: BoxDecoration(
          color: c.btnBg,
          borderRadius: context.rad('toolbar'),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: child,
      ),
      children: [
        btn(IconsaxPlusBroken.scissor, () {
          controller.cut();
          onDismiss();
        }),
        btn(IconsaxPlusBroken.copy, () {
          controller.copy();
          onDismiss();
        }),
        btn(IconsaxPlusBroken.clipboard_text, () {
          controller.paste();
          onDismiss();
        }),
        btn(IconsaxPlusBroken.menu_1, controller.selectAll),
        Container(
          width: 1,
          height: 22,
          margin: const EdgeInsets.symmetric(vertical: 11),
          color: c.btnFg.fade(0.25),
        ),
        btn(IconsaxPlusBroken.more, () => _more(context), rotate: true),
      ],
    );
  }

  void _more(BuildContext context) {
    onDismiss();
    showAppSheet<void>(
      context,
      builder: (ctx) {
        void run(VoidCallback fn) {
          Navigator.pop(ctx);
          fn();
        }

        return SheetList(
          children: [
            const SheetLabel('Selection'),
            SheetItem(
              icon: IconsaxPlusBroken.hashtag,
              label: 'Toggle line comment',
              disabled: lang.comment.isEmpty,
              onTap: () => run(() => toggleComment(controller, lang.comment)),
            ),
            SheetItem(
              icon: IconsaxPlusBroken.textalign_left,
              label: 'Select line',
              onTap: () => run(
                () => controller.selectLine(controller.selection.extentIndex),
              ),
            ),
            SheetItem(
              icon: IconsaxPlusBroken.document_copy,
              label: 'Duplicate line',
              onTap: () => run(() => duplicateLines(controller)),
            ),
            SheetItem(
              icon: IconsaxPlusBroken.arrow_up_2,
              label: 'Move line up',
              onTap: () => run(controller.moveSelectionLinesUp),
            ),
            SheetItem(
              icon: IconsaxPlusBroken.arrow_down_1,
              label: 'Move line down',
              onTap: () => run(controller.moveSelectionLinesDown),
            ),
            SheetItem(
              icon: IconsaxPlusBroken.arrow_right_3,
              label: 'Indent',
              onTap: () => run(controller.applyIndent),
            ),
            SheetItem(
              icon: IconsaxPlusBroken.arrow_left_2,
              label: 'Outdent',
              onTap: () => run(controller.applyOutdent),
            ),
            SheetItem(
              icon: IconsaxPlusBroken.trash,
              label: 'Delete lines',
              danger: true,
              onTap: () => run(controller.deleteSelectionLines),
            ),
          ],
        );
      },
    );
  }
}

/// The welcome screen, shown when no file is open: the logo and greeting
/// centered, then a Get started list (new file, open file/folder, terminal)
/// and a Configure list (settings, theme, command palette) — VS Code's
/// welcome page in this design system.
class _EmptyState extends StatelessWidget {
  const _EmptyState();
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = AppScope.of(context);
    final g = context.gutter;
    return ListView(
      padding: EdgeInsets.fromLTRB(g + 16, 24, g + 16, 32),
      children: [
        const SizedBox(height: 18),
        Center(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: Image.asset(
              'assets/branding/logo.png',
              width: 84,
              height: 84,
              fit: BoxFit.cover,
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Welcome to TermCode',
          textAlign: TextAlign.center,
          style: AppText.pageTitle.copyWith(color: c.ink),
        ),
        const SizedBox(height: 6),
        Text(
          'A real code editor with a real Ubuntu terminal, in your pocket.',
          textAlign: TextAlign.center,
          style: AppText.small.copyWith(color: c.muted),
        ),
        const SizedBox(height: 30),
        _WelcomeSection(
          label: 'Get started',
          items: [
            _WelcomeItem(
              icon: IconsaxPlusBroken.add,
              title: 'New file',
              subtitle: 'Create a file and start typing',
              onTap: () {
                final dir = s.root ?? '';
                if (dir.isEmpty) {
                  openFolderFlow(context);
                  return;
                }
                newFileFlow(context, dir);
              },
            ),
            _WelcomeItem(
              icon: IconsaxPlusBroken.folder_open,
              title: s.hasProject ? 'Quick open' : 'Open folder',
              subtitle: s.hasProject
                  ? 'Jump to any file by name'
                  : 'A project from your storage or an FTP server',
              onTap: () => s.hasProject
                  ? showQuickOpen(context)
                  : openFolderFlow(context),
            ),
            _WelcomeItem(
              icon: IconsaxPlusBroken.command_square,
              title: 'New terminal session',
              subtitle: 'The Ubuntu shell, apt and your files',
              onTap: () => openTerminalFlow(context, newSession: true),
            ),
          ],
        ),
        _WelcomeSection(
          label: 'Configure',
          items: [
            _WelcomeItem(
              icon: IconsaxPlusBroken.setting_2,
              title: 'Settings',
              subtitle: 'Editor, files, terminal, git',
              onTap: () => pushPage(context, const SettingsHome()),
            ),
            _WelcomeItem(
              icon: IconsaxPlusBroken.brush_2,
              title: 'Change theme',
              subtitle: 'Nord, Dracula, Gruvbox and more',
              onTap: () => pushPage(context, const ThemesPage()),
            ),
            _WelcomeItem(
              icon: IconsaxPlusBroken.element,
              title: 'Command palette',
              subtitle: 'Every action, one search box away',
              onTap: () => showCommandPalette(context),
            ),
          ],
        ),
      ],
    );
  }
}

class _WelcomeSection extends StatelessWidget {
  const _WelcomeSection({required this.label, required this.items});
  final String label;
  final List<_WelcomeItem> items;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              label,
              style: AppText.upperLabel.copyWith(color: context.c.hint),
            ),
          ),
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Container(height: 1, color: context.c.divider),
              ),
            items[i],
          ],
        ],
      ),
    );
  }
}

class _WelcomeItem extends StatelessWidget {
  const _WelcomeItem({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Pressable(
      scale: 0.99,
      onTap: onTap,
      builder: (_, _) => Container(
        padding: const EdgeInsets.fromLTRB(20, 12, 16, 12),
        child: Row(
          children: [
            Icon(icon, size: 22, color: c.ink),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppText.settingsItem.copyWith(color: c.ink),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    subtitle,
                    style: AppText.caption.copyWith(color: c.muted),
                  ),
                ],
              ),
            ),
            Icon(IconsaxPlusBroken.arrow_right_3, size: 18, color: c.hint),
          ],
        ),
      ),
    );
  }
}

/// Bordered label button (design.md §6.3, squared).
class TextActionButton extends StatelessWidget {
  const TextActionButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
  });
  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Pressable(
      onTap: onTap,
      scale: 0.96,
      builder: (_, pressed) => AnimatedContainer(
        duration: context.cfg.motion('fast'),
        height: context.sz('buttonSmall'),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        decoration: BoxDecoration(
          color: pressed ? c.neutral : c.surface,
          borderRadius: context.rad('button'),
          border: Border.all(color: c.border, width: 0.8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 20, color: c.ink),
              const SizedBox(width: 8),
            ],
            Text(
              label,
              style: AppText.buttonSm.copyWith(fontSize: 16, color: c.ink),
            ),
          ],
        ),
      ),
    );
  }
}

// --------------------------------------------------------------- action bar

class _ActionBar extends StatelessWidget {
  const _ActionBar({required this.tab});
  final EditorTab? tab;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = AppScope.of(context);
    final t = tab;
    final h = context.sz('actionBar');

    Widget btn(IconData icon, VoidCallback? fn, {String? label}) => Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Pressable(
        scale: 0.92,
        semanticLabel: label,
        onTap: fn,
        builder: (_, pressed) => AnimatedContainer(
          duration: context.cfg.motion('fast'),
          width: h,
          height: h,
          decoration: BoxDecoration(
            color: pressed ? c.neutralActive : c.neutral,
            borderRadius: context.rad('iconButton'),
          ),
          child: Icon(
            icon,
            size: context.sz('icon'),
            color: fn == null ? c.hint : c.ink,
          ),
        ),
      ),
    );
    Widget sym(String text, VoidCallback? fn) => Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Pressable(
        scale: 0.92,
        onTap: fn,
        builder: (_, pressed) => Container(
          width: 38,
          height: h,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: pressed ? c.neutralActive : c.surface,
            borderRadius: context.rad('iconButton'),
            border: Border.all(color: c.border, width: 0.8),
          ),
          child: Text(
            text,
            style: TextStyle(
              fontFamily: AppText.mono,
              fontSize: 16,
              fontWeight: FontWeight.w500,
              color: fn == null ? c.hint : c.ink,
            ),
          ),
        ),
      ),
    );
    Widget gap() => Container(
      width: 1,
      height: 22,
      margin: const EdgeInsets.only(right: 8, left: 2, top: 11),
      color: c.divider,
    );

    List<Widget> bar(EditorTab? t) {
      final ctl = t?.controller;
      void lineOp(void Function() op) {
        if (ctl!.selection.isCollapsed)
          ctl.selectLine(ctl.selection.extentIndex);
        op();
      }

      void put(String text, {bool pair = false}) {
        ctl!.replaceSelection(text);
        if (pair) ctl.moveCursor(AxisDirection.left);
      }

      final lang = t == null ? null : langForName(t.name);
      return [
        btn(
          IconsaxPlusBroken.undo,
          ctl != null && ctl.canUndo ? ctl.undo : null,
          label: 'Undo',
        ),
        btn(
          IconsaxPlusBroken.redo,
          ctl != null && ctl.canRedo ? ctl.redo : null,
          label: 'Redo',
        ),
        gap(),
        btn(
          IconsaxPlusBroken.copy,
          ctl == null ? null : () => lineOp(ctl.copy),
          label: 'Copy',
        ),
        btn(
          IconsaxPlusBroken.scissor,
          ctl == null ? null : () => lineOp(ctl.cut),
          label: 'Cut',
        ),
        btn(IconsaxPlusBroken.clipboard_text, ctl?.paste, label: 'Paste'),
        btn(IconsaxPlusBroken.tick_square, ctl?.selectAll, label: 'Select all'),
        gap(),
        btn(
          IconsaxPlusBroken.save_2,
          t == null
              ? null
              : () async {
                  final ok = await guard(context, () => s.saveTab(t));
                  if (ok && context.mounted)
                    showToast(context, 'Saved ${t.name}');
                },
          label: 'Save',
        ),
        btn(
          IconsaxPlusBroken.search_normal_1,
          t == null ? null : () => findFlow(context),
          label: 'Find',
        ),
        btn(
          IconsaxPlusBroken.edit_2,
          t == null ? null : () => findFlow(context, replace: true),
          label: 'Replace',
        ),
        gap(),
        btn(
          IconsaxPlusBroken.hashtag,
          lang == null || lang.comment.isEmpty
              ? null
              : () => toggleComment(ctl!, lang.comment),
          label: 'Comment',
        ),
        btn(IconsaxPlusBroken.arrow_right_3, ctl?.applyIndent, label: 'Indent'),
        btn(
          IconsaxPlusBroken.arrow_left_2,
          ctl?.applyOutdent,
          label: 'Outdent',
        ),
        btn(
          IconsaxPlusBroken.document_copy,
          ctl == null ? null : () => duplicateLines(ctl),
          label: 'Duplicate line',
        ),
        btn(
          IconsaxPlusBroken.arrow_up_2,
          ctl?.moveSelectionLinesUp,
          label: 'Move up',
        ),
        btn(
          IconsaxPlusBroken.arrow_down_1,
          ctl?.moveSelectionLinesDown,
          label: 'Move down',
        ),
        btn(
          IconsaxPlusBroken.trash,
          ctl?.deleteSelectionLines,
          label: 'Delete line',
        ),
        gap(),
        btn(
          IconsaxPlusBroken.textalign_left,
          t == null ? null : () => formatFlow(context),
          label: 'Re-indent',
        ),
        btn(
          IconsaxPlusBroken.arrow_swap,
          t == null ? null : () => goToLineFlow(context),
          label: 'Go to line',
        ),
        btn(
          IconsaxPlusBroken.add_square,
          ctl == null || lang == null
              ? null
              : () => showInsertSheet(context, ctl, lang),
          label: 'Snippets',
        ),
        gap(),
        sym('{}', ctl == null ? null : () => put('{}', pair: true)),
        sym('()', ctl == null ? null : () => put('()', pair: true)),
        sym('[]', ctl == null ? null : () => put('[]', pair: true)),
        sym('<>', ctl == null ? null : () => put('<>', pair: true)),
        sym('""', ctl == null ? null : () => put('""', pair: true)),
        sym("''", ctl == null ? null : () => put("''", pair: true)),
        for (final x in [
          ';',
          ':',
          '=',
          '.',
          ',',
          '/',
          r'\',
          '|',
          '&',
          '!',
          '?',
          '#',
          r'$',
          '_',
          '-',
          '+',
          '*',
          '%',
          '~',
          '^',
          '@',
          '{',
          '}',
          '(',
          ')',
          '[',
          ']',
          '<',
          '>',
        ])
          sym(x, ctl == null ? null : () => put(x)),
      ];
    }

    return SizedBox(
      height: h,
      child: t == null
          ? ListView(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.symmetric(horizontal: context.gutter - 2),
              children: bar(null),
            )
          : AnimatedBuilder(
              animation: t.controller,
              builder: (context, _) => ListView(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.symmetric(horizontal: context.gutter - 2),
                children: bar(t),
              ),
            ),
    );
  }
}

/// Symbols and per-language snippets.
void showInsertSheet(
  BuildContext context,
  CodeLineEditingController ctl,
  Lang lang,
) {
  final c = context.c;
  final snippets = snippetsFor(lang);
  showAppSheet<void>(
    context,
    builder: (ctx) {
      void insert(String text) {
        Navigator.pop(ctx);
        ctl.replaceSelection(text);
      }

      Widget chip(String label, VoidCallback fn) => Pressable(
        scale: 0.96,
        onTap: fn,
        builder: (_, pressed) => Container(
          height: 42,
          constraints: const BoxConstraints(minWidth: 56),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: pressed ? c.chipActive : c.chip,
            borderRadius: context.rad('chip'),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: AppText.mono,
              fontSize: 15.5,
              color: c.ink,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      );

      return SheetList(
        children: [
          SheetLabel('${lang.label} snippets'),
          if (snippets.isEmpty)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                'No snippets for this language yet.',
                style: AppText.small.copyWith(color: c.muted),
              ),
            )
          else
            Align(
              alignment: Alignment.centerLeft,
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (name, body) in snippets)
                    chip(name, () => insert(body)),
                ],
              ),
            ),
          const SizedBox(height: 20),
          const SheetLabel('Symbols'),
          Align(
            alignment: Alignment.centerLeft,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final sym in [
                  '=>',
                  '->',
                  '&&',
                  '||',
                  '!=',
                  '==',
                  '<=',
                  '>=',
                  '//',
                  '/*',
                  '*/',
                  '</',
                  '/>',
                  '::',
                  '...',
                ])
                  chip(sym, () => insert(sym)),
              ],
            ),
          ),
        ],
      );
    },
  );
}

// --------------------------------------------------------------- scrollbars

/// Slim overlay scrollbar for the code editor: a thin rounded thumb that
/// appears while scrolling and fades out — like mobile editors (Acode),
/// not the long always-on desktop bar.
class _EditorScrollbar extends StatelessWidget {
  const _EditorScrollbar({
    required this.controller,
    required this.horizontal,
    required this.child,
  });
  final ScrollController? controller;
  final bool horizontal;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return RawScrollbar(
      controller: controller,
      thumbVisibility: false,
      thickness: 3,
      radius: const Radius.circular(4),
      thumbColor: c.ink.fade(0.4),
      minThumbLength: 36,
      padding: horizontal
          ? const EdgeInsets.only(bottom: 2)
          : const EdgeInsets.only(right: 2),
      scrollbarOrientation: horizontal
          ? ScrollbarOrientation.bottom
          : ScrollbarOrientation.right,
      child: child,
    );
  }
}

// --------------------------------------------------------------- media viewer

/// Image / video tab in the editor area: opened from the tree just like a
/// code file ("so I know what I am opening"), filling the editor space.
/// Images pan and zoom; videos play with simple controls. Files on remote
/// storage are pulled through the connection's service first.
class _MediaView extends StatefulWidget {
  const _MediaView({super.key, required this.tab});
  final EditorTab tab;

  @override
  State<_MediaView> createState() => _MediaViewState();
}

class _MediaViewState extends State<_MediaView> {
  VideoPlayerController? _video;
  Uint8List? _bytes;
  String? _error;
  bool _loading = true;
  bool _started = false;

  bool get _isVideo => widget.tab.viewer == 'video';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _load();
    }
  }

  Future<void> _load() async {
    final app = AppScope.read(context);
    final tab = widget.tab;
    final local = app.fs is LocalFileService;
    try {
      if (!_isVideo) {
        if (local) {
          // Image.file decodes straight from disk, no copy needed
          setState(() => _loading = false);
          return;
        }
        final bytes = await app.fs!.readBytes(tab.path);
        if (!mounted) return;
        setState(() {
          _bytes = bytes;
          _loading = false;
        });
        return;
      }
      // video: the player wants a real file. Local path? play directly.
      // Remote (FTP/SFTP): pull it into the app's cache once — written
      // asynchronously, a large video must not freeze the UI thread.
      String path = tab.path;
      if (!local) {
        final dir = Directory('${AppPaths.root}/tmp/media');
        dir.createSync(recursive: true);
        final dest = '${dir.path}/${tab.name}';
        final bytes = await app.fs!.readBytes(tab.path);
        await File(dest).writeAsBytes(bytes, flush: true);
        path = dest;
      }
      final ctl = VideoPlayerController.file(File(path));
      await ctl.initialize();
      if (!mounted) {
        await ctl.dispose();
        return;
      }
      setState(() {
        _video = ctl;
        _loading = false;
      });
      ctl.addListener(() {
        if (mounted) setState(() {});
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _video?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    if (_loading) {
      return Center(
        child: Text(
          'Loading ${widget.tab.name}…',
          style: AppText.small.copyWith(color: c.muted),
        ),
      );
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Text(
            'Could not open ${widget.tab.name}: $_error',
            textAlign: TextAlign.center,
            style: AppText.small.copyWith(color: c.danger),
          ),
        ),
      );
    }
    if (!_isVideo) {
      final local = AppScope.read(context).fs is LocalFileService;
      final image = local
          ? Image.file(
              File(widget.tab.path),
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => _broken(c),
            )
          : (_bytes == null
                ? _broken(c)
                : Image.memory(
                    _bytes!,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => _broken(c),
                  ));
      return Container(
        color: Colors.black,
        child: InteractiveViewer(maxScale: 8, child: Center(child: image)),
      );
    }
    final video = _video;
    if (video == null) return _broken(c);
    return Container(
      color: Colors.black,
      child: Column(
        children: [
          Expanded(
            child: Center(
              child: AspectRatio(
                aspectRatio: video.value.aspectRatio,
                child: VideoPlayer(video),
              ),
            ),
          ),
          Container(
            height: 52,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            color: Colors.black54,
            child: Row(
              children: [
                Pressable(
                  scale: 0.9,
                  semanticLabel: video.value.isPlaying ? 'Pause' : 'Play',
                  onTap: () => setState(() {
                    video.value.isPlaying ? video.pause() : video.play();
                  }),
                  builder: (_, _) => Icon(
                    video.value.isPlaying
                        ? IconsaxPlusBroken.pause
                        : IconsaxPlusBroken.play,
                    size: 26,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: VideoProgressIndicator(
                    video,
                    allowScrubbing: true,
                    colors: const VideoProgressColors(
                      playedColor: Color(0xFF34A853),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  _fmt(video.value.position),
                  style: AppText.caption.copyWith(
                    color: Colors.white70,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _broken(AppColors c) => Center(
    child: Text(
      'Could not display this file.',
      style: AppText.small.copyWith(color: c.muted),
    ),
  );

  static String _fmt(Duration d) =>
      '${d.inMinutes.remainder(60).toString().padLeft(2, '0')}'
      ':${d.inSeconds.remainder(60).toString().padLeft(2, '0')}';
}
