import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:material_ui/material_ui.dart';
import 'package:re_editor/re_editor.dart';

import '../config/app_config.dart';
import '../state/app_state.dart';
import '../storage/fs_entry.dart';
import '../theme/app_colors.dart';
import '../theme/app_text.dart';
import '../utils/nav.dart';
import '../utils/outline.dart';
import '../utils/paths.dart';
import '../widgets/app_button.dart';
import '../widgets/fs_icon.dart';
import '../widgets/pressable.dart';
import '../widgets/round_button.dart';
import '../widgets/sheets.dart';
import '../widgets/toast.dart';
import 'file_actions.dart';
import 'git_panel.dart';
import 'palette.dart';
import 'settings/connections_page.dart';
import 'settings/settings_home.dart';

class Sidebar extends StatelessWidget {
  const Sidebar({super.key, required this.onClose});
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = context.c;
    final m = MediaQuery.of(context);
    return Container(
      color: c.bg,
      padding: EdgeInsets.only(
        top: m.padding.top + 12,
        bottom: m.viewInsets.bottom,
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _TabsRow(onClose: onClose),
          ),
          const SizedBox(height: 14),
          Expanded(
            child: AnimatedSwitcher(
              duration: context.cfg.motion('fast'),
              child: KeyedSubtree(
                key: ValueKey(s.panel),
                child: switch (s.panel) {
                  SidebarPanel.files => _FilesPanel(onClose: onClose),
                  SidebarPanel.search => _SearchPanel(onClose: onClose),
                  SidebarPanel.outline => _OutlinePanel(onClose: onClose),
                  SidebarPanel.recent => const _RecentPanel(),
                  SidebarPanel.git => _GitPanelWrapper(onClose: onClose),
                },
              ),
            ),
          ),
          SizedBox(height: 12 + m.padding.bottom),
        ],
      ),
    );
  }
}

class _TabsRow extends StatelessWidget {
  const _TabsRow({required this.onClose});
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    Widget b(SidebarPanel p, IconData icon) => RoundButton(
      icon: icon,
      selected: s.panel == p,
      onTap: () => s.setPanel(p),
    );
    // Scrollable rail: with all panels (files, search, git, outline, recent,
    // more) the row used to cram the buttons together on narrow screens —
    // now it scrolls instead of shrinking.
    return SizedBox(
      height: 46,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(vertical: 1),
        children: [
          b(SidebarPanel.files, IconsaxPlusBroken.folder_2),
          const SizedBox(width: 6),
          b(SidebarPanel.search, IconsaxPlusBroken.search_normal_1),
          const SizedBox(width: 6),
          // v24: the two icons were swapped — Git shows the git icon
          // (code_circle) and Symbols the symbols icon (hierarchy)
          b(SidebarPanel.git, IconsaxPlusBroken.code_circle),
          const SizedBox(width: 6),
          b(SidebarPanel.recent, IconsaxPlusBroken.clock),
          const SizedBox(width: 6),
          RoundButton(
            icon: IconsaxPlusBroken.more,
            onTap: () => _showMore(context, onClose),
          ),
          // Symbols sits LAST in the rail, after the more icon
          const SizedBox(width: 6),
          b(SidebarPanel.outline, IconsaxPlusBroken.hierarchy_2),
        ],
      ),
    );
  }
}

/// Git panel keyed by project root, so switching projects reloads it.
class _GitPanelWrapper extends StatelessWidget {
  const _GitPanelWrapper({required this.onClose});
  final VoidCallback onClose;
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return GitPanel(
      key: ValueKey('git|${s.fs?.id}|${s.root}'),
      onClose: onClose,
    );
  }
}

void _showMore(BuildContext context, VoidCallback onClose) {
  showAppSheet<void>(
    context,
    builder: (ctx) {
      void run(VoidCallback fn) {
        Navigator.pop(ctx);
        fn();
      }

      return SheetList(
        children: [
          const SheetLabel('Workspace'),
          SheetItem(
            icon: IconsaxPlusBroken.command_square,
            label: 'Command palette',
            onTap: () => run(() {
              onClose();
              showCommandPalette(context);
            }),
          ),
          SheetItem(
            icon: IconsaxPlusBroken.folder_favorite,
            label: 'File manager',
            subtitle: 'All storages: copy, cut, paste, delete',
            onTap: () => run(() => openFileManager(context)),
          ),
          SheetItem(
            icon: IconsaxPlusBroken.folder_open,
            label: 'Open folder',
            onTap: () => run(() => openFolderFlow(context)),
          ),
          SheetItem(
            icon: IconsaxPlusBroken.cloud_connection,
            label: 'Connections',
            onTap: () => run(() => pushPage(context, const ConnectionsPage())),
          ),
          SheetItem(
            icon: IconsaxPlusBroken.setting_2,
            label: 'Settings',
            onTap: () => run(() => pushPage(context, const SettingsHome())),
          ),
        ],
      );
    },
  );
}

// ---------------------------------------------------------------- files panel

class _FilesPanel extends StatelessWidget {
  const _FilesPanel({required this.onClose});
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = context.c;
    if (!s.hasProject) return _NoProject(onClose: onClose);

    final rows = <Widget>[];
    void walk(String dir, int depth) {
      if (s.loadingDirs.contains(dir) && !s.isLoaded(dir)) {
        rows.add(_StatusRow(depth: depth, text: 'Loading...'));
        return;
      }
      final err = s.dirErrors[dir];
      if (err != null) {
        rows.add(_StatusRow(depth: depth, text: err));
        return;
      }
      for (final e in s.children(dir)) {
        rows.add(_TreeRow(entry: e, depth: depth, onClose: onClose));
        if (e.isDir && s.expanded.contains(e.path)) walk(e.path, depth + 1);
      }
    }

    walk(s.root!, 0);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 10, 8),
          child: Row(
            children: [
              Expanded(
                child: Pressable(
                  scale: 0.98,
                  semanticLabel: 'Collapse or expand the file tree',
                  onTap: () {
                    // the workspace name works like VS Code's explorer
                    // header: tap collapses the whole tree, tap again
                    // re-expands the root's children
                    if (s.expanded.isEmpty) {
                      s.refresh();
                      for (final e in s.children(s.root!)) {
                        if (e.isDir) s.expanded.add(e.path);
                      }
                      s.refresh();
                    } else {
                      s.collapseAll();
                    }
                  },
                  builder: (_, _) => SizedBox(
                    height: 34,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        s.projectName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.bodyMedium.copyWith(color: c.ink),
                      ),
                    ),
                  ),
                ),
              ),
              // The folder icon opens the FILE MANAGER — the same one
              // the workspace drawer's more-sheet opens: clipboard-aware,
              // paste bar included. The folder PICKER (a different screen
              // with only Cancel/Select) is not it.
              _HeaderIcon(
                IconsaxPlusBroken.folder_favorite,
                'File manager',
                () => openFileManager(context),
              ),
              _HeaderIcon(
                IconsaxPlusBroken.more,
                'Explorer menu',
                () => showExplorerMenu(context),
              ),
            ],
          ),
        ),
        Expanded(
          child: rows.isEmpty
              ? Center(
                  child: Text(
                    'This folder is empty',
                    style: AppText.small.copyWith(color: c.muted),
                  ),
                )
              : RefreshIndicator(
                  color: c.ink,
                  backgroundColor: c.surface,
                  onRefresh: () => s.refresh(),
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    children: rows,
                  ),
                ),
        ),
        Container(
          height: 1,
          margin: const EdgeInsets.fromLTRB(20, 8, 20, 4),
          color: c.divider,
        ),
        _Tools(onClose: onClose),
        const SizedBox(height: 4),
      ],
    );
  }
}

class _HeaderIcon extends StatelessWidget {
  const _HeaderIcon(this.icon, this.label, this.onTap);
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Pressable(
    scale: 0.92,
    semanticLabel: label,
    onTap: onTap,
    builder: (_, _) => Padding(
      padding: const EdgeInsets.all(8),
      child: Icon(icon, size: 23, color: context.c.ink),
    ),
  );
}

class _NoProject extends StatelessWidget {
  const _NoProject({required this.onClose});
  final VoidCallback onClose;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(IconsaxPlusBroken.folder_open, size: 48, color: c.hint),
            const SizedBox(height: 14),
            Text(
              'No folder open',
              style: AppText.bodyMedium.copyWith(color: c.ink),
            ),
            const SizedBox(height: 4),
            Text(
              'Open a folder from your phone to start coding.',
              textAlign: TextAlign.center,
              style: AppText.small.copyWith(color: c.muted),
            ),
            const SizedBox(height: 20),
            AppButton(
              label: 'Open folder',
              icon: IconsaxPlusBroken.folder_open,
              onTap: () => openFolderFlow(context),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusRow extends StatelessWidget {
  const _StatusRow({required this.depth, required this.text});
  final int depth;
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(52 + depth * 20.0, 8, 8, 8),
    child: Text(text, style: AppText.small.copyWith(color: context.c.muted)),
  );
}

class _TreeRow extends StatelessWidget {
  const _TreeRow({
    required this.entry,
    required this.depth,
    required this.onClose,
  });
  final FsEntry entry;
  final int depth;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = context.c;
    final open = s.expanded.contains(entry.path);
    final selected = !entry.isDir && s.active?.path == entry.path;
    return Pressable(
      scale: 1,
      onLongPress: () => showEntryMenu(context, entry, closeDrawer: onClose),
      onTap: () async {
        if (entry.isDir) {
          await s.toggleExpanded(entry.path);
        } else {
          final ok = await guard(context, () => s.openFile(entry.path));
          if (ok) {
            await Future<void>.delayed(const Duration(milliseconds: 120));
            onClose();
          }
        }
      },
      builder: (context, pressed) => AnimatedContainer(
        duration: context.cfg.motion('fast'),
        height: context.sz('treeRow'),
        margin: const EdgeInsets.only(bottom: 2),
        padding: EdgeInsets.only(left: 8 + depth * 20.0, right: 4),
        decoration: BoxDecoration(
          color: selected
              ? c.neutral
              : (pressed ? c.neutral.fade(0.7) : Colors.transparent),
          borderRadius: context.rad('row'),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 24,
              child: entry.isDir
                  ? AnimatedRotation(
                      turns: open ? 0.25 : 0,
                      duration: context.cfg.motion('base'),
                      curve: Curves.easeOutCubic,
                      child: Icon(
                        IconsaxPlusBroken.arrow_right_3,
                        size: 18,
                        color: c.ink,
                      ),
                    )
                  : null,
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 26,
              child: Center(
                child: FsIcon(
                  isDir: entry.isDir,
                  ext: extOf(entry.name),
                  name: entry.name,
                  symlink: entry.isSymlink,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                entry.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.fileName.copyWith(
                  // cut entries stay dimmed until they are pasted
                  color: entry.isHidden || s.isCut(entry.path)
                      ? c.muted
                      : c.ink,
                ),
              ),
            ),
            if (selected || (s.clip?.paths.contains(entry.path) ?? false))
              Pressable(
                scale: 0.9,
                onTap: () =>
                    showEntryMenu(context, entry, closeDrawer: onClose),
                builder: (_, _) => Padding(
                  padding: const EdgeInsets.all(10),
                  child: RotatedBox(
                    quarterTurns: 1,
                    child: Icon(IconsaxPlusBroken.more, size: 20, color: c.ink),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Tools extends StatelessWidget {
  const _Tools({required this.onClose});
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = context.c;

    Widget item(IconData icon, String label, VoidCallback onTap) => Pressable(
      scale: 1,
      onTap: onTap,
      builder: (_, pressed) => AnimatedContainer(
        duration: context.cfg.motion('fast'),
        height: context.sz('toolRow'),
        margin: const EdgeInsets.symmetric(horizontal: 12),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: pressed ? c.neutral : Colors.transparent,
          borderRadius: context.rad('row'),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 28,
              child: Center(child: Icon(icon, size: 24, color: c.ink)),
            ),
            const SizedBox(width: 16),
            Text(
              label,
              style: AppText.fileName.copyWith(color: c.ink, fontSize: 18),
            ),
          ],
        ),
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Pressable(
          scale: 1,
          onTap: s.toggleTools,
          builder: (_, _) => Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Tools',
                    style: AppText.bodyMedium.copyWith(color: c.ink),
                  ),
                ),
                AnimatedRotation(
                  turns: s.toolsOpen ? 0 : 0.5,
                  duration: context.cfg.motion('base'),
                  child: Icon(
                    IconsaxPlusBroken.arrow_down_1,
                    size: 22,
                    color: c.ink,
                  ),
                ),
              ],
            ),
          ),
        ),
        AnimatedSize(
          duration: context.cfg.motion('base'),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: s.toolsOpen
              ? Column(
                  children: [
                    item(IconsaxPlusBroken.command_square, 'Terminal', () {
                      onClose();
                      openTerminalFlow(context);
                    }),
                    item(
                      IconsaxPlusBroken.cloud_connection,
                      'Connections',
                      () => pushPage(context, const ConnectionsPage()),
                    ),
                    item(IconsaxPlusBroken.setting_2, 'Settings', () {
                      onClose();
                      pushPage(context, const SettingsHome());
                    }),
                  ],
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}

// --------------------------------------------------------------- search panel

class _SearchPanel extends StatefulWidget {
  const _SearchPanel({required this.onClose});
  final VoidCallback onClose;
  @override
  State<_SearchPanel> createState() => _SearchPanelState();
}

class _SearchPanelState extends State<_SearchPanel> {
  final _ctl = TextEditingController();
  bool _case = false, _regex = false;

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  void _run() =>
      AppScope.read(context)
          .searchProject(_ctl.text, caseSensitive: _case, regex: _regex);

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = AppScope.of(context);
    Widget toggle(String t, bool on, VoidCallback f) => Pressable(
      scale: 0.92,
      onTap: f,
      builder: (_, _) => Container(
        width: 34,
        height: 30,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: on ? c.btnBg : Colors.transparent,
          borderRadius: context.rad('smallElement'),
        ),
        child: Text(
          t,
          style: AppText.label.copyWith(
            color: on ? c.btnFg : c.muted,
            fontSize: 14,
          ),
        ),
      ),
    );
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Container(
            height: context.sz('buttonSmall'),
            padding: const EdgeInsets.only(left: 16, right: 8),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: context.rad('input'),
              border: Border.all(color: c.border, width: 0.6),
            ),
            child: Row(
              children: [
                Icon(
                  IconsaxPlusBroken.search_normal_1,
                  size: 20,
                  color: c.muted,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _ctl,
                    cursorColor: c.ink,
                    style: AppText.input.copyWith(color: c.ink),
                    textInputAction: TextInputAction.search,
                    onChanged: (_) => _run(),
                    decoration: InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      hintText: 'Search in project',
                      hintStyle: AppText.input.copyWith(color: c.hint),
                    ),
                  ),
                ),
                toggle('Aa', _case, () {
                  setState(() => _case = !_case);
                  _run();
                }),
                toggle('.*', _regex, () {
                  setState(() => _regex = !_regex);
                  _run();
                }),
              ],
            ),
          ),
        ),
        if (s.searching)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Searching...',
                style: AppText.caption.copyWith(color: c.muted),
              ),
            ),
          )
        else if (s.hits.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '${s.hits.length}${s.hits.length >= 300 ? '+' : ''} results',
                style: AppText.caption.copyWith(color: c.muted),
              ),
            ),
          ),
        const SizedBox(height: 8),
        Expanded(
          child: s.hits.isEmpty
              ? Center(
                  child: Text(
                    _ctl.text.isEmpty
                        ? 'Type to search every file'
                        : (s.searching ? '' : 'No matches'),
                    style: AppText.small.copyWith(color: c.muted),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  itemCount: s.hits.length,
                  itemBuilder: (_, i) {
                    final h = s.hits[i];
                    return Pressable(
                      scale: 1,
                      onTap: () async {
                        final ok = await guard(
                          context,
                          () => s.openFile(h.path, line: h.line, col: h.col),
                        );
                        if (ok) widget.onClose();
                      },
                      builder: (_, pressed) => AnimatedContainer(
                        duration: context.cfg.motion('fast'),
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                        decoration: BoxDecoration(
                          color: pressed ? c.neutralActive : c.neutral,
                          borderRadius: context.rad('smallCard'),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${baseName(h.path)}:${h.line + 1}',
                              style: AppText.caption.copyWith(color: c.muted),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              h.preview,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppText.monoSmall.copyWith(color: c.ink),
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

// -------------------------------------------------------------- outline panel

class _OutlinePanel extends StatelessWidget {
  const _OutlinePanel({required this.onClose});
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = context.c;
    final tab = s.active;
    if (tab == null) {
      return Center(
        child: Text(
          'Open a file to see its outline',
          style: AppText.small.copyWith(color: c.muted),
        ),
      );
    }
    final items = outlineOf(tab.controller.text, tab.ext);
    if (items.isEmpty) {
      return Center(
        child: Text(
          'No symbols found',
          style: AppText.small.copyWith(color: c.muted),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      itemCount: items.length,
      itemBuilder: (_, i) {
        final it = items[i];
        return Pressable(
          scale: 1,
          onTap: () {
            tab.controller.selection = CodeLineSelection.collapsed(
              index: it.line,
              offset: 0,
            );
            tab.controller.makeCursorCenterIfInvisible();
            onClose();
          },
          builder: (_, pressed) => AnimatedContainer(
            duration: context.cfg.motion('fast'),
            height: 42,
            padding: EdgeInsets.only(left: 12 + it.depth * 16.0, right: 8),
            decoration: BoxDecoration(
              color: pressed ? c.neutral : Colors.transparent,
              borderRadius: context.rad('row'),
            ),
            child: Row(
              children: [
                Container(
                  width: 26,
                  height: 22,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: c.chip,
                    borderRadius: context.rad('smallElement'),
                  ),
                  child: Text(
                    it.kind == 'fn'
                        ? 'f'
                        : it.kind.substring(0, 1).toUpperCase(),
                    style: AppText.caption.copyWith(color: c.muted),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    it.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.fileName.copyWith(color: c.ink),
                  ),
                ),
                Text(
                  '${it.line + 1}',
                  style: AppText.caption.copyWith(color: c.hint),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// --------------------------------------------------------------- recent panel

class _RecentPanel extends StatelessWidget {
  const _RecentPanel();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = context.c;
    if (s.recents.isEmpty) {
      return Center(
        child: Text(
          'No recent folders yet',
          style: AppText.small.copyWith(color: c.muted),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 0, 8),
          child: Text(
            'RECENT FOLDERS',
            style: AppText.upperLabel.copyWith(color: c.muted),
          ),
        ),
        for (final r in s.recents)
          Pressable(
            scale: 1,
            onLongPress: () => s.removeRecent(r),
            onTap: () async {
              final svc = s.serviceForId(r.sourceId);
              if (svc == null) {
                showToast(context, 'This place is not available.');
                return;
              }
              if (context.mounted)
                await guard(context, () => s.openProject(svc, r.path));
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
                  const FsIcon(isDir: true),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          r.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.fileName.copyWith(color: c.ink),
                        ),
                        Text(
                          r.path,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.caption.copyWith(color: c.muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 12, 0, 0),
          child: Text(
            'Long-press to remove from the list.',
            style: AppText.caption.copyWith(color: c.hint),
          ),
        ),
      ],
    );
  }
}
