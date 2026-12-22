import 'package:flutter/services.dart';
import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:material_ui/material_ui.dart';

import '../config/app_config.dart';
import '../state/app_state.dart';
import '../storage/file_service.dart';
import '../storage/fs_entry.dart';
import '../storage/ftp_file_service.dart';
import '../storage/models.dart';
import '../storage/sftp_file_service.dart';
import '../storage/storage_permissions.dart';
import '../theme/app_colors.dart';
import '../theme/app_text.dart';
import '../utils/nav.dart';
import '../utils/paths.dart';
import '../widgets/app_button.dart';
import '../widgets/app_switch.dart';
import '../widgets/fs_icon.dart';
import '../widgets/pressable.dart';
import '../widgets/round_button.dart';
import '../widgets/sheets.dart';
import '../widgets/toast.dart';
import '../widgets/veil.dart';
import 'file_actions.dart';
import 'settings/connections_page.dart';

enum BrowseMode { folder, files, manager }

class PickResult {
  const PickResult(this.service, this.paths);
  final FileService service;
  final List<String> paths;
}

/// First a list of places (internal storage, FTP, recents), then the real folders.
/// Pops with a [PickResult] or null.
class StorageBrowserScreen extends StatefulWidget {
  const StorageBrowserScreen({super.key, required this.mode, this.title});
  final BrowseMode mode;
  final String? title;

  @override
  State<StorageBrowserScreen> createState() => _StorageBrowserScreenState();
}

class _StorageBrowserScreenState extends State<StorageBrowserScreen> {
  StorageSource? _source;
  FileService? _service;
  String _path = '/';
  List<FsEntry> _entries = const [];
  bool _loading = false;
  bool _connecting = false;
  String? _error;
  bool _searchOpen = false;
  String _query = '';
  final _searchCtl = TextEditingController();
  final Set<String> _selected = {};
  bool _selecting = false; // manager mode: files select on tap
  late bool _showHidden;

  @override
  void initState() {
    super.initState();
    _showHidden = AppScope.read(context).settings.b('showHidden');
    // The file manager remembers where the user last browsed and reopens
    // right there — only in manager mode; the file/folder pickers always
    // start at the places list (their job is choosing, not returning).
    if (widget.mode == BrowseMode.manager) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _restoreLastDir());
    }
    if (widget.mode == BrowseMode.files) {
      // The file picker ALWAYS lands in the Ubuntu home folder
      // (rootfs/home/dev) when the container is ready — the default place
      // files live; every other storage stays one back-tap away.
      WidgetsBinding.instance.addPostFrameCallback((_) => _defaultFilesDir());
    }
  }

  /// The files-mode start position: the Ubuntu home folder, always.
  Future<void> _defaultFilesDir() async {
    if (!mounted) return;
    final app = AppScope.read(context);
    if (!app.ubuntu.ready) return; // not installed: stay on the places list
    for (final s in app.sources) {
      if (s.kind != SourceKind.ubuntu) continue;
      await _enter(s, path: app.ubuntu.home);
      return;
    }
  }

  /// Re-enters the source + folder the user last visited in the manager.
  Future<void> _restoreLastDir() async {
    if (!mounted) return;
    final app = AppScope.read(context);
    final id = app.settings.s('fmLastSource');
    if (id.isEmpty) return;
    final path = app.settings.s('fmLastPath');
    for (final s in app.sources) {
      if (s.id != id) continue;
      // a not-yet-installed Ubuntu must not auto-open into a toast
      if (s.kind == SourceKind.ubuntu && !app.ubuntu.ready) return;
      // The Ubuntu file manager always opens in the container's home
      // (/home/dev) — never in some last-browsed system dir.
      await _enter(
        s,
        path: s.kind == SourceKind.ubuntu
            ? app.ubuntu.home
            : (path.isEmpty ? null : path),
      );
      return;
    }
  }

  /// Persists the manager's current position (source + folder), so the
  /// next visit reopens exactly here.
  void _rememberDir() {
    if (!_manager) return;
    final app = AppScope.read(context);
    final s = _source;
    app.setSetting('fmLastSource', s?.id ?? '');
    app.setSetting('fmLastPath', s == null ? '' : _path);
  }

  @override
  void dispose() {
    _rememberDir();
    _searchCtl.dispose();
    // A dangling CUT would keep dimming rows elsewhere — it is dropped.
    // A COPY stays: pasting somewhere after closing the manager is the
    // normal flow (the tree's Paste entry needs it).
    if (AppScope.read(context).clip?.cut == true) {
      AppScope.read(context).clip = null;
    }
    super.dispose();
  }

  /// The manager and the project can look at the same storage: creating,
  /// renaming or deleting from the manager then reloads the sidebar tree.
  Future<void> _syncProjectTree() async {
    final app = AppScope.read(context);
    if (app.fs != null && identical(app.fs, _service)) {
      await app.refresh();
    }
  }

  bool get _files => widget.mode == BrowseMode.files;
  bool get _manager => widget.mode == BrowseMode.manager;
  bool get _atRoot => _service != null && _path == _service!.rootPath;

    Future<void> _enter(StorageSource s, {String? path}) async {
    final app = AppScope.read(context);
    // Synchronous guards first (no async gap before them): a not-installed
    // Ubuntu shows its hint, THEN the internal-storage permission ask.
    if (s.kind == SourceKind.ubuntu && !app.ubuntu.ready) {
      showToast(
        context,
        'Ubuntu is not installed yet — open the terminal once (about 30 MB) '
        'and its home appears here.',
      );
      return;
    }
    if (s.kind == SourceKind.internal) {
      // Android 11+ asks for "All files access" (a settings screen), the
      // older path is a runtime dialog. Denied = a clear toast, not a
      // silent empty folder.
      final ok = await StoragePermissions.ensure(context);
      if (!ok) {
        if (mounted) {
          showToast(context, 'Storage permission needed to browse files.');
        }
        return;
      }
    }
    FileService svc;
    try {
      svc = app.serviceFor(s);
    } on FsException catch (e) {
      if (mounted) showToast(context, e.message);
      return;
    }
    Future<void> Function()? connect;
    if (svc is FtpFileService) connect = svc.connect;
    if (svc is SftpFileService) {
      // the SSH handshake happens on SshConnection; services otherwise
      // connect lazily on the first listing
      final sftp = svc;
      connect = () async {
        await sftp.connection.connect();
      };
    }
    if (connect != null) {
      // connect off the list: a slow FTP/SSH handshake shows a spinner,
      // not a frozen screen
      setState(() => _connecting = true);
      try {
        await connect();
      } on FsException catch (e) {
        if (mounted) {
          setState(() => _connecting = false);
          showToast(context, e.message);
        }
        return;
      }
      if (!mounted) return;
      setState(() => _connecting = false);
    }
    if (!mounted) return;
    setState(() {
      _source = s;
      _service = svc;
      _path = path ?? svc.rootPath;
      _selected.clear();
      _selecting = false;
      _error = null;
    });
    _rememberDir();
    await _load();
  }

  Future<void> _load() async {
    final svc = _service;
    if (svc == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final l = await svc.list(_path);
      if (!mounted) return;
      setState(() => _entries = l);
    } on FsException catch (e) {
      if (!mounted) return;
      setState(() {
        _entries = const [];
        _error = e.message;
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _go(String p) {
    _path = p;
    _searchCtl.clear();
    _query = '';
    _rememberDir();
    _load();
  }

  void _up() {
    if (_source == null) {
      Navigator.pop(context);
    } else if (_atRoot) {
      setState(() {
        _source = null;
        _service = null;
        _selected.clear();
        _searchOpen = false;
      });
      _rememberDir(); // back at the places list: nothing to reopen
    } else {
      _go(dirName(_path));
    }
  }

  List<FsEntry> get _visible {
    // The Ubuntu container always shows everything, dotfiles included.
    final forceAll = _source?.kind == SourceKind.ubuntu;
    final l = _entries.where((e) {
      // In folder-pick mode files stay visible (dimmed, not tappable) so
      // the user can see what is inside before choosing the folder.
      if (!forceAll && !_showHidden && e.isHidden) return false;
      if (_query.isNotEmpty &&
          !e.name.toLowerCase().contains(_query.toLowerCase()))
        return false;
      return true;
    }).toList();
    // same order as the project tree — Settings → Files → Sort by
    final by = AppScope.read(context).settings.s('sortBy');
    l.sort((a, b) => compareFsEntries(a, b, by));
    return l;
  }

  /// Folder-pick mode: files are listed for context but cannot be chosen.
  bool get _pickFolder => !_files;

  void _more() {
    final app = AppScope.read(context);
    // Only the Ubuntu filesystem can host a terminal: files on remote
    // connections live on another machine's disk.
    final canTerminal =
        app.realStorage &&
        app.ubuntu.ready &&
        (_source?.kind == SourceKind.ubuntu ||
            _source?.kind == SourceKind.internal);
    showAppSheet<void>(
      context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheet) {
            return SheetList(
              children: [
                const SheetLabel('Options'),
                if (_source != null) ...[
                  SheetItem(
                    icon: IconsaxPlusBroken.add,
                    label: 'New file',
                    onTap: () async {
                      Navigator.pop(ctx);
                      final name = await promptDialog(
                        context,
                        title: 'New file',
                        confirmLabel: 'Create',
                        hint: 'name.txt',
                      );
                      if (name == null || !mounted) return;
                      if (await guard(
                        context,
                        () => _service!.createFile(joinPath(_path, name)),
                      )) {
                        await _syncProjectTree();
                        _load();
                      }
                    },
                  ),
                  SheetItem(
                    icon: IconsaxPlusBroken.folder_add,
                    label: 'New folder',
                    onTap: () async {
                      Navigator.pop(ctx);
                      final name = await promptDialog(
                        context,
                        title: 'New folder',
                        confirmLabel: 'Create',
                        hint: 'folder name',
                      );
                      if (name == null || !mounted) return;
                      if (await guard(
                        context,
                        () => _service!.createDir(joinPath(_path, name)),
                      )) {
                        await _syncProjectTree();
                        _load();
                      }
                    },
                  ),
                  // same sort order as the project tree, kept in one place
                  SheetItem(
                    icon: IconsaxPlusBroken.sort,
                    label:
                        'Sort by ${switch (app.settings.s('sortBy')) {
                          'modified' => 'date modified',
                          'size' => 'size',
                          'type' => 'type',
                          _ => 'name',
                        }}',
                    subtitle: 'Folders first',
                    onTap: () {
                      Navigator.pop(ctx);
                      showAppSheet<void>(
                        context,
                        builder: (c2) {
                          return SheetList(
                            children: [
                              const SheetLabel('Sort by'),
                              for (final (k, l) in const [
                                ('name', 'Name'),
                                ('modified', 'Date modified'),
                                ('size', 'Size'),
                                ('type', 'Type'),
                              ])
                                SheetItem(
                                  icon: IconsaxPlusBroken.arrow_right_3,
                                  label: l,
                                  trailing: app.settings.s('sortBy') == k
                                      ? Icon(
                                          IconsaxPlusBroken.tick_circle,
                                          size: 22,
                                          color: context.c.ink,
                                        )
                                      : null,
                                  onTap: () {
                                    Navigator.pop(c2);
                                    app.setSetting('sortBy', k);
                                    setState(() {});
                                  },
                                ),
                            ],
                          );
                        },
                      );
                    },
                  ),
                ],
                if (canTerminal)
                  SheetItem(
                    icon: IconsaxPlusBroken.command_square,
                    label: 'Open in Terminal',
                    subtitle: 'Ubuntu shell in this folder',
                    onTap: () {
                      Navigator.pop(ctx);
                      // close the browser page too: the terminal replaces
                      // it, it must not linger underneath
                      Navigator.of(context).pop();
                      openTerminalFlow(context, cwd: _path);
                    },
                  ),
                SheetItem(
                  icon: IconsaxPlusBroken.eye,
                  label: 'Show hidden files',
                  onTap: () {
                    setState(() => _showHidden = !_showHidden);
                    setSheet(() {});
                  },
                  trailing: AppSwitch(
                    value: _showHidden,
                    onChanged: (v) {
                      setState(() => _showHidden = v);
                      setSheet(() {});
                    },
                  ),
                ),
                if ((_files || _manager) && _source != null)
                  SheetItem(
                    icon: IconsaxPlusBroken.tick_square,
                    label: _manager
                        ? 'Select everything here'
                        : 'Select all files here',
                    onTap: () {
                      Navigator.pop(ctx);
                      setState(() {
                        _selecting = true;
                        _selected.addAll(
                          _visible
                              .where(_manager ? (e) => true : (e) => !e.isDir)
                              .map((e) => e.path),
                        );
                      });
                    },
                  ),
                if (_source != null)
                  SheetItem(
                    icon: IconsaxPlusBroken.refresh,
                    label: 'Refresh',
                    onTap: () {
                      Navigator.pop(ctx);
                      _load();
                    },
                  ),
              ],
            );
          },
        );
      },
    );
  }

  /// Long-press menu of one entry: open, cut/copy (cross-storage — the
  /// clipboard carries the source service), rename, delete, details.
  void _entryMenu(FsEntry e) {
    final app = AppScope.read(context);
    final canTerminal =
        app.realStorage &&
        e.isDir &&
        app.ubuntu.ready &&
        (_source?.kind == SourceKind.ubuntu ||
            _source?.kind == SourceKind.internal);
    showAppSheet<void>(
      context,
      builder: (ctx) {
        void run(VoidCallback fn) {
          Navigator.pop(ctx);
          fn();
        }

        Future<void> clipboard({required bool cut}) async {
          final paths = _selected.contains(e.path)
              ? _selected.toList()
              : [e.path];
          app.copyToClipboard(paths, cut: cut);
          if (mounted) {
            // clear the selection too, not just the flags — the bottom bar
            // tracks _selected and the checkboxes track _selecting
            setState(() {
              _selected.clear();
              _selecting = false;
            });
            showToast(
              context,
              cut
                  ? 'Cut ${paths.length} item${paths.length == 1 ? '' : 's'}'
                  : 'Copied ${paths.length} item${paths.length == 1 ? '' : 's'}',
            );
          }
        }

        return SheetList(
          children: [
            SheetLabel(e.name),
            SheetItem(
              icon: e.isDir
                  ? IconsaxPlusBroken.folder_open
                  : IconsaxPlusBroken.document_text,
              label: e.isDir ? 'Open' : 'Open in editor',
              onTap: () => run(() {
                if (e.isDir) {
                  _go(e.path);
                } else {
                  _openInEditor(e);
                }
              }),
            ),
            if (e.isDir)
              SheetItem(
                icon: IconsaxPlusBroken.folder_favorite,
                label: 'Open as project',
                onTap: () => run(() => _openProjectAndClose(e.path)),
              ),
            if (canTerminal)
              SheetItem(
                icon: IconsaxPlusBroken.command_square,
                label: 'Open in Terminal',
                subtitle: 'Ubuntu shell in this folder',
                // the browser page closes; the terminal takes over
                onTap: () => run(() {
                  Navigator.of(context).pop();
                  openTerminalFlow(context, cwd: e.path);
                }),
              ),
            if (_manager && !e.isDir)
              SheetItem(
                icon: IconsaxPlusBroken.tick_square,
                label: _selected.contains(e.path) ? 'Unselect' : 'Select',
                onTap: () => run(
                  () => setState(() {
                    _selecting = true;
                    _selected.contains(e.path)
                        ? _selected.remove(e.path)
                        : _selected.add(e.path);
                    if (_selected.isEmpty) _selecting = false;
                  }),
                ),
              ),
            SheetItem(
              icon: IconsaxPlusBroken.scissor,
              label: 'Cut',
              onTap: () => run(() => clipboard(cut: true)),
            ),
            SheetItem(
              icon: IconsaxPlusBroken.copy,
              label: 'Copy',
              onTap: () => run(() => clipboard(cut: false)),
            ),
            SheetItem(
              icon: IconsaxPlusBroken.edit_2,
              label: 'Rename',
              onTap: () => run(() async {
                // captured before the async gap; `this` survives it, a
                // BuildContext might not
                final app = AppScope.read(context);
                final n = await promptDialog(
                  context,
                  title: 'Rename',
                  confirmLabel: 'Rename',
                  initial: e.name,
                );
                if (n == null || n == e.name || !mounted) return;
                final moved = await guard(
                  context,
                  () => _service!.rename(e.path, joinPath(_path, n)),
                );
                if (moved) {
                  // keep open tabs in sync when the browser renames on the
                  // SAME service the project runs on (tabs hold old paths).
                  // The scope is read before the awaits; after them the
                  // context may be gone, the state object is not.
                  if (identical(app.fs, _service) && app.root != null) {
                    await app.refresh();
                  }
                  if (mounted) _load();
                }
              }),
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
              icon: IconsaxPlusBroken.info_circle,
              label: 'Details',
              onTap: () => run(() => _details(e)),
            ),
            SheetItem(
              icon: IconsaxPlusBroken.trash,
              label: 'Delete',
              danger: true,
              onTap: () => run(() => _delete(e)),
            ),
          ],
        );
      },
    );
  }

  void _details(FsEntry e) {
    showAppSheet<void>(
      context,
      builder: (ctx) {
        return SheetList(
          children: [
            SheetLabel(e.name),
            DetailRow(
              'Type',
              e.isSymlink
                  ? 'Symlink to ${e.isDir ? 'folder' : 'file'}'
                  : (e.isDir
                        ? 'Folder'
                        : (extOf(e.name).isEmpty
                              ? 'File'
                              : '.${extOf(e.name)} file')),
            ),
            if (!e.isDir && e.size != null)
              DetailRow('Size', humanSize(e.size)),
            if (e.modified != null)
              DetailRow('Modified', e.modified!.toString().split('.').first),
            DetailRow('Location', dirName(e.path)),
            DetailRow('Storage', _source?.label ?? '-'),
          ],
        );
      },
    );
  }

  Future<void> _delete(FsEntry e) async {
    final app = AppScope.read(context);
    final paths = _selected.contains(e.path) ? _selected.toList() : [e.path];
    if (app.settings.b('confirmDelete')) {
      final ok = await confirmDialog(
        context,
        title: paths.length == 1
            ? 'Delete ${e.name}?'
            : 'Delete ${paths.length} items?',
        message: paths.length == 1
            ? (e.isDir
                  ? 'The folder and everything in it will be removed.'
                  : 'This file will be removed.')
            : 'The selected files and folders will be removed.',
        confirmLabel: 'Delete',
        destructive: true,
      );
      if (!ok || !mounted) return;
    }
    var ok = true;
    for (final p in paths) {
      ok = await guard(context, () => _service!.delete(p)) && ok;
    }
    if (!mounted) return;
    setState(() {
      _selected.clear();
      _selecting = false;
    });
    if (ok) {
      await _syncProjectTree();
      _load();
    }
  }

  /// Opens a file from any storage as a project rooted at its folder, then
  /// opens the file itself — a real file manager "open", closing the manager
  /// like a system picker does.
  Future<void> _openInEditor(FsEntry e) async {
    final app = AppScope.read(context);
    final dir = dirName(e.path);
    final ok = await guard(context, () => app.openProject(_service!, dir));
    if (!ok || !mounted) return;
    await guard(context, () => app.openFile(e.path));
    if (mounted) Navigator.pop(context);
  }

  /// Opens [path] as the project and closes the manager (entry menu's
  /// "Open as project", the bar's Open).
  Future<void> _openProjectAndClose(String path) async {
    final ok = await guard(
      context,
      () => AppScope.read(context).openProject(_service!, path),
    );
    if (ok && mounted) Navigator.pop(context);
  }

  /// The bar's Open with nothing selected: the folder on screen becomes the
  /// project.
  Future<void> _openCurrentFolder() => _openProjectAndClose(_path);

  /// The bar's Open with a selection: one entry behaves like a tap on it;
  /// several open every file of the selection as tabs of one project.
  Future<void> _openSelection() async {
    final sel = _selected.toList();
    if (sel.isEmpty) return;
    final app = AppScope.read(context);
    final svc = _service!;
    final byPath = {for (final e in _entries) e.path: e};
    bool isDir(String p) => byPath[p]?.isDir ?? false;
    final ok = await guard(context, () async {
      if (sel.length == 1) {
        final p = sel.first;
        if (isDir(p)) {
          await app.openProject(svc, p);
        } else {
          await app.openProject(svc, dirName(p));
          await app.openFile(p);
        }
        return;
      }
      // several: the first folder becomes the project, files open in tabs
      String? folder;
      for (final p in sel) {
        if (isDir(p)) {
          folder = p;
          break;
        }
      }
      await app.openProject(svc, folder ?? dirName(sel.first));
      for (final p in sel) {
        if (!isDir(p)) await app.openFile(p);
      }
    });
    if (ok && mounted) Navigator.pop(context);
  }

  /// Paste the cross-storage clipboard into the current folder.
  Future<void> _paste() async {
    final app = AppScope.read(context);
    var n = 0;
    final ok = await guard(
      context,
      () async => n = await app.pasteInto(_service!, _path),
    );
    if (ok && mounted) {
      showToast(context, 'Pasted $n item${n == 1 ? '' : 's'}');
      setState(() {}); // the clipboard may have been pruned - re-render bar
      _load();
    }
  }

  void _confirm() {
    final svc = _service;
    if (svc == null) return;
    if (_files) {
      Navigator.pop(context, PickResult(svc, _selected.toList()));
    } else {
      Navigator.pop(context, PickResult(svc, [_path]));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final m = MediaQuery.of(context);
    final g = context.gutter;
    final browsing = _source != null;
    final title = browsing
        ? (switch (widget.mode) {
            BrowseMode.files => 'Import files',
            BrowseMode.manager => 'Files',
            BrowseMode.folder => 'Select Folder',
          })
        : (widget.title ?? 'Open from');

    return PopScope(
      canPop: !browsing,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _up();
      },
      child: Scaffold(
        backgroundColor: c.bg,
        body: Stack(
          children: [
            Positioned.fill(
              child: Column(
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      g - 4,
                      m.padding.top + 8,
                      g - 4,
                      12,
                    ),
                    child: Row(
                      children: [
                        RoundButton(
                          icon: IconsaxPlusBroken.arrow_left_1,
                          onTap: _up,
                          semanticLabel: 'Back',
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            title,
                            style: AppText.headerTitle.copyWith(color: c.ink),
                          ),
                        ),
                        if (browsing) ...[
                          RoundButton(
                            icon: IconsaxPlusBroken.search_normal_1,
                            size: context.sz('iconButton'),
                            selected: _searchOpen,
                            onTap: () => setState(() {
                              _searchOpen = !_searchOpen;
                              if (!_searchOpen) {
                                _query = '';
                                _searchCtl.clear();
                              }
                            }),
                          ),
                          const SizedBox(width: 8),
                        ],
                        RoundButton(
                          icon: IconsaxPlusBroken.more,
                          size: context.sz('iconButton'),
                          onTap: _more,
                        ),
                      ],
                    ),
                  ),
                  if (browsing) _pathPill(context, g),
                  AnimatedSize(
                    duration: context.cfg.motion('slow'),
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.topCenter,
                    child: _searchOpen
                        ? Padding(
                            padding: EdgeInsets.fromLTRB(g, 12, g, 0),
                            child: Container(
                              height: context.sz('buttonSmall'),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              decoration: BoxDecoration(
                                color: c.surface,
                                borderRadius: context.rad('input'),
                                border: Border.all(color: c.border, width: 0.6),
                              ),
                              child: TextField(
                                controller: _searchCtl,
                                autofocus: true,
                                cursorColor: c.ink,
                                style: AppText.input.copyWith(color: c.ink),
                                onChanged: (v) => setState(() => _query = v),
                                decoration: InputDecoration(
                                  border: InputBorder.none,
                                  hintText: 'Filter',
                                  hintStyle: AppText.input.copyWith(
                                    color: c.hint,
                                  ),
                                ),
                              ),
                            ),
                          )
                        : const SizedBox(width: double.infinity),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: browsing
                        ? _browseBody(context, g)
                        : _sourcesBody(context, g),
                  ),
                ],
              ),
            ),
            if (_connecting)
              Positioned.fill(
                child: ColoredBox(
                  color: c.bg.fade(0.4),
                  child: Center(
                    child: SizedBox(
                      width: 28,
                      height: 28,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.6,
                        strokeCap: StrokeCap.round,
                        color: c.ink,
                      ),
                    ),
                  ),
                ),
              ),
            if (browsing)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: BottomVeil(
                  side: g,
                  // the manager bar reads like a picker: Cancel / Open —
                  // Cut and Copy join while something is selected, Paste
                  // only while the clipboard actually holds something
                  child: _manager
                      ? Builder(
                          builder: (context) {
                            final app = AppScope.of(context);
                            final clip = app.clip;
                            void clipSelection({required bool cut}) {
                              final n = _selected.length;
                              final what = n == 1
                                  ? _selected.first.split('/').last
                                  : '$n item${n == 1 ? '' : 's'}';
                              app.copyToClipboard(_selected.toList(), cut: cut);
                              setState(() {
                                _selected.clear();
                                _selecting = false;
                              });
                              // immediate + specific: the count is right
                              // there, one glance confirms the action
                              showToast(
                                context,
                                cut
                                    ? 'Cut $what'
                                    : 'Copied $what',
                              );
                            }

                            return Row(
                              children: [
                                if (_selected.isNotEmpty) ...[
                                  Expanded(
                                    child: AppButton(
                                      label: 'Cancel (${_selected.length})',
                                      kind: AppButtonKind.secondary,
                                      onTap: () => setState(() {
                                        _selected.clear();
                                        _selecting = false;
                                      }),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: AppButton(
                                      label: 'Open',
                                      onTap: _openSelection,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: AppButton(
                                      label: 'Cut',
                                      onTap: () => clipSelection(cut: true),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: AppButton(
                                      label: 'Copy',
                                      onTap: () => clipSelection(cut: false),
                                    ),
                                  ),
                                ] else ...[
                                  if (clip != null) ...[
                                    Expanded(
                                      child: AppButton(
                                        label: 'Paste (${clip.paths.length})',
                                        kind: AppButtonKind.secondary,
                                        onTap: _paste,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                  ],
                                  Expanded(
                                    child: AppButton(
                                      label: 'Cancel',
                                      kind: AppButtonKind.secondary,
                                      onTap: () => Navigator.pop(context),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: AppButton(
                                      label: 'Open',
                                      onTap: _openCurrentFolder,
                                    ),
                                  ),
                                ],
                              ],
                            );
                          },
                        )
                      : Row(
                          children: [
                            Expanded(
                              child: AppButton(
                                label: 'Cancel',
                                kind: AppButtonKind.secondary,
                                onTap: () => Navigator.pop(context),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: AppButton(
                                label: _files
                                    ? 'Import (${_selected.length})'
                                    : 'Select',
                                onTap: (_files && _selected.isEmpty)
                                    ? null
                                    : _confirm,
                              ),
                            ),
                          ],
                        ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _pathPill(BuildContext context, double g) {
    final c = context.c;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: g),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Pressable(
          scale: 0.98,
          onTap: () => setState(() {
            _source = null;
            _service = null;
            _selected.clear();
          }),
          builder: (_, pressed) => AnimatedContainer(
            duration: context.cfg.motion('fast'),
            height: context.sz('buttonSmall'),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: pressed ? c.neutralActive : c.neutral,
              borderRadius: context.rad('input'),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(IconsaxPlusBroken.home_2, size: 22, color: c.ink),
                const SizedBox(width: 12),
                Flexible(
                  child: Text(
                    _path,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.fileName.copyWith(color: c.ink),
                  ),
                ),
                const SizedBox(width: 12),
                Icon(IconsaxPlusBroken.arrow_down_1, size: 20, color: c.ink),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------- places list
  Widget _sourcesBody(BuildContext context, double g) {
    final c = context.c;
    final app = AppScope.of(context);
    final sources = app.sources;
    Widget card(
      IconData icon,
      String title,
      String sub,
      VoidCallback onTap, {
      String? badge,
    }) => Pressable(
      scale: 0.99,
      onTap: onTap,
      builder: (_, pressed) => AnimatedContainer(
        duration: context.cfg.motion('fast'),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: pressed ? c.neutralActive : c.neutral,
          borderRadius: context.rad('card'),
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: context.rad('smallCard'),
              ),
              child: Icon(icon, size: 24, color: c.ink),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.bodyMedium.copyWith(color: c.ink),
                  ),
                  Text(
                    sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.small.copyWith(color: c.muted),
                  ),
                ],
              ),
            ),
            if (badge != null)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: c.chip,
                  borderRadius: context.rad('chip'),
                ),
                child: Text(
                  badge,
                  style: AppText.caption.copyWith(color: c.muted),
                ),
              ),
            const SizedBox(width: 6),
            Icon(IconsaxPlusBroken.arrow_right_3, size: 20, color: c.ink),
          ],
        ),
      ),
    );

    return ListView(
      padding: EdgeInsets.fromLTRB(g, 4, g, 40),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 0, 10),
          child: Text(
            'PLACES',
            style: AppText.upperLabel.copyWith(color: c.muted),
          ),
        ),
        for (final s in sources)
          card(
            switch (s.kind) {
              SourceKind.ftp => IconsaxPlusBroken.cloud_connection,
              SourceKind.internal => IconsaxPlusBroken.mobile,
              SourceKind.ubuntu => IconsaxPlusBroken.cpu,
              _ => IconsaxPlusBroken.mobile,
            },
            s.label,
            s.subtitle,
            () => _enter(
              s,
              path: s.kind == SourceKind.ubuntu
                  ? AppScope.read(context).ubuntu.home
                  : null,
            ),
            badge: switch (s.kind) {
              SourceKind.ftp => 'FTP',
              SourceKind.internal => 'phone',
              SourceKind.ubuntu => 'proot',
              _ => null,
            },
          ),
        card(
          IconsaxPlusBroken.add,
          'Add FTP connection',
          'Termux or any FTP server',
          () async {
            await pushPage(context, const ConnectionFormPage());
            if (mounted) setState(() {});
          },
        ),
        if (!_files && app.recents.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 18, 0, 10),
            child: Text(
              'RECENT',
              style: AppText.upperLabel.copyWith(color: c.muted),
            ),
          ),
          for (final r in app.recents)
            Pressable(
              scale: 1,
              onTap: () {
                final svc = app.serviceForId(r.sourceId);
                if (svc == null) {
                  showToast(context, 'This place is not available.');
                  return;
                }
                final src = app.sources.firstWhere((s) => s.id == r.sourceId);
                _enter(src, path: r.path);
              },
              builder: (_, pressed) => AnimatedContainer(
                duration: context.cfg.motion('fast'),
                height: context.sz('listRow') - 6,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: pressed ? c.neutral : Colors.transparent,
                  borderRadius: context.rad('row'),
                ),
                child: Row(
                  children: [
                    const FsIcon(isDir: true, size: 24),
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
        ],
      ],
    );
  }

  // ------------------------------------------------------------- folder list
  Widget _browseBody(BuildContext context, double g) {
    final c = context.c;
    final app = AppScope.of(context);
    if (_loading) {
      return Center(
        child: SizedBox(
          width: 26,
          height: 26,
          child: CircularProgressIndicator(
            strokeWidth: 2.4,
            strokeCap: StrokeCap.round,
            color: c.ink,
          ),
        ),
      );
    }
    if (_error != null) {
      return _message(
        context,
        IconsaxPlusBroken.lock,
        'Cannot open this folder',
        _error!,
      );
    }
    final shown = _visible;
    if (shown.isEmpty) {
      return _message(
        context,
        IconsaxPlusBroken.folder_2,
        'Nothing here',
        'This folder is empty.',
      );
    }
    return ListView.builder(
      padding: EdgeInsets.fromLTRB(g - 8, 0, g - 8, 120),
      itemCount: shown.length,
      itemBuilder: (_, i) {
        final e = shown[i];
        final sel = _selected.contains(e.path);
        return Pressable(
          scale: 1,
          onLongPress: () => _entryMenu(e),
          onTap: () {
            if (e.isDir) {
              _go(e.path);
            } else if (_files) {
              setState(
                () => sel ? _selected.remove(e.path) : _selected.add(e.path),
              );
            } else if (_manager) {
              // like a real file manager: tap opens unless something is
              // already selected (then the tap extends the selection)
              if (_selecting) {
                setState(() {
                  sel ? _selected.remove(e.path) : _selected.add(e.path);
                  if (_selected.isEmpty) _selecting = false;
                });
              } else {
                _openInEditor(e);
              }
            }
            // folder-pick mode: files are context only, nothing to choose
          },
          builder: (_, pressed) => AnimatedContainer(
            duration: context.cfg.motion('fast'),
            height: context.sz('listRow'),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: sel
                  ? c.neutral
                  : (pressed ? c.neutral.fade(0.7) : Colors.transparent),
              borderRadius: context.rad('row'),
            ),
            child: Row(
              children: [
                FsIcon(
                  isDir: e.isDir,
                  ext: extOf(e.name),
                  name: e.name,
                  size: 26,
                  symlink: e.isSymlink,
                ),
                const SizedBox(width: 18),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        e.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.fileName.copyWith(
                          fontSize: 18.5,
                          // files are dimmed context while picking a folder;
                          // cut entries stay dimmed until pasted (the cut
                          // state is otherwise invisible)
                          color:
                              app.isCut(e.path) ||
                                  (_pickFolder && !e.isDir) ||
                                  (e.isSymlink && !e.isDir)
                              ? c.muted
                              : c.ink,
                        ),
                      ),
                      if (!e.isDir && e.size != null)
                        Text(
                          humanSize(e.size),
                          style: AppText.caption.copyWith(color: c.muted),
                        ),
                    ],
                  ),
                ),
                if (e.isSymlink && e.isDir)
                  Icon(IconsaxPlusBroken.arrow_up_2, size: 18, color: c.muted)
                else if (e.isDir)
                  Icon(IconsaxPlusBroken.arrow_right_3, size: 22, color: c.ink)
                else if (_files || (_manager && _selecting))
                  AnimatedContainer(
                    duration: context.cfg.motion('fast'),
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      color: sel ? c.btnBg : Colors.transparent,
                      borderRadius: context.rad('smallElement'),
                      border: Border.all(
                        color: sel ? c.btnBg : c.border,
                        width: 1.4,
                      ),
                    ),
                    child: sel
                        ? Icon(
                            IconsaxPlusBroken.tick_circle,
                            size: 16,
                            color: c.btnFg,
                          )
                        : null,
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _message(
    BuildContext context,
    IconData icon,
    String title,
    String msg,
  ) {
    final c = context.c;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: c.hint),
            const SizedBox(height: 14),
            Text(title, style: AppText.bodyMedium.copyWith(color: c.ink)),
            const SizedBox(height: 4),
            Text(
              msg,
              textAlign: TextAlign.center,
              style: AppText.small.copyWith(color: c.muted),
            ),
          ],
        ),
      ),
    );
  }


}
