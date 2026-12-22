import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:material_ui/material_ui.dart';

import '../config/app_config.dart';
import '../state/app_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_text.dart';
import '../theme/editor_fonts.dart';
import '../widgets/app_button.dart';
import '../widgets/toast.dart';
import '../widgets/pressable.dart';
import 'file_actions.dart';
import '../storage/storage_permissions.dart';

/// First launch: welcome, look, storage access, done.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});
  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _page = PageController();
  int _i = 0;
  static const _steps = 4;

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  void _go(int i) => _page.animateToPage(
    i,
    duration: context.cfg.motion('slow'),
    curve: Curves.easeOutCubic,
  );

  void _finish({bool openFolder = false}) {
    final app = AppScope.read(context);
    app.finishOnboarding();
    if (openFolder) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) openFolderFlow(context);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final m = MediaQuery.of(context);
    final g = context.gutter + 4;
    return Scaffold(
      backgroundColor: c.bg,
      body: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(g, m.padding.top + 12, g, 0),
            child: Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      for (var i = 0; i < _steps; i++)
                        AnimatedContainer(
                          duration: context.cfg.motion('base'),
                          width: i == _i ? 26 : 8,
                          height: 8,
                          margin: const EdgeInsets.only(right: 6),
                          decoration: BoxDecoration(
                            color: i <= _i ? c.ink : c.chipActive,
                            borderRadius: context.rad('smallElement'),
                          ),
                        ),
                    ],
                  ),
                ),
                if (_i < _steps - 1)
                  Pressable(
                    onTap: () => _finish(),
                    builder: (_, _) => Padding(
                      padding: const EdgeInsets.all(8),
                      child: Text(
                        'Skip',
                        style: AppText.label.copyWith(color: c.muted),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: PageView(
              controller: _page,
              onPageChanged: (i) => setState(() => _i = i),
              children: [
                _welcome(context, g),
                _look(context, g),
                _storage(context, g),
                _done(context, g),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(g, 8, g, 16 + m.padding.bottom),
            child: Row(
              children: [
                if (_i > 0) ...[
                  Expanded(
                    child: AppButton(
                      label: 'Back',
                      kind: AppButtonKind.secondary,
                      onTap: () => _go(_i - 1),
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  flex: 2,
                  child: AppButton(
                    label: _i == _steps - 1
                        ? 'Open a folder'
                        : (_i == 0 ? 'Get started' : 'Continue'),
                    icon: _i == _steps - 1
                        ? IconsaxPlusBroken.folder_open
                        : null,
                    onTap: () => _i == _steps - 1
                        ? _finish(openFolder: true)
                        : _go(_i + 1),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _title(BuildContext context, String t, String sub) {
    final c = context.c;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          t,
          style: AppText.pageTitle.copyWith(
            color: c.ink,
            fontSize: 28,
            height: 1.15,
          ),
        ),
        const SizedBox(height: 10),
        Text(sub, style: AppText.body.copyWith(color: c.muted, fontSize: 16)),
      ],
    );
  }

  Widget _welcome(BuildContext context, double g) {
    final c = context.c;
    Widget feature(IconData icon, String t, String s) => Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: c.neutral,
              borderRadius: context.rad('smallCard'),
            ),
            child: Icon(icon, size: 22, color: c.ink),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t, style: AppText.bodyMedium.copyWith(color: c.ink)),
                Text(s, style: AppText.small.copyWith(color: c.muted)),
              ],
            ),
          ),
        ],
      ),
    );
    return ListView(
      padding: EdgeInsets.fromLTRB(g, 36, g, 16),
      children: [
        Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            color: c.btnBg,
            borderRadius: context.rad('card'),
          ),
          child: Icon(IconsaxPlusBroken.code_1, size: 36, color: c.btnFg),
        ),
        const SizedBox(height: 26),
        _title(
          context,
          'Welcome to TermCode',
          'A code editor for your phone, built like the one you use on a desk.',
        ),
        const SizedBox(height: 32),
        feature(
          IconsaxPlusBroken.folder_2,
          'Your files, anywhere',
          'Edit internal storage or any FTP server.',
        ),
        feature(
          IconsaxPlusBroken.global,
          'Run what you write',
          'Live HTML and Markdown preview with a real local server.',
        ),
        feature(
          IconsaxPlusBroken.command_square,
          'A real terminal',
          'Multiple sessions with the keys phones are missing.',
        ),
        feature(
          IconsaxPlusBroken.code_1,
          'Made for code',
          'Highlighting, autocomplete, folding and find for 25+ languages.',
        ),
      ],
    );
  }

  Widget _look(BuildContext context, double g) {
    final c = context.c;
    final app = AppScope.of(context);
    final st = app.settings;
    return ListView(
      padding: EdgeInsets.fromLTRB(g, 36, g, 16),
      children: [
        _title(
          context,
          'Make it yours',
          'Pick a theme and a code font. You can change both later in Settings.',
        ),
        const SizedBox(height: 22),
        Text('THEME', style: AppText.upperLabel.copyWith(color: c.muted)),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final t in app.themes)
              Pressable(
                scale: 0.97,
                onTap: () {
                  app.setSetting('followSystem', false);
                  app.selectTheme(t);
                },
                builder: (_, _) {
                  final sel = !st.b('followSystem') && st.s('themeId') == t.id;
                  final p = t.colors;
                  return Container(
                    width: 104,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: c.surface,
                      borderRadius: context.rad('smallCard'),
                      border: Border.all(
                        color: sel ? c.ink : c.border,
                        width: sel ? 1.6 : 1,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          height: 46,
                          padding: const EdgeInsets.all(7),
                          decoration: BoxDecoration(
                            color: p.bg,
                            borderRadius: context.rad('smallElement'),
                            border: Border.all(color: p.border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                height: 4,
                                width: 34,
                                color: p.syntax.keyword,
                              ),
                              const SizedBox(height: 4),
                              Container(
                                height: 4,
                                width: 24,
                                color: p.syntax.string,
                              ),
                              const SizedBox(height: 4),
                              Container(height: 4, width: 40, color: p.ink),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          t.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.caption.copyWith(color: c.ink),
                        ),
                      ],
                    ),
                  );
                },
              ),
          ],
        ),
        const SizedBox(height: 26),
        Text('CODE FONT', style: AppText.upperLabel.copyWith(color: c.muted)),
        const SizedBox(height: 10),
        for (final f in editorFonts)
          Pressable(
            scale: 0.99,
            onTap: () => app.setSetting('editorFont', f.family),
            builder: (_, _) {
              final sel = st.s('editorFont') == f.family;
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: context.rad('smallCard'),
                  border: Border.all(
                    color: sel ? c.ink : c.border,
                    width: sel ? 1.6 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            f.label,
                            style: AppText.label.copyWith(
                              color: c.muted,
                              fontSize: 13.5,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'final x = fn(42);',
                            style: TextStyle(
                              fontFamily: f.family,
                              fontSize: 16,
                              color: c.ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (sel)
                      Icon(
                        IconsaxPlusBroken.tick_circle,
                        size: 22,
                        color: c.ink,
                      ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }

  /// The storage permission grant, as an explicit step. The state is only
  /// ever what the REAL check says: unknown until checked (nothing
  /// displays "granted" on a guess), re-read after returning from the
  /// system settings screen, and never claimed when the user did not
  /// grant. Android 11+ opens the All-files-access screen, <= 10 the
  /// legacy runtime dialog.
  Widget _storage(BuildContext context, double g) {
    final app = AppScope.of(context);
    if (!app.realStorage) {
      // nothing to grant on this platform (desktop/web/demo): say so
      // plainly instead of running a meaningless flow
      return _storageNoPermissionNeeded(context, g);
    }
    return _StorageStep(g: g);
  }

  Widget _storageNoPermissionNeeded(BuildContext context, double g) {
    final c = context.c;
    return ListView(
      padding: EdgeInsets.fromLTRB(g, 36, g, 16),
      children: [
        Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            color: c.neutral,
            borderRadius: context.rad('card'),
          ),
          child: Icon(
            IconsaxPlusBroken.mobile,
            size: 34,
            color: c.ink,
          ),
        ),
        const SizedBox(height: 26),
        _title(
          context,
          'Storage access',
          'This build needs no storage permission: the Ubuntu terminal '
          'and the demo files live inside the app itself.',
        ),
      ],
    );
  }

  Widget _done(BuildContext context, double g) {
    final c = context.c;
    return ListView(
      padding: EdgeInsets.fromLTRB(g, 36, g, 16),
      children: [
        Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            color: c.btnBg,
            borderRadius: context.rad('card'),
          ),
          child: Icon(IconsaxPlusBroken.tick_circle, size: 36, color: c.btnFg),
        ),
        const SizedBox(height: 26),
        _title(
          context,
          'You are set',
          'Open a folder from internal storage or an FTP server and start coding.',
        ),
        const SizedBox(height: 26),
        Text('Tips', style: AppText.upperLabel.copyWith(color: c.muted)),
        const SizedBox(height: 10),
        for (final t in const [
          'Tap the file name at the top for the command palette.',
          'Open an HTML or Markdown file and tap the run button to preview it.',
          'Swipe the bar under the editor for more actions and symbols.',
          'Drag the terminal header to resize it.',
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 3, right: 10),
                  child: Icon(
                    IconsaxPlusBroken.flash,
                    size: 16,
                    color: c.muted,
                  ),
                ),
                Expanded(
                  child: Text(t, style: AppText.small.copyWith(color: c.ink)),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// The storage step as its own stateful widget: it OWNS the permission
/// state and keeps it honest.
///   - null/unknown: a check has not run yet (spinner text, no claims)
///   - false: really not granted (red dot, "Grant" button stays)
///   - true: the REAL check says granted (green, button turns inert)
/// The check runs on entry and again every time the app resumes (back
/// from the All-files-access settings screen): whatever the user did
/// there, THIS screen shows the truth a moment later.
class _StorageStep extends StatefulWidget {
  const _StorageStep({required this.g});
  final double g;
  @override
  State<_StorageStep> createState() => _StorageStepState();
}

class _StorageStepState extends State<_StorageStep> with WidgetsBindingObserver {
  bool? _granted; // null = not checked yet
  bool _checking = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _recheck();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // back from the settings screen (or any leave): re-read the REAL
    // state, so a denied grant can never linger as "granted"
    if (state == AppLifecycleState.resumed) _recheck();
  }

  Future<void> _recheck() async {
    if (!mounted) return;
    setState(() => _checking = true);
    final ok = await StoragePermissions.has();
    if (!mounted) return;
    setState(() {
      _granted = ok;
      _checking = false;
    });
  }

  Future<void> _grant() async {
    final ok = await StoragePermissions.ensure(context);
    if (!mounted) return;
    setState(() {
      _granted = ok;
      _checking = false;
    });
    if (ok) {
      showToast(context, 'Storage access granted');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final granted = _granted == true;
    final checked = _granted != null && !_checking;
    return ListView(
      padding: EdgeInsets.fromLTRB(widget.g, 36, widget.g, 16),
      children: [
        Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            color: c.neutral,
            borderRadius: context.rad('card'),
          ),
          child: Icon(
            IconsaxPlusBroken.mobile,
            size: 34,
            color: c.ink,
          ),
        ),
        const SizedBox(height: 26),
        _storageTitle(
          context,
          'Storage access',
          'TermCode edits the files on your phone. Granting access once '
          'here (Android 11+ shows the All-files-access screen, older '
          'versions a dialog) unlocks the file manager and the editor for '
          'your storage; the Ubuntu terminal inside needs no permission '
          'of its own.',
        ),
        const SizedBox(height: 26),
        Center(
          child: Column(
            children: [
              AppButton(
                label: granted
                    ? 'Granted'
                    : (_checking ? 'Checking…' : 'Grant storage access'),
                icon: granted
                    ? IconsaxPlusBroken.tick_circle
                    : IconsaxPlusBroken.folder_open,
                onTap: granted ? null : (_checking ? null : _grant),
              ),
              const SizedBox(height: 12),
              Text(
                granted
                    ? 'Granted — everything is ready.'
                    : (checked
                          ? 'Not granted yet — the file manager will ask '
                            'again when you need it.'
                          : 'Checking the current permission state…'),
                textAlign: TextAlign.center,
                style: AppText.small.copyWith(color: c.muted),
              ),
            ],
          ),
        ),
      ],
    );
  }
}


/// Title + subtitle block for the storage step (its state class cannot
/// reach the OnboardingScreen instance method).
Widget _storageTitle(BuildContext context, String t, String sub) {
  final c = context.c;
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        t,
        style: AppText.pageTitle.copyWith(
          color: c.ink,
          fontSize: 28,
          height: 1.15,
        ),
      ),
      const SizedBox(height: 10),
      Text(sub, style: AppText.body.copyWith(color: c.muted, fontSize: 16)),
    ],
  );
}
