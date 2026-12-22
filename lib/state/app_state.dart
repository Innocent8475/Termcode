import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:re_editor/re_editor.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_config.dart';
import '../config/app_paths.dart';
import '../config/config_service.dart';
import '../preview/preview_server.dart';
import '../storage/file_service.dart';
import '../storage/ftp_file_service.dart';
import '../storage/sftp_file_service.dart';
import '../storage/fs_entry.dart';
import '../storage/local_file_service.dart';
import '../storage/memory_file_service.dart';
import '../storage/models.dart';
import '../storage/transfer.dart';

import 'dart:io';

import '../git/repo.dart';
import '../terminal/keep_alive.dart';
import '../terminal/term_session.dart';
import '../terminal/ubuntu_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_text.dart';
import '../utils/format_dart.dart';
import '../theme/app_theme.dart';
import '../utils/color_swatch_span.dart';
import '../utils/paths.dart';
import 'settings.dart';
import 'code_scroll_registry.dart';
import '../main.dart' show navigatorKey;

enum SidebarPanel { files, search, outline, recent, git }

/// Per-file navigation state (the "come back to where you were" fix):
/// last cursor + the scroll offset in lines, saved on every switch away
/// and restored on return — in-session and across restarts.
class TabNav {
  int line = 0;
  int col = 0;
  double scroll = 0; // first visible line, in line units
  TabNav();
  TabNav.of(this.line, this.col, this.scroll);
}

class EditorTab {
  EditorTab(this.path, this.controller, this.savedText) : viewer = null;

  /// A media tab: no code editing, the editor area shows a viewer instead.
  EditorTab.media(this.path, this.viewer)
    : controller = CodeLineEditingController.fromText(''),
      savedText = '';

  final String path;

  /// null for code tabs, 'image' or 'video' for media tabs.
  final String? viewer;

  /// Where the user was in this file (cursor + scroll), restored on
  /// return — per file, independent of the active tab.
  TabNav nav = TabNav();
  final CodeLineEditingController controller;
  String savedText;
  bool dirty = false;

  /// A preview tab (VSCode-style): opened to look at, it makes room for the
  /// next opened file until it is edited — one untouched tab in the strip
  /// instead of a pile of them. Editing it (or "Keep open") pins it.
  bool preview = false;

  CodeFindController? find;
  Timer? autosave;
  Timer? _dirtyTimer;

  bool get isMedia => viewer != null;

  String get name => baseName(path);
  String get ext => extOf(name);

  void dispose() {
    autosave?.cancel();
    _dirtyTimer?.cancel();
    controller.dispose();
  }
}

class SearchHit {
  const SearchHit(this.path, this.line, this.col, this.preview);
  final String path;
  final int line; // zero based
  final int col;
  final String preview;
}

const _ignoredDirs = {
  '.git',
  '.dart_tool',
  'build',
  'node_modules',
  '.gradle',
  '.idea',
  '.cache',
};
const _binaryExt = {
  'png',
  'jpg',
  'jpeg',
  'gif',
  'webp',
  'ico',
  'zip',
  'apk',
  'aab',
  'jar',
  'so',
  'ttf',
  'otf',
  'pdf',
  'mp3',
  'mp4',
  'mkv',
  'class',
  'dex',
  'bin',
  'gz',
  'tar',
  '7z',
  'woff',
  'woff2',
};

bool isBinaryExt(String ext) => _binaryExt.contains(ext);

/// 'image', 'video' for openable media files, null for everything else.
String? mediaViewerFor(String path) {
  switch (extOf(baseName(path))) {
    case 'png':
    case 'jpg':
    case 'jpeg':
    case 'gif':
    case 'webp':
    case 'bmp':
    case 'ico':
      return 'image';
    case 'mp4':
    case 'mkv':
    case 'webm':
    case 'mov':
    case 'avi':
    case '3gp':
      return 'video';
  }
  return null;
}

/// All app state in one ChangeNotifier (no extra state-management dependency).
class AppState extends ChangeNotifier {
  AppState._(
    this.prefs,
    this.config,
    this.themes,
    this.configErrors,
    this.settings,
  );

  static Future<AppState> create() async {
    final prefs = await SharedPreferences.getInstance();
    final loaded = await ConfigService.load();
    final cfg = loaded.config;
    final settings = await Settings.load(
      prefs,
      extra: {
        'fontSize': cfg.val('editor', 'fontSize', 14.5),
        'lineHeight': cfg.val('editor', 'fontHeight', 1.5),
        'tabSize': cfg.val('editor', 'tabSize', 2),
      },
    );
    Settings.retryRemote = settings.b('retryRemote');
    final s = AppState._(prefs, cfg, loaded.themes, loaded.errors, settings);
    s._loadConnections();
    s._loadRecents();
    // After an engine restart (app closed while the keep-alive service held
    // the process alive) the previous engine's shells are headless orphans:
    // clean them up once, here, before new sessions start.
    if (s.realStorage) TermKeepAlive.recoverAfterRestart();
    // The notification's Exit action lands in TermKeepAlive.onExit: it must
    // close every session (and with them the service) from the UI side too.
    TermKeepAlive.onExit = s.closeAllTerminals;
    return s;
  }

  final SharedPreferences prefs;
  AppConfig config;
  List<AppThemeDef> themes;
  List<String> configErrors;
  final Settings settings;

  // ---------------------------------------------------------------- platform
  bool get realStorage =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  // ---------------------------------------------------------------- themes
  AppThemeDef themeFor(Brightness platform) {
    final dark = platform == Brightness.dark;
    final id = settings.b('followSystem')
        ? settings.s(dark ? 'darkThemeId' : 'lightThemeId')
        : settings.s('themeId');
    return themes.firstWhere(
      (t) => t.id == id,
      orElse: () => themes.firstWhere(
        (t) => t.brightness == platform,
        orElse: () => themes.first,
      ),
    );
  }

  void selectTheme(AppThemeDef t) {
    // a deliberate pick pins the stored ids: later default migrations
    // (v23: Nord → AMOLED) must not flip an explicit choice back
    settings.set('themeTouched', true);
    settings.set('themeId', t.id);
    settings.set(
      t.brightness == Brightness.dark ? 'darkThemeId' : 'lightThemeId',
      t.id,
    );
    notifyListeners();
  }

  /// The on-disk path of the editable app config (null when unavailable).
  String get appConfigPath => '${AppPaths.configDir}/app_config.json';

  /// Opens the app's config folder as the project and the config.json in
  /// the editor: saving it writes the file, and the app applies it live on
  /// every save (Settings > App > Edit config.json). The editor is the
  /// workspace root: every page stacked on top of it (settings, sheets)
  /// is closed first — the config editor must actually be IN FRONT, not
  /// behind a settings page.
  Future<void> openConfigInEditor() async {
    if (!AppPaths.available) return;
    final cfgDir = LocalFileService(
      rootPath: '${AppPaths.root}/config',
      id: 'appconfig',
      label: 'Config',
    );
    await openProject(cfgDir, AppPaths.configDir);
    await openFile(appConfigPath, preview: false);
    navigatorKey.currentState?.popUntil((r) => r.isFirst);
  }

  /// Puts the bundled default config back (a copy is re-created on next
  /// start when missing — ConfigService writes it on first load).
  Future<void> resetConfig() async {
    if (!AppPaths.available) return;
    final f = File('${AppPaths.configDir}/app_config.json');
    if (f.existsSync()) f.deleteSync();
    await reloadConfig();
  }

  Future<void> reloadConfig() async {
    final l = await ConfigService.load();
    config = l.config;
    themes = l.themes;
    configErrors = l.errors;
    notifyListeners();
  }

  void setSetting(String key, Object value) {
    settings.set(key, value);
    _applyTermSetting(key, value);
    if (key == 'textScale') {
      AppText.setScale(value is num ? value.toDouble() : 1.0);
    }
    if (key == 'retryRemote') {
      Settings.retryRemote = value is bool && value;
    }
    notifyListeners();
  }

  void resetSettings() {
    settings.reset();
    notifyListeners();
  }

  // ---------------------------------------------------------------- sources
  final List<FtpConnection> connections = [];
  LocalFileService? _ubuntuFs;
  final Map<String, FileService> _ftp = {};
  MemoryFileService? _demo;

  void _loadConnections() {
    final raw = prefs.getString('connections');
    if (raw == null) return;
    try {
      for (final j in jsonDecode(raw) as List) {
        connections.add(
          FtpConnection.fromJson(Map<String, dynamic>.from(j as Map)),
        );
      }
    } catch (_) {}
  }

  void _saveConnections() => prefs.setString(
    'connections',
    jsonEncode(connections.map((c) => c.toJson()).toList()),
  );

  void saveConnection(FtpConnection c) {
    _ftp.remove(c.id)?.close();
    final i = connections.indexWhere((e) => e.id == c.id);
    if (i == -1) {
      connections.add(c);
    } else {
      connections[i] = c;
    }
    _saveConnections();
    notifyListeners();
  }

  void deleteConnection(String id) {
    _ftp.remove(id)?.close();
    connections.removeWhere((c) => c.id == id);
    _saveConnections();
    notifyListeners();
  }

  List<StorageSource> get sources => [
    if (realStorage) ...[
      const StorageSource(
        id: 'internal',
        kind: SourceKind.internal,
        label: 'Internal storage',
        subtitle: 'Your phone files (/storage/emulated/0)',
      ),
      StorageSource(
        id: 'ubuntu',
        kind: SourceKind.ubuntu,
        label: 'Ubuntu',
        subtitle: ubuntu.ready
            ? 'Your Ubuntu home (/home/dev), the whole system included'
            : 'Not installed — open the terminal to set it up',
      ),
    ] else
      const StorageSource(
        id: 'demo',
        kind: SourceKind.demo,
        label: 'Demo storage',
        subtitle: 'In memory, for the web preview',
      ),
    for (final c in connections)
      StorageSource(
        id: 'ftp:${c.id}',
        kind: SourceKind.ftp,
        label: c.name,
        subtitle:
            '${c.kind == RemoteKind.sftp ? 'sftp' : 'ftp'}://${c.host}:${c.port}',
        connection: c,
      ),
  ];

  FileService serviceFor(StorageSource s) {
    switch (s.kind) {
      case SourceKind.internal:
        // The phone's shared storage. Full read/write needs "All files
        // access" (MANAGE_EXTERNAL_STORAGE) on Android 11+, or legacy
        // WRITE_EXTERNAL_STORAGE on <= Android 10 — asked for on first
        // entry (see storage_browser).
        return LocalFileService(
          rootPath: '/storage/emulated/0',
          id: 'internal',
          label: 'Internal storage',
        );
      case SourceKind.ubuntu:
        // Browses the whole container from its / — every folder the
        // terminal can reach (bin, etc, home, …), not just the home folder.
        // Needs no storage permission: the files belong to the app.
        return _ubuntuFs ??= LocalFileService(
          rootPath: ubuntu.systemRoot,
          id: 'ubuntu',
          label: 'Ubuntu',
        );
      case SourceKind.demo:
        return _demo ??= MemoryFileService();
      case SourceKind.ftp:
        final c = s.connection!;
        return _ftp.putIfAbsent(c.id, () {
          if (c.kind == RemoteKind.sftp) {
            return SftpFileService(
              SshConnection(
                host: c.host,
                port: c.port,
                user: c.user,
                password: c.password,
                privateKeyPem: c.privateKeyPem.isEmpty ? null : c.privateKeyPem,
                keyPassphrase: c.keyPassphrase.isEmpty ? null : c.keyPassphrase,
                acceptAnyHostKey: c.acceptBadCertificate,
                hostKeyFingerprint: c.hostKey.isEmpty ? null : c.hostKey,
                onHostKeySeen: (fp) {
                  c.hostKey = fp;
                  _saveConnections();
                },
              ),
            );
          }
          return FtpFileService(c);
        });
    }
  }

  FileService? serviceForId(String id) {
    for (final s in sources) {
      if (s.id == id) {
        try {
          return serviceFor(s);
        } on FsException {
          return null;
        }
      }
    }
    return null;
  }

  // ---------------------------------------------------------------- recents
  final List<RecentProject> recents = [];

  void _loadRecents() {
    final raw = prefs.getString('recents');
    if (raw == null) return;
    try {
      for (final j in jsonDecode(raw) as List) {
        recents.add(
          RecentProject.fromJson(Map<String, dynamic>.from(j as Map)),
        );
      }
    } catch (_) {}
  }

  void _addRecent(FileService fs, String path) {
    recents.removeWhere((r) => r.sourceId == fs.id && r.path == path);
    recents.insert(0, RecentProject(fs.id, path, _nameOf(fs, path)));
    if (recents.length > 12) recents.removeRange(12, recents.length);
    prefs.setString(
      'recents',
      jsonEncode(recents.map((r) => r.toJson()).toList()),
    );
  }

  void removeRecent(RecentProject r) {
    recents.remove(r);
    prefs.setString(
      'recents',
      jsonEncode(recents.map((r) => r.toJson()).toList()),
    );
    notifyListeners();
  }

  String _nameOf(FileService fs, String path) =>
      path == fs.rootPath ? fs.label : baseName(path);

  // ---------------------------------------------------------------- project
  FileService? fs;
  String? root;
  SidebarPanel panel = SidebarPanel.files;
  bool toolsOpen = false;
  final Map<String, List<FsEntry>> _dirs = {};
  final Set<String> expanded = {};
  Timer? _stashTimer;
  final Set<String> loadingDirs = {};
  final Map<String, String> dirErrors = {};
  List<String>? _fileIndex;

  String get projectName =>
      (fs == null || root == null) ? '' : _nameOf(fs!, root!);
  bool get hasProject => fs != null && root != null;

  Future<void> openProject(FileService service, String path) async {
    _rememberNav();
    _saveWorkspace(); // the outgoing workspace keeps its tab state
    for (final t in tabs) {
      t.dispose();
    }
    tabs.clear();
    activeIndex = -1;
    _dirs.clear();
    expanded.clear();
    dirErrors.clear();
    _fileIndex = null;
    fs = service;
    root = path;
    panel = SidebarPanel.files;
    gitBranch = null;
    _preview?.stop();
    _preview = null;
    _addRecent(service, path);
    _saveSession(); // also stashes this workspace's dirty buffers
    notifyListeners();
    refreshGitBadge();
    await loadDir(path);
    // this workspace had tabs open before: bring them back EXACTLY as
    // they were left — per-folder tab state, independent of each other
    await _restoreWorkspaceTabs();
  }

  /// The prefs key of a workspace's saved tab state.
  String _wsKey(String fsId, String root) => 'ws:$fsId|$root';

  /// Saves the current workspace's tab list under its own key: every
  /// folder keeps its open tabs, cursors and scroll positions, so
  /// switching folders and coming back loses nothing.
  void _saveWorkspace() {
    if (fs == null || root == null) return;
    final w = _workspaceJson();
    if (w['t'] == null && w['m'] == null) {
      prefs.remove(_wsKey(fs!.id, root!));
    } else {
      prefs.setString(_wsKey(fs!.id, root!), jsonEncode(w));
    }
  }

  /// The workspace tab descriptor: files with cursors + nav + dirty
  /// buffers, media paths, the active index.
  Map<String, dynamic> _workspaceJson() {
    final files = [
      for (final t in tabs.where((t) => !t.preview && !t.isMedia))
        {
          'p': t.path,
          'c': _cursorOf(t),
          'n': [t.nav.line, t.nav.col, t.nav.scroll],
          if (t.dirty) 'd': t.controller.text,
        },
    ];
    final media = [
      for (final t in tabs.where((t) => !t.preview && t.isMedia)) t.path,
    ];
    return {
      'a': activeIndex,
      if (files.isNotEmpty) 't': files,
      if (media.isNotEmpty) 'm': media,
    };
  }

  /// Re-opens this workspace's saved tabs (nothing when it never had any,
  /// or when remember-files is off).
  Future<void> _restoreWorkspaceTabs() async {
    if (fs == null || root == null) return;
    if (!settings.b('rememberFiles')) return;
    final raw = prefs.getString(_wsKey(fs!.id, root!));
    if (raw == null) return;
    try {
      final j = jsonDecode(raw) as Map;
      final files = ((j['t'] as List?) ?? const []).whereType<Map>().toList();
      for (final t in files) {
        final p = t['p'] as String;
        try {
          final tab = await openFile(p, preview: false);
          final stashed = _takeStashed(p);
          if (stashed != null) {
            tab.controller.text = stashed;
            tab.savedText = await _readOr(stashed, p);
            tab.dirty = true;
            _onEdited(tab);
          }
          final c = (t['c'] as String?)?.split(':');
          if (c != null && c.length == 2) {
            tab.controller.selection = CodeLineSelection.collapsed(
              index: int.tryParse(c[0]) ?? 0,
              offset: int.tryParse(c[1]) ?? 0,
            );
          }
          final n = (t['n'] as List?) ?? const [];
          if (n.length >= 3) {
            tab.nav = TabNav.of(
              (n[0] as num?)?.toInt() ?? 0,
              (n[1] as num?)?.toInt() ?? 0,
              (n[2] as num?)?.toDouble() ?? 0,
            );
          }
        } catch (_) {}
      }
      for (final p in ((j['m'] as List?) ?? const []).whereType<String>()) {
        try {
          await openFile(p, preview: false);
        } catch (_) {}
      }
      final a = (j['a'] as num?)?.toInt() ?? -1;
      if (a >= 0 && a < tabs.length) setActive(a);
    } catch (_) {}
  }

  Future<void> closeProject() async {
    _saveWorkspace(); // closed on purpose: its tabs come back on reopen
    for (final t in tabs) {
      t.dispose();
    }
    tabs.clear();
    activeIndex = -1;
    _dirs.clear();
    expanded.clear();
    fs = null;
    root = null;
    gitBranch = null;
    _saveSession();
    notifyListeners();
  }

  /// Entries of [dir] (hidden filtered, sorted). Empty until [loadDir] finishes.
  /// The Ubuntu container always shows everything — dotfiles included.
  List<FsEntry> children(String dir) {
    final raw = _dirs[dir] ?? const <FsEntry>[];
    final showHidden = settings.b('showHidden') || fs?.id == 'ubuntu';
    final l = raw.where((e) => showHidden || !e.isHidden).toList();
    final by = settings.s('sortBy');
    l.sort((a, b) => compareFsEntries(a, b, by));
    return l;
  }

  bool isLoaded(String dir) => _dirs.containsKey(dir);

  Future<void> loadDir(String dir, {bool force = false}) async {
    final f = fs;
    if (f == null) return;
    // Remote listings are ALWAYS live: a cached FTP folder is a lie — a
    // dropped connection must surface its error, not a stale tree.
    final live = f is FtpFileService || f is SftpFileService;
    if (!force && !live && _dirs.containsKey(dir)) return;
    loadingDirs.add(dir);
    dirErrors.remove(dir);
    notifyListeners();
    try {
      _dirs[dir] = await f.list(dir);
    } on FsException catch (e) {
      dirErrors[dir] = e.message;
      _dirs[dir] = const [];
    } finally {
      loadingDirs.remove(dir);
      notifyListeners();
    }
  }

  Future<void> toggleExpanded(String dir) async {
    if (expanded.remove(dir)) {
      notifyListeners();
      return;
    }
    expanded.add(dir);
    notifyListeners();
    await loadDir(dir);
  }

  void collapseAll() {
    expanded.clear();
    notifyListeners();
  }

  Future<void> refresh([String? dir]) async {
    _fileIndex = null;
    if (dir != null) {
      await loadDir(dir, force: true);
      return;
    }
    final open = [?root, ...expanded];
    _dirs.clear();
    for (final d in open) {
      await loadDir(d, force: true);
    }
  }

  void setPanel(SidebarPanel p) {
    panel = p;
    notifyListeners();
  }

  void toggleTools() {
    toolsOpen = !toolsOpen;
    notifyListeners();
  }

  // ---------------------------------------------------------------- tabs
  final List<EditorTab> tabs = [];
  int activeIndex = -1;

  EditorTab? get active =>
      activeIndex >= 0 && activeIndex < tabs.length ? tabs[activeIndex] : null;

  String get activeSubtitle {
    final a = active;
    if (a == null || root == null) return projectName;
    final rel = relativeTo(dirName(a.path), root!);
    return rel.isEmpty ? projectName : '$projectName/$rel';
  }

  /// Opens [path] as a tab. By default it opens as a *preview*: an
  /// untouched preview tab is replaced by the next opened file, so tabs the
  /// user only looked at never pile up. Editing (or re-opening, or "Keep
  /// open") pins the tab. [preview] = false opens a permanent tab (session
  /// restore).
  Future<EditorTab> openFile(
    String path, {
    int? line,
    int? col,
    bool preview = true,
  }) async {
    var i = tabs.indexWhere((t) => t.path == path);
    if (i == -1) {
      final f = fs!;
      final viewer = mediaViewerFor(path);
      // the untouched preview in front makes room for this file
      final a = active;
      final replace =
          preview && a != null && a.preview && !a.dirty && a.path != path;
      if (viewer != null) {
        // images/videos open in a viewer tab in the editor area, no size cap
        final tab = EditorTab.media(path, viewer)..preview = preview;
        _insertTab(tab, replace);
        i = tabs.indexOf(tab);
      } else {
        final st = await f.stat(path);
        if ((st?.size ?? 0) > 2 * 1024 * 1024) {
          throw FsException('File is larger than 2 MB.');
        }
        if (isBinaryExt(extOf(baseName(path)))) {
          throw FsException('Binary files cannot be opened in the editor.');
        }
        final text = await f.readText(path);
        final tab = EditorTab(
          path,
          // The controller's spanBuilder renders the color decorators:
          // a small swatch beside every #hex / rgb() / hsl() / named color
          // value in the line (VS Code style). Code text stays untouched.
          CodeLineEditingController(
            codeLines: CodeLines.fromText(text),
            options: CodeLineOptions(indentSize: settings.i('tabSize')),
            spanBuilder:
                ({
                  required context,
                  required index,
                  required codeLine,
                  required textSpan,
                  required style,
                }) => ColorSwatchSpanBuilder(style).build(
                  context: context,
                  index: index,
                  codeLine: codeLine,
                  textSpan: textSpan,
                  style: style,
                ),
          ),
          text,
        )..preview = preview;
        // The dirty baseline is what the editor actually shows: re_editor
        // normalises line endings while parsing, so a raw-file baseline
        // made freshly opened files look "edited" right away.
        tab.savedText = tab.controller.text;
        tab.controller.addListener(() => _onEdited(tab));
        _insertTab(tab, replace);
        i = tabs.indexOf(tab);
      }
    } else {
      // re-opening an open file is deliberate: the tab stays
      tabs[i].preview = false;
      _restoreNavWhenShown(tabs[i]);
    }
    _rememberNav(); // the file left behind keeps its position
    activeIndex = i;
    showTermTab = false; // opening a file shows the file, not the terminal
    final tab = tabs[i];
    if (line != null && !tab.isMedia) {
      tab.controller.selection = CodeLineSelection.collapsed(
        index: line,
        offset: col ?? 0,
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        Future<void>.delayed(const Duration(milliseconds: 80), () {
          if (tabs.contains(tab)) tab.controller.makeCursorCenterIfInvisible();
        });
      });
    }
    _saveSession();
    notifyListeners();
    return tab;
  }

  /// Adds [tab] to the strip — replacing an untouched preview in front of
  /// it (VSCode's preview-tab behaviour) instead of growing the strip.
  void _insertTab(EditorTab tab, bool replaceActive) {
    if (replaceActive && activeIndex >= 0 && activeIndex < tabs.length) {
      tabs.removeAt(activeIndex).dispose();
      tabs.insert(activeIndex, tab);
    } else {
      tabs.add(tab);
    }
  }

  void _onEdited(EditorTab tab) {
    tab._dirtyTimer?.cancel();
    tab._dirtyTimer = Timer(const Duration(milliseconds: 150), () {
      if (!tabs.contains(tab)) return;
      if (settings.b('previewLive')) _preview?.bump();
      final d = tab.controller.text != tab.savedText;
      if (d) tab.preview = false; // typed in: it stays, like a real tab
      if (d != tab.dirty) {
        tab.dirty = d;
        notifyListeners();
      }
      // debounce the stash: every keystroke would hammer SharedPreferences
      _stashTimer?.cancel();
      _stashTimer = Timer(const Duration(seconds: 2), _stashBuffers);
    });
    if (settings.b('autoSave')) {
      tab.autosave?.cancel();
      tab.autosave = Timer(const Duration(milliseconds: 800), () {
        if (tabs.contains(tab) && tab.controller.text != tab.savedText)
          saveTab(tab);
      });
    }
  }

  /// Pins a preview tab ("Keep open"): it stops making room for the next
  /// opened file.
  void pinTab(EditorTab tab) {
    if (!tab.preview) return;
    tab.preview = false;
    _saveSession();
    notifyListeners();
  }

  void setActive(int i) {
    if (i < 0 || i >= tabs.length) return;
    // tapping the already-active file tab while the terminal is on screen
    // switches back to the file — the early return would trap the view
    if (i == activeIndex && !showTermTab) return;
    _rememberNav(); // leaving this file: keep where the user was
    activeIndex = i;
    showTermTab = false; // tapping a file tab leaves the terminal view
    _saveSession();
    notifyListeners();
  }

  /// Applies a tab's saved navigation after its editor mounts: cursor
  /// to its line, scroll to the first visible line it had. Post-frame
  /// because the editor's scroll controller only exists once built.
  void _restoreNavWhenShown(EditorTab tab) {
    if (tab.isMedia) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!tabs.contains(tab)) return;
      final sel = tab.controller.selection;
      final collapsed = sel.baseIndex == sel.extentIndex &&
          sel.base.offset == sel.extent.offset;
      // only move the cursor when it still sits at the file start (a
      // stale default): an explicit selection (find, go-to-line, tap)
      // must win over the remembered nav
      final untouched = collapsed && sel.baseIndex == 0 && sel.base.offset == 0;
      final nav = tab.nav;
      if (untouched && (nav.line > 0 || nav.col > 0)) {
        tab.controller.selection = CodeLineSelection.collapsed(
          index: nav.line,
          offset: nav.col,
        );
      }
      final sc = CodeScroll.of(tab.path);
      if (sc != null && sc.hasClients && nav.scroll > 0) {
        final max = sc.position.maxScrollExtent;
        if (max > 0) sc.position.jumpTo(nav.scroll.clamp(0, max));
      }
    });
  }

  /// Snapshots the active tab's cursor + scroll into [EditorTab.nav] —
  /// called whenever the active file changes or the session saves.
  void _rememberNav() {
    final a = active;
    if (a == null || a.isMedia) return;
    final sel = a.controller.selection;
    a.nav.line = sel.baseIndex;
    a.nav.col = sel.base.offset;
    final sc = CodeScroll.of(a.path);
    if (sc != null && sc.hasClients) a.nav.scroll = sc.offset;
  }


  void closeTab(int i) {
    if (i < 0 || i >= tabs.length) return;
    final t = tabs.removeAt(i);
    t.dispose();
    if (tabs.isEmpty) {
      activeIndex = -1;
    } else if (activeIndex >= i) {
      activeIndex = (activeIndex - 1).clamp(0, tabs.length - 1).toInt();
    }
    _saveSession();
    notifyListeners();
  }

  void closeOthers(int keep) {
    final k = tabs[keep];
    for (final t in tabs.where((t) => t != k)) {
      t.dispose();
    }
    tabs
      ..clear()
      ..add(k);
    activeIndex = 0;
    _saveSession();
    notifyListeners();
  }

  void closeAllTabs() {
    for (final t in tabs) {
      t.dispose();
    }
    tabs.clear();
    activeIndex = -1;
    _saveSession();
    notifyListeners();
  }

  void closeTabsUnder(String path) {
    for (var i = tabs.length - 1; i >= 0; i--) {
      if (isInside(tabs[i].path, path)) closeTab(i);
    }
  }

  Future<void> saveTab(EditorTab tab) async {
    if (tab.isMedia) return; // nothing to save in a viewer tab
    var text = tab.controller.text;
    if (settings.b('formatOnSave') && tab.ext == 'dart') {
      text = reindent(text, tab: settings.i('tabSize'));
    }
    if (settings.b('trimTrailing')) {
      text = text
          .split('\n')
          .map((l) => l.replaceFirst(RegExp(r'[ \t]+$'), ''))
          .join('\n');
    }
    if (settings.b('finalNewline') && text.isNotEmpty && !text.endsWith('\n')) {
      text = '$text\n';
    }
    await fs!.writeText(tab.path, text);
    if (text != tab.controller.text) tab.controller.text = text;
    tab.savedText = text;
    tab.dirty = false;
    _stashTimer?.cancel();
    _stashBuffers(); // saved: the stash entry for this file is dropped
    _preview?.bump();
    // The app config, edited in place: saving applies it immediately
    if (tab.path == appConfigPath) await reloadConfig();
    notifyListeners();
  }

  Future<void> saveAll() async {
    for (final t in tabs.where((t) => t.dirty).toList()) {
      await saveTab(t);
    }
  }

  // ---------------------------------------------------------------- file operations
  FileClipboard? clip;

  Future<String> uniqueName(
    String dir,
    String name, {
    bool copySuffix = false,
  }) => _uniqueNameIn(fs!, dir, name, copySuffix: copySuffix);

  Future<String> _uniqueNameIn(
    FileService f,
    String dir,
    String name, {
    bool copySuffix = false,
  }) async {
    var candidate = name;
    if (!copySuffix && !await f.exists(joinPath(dir, candidate)))
      return candidate;
    final stem = stemOf(name);
    final ext = extOf(name);
    final dot = ext.isEmpty ? '' : '.$ext';
    var n = 1;
    do {
      candidate = n == 1 ? '$stem copy$dot' : '$stem copy $n$dot';
      n++;
    } while (await f.exists(joinPath(dir, candidate)));
    return candidate;
  }

  Future<String> createFile(String dir, String name) async {
    final path = joinPath(dir, name);
    if (await fs!.exists(path)) throw FsException('$name already exists.');
    await fs!.createFile(path);
    expanded.add(dir);
    await refresh(dir);
    return path;
  }

  Future<void> createFolder(String dir, String name) async {
    final path = joinPath(dir, name);
    if (await fs!.exists(path)) throw FsException('$name already exists.');
    await fs!.createDir(path);
    expanded.add(dir);
    await refresh(dir);
  }

  Future<void> rename(String path, String newName) async {
    final target = joinPath(dirName(path), newName);
    if (await fs!.exists(target)) throw FsException('$newName already exists.');
    await fs!.rename(path, target);
    closeTabsUnder(path);
    if (expanded.remove(path)) expanded.add(target);
    _dirs.removeWhere((k, _) => isInside(k, path));
    await refresh(dirName(path));
  }

  Future<void> deletePath(String path) async {
    await fs!.delete(path);
    closeTabsUnder(path);
    expanded.removeWhere((e) => isInside(e, path));
    _dirs.removeWhere((k, _) => isInside(k, path));
    await refresh(dirName(path));
  }

  Future<void> duplicate(String path) async {
    final dir = dirName(path);
    final name = await uniqueName(dir, baseName(path), copySuffix: true);
    final dest = joinPath(dir, name);
    await fs!.copy(path, dest);
    _dirs.removeWhere((k, _) => k == dest);
    await refresh(dir);
  }

  void copyToClipboard(List<String> paths, {required bool cut}) {
    clip = FileClipboard(List.of(paths), cut, fs!);
    notifyListeners();
  }

  /// Drops clipboard entries whose source is gone (deleted or moved by
  /// anything since the copy/cut). Called before a paste resolves names,
  /// so one stale path can not abort the whole paste with a thrown stat.
  Future<void> pruneClipboard() async {
    final c = clip;
    if (c == null) return;
    final alive = <String>[];
    for (final p in c.paths) {
      if (await c.service.exists(p)) alive.add(p);
    }
    if (alive.length != c.paths.length) {
      if (alive.isEmpty) {
        clip = null;
      } else {
        clip = FileClipboard(alive, c.cut, c.service);
      }
      notifyListeners();
    }
  }

  /// True while [path] sits on the clipboard from a cut — lists dim it so
  /// the state stays visible after the sheet closed.
  bool isCut(String path) => clip?.cut == true && clip!.paths.contains(path);

  Future<int> paste(String dir) => _pasteInto(fs!, dir);

  /// Pastes the clipboard into an arbitrary service — the file manager uses
  /// this to move files between internal storage, FTP/SFTP and the Ubuntu
  /// container in both directions.
  Future<int> pasteInto(FileService to, String dir) => _pasteInto(to, dir);

  Future<int> _pasteInto(FileService to, String dir) async {
    await pruneClipboard();
    final c = clip;
    if (c == null) return 0;
    final inProject = identical(to, fs);
    final done = <String>[]; // sources fully handled, for clipboard cleanup
    final failed = <String, Object>{}; // what broke and why (toast later)
    var n = 0;
    for (final p in c.paths) {
      if (c.cut && isInside(dir, p)) {
        // a folder can not move into itself - skip it, keep pasting the rest
        failed[p] = FsException('Cannot move a folder into itself.');
        continue;
      }
      // a cut into the folder the items already live in is a no-op, not a
      // rename to "name copy"
      if (c.cut && identical(c.service, to) && dirName(p) == dir) {
        done.add(p);
        n++;
        continue;
      }
      try {
        final name = await _uniqueNameIn(to, dir, baseName(p));
        final dest = joinPath(dir, name);
        final same = identical(c.service, to);
        if (c.cut) {
          if (same) {
            await to.move(p, dest);
            if (inProject) closeTabsUnder(p);
          } else {
            // copy first, delete only on success - a failed transfer must
            // never destroy the source halfway
            await copyAcross(c.service, p, to, dest);
            await c.service.delete(p);
          }
        } else if (same) {
          await to.copy(p, dest);
        } else {
          await copyAcross(c.service, p, to, dest);
        }
        done.add(p);
        n++;
      } on FsException catch (err) {
        failed[p] = err;
      }
    }
    if (failed.isNotEmpty) {
      throw FsException(
        '${n == 0 ? 'Nothing' : '$n of ${c.paths.length} items'} pasted. '
        '${failed.values.first}',
      );
    }
    if (c.cut) {
      // keep the sources that failed on the clipboard; drop the pasted ones
      clip = failed.isEmpty
          ? null
          : FileClipboard(failed.keys.toList(), true, c.service);
      if (identical(c.service, fs)) {
        for (final p in done) {
          _dirs.removeWhere((k, _) => isInside(k, p));
          await refresh(dirName(p));
        }
      }
    } else if (failed.isEmpty) {
      // a copy is consumed by pasting: the paste buttons everywhere
      // (manager bar, tree menus) disappear with it
      clip = null;
    }
    if (inProject) {
      expanded.add(dir);
      await refresh(dir);
    }
    return n;
  }

  /// Copy files picked from another storage into [destDir] of the project.
  Future<int> importPaths(
    FileService from,
    List<String> paths,
    String destDir,
  ) async {
    var n = 0;
    for (final p in paths) {
      final name = await uniqueName(destDir, baseName(p));
      await copyAcross(from, p, fs!, joinPath(destDir, name));
      n++;
    }
    expanded.add(destDir);
    await refresh(destDir);
    return n;
  }

  // ---------------------------------------------------------------- search & index
  bool searching = false;
  List<SearchHit> hits = const [];
  int _searchToken = 0;

  Future<void> _walk(
    String dir,
    Future<bool> Function(FsEntry) visit,
    bool Function() cancelled,
  ) async {
    if (cancelled()) return;
    List<FsEntry> items;
    try {
      items = await fs!.list(dir);
    } catch (_) {
      return;
    }
    items.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    for (final e in items) {
      if (cancelled()) return;
      if (e.isDir) {
        if (_ignoredDirs.contains(e.name)) continue;
        await _walk(e.path, visit, cancelled);
      } else if (!await visit(e)) {
        return;
      }
    }
  }

  Future<void> searchProject(
    String query, {
    bool caseSensitive = false,
    bool regex = false,
  }) async {
    final token = ++_searchToken;
    if (!hasProject || query.isEmpty) {
      hits = const [];
      searching = false;
      notifyListeners();
      return;
    }
    RegExp? re;
    try {
      re = RegExp(
        regex ? query : RegExp.escape(query),
        caseSensitive: caseSensitive,
      );
    } catch (_) {
      hits = const [];
      searching = false;
      notifyListeners();
      return;
    }
    searching = true;
    final found = <SearchHit>[];
    hits = found;
    notifyListeners();
    var scanned = 0;
    await _walk(root!, (e) async {
      if (isBinaryExt(extOf(e.name)) || (e.size ?? 0) > 1024 * 1024)
        return true;
      String text;
      final open = tabs.where((t) => t.path == e.path);
      try {
        text = open.isNotEmpty
            ? open.first.controller.text
            : await fs!.readText(e.path);
      } catch (_) {
        return true;
      }
      final lines = text.split('\n');
      for (var i = 0; i < lines.length; i++) {
        final m = re!.firstMatch(lines[i]);
        if (m != null) {
          found.add(SearchHit(e.path, i, m.start, lines[i].trim()));
          if (found.length >= 300) return false;
        }
      }
      if (++scanned % 20 == 0) {
        hits = List.of(found);
        notifyListeners();
        await Future<void>.delayed(Duration.zero);
      }
      return true;
    }, () => token != _searchToken);
    if (token == _searchToken) {
      hits = List.of(found);
      searching = false;
      notifyListeners();
    }
  }

  void clearSearch() {
    _searchToken++;
    hits = const [];
    searching = false;
    notifyListeners();
  }

  Future<List<String>> allFiles() async {
    if (_fileIndex != null) return _fileIndex!;
    final out = <String>[];
    if (hasProject) {
      await _walk(root!, (e) async {
        out.add(e.path);
        return out.length < 5000;
      }, () => false);
    }
    return _fileIndex = out;
  }

  // ---------------------------------------------------------------- terminal
  final List<TermSession> terms = [];
  int activeTerm = 0;

  /// The terminal lives as a tab in the editor area, like an open file.
  /// True while the terminal view is shown; hiding it only minimizes — the
  /// shells keep running and die only via their pill's ×, "close all" or a
  /// container reinstall.
  bool showTermTab = false;

  /// True while the terminal is on screen.
  bool get termVisible => showTermTab;

  int _termCounter = 0;

  /// cwd each session was started in, for the restore (session → folder).
  final Map<TermSession, String?> _termCwds = {};

  /// True while a newTerminal() is in flight (its await happens before the
  /// session joins [terms]). Guards the "first open" race: the view mount
  /// used to see terms.isEmpty and started a SECOND shell next to the one
  /// toggleTerminal had already started but not yet added.
  bool _termStarting = false;

  /// The in-flight guard above, exposed for the view's mount check.
  bool get termStarting => _termStarting;

  TermSession? get currentTerm =>
      activeTerm >= 0 && activeTerm < terms.length ? terms[activeTerm] : null;

  /// The Ubuntu container the terminal runs in.
  UbuntuService get ubuntu => UbuntuService.instance;

  /// Creates a terminal session inside the Ubuntu container. [cwd] is the
  /// host folder to start in (a tree folder via "Open in Terminal", or none
  /// for the container's default working directory). Returns null while
  /// Ubuntu is not set up yet — the terminal then shows the installer.
  Future<TermSession?> newTerminal({
    String? cwd,
    bool showWelcome = true,
  }) async {
    if (!ubuntu.ready) return null;
    if (_termStarting) return null;
    _termStarting = true;
    try {
      return await _startSession(cwd: cwd, showWelcome: showWelcome);
    } finally {
      _termStarting = false;
    }
  }

  Future<TermSession?> _startSession({
    String? cwd,
    required bool showWelcome,
  }) async {
    await ubuntu.ensureAndroidGroups();
    ubuntu.ensureStorageLinks();
    final t = TermSession(
      '${++_termCounter}',
      label: 'bash',
      maxLines: settings.i('termScrollback').clamp(500, 10000).toInt(),
    );
    _termCwds[t] = cwd;
    t.terminal.wordWrapMode = settings.b('termWordWrap');
    t.start(
      argv: ubuntu.launchArgs(cwd: cwd),
      cwd: Directory(cwd ?? ubuntu.home).existsSync()
          ? (cwd ?? ubuntu.home)
          : ubuntu.home,
      env: ubuntu.prootEnv(),
    );
    // The welcome text prints on explicitly requested shells only; the
    // plain "Terminal" open starts at a bare prompt, no banner.
    if (showWelcome) t.terminal.write(ubuntu.welcome);
    t.addListener(_onTermChanged);
    terms.add(t);
    activeTerm = terms.length - 1;
    notifyListeners();
    _syncKeepAlive();
    _saveTermSessions();
    return t;
  }

  void _onTermChanged() {
    notifyListeners();
    if (terms.isNotEmpty && !terms.any((t) => t.alive)) {
      _syncKeepAlive(); // last shell died: drop the keep-alive notification
    }
    _scheduleTermSave(); // debounced: terminal output arrives in bursts
  }

  /// Snapshots of the live sessions (scrollback text + their number), so
  /// the tabs come back with their content after the app was killed.
  /// Structural changes save at once; plain output is debounced below —
  /// a JSON encode per keystroke would hammer SharedPreferences.
  void _saveTermSessions() {
    _termSaveTimer?.cancel();
    if (terms.isEmpty) {
      if (prefs.getKeys().contains('termSessions')) prefs.remove('termSessions');
      return;
    }
    prefs.setString(
      'termSessions',
      jsonEncode([
        for (final t in terms)
          {'n': t.title, 's': t.snapshot(), 'c': _termCwdOf(t)},
      ]),
    );
  }

  void _scheduleTermSave() {
    _termSaveTimer?.cancel();
    _termSaveTimer = Timer(const Duration(seconds: 2), _saveTermSessions);
  }

  Timer? _termSaveTimer;

  /// The folder a session was started in (null when none): remembered so a
  /// restored shell reopens in the same place. Not knowable after the
  /// fact — tracked at start.
  String? _termCwdOf(TermSession t) => _termCwds[t];

  void _syncKeepAlive() {
    if (realStorage) TermKeepAlive.sync(terms.any((t) => t.alive));
  }

  /// Applies a change of a terminal setting to every live session.
  void _applyTermSetting(String key, Object value) {
    if (key == 'termWordWrap') {
      for (final t in terms) {
        t.terminal.wordWrapMode = value is bool && value;
      }
    }
  }

  /// Kills every session (Ubuntu reinstall wipes the rootfs under them).
  void closeAllTerminals() {
    for (final t in terms) {
      t.dispose();
    }
    terms.clear();
    _termCwds.clear();
    _saveTermSessions();
    activeTerm = 0;
    showTermTab = false;
    _syncKeepAlive();
    notifyListeners();
  }

  void closeTerminalTab(int i) {
    if (i < 0 || i >= terms.length) return;
    final gone = terms.removeAt(i);
    _termCwds.remove(gone);
    gone.dispose();
    _saveTermSessions();
    activeTerm = terms.isEmpty
        ? 0
        : activeTerm.clamp(0, terms.length - 1).toInt();
    if (terms.isEmpty) {
      showTermTab = false;
    }
    _syncKeepAlive();
    notifyListeners();
  }

  void setActiveTerm(int i) {
    activeTerm = i;
    showTermTab = true;
    notifyListeners();
  }

  /// Shows the terminal; closing it only hides the view — the shells keep
  /// running (and the keep-alive notification keeps the app process alive in
  /// the background). Sessions die only through their pill's ×, "close all"
  /// or a container reinstall.
  void toggleTerminal([bool? open]) {
    final on = open ?? !showTermTab;
    if (on && terms.isEmpty) newTerminal(showWelcome: false);
    showTermTab = on;
    notifyListeners();
  }

  /// "Open in Terminal": a new session in [path], a host folder — the tree's
  /// folder, mapped into the container.
  Future<void> openTerminalIn(String path) async {
    await newTerminal(cwd: path);
    showTermTab = true;
    notifyListeners();
  }

  // ---------------------------------------------------------------- git

  /// Branch of the opened folder's repository, for the status bar badge.
  /// Null when the folder is not a repository (or not local storage).
  String? gitBranch;

  void refreshGitBadge() {
    String? b;
    if (root != null && fs is LocalFileService) {
      final r = Repo.discover(root!);
      if (r != null && r.hasCommits) b = r.currentBranch;
    }
    if (b != gitBranch) {
      gitBranch = b;
      notifyListeners();
    }
  }

  // ---------------------------------------------------------------- preview
  PreviewServer? _preview;

  static bool canPreview(String path) {
    final e = extOf(baseName(path));
    return const {'html', 'htm', 'svg', 'md', 'markdown'}.contains(e);
  }

  Future<Uint8List?> _previewRead(String path) async {
    final open = tabs.where((t) => t.path == path);
    if (open.isNotEmpty)
      return Uint8List.fromList(utf8.encode(open.first.controller.text));
    try {
      return await fs!.readBytes(path);
    } catch (_) {
      return null;
    }
  }

  /// Starts the local server (once per project) and returns the URL of [path].
  Future<String> previewUrl(String path, AppColors colors) async {
    var p = _preview;
    if (p == null || p.root != root) {
      await p?.stop();
      p = PreviewServer(root: root!, read: _previewRead, colors: colors);
      await p.start();
      _preview = p;
    }
    p.colors = colors;
    final e = extOf(baseName(path));
    return p.urlFor(path, markdown: e == 'md' || e == 'markdown');
  }

  // ---------------------------------------------------------------- onboarding
  bool get onboarded => prefs.getBool('onboarded') ?? false;

  void finishOnboarding() {
    prefs.setBool('onboarded', true);
    notifyListeners();
  }

  // ---------------------------------------------------------------- session
  void _saveSession() {
    if (fs == null || root == null) {
      prefs.remove('session');
      return;
    }
    _saveWorkspace(); // per-folder tab state stays current with every change
    prefs.setString(
      'session',
      jsonEncode({
        's': fs!.id,
        'r': root,
        'a': activeIndex,
        // only tabs that earned their place: previews were never touched
        't': [
          for (final t in tabs.where((t) => !t.preview && !t.isMedia))
            {
              'p': t.path,
              'c': _cursorOf(t),
              // where the user was: cursor AND scroll, per file
              'n': [t.nav.line, t.nav.col, t.nav.scroll],
              // an unsaved buffer survives the app being killed and the
              // workspace being switched: the text rides along with the
              // session, keyed under the file's path
              if (t.dirty) 'd': t.controller.text,
            },
        ],
        'm': [
          for (final t in tabs.where((t) => !t.preview && t.isMedia))
            t.path,
        ],
        // the terminal view state rides along: whether the terminal was
        // on screen and which session was in front
        'v': showTermTab,
        'ti': activeTerm,
      }),
    );
    _stashBuffers();
  }

  String _cursorOf(EditorTab t) {
    final s = t.controller.selection;
    final collapsed = s.baseIndex == s.extentIndex &&
        s.base.offset == s.extent.offset;
    final i = collapsed ? s.baseIndex : s.extentIndex;
    return '$i:${collapsed ? s.base.offset : s.extent.offset}';
  }

  /// Unsaved buffers of the CURRENT project, stashed per workspace so a
  /// switch away and back loses nothing ("tradeoffs" the user reported).
  void _stashBuffers() {
    if (fs == null || root == null) return;
    final dirty = <String, String>{};
    for (final t in tabs) {
      if (!t.isMedia && t.dirty) dirty[t.path] = t.controller.text;
    }
    final key = 'buffers:${fs!.id}';
    Map<String, dynamic> all;
    if (dirty.isEmpty && prefs.getString(key) == null) return;
    try {
      all = Map<String, dynamic>.from(
        jsonDecode(prefs.getString(key) ?? '{}') as Map,
      );
    } catch (_) {
      all = {};
    }
    // drop the entries of THIS project, keep every other workspace's
    for (final p in tabs.where((t) => !t.isMedia).map((t) => t.path)) {
      all.remove(p);
    }
    all.addAll(dirty);
    prefs.setString(key, jsonEncode(all));
  }

  /// The stashed unsaved buffer for [path], if any, removed from the stash
  /// (it now lives in the open tab again).
  String? _takeStashed(String path) {
    for (final k in prefs.getKeys()) {
      if (!k.startsWith('buffers:')) continue;
      final raw = prefs.getString(k);
      if (raw == null) continue;
      try {
        final m = Map<String, dynamic>.from(jsonDecode(raw) as Map);
        final v = m.remove(path);
        if (v != null) {
          if (m.isEmpty) {
            prefs.remove(k);
          } else {
            prefs.setString(k, jsonEncode(m));
          }
          return v as String;
        }
      } catch (_) {}
    }
    return null;
  }

  /// Brings the terminal tabs back after the app was killed: one fresh
  /// shell per saved session, its scrollback replayed from the snapshot
  /// taken when the app went away (the processes themselves cannot survive
  /// an engine restart — what the last session showed does).
  Future<void> _restoreTerminals() async {
    if (!settings.b('restoreSession') || !ubuntu.ready || terms.isNotEmpty) {
      return;
    }
    final raw = prefs.getString('termSessions');
    if (raw == null) return;
    try {
      final list = jsonDecode(raw) as List;
      for (final e in list.whereType<Map>()) {
        final snap = e['s'] as String? ?? '';
        final t = await _startSession(
          cwd: e['c'] as String?,
          showWelcome: false,
        );
        if (t != null && snap.isNotEmpty) {
          // deferred: the replay waits for the shell's first output (its
          // prompt), so the erase+replay lands on the prompt's line
          // instead of racing it to a random position
          t.restoreAfterFirstOutput(snap);
        }
      }
    } catch (_) {}
  }

  Future<void> restoreSession() async {
    await _restoreTerminals();
    final raw = prefs.getString('session');
    if (raw != null && settings.b('restoreSession')) {
      try {
        final j = jsonDecode(raw) as Map;
        final svc = serviceForId(j['s'] as String);
        final r = j['r'] as String;
        if (svc != null && settings.b('rememberFolder')) {
          // For a remote (FTP/SFTP) last folder, exists() IS the connection
          // check: alive → the session restores; dead or folder gone → the
          // empty state, never a stale half-open project.
          if (await svc.exists(r)) {
            await openProject(svc, r);
            // openProject just restored this workspace's own tab list
            // (the v24 per-workspace store). The legacy session file is
            // the fallback for installs that predate it — re-open its
            // tabs only when the workspace had none saved.
            final hadWorkspaceTabs = tabs.isNotEmpty;
            if (settings.b('rememberFiles') && !hadWorkspaceTabs) {
              // v21 session: full tab descriptors with cursors + buffers
              final files = ((j['t'] as List?) ?? const [])
                  .whereType<Map>()
                  .toList();
              if (files.isNotEmpty) {
                for (final t in files) {
                  final p = t['p'] as String;
                  try {
                    final tab = await openFile(p, preview: false);
                    final stashed = _takeStashed(p);
                    if (stashed != null) {
                      // unsaved edits survived the app being killed:
                      // put them back and keep the tab dirty
                      tab.controller.text = stashed;
                      tab.savedText = await _readOr(stashed, p);
                      tab.dirty = true;
                      _onEdited(tab);
                    }
                    final c = (t['c'] as String?)?.split(':');
                    if (c != null && c.length == 2) {
                      tab.controller.selection = CodeLineSelection.collapsed(
                        index: int.tryParse(c[0]) ?? 0,
                        offset: int.tryParse(c[1]) ?? 0,
                      );
                    }
                    // the saved nav (cursor + scroll) rides along
                    final n = (t['n'] as List?) ?? const [];
                    if (n.length >= 3) {
                      tab.nav = TabNav.of(
                        (n[0] as num?)?.toInt() ?? 0,
                        (n[1] as num?)?.toInt() ?? 0,
                        (n[2] as num?)?.toDouble() ?? 0,
                      );
                    }
                    _restoreNavWhenShown(tab);
                  } catch (_) {}
                }
                // media tabs ride along as plain paths
                for (final p in ((j['m'] as List?) ?? const [])
                    .whereType<String>()) {
                  try {
                    await openFile(p, preview: false);
                  } catch (_) {}
                }
              } else {
                // older session: plain path list
                final paths = (j['t'] as List).cast<String>();
                for (final p in paths) {
                  try {
                    await openFile(p, preview: false);
                  } catch (_) {}
                }
              }
              final a = (j['a'] as num?)?.toInt() ?? -1;
              if (a >= 0 && a < tabs.length) setActive(a);
              final v = j['v'] as bool? ?? false;
              if (v && terms.isNotEmpty) toggleTerminal(true);
            }
            return;
          }
        }
      } catch (_) {}
    }
    if (!realStorage) {
      final demo = serviceFor(sources.first);
      await openProject(demo, '/demo/hello_app');
      await expandAndOpen('/demo/hello_app/lib/main.dart');
    }
  }

  /// The on-disk text for the restored-dirty baseline, or the stashed text
  /// when the file vanished (still editable, still marked dirty).
  Future<String> _readOr(String stashed, String path) async {
    try {
      if (fs != null && await fs!.exists(path)) return await fs!.readText(path);
    } catch (_) {}
    return stashed;
  }

  Future<void> expandAndOpen(String path) async {
    if (root != null) {
      var d = dirName(path);
      final chain = <String>[];
      while (isInside(d, root!) && d != root) {
        chain.insert(0, d);
        d = dirName(d);
      }
      for (final c in chain) {
        expanded.add(c);
        await loadDir(c);
      }
    }
    await openFile(path);
  }

  /// Called when the app goes to the background or is about to die:
  /// flush everything the next launch restores (dirty buffers, terminal
  /// snapshots, the open-tab state) synchronously.
  void persistForShutdown() {
    _stashTimer?.cancel();
    _rememberNav(); // the active file's position survives too
    _stashBuffers();
    _saveSession();
    _saveTermSessions();
  }

  @override
  void dispose() {
    _termSaveTimer?.cancel();
    for (final t in tabs) {
      t.dispose();
    }
    for (final t in terms) {
      t.dispose();
    }
    if (realStorage) TermKeepAlive.sync(false);
    _preview?.stop();
    super.dispose();
  }
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
    : super(notifier: state);

  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  /// Read without subscribing to rebuilds (for callbacks).
  static AppState read(BuildContext context) =>
      (context.getInheritedWidgetOfExactType<AppScope>()!).notifier!;
}
