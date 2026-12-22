import 'package:flutter/services.dart';
import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:material_ui/material_ui.dart';

import '../state/app_state.dart';
import '../storage/fs_entry.dart';
import '../theme/app_colors.dart';
import '../theme/app_text.dart';
import '../utils/nav.dart';
import '../utils/paths.dart';
import '../widgets/app_button.dart';
import '../widgets/app_switch.dart';
import '../widgets/sheets.dart';
import '../widgets/toast.dart';
import '../terminal/ubuntu_service.dart';
import 'storage_browser.dart';

Future<void> openFolderFlow(BuildContext context) async {
  final app = AppScope.read(context);
  final r = await pushPage<PickResult>(
    context,
    const StorageBrowserScreen(mode: BrowseMode.folder),
  );
  if (r == null || r.paths.isEmpty || !context.mounted) return;
  await guard(context, () => app.openProject(r.service, r.paths.first));
}

/// The full file manager: browse and manage files on every storage (internal,
/// FTP/SFTP, the Ubuntu container) — copy, cut and paste between them in any
/// direction, rename, delete, new file / folder, symlink indicators.
Future<void> openFileManager(BuildContext context) =>
    pushPage(context, const StorageBrowserScreen(mode: BrowseMode.manager));

Future<void> newFileFlow(BuildContext context, String dir) async {
  final app = AppScope.read(context);
  final name = await promptDialog(
    context,
    title: 'New file',
    confirmLabel: 'Create',
    hint: 'name.dart',
  );
  if (name == null || !context.mounted) return;
  await guard(context, () async {
    final path = await app.createFile(dir, name);
    await app.openFile(path);
  });
}

Future<void> newFolderFlow(BuildContext context, String dir) async {
  final app = AppScope.read(context);
  final name = await promptDialog(
    context,
    title: 'New folder',
    confirmLabel: 'Create',
    hint: 'folder name',
  );
  if (name == null || !context.mounted) return;
  await guard(context, () => app.createFolder(dir, name));
}

Future<void> importFlow(BuildContext context, String dir) async {
  final app = AppScope.read(context);
  final r = await pushPage<PickResult>(
    context,
    const StorageBrowserScreen(mode: BrowseMode.files),
  );
  if (r == null || r.paths.isEmpty || !context.mounted) return;
  var n = 0;
  final ok = await guard(
    context,
    () async => n = await app.importPaths(r.service, r.paths, dir),
  );
  if (ok && context.mounted)
    showToast(context, 'Imported $n file${n == 1 ? '' : 's'}');
}

Future<void> pasteFlow(BuildContext context, String dir) async {
  final app = AppScope.read(context);
  var n = 0;
  // pruneClipboard inside paste() already drops sources deleted since the
  // copy/cut, so one stale path can not abort the whole paste.
  final ok = await guard(context, () async => n = await app.paste(dir));
  if (ok && context.mounted)
    showToast(context, 'Pasted $n item${n == 1 ? '' : 's'}');
}

Future<void> deleteFlow(BuildContext context, FsEntry e) async {
  final app = AppScope.read(context);
  if (app.settings.b('confirmDelete')) {
    final ok = await confirmDialog(
      context,
      title: 'Delete ${e.name}?',
      message: e.isDir
          ? 'The folder and everything in it will be removed.'
          : 'This file will be removed.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
  }
  await guard(context, () => app.deletePath(e.path));
}

Future<void> renameFlow(BuildContext context, FsEntry e) async {
  final app = AppScope.read(context);
  final n = await promptDialog(
    context,
    title: 'Rename',
    confirmLabel: 'Rename',
    initial: e.name,
  );
  if (n == null || n == e.name || !context.mounted) return;
  await guard(context, () => app.rename(e.path, n));
}

void showDetails(BuildContext context, FsEntry e) {
  final app = AppScope.read(context);
  showAppSheet<void>(
    context,
    builder: (ctx) {
      return SheetList(
        children: [
          SheetLabel(e.name),
          DetailRow(
            'Type',
            e.isDir
                ? 'Folder'
                : (extOf(e.name).isEmpty ? 'File' : '.${extOf(e.name)} file'),
          ),
          if (!e.isDir) DetailRow('Size', humanSize(e.size)),
          if (e.modified != null)
            DetailRow('Modified', e.modified!.toString().split('.').first),
          DetailRow('Location', dirName(e.path)),
          DetailRow('Storage', app.fs?.label ?? '-'),
        ],
      );
    },
  );
}

/// Long-press / "more" menu of a tree row. [closeDrawer] (the sidebar's
/// onClose) runs when an action takes over the whole screen — the terminal.
Future<void> showEntryMenu(
  BuildContext context,
  FsEntry e, {
  VoidCallback? closeDrawer,
}) {
  final app = AppScope.read(context);
  return showAppSheet<void>(
    context,
    builder: (ctx) {
      void run(VoidCallback fn) {
        Navigator.pop(ctx);
        fn();
      }

      final clip = app.clip;
      return SheetList(
        children: [
          SheetLabel(e.name),
          if (e.isDir) ...[
            SheetItem(
              icon: IconsaxPlusBroken.add,
              label: 'New file',
              onTap: () => run(() => newFileFlow(context, e.path)),
            ),
            SheetItem(
              icon: IconsaxPlusBroken.folder_add,
              label: 'New folder',
              onTap: () => run(() => newFolderFlow(context, e.path)),
            ),
            SheetItem(
              icon: IconsaxPlusBroken.import_1,
              label: 'Import files here',
              onTap: () => run(() => importFlow(context, e.path)),
            ),
            SheetItem(
              icon: IconsaxPlusBroken.clipboard_tick,
              label: 'Paste',
              subtitle: clip == null
                  ? null
                  : '${clip.paths.length} item${clip.paths.length == 1 ? '' : 's'} (${clip.cut ? 'cut' : 'copied'})',
              disabled: clip == null,
              onTap: () => run(() => pasteFlow(context, e.path)),
            ),
            if (app.realStorage)
              SheetItem(
                icon: IconsaxPlusBroken.command_square,
                label: 'Open in Terminal',
                subtitle: 'Ubuntu shell in this folder, storage at ~/storage',
                onTap: () => run(() {
                // the terminal takes the editor area: the sidebar closes
                // first, not left open behind it
                closeDrawer?.call();
                openTerminalFlow(context, cwd: e.path);
              }),
              ),
            SheetItem(
              icon: IconsaxPlusBroken.folder_open,
              label: 'Open as project',
              onTap: () => run(
                () => guard(context, () => app.openProject(app.fs!, e.path)),
              ),
            ),
          ],
          SheetItem(
            icon: IconsaxPlusBroken.scissor,
            label: 'Cut',
            onTap: () => run(() {
              app.copyToClipboard([e.path], cut: true);
              showToast(context, 'Cut ${e.name}');
            }),
          ),
          SheetItem(
            icon: IconsaxPlusBroken.copy,
            label: 'Copy',
            onTap: () => run(() {
              app.copyToClipboard([e.path], cut: false);
              showToast(context, 'Copied ${e.name}');
            }),
          ),
          SheetItem(
            icon: IconsaxPlusBroken.document_copy,
            label: 'Duplicate',
            onTap: () => run(() => guard(context, () => app.duplicate(e.path))),
          ),
          SheetItem(
            icon: IconsaxPlusBroken.edit_2,
            label: 'Rename',
            onTap: () => run(() => renameFlow(context, e)),
          ),
          SheetItem(
            icon: IconsaxPlusBroken.link_2,
            label: 'Copy path',
            onTap: () => run(() {
              Clipboard.setData(ClipboardData(text: e.path));
              showToast(context, 'Path copied');
            }),
          ),
          SheetItem(
            icon: IconsaxPlusBroken.hashtag,
            label: 'Copy relative path',
            onTap: () => run(() {
              Clipboard.setData(
                ClipboardData(text: relativeTo(e.path, app.root ?? '')),
              );
              showToast(context, 'Path copied');
            }),
          ),
          SheetItem(
            icon: IconsaxPlusBroken.info_circle,
            label: 'Details',
            onTap: () => run(() => showDetails(context, e)),
          ),
          SheetItem(
            icon: IconsaxPlusBroken.trash,
            label: 'Delete',
            danger: true,
            onTap: () => run(() => deleteFlow(context, e)),
          ),
        ],
      );
    },
  );
}

/// Menu behind the "more" button of the project header.
Future<void> showExplorerMenu(BuildContext context) {
  final app = AppScope.read(context);
  final root = app.root;
  return showAppSheet<void>(
    context,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setSheet) {
          void run(VoidCallback fn) {
            Navigator.pop(ctx);
            fn();
          }

          const sorts = [
            ('name', 'Name'),
            ('modified', 'Modified'),
            ('size', 'Size'),
            ('type', 'Type'),
          ];
          return SheetList(
            children: [
              const SheetLabel('Explorer'),
              if (root != null) ...[
                SheetItem(
                  icon: IconsaxPlusBroken.add,
                  label: 'New file',
                  onTap: () => run(() => newFileFlow(context, root)),
                ),
                SheetItem(
                  icon: IconsaxPlusBroken.folder_add,
                  label: 'New folder',
                  onTap: () => run(() => newFolderFlow(context, root)),
                ),
                SheetItem(
                  icon: IconsaxPlusBroken.import_1,
                  label: 'Import files',
                  onTap: () => run(() => importFlow(context, root)),
                ),
                SheetItem(
                  icon: IconsaxPlusBroken.clipboard_tick,
                  label: 'Paste into project',
                  disabled: app.clip == null,
                  onTap: () => run(() => pasteFlow(context, root)),
                ),
                SheetItem(
                  icon: IconsaxPlusBroken.folder_favorite,
                  label: 'File manager',
                  subtitle: 'Every storage: copy, cut, paste, rename, delete',
                  onTap: () => run(() => openFileManager(context)),
                ),
                if (app.realStorage)
                  SheetItem(
                    icon: IconsaxPlusBroken.command_square,
                    label: 'Open in Terminal',
                    subtitle: 'Ubuntu shell in the project folder',
                    onTap: () =>
                        run(() => openTerminalFlow(context, cwd: root)),
                  ),
                SheetItem(
                  icon: IconsaxPlusBroken.refresh,
                  label: 'Refresh',
                  onTap: () => run(() => app.refresh()),
                ),
                SheetItem(
                  icon: IconsaxPlusBroken.arrow_up_2,
                  label: 'Collapse all',
                  onTap: () => run(app.collapseAll),
                ),
              ],
              SheetItem(
                icon: IconsaxPlusBroken.eye,
                label: 'Show hidden files',
                onTap: () {
                  app.setSetting('showHidden', !app.settings.b('showHidden'));
                  setSheet(() {});
                },
                trailing: AppSwitch(
                  value: app.settings.b('showHidden'),
                  onChanged: (v) {
                    app.setSetting('showHidden', v);
                    setSheet(() {});
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final (k, label) in sorts)
                      ChoiceChipButton(
                        label: label,
                        selected: app.settings.s('sortBy') == k,
                        onTap: () {
                          app.setSetting('sortBy', k);
                          setSheet(() {});
                        },
                      ),
                  ],
                ),
              ),
              if (root != null)
                SheetItem(
                  icon: IconsaxPlusBroken.close_circle,
                  label: 'Close folder',
                  danger: true,
                  onTap: () => run(app.closeProject),
                ),
            ],
          );
        },
      );
    },
  );
}

/// Close a tab; asks first when it has unsaved changes.
Future<void> closeTabFlow(BuildContext context, int index) async {
  final app = AppScope.read(context);
  if (index < 0 || index >= app.tabs.length) return;
  final tab = app.tabs[index];
  if (!tab.dirty || !app.settings.b('confirmClose')) {
    app.closeTab(index);
    return;
  }
  final r = await showAppDialog<String>(
    context,
    builder: (ctx) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Text(
            'Save ${tab.name}?',
            style: AppText.pageTitle.copyWith(color: ctx.c.ink),
          ),
        ),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: Text(
            'This file has changes that are not saved.',
            style: AppText.small.copyWith(color: ctx.c.muted),
          ),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: DialogButton(
                label: 'Cancel',
                onTap: () => Navigator.pop(ctx, 'cancel'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: DialogButton(
                label: 'Discard',
                onTap: () => Navigator.pop(ctx, 'discard'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: DialogButton(
                label: 'Save',
                primary: true,
                onTap: () => Navigator.pop(ctx, 'save'),
              ),
            ),
          ],
        ),
      ],
    ),
  );
  if (!context.mounted || r == null || r == 'cancel') return;
  if (r == 'save') {
    final ok = await guard(context, () => app.saveTab(tab));
    if (!ok) return;
  }
  final i = app.tabs.indexOf(tab);
  if (i >= 0) app.closeTab(i);
}

/// Opens the terminal like a tab: shows the terminal view, and only starts
/// the first session when none exists (the pill's × closes it, long-press
/// offers session actions). A NEW session — explicitly requested, or a
/// shell in a specific folder ("Open in Terminal") — comes from
/// [newSession] / [cwd].
Future<void> openTerminalFlow(
  BuildContext context, {
  String? cwd,
  bool newSession = false,
}) async {
  final app = AppScope.read(context);
  final u = app.ubuntu;
  if (!app.realStorage) {
    showToast(context, 'The terminal runs on the Android build.');
    return;
  }
  if (u.ready) {
    if (cwd != null) {
      await app.openTerminalIn(cwd); // a shell in THIS folder
    } else if (newSession) {
      await app.newTerminal();
      app.toggleTerminal(true);
    } else {
      app.toggleTerminal(true); // creates only the very first session
    }
    return;
  }
  if (u.state == UbuntuState.installing) {
    app.toggleTerminal(true); // the terminal shows the progress
    return;
  }
  if (!u.toolsPresent) {
    showToast(context, 'proot is missing from this build. Rebuild the APK.');
    return;
  }
  final ok = await confirmDialog(
    context,
    title: 'Set up Ubuntu?',
    message:
        'The terminal runs Ubuntu 24.04 on your phone. About 30 MB will be '
        'downloaded, checked and unpacked now. This happens once; the terminal '
        'opens as soon as it is done.',
    confirmLabel: 'Download',
  );
  if (!ok || !context.mounted) return;
  app.toggleTerminal(true);
  await u.install();
}

/// The ONE exit path of the app: the Android back button at the root
/// and every "Exit TermCode" menu item land here. With the confirm
/// setting on, the dialog asks first (the shell sessions and unsaved
/// buffers die with the process); off means an immediate exit.
Future<void> maybeExitTermCode(BuildContext context) async {
  final app = AppScope.read(context);
  if (!app.settings.b('confirmExit')) {
    SystemNavigator.pop();
    return;
  }
  final ok = await confirmDialog(
    context,
    title: 'Exit TermCode?',
    message: app.terms.any((x) => x.alive)
        ? 'Terminal sessions stop running. Unsaved files stay '
            'stashed and come back on the next start.'
        : 'Unsaved files stay stashed and come back on the next start.',
    confirmLabel: 'Exit',
    destructive: true,
  );
  if (!context.mounted) return;
  if (ok) SystemNavigator.pop();
}
