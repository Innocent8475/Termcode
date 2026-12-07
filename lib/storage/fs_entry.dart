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

/// The one sort order used by the project tree and the file manager:
/// folders first, then by [by] (name / modified / size / type), name as
/// the tie-breaker.
int compareFsEntries(FsEntry a, FsEntry b, String by) {
  if (a.isDir != b.isDir) return a.isDir ? -1 : 1;
  switch (by) {
    case 'modified':
      final c = (b.modified ?? DateTime(0)).compareTo(
        a.modified ?? DateTime(0),
      );
      if (c != 0) return c;
    case 'size':
      final c = (b.size ?? 0).compareTo(a.size ?? 0);
      if (c != 0) return c;
    case 'type':
      final c = _ext(a.name).compareTo(_ext(b.name));
      if (c != 0) return c;
  }
  return a.name.toLowerCase().compareTo(b.name.toLowerCase());
}

String _ext(String name) {
  final i = name.lastIndexOf('.');
  return i < 0 ? '' : name.substring(i + 1);
}

class FsException implements Exception {
  FsException(this.message);
  final String message;
  @override
  String toString() => message;
}
