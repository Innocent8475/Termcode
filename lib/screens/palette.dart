import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:material_ui/material_ui.dart';
import 'package:re_editor/re_editor.dart';

import '../config/app_config.dart';
import '../git/repo.dart';
import '../state/app_state.dart';
import '../storage/local_file_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_text.dart';
import '../utils/editor_ops.dart';
import '../utils/format_dart.dart';
import '../utils/language.dart';
import '../utils/nav.dart';
import '../utils/paths.dart';
import '../widgets/fs_icon.dart';
import '../widgets/pressable.dart';
import '../widgets/sheets.dart';
import '../widgets/toast.dart';
import 'file_actions.dart';
import 'find_panel.dart';
import 'git_panel.dart';
import 'preview_screen.dart';
import 'settings/connections_page.dart';
import 'settings/settings_home.dart';
import 'settings/themes_page.dart';

class _Cmd {
  const _Cmd(this.icon, this.label, this.run, {this.hint = ''});
  final IconData icon;
  final String label;
  final String hint;
  final VoidCallback run;
}

Future<void> goToLineFlow(BuildContext context) async {
  final tab = AppScope.read(context).active;
  if (tab == null) return;
  final v = await promptDialog(
    context,
    title: 'Go to line',
    confirmLabel: 'Go',
    hint: '1 - ${tab.controller.lineCount}',
    keyboard: TextInputType.number,
  );
  final n = int.tryParse(v ?? '');
  if (n == null) return;
  final line = (n - 1).clamp(0, tab.controller.lineCount - 1).toInt();
  tab.controller.selection = CodeLineSelection.collapsed(
    index: line,
    offset: 0,
  );
  tab.controller.makeCursorCenterIfInvisible();
}

/// Find & replace: opens the popup dialog over the editor. The matches are
/// highlighted behind it (re_editor's CodeFindController); closing the popup
/// clears them again. The find field is prefilled with the selection, like
/// a desktop editor.
Future<void> findFlow(BuildContext context, {bool replace = false}) async {
  final tab = AppScope.read(context).active;
  final f = tab?.find;
  if (f == null) return;
  final sel = tab!.controller.selectedText;
  if (sel.length <= 200 && sel.trim().isNotEmpty) {
    f.findInputController.text = sel;
    f.findInputController.selection = TextSelection.collapsed(
      offset: sel.length,
    );
  }
  replace ? f.replaceMode() : f.findMode();
  await showAppDialog<void>(
    context,
    builder: (_) => FindReplaceDialog(find: f),
  );
  f.close();
}

void formatFlow(BuildContext context) {
  final tab = AppScope.read(context).active;
  if (tab == null) return;
  if (tab.ext != 'dart') {
    showToast(context, 'Basic re-indent supports Dart files only');
    return;
  }
  final c = tab.controller;
  final line = c.selection.extentIndex;
  final out = reindent(
    c.text,
    tab: AppScope.read(context).settings.i('tabSize'),
  );
  if (out == c.text) {
    showToast(context, 'Already formatted');
    return;
  }
  c.selectAll();
  c.replaceSelection(out);
  c.selection = CodeLineSelection.collapsed(
    index: line.clamp(0, c.lineCount - 1).toInt(),
    offset: 0,
  );
  showToast(context, 'Re-indented');
}

List<_Cmd> _commands(BuildContext context, AppState s) {
  final tab = s.active;
  final dir = tab != null ? dirName(tab.path) : s.root;
  return [
    _Cmd(
      IconsaxPlusBroken.search_status,
      'Quick open file',
      () => showQuickOpen(context),
      hint: 'go to file',
    ),
    if (tab != null) ...[
      _Cmd(
        IconsaxPlusBroken.search_normal_1,
        'Find in file',
        () => findFlow(context),
      ),
      _Cmd(
        IconsaxPlusBroken.edit_2,
        'Replace in file',
        () => findFlow(context, replace: true),
      ),
      _Cmd(
        IconsaxPlusBroken.arrow_right_3,
        'Go to line',
        () => goToLineFlow(context),
      ),
      _Cmd(IconsaxPlusBroken.hashtag, 'Toggle line comment', () {
        final p = langForExt(tab.ext).comment;
        if (!toggleComment(tab.controller, p))
          showToast(context, 'No line comments for this language');
      }),
      _Cmd(
        IconsaxPlusBroken.document_copy,
        'Duplicate line',
        () => duplicateLines(tab.controller),
      ),
      _Cmd(
        IconsaxPlusBroken.text_italic,
        'Uppercase selection',
        () => changeCase(tab.controller, CaseMode.upper),
      ),
      _Cmd(
        IconsaxPlusBroken.text,
        'Lowercase selection',
        () => changeCase(tab.controller, CaseMode.lower),
      ),
      _Cmd(
        IconsaxPlusBroken.textalign_center,
        'Title case selection',
        () => changeCase(tab.controller, CaseMode.title),
      ),
      _Cmd(
        IconsaxPlusBroken.sort,
        'Sort lines A→Z',
        () => sortLines(tab.controller),
      ),
      _Cmd(
        IconsaxPlusBroken.textalign_left,
        'Re-indent document',
        () => formatFlow(context),
        hint: 'Dart',
      ),
      _Cmd(
        IconsaxPlusBroken.eraser,
        'Trim trailing whitespace',
        () => trimTrailingWhitespace(tab.controller),
      ),
      _Cmd(
        IconsaxPlusBroken.save_2,
        'Save',
        () => guard(context, () => s.saveTab(tab)),
      ),
      _Cmd(
        IconsaxPlusBroken.save_add,
        'Save all',
        () => guard(context, s.saveAll),
      ),
      _Cmd(
        IconsaxPlusBroken.close_circle,
        'Close tab',
        () => closeTabFlow(context, s.activeIndex),
      ),
      if (AppState.canPreview(tab.path))
        _Cmd(
          IconsaxPlusBroken.play,
          'Run / preview',
          () => openPreview(context, tab.path),
          hint: 'HTML, Markdown, SVG',
        ),
      _Cmd(IconsaxPlusBroken.close_square, 'Close all tabs', s.closeAllTabs),
    ],
    _Cmd(
      IconsaxPlusBroken.element,
      'Terminal',
      () => openTerminalFlow(context),
      hint: 'show the terminal tab',
    ),
    _Cmd(
      IconsaxPlusBroken.add,
      'New terminal session',
      () => openTerminalFlow(context, newSession: true),
      hint: 'another Ubuntu bash tab',
    ),
    _Cmd(
      IconsaxPlusBroken.code_circle,
      'Git panel',
      () => openGitPanel(context),
    ),
    if (s.root != null && s.fs is LocalFileService) ...[
      if (!Repo.isRepo(s.root!))
        _Cmd(
          IconsaxPlusBroken.add_circle,
          'Git: initialize repository here',
          () => gitInitFlow(context),
        ),
      _Cmd(
        IconsaxPlusBroken.document_download,
        'Git: clone repository…',
        () => gitCloneFlow(context),
      ),
    ],
    _Cmd(
      IconsaxPlusBroken.textalign_justifyleft,
      s.settings.b('wordWrap') ? 'Turn word wrap off' : 'Turn word wrap on',
      () => s.setSetting('wordWrap', !s.settings.b('wordWrap')),
    ),
    _Cmd(
      IconsaxPlusBroken.sort,
      s.settings.b('lineNumbers') ? 'Hide line numbers' : 'Show line numbers',
      () => s.setSetting('lineNumbers', !s.settings.b('lineNumbers')),
    ),
    if (dir != null) ...[
      _Cmd(IconsaxPlusBroken.add, 'New file', () => newFileFlow(context, dir)),
      _Cmd(
        IconsaxPlusBroken.folder_add,
        'New folder',
        () => newFolderFlow(context, dir),
      ),
      _Cmd(
        IconsaxPlusBroken.import_1,
        'Import files',
        () => importFlow(context, dir),
      ),
      _Cmd(IconsaxPlusBroken.refresh, 'Refresh explorer', () => s.refresh()),
    ],
    _Cmd(
      IconsaxPlusBroken.folder_open,
      'Open folder',
      () => openFolderFlow(context),
    ),
    _Cmd(
      IconsaxPlusBroken.folder_favorite,
      'File manager',
      () => openFileManager(context),
      hint: 'All storages: copy, cut, paste',
    ),
    _Cmd(
      IconsaxPlusBroken.brush_2,
      'Change theme',
      () => pushPage(context, const ThemesPage()),
    ),
    _Cmd(
      IconsaxPlusBroken.cloud_connection,
      'Connections',
      () => pushPage(context, const ConnectionsPage()),
    ),
    _Cmd(
      IconsaxPlusBroken.setting_2,
      'Settings',
      () => pushPage(context, const SettingsHome()),
    ),
  ];
}

Future<void> showCommandPalette(BuildContext context) {
  final s = AppScope.read(context);
  final cmds = _commands(context, s);
  return showAppSheet<void>(
    context,
    full: true,
    builder: (ctx) => _Palette(commands: cmds),
  );
}

class _Palette extends StatefulWidget {
  const _Palette({required this.commands});
  final List<_Cmd> commands;
  @override
  State<_Palette> createState() => _PaletteState();
}

class _PaletteState extends State<_Palette> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final list = widget.commands
        .where((e) => e.label.toLowerCase().contains(_q.toLowerCase()))
        .toList();
    return Column(
      children: [
        _SearchField(
          hint: 'Type a command',
          onChanged: (v) => setState(() => _q = v),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: list.isEmpty
              ? Center(
                  child: Text(
                    'No commands',
                    style: AppText.small.copyWith(color: c.muted),
                  ),
                )
              : ListView.builder(
                  itemCount: list.length,
                  itemBuilder: (_, i) => SheetItem(
                    icon: list[i].icon,
                    label: list[i].label,
                    subtitle: list[i].hint.isEmpty ? null : list[i].hint,
                    onTap: () {
                      Navigator.pop(context);
                      list[i].run();
                    },
                  ),
                ),
        ),
      ],
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({required this.hint, required this.onChanged});
  final String hint;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      height: context.sz('buttonSmall'),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: c.neutral,
        borderRadius: context.rad('input'),
      ),
      child: Row(
        children: [
          Icon(IconsaxPlusBroken.search_normal_1, size: 20, color: c.muted),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              autofocus: true,
              cursorColor: c.ink,
              style: AppText.input.copyWith(color: c.ink),
              onChanged: onChanged,
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                hintText: hint,
                hintStyle: AppText.input.copyWith(color: c.hint),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ quick open

Future<void> showQuickOpen(BuildContext context) {
  final s = AppScope.read(context);
  if (!s.hasProject) {
    showToast(context, 'Open a folder first');
    return Future.value();
  }
  return showAppSheet<void>(
    context,
    full: true,
    builder: (ctx) => _QuickOpen(parent: context),
  );
}

class _QuickOpen extends StatefulWidget {
  const _QuickOpen({required this.parent});
  final BuildContext parent;
  @override
  State<_QuickOpen> createState() => _QuickOpenState();
}

class _QuickOpenState extends State<_QuickOpen> {
  List<String> _all = const [];
  bool _loading = true;
  String _q = '';

  @override
  void initState() {
    super.initState();
    AppScope.read(widget.parent).allFiles().then((l) {
      if (mounted) {
        setState(() {
          _all = l;
          _loading = false;
        });
      }
    });
  }

  bool _match(String rel, String q) {
    var i = 0;
    final s = rel.toLowerCase();
    for (final ch in q.toLowerCase().split('')) {
      i = s.indexOf(ch, i);
      if (i == -1) return false;
      i++;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final app = AppScope.read(widget.parent);
    final root = app.root ?? '';
    final list =
        (_q.isEmpty
                ? _all.take(60)
                : _all.where((p) => _match(relativeTo(p, root), _q)).take(60))
            .toList();
    return Column(
      children: [
        _SearchField(
          hint: 'Search files by name',
          onChanged: (v) => setState(() => _q = v),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: _loading
              ? Center(
                  child: SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      color: c.ink,
                    ),
                  ),
                )
              : list.isEmpty
              ? Center(
                  child: Text(
                    'No files',
                    style: AppText.small.copyWith(color: c.muted),
                  ),
                )
              : ListView.builder(
                  itemCount: list.length,
                  itemBuilder: (_, i) {
                    final p = list[i];
                    return Pressable(
                      scale: 1,
                      onTap: () async {
                        Navigator.pop(context);
                        await guard(widget.parent, () => app.openFile(p));
                      },
                      builder: (_, pressed) => AnimatedContainer(
                        duration: context.cfg.motion('fast'),
                        height: 56,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: pressed ? c.neutral : Colors.transparent,
                          borderRadius: context.rad('row'),
                        ),
                        child: Row(
                          children: [
                            FsIcon(isDir: false, ext: extOf(baseName(p)), name: baseName(p)),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    baseName(p),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppText.fileName.copyWith(
                                      color: c.ink,
                                    ),
                                  ),
                                  Text(
                                    relativeTo(dirName(p), root),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppText.caption.copyWith(
                                      color: c.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
