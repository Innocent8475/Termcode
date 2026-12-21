import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'git_config.dart';
import 'ignore.dart';
import 'index.dart';
import 'objects.dart';
import 'pack.dart';
import 'refs.dart';
import 'transport.dart' as t;

/// High level git operations on a working tree directory.
class Repo {
  Repo._(this.workTree, this.gitDir);

  final String workTree;
  final String gitDir;
  late final ObjStore store = ObjStore(gitDir);
  late final GitRefs refs = GitRefs(gitDir);
  final List<PackReader> _packs = [];

  // ------------------------------------------------------------- discovery

  /// Finds the repo containing [dir] (walks up). Returns null when not a repo.
  static Repo? discover(String dir) {
    var d = dir;
    while (true) {
      if (Directory('$d/.git').existsSync()) return Repo._(d, '$d/.git');
      if (File('$d/.git').existsSync()) {
        // worktree pointer file: "gitdir: /path/.git/worktrees/x"
        final line = File('$d/.git').readAsLinesSync().firstOrNull;
        if (line != null && line.startsWith('gitdir:')) {
          return Repo._(d, line.substring(7).trim());
        }
      }
      final parent = Directory(d).parent.path;
      if (parent == d) return null;
      d = parent;
    }
  }

  static bool isRepo(String dir) => discover(dir) != null;

  static Repo init(String dir, {String defaultBranch = 'main'}) {
    final git = '$dir/.git';
    for (final sub in [
      '$git/objects/info',
      '$git/objects/pack',
      '$git/refs/heads',
      '$git/refs/tags',
      '$git/info',
      '$git/branches',
    ]) {
      Directory(sub).createSync(recursive: true);
    }
    File('$git/HEAD').writeAsStringSync('ref: refs/heads/$defaultBranch\n');
    File('$git/config').writeAsStringSync(
      '[core]\n'
      '\trepositoryformatversion = 0\n'
      '\tfilemode = true\n'
      '\tbare = false\n'
      '\tlogallrefupdates = true\n'
      '\tsymlinks = false\n',
    );
    File('$git/description')
        .writeAsStringSync('Unnamed repository; edit this file.\n');
    File('$git/info/exclude').writeAsStringSync('# TermCode git excludes\n');
    return Repo._(dir, git);
  }

  /// Opens the repo at [dir] without creating anything.
  static Repo open(String dir) {
    final r = discover(dir);
    if (r == null) throw GitError('$dir is not a git repository');
    return r;
  }

  // -------------------------------------------------------------- plumbing

  GitObject? readObject(String sha) {
    final loose = store.readLoose(sha);
    if (loose != null) return loose;
    _ensurePacks();
    for (final p in _packs) {
      if (p.hasObject(sha)) {
        final type = p.objectTypeOf(sha);
        return GitObject(type, p.readObject(sha));
      }
    }
    return null;
  }

  bool hasObject(String sha) {
    if (store.hasLoose(sha)) return true;
    _ensurePacks();
    return _packs.any((p) => p.hasObject(sha));
  }

  String writeObject(GitObject o) {
    store.writeLoose(o);
    return o.sha;
  }

  void _ensurePacks() {
    final dir = Directory('$gitDir/objects/pack');
    final names = <String, PackReader>{};
    if (dir.existsSync()) {
      for (final e in dir.listSync()) {
        final name = e.path.split('/').last;
        if (name.endsWith('.pack')) {
          final base = name.substring(0, name.length - 5);
          final reader = names[base] ??= PackReader(gitDir, base);
          if (reader.hasIdx) _packAddUnique(reader);
        }
      }
    }
    for (final p in _packs) {
      p.attach(store, _packs);
    }
  }

  void _packAddUnique(PackReader r) {
    if (!_packs.any((p) => p.packName == r.packName)) _packs.add(r);
  }

  String? get headSha {
    final sym = refs.headSymbolic;
    if (sym != null) return refs.readRef(sym);
    return refs.headDetachedSha;
  }

  String get currentBranch {
    final sym = refs.headSymbolic;
    if (sym == null) return '(detached)';
    return sym.startsWith('refs/heads/')
        ? sym.substring('refs/heads/'.length)
        : sym;
  }

  bool get hasCommits => headSha != null;

  /// Files of [treeSha] (recursive): path -> (mode, sha).
  Map<String, (String, String)> treeFiles(
    String treeSha, {
    String prefix = '',
  }) {
    final out = <String, (String, String)>{};
    final obj = readObject(treeSha);
    if (obj == null) throw GitError('missing tree $treeSha');
    for (final e in parseTreeBytes(obj.data)) {
      if (e.isSubmodule) continue;
      final path = prefix.isEmpty ? e.name : '$prefix/${e.name}';
      if (e.isDir) {
        out.addAll(treeFiles(e.sha, prefix: path));
      } else {
        out[path] = (e.mode, e.sha);
      }
    }
    return out;
  }

  CommitInfo? commitInfo(String sha) {
    final o = readObject(sha);
    if (o == null) return null;
    return CommitInfo.parse(o.data);
  }

  // ---------------------------------------------------------------- status

  /// Entry point for the UI.
  Future<GitStatus> status({void Function(String)? onProgress}) async {
    final ig = IgnoreMatcher(workTree)..load();
    final headTree = <String, (String, String)>{};
    final head = headSha;
    if (head != null) {
      final c = commitInfo(head);
      if (c != null) headTree.addAll(treeFiles(c.tree));
    }
    final idx = GitIndex(gitDir);
    final work = <String, (String, String, bool)>{}; // path -> mode,sha,deleted
    await _scanWorkTree((path, isDir) {
      if (isDir) return;
      final rel = path;
      if (ig.ignored(rel, false)) return;
      final abs = '$workTree/$rel';
      final st = FileStat.statSync(abs);
      if (st.type == FileSystemEntityType.link) {
        final target = Link(abs).targetSync();
        final sha = store.blobSha(utf8.encode(target));
        work[rel] = ('120000', sha, false);
        return;
      }
      final sha = store.blobSha(File(abs).readAsBytesSync());
      work[rel] = ('100644', sha, false);
    });

    final entries = <GitStatusEntry>[];
    final paths = <String>{
      ...headTree.keys,
      ...idx.entries.map((e) => e.path),
      ...work.keys,
    };
    final sorted = paths.toList()..sort();
    for (final p in sorted) {
      final h = headTree[p];
      final i = idx.find(p);
      final w = work[p];
      var staged = '';
      var worktree = '';
      if (h == null && i != null) {
        staged = 'A';
      } else if (h != null && i == null) {
        staged = 'D';
      } else if (h != null && i != null && h.$2 != i.sha) {
        staged = 'M';
      } else if (h != null && i != null && h.$1 != _normMode(i.mode)) {
        staged = 'M';
      }
      if (i == null && w != null) {
        worktree = h == null
            ? '?'
            : 'U'; // untracked or head-only (index deleted)
      } else if (i != null && w == null) {
        worktree = 'D';
      } else if (i != null && w != null && i.sha != w.$2) {
        worktree = 'M';
      }
      if (staged.isEmpty && worktree.isEmpty) continue;
      entries.add(GitStatusEntry(p, staged, worktree));
    }
    return GitStatus(
      branch: currentBranch,
      entries: entries,
      ahead: 0,
      behind: 0,
    );
  }

  String _normMode(int m) {
    if ((m & 0xF000) == 0xA000) return '120000';
    if ((m & 0x49) != 0) return '100755';
    return '100644';
  }

  /// Walks the work tree, calling [visit] with (relPath, isDir). Skips .git.
  Future<void> _scanWorkTree(
    FutureOr<void> Function(String rel, bool isDir) visit,
  ) async {
    final root = Directory(workTree);
    if (!root.existsSync()) return;
    final stack = <String>[''];
    while (stack.isNotEmpty) {
      final rel = stack.removeLast();
      final dir = rel.isEmpty ? root : Directory('$workTree/$rel');
      List<FileSystemEntity> items;
      try {
        items = dir.listSync(followLinks: false);
      } catch (_) {
        continue;
      }
      for (final e in items) {
        final name = e.path.split('/').last;
        if (name == '.git') continue;
        final childRel = rel.isEmpty ? name : '$rel/$name';
        final st = e.statSync();
        if (st.type == FileSystemEntityType.directory) {
          await visit(childRel, true);
          stack.add(childRel);
        } else if (st.type == FileSystemEntityType.file ||
            st.type == FileSystemEntityType.link) {
          await visit(childRel, false);
        }
      }
    }
  }

  // ---------------------------------------------------------------- staging

  /// Stages paths ('.' = everything not ignored).
  Future<void> add(List<String> paths) async {
    final ig = IgnoreMatcher(workTree)..load();
    final idx = GitIndex(gitDir);
    final all = paths.length == 1 && (paths[0] == '.' || paths[0] == './');

    Future<void> addFile(String rel, {bool force = false}) async {
      if (!force && ig.ignored(rel, false)) return;
      final abs = '$workTree/$rel';
      final st = FileStat.statSync(abs);
      if (st.type == FileSystemEntityType.link) {
        final target = utf8.encode(Link(abs).targetSync());
        final sha = store.blobSha(target);
        store.writeBlobBytes(target);
        idx.upsert(IndexEntry.synthetic(rel, sha, 0xA000));
        return;
      }
      final bytes = File(abs).readAsBytesSync();
      final sha = store.blobSha(bytes);
      store.writeBlobBytes(bytes);
      final mode = (st.mode & 0x49) != 0 ? 0x81ED : 0x81A4;
      idx.upsert(IndexEntry.fromFile(abs, rel, sha, mode));
    }

    if (all) {
      await _scanWorkTree((rel, isDir) async {
        if (!isDir && !ig.ignored(rel, false)) await addFile(rel);
      });
    } else {
      for (final p in paths) {
        final abs = '$workTree/$p';
        if (FileSystemEntity.isDirectorySync(abs)) {
          final dir = Directory(abs);
          for (final e in dir.listSync(recursive: true, followLinks: false)) {
            final st = e.statSync();
            if (st.type == FileSystemEntityType.file) {
              final rel = e.path.substring(workTree.length + 1);
              await addFile(rel);
            }
          }
        } else if (FileSystemEntity.isFileSync(abs)) {
          await addFile(p);
        }
      }
    }
    idx.save();
  }

  /// Unstages paths (reset index entries to HEAD, or removes when untracked in HEAD).
  Future<void> unstage(List<String> paths) async {
    final idx = GitIndex(gitDir);
    final head = headSha;
    final headTree = <String, (String, String)>{};
    if (head != null) {
      final c = commitInfo(head);
      if (c != null) headTree.addAll(treeFiles(c.tree));
    }
    final all = paths.length == 1 && (paths[0] == '.' || paths[0] == './');
    for (final p in idx.entries.toList()) {
      if (!all && !paths.any((x) => p.path == x || p.path.startsWith('$x/')))
        continue;
      final h = headTree[p.path];
      if (h == null) {
        idx.removePath(p.path);
      } else {
        final abs = '$workTree/${p.path}';
        if (h.$1 == '120000') {
          idx.upsert(IndexEntry.synthetic(p.path, h.$2, 0xA000));
        } else if (File(abs).existsSync()) {
          idx.upsert(
            IndexEntry.fromFile(
              abs,
              p.path,
              h.$2,
              h.$1 == '100755' ? 0x81ED : 0x81A4,
            ),
          );
        } else {
          idx.upsert(
            IndexEntry.synthetic(
              p.path,
              h.$2,
              h.$1 == '100755' ? 0x81ED : 0x81A4,
            ),
          );
        }
      }
    }
    idx.save();
  }

  /// Restores files from the index (discard worktree changes).
  Future<void> discard(List<String> paths) async {
    final idx = GitIndex(gitDir);
    for (final p in paths) {
      final e = idx.find(p);
      if (e == null) continue;
      await _writeBlobToWork(e.sha, p, e.mode);
    }
  }

  Future<void> _writeBlobToWork(String sha, String rel, int mode) async {
    final obj = readObject(sha);
    if (obj == null) throw GitError('missing blob $sha');
    final abs = '$workTree/$rel';
    File(abs).parent.createSync(recursive: true);
    if ((mode & 0xF000) == 0xA000) {
      try {
        final link = Link(abs);
        if (link.existsSync()) link.deleteSync();
        link.createSync(utf8.decode(obj.data), recursive: false);
      } catch (_) {
        File(abs).writeAsBytesSync(obj.data, flush: true);
      }
    } else {
      await File(abs).writeAsBytes(obj.data, flush: true);
    }
  }

  // ---------------------------------------------------------------- commits

  String commit(String message, {required GitIdent author}) {
    final idx = GitIndex(gitDir);
    if (idx.entries.isEmpty)
      throw GitError('Nothing staged. Stage changes first.');
    final tree = _writeTreeFromIndex(idx);
    final parent = headSha;
    if (parent != null) {
      final pc = commitInfo(parent);
      if (pc != null && pc.tree == tree) {
        throw GitError('Nothing to commit (staged tree matches HEAD).');
      }
    }
    final c = GitObject(
      'commit',
      buildCommitBytes(
        tree: tree,
        parents: parent == null ? const [] : [parent],
        author: author,
        committer: author,
        message: message,
      ),
    );
    writeObject(c);
    final branch = refs.headSymbolic ?? 'refs/heads/detached';
    refs.writeRef(branch, c.sha);
    return c.sha;
  }

  String _writeTreeFromIndex(GitIndex idx) {
    // build nested trees from flat index paths
    List<TreeEntry> buildTree(Map<String, dynamic> node) {
      final entries = <TreeEntry>[];
      final keys = node.keys.toList()..sort();
      for (final k in keys) {
        final v = node[k];
        if (v is IndexEntry) {
          var mode = v.mode;
          if ((mode & 0xF000) == 0xA000) {
            // keep
          } else {
            mode = (mode & 0x49) != 0 ? 0x81ED : 0x81A4;
          }
          entries.add(
            TreeEntry(mode.toRadixString(8).padLeft(6, '0'), k, v.sha),
          );
        } else {
          final sub = buildTree(v as Map<String, dynamic>);
          final data = buildTreeBytes(sub);
          final treeObj = GitObject('tree', data);
          writeObject(treeObj);
          entries.add(TreeEntry('40000', k, treeObj.sha));
        }
      }
      return entries;
    }

    final root = <String, dynamic>{};
    for (final e in idx.entries) {
      final parts = e.path.split('/');
      var node = root;
      for (var i = 0; i < parts.length - 1; i++) {
        node = node.putIfAbsent(
          parts[i],
          () => <String, dynamic>{},
        ) as Map<String, dynamic>;
      }
      node[parts.last] = e;
    }
    final entries = buildTree(root);
    final data = buildTreeBytes(entries);
    final treeObj = GitObject('tree', data);
    writeObject(treeObj);
    return treeObj.sha;
  }

  List<LogEntry> log({int limit = 200, String? from}) {
    var sha = from ?? headSha;
    final out = <LogEntry>[];
    final seen = <String>{};
    while (sha != null && out.length < limit && seen.add(sha)) {
      final c = commitInfo(sha);
      if (c == null) break;
      out.add(LogEntry(sha, c));
      sha = c.parents.isEmpty ? null : c.parents.first;
    }
    return out;
  }

  // ---------------------------------------------------------------- branches

  Map<String, String> branches() => refs.branches();

  /// Creates branch [name]; [switchTo] also moves HEAD (like git checkout -b).
  void createBranch(String name, {String? from, bool switchTo = true}) {
    final sha = from ?? headSha;
    if (sha == null) throw GitError('No commit to branch from.');
    refs.writeRef('refs/heads/$name', sha);
    if (switchTo) refs.setHeadBranch(name);
  }

  Future<void> checkoutBranch(String name) async {
    final sha = refs.readRef('refs/heads/$name');
    if (sha == null) throw GitError('Branch $name does not exist.');
    // refuse when the work tree has staged or unstaged changes
    final st = statusSync();
    if (st.entries.any(
      (e) => e.staged.isNotEmpty || e.worktree == 'M' || e.worktree == 'D',
    )) {
      throw GitError(
        'You have uncommitted changes. Commit or discard them first.',
      );
    }
    await _checkoutCommit(sha, branch: name);
  }

  /// Synchronous status snapshot (hashes every file, see [status]).
  GitStatus statusSync() {
    final ig = IgnoreMatcher(workTree)..load();
    final headTree = <String, (String, String)>{};
    final head = headSha;
    if (head != null) {
      final c = commitInfo(head);
      if (c != null) headTree.addAll(treeFiles(c.tree));
    }
    final idx = GitIndex(gitDir);
    final work = <String, (String, String)>{};
    _scanWorkTreeSync((rel, isDir) {
      if (isDir) return;
      if (ig.ignored(rel, false)) return;
      final abs = '$workTree/$rel';
      try {
        final s = FileStat.statSync(abs);
        if (s.type == FileSystemEntityType.link) {
          work[rel] = (
            '120000',
            store.blobSha(utf8.encode(Link(abs).targetSync())),
          );
        } else {
          work[rel] = ('100644', store.blobSha(File(abs).readAsBytesSync()));
        }
      } catch (_) {}
    });
    final entries = <GitStatusEntry>[];
    final paths = <String>{
      ...headTree.keys,
      ...idx.entries.map((e) => e.path),
      ...work.keys,
    };
    final sorted = paths.toList()..sort();
    for (final p in sorted) {
      final h = headTree[p];
      final i = idx.find(p);
      final w = work[p];
      var staged = '';
      var worktree = '';
      if (h == null && i != null) {
        staged = 'A';
      } else if (h != null && i == null) {
        staged = 'D';
      } else if (h != null && i != null && h.$2 != i.sha) {
        staged = 'M';
      }
      if (i == null && w != null) {
        worktree = h == null ? '?' : 'U';
      } else if (i != null && w == null) {
        worktree = 'D';
      } else if (i != null && w != null && i.sha != w.$2) {
        worktree = 'M';
      }
      if (staged.isEmpty && worktree.isEmpty) continue;
      entries.add(GitStatusEntry(p, staged, worktree));
    }
    return GitStatus(
      branch: currentBranch,
      entries: entries,
      ahead: 0,
      behind: 0,
    );
  }

  void _scanWorkTreeSync(void Function(String rel, bool isDir) visit) {
    final root = Directory(workTree);
    if (!root.existsSync()) return;
    final stack = <String>[''];
    while (stack.isNotEmpty) {
      final rel = stack.removeLast();
      final dir = rel.isEmpty ? root : Directory('$workTree/$rel');
      List<FileSystemEntity> items;
      try {
        items = dir.listSync(followLinks: false);
      } catch (_) {
        continue;
      }
      for (final e in items) {
        final name = e.path.split('/').last;
        if (name == '.git') continue;
        final childRel = rel.isEmpty ? name : '$rel/$name';
        final st = e.statSync();
        if (st.type == FileSystemEntityType.directory) {
          visit(childRel, true);
          stack.add(childRel);
        } else if (st.type == FileSystemEntityType.file ||
            st.type == FileSystemEntityType.link) {
          visit(childRel, false);
        }
      }
    }
  }

  /// Materializes [commitSha] in the work tree and resets the index.
  Future<void> _checkoutCommit(String commitSha, {String? branch}) async {
    final c = commitInfo(commitSha);
    if (c == null) throw GitError('missing commit $commitSha');
    final target = treeFiles(c.tree);
    final idx = GitIndex(gitDir);
    // remove files tracked but absent in target
    for (final e in idx.entries) {
      if (!target.containsKey(e.path)) {
        final abs = '$workTree/${e.path}';
        final f = File(abs);
        if (f.existsSync()) f.deleteSync();
      }
    }
    idx.clear();
    for (final p in target.keys) {
      final (mode, sha) = target[p]!;
      await _writeBlobToWork(sha, p, int.parse(mode, radix: 8));
      final abs = '$workTree/$p';
      if (mode == '120000') {
        idx.upsert(IndexEntry.synthetic(p, sha, 0xA000));
      } else if (File(abs).existsSync()) {
        idx.upsert(
          IndexEntry.fromFile(abs, p, sha, mode == '100755' ? 0x81ED : 0x81A4),
        );
      } else {
        idx.upsert(
          IndexEntry.synthetic(p, sha, mode == '100755' ? 0x81ED : 0x81A4),
        );
      }
    }
    idx.save();
    if (branch != null) {
      refs.writeRef('refs/heads/$branch', commitSha);
      refs.setHeadBranch(branch);
    } else {
      refs.setHeadDetached(commitSha);
    }
  }

  // ---------------------------------------------------------------- remotes

  GitConfig get config => GitConfig.load('$gitDir/config');

  String? remoteUrl(String remote) => config.get('remote.$remote.url');

  void remoteAdd(String url, {String remote = 'origin'}) {
    final c = config;
    c.set('remote "$remote"', 'url', url);
    c.set('remote "$remote"', 'fetch', '+refs/heads/*:refs/remotes/$remote/*');
    c.save();
  }

  // ---------------------------------------------------------------- network

  /// Fetches [remote] into refs/remotes. Returns the fetched refs.
  Future<Map<String, String>> fetch(
    String remote, {
    t.GitAuth? auth,
    void Function(String)? onProgress,
  }) async {
    final url = remoteUrl(remote);
    if (url == null) throw GitError('No remote "$remote" configured.');
    final parsed = t.GitUrl.parse(url, auth: auth);
    final session = t.GitSession.open(parsed);
    try {
      onProgress?.call('Connecting…');
      final adv = await session.startUploadPack();
      if (adv.refs.isEmpty)
        throw GitError('Remote has no refs (empty repository?).');
      final caps = <String>{'agent=TermCode/1.0'};
      if (adv.capabilities.contains('ofs-delta')) caps.add('ofs-delta');

      final wants = <String>{};
      for (final r in adv.refs) {
        if (r.name.startsWith('refs/heads/')) wants.add(r.sha);
      }
      final headRef = adv.head;
      if (headRef != null) wants.add(headRef);

      final b = BytesBuilder(copy: false);
      var first = true;
      for (final w in wants) {
        b.add(t.pktLine('want $w${first ? ' ${caps.join(' ')}' : ''}\n'));
        first = false;
      }
      b.add(Uint8List.fromList(t.kFlushPkt.codeUnits));
      // tell the server what we already have (recent commits)
      if (hasCommits) {
        for (final l in log(limit: 32)) {
          b.add(t.pktLine('have ${l.sha}\n'));
        }
      }
      b.add(t.pktLine('done\n'));
      onProgress?.call('Downloading repository…');
      final res = await session.send(b.takeBytes());
      final (_, pack) = t.splitFetchResponse(res);
      if (pack.length > 12) {
        onProgress?.call('Unpacking ${pack.length ~/ 1024} KB…');
        indexPack(
          gitDir,
          pack,
          externalBase: (sha) => readObject(sha)?.data,
          externalType: (sha) => readObject(sha)?.type,
        );
        _packs.clear();
        _ensurePacks();
      }
      // update remote tracking refs
      final updated = <String, String>{};
      for (final r in adv.refs) {
        if (!r.name.startsWith('refs/heads/')) continue;
        refs.writeRef(
          'refs/remotes/$remote/${r.name.substring('refs/heads/'.length)}',
          r.sha,
        );
        updated[r.name] = r.sha;
      }
      final head = adv.head;
      if (head != null) refs.writeRef('refs/remotes/$remote/HEAD', head);
      return updated;
    } finally {
      await session.close();
    }
  }

  /// clone: init + fetch + checkout. [dir] must be empty (or contain .git only).
  static Future<Repo> clone(
    String url,
    String dir, {
    t.GitAuth? auth,
    void Function(String)? onProgress,
    String defaultBranch = 'main',
  }) async {
    var repo = discover(dir);
    if (repo == null) {
      for (final e in Directory(dir).listSync(followLinks: false)) {
        final n = e.path.split('/').last;
        if (n == '.git') continue;
        throw GitError(
          '"${dir.split('/').last}" is not empty. Pick another folder.',
        );
      }
      repo = init(dir, defaultBranch: defaultBranch);
      repo.remoteAdd(url);
    } else if (repo.remoteUrl('origin') == null) {
      repo.remoteAdd(url);
    }
    await repo.fetch('origin', auth: auth, onProgress: onProgress);
    // find the remote default branch: the tracking ref matching origin/HEAD
    final headSha = repo.refs.readRef('refs/remotes/origin/HEAD');
    var branch = <String, String>{};
    for (final e in Directory(
      '${repo.gitDir}/refs/remotes/origin',
    ).listSync()) {
      final n = e.path.split('/').last;
      if (n == 'HEAD') continue;
      final sha = File(e.path).readAsStringSync().trim();
      if (headSha == null || sha == headSha) branch[n] = sha;
    }
    final name = branch.keys.isEmpty ? defaultBranch : branch.keys.first;
    final sha = branch[name];
    if (sha == null) throw GitError('Remote repository is empty.');
    onProgress?.call('Checking out $name…');
    await repo._checkoutCommit(sha, branch: name);
    return repo;
  }

  /// Fast-forward pull. Throws when the branches diverged.
  Future<void> pull({
    t.GitAuth? auth,
    void Function(String)? onProgress,
  }) async {
    final remote = 'origin';
    onProgress?.call('Fetching…');
    await fetch(remote, auth: auth, onProgress: onProgress);
    final branch = currentBranch;
    if (branch == '(detached)')
      throw GitError('Cannot pull in detached HEAD state.');
    final remoteSha = refs.readRef('refs/remotes/$remote/$branch');
    if (remoteSha == null) {
      throw GitError('Remote has no branch "$branch".');
    }
    final local = headSha;
    if (local == null) {
      onProgress?.call('Checking out…');
      await _checkoutCommit(remoteSha, branch: branch);
      return;
    }
    if (local == remoteSha) {
      onProgress?.call('Already up to date.');
      return;
    }
    // fast-forward only
    if (!_isAncestor(local, remoteSha)) {
      throw GitError(
        'Branches diverged: fast-forward pull is not possible. '
        'Commit your work or reset to the remote branch.',
      );
    }
    onProgress?.call('Updating files…');
    await _checkoutCommit(remoteSha, branch: branch);
  }

  bool _isAncestor(String ancestor, String descendant) {
    String? sha = descendant;
    final seen = <String>{};
    while (sha != null && seen.add(sha)) {
      if (sha == ancestor) return true;
      final c = commitInfo(sha);
      if (c == null) return false;
      sha = c.parents.isEmpty ? null : c.parents.first;
    }
    return false;
  }

  /// (ahead, behind) of the current branch vs its origin tracking ref.
  /// Null when there is nothing to compare (no commits or no remote ref).
  (int, int)? aheadBehind() {
    final branch = currentBranch;
    if (branch == '(detached)') return null;
    final local = headSha;
    final remoteSha = refs.readRef('refs/remotes/origin/$branch');
    if (local == null || remoteSha == null) return null;
    if (remoteSha == local) return (0, 0);
    var ahead = 0;
    String? sha = local;
    var seen = <String>{};
    while (sha != null && sha != remoteSha && seen.add(sha)) {
      ahead++;
      final c = commitInfo(sha);
      sha = c == null || c.parents.isEmpty ? null : c.parents.first;
    }
    if (sha == remoteSha) return (ahead, 0);
    var behind = 0;
    sha = remoteSha;
    seen = <String>{};
    while (sha != null && sha != local && seen.add(sha)) {
      behind++;
      final c = commitInfo(sha);
      sha = c == null || c.parents.isEmpty ? null : c.parents.first;
    }
    return (ahead, behind);
  }

  /// Pushes [branch] to [remote]. Returns the remote's response per ref.
  Future<Map<String, String>> push(
    String branch, {
    String remote = 'origin',
    t.GitAuth? auth,
    bool setUpstream = true,
    void Function(String)? onProgress,
  }) async {
    final url = remoteUrl(remote);
    if (url == null) throw GitError('No remote "$remote" configured.');
    final localSha = refs.readRef('refs/heads/$branch');
    if (localSha == null) throw GitError('Branch "$branch" has no commits.');
    final parsed = t.GitUrl.parse(url, auth: auth);
    final session = t.GitSession.open(parsed);
    try {
      onProgress?.call('Connecting…');
      final adv = await session.startReceivePack();
      final remoteRef = 'refs/heads/$branch';
      var oldSha = '0000000000000000000000000000000000000000';
      for (final r in adv.refs) {
        if (r.name == remoteRef) oldSha = r.sha;
      }
      if (oldSha == localSha) {
        throw GitError('Everything is already up to date.');
      }
      // objects to send: everything reachable from localSha minus everything
      // reachable from the remote tip we know about
      final exclude = <String>{};
      if (oldSha != '0000000000000000000000000000000000000000' &&
          hasObject(oldSha)) {
        _collectReachable(oldSha, exclude);
      }
      final objects = <GitObject>[];
      onProgress?.call('Packing objects…');
      _collectObjects(localSha, objects, exclude);
      final packBytes = _buildPackBytes(objects);

      final caps = <String>['report-status'];
      if (adv.capabilities.contains('ofs-delta')) caps.add('ofs-delta');
      if (setUpstream && adv.capabilities.contains('push-options')) {
        // no options to send
      }
      final cmd = '$oldSha $localSha $remoteRef\x00${caps.join(' ')}\n';
      final b = BytesBuilder(copy: false);
      b.add(t.pktLine(cmd));
      b.add(Uint8List.fromList(t.kFlushPkt.codeUnits));
      b.add(packBytes);
      onProgress?.call('Uploading ${(packBytes.length / 1024).round()} KB…');
      final res = await session.send(b.takeBytes());
      final status = t.parsePushResponse(res);
      if (status.unpacked != 'ok') {
        throw GitError('The server rejected the pack: ${status.unpacked}');
      }
      final errs = <String, String>{};
      status.results.forEach((ref, v) {
        if (v != 'ok') errs[ref] = v;
      });
      if (errs.isNotEmpty) {
        throw GitError(
          errs.entries.map((e) => '${e.key}: ${e.value}').join('\n'),
        );
      }
      if (setUpstream) {
        final c = config;
        c.set('branch "$branch"', 'remote', remote);
        c.set('branch "$branch"', 'merge', 'refs/heads/$branch');
        c.save();
      }
      // git updates the tracking ref after a successful push
      refs.writeRef('refs/remotes/$remote/$branch', localSha);
      return status.results;
    } finally {
      await session.close();
    }
  }

  Uint8List _buildPackBytes(List<GitObject> objects) {
    final w = PackWriter(gitDir);
    final name = w.write(objects);
    final f = File('$gitDir/objects/pack/$name.pack');
    return f.readAsBytesSync();
  }

  void _collectReachable(String sha, Set<String> out) {
    if (out.contains(sha) || !hasObject(sha)) return;
    out.add(sha);
    final obj = readObject(sha);
    if (obj == null) return;
    if (obj.type == 'commit') {
      final c = CommitInfo.parse(obj.data);
      for (final p in c.parents) {
        _collectReachable(p, out);
      }
      _collectReachable(c.tree, out);
    } else if (obj.type == 'tree') {
      for (final e in parseTreeBytes(obj.data)) {
        if (e.isSubmodule) continue;
        _collectReachable(e.sha, out);
      }
    }
  }

  void _collectObjects(String sha, List<GitObject> out, Set<String> exclude) {
    if (exclude.contains(sha) || !hasObject(sha)) return;
    exclude.add(sha);
    final obj = readObject(sha);
    if (obj == null) return;
    out.add(obj);
    if (obj.type == 'commit') {
      final c = CommitInfo.parse(obj.data);
      for (final p in c.parents) {
        _collectObjects(p, out, exclude);
      }
      _collectObjects(c.tree, out, exclude);
    } else if (obj.type == 'tree') {
      for (final e in parseTreeBytes(obj.data)) {
        if (e.isSubmodule) continue;
        _collectObjects(e.sha, out, exclude);
      }
    }
  }

  // ------------------------------------------------------------------- diff

  /// Simple unified diff of [path]: staged (HEAD vs index) or worktree
  /// (index vs file). Returns "" when identical.
  String diff(String path, {required bool staged}) {
    final idx = GitIndex(gitDir);
    final e = idx.find(path);
    final head = headSha;
    String? headContent;
    if (head != null) {
      final c = commitInfo(head);
      if (c != null) {
        final files = treeFiles(c.tree);
        final h = files[path];
        if (h != null) {
          final o = readObject(h.$2);
          headContent = o == null
              ? ''
              : utf8.decode(o.data, allowMalformed: true);
        }
      }
    }
    Uint8List? indexBytes;
    if (e != null) {
      final o = readObject(e.sha);
      if (o != null) indexBytes = o.data;
    }
    String a;
    String b;
    if (staged) {
      a = headContent ?? '';
      b = indexBytes == null
          ? ''
          : utf8.decode(indexBytes, allowMalformed: true);
    } else {
      a = indexBytes == null
          ? (headContent ?? '')
          : utf8.decode(indexBytes, allowMalformed: true);
      final f = File('$workTree/$path');
      b = f.existsSync() ? f.readAsStringSync() : '';
    }
    if (a == b) return '';
    return unifiedDiff(path, a, b);
  }
}

// ------------------------------------------------------------------- models

class LogEntry {
  LogEntry(this.sha, this.commit);
  final String sha;
  final CommitInfo commit;
}

class GitStatusEntry {
  GitStatusEntry(this.path, this.staged, this.worktree);
  final String path;
  final String staged; // '', 'A', 'M', 'D'
  final String worktree; // '', 'M', 'D', '?', 'U'

  String get label => staged.isEmpty
      ? worktree
      : (worktree.isEmpty ? staged : '$staged$worktree');
}

class GitStatus {
  GitStatus({
    required this.branch,
    required this.entries,
    required this.ahead,
    required this.behind,
  });
  final String branch;
  final List<GitStatusEntry> entries;
  final int ahead;
  final int behind;

  int get stagedCount => entries.where((e) => e.staged.isNotEmpty).length;
  int get changedCount =>
      entries.where((e) => e.worktree == 'M' || e.worktree == 'D').length;
  int get untrackedCount => entries.where((e) => e.worktree == '?').length;
}

class GitError implements Exception {
  GitError(this.message);
  final String message;
  @override
  String toString() => message;
}

extension on List<String> {
  String? get firstOrNull => isEmpty ? null : first;
}

// -------------------------------------------------------------------- diff

/// LCS-based unified diff (no context trimming: whole file).
String unifiedDiff(String path, String a, String b) {
  final al = a.split('\n');
  final bl = b.split('\n');
  // trim common prefix/suffix for speed
  var pre = 0;
  while (pre < al.length && pre < bl.length && al[pre] == bl[pre]) {
    pre++;
  }
  var suf = 0;
  while (suf < al.length - pre &&
      suf < bl.length - pre &&
      al[al.length - 1 - suf] == bl[bl.length - 1 - suf]) {
    suf++;
  }
  final am = al.sublist(pre, al.length - suf);
  final bm = bl.sublist(pre, bl.length - suf);
  final ops = _lcsDiff(am, bm);
  if (ops.every((o) => o.op == 0)) return '';
  final out = StringBuffer();
  out.writeln('--- a/$path');
  out.writeln('+++ b/$path');
  var ai = pre;
  var bi = pre;
  for (final o in ops) {
    switch (o.op) {
      case -1:
        out.writeln('-${al[ai]}');
        ai++;
      case 1:
        out.writeln('+${bl[bi]}');
        bi++;
      default:
        out.writeln(' ${al[ai]}');
        ai++;
        bi++;
    }
  }
  return out.toString();
}

class _DiffOp {
  _DiffOp(this.op, this.a, this.b);
  final int op; // -1 del, 0 same, 1 add
  final int a, b;
}

List<_DiffOp> _lcsDiff(List<String> a, List<String> b) {
  final n = a.length;
  final m = b.length;
  if (n * m > 4000000) {
    // too big for the DP table: fall back to replace-all
    return [
      ...a.map((l) => _DiffOp(-1, 0, 0)),
      ...b.map((l) => _DiffOp(1, 0, 0)),
    ];
  }
  final w = m + 1;
  final dp = List<int>.filled((n + 1) * w, 0);
  for (var i = n - 1; i >= 0; i--) {
    for (var j = m - 1; j >= 0; j--) {
      dp[i * w + j] = a[i] == b[j]
          ? dp[(i + 1) * w + j + 1] + 1
          : (dp[(i + 1) * w + j] >= dp[i * w + j + 1]
                ? dp[(i + 1) * w + j]
                : dp[i * w + j + 1]);
    }
  }
  final out = <_DiffOp>[];
  var i = 0, j = 0;
  while (i < n && j < m) {
    if (a[i] == b[j]) {
      out.add(_DiffOp(0, i, j));
      i++;
      j++;
    } else if (dp[(i + 1) * w + j] >= dp[i * w + j + 1]) {
      out.add(_DiffOp(-1, i, j));
      i++;
    } else {
      out.add(_DiffOp(1, i, j));
      j++;
    }
  }
  while (i < n) {
    out.add(_DiffOp(-1, i, j));
    i++;
  }
  while (j < m) {
    out.add(_DiffOp(1, i, j));
    j++;
  }
  return out;
}
