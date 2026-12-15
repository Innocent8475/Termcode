/// Tiny POSIX path helpers (works for local and remote paths).
String baseName(String p) {
  final t = p.endsWith('/') && p.length > 1 ? p.substring(0, p.length - 1) : p;
  final i = t.lastIndexOf('/');
  return i < 0 ? t : t.substring(i + 1);
}

String dirName(String p) {
  final t = p.endsWith('/') && p.length > 1 ? p.substring(0, p.length - 1) : p;
  final i = t.lastIndexOf('/');
  if (i < 0) return '.';
  if (i == 0) return '/';
  return t.substring(0, i);
}

String joinPath(String a, String b) => a.endsWith('/') ? '$a$b' : '$a/$b';

String extOf(String name) {
  final i = name.lastIndexOf('.');
  return i <= 0 ? '' : name.substring(i + 1).toLowerCase();
}

String stemOf(String name) {
  final i = name.lastIndexOf('.');
  return i <= 0 ? name : name.substring(0, i);
}

bool isInside(String path, String dir) =>
    path == dir || path.startsWith(dir.endsWith('/') ? dir : '$dir/');

String relativeTo(String path, String root) {
  if (path == root) return '';
  final r = root.endsWith('/') ? root : '$root/';
  return path.startsWith(r) ? path.substring(r.length) : path;
}

String humanSize(int? bytes) {
  if (bytes == null) return '-';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  if (bytes < 1024 * 1024 * 1024)
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
}
