import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:material_ui/material_ui.dart';

import '../config/app_config.dart';
import '../git/objects.dart';
import '../git/repo.dart';
import '../git/transport.dart' as t;
import '../state/app_state.dart';
import '../storage/local_file_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_text.dart';
import '../utils/paths.dart';
import '../widgets/app_button.dart';
import '../widgets/pressable.dart';
import '../widgets/sheets.dart';
import '../widgets/toast.dart';

/// Git auth built from the saved settings (HTTPS user/token, SSH key).
t.GitAuth? gitAuthOf(AppState s) {
  final user = s.settings.s('gitUser');
  final pass = s.settings.s('gitPass');
  final key = s.settings.s('gitKey');
  if (user.isEmpty && pass.isEmpty && key.isEmpty) return null;
  return t.GitAuth(
    username: user.isEmpty ? null : user,
    password: pass.isEmpty ? null : pass,
    privateKeyPem: key.isEmpty ? null : key,
    keyPassphrase: s.settings.s('gitKeyPass').isEmpty
        ? null
        : s.settings.s('gitKeyPass'),
  );
}

/// The Git side panel: it always operates on the folder that is currently
/// open — no separate "project" has to be created first. A folder without
/// .git shows the Initialize / Clone entry points instead.
class GitPanel extends StatefulWidget {
  const GitPanel({super.key, this.onClose});
  final VoidCallback? onClose;
  @override
  State<GitPanel> createState() => _GitPanelState();
}

class _GitPanelState extends State<GitPanel> {
  Repo? _repo;
  GitStatus? _status;
  List<LogEntry>? _log;
  bool _loading = true;
  String? _busy;
  final _msg = TextEditingController();

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _msg.dispose();
    super.dispose();
  }

  Repo? get _repoFor {
    final app = AppScope.read(context);
    if (app.root == null || app.fs is! LocalFileService) return null;
    return Repo.discover(app.root!);
  }

  Future<void> _reload({bool full = true}) async {
    setState(() => _loading = true);
    final repo = _repoFor;
    try {
      if (repo != null) {
        final st = await repo.status();
        if (full) _log = repo.log(limit: 60);
        _repo = repo;
        _status = st;
      } else {
        _repo = null;
        _status = null;
        _log = null;
      }
    } catch (e) {
      if (mounted) showToast(context, '$e');
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _run(String what, Future<Object?> Function(Repo repo) op) async {
    final repo = _repoFor;
    if (repo == null) return;
    setState(() => _busy = what);
    final app = AppScope.read(context);
    try {
      final res = await op(repo);
      if (mounted && res is String && res.isNotEmpty) showToast(context, res);
      await _reload();
      await app.refresh();
      app.refreshGitBadge();
    } on GitError catch (e) {
      if (mounted) _showError(e.message);
    } on t.GitNetworkError catch (e) {
      if (mounted) _showError(e.message);
    } catch (e) {
      if (mounted) _showError('$e');
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  void _showError(String text) {
    showAppDialog<void>(
      context,
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Git',
              style: AppText.pageTitle.copyWith(color: ctx.c.ink),
            ),
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              text,
              style: AppText.small.copyWith(color: ctx.c.muted),
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: DialogButton(
                  label: 'Close',
                  primary: true,
                  onTap: () => Navigator.pop(ctx),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // --------------------------------------------------------------- entry ops

  /// git init on the opened folder.
  Future<void> _initRepo() async {
    final app = AppScope.read(context);
    if (app.root == null) return;
    final ok = await confirmDialog(
      context,
      title: 'Initialize repository here?',
      message:
          'Creates .git in "${baseName(app.root!)}" so the folder '
          'itself becomes a Git repository.',
      confirmLabel: 'Initialize',
    );
    if (!ok) return;
    try {
      Repo.init(app.root!);
    } catch (e) {
      _showError('$e');
      return;
    }
    if (mounted) showToast(context, 'Repository initialized');
    await _reload();
    app.refreshGitBadge();
  }

  /// git clone into a new subfolder of the opened folder.
  Future<void> _cloneRepo() async {
    final app = AppScope.read(context);
    if (app.root == null) return;
    final url = await promptDialog(
      context,
      title: 'Clone repository',
      confirmLabel: 'Clone',
      hint: 'https://host/owner/repo.git\nor git@host:owner/repo.git',
      keyboard: TextInputType.url,
    );
    if (url == null || url.trim().isEmpty) return;
    final name = url.trim().split('/').last.replaceFirst(RegExp(r'\.git$'), '');
    final dir = joinPath(app.root!, name);
    setState(() => _busy = 'Cloning $name…');
    try {
      await Repo.clone(
        url.trim(),
        dir,
        auth: gitAuthOf(app),
        onProgress: (p) {
          if (mounted) setState(() => _busy = p);
        },
      );
      if (mounted) showToast(context, 'Cloned $name');
      await app.openProject(LocalFileService(), dir);
      if (mounted) await _reload();
    } on GitError catch (e) {
      _showError(e.message);
    } on t.GitNetworkError catch (e) {
      _showError(e.message);
    } catch (e) {
      _showError('$e');
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  // ------------------------------------------------------------ commit ops

  Future<void> _commit() async {
    final repo = _repoFor;
    if (repo == null) return;
    final app = AppScope.read(context);
    final message = _msg.text.trim();
    if (message.isEmpty) {
      showToast(context, 'Write a commit message first');
      return;
    }
    if ((_status?.stagedCount ?? 0) == 0) {
      showToast(context, 'Nothing staged. Stage changes first.');
      return;
    }
    await _run('Committing…', (r) async {
      final sha = r.commit(
        message,
        author: GitIdent.now(
          app.settings.s('gitName'),
          app.settings.s('gitEmail'),
        ),
      );
      _msg.clear();
      return 'Committed ${sha.substring(0, 7)}';
    });
  }

  Future<void> _stageAll() => _run('Staging…', (r) async {
    await r.add(['.']);
    return 'Staged';
  });

  Future<void> _stage(String path) => _run('Staging…', (r) async {
    await r.add([path]);
    return null;
  });

  Future<void> _unstage(String path) => _run('Unstaging…', (r) async {
    await r.unstage([path]);
    return null;
  });

  Future<void> _discard(String path) async {
    final ok = await confirmDialog(
      context,
      title: 'Discard changes?',
      message:
          '${baseName(path)} goes back to the last staged version. '
          'This cannot be undone.',
      confirmLabel: 'Discard',
      destructive: true,
    );
    if (!ok) return;
    await _run('Discarding…', (r) async {
      await r.discard([path]);
      return null;
    });
  }

  // ------------------------------------------------------------- remote ops

  Future<void> _push() => _run('Pushing…', (r) async {
    await r.push(
      r.currentBranch,
      auth: gitAuthOf(AppScope.read(context)),
      onProgress: (p) {
        if (mounted) setState(() => _busy = p);
      },
    );
    return 'Pushed to origin';
  });

  Future<void> _pull() => _run('Pulling…', (r) async {
    await r.pull(
      auth: gitAuthOf(AppScope.read(context)),
      onProgress: (p) {
        if (mounted) setState(() => _busy = p);
      },
    );
    return 'Up to date';
  });

  void _showRemote() {
    final repo = _repo;
    if (repo == null) return;
    final url = repo.remoteUrl('origin');
    showAppSheet<void>(
      context,
      builder: (ctx) {
        return SheetList(
          children: [
            const SheetLabel('Remote'),
            DetailRow('origin', url ?? 'not configured'),
            const SizedBox(height: 6),
            SheetItem(
              icon: IconsaxPlusBroken.edit_2,
              label: 'Set remote URL',
              subtitle: 'github.com, gitlab… (https or ssh)',
              onTap: () async {
                Navigator.pop(ctx);
                final v = await promptDialog(
                  context,
                  title: 'Remote URL',
                  confirmLabel: 'Save',
                  initial: url ?? '',
                  hint: 'https://github.com/owner/repo.git',
                  keyboard: TextInputType.url,
                );
                if (v == null || v.trim().isEmpty) return;
                repo.remoteAdd(v.trim());
                if (ctx.mounted) showToast(ctx, 'Remote saved');
              },
            ),
          ],
        );
      },
    );
  }

  // -------------------------------------------------------------- branches

  void _showBranches() {
    final repo = _repo;
    if (repo == null) return;
    showAppSheet<void>(
      context,
      builder: (ctx) {
        final branches = repo.branches();
        return SheetList(
          children: [
            const SheetLabel('Branches'),
            for (final name in branches.keys)
              SheetItem(
                icon: name == repo.currentBranch
                    ? IconsaxPlusBroken.tick_circle
                    : IconsaxPlusBroken.arrow_right_3,
                label: name,
                subtitle: name == repo.currentBranch
                    ? 'current'
                    : branches[name],
                onTap: () async {
                  Navigator.pop(ctx);
                  if (name == repo.currentBranch) return;
                  await _run('Switching to $name…', (r) async {
                    await r.checkoutBranch(name);
                    return 'On $name';
                  });
                },
              ),
            SheetItem(
              icon: IconsaxPlusBroken.add,
              label: 'New branch',
              subtitle: 'from HEAD, then switch to it',
              onTap: () async {
                Navigator.pop(ctx);
                final n = await promptDialog(
                  context,
                  title: 'New branch',
                  confirmLabel: 'Create',
                  hint: 'feature/x',
                );
                if (n == null || n.trim().isEmpty) return;
                await _run('Creating…', (r) async {
                  r.createBranch(n.trim());
                  return 'On ${n.trim()}';
                });
              },
            ),
          ],
        );
      },
    );
  }

  // ----------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = context.c;

    if (app.root == null || app.fs is! LocalFileService) {
      return _NoGit(
        icon: IconsaxPlusBroken.folder_open,
        text: app.root == null
            ? 'Open a folder first — Git works on the folder you have open.'
            : 'Git works on folders in internal storage.',
      );
    }
    if (_loading) {
      return Center(
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2.4, color: c.ink),
        ),
      );
    }
    final repo = _repo;
    if (repo == null) {
      return _NoGit(
        icon: IconsaxPlusBroken.code_circle,
        text: '"${baseName(app.root!)}" is not a Git repository yet.',
        children: [
          AppButton(
            label: 'Initialize repository',
            icon: IconsaxPlusBroken.add_circle,
            onTap: _initRepo,
          ),
          const SizedBox(height: 10),
          AppButton(
            label: 'Clone repository',
            icon: IconsaxPlusBroken.document_download,
            kind: AppButtonKind.secondary,
            onTap: _cloneRepo,
          ),
        ],
      );
    }

    final st = _status;
    final staged =
        st?.entries.where((e) => e.staged.isNotEmpty).toList() ?? const [];
    final changed =
        st?.entries
            .where(
              (e) =>
                  e.staged.isEmpty && (e.worktree == 'M' || e.worktree == 'D'),
            )
            .toList() ??
        const [];
    final untracked =
        st?.entries.where((e) => e.worktree == '?').toList() ?? const [];
    final ab = repo.aheadBehind();
    final log = _log ?? const <LogEntry>[];

    return Column(
      children: [
        _header(
          app,
          repo,
          ab,
          staged.length + changed.length + untracked.length,
        ),
        if (_busy != null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
            child: Text(_busy!, style: AppText.small.copyWith(color: c.muted)),
          ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
            children: [
              _commitBox(c, staged),
              _section(
                'Staged changes',
                '${staged.length}',
                IconsaxPlusBroken.tick_circle,
                staged,
                staged: true,
              ),
              _section(
                'Changes',
                '${changed.length}',
                IconsaxPlusBroken.save_2,
                changed,
              ),
              _section(
                'Untracked',
                '${untracked.length}',
                IconsaxPlusBroken.add,
                untracked,
              ),
              _branchesCard(repo, ab),
              _logCard(c, log),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ],
    );
  }

  Widget _header(AppState app, Repo repo, (int, int)? ab, int dirty) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 6, 12, 6),
      child: Row(
        children: [
          Icon(IconsaxPlusBroken.code_circle, size: 19, color: c.muted),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  repo.currentBranch,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.bodyMedium.copyWith(color: c.ink),
                ),
                Text(
                  ab == null
                      ? '$dirty change${dirty == 1 ? '' : 's'}'
                      : '↑${ab.$1}  ↓${ab.$2}   ${dirty == 0 ? 'clean' : '$dirty change${dirty == 1 ? '' : 's'}'}',
                  style: AppText.caption.copyWith(color: c.muted),
                ),
              ],
            ),
          ),
          _MiniBtn(IconsaxPlusBroken.refresh, 'Refresh', () => _reload()),
          _MiniBtn(IconsaxPlusBroken.arrow_up_2, 'Push', _push),
          _MiniBtn(IconsaxPlusBroken.arrow_down_2, 'Pull', _pull),
          _MiniBtn(IconsaxPlusBroken.cloud, 'Remote', _showRemote),
        ],
      ),
    );
  }

  Widget _commitBox(AppColors c, List<GitStatusEntry> staged) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      decoration: BoxDecoration(
        color: c.neutral,
        borderRadius: context.rad('smallCard'),
      ),
      child: Column(
        children: [
          TextField(
            controller: _msg,
            minLines: 1,
            maxLines: 4,
            cursorColor: c.ink,
            style: AppText.input.copyWith(color: c.ink),
            decoration: InputDecoration(
              isDense: true,
              border: InputBorder.none,
              hintText: 'Commit message',
              hintStyle: AppText.input.copyWith(color: c.hint),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: 'Commit',
                  icon: IconsaxPlusBroken.tick_circle,
                  onTap: _busy == null ? _commit : null,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AppButton(
                  label: 'Stage all',
                  icon: IconsaxPlusBroken.add,
                  kind: AppButtonKind.secondary,
                  onTap: _busy == null ? _stageAll : null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _section(
    String title,
    String count,
    IconData icon,
    List<GitStatusEntry> entries, {
    bool staged = false,
  }) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: Row(
              children: [
                Icon(icon, size: 15, color: c.muted),
                const SizedBox(width: 8),
                Text(
                  '$title ($count)'.toUpperCase(),
                  style: AppText.upperLabel.copyWith(color: c.muted),
                ),
              ],
            ),
          ),
          for (final e in entries)
            Pressable(
              scale: 1,
              onLongPress: () => _entrySheet(e),
              onTap: () => _entrySheet(e),
              builder: (_, pressed) => AnimatedContainer(
                duration: context.cfg.motion('fast'),
                height: 46,
                margin: const EdgeInsets.only(bottom: 2),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: pressed ? c.neutral : Colors.transparent,
                  borderRadius: context.rad('row'),
                ),
                child: Row(
                  children: [
                    _changeChip(e),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        e.path,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.monoSmall.copyWith(
                          color: c.ink,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    Icon(IconsaxPlusBroken.more, size: 18, color: c.hint),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _changeChip(GitStatusEntry e) {
    final c = context.c;
    final code = e.staged.isNotEmpty ? e.staged : e.worktree;
    final color = code == 'D'
        ? c.danger
        : code == 'A'
        ? Colors.green
        : code == '?'
        ? c.muted
        : Colors.orange;
    return Container(
      width: 26,
      height: 24,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: c.chip,
        borderRadius: context.rad('smallElement'),
      ),
      child: Text(
        e.staged.isNotEmpty && e.worktree.isNotEmpty
            ? '\$e.staged\$e.worktree'
            : code,
        style: AppText.caption.copyWith(
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  void _entrySheet(GitStatusEntry e) {
    final repo = _repo;
    if (repo == null) return;
    showAppSheet<void>(
      context,
      builder: (ctx) {
        void run(VoidCallback fn) {
          Navigator.pop(ctx);
          fn();
        }

        return SheetList(
          children: [
            SheetLabel(e.path),
            if (e.worktree == '?') ...[
              SheetItem(
                icon: IconsaxPlusBroken.add,
                label: 'Stage',
                onTap: () => run(() => _stage(e.path)),
              ),
            ] else ...[
              if (e.staged.isEmpty)
                SheetItem(
                  icon: IconsaxPlusBroken.add,
                  label: 'Stage',
                  onTap: () => run(() => _stage(e.path)),
                ),
              if (e.staged.isNotEmpty)
                SheetItem(
                  icon: IconsaxPlusBroken.minus,
                  label: 'Unstage',
                  onTap: () => run(() => _unstage(e.path)),
                ),
              if (e.worktree == 'M' || e.worktree == 'D')
                SheetItem(
                  icon: IconsaxPlusBroken.save_2,
                  label: 'Discard changes',
                  danger: true,
                  onTap: () => run(() => _discard(e.path)),
                ),
            ],
            SheetItem(
              icon: IconsaxPlusBroken.document_code,
              label: 'View diff',
              onTap: () => run(() => _showDiff(e)),
            ),
            SheetItem(
              icon: IconsaxPlusBroken.eye,
              label: 'Open file',
              onTap: () => run(() async {
                final app = AppScope.read(context);
                final ok = await guard(
                  context,
                  () async => await app.openFile(joinPath(app.root!, e.path)),
                );
                if (ok) widget.onClose?.call();
              }),
            ),
          ],
        );
      },
    );
  }

  Future<void> _showDiff(GitStatusEntry e) async {
    final repo = _repo;
    if (repo == null) return;
    var text = '';
    try {
      text = repo.diff(e.path, staged: e.staged.isNotEmpty);
    } catch (err) {
      text = '$err';
    }
    await showAppSheet<void>(
      context,
      full: true,
      builder: (ctx) {
        final c = ctx.c;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
              child: Text(
                'DIFF  ${e.path}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.bodyMedium.copyWith(color: c.ink),
              ),
            ),
            Expanded(
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: c.neutral,
                  borderRadius: ctx.rad('smallCard'),
                ),
                child: SingleChildScrollView(
                  child: SelectionArea(
                    child: Text(
                      text.isEmpty ? 'No textual changes.' : text,
                      style: AppText.monoSmall.copyWith(
                        color: c.ink,
                        fontSize: 12.5,
                        height: 1.45,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _branchesCard(Repo repo, (int, int)? ab) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Pressable(
        scale: 1,
        onTap: _showBranches,
        builder: (_, pressed) => AnimatedContainer(
          duration: context.cfg.motion('fast'),
          height: 54,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: pressed ? c.neutral : Colors.transparent,
            border: Border.all(color: c.border, width: 0.6),
            borderRadius: context.rad('row'),
          ),
          child: Row(
            children: [
              Icon(IconsaxPlusBroken.hierarchy_2, size: 21, color: c.icon),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  repo.currentBranch,
                  style: AppText.fileName.copyWith(color: c.ink),
                ),
              ),
              Text('branches', style: AppText.caption.copyWith(color: c.muted)),
              const SizedBox(width: 6),
              Icon(IconsaxPlusBroken.arrow_right_3, size: 18, color: c.muted),
            ],
          ),
        ),
      ),
    );
  }

  Widget _logCard(AppColors c, List<LogEntry> log) {
    if (log.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: Text(
              'HISTORY',
              style: AppText.upperLabel.copyWith(color: c.muted),
            ),
          ),
          for (final l in log)
            Container(
              height: 52,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              margin: const EdgeInsets.only(bottom: 2),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 34,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: c.chip,
                      borderRadius: context.rad('smallElement'),
                    ),
                    child: Text(
                      l.sha.substring(0, 7),
                      style: AppText.monoSmall.copyWith(
                        color: c.muted,
                        fontSize: 11,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l.commit.subject,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.fileName.copyWith(color: c.ink),
                        ),
                        Text(
                          '${l.commit.author.name} · ${_when(l.commit.author.time)}',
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
        ],
      ),
    );
  }

  static String _when(int epoch) {
    final d = DateTime.fromMillisecondsSinceEpoch(epoch * 1000);
    final diff = DateTime.now().difference(d);
    if (diff.inMinutes < 1) return 'now';
    if (diff.inHours < 1) return '${diff.inMinutes}m ago';
    if (diff.inDays < 1) return '${diff.inHours}h ago';
    if (diff.inDays < 30) return '${diff.inDays}d ago';
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }
}

class _MiniBtn extends StatelessWidget {
  const _MiniBtn(this.icon, this.label, this.onTap);
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Pressable(
    scale: 0.9,
    semanticLabel: label,
    onTap: onTap,
    builder: (_, _) => Padding(
      padding: const EdgeInsets.all(9),
      child: Icon(icon, size: 21, color: context.c.icon),
    ),
  );
}

class _NoGit extends StatelessWidget {
  const _NoGit({
    required this.icon,
    required this.text,
    this.children = const [],
  });
  final IconData icon;
  final String text;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 46, color: c.hint),
            const SizedBox(height: 14),
            Text(
              text,
              textAlign: TextAlign.center,
              style: AppText.small.copyWith(color: c.muted),
            ),
            const SizedBox(height: 20),
            ...children,
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------- palette entry points

/// Opens the Git panel (command palette, more menu).
void openGitPanel(BuildContext context) {
  AppScope.read(context).setPanel(SidebarPanel.git);
}

/// git init on the opened folder, then opens the Git panel.
Future<void> gitInitFlow(BuildContext context) async {
  final app = AppScope.read(context);
  if (app.root == null) return;
  final ok = await confirmDialog(
    context,
    title: 'Initialize repository here?',
    message:
        'Creates .git in "${baseName(app.root!)}" so the folder '
        'itself becomes a Git repository.',
    confirmLabel: 'Initialize',
  );
  if (!ok || !context.mounted) return;
  try {
    Repo.init(app.root!);
    app.refreshGitBadge();
    openGitPanel(context);
    if (context.mounted) showToast(context, 'Repository initialized');
  } catch (e) {
    if (context.mounted) showToast(context, '$e');
  }
}

/// Asks for a URL and clones it into the opened folder, then opens the clone.
Future<void> gitCloneFlow(BuildContext context) async {
  final app = AppScope.read(context);
  if (app.root == null || !context.mounted) return;
  final url = await promptDialog(
    context,
    title: 'Clone repository',
    confirmLabel: 'Clone',
    hint: 'https://host/owner/repo.git  or  git@host:owner/repo.git',
    keyboard: TextInputType.url,
  );
  if (url == null || url.trim().isEmpty || !context.mounted) return;
  final name = url.trim().split('/').last.replaceFirst(RegExp(r'\.git$'), '');
  final dir = joinPath(app.root!, name);
  showToast(context, 'Cloning $name…');
  try {
    await Repo.clone(url.trim(), dir, auth: gitAuthOf(app), onProgress: (_) {});
    await app.openProject(LocalFileService(), dir);
    app.refreshGitBadge();
    if (context.mounted) {
      openGitPanel(context);
      showToast(context, 'Cloned $name');
    }
  } catch (e) {
    if (context.mounted) showToast(context, '$e');
  }
}
