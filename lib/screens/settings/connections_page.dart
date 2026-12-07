import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:material_ui/material_ui.dart';

import '../../state/app_state.dart';
import '../../storage/fs_entry.dart';
import '../../storage/ftp_file_service.dart';
import '../../storage/models.dart';
import '../../storage/permission_service.dart';
import '../../storage/sftp_file_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_text.dart';
import '../../utils/nav.dart';
import '../../widgets/app_button.dart';
import '../../widgets/pressable.dart';
import '../../widgets/sheets.dart';
import '../../widgets/toast.dart';
import 'settings_widgets.dart';

class ConnectionsPage extends StatefulWidget {
  const ConnectionsPage({super.key});
  @override
  State<ConnectionsPage> createState() => _ConnectionsPageState();
}

class _ConnectionsPageState extends State<ConnectionsPage> {
  bool? _granted;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    final g = await StoragePermission.granted();
    if (mounted) setState(() => _granted = g);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = context.c;
    return SettingsScaffold(
      title: 'Connections',
      children: [
        SGroup(
          label: 'Internal storage',
          rows: [
            SRow(
              icon: IconsaxPlusBroken.shield_tick,
              title: 'All files access',
              subtitle: !StoragePermission.needed
                  ? 'Not needed on this platform'
                  : (_granted == null
                        ? 'Checking...'
                        : (_granted! ? 'Granted' : 'Not granted')),
              trailing: (StoragePermission.needed && _granted == false)
                  ? Text('Grant', style: AppText.label.copyWith(color: c.ink))
                  : null,
              onTap: (StoragePermission.needed && _granted == false)
                  ? () async {
                      await StoragePermission.request();
                      _check();
                    }
                  : null,
            ),
          ],
        ),
        SGroup(
          label: 'Remote connections',
          footer:
              'FTP, FTPS (explicit and implicit TLS) and SFTP (SSH, '
              'password or private key). Open them from Open folder.',
          rows: [
            if (s.connections.isEmpty)
              Padding(
                padding: const EdgeInsets.all(20),
                child: Text(
                  'No connections yet',
                  style: AppText.small.copyWith(color: c.muted),
                ),
              ),
            for (final cn in s.connections)
              SRow(
                icon: cn.kind == RemoteKind.sftp
                    ? IconsaxPlusBroken.security_card
                    : IconsaxPlusBroken.cloud_connection,
                title: cn.name,
                subtitle:
                    '${cn.kindLabel.toLowerCase()} · ${cn.user}@${cn.host}:${cn.port}',
                onTap: () =>
                    pushPage(context, ConnectionFormPage(existing: cn)),
                trailing: Pressable(
                  scale: 0.9,
                  onTap: () async {
                    final ok = await confirmDialog(
                      context,
                      title: 'Delete ${cn.name}?',
                      message: 'The saved connection will be removed.',
                      confirmLabel: 'Delete',
                      destructive: true,
                    );
                    if (ok) s.deleteConnection(cn.id);
                  },
                  builder: (_, _) => Padding(
                    padding: const EdgeInsets.all(8),
                    child: Icon(
                      IconsaxPlusBroken.trash,
                      size: 22,
                      color: c.muted,
                    ),
                  ),
                ),
              ),
            SRow(
              icon: IconsaxPlusBroken.add,
              title: 'Add connection',
              onTap: () => pushPage(context, const ConnectionFormPage()),
            ),
          ],
        ),
        SGroup(
          label: 'Quick FTP server in Termux',
          rows: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              child: Text(
                'In Termux:\npkg install python\npip install pyftpdlib\npython -m pyftpdlib -p 2121 -w -d ~\n\n'
                'Then add an FTP connection to 127.0.0.1 port 2121.\n'
                'For SFTP: pkg install openssh, then sshd and use port 8022.',
                style: AppText.monoSmall.copyWith(color: c.ink),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class ConnectionFormPage extends StatefulWidget {
  const ConnectionFormPage({super.key, this.existing});
  final FtpConnection? existing;
  @override
  State<ConnectionFormPage> createState() => _ConnectionFormPageState();
}

class _ConnectionFormPageState extends State<ConnectionFormPage> {
  late final TextEditingController _name,
      _host,
      _port,
      _user,
      _pass,
      _root,
      _key,
      _keyPass;
  late bool _passive, _acceptBadCert;
  late RemoteKind _kind;
  bool _testing = false;
  bool _portTouched = false;
  String _hostKey = '';

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _name = TextEditingController(text: e?.name ?? '');
    _host = TextEditingController(text: e?.host ?? '');
    _port = TextEditingController(text: '${e?.port ?? 21}');
    _user = TextEditingController(text: e?.user ?? 'anonymous');
    _pass = TextEditingController(text: e?.password ?? '');
    _root = TextEditingController(text: e?.rootPath ?? '/');
    _key = TextEditingController(text: e?.privateKeyPem ?? '');
    _keyPass = TextEditingController(text: e?.keyPassphrase ?? '');
    _kind = e?.kind ?? RemoteKind.ftp;
    _hostKey = e?.hostKey ?? '';
    _passive = e?.passive ?? true;
    _acceptBadCert = e?.acceptBadCertificate ?? false;
    _port.addListener(_onPortChanged);
  }

  void _onPortChanged() => _portTouched = true;

  void _setKind(RemoteKind k) {
    setState(() {
      _kind = k;
      // follow the protocol default unless the port was edited by hand
      if (!_portTouched) {
        _port.text = '${k.defaultPort}';
      }
    });
  }

  @override
  void dispose() {
    _port.removeListener(_onPortChanged);
    for (final c in [
      _name,
      _host,
      _port,
      _user,
      _pass,
      _root,
      _key,
      _keyPass,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  FtpConnection _build() {
    final host = _host.text.trim();
    return FtpConnection(
      id:
          widget.existing?.id ??
          DateTime.now().millisecondsSinceEpoch.toString(),
      name: _name.text.trim().isEmpty ? host : _name.text.trim(),
      host: host,
      port: int.tryParse(_port.text.trim()) ?? _kind.defaultPort,
      user: _user.text.trim().isEmpty ? 'anonymous' : _user.text.trim(),
      password: _pass.text,
      passive: _passive,
      rootPath: _root.text.trim().isEmpty ? '/' : _root.text.trim(),
      kind: _kind,
      acceptBadCertificate: _acceptBadCert,
      privateKeyPem: _kind == RemoteKind.sftp ? _key.text.trim() : '',
      keyPassphrase: _kind == RemoteKind.sftp ? _keyPass.text : '',
      // the pinned key only belongs to the same host and port
      hostKey:
          (widget.existing != null &&
              widget.existing!.host == host &&
              widget.existing!.port ==
                  (int.tryParse(_port.text.trim()) ?? _kind.defaultPort))
          ? _hostKey
          : '',
    );
  }

  Future<void> _test() async {
    if (_host.text.trim().isEmpty) {
      showToast(context, 'Enter a host');
      return;
    }
    setState(() => _testing = true);
    final cn = _build();
    try {
      if (cn.kind == RemoteKind.sftp) {
        final svc = SftpFileService(
          SshConnection(
            host: cn.host,
            port: cn.port,
            user: cn.user,
            password: cn.password,
            privateKeyPem: cn.privateKeyPem.isEmpty ? null : cn.privateKeyPem,
            keyPassphrase: cn.keyPassphrase.isEmpty ? null : cn.keyPassphrase,
            acceptAnyHostKey: cn.acceptBadCertificate,
            hostKeyFingerprint: cn.hostKey.isEmpty ? null : cn.hostKey,
          ),
        );
        try {
          final items = await svc.list(svc.rootPath);
          if (mounted)
            showToast(
              context,
              'Connected. ${items.length} items in ${svc.rootPath}',
            );
        } finally {
          await svc.close();
        }
      } else {
        final svc = FtpFileService(cn);
        try {
          final items = await svc.list(svc.rootPath);
          if (mounted)
            showToast(
              context,
              'Connected. ${items.length} items in ${svc.rootPath}',
            );
        } finally {
          await svc.close();
        }
      }
    } on FsException catch (e) {
      if (mounted) showToast(context, e.message);
    } catch (e) {
      if (mounted) showToast(context, '$e');
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  void _save() {
    final host = _host.text.trim();
    if (host.isEmpty) {
      showToast(context, 'Enter a host');
      return;
    }
    AppScope.read(context).saveConnection(_build());
    Navigator.pop(context);
  }

  Widget _field(
    String label,
    TextEditingController ctl, {
    bool obscure = false,
    TextInputType? keyboard,
    String? hint,
    int minLines = 1,
  }) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppText.caption.copyWith(color: c.muted)),
          TextField(
            controller: ctl,
            obscureText: obscure,
            keyboardType: keyboard,
            autocorrect: false,
            minLines: minLines,
            maxLines: minLines > 1 ? 6 : 1,
            cursorColor: c.ink,
            style: AppText.input.copyWith(
              color: c.ink,
              fontFamily: minLines > 1 ? AppText.mono : null,
            ),
            decoration: InputDecoration(
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 6),
              border: InputBorder.none,
              hintText: hint,
              hintStyle: AppText.input.copyWith(color: c.hint),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final sftp = _kind == RemoteKind.sftp;
    return SettingsScaffold(
      title: widget.existing == null ? 'New connection' : 'Edit connection',
      children: [
        SGroup(
          label: 'Protocol',
          rows: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final k in RemoteKind.values)
                    ChoiceChipButton(
                      label: switch (k) {
                        RemoteKind.ftp => 'FTP',
                        RemoteKind.ftpsExplicit => 'FTPS',
                        RemoteKind.ftpsImplicit => 'FTPS 990',
                        RemoteKind.sftp => 'SFTP',
                      },
                      selected: _kind == k,
                      onTap: () => _setKind(k),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Text(switch (_kind) {
                RemoteKind.ftp => 'Plain FTP, no encryption.',
                RemoteKind.ftpsExplicit => 'Connects in the clear, then upgrades with AUTH TLS (port 21).',
                RemoteKind.ftpsImplicit =>
                  'TLS from the first byte (legacy port 990).',
                RemoteKind.sftp =>
                  'SSH file transfer: password or private key login.',
              }, style: AppText.small.copyWith(color: c.muted)),
            ),
          ],
        ),
        SGroup(
          label: 'Server',
          rows: [
            _field('Name', _name, hint: 'My server'),
            _field(
              'Host',
              _host,
              hint: '192.168.1.10',
              keyboard: TextInputType.url,
            ),
            _field('Port', _port, keyboard: TextInputType.number),
            _field('Start folder', _root),
          ],
        ),
        SGroup(
          label: 'Login',
          rows: [
            _field('Username', _user),
            _field(
              _kind == RemoteKind.sftp
                  ? 'Password (optional with a key)'
                  : 'Password',
              _pass,
              obscure: true,
            ),
            if (sftp) ...[
              _field(
                'Private key (OpenSSH PEM)',
                _key,
                hint: '-----BEGIN OPENSSH PRIVATE KEY-----',
                minLines: 3,
              ),
              _field('Key passphrase', _keyPass, obscure: true),
              if (_hostKey.isNotEmpty)
                SRow(
                  icon: IconsaxPlusBroken.shield_tick,
                  title: 'Saved host key',
                  subtitle: _hostKey,
                  trailing: Text(
                    'Forget',
                    style: AppText.label.copyWith(color: context.c.ink),
                  ),
                  onTap: () => setState(() => _hostKey = ''),
                ),
            ],
            if (!sftp)
              SToggle(
                icon: IconsaxPlusBroken.global,
                title: 'Passive mode',
                value: _passive,
                onChanged: (v) => setState(() => _passive = v),
              ),
            SToggle(
              icon: IconsaxPlusBroken.shield_slash,
              title: sftp
                  ? 'Accept a changed host key'
                  : 'Accept self-signed certificate',
              value: _acceptBadCert,
              onChanged: (v) => setState(() => _acceptBadCert = v),
            ),
          ],
        ),
        const SizedBox(height: 24),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: AppButton(
            label: _testing ? 'Testing...' : 'Test connection',
            icon: IconsaxPlusBroken.wifi,
            kind: AppButtonKind.secondary,
            onTap: _testing ? null : _test,
          ),
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: AppButton(
            label: 'Save',
            icon: IconsaxPlusBroken.tick_circle,
            onTap: _save,
          ),
        ),
        const SizedBox(height: 20),
      ],
    );
  }
}
