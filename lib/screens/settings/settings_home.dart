import 'package:flutter/services.dart' show rootBundle;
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
import 'licenses_page.dart';
import 'settings_widgets.dart';
import 'themes_page.dart';

/// One searchable settings entry. [toggleKey] turns the result row into a
/// live switch for that setting; otherwise the row opens [page].
class _Entry {
  const _Entry(
    this.icon,
    this.title,
    this.subtitle,
    this.page, {
    this.toggleKey,
    this.keywords = '',
  });
  final IconData icon;
  final String title;
  final String? subtitle;
  final String page;
  final String? toggleKey;
  final String keywords;
}

const _entries = <_Entry>[
  // appearance
  _Entry(
    IconsaxPlusBroken.brush_2,
    'Theme',
    'Themes and colours',
    'Appearance',
    keywords: 'dark light colour scheme',
  ),
  _Entry(
    IconsaxPlusBroken.sun_1,
    'Follow system',
    'Light/dark with the system',
    'Appearance',
    toggleKey: 'followSystem',
    keywords: 'auto brightness dark light',
  ),
  // editor
  _Entry(
    IconsaxPlusBroken.text_block,
    'Code font',
    'Bundled fonts',
    'Editor',
    keywords: 'typeface mono',
  ),
  _Entry(
    IconsaxPlusBroken.text_italic,
    'Font weight',
    'Regular / Medium',
    'Editor',
    keywords: 'bold',
  ),
  _Entry(
    IconsaxPlusBroken.text,
    'Editor font size',
    'Editor text size',
    'Editor',
    keywords: 'zoom text',
  ),
  _Entry(
    IconsaxPlusBroken.textalign_justifyleft,
    'Line height',
    'Editor line spacing',
    'Editor',
    keywords: 'spacing',
  ),
  _Entry(
    IconsaxPlusBroken.arrow_right_3,
    'Tab size',
    'Spaces per tab',
    'Editor',
    keywords: 'indent',
  ),
  _Entry(
    IconsaxPlusBroken.textalign_left,
    'Word wrap',
    'Wrap long lines',
    'Editor',
    toggleKey: 'wordWrap',
  ),
  _Entry(
    IconsaxPlusBroken.hashtag,
    'Line numbers',
    'Show line numbers',
    'Editor',
    toggleKey: 'lineNumbers',
  ),
  _Entry(
    IconsaxPlusBroken.arrow_swap,
    'Code folding',
    'Fold blocks from the gutter',
    'Editor',
    toggleKey: 'folding',
  ),
  _Entry(
    IconsaxPlusBroken.minus,
    'Highlight current line',
    'Editor',
    'Editor',
    toggleKey: 'highlightLine',
  ),
  _Entry(
    IconsaxPlusBroken.flash,
    'Autocomplete',
    'Keyword suggestions while typing',
    'Editor',
    toggleKey: 'autocomplete',
  ),
  _Entry(
    IconsaxPlusBroken.code_circle,
    'Auto-close brackets',
    'Brackets and quotes',
    'Editor',
    toggleKey: 'autoClose',
  ),
  _Entry(
    IconsaxPlusBroken.keyboard,
    'Key bar',
    'Actions and symbols under the editor',
    'Editor',
    toggleKey: 'keyRow',
  ),
  _Entry(
    IconsaxPlusBroken.close_square,
    'Ask before closing',
    'Unsaved files',
    'Editor',
    toggleKey: 'confirmClose',
  ),
  _Entry(
    IconsaxPlusBroken.global,
    'Live preview',
    'Reload the preview while typing',
    'Editor',
    toggleKey: 'previewLive',
  ),
  _Entry(
    IconsaxPlusBroken.save_2,
    'Auto save',
    'Save after typing',
    'Editor',
    toggleKey: 'autoSave',
  ),
  _Entry(
    IconsaxPlusBroken.eraser,
    'Trim trailing whitespace',
    'On save',
    'Editor',
    toggleKey: 'trimTrailing',
  ),
  _Entry(
    IconsaxPlusBroken.document_text,
    'Final newline',
    'On save',
    'Editor',
    toggleKey: 'finalNewline',
  ),
  _Entry(
    IconsaxPlusBroken.maximize_4,
    'Pinch to zoom the font',
    'Two fingers resize the code',
    'Editor',
    keywords: 'zoom font size pinch gesture',
  ),
  // files
  _Entry(
    IconsaxPlusBroken.eye,
    'Show hidden files',
    'Dot files',
    'Files & explorer',
    toggleKey: 'showHidden',
  ),
  _Entry(
    IconsaxPlusBroken.sort,
    'Sort by',
    'Name, modified, size, type',
    'Files & explorer',
    keywords: 'order',
  ),
  _Entry(
    IconsaxPlusBroken.trash,
    'Confirm before delete',
    'Ask before removing files',
    'Files & explorer',
    toggleKey: 'confirmDelete',
  ),
  _Entry(
    IconsaxPlusBroken.clock,
    'Restore last session',
    'Reopen folder and tabs',
    'Files & explorer',
    toggleKey: 'restoreSession',
  ),
  _Entry(
    IconsaxPlusBroken.folder_favorite,
    'File manager',
    'All storages, copy/cut/paste',
    'Files & explorer',
    keywords: 'browser ftp sftp ubuntu storage',
  ),
  // terminal
  _Entry(
    IconsaxPlusBroken.text_block,
    'Terminal font',
    'Bundled fonts',
    'Terminal',
    keywords: 'mono typeface',
  ),
  _Entry(
    IconsaxPlusBroken.text,
    'Terminal font size',
    'Terminal text size',
    'Terminal',
    keywords: 'zoom text',
  ),
  _Entry(
    IconsaxPlusBroken.textalign_left,
    'Long lines',
    'Word wrap in the terminal',
    'Terminal',
    keywords: 'wrap',
  ),
  _Entry(
    IconsaxPlusBroken.layer,
    'Scrollback lines',
    'Terminal history',
    'Terminal',
    keywords: 'history buffer',
  ),
  _Entry(
    IconsaxPlusBroken.keyboard,
    'Extra keys row',
    'Esc Tab Ctrl arrows',
    'Terminal',
    toggleKey: 'termExtraKeys',
  ),
  _Entry(
    IconsaxPlusBroken.cpu,
    'Ubuntu (proot)',
    'Install, remove, status',
    'Terminal',
    keywords: 'container rootfs apt reinstall',
  ),
  // git
  _Entry(
    IconsaxPlusBroken.user,
    'Commit name',
    'Git identity',
    'Git',
    keywords: 'author',
  ),
  _Entry(
    IconsaxPlusBroken.sms,
    'Commit email',
    'Git identity',
    'Git',
    keywords: 'author',
  ),
  _Entry(
    IconsaxPlusBroken.user_edit,
    'Remote username',
    'Git remote login',
    'Git',
    keywords: 'login token',
  ),
  _Entry(
    IconsaxPlusBroken.lock,
    'Remote password / token',
    'Git remote login',
    'Git',
    keywords: 'login',
  ),
  _Entry(
    IconsaxPlusBroken.key_square,
    'SSH private key',
    'For git@ remotes',
    'Git',
    keywords: 'pem openssh',
  ),
  // storage
  _Entry(
    IconsaxPlusBroken.cloud_connection,
    'FTP, FTPS, SFTP',
    'Connections',
    'Storage & connections',
    keywords: 'server login host',
  ),
  // about
  _Entry(
    IconsaxPlusBroken.setting_2,
    'Confirm before closing app',
    'Ask on the back button',
    'App',
    toggleKey: 'confirmExit',
    keywords: 'exit close quit back',
  ),
  _Entry(
    IconsaxPlusBroken.text,
    'App text size',
    'Scale the whole interface',
    'App',
    keywords: 'text size scale interface',
  ),
  _Entry(
    IconsaxPlusBroken.edit_2,
    'Edit config.json',
    'Open it in the editor',
    'App',
    keywords: 'config json advanced',
  ),
  _Entry(
    IconsaxPlusBroken.refresh_circle,
    'Reset config to defaults',
    'Restore the default config',
    'App',
    keywords: 'config reset defaults',
  ),
  _Entry(
    IconsaxPlusBroken.refresh,
    'Reset all settings',
    'Everything back to defaults',
    'App',
    keywords: 'settings reset defaults',
  ),
  _Entry(
    IconsaxPlusBroken.info_circle,
    'Version, licenses',
    'About',
    'About',
    keywords: 'about version licenses',
  ),
  _Entry(
    IconsaxPlusBroken.medal_star,
    'Open-source licenses',
    'The packages TermCode builds on',
    'About',
    keywords: 'license open source oss mit apache',
  ),
];

class SettingsHome extends StatefulWidget {
  const SettingsHome({super.key});
  @override
  State<SettingsHome> createState() => _SettingsHomeState();
}

class _SettingsHomeState extends State<SettingsHome> {
  final _ctl = TextEditingController();
  String _q = '';

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  void _openPage(String page) {
    pushPage(context, switch (page) {
      'Appearance' => const ThemesPage(),
      'Editor' => const EditorSettingsPage(),
      'Files & explorer' => const FilesSettingsPage(),
      'Terminal' => const TerminalSettingsPage(),
      'Git' => const GitSettingsPage(),
      'Storage & connections' => const ConnectionsPage(),
      'App' => const AppSettingsPage(),
      'About' => const AboutPage(),
      _ => const SettingsHome(),
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = context.c;

    // ---- search: the bar stays while the results list under it updates
    // on every keystroke; X inside the field clears ----
    final q = _q.trim().toLowerCase();
    final hits = q.isEmpty
        ? null
        : _entries
              .where(
                (e) =>
                    e.title.toLowerCase().contains(q) ||
                    (e.subtitle?.toLowerCase().contains(q) ?? false) ||
                    e.keywords.toLowerCase().contains(q) ||
                    e.page.toLowerCase().contains(q),
              )
              .toList();

    return SettingsScaffold(
      title: 'Settings',
      children: [
        Padding(
          // the search bar spans EXACTLY the settings cards' width: no
          // side padding of its own, it is a card
          padding: const EdgeInsets.fromLTRB(0, 16, 0, 6),
          child: Container(
            height: 46,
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
                  size: 21,
                  color: c.muted,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _ctl,
                    cursorColor: c.ink,
                    style: AppText.input.copyWith(color: c.ink),
                    textInputAction: TextInputAction.search,
                    onChanged: (v) => setState(() => _q = v),
                    decoration: InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      hintText: 'Search settings',
                      hintStyle: AppText.input.copyWith(color: c.hint),
                    ),
                  ),
                ),
                if (_q.isNotEmpty)
                  Pressable(
                    scale: 0.9,
                    semanticLabel: 'Clear',
                    onTap: () {
                      _ctl.clear();
                      setState(() => _q = '');
                    },
                    builder: (_, _) => Padding(
                      padding: const EdgeInsets.all(8),
                      child: Icon(
                        IconsaxPlusBroken.close_circle,
                        size: 20,
                        color: c.muted,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (hits != null) ...[
          if (hits.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: Text(
                  'No settings match "$_q"',
                  style: AppText.small.copyWith(color: c.muted),
                ),
              ),
            )
          else
            SGroup(
              label: '${hits.length} result${hits.length == 1 ? '' : 's'}',
              rows: [
                for (final e in hits)
                  if (e.toggleKey != null)
                    SToggle(
                      icon: e.icon,
                      title: e.title,
                      subtitle: '${e.subtitle ?? ''} · ${e.page}'.trim(),
                      value: s.settings.b(e.toggleKey!),
                      onChanged: (v) => s.setSetting(e.toggleKey!, v),
                    )
                  else
                    SNav(
                      icon: e.icon,
                      title: e.title,
                      subtitle: e.subtitle != null
                          ? '${e.subtitle} · ${e.page}'
                          : e.page,
                      onTap: () => _openPage(e.page),
                    ),
              ],
            ),
        ] else ...[
        SGroup(
          rows: [
            SNav(
              icon: IconsaxPlusBroken.brush_2,
              title: 'Appearance',
              subtitle: 'Themes and colours',
              value: s.themeFor(Theme.of(context).brightness).name,
              onTap: () => pushPage(context, const ThemesPage()),
            ),
            SNav(
              icon: IconsaxPlusBroken.code_1,
              title: 'Editor',
              subtitle: 'Font, tabs, folding, autocomplete',
              onTap: () => pushPage(context, const EditorSettingsPage()),
            ),
            SNav(
              icon: IconsaxPlusBroken.folder_2,
              title: 'Files & explorer',
              subtitle: 'Hidden files, sorting, session',
              onTap: () => pushPage(context, const FilesSettingsPage()),
            ),
            SNav(
              icon: IconsaxPlusBroken.command_square,
              title: 'Terminal',
              subtitle: 'Ubuntu (proot), font, scrollback',
              onTap: () => pushPage(context, const TerminalSettingsPage()),
            ),
            SNav(
              icon: IconsaxPlusBroken.code_circle,
              title: 'Git',
              subtitle: 'Identity, remote login, SSH key',
              onTap: () => pushPage(context, const GitSettingsPage()),
            ),
            SNav(
              icon: IconsaxPlusBroken.cloud_connection,
              title: 'Storage & connections',
              subtitle: 'File access, FTP, FTPS, SFTP',
              onTap: () => pushPage(context, const ConnectionsPage()),
            ),
            SNav(
              icon: IconsaxPlusBroken.mobile_programming,
              title: 'App',
              subtitle: 'Config, text size, reset, exit',
              onTap: () => pushPage(context, const AppSettingsPage()),
            ),
            SNav(
              icon: IconsaxPlusBroken.info_circle,
              title: 'About',
              subtitle: 'Version, licenses',
              onTap: () => pushPage(context, const AboutPage()),
            ),
          ],
        ),
        ],
      ],
    );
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
    return SettingsScaffold(
      title: 'Editor',
      children: [
        Container(
          margin: const EdgeInsets.only(top: 16),
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: c.neutral,
            borderRadius: context.rad('card'),
          ),
          child: Text(
            "void main() {\n${' ' * st.i('tabSize')}print('hello');\n}",
            style: TextStyle(
              fontFamily: AppText.mono,
              fontSize: st.d('fontSize'),
              fontWeight: fontWeightById(st.s('editorFontWeight')),
              height: st.d('lineHeight'),
              color: c.ink,
            ),
          ),
        ),
        SGroup(
          label: 'Text',
          rows: [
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
            SToggle(
              icon: IconsaxPlusBroken.maximize_4,
              title: 'Pinch to zoom the font',
              subtitle: 'Two fingers grow and shrink the code (10–24 pt)',
              value: st.b('pinchZoom'),
              onChanged: (v) => s.setSetting('pinchZoom', v),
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
              options: const [
                ('2', '2 spaces'),
                ('4', '4 spaces'),
                ('8', '8 spaces'),
              ],
              selected: '${st.i('tabSize')}',
              onChanged: (v) => s.setSetting('tabSize', int.parse(v)),
            ),
            SToggle(
              icon: IconsaxPlusBroken.textalign_left,
              title: 'Word wrap',
              subtitle: 'Wrap long lines',
              value: st.b('wordWrap'),
              onChanged: (v) => s.setSetting('wordWrap', v),
            ),
          ],
        ),
        SGroup(
          label: 'Gutter and cursor',
          rows: [
            SToggle(
              icon: IconsaxPlusBroken.hashtag,
              title: 'Line numbers',
              value: st.b('lineNumbers'),
              onChanged: (v) => s.setSetting('lineNumbers', v),
            ),
            SToggle(
              icon: IconsaxPlusBroken.arrow_swap,
              title: 'Code folding',
              subtitle: 'Fold blocks from the gutter',
              value: st.b('folding'),
              onChanged: (v) => s.setSetting('folding', v),
            ),
            SToggle(
              icon: IconsaxPlusBroken.textalign_left,
              title: 'Indent guides',
              subtitle: 'Vertical lines at each indent level',
              value: st.b('indentGuides'),
              onChanged: (v) => s.setSetting('indentGuides', v),
            ),
            SToggle(
              icon: IconsaxPlusBroken.minus,
              title: 'Highlight current line',
              value: st.b('highlightLine'),
              onChanged: (v) => s.setSetting('highlightLine', v),
            ),
          ],
        ),
        SGroup(
          label: 'Typing',
          rows: [
            SToggle(
              icon: IconsaxPlusBroken.flash,
              title: 'Autocomplete',
              subtitle: 'Keyword suggestions while typing',
              value: st.b('autocomplete'),
              onChanged: (v) => s.setSetting('autocomplete', v),
            ),
            SToggle(
              icon: IconsaxPlusBroken.code_circle,
              title: 'Auto-close brackets and quotes',
              value: st.b('autoClose'),
              onChanged: (v) => s.setSetting('autoClose', v),
            ),
          ],
        ),
        SGroup(
          label: 'Bars and tabs',
          rows: [
            SToggle(
              icon: IconsaxPlusBroken.keyboard,
              title: 'Key bar under the editor',
              subtitle: 'Scrollable actions and symbols',
              value: st.b('keyRow'),
              onChanged: (v) => s.setSetting('keyRow', v),
            ),
            SToggle(
              icon: IconsaxPlusBroken.close_square,
              title: 'Ask before closing unsaved files',
              value: st.b('confirmClose'),
              onChanged: (v) => s.setSetting('confirmClose', v),
            ),
            SToggle(
              icon: IconsaxPlusBroken.global,
              title: 'Live preview',
              subtitle: 'Reload the preview while you type, not only on save',
              value: st.b('previewLive'),
              onChanged: (v) => s.setSetting('previewLive', v),
            ),
          ],
        ),
        SGroup(
          label: 'Saving',
          rows: [
            SToggle(
              icon: IconsaxPlusBroken.save_2,
              title: 'Auto save',
              subtitle: 'Save shortly after you stop typing',
              value: st.b('autoSave'),
              onChanged: (v) => s.setSetting('autoSave', v),
            ),
            SToggle(
              icon: IconsaxPlusBroken.magicpen,
              title: 'Format on save',
              subtitle: 'Re-indent Dart files when saving',
              value: st.b('formatOnSave'),
              onChanged: (v) => s.setSetting('formatOnSave', v),
            ),
            SToggle(
              icon: IconsaxPlusBroken.eraser,
              title: 'Trim trailing whitespace',
              subtitle: 'On save',
              value: st.b('trimTrailing'),
              onChanged: (v) => s.setSetting('trimTrailing', v),
            ),
            SToggle(
              icon: IconsaxPlusBroken.document_text,
              title: 'Final newline',
              subtitle: 'End files with a blank line on save',
              value: st.b('finalNewline'),
              onChanged: (v) => s.setSetting('finalNewline', v),
            ),
          ],
        ),
      ],
    );
  }
}

// -------------------------------------------------------------------- files

class FilesSettingsPage extends StatelessWidget {
  const FilesSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final st = s.settings;
    return SettingsScaffold(
      title: 'Files & explorer',
      children: [
        SGroup(
          label: 'Explorer',
          rows: [
            SToggle(
              icon: IconsaxPlusBroken.eye,
              title: 'Show hidden files',
              subtitle: 'Names starting with a dot',
              value: st.b('showHidden'),
              onChanged: (v) => s.setSetting('showHidden', v),
            ),
            SChoice(
              icon: IconsaxPlusBroken.sort,
              title: 'Sort by',
              options: const [
                ('name', 'Name'),
                ('modified', 'Modified'),
                ('size', 'Size'),
                ('type', 'Type'),
              ],
              selected: st.s('sortBy'),
              onChanged: (v) => s.setSetting('sortBy', v),
            ),
            SToggle(
              icon: IconsaxPlusBroken.trash,
              title: 'Confirm before delete',
              value: st.b('confirmDelete'),
              onChanged: (v) => s.setSetting('confirmDelete', v),
            ),
          ],
        ),
        SGroup(
          label: 'Session',
          rows: [
            SToggle(
              icon: IconsaxPlusBroken.clock,
              title: 'Restore last session',
              subtitle: 'Reopen the folder and tabs on launch',
              value: st.b('restoreSession'),
              onChanged: (v) => s.setSetting('restoreSession', v),
            ),
            SToggle(
              icon: IconsaxPlusBroken.document_favorite,
              title: 'Remember opened files',
              subtitle: 'Reopen the files that were open last time',
              value: st.b('rememberFiles'),
              onChanged: (v) => s.setSetting('rememberFiles', v),
            ),
            SToggle(
              icon: IconsaxPlusBroken.folder_favorite,
              title: 'Remember opened folder',
              subtitle: 'Reopen the folder from the previous session',
              value: st.b('rememberFolder'),
              onChanged: (v) => s.setSetting('rememberFolder', v),
            ),
          ],
        ),
        SGroup(
          label: 'Remote connections',
          footer: 'Applies to FTP, FTPS and SFTP transfers.',
          rows: [
            SToggle(
              icon: IconsaxPlusBroken.refresh_circle,
              title: 'Retry when a transfer fails',
              subtitle: 'One automatic retry after a failed operation',
              value: st.b('retryRemote'),
              onChanged: (v) => s.setSetting('retryRemote', v),
            ),
          ],
        ),
      ],
    );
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
    return SettingsScaffold(
      title: 'Terminal',
      children: [
        AnimatedBuilder(
          animation: ubuntu,
          builder: (context, _) => SGroup(
            label: 'Ubuntu (proot)',
            footer:
                'The terminal runs bash as root inside an Ubuntu 24.04.5 '
                'container (downloaded once, ~30 MB) in the app\'s private '
                'storage. Your phone storage is linked in at ~/storage '
                '(Termux-style, also /sdcard); the Ubuntu home is in the '
                'file manager under Files → Ubuntu.',
            rows: [
              SInfo(
                icon: IconsaxPlusBroken.cpu,
                title: 'Ubuntu',
                value: switch (ubuntu.state) {
                  UbuntuState.missing => 'not installed',
                  UbuntuState.installing =>
                    ubuntu.progress.isEmpty ? 'installing…' : ubuntu.progress,
                  UbuntuState.ready => 'ready (24.04.5 LTS)',
                  UbuntuState.failed => 'failed',
                },
              ),
              if (ubuntu.state == UbuntuState.failed && ubuntu.error != null)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    ubuntu.error!,
                    style: AppText.caption.copyWith(color: context.c.danger),
                  ),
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
                    final ok = await confirmDialog(
                      context,
                      title: 'Remove Ubuntu?',
                      message:
                          'The container, its files and its installed '
                          'packages are deleted from this app.',
                      confirmLabel: 'Remove',
                      destructive: true,
                    );
                    if (!ok) return;
                    s.closeAllTerminals();
                    await ubuntu.uninstall();
                    if (context.mounted) showToast(context, 'Ubuntu removed');
                  },
                ),
            ],
          ),
        ),
        SGroup(
          label: 'Display',
          rows: [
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
              subtitle:
                  'Wrap whole words to the next line instead of splitting them',
              options: const [
                ('word', 'Word wrap'),
                ('char', 'Character wrap'),
              ],
              selected: st.b('termWordWrap') ? 'word' : 'char',
              onChanged: (v) => s.setSetting('termWordWrap', v == 'word'),
            ),
            SChoice(
              icon: IconsaxPlusBroken.layer,
              title: 'Scrollback lines',
              options: const [
                ('500', '500'),
                ('1000', '1000'),
                ('5000', '5000'),
                ('10000', '10000'),
              ],
              selected: '${st.i('termScrollback')}',
              onChanged: (v) => s.setSetting('termScrollback', int.parse(v)),
            ),
          ],
        ),
        SGroup(
          label: 'Keys',
          rows: [
            SToggle(
              icon: IconsaxPlusBroken.keyboard,
              title: 'Extra keys row',
              subtitle: 'Esc, Tab, Ctrl, arrows and symbols',
              value: st.b('termExtraKeys'),
              onChanged: (v) => s.setSetting('termExtraKeys', v),
            ),
            SToggle(
              icon: IconsaxPlusBroken.close_circle,
              title: 'Confirm before closing a session',
              subtitle: 'Ask when a shell is about to stop',
              value: st.b('confirmCloseTerminal'),
              onChanged: (v) => s.setSetting('confirmCloseTerminal', v),
            ),
          ],
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------- git

class GitSettingsPage extends StatelessWidget {
  const GitSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final st = s.settings;
    return SettingsScaffold(
      title: 'Git',
      children: [
        SGroup(
          label: 'Identity',
          footer:
              'Used for every commit. Without a remote login, public '
              'repositories still clone and fetch fine.',
          rows: [
            SNav(
              icon: IconsaxPlusBroken.user,
              title: 'Name',
              value: st.s('gitName'),
              onTap: () async {
                final v = await promptDialog(
                  context,
                  title: 'Commit name',
                  confirmLabel: 'Save',
                  initial: st.s('gitName'),
                );
                if (v != null) s.setSetting('gitName', v);
              },
            ),
            SNav(
              icon: IconsaxPlusBroken.sms,
              title: 'Email',
              value: st.s('gitEmail'),
              onTap: () async {
                final v = await promptDialog(
                  context,
                  title: 'Commit email',
                  confirmLabel: 'Save',
                  initial: st.s('gitEmail'),
                  keyboard: TextInputType.emailAddress,
                );
                if (v != null) s.setSetting('gitEmail', v);
              },
            ),
          ],
        ),
        SGroup(
          label: 'Remote login',
          footer:
              'HTTPS: username + token/password (GitHub needs a personal '
              'access token). SSH: paste a private key below — it is used for '
              'git@… URLs.',
          rows: [
            SNav(
              icon: IconsaxPlusBroken.user_edit,
              title: 'Username',
              value: st.s('gitUser').isEmpty ? 'none' : st.s('gitUser'),
              onTap: () async {
                final v = await promptDialog(
                  context,
                  title: 'Username',
                  confirmLabel: 'Save',
                  initial: st.s('gitUser'),
                );
                if (v != null) s.setSetting('gitUser', v.trim());
              },
            ),
            SNav(
              icon: IconsaxPlusBroken.lock,
              title: 'Password / token',
              value: st.s('gitPass').isEmpty ? 'none' : '••••••••',
              onTap: () async {
                final v = await promptDialog(
                  context,
                  title: 'Password / access token',
                  confirmLabel: 'Save',
                  initial: '',
                  obscure: true,
                );
                if (v != null) s.setSetting('gitPass', v);
              },
            ),
          ],
        ),
        SGroup(
          label: 'SSH private key',
          rows: [
            SNav(
              icon: IconsaxPlusBroken.key_square,
              title: 'Private key (OpenSSH PEM)',
              value: st.s('gitKey').isEmpty ? 'none' : 'saved',
              onTap: () => pushPage(context, const _GitKeyPage()),
            ),
          ],
        ),
      ],
    );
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
    _ctl = TextEditingController(
      text: AppScope.read(context).settings.s('gitKey'),
    );
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return SettingsScaffold(
      title: 'SSH private key',
      children: [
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
      ],
    );
  }
}

// --------------------------------------------------------------------- app

/// Application-wide settings: the config file (edit / reload / reset),
/// the app text size, the reset switch, and the exit confirmation.
class AppSettingsPage extends StatelessWidget {
  const AppSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final st = s.settings;
    final c = context.c;
    return SettingsScaffold(
      title: 'App',
      children: [
        SGroup(
          label: 'Text size',
          footer: 'Moves the whole app together - menus, buttons, lists. '
              'The code editor and terminal keep their own font sizes.',
          rows: [
            SSlider(
              icon: IconsaxPlusBroken.text,
              title: 'App text size',
              value: st.d('textScale'),
              min: 0.85,
              max: 1.3,
              divisions: 9,
              format: (v) =>
                  v == 1.0 ? 'Default' : '${((v - 1) * 100).round()}%',
              onChanged: (v) => s.setSetting('textScale', v),
            ),
          ],
        ),
        SGroup(
          label: 'Behaviour',
          rows: [
            SToggle(
              icon: IconsaxPlusBroken.logout,
              title: 'Confirm before closing app',
              subtitle: 'Back at the root asks before the app exits',
              value: st.b('confirmExit'),
              onChanged: (v) => s.setSetting('confirmExit', v),
            ),
          ],
        ),
        SGroup(
          label: 'Config file',
          footer:
              'The config file applies live: saving it in the editor reloads '
              'every theme and setting it defines. Theme JSON files live '
              'beside it.\n${AppPaths.root}',
          rows: [
            SRow(
              icon: IconsaxPlusBroken.edit_2,
              title: 'Edit config.json',
              subtitle: 'Open it in the editor, change, save',
              onTap: () => guard(
                context,
                () => s.openConfigInEditor(),
              ),
            ),
            SRow(
              icon: IconsaxPlusBroken.refresh,
              title: 'Reload config and themes',
              subtitle: '${s.themes.length} themes loaded',
              onTap: () async {
                await s.reloadConfig();
                if (context.mounted) showToast(context, 'Reloaded');
              },
            ),
            SRow(
              icon: IconsaxPlusBroken.refresh_circle,
              title: 'Reset config to defaults',
              subtitle: 'Deletes app_config.json, the default returns',
              danger: true,
              onTap: () async {
                final ok = await confirmDialog(
                  context,
                  title: 'Reset config.json?',
                  message: 'The default config is restored. Custom theme '
                      'JSON files stay untouched.',
                  confirmLabel: 'Reset',
                  destructive: true,
                );
                if (ok) {
                  await s.resetConfig();
                  if (context.mounted) showToast(context, 'Config reset');
                }
              },
            ),
          ],
        ),
        if (s.configErrors.isNotEmpty)
          SGroup(
            label: 'Config problems',
            rows: [
              for (final e in s.configErrors)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    e,
                    style: AppText.caption.copyWith(color: c.danger),
                  ),
                ),
            ],
          ),
        SGroup(
          label: 'Reset',
          rows: [
            SRow(
              icon: IconsaxPlusBroken.refresh,
              title: 'Reset all settings',
              danger: true,
              onTap: () async {
                final ok = await confirmDialog(
                  context,
                  title: 'Reset settings?',
                  message:
                      'All editor, file and terminal settings return to defaults.',
                  confirmLabel: 'Reset',
                  destructive: true,
                );
                if (ok) s.resetSettings();
              },
            ),
          ],
        ),
      ],
    );
  }
}

// -------------------------------------------------------------------- about

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  static const version = '0.9.8';

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = context.c;
    return SettingsScaffold(
      title: 'About',
      children: [
        SGroup(
          rows: [
            const SInfo(
              icon: IconsaxPlusBroken.info_circle,
              title: 'Version',
              value: version,
            ),
            SRow(
              icon: IconsaxPlusBroken.document_text,
              title: 'Changelog',
              subtitle: 'What changed in this and previous versions',
              onTap: () => pushPage(context, const ChangelogPage()),
            ),
            SRow(
              icon: IconsaxPlusBroken.medal_star,
              title: 'Open-source licenses',
              subtitle: 'The packages TermCode is built from',
              onTap: () => pushPage(context, const LicensesPage()),
            ),
            SInfo(
              icon: IconsaxPlusBroken.text,
              title: 'UI font',
              value: s.config.uiFont,
            ),
            SInfo(
              icon: IconsaxPlusBroken.code_1,
              title: 'Code font',
              value: s.config.monoFont,
            ),
            SInfo(
              icon: IconsaxPlusBroken.mobile,
              title: 'Storage',
              value: s.realStorage ? 'Real (Android)' : 'Demo (in memory)',
            ),
          ],
        ),
        if (s.configErrors.isNotEmpty)
          SGroup(
            label: 'Config problems',
            footer: 'The config tools moved to Settings > App.',
            rows: [
              for (final e in s.configErrors)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    e,
                    style: AppText.caption.copyWith(color: c.danger),
                  ),
                ),
            ],
          ),
      ],
    );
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
    return SettingsScaffold(
      title: 'Terminal font',
      children: [
        SGroup(
          label: 'App font',
          footer:
              'The app font follows the monospace font configured for the '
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
              final sel =
                  !st.b('termUseAppFont') && st.s('termFont') == f.family;
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: context.rad('card'),
                  border: Border.all(
                    color: sel ? c.ink : Colors.transparent,
                    width: 1.4,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            f.label,
                            style: AppText.bodyMedium.copyWith(color: c.ink),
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
                    Text(f.note, style: AppText.small.copyWith(color: c.muted)),
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: c.neutral,
                        borderRadius: context.rad('smallCard'),
                      ),
                      child: Text(
                        'root@ubuntu:/home/dev# apt install git\n'
                        'Reading package lists... Done',
                        style: TextStyle(
                          fontFamily: f.family,
                          fontSize: st.d('termFontSize'),
                          fontWeight: fontWeightById(st.s('termFontWeight')),
                          height: 1.25,
                          color: c.ink,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
      ],
    );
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
    return SettingsScaffold(
      title: 'Code font',
      children: [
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
                  border: Border.all(
                    color: sel ? c.ink : Colors.transparent,
                    width: 1.4,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            f.label,
                            style: AppText.bodyMedium.copyWith(color: c.ink),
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
                    Text(f.note, style: AppText.small.copyWith(color: c.muted)),
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: c.neutral,
                        borderRadius: context.rad('smallCard'),
                      ),
                      child: Text(
                        "const x = [1, 2, 3].map((n) => n * 2); // => != <=\nif (a >= b && c) { return 0Oo1lI; }",
                        style: TextStyle(
                          fontFamily: f.family,
                          fontSize: st.d('fontSize'),
                          fontWeight: fontWeightById(st.s('editorFontWeight')),
                          height: st.d('lineHeight'),
                          color: c.ink,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------- changelog

/// Renders the shipped `assets/changelog.md` — the same file as the repo's
/// CHANGELOG.md — with the app's own typography. A small purpose-built
/// Markdown renderer (headings, lists, bold, inline code) instead of a
/// webview: the changelog needs nothing fancier and this stays instant.
class ChangelogPage extends StatefulWidget {
  const ChangelogPage({super.key});

  @override
  State<ChangelogPage> createState() => _ChangelogPageState();
}

class _ChangelogPageState extends State<ChangelogPage> {
  String? _md;
  String? _error;

  @override
  void initState() {
    super.initState();
    rootBundle
        .loadString('assets/changelog.md')
        .then((text) {
          if (mounted) setState(() => _md = text);
        })
        .catchError((e) {
          if (mounted) setState(() => _error = '$e');
        });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return SettingsScaffold(
      title: 'Changelog',
      children: _md == null
          ? [
              Padding(
                padding: const EdgeInsets.only(top: 20),
                child: Text(
                  _error ?? 'Loading…',
                  style: AppText.small.copyWith(color: c.muted),
                ),
              ),
            ]
          : renderChangelogMarkdown(context, _md!),
    );
  }
}

/// Renders the changelog's Markdown subset: `#`-`###` headings, paragraphs,
/// `-` bullets, numbered lists, `**bold**`, `` `code` `` and `---` rules.
List<Widget> renderChangelogMarkdown(BuildContext context, String md) {
  final c = context.c;
  final out = <Widget>[];
  final lines = md.split('\n');
  final para = <String>[];

  void flush() {
    if (para.isEmpty) return;
    out.add(
      Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 4),
        child: _mdInline(
          context,
          para.join(' ').trim(),
          AppText.bodyMedium.copyWith(color: c.ink, height: 1.45),
        ),
      ),
    );
    para.clear();
  }

  for (var i = 0; i < lines.length; i++) {
    final raw = lines[i];
    final line = raw.trimRight();
    if (line.trim().isEmpty) {
      flush();
      continue;
    }
    if (line.startsWith('### ')) {
      flush();
      out.add(_mdHeading(context, line.substring(4), AppText.pageTitle, 26));
    } else if (line.startsWith('## ')) {
      flush();
      out.add(_mdHeading(context, line.substring(3), AppText.pageTitle, 22));
    } else if (line.startsWith('# ')) {
      flush();
      out.add(_mdHeading(context, line.substring(2), AppText.headerTitle, 16));
    } else if (line.startsWith('---')) {
      flush();
      out.add(
        Padding(
          padding: const EdgeInsets.only(top: 18, bottom: 12),
          child: Divider(height: 1, color: c.divider),
        ),
      );
    } else if (line.startsWith('- ') || RegExp(r'^\d+\. ').hasMatch(line)) {
      flush();
      final ordered = RegExp(r'^(\d+)\. ').firstMatch(line);
      final indent = line.startsWith('  - ') || line.startsWith('    - ');
      final text = line.replaceFirst(RegExp(r'^(\s*)(-|\d+\.)\s+'), '').trim();
      out.add(
        Padding(
          padding: EdgeInsets.only(top: 5, left: indent ? 34 : 18, right: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  ordered != null ? '${ordered.group(1)}.' : '•',
                  style: AppText.bodyMedium.copyWith(color: c.muted),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _mdInline(
                  context,
                  text,
                  AppText.bodyMedium.copyWith(color: c.ink, height: 1.45),
                ),
              ),
            ],
          ),
        ),
      );
    } else {
      para.add(line.trim());
    }
  }
  flush();
  return out;
}

Widget _mdHeading(
  BuildContext context,
  String text,
  TextStyle base,
  double top,
) {
  final c = context.c;
  return Padding(
    padding: EdgeInsets.only(top: top, bottom: 4),
    child: _mdInline(
      context,
      text,
      base.copyWith(color: c.ink, fontWeight: FontWeight.w600),
    ),
  );
}

/// One line of markdown with `**bold**` and `` `code` `` inline styles.
Widget _mdInline(BuildContext context, String text, TextStyle style) {
  final c = context.c;
  final spans = <TextSpan>[];
  final re = RegExp(r'\*\*(.+?)\*\*|`([^`]+)`');
  var last = 0;
  for (final m in re.allMatches(text)) {
    if (m.start > last) {
      spans.add(TextSpan(text: text.substring(last, m.start)));
    }
    final bold = m.group(1);
    final code = m.group(2);
    if (bold != null) {
      spans.add(
        TextSpan(
          text: bold,
          style: style.copyWith(fontWeight: FontWeight.w700),
        ),
      );
    } else if (code != null) {
      spans.add(
        TextSpan(
          text: code,
          style: style.copyWith(
            fontFamily: AppText.mono,
            fontSize: (style.fontSize ?? 14) - 1,
            color: c.ink,
            backgroundColor: c.neutral,
          ),
        ),
      );
    }
    last = m.end;
  }
  if (last < text.length) {
    spans.add(TextSpan(text: text.substring(last)));
  }
  return RichText(
    text: TextSpan(style: style, children: spans),
    softWrap: true,
  );
}
