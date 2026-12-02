class FsEntry {
  const FsEntry({
    required this.path,
    required this.name,
    required this.isDir,
    this.size,
    this.modified,
  });
  final String path;
  final String name;
  final bool isDir;
  final int? size;
  final DateTime? modified;

  bool get isHidden => name.startsWith('.');
}

class FsException implements Exception {
  FsException(this.message);
  final String message;
  @override
  String toString() => message;
}
