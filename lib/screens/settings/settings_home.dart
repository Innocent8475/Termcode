import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:material_ui/material_ui.dart';

import '../../config/app_config.dart';
import '../../config/app_paths.dart';
import '../../state/app_state.dart';
import '../../terminal/ubuntu_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_text.dart';
import '../../theme/editor_fonts.dart';
import '../../utils/nav.dart';
import '../../widgets/app_button.dart';
import '../../widgets/pressable.dart';
import '../../widgets/sheets.dart';
import '../../widgets/toast.dart';
import 'connections_page.dart';
import 'settings_widgets.dart';
import 'themes_page.dart';

class SettingsHome extends StatelessWidget {
  const SettingsHome({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return SettingsScaffold(title: 'Settings', children: [
      SGroup(rows: [
        SNav(
            icon: IconsaxPlusBroken.brush_2,
            title: 'Appearance',
            subtitle: 'Themes and colours',
            value: s.themeFor(Theme.of(context).brightness).name,
            onTap: () => pushPage(context, const ThemesPage())),
        SNav(
            icon: IconsaxPlusBroken.code_1,
            title: 'Editor',
            subtitle: 'Font, tabs, folding, autocomplete',
            onTap: () => pushPage(context, const EditorSettingsPage())),
        SNav(
            icon: IconsaxPlusBroken.folder_2,
            title: 'Files & explorer',
            subtitle: 'Hidden files, sorting, session',
            onTap: () => pushPage(context, const FilesSettingsPage())),
        SNav(
            icon: IconsaxPlusBroken.command_square,
            title: 'Terminal',
            subtitle: 'Ubuntu (proot), font, scrollback',
            onTap: () => pushPage(context, const TerminalSettingsPage())),
        SNav(
            icon: IconsaxPlusBroken.code_circle,
            title: 'Git',
            subtitle: 'Identity, remote login, SSH key',
            onTap: () => pushPage(context, const GitSettingsPage())),
        SNav(
            icon: IconsaxPlusBroken.cloud_connection,
            title: 'Storage & connections',
            subtitle: 'File access, FTP, FTPS, SFTP',
            onTap: () => pushPage(context, const ConnectionsPage())),
        SNav(
            icon: IconsaxPlusBroken.info_circle,
            title: 'About',
            subtitle: 'Version, config files',
            onTap: () => pushPage(context, const AboutPage())),
      ]),
    ]);
  }
}

// ------------------------------------------------------------------- editor

class EditorSettingsPage extends StatelessWidget {
  const EditorSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final st = s.settings;
    final c = context.c;
    final cfg = s.config;
    return SettingsScaffold(title: 'Editor', children: [
      Container(
        margin: const EdgeInsets.only(top: 16),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: c.neutral, borderRadius: context.rad('card')),
        child: Text(
          "void main() {\n${' ' * st.i('tabSize')}print('hello');\n}",
          style: TextStyle(
              fontFamily: AppText.mono,
              fontSize: st.d('fontSize'),
              fontWeight: fontWeightById(st.s('editorFontWeight')),
              height: st.d('lineHeight'),
              color: c.ink),
        ),
      ),
      SGroup(label: 'Text', rows: [
        SNav(
          icon: IconsaxPlusBroken.text_block,
          title: 'Code font',
          value: editorFontById(st.s('editorFont')).label,
          onTap: () => pushPage(context, const EditorFontPage()),
        ),
        SChoice(
          icon: IconsaxPlusBroken.text_italic,
          title: 'Font weight',
          options: const [('normal', 'Regular'), ('medium', 'Medium')],
          selected: st.s('editorFontWeight'),
          onChanged: (v) => s.setSetting('editorFontWeight', v),
        ),
        SSlider(
          icon: IconsaxPlusBroken.text,
          title: 'Font size',
          value: st.d('fontSize'),
          min: cfg.val('editor', 'minFontSize', 10),
          max: cfg.val('editor', 'maxFontSize', 24),
          divisions: 28,
          format: (v) => '${v.toStringAsFixed(1)} pt',
          onChanged: (v) => s.setSetting('fontSize', v),
        ),
        SSlider(
          icon: IconsaxPlusBroken.textalign_justifyleft,
          title: 'Line height',
          value: st.d('lineHeight'),
          min: 1.2,
          max: 2.0,
          divisions: 16,
          format: (v) => v.toStringAsFixed(2),
          onChanged: (v) => s.setSetting('lineHeight', v),
        ),
        SChoice(
          icon: IconsaxPlusBroken.arrow_right_3,
          title: 'Tab size (new files opened)',
          options: const [('2', '2 spaces'), ('4', '4 spaces'), ('8', '8 spaces')],
          selected: '${st.i('tabSize')}',
          onChanged: (v) => s.setSetting('tabSize', int.parse(v)),
        ),
        SToggle(
            icon: IconsaxPlusBroken.textalign_left,
            title: 'Word wrap',
            subtitle: 'Wrap long lines',
            value: st.b('wordWrap'),
            onChanged: (v) => s.setSetting('wordWrap', v)),
      ]),
      SGroup(label: 'Gutter and cursor', rows: [
        SToggle(
            icon: IconsaxPlusBroken.hashtag,
            title: 'Line numbers',
            value: st.b('lineNumbers'),
            onChanged: (v) => s.setSetting('lineNumbers', v)),
        SToggle(
            icon: IconsaxPlusBroken.arrow_swap,
            title: 'Code folding',
            subtitle: 'Fold blocks from the gutter',
            value: st.b('folding'),
            onChanged: (v) => s.setSetting('folding', v)),
        SToggle(
            icon: IconsaxPlusBroken.minus,
            title: 'Highlight current line',
            value: st.b('highlightLine'),
            onChanged: (v) => s.setSetting('highlightLine', v)),
      ]),
      SGroup(label: 'Typing', rows: [
        SToggle(
            icon: IconsaxPlusBroken.flash,
            title: 'Autocomplete',
            subtitle: 'Keyword suggestions while typing',
            value: st.b('autocomplete'),
            onChanged: (v) => s.setSetting('autocomplete', v)),
        SToggle(
            icon: IconsaxPlusBroken.code_circle,
            title: 'Auto-close brackets and quotes',
            value: st.b('autoClose'),
            onChanged: (v) => s.setSetting('autoClose', v)),
      ]),
      SGroup(label: 'Bars and tabs', rows: [
        SToggle(
            icon: IconsaxPlusBroken.keyboard,
            title: 'Key bar under the editor',
            subtitle: 'Scrollable actions and symbols',
            value: st.b('keyRow'),
            onChanged: (v) => s.setSetting('keyRow', v)),
        SToggle(
            icon: IconsaxPlusBroken.close_square,
            title: 'Ask before closing unsaved files',
            value: st.b('confirmClose'),
            onChanged: (v) => s.setSetting('confirmClose', v)),
        SToggle(
            icon: IconsaxPlusBroken.global,
            title: 'Live preview',
            subtitle: 'Reload the preview while you type, not only on save',
            value: st.b('previewLive'),
            onChanged: (v) => s.setSetting('previewLive', v)),
      ]),
      SGroup(label: 'Saving', rows: [
        SToggle(
            icon: IconsaxPlusBroken.save_2,
            title: 'Auto save',
            subtitle: 'Save shortly after you stop typing',
            value: st.b('autoSave'),
            onChanged: (v) => s.setSetting('autoSave', v)),
        SToggle(
            icon: IconsaxPlusBroken.eraser,
            title: 'Trim trailing whitespace',
            subtitle: 'On save',
            value: st.b('trimTrailing'),
            onChanged: (v) => s.setSetting('trimTrailing', v)),
        SToggle(
            icon: IconsaxPlusBroken.document_text,
            title: 'Final newline',
            subtitle: 'End files with a blank line on save',
            value: st.b('finalNewline'),
            onChanged: (v) => s.setSetting('finalNewline', v)),
      ]),
    ]);
  }
}

// -------------------------------------------------------------------- files

class FilesSettingsPage extends StatelessWidget {
  const FilesSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final st = s.settings;
    return SettingsScaffold(title: 'Files & explorer', children: [
      SGroup(label: 'Explorer', rows: [
        SToggle(
            icon: IconsaxPlusBroken.eye,
            title: 'Show hidden files',
            subtitle: 'Names starting with a dot',
            value: st.b('showHidden'),
            onChanged: (v) => s.setSetting('showHidden', v)),
        SChoice(
          icon: IconsaxPlusBroken.sort,
          title: 'Sort by',
          options: const [('name', 'Name'), ('modified', 'Modified'), ('size', 'Size'), ('type', 'Type')],
          selected: st.s('sortBy'),
          onChanged: (v) => s.setSetting('sortBy', v),
        ),
        SToggle(
            icon: IconsaxPlusBroken.trash,
            title: 'Confirm before delete',
            value: st.b('confirmDelete'),
            onChanged: (v) => s.setSetting('confirmDelete', v)),
      ]),
      SGroup(label: 'Session', rows: [
        SToggle(
            icon: IconsaxPlusBroken.clock,
            title: 'Restore last session',
            subtitle: 'Reopen the folder and tabs on launch',
            value: st.b('restoreSession'),
            onChanged: (v) => s.setSetting('restoreSession', v)),
      ]),
    ]);
  }
}

// ----------------------------------------------------------------- terminal

class TerminalSettingsPage extends StatelessWidget {
  const TerminalSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final st = s.settings;
    final ubuntu = s.ubuntu;
    return SettingsScaffold(title: 'Terminal', children: [
      AnimatedBuilder(
        animation: ubuntu,
        builder: (context, _) => SGroup(
          label: 'Ubuntu (proot)',
          footer: 'The terminal runs bash inside an Ubuntu 22.04 container '
              '(downloaded once, ~26 MB) in the app\'s private storage. '
              'Android storage is mounted at /shared; the Ubuntu home is in '
              'the file browser under Open from → Ubuntu.',
          rows: [
            SInfo(
              icon: IconsaxPlusBroken.cpu,
              title: 'Ubuntu',
              value: switch (ubuntu.state) {
                UbuntuState.missing => 'not installed',
                UbuntuState.installing =>
                  ubuntu.progress.isEmpty ? 'installing…' : ubuntu.progress,
                UbuntuState.ready => 'ready (22.04 LTS)',
                UbuntuState.failed => 'failed',
              },
            ),
            if (ubuntu.state == UbuntuState.failed && ubuntu.error != null)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(ubuntu.error!,
                    style: AppText.caption.copyWith(color: context.c.danger)),
              ),
            if (ubuntu.state != UbuntuState.installing)
              SRow(
                icon: ubuntu.state == UbuntuState.failed
                    ? IconsaxPlusBroken.refresh
                    : IconsaxPlusBroken.document_download,
                title: ubuntu.state == UbuntuState.missing
                    ? 'Install Ubuntu'
                    : ubuntu.state == UbuntuState.failed
                        ? 'Retry setup'
                        : 'Reinstall Ubuntu',
                onTap: () => ubuntu.install(),
              ),
            if (ubuntu.state == UbuntuState.ready)
              SRow(
                icon: IconsaxPlusBroken.trash,
                title: 'Remove Ubuntu',
                danger: true,
                onTap: () async {
                  final ok = await confirmDialog(context,
                      title: 'Remove Ubuntu?',
                      message: 'The container, its files and its installed '
                          'packages are deleted from this app.',
                      confirmLabel: 'Remove',
                      destructive: true);
                  if (!ok) return;
                  s.closeAllTerminals();
                  await ubuntu.uninstall();
                  if (context.mounted) showToast(context, 'Ubuntu removed');
                },
              ),
          ],
        ),
      ),
      SGroup(label: 'Start', rows: [
        SToggle(
            icon: IconsaxPlusBroken.folder_open,
            title: 'Start in project folder',
            subtitle: 'Otherwise in /root of the container',
            value: st.b('termInProject'),
            onChanged: (v) => s.setSetting('termInProject', v)),
      ]),
      SGroup(label: 'Display', rows: [
        SNav(
          icon: IconsaxPlusBroken.text_block,
          title: 'Font',
          value: st.b('termUseAppFont')
              ? 'App font (${editorFontById(AppText.mono).label})'
              : editorFontById(st.s('termFont')).label,
          onTap: () => pushPage(context, const TerminalFontPage()),
        ),
        SChoice(
          icon: IconsaxPlusBroken.text_italic,
          title: 'Font weight',
          options: const [('normal', 'Regular'), ('medium', 'Medium')],
          selected: st.s('termFontWeight'),
          onChanged: (v) => s.setSetting('termFontWeight', v),
        ),
        SSlider(
          icon: IconsaxPlusBroken.text,
          title: 'Font size',
          value: st.d('termFontSize'),
          min: 10,
          max: 20,
          divisions: 20,
          format: (v) => '${v.toStringAsFixed(1)} pt',
          onChanged: (v) => s.setSetting('termFontSize', v),
        ),
        SChoice(
          icon: IconsaxPlusBroken.textalign_left,
          title: 'Long lines',
          subtitle: 'Wrap whole words to the next line instead of splitting them',
          options: const [('word', 'Word wrap'), ('char', 'Character wrap')],
          selected: st.b('termWordWrap') ? 'word' : 'char',
          onChanged: (v) => s.setSetting('termWordWrap', v == 'word'),
        ),
        SChoice(
          icon: IconsaxPlusBroken.layer,
          title: 'Scrollback lines',
          options: const [('500', '500'), ('1000', '1000'), ('5000', '5000')],
          selected: '${st.i('termScrollback')}',
          onChanged: (v) => s.setSetting('termScrollback', int.parse(v)),
        ),
      ]),
      SGroup(label: 'Keys', rows: [
        SToggle(
            icon: IconsaxPlusBroken.keyboard,
            title: 'Extra keys row',
            subtitle: 'Esc, Tab, Ctrl, arrows and symbols',
            value: st.b('termExtraKeys'),
            onChanged: (v) => s.setSetting('termExtraKeys', v)),
      ]),
    ]);
  }
}

// ---------------------------------------------------------------------- git

class GitSettingsPage extends StatelessWidget {
  const GitSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final st = s.settings;
    return SettingsScaffold(title: 'Git', children: [
      SGroup(
        label: 'Identity',
        footer: 'Used for every commit. Without a remote login, public '
            'repositories still clone and fetch fine.',
        rows: [
          SNav(
            icon: IconsaxPlusBroken.user,
            title: 'Name',
            value: st.s('gitName'),
            onTap: () async {
              final v = await promptDialog(context,
                  title: 'Commit name', confirmLabel: 'Save', initial: st.s('gitName'));
              if (v != null) s.setSetting('gitName', v);
            },
          ),
          SNav(
            icon: IconsaxPlusBroken.sms,
            title: 'Email',
            value: st.s('gitEmail'),
            onTap: () async {
              final v = await promptDialog(context,
                  title: 'Commit email',
                  confirmLabel: 'Save',
                  initial: st.s('gitEmail'),
                  keyboard: TextInputType.emailAddress);
              if (v != null) s.setSetting('gitEmail', v);
            },
          ),
        ],
      ),
      SGroup(
        label: 'Remote login',
        footer: 'HTTPS: username + token/password (GitHub needs a personal '
            'access token). SSH: paste a private key below — it is used for '
            'git@… URLs.',
        rows: [
          SNav(
            icon: IconsaxPlusBroken.user_edit,
            title: 'Username',
            value: st.s('gitUser').isEmpty ? 'none' : st.s('gitUser'),
            onTap: () async {
              final v = await promptDialog(context,
                  title: 'Username', confirmLabel: 'Save', initial: st.s('gitUser'));
              if (v != null) s.setSetting('gitUser', v.trim());
            },
          ),
          SNav(
            icon: IconsaxPlusBroken.lock,
            title: 'Password / token',
            value: st.s('gitPass').isEmpty ? 'none' : '••••••••',
            onTap: () async {
              final v = await promptDialog(context,
                  title: 'Password / access token',
                  confirmLabel: 'Save',
                  initial: '',
                  obscure: true);
              if (v != null) s.setSetting('gitPass', v);
            },
          ),
        ],
      ),
      SGroup(label: 'SSH private key', rows: [
        SNav(
          icon: IconsaxPlusBroken.key_square,
          title: 'Private key (OpenSSH PEM)',
          value: st.s('gitKey').isEmpty ? 'none' : 'saved',
          onTap: () => pushPage(context, const _GitKeyPage()),
        ),
      ]),
    ]);
  }
}

class _GitKeyPage extends StatefulWidget {
  const _GitKeyPage();
  @override
  State<_GitKeyPage> createState() => _GitKeyPageState();
}

class _GitKeyPageState extends State<_GitKeyPage> {
  late final TextEditingController _ctl;

  @override
  void initState() {
    super.initState();
    _ctl = TextEditingController(text: AppScope.read(context).settings.s('gitKey'));
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return SettingsScaffold(title: 'SSH private key', children: [
      Padding(
        padding: const EdgeInsets.all(20),
        child: Text(
          'Paste an OpenSSH private key (works with GitHub, GitLab, your own '
          'server). Used for git@host:owner/repo.git URLs when pushing, '
          'pulling and cloning.',
          style: AppText.small.copyWith(color: c.muted),
        ),
      ),
      Container(
        margin: const EdgeInsets.symmetric(horizontal: 20),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: c.neutral,
          borderRadius: context.rad('smallCard'),
        ),
        child: TextField(
          controller: _ctl,
          minLines: 8,
          maxLines: 14,
          autocorrect: false,
          cursorColor: c.ink,
          style: AppText.monoSmall.copyWith(color: c.ink),
          decoration: const InputDecoration(
            isDense: true,
            border: InputBorder.none,
            hintText: '-----BEGIN OPENSSH PRIVATE KEY-----',
          ),
        ),
      ),
      const SizedBox(height: 16),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: AppButton(
          label: 'Save key',
          icon: IconsaxPlusBroken.tick_circle,
          onTap: () {
            AppScope.read(context).setSetting('gitKey', _ctl.text.trim());
            Navigator.pop(context);
          },
        ),
      ),
    ]);
  }
}

// -------------------------------------------------------------------- about

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = context.c;
    return SettingsScaffold(title: 'About', children: [
      SGroup(rows: [
        const SInfo(icon: IconsaxPlusBroken.info_circle, title: 'Version', value: '0.4.0'),
        SInfo(icon: IconsaxPlusBroken.text, title: 'UI font', value: s.config.uiFont),
        SInfo(icon: IconsaxPlusBroken.code_1, title: 'Code font', value: s.config.monoFont),
        SInfo(
            icon: IconsaxPlusBroken.mobile,
            title: 'Storage',
            value: s.realStorage ? 'Real (Android)' : 'Demo (in memory)'),
      ]),
      SGroup(label: 'Config files', footer: 'Edit config/app_config.json and add theme JSON files in:\n${AppPaths.root}', rows: [
        SRow(
          icon: IconsaxPlusBroken.refresh,
          title: 'Reload config and themes',
          subtitle: '${s.themes.length} themes loaded',
          onTap: () async {
            await s.reloadConfig();
            if (context.mounted) showToast(context, 'Reloaded');
          },
        ),
      ]),
      if (s.configErrors.isNotEmpty)
        SGroup(label: 'Config problems', rows: [
          for (final e in s.configErrors)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(e, style: AppText.caption.copyWith(color: c.danger)),
            ),
        ]),
      SGroup(label: 'Reset', rows: [
        SRow(
          icon: IconsaxPlusBroken.refresh,
          title: 'Reset all settings',
          danger: true,
          onTap: () async {
            final ok = await confirmDialog(context,
                title: 'Reset settings?',
                message: 'All editor, file and terminal settings return to defaults.',
                confirmLabel: 'Reset',
                destructive: true);
            if (ok) s.resetSettings();
          },
        ),
      ]),
    ]);
  }
}

// ---------------------------------------------------------- terminal font

class TerminalFontPage extends StatelessWidget {
  const TerminalFontPage({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = context.c;
    final st = s.settings;
    return SettingsScaffold(title: 'Terminal font', children: [
      SGroup(
        label: 'App font',
        footer: 'The app font follows the monospace font configured for the '
            'editor in the app config. Turn it off to pick any bundled font.',
        rows: [
          SToggle(
            icon: IconsaxPlusBroken.mobile,
            title: 'Use the app font',
            subtitle: 'Follow the app-wide monospace font',
            value: st.b('termUseAppFont'),
            onChanged: (v) => s.setSetting('termUseAppFont', v),
          ),
        ],
      ),
      const SizedBox(height: 16),
      for (final f in editorFonts)
        Pressable(
          scale: 0.99,
          onTap: () {
            s.setSetting('termFont', f.family);
            s.setSetting('termUseAppFont', false);
          },
          builder: (_, _) {
            final sel = !st.b('termUseAppFont') && st.s('termFont') == f.family;
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: context.rad('card'),
                border: Border.all(color: sel ? c.ink : Colors.transparent, width: 1.4),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(f.label, style: AppText.bodyMedium.copyWith(color: c.ink))),
                  if (sel) Icon(IconsaxPlusBroken.tick_circle, size: 22, color: c.ink),
                ]),
                Text(f.note, style: AppText.small.copyWith(color: c.muted)),
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: c.neutral, borderRadius: context.rad('smallCard')),
                  child: Text(
                    'root@ubuntu:/shared# apt install git\n[sudo] password for root: ********',
                    style: TextStyle(
                        fontFamily: f.family,
                        fontSize: st.d('termFontSize'),
                        fontWeight: fontWeightById(st.s('termFontWeight')),
                        height: 1.25,
                        color: c.ink),
                  ),
                ),
              ]),
            );
          },
        ),
    ]);
  }
}

// ---------------------------------------------------------------- code font

class EditorFontPage extends StatelessWidget {
  const EditorFontPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = context.c;
    final st = s.settings;
    return SettingsScaffold(title: 'Code font', children: [
      const SizedBox(height: 16),
      for (final f in editorFonts)
        Pressable(
          scale: 0.99,
          onTap: () => s.setSetting('editorFont', f.family),
          builder: (_, _) {
            final sel = st.s('editorFont') == f.family;
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: context.rad('card'),
                border: Border.all(color: sel ? c.ink : Colors.transparent, width: 1.4),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(f.label, style: AppText.bodyMedium.copyWith(color: c.ink))),
                  if (sel) Icon(IconsaxPlusBroken.tick_circle, size: 22, color: c.ink),
                ]),
                Text(f.note, style: AppText.small.copyWith(color: c.muted)),
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: c.neutral, borderRadius: context.rad('smallCard')),
                      child: Text(
                        "const x = [1, 2, 3].map((n) => n * 2); // => != <=\nif (a >= b && c) { return 0Oo1lI; }",
                        style: TextStyle(
                            fontFamily: f.family,
                            fontSize: st.d('fontSize'),
                            fontWeight: fontWeightById(st.s('editorFontWeight')),
                            height: st.d('lineHeight'),
                            color: c.ink),
                      ),
                ),
              ]),
            );
          },
        ),
    ]);
  }
}
