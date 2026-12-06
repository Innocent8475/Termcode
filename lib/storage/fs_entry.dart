class FsEntry {
  const FsEntry({
    required this.path,
    required this.name,
    required this.isDir,
    this.size,
    this.modified,
    this.isSymlink = false,
  });
  final String path;
  final String name;
  final bool isDir;
  final int? size;
  final DateTime? modified;

  /// A symlink (visible as such in the tree and the file manager; opening a
  /// broken one fails with a clear message instead of being hidden).
  final bool isSymlink;

  bool get isHidden => name.startsWith('.');
}

class FsException implements Exception {
  FsException(this.message);
  final String message;
  @override
  String toString() => message;
}
