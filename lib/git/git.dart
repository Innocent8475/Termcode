/// Pure-Dart Git: talks to .git directly, no external binary needed.
/// Supports init/add/commit/log/status/branch/checkout and clone/fetch/pull/
/// push over HTTPS (basic auth) and SSH (password or key) via dartssh2.
library;

export 'git_config.dart';
export 'ignore.dart';
export 'index.dart';
export 'objects.dart';
export 'pack.dart';
export 'refs.dart';
export 'repo.dart';
export 'transport.dart';
