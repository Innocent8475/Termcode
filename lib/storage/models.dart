import 'file_service.dart';

/// What protocol a saved connection speaks.
enum RemoteKind { ftp, ftpsExplicit, ftpsImplicit, sftp }

/// Per-protocol defaults (used by the connection form).
extension RemoteKindDefaults on RemoteKind {
  int get defaultPort => switch (this) {
        RemoteKind.ftp => 21,
        RemoteKind.ftpsExplicit => 21,
        RemoteKind.ftpsImplicit => 990,
        RemoteKind.sftp => 22,
      };

  String get label => switch (this) {
        RemoteKind.ftp => 'FTP',
        RemoteKind.ftpsExplicit => 'FTPS (explicit TLS)',
        RemoteKind.ftpsImplicit => 'FTPS (implicit TLS)',
        RemoteKind.sftp => 'SFTP (SSH)',
      };
}

/// Where a [StorageSource] comes from.
enum SourceKind { internal, demo, ftp, ubuntu }

class FtpConnection {
  FtpConnection({
    required this.id,
    required this.name,
    required this.host,
    this.port = 21,
    this.user = 'anonymous',
    this.password = '',
    this.passive = true,
    this.rootPath = '/',
    this.kind = RemoteKind.ftp,
    this.acceptBadCertificate = false,
    this.privateKeyPem = '',
    this.keyPassphrase = '',
    this.hostKey = '',
  });

  final String id;
  String name, host, user, password, rootPath;
  int port;
  bool passive;
  RemoteKind kind;

  /// FTPS: accept self-signed certificates.
  bool acceptBadCertificate;

  /// SFTP: OpenSSH private key (PEM). When empty, password login is used.
  String privateKeyPem, keyPassphrase;

  /// SFTP: SHA256 host key pinned on first connect (trust on first use).
  String hostKey;

  int get defaultPort => kind.defaultPort;

  String get kindLabel => kind.label;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'host': host,
        'port': port,
        'user': user,
        'password': password,
        'passive': passive,
        'rootPath': rootPath,
        'kind': kind.name,
        'acceptBadCertificate': acceptBadCertificate,
        'privateKeyPem': privateKeyPem,
        'keyPassphrase': keyPassphrase,
        'hostKey': hostKey,
      };

  factory FtpConnection.fromJson(Map<String, dynamic> j) => FtpConnection(
        id: j['id'] as String,
        name: j['name'] as String? ?? 'FTP',
        host: j['host'] as String? ?? '',
        port: (j['port'] as num?)?.toInt() ?? 21,
        user: j['user'] as String? ?? 'anonymous',
        password: j['password'] as String? ?? '',
        passive: j['passive'] as bool? ?? true,
        rootPath: j['rootPath'] as String? ?? '/',
        kind: RemoteKind.values
            .where((k) => k.name == (j['kind'] as String?))
            .firstOrNull ?? RemoteKind.ftp,
        acceptBadCertificate: j['acceptBadCertificate'] as bool? ?? false,
        privateKeyPem: j['privateKeyPem'] as String? ?? '',
        keyPassphrase: j['keyPassphrase'] as String? ?? '',
        hostKey: j['hostKey'] as String? ?? '',
      );

  FtpConnection copyWith({String? name, int? port}) => FtpConnection(
        id: id,
        name: name ?? this.name,
        host: host,
        port: port ?? this.port,
        user: user,
        password: password,
        passive: passive,
        rootPath: rootPath,
        kind: kind,
        acceptBadCertificate: acceptBadCertificate,
        hostKey: hostKey,
        privateKeyPem: privateKeyPem,
        keyPassphrase: keyPassphrase,
      );
}

/// A place the user can browse: internal storage, a saved remote, demo storage.
class StorageSource {
  const StorageSource({
    required this.id,
    required this.kind,
    required this.label,
    required this.subtitle,
    this.connection,
  });
  final String id;
  final SourceKind kind;
  final String label;
  final String subtitle;
  final FtpConnection? connection;
}

class RecentProject {
  const RecentProject(this.sourceId, this.path, this.name);
  final String sourceId, path, name;
  Map<String, dynamic> toJson() => {'s': sourceId, 'p': path, 'n': name};
  factory RecentProject.fromJson(Map<String, dynamic> j) =>
      RecentProject(j['s'] as String, j['p'] as String, j['n'] as String);
}

class FileClipboard {
  const FileClipboard(this.paths, this.cut, this.service);
  final List<String> paths;
  final bool cut;
  final FileService service;
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
