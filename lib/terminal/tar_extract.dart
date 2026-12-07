import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Result of a tar extraction: counts and the first few errors. A report is
/// "successful" when no entry failed (skipping device nodes & fifos is
/// expected — Android apps cannot mknod).
class TarExtractReport {
  TarExtractReport({
    required this.files,
    required this.dirs,
    required this.symlinks,
    required this.hardlinks,
    required this.skipped,
    required this.errors,
    required this.sampleErrors,
    required this.bytes,
    required this.duration,
  });

  final int files;
  final int dirs;
  final int symlinks;
  final int hardlinks;
  final int skipped;
  final int errors;
  final List<String> sampleErrors;
  final int bytes;

  /// Wall-clock time of the whole extraction (download excluded).
  final Duration duration;

  bool get ok => errors == 0;

  @override
  String toString() =>
      'files=$files dirs=$dirs symlinks=$symlinks hardlinks=$hardlinks '
      'skipped=$skipped errors=$errors bytes=$bytes';
}

/// A pure-Dart tar + gzip extractor with real tar semantics. The previous
/// implementation treated PAX/GNU meta records ("x", "g", "L", "K") as
/// regular files, which littered the rootfs with "PaxHeaders" junk and lost
/// the entries those records described. This one interprets them:
///
///   * PAX per-entry ("x") and global ("g") records: `path`, `linkpath`,
///     `size`, `mode` are merged into the following entry.
///   * GNU long-name ("L") / long-link ("K") records override the next
///     entry's name / linkname.
///   * ustar "prefix" field is joined with the name.
///   * type "1" hard links are materialised by copying the target (Android
///     SELinux denies link(2) to apps, so a real hard link is impossible).
///   * Entry names are sanitised: "." dropped, ".." must stay inside the
///     destination — "../evil" style tarballs cannot escape [destDir].
///
/// No Flutter dependency: the Ubuntu service runs it inside a background
/// isolate and forwards [onProgress] (entries done, bytes written) to the UI.
class TarExtractor {
  TarExtractor(this.destDir, {this.onProgress});

  /// Destination the archive is unpacked into (created if missing).
  final String destDir;

  /// Called about every 400 entries: (entries done, bytes written).
  final void Function(int entries, int bytes)? onProgress;

  // tar type flags
  static const int _regular = 0x30; // '0'
  static const int _hardlink = 0x31; // '1'
  static const int _symlink = 0x32; // '2'
  static const int _chardev = 0x33; // '3'
  static const int _blockdev = 0x34; // '4'
  static const int _dir = 0x35; // '5'
  static const int _fifo = 0x36; // '6'
  static const int _contiguous = 0x37; // '7'
  static const int _paxEntry = 0x78; // 'x'
  static const int _paxGlobal = 0x67; // 'g'
  static const int _gnuLongName = 0x4c; // 'L'
  static const int _gnuLongLink = 0x4b; // 'K'

  static const int _defaultDirMode = 0x1ed; // 0755
  static const int _defaultFileMode = 0x1a4; // 0644

  int _files = 0;
  int _dirs = 0;
  int _symlinks = 0;
  int _hardlinks = 0;
  int _skipped = 0;
  int _errors = 0;
  int _bytes = 0;
  int _entries = 0;
  final List<String> _sampleErrors = <String>[];

  // Modes are applied in one batched pass at the end (grouped, ≤ 400 paths
  // per chmod call) instead of one process per file — the old approach
  // spawned ~2000 processes and froze the app for minutes.
  final Map<String, List<String>> _modeGroups = <String, List<String>>{};
  final List<(String, String)> _pendingHardlinks = <(String, String)>[];

  late Stopwatch _clock;

  /// Unpacks the gzip-compressed tar at [tgz] into [destDir].
  Future<TarExtractReport> extractGzFile(String tgz) async {
    _clock = Stopwatch()..start();
    Directory(destDir).createSync(recursive: true);

    // Rootfs archives decompress to ~100 MB; one gzip decode pass is both
    // the fastest and the simplest shape for block access.
    final builder = BytesBuilder(copy: false);
    await for (final chunk in File(tgz).openRead().transform(gzip.decoder)) {
      builder.add(chunk);
    }
    final r = _BlockReader(builder.takeBytes());
    await _readArchive(r);
    await _applyModes();
    await _resolveHardlinks();
    _clock.stop();
    return TarExtractReport(
      files: _files,
      dirs: _dirs,
      symlinks: _symlinks,
      hardlinks: _hardlinks,
      skipped: _skipped,
      errors: _errors,
      sampleErrors: List.unmodifiable(_sampleErrors.take(8)),
      bytes: _bytes,
      duration: _clock.elapsed,
    );
  }

  // ---------------------------------------------------------- archive walk

  Future<void> _readArchive(_BlockReader r) async {
    var globalPax = const <String, String>{};
    var pendingPax = const <String, String>{};
    String? pendingLongName;
    String? pendingLongLink;

    while (true) {
      final header = r.readBlock();
      if (header == null) break; // EOF
      if (header.every((b) => b == 0)) break; // end-of-archive block
      _entries++;
      if (_entries % 400 == 0) onProgress?.call(_entries, _bytes);

      if (!_checksumOk(header)) {
        // A single bad block means the archive is corrupt — everything
        // after it is unreliable, so stop instead of scraping junk.
        _fail('corrupt archive: bad header checksum at entry $_entries');
        return;
      }

      final type = header[156];
      var size = _octal(header, 124, 12);
      var name = _string(header, 0, 100);
      final prefix = _string(header, 345, 155);
      if (prefix.isNotEmpty) name = '$prefix/$name';
      var mode = _octal(header, 100, 8);
      var linkname = _string(header, 157, 100);
      var dataEnd = r.align(r.pos + size);

      // --- meta records ------------------------------------------------
      if (type == _paxGlobal || type == _paxEntry) {
        final records = _parsePax(r.readBytes(size));
        if (type == _paxGlobal) {
          globalPax = records;
        } else {
          pendingPax = records;
        }
        r.seek(dataEnd);
        continue;
      }
      if (type == _gnuLongName || type == _gnuLongLink) {
        final long = _cString(r.readBytes(size));
        if (type == _gnuLongName) {
          pendingLongName = long;
        } else {
          pendingLongLink = long;
        }
        r.seek(dataEnd);
        continue;
      }

      // --- meta records apply to the entry that follows them -----------
      if (pendingPax.isNotEmpty) {
        final p = pendingPax;
        final path = p['path'];
        if (path != null && path.isNotEmpty) name = path;
        final linkpath = p['linkpath'];
        if (linkpath != null && linkpath.isNotEmpty) linkname = linkpath;
        final paxSize = int.tryParse(p['size'] ?? '', radix: 10);
        if (paxSize != null) {
          size = paxSize;
          dataEnd = r.align(r.pos + size); // the PAX size overrides the header
        }
        final paxMode = int.tryParse(p['mode'] ?? '', radix: 8);
        if (paxMode != null) mode = paxMode;
        pendingPax = const <String, String>{};
      }
      if (globalPax.isNotEmpty) {
        name = globalPax['path'] ?? name;
        linkname = globalPax['linkpath'] ?? linkname;
      }
      if (pendingLongName != null) {
        name = pendingLongName;
        pendingLongName = null;
      }
      if (pendingLongLink != null) {
        linkname = pendingLongLink;
        pendingLongLink = null;
      }

      // --- entries -----------------------------------------------------
      final safeName = _sanitize(name);
      if (safeName == null) {
        _fail('unsafe entry name skipped: "$name"');
        r.seek(dataEnd);
        continue;
      }
      final path = '$destDir/$safeName';

      switch (type) {
        case _regular:
        case 0:
        case _contiguous:
          await _extractFile(r, path, size, mode, dataEnd);
        case _dir:
          try {
            Directory(path).createSync(recursive: true);
            _dirs++;
            _rememberMode(path, mode, _defaultDirMode);
          } catch (e) {
            _fail('directory "$path": $e');
          }
        case _symlink:
          try {
            Directory(path).parent.createSync(recursive: true);
            if (FileSystemEntity.typeSync(path, followLinks: false) ==
                FileSystemEntityType.notFound) {
              Link(path).createSync(linkname);
            }
            _symlinks++;
          } catch (e) {
            _fail('symlink "$safeName" -> "$linkname": $e');
          }
        case _hardlink:
          _pendingHardlinks.add((linkname, path));
          _hardlinks++;
        case _chardev:
        case _blockdev:
        case _fifo:
          // Android forbids mknod for apps; proot fakes these well enough.
          _skipped++;
        default:
          _skipped++;
          _fail(
            'unsupported entry type "${String.fromCharCode(type)}" '
            'for "$safeName"',
          );
      }
      // Always realign: failed entries must not desync the block stream.
      r.seek(dataEnd);
    }
    onProgress?.call(_entries, _bytes);
  }

  Future<void> _extractFile(
    _BlockReader r,
    String path,
    int size,
    int mode,
    int dataEnd,
  ) async {
    try {
      final parent = Directory(File(path).parent.path);
      if (!parent.existsSync()) parent.createSync(recursive: true);
      final sink = File(path).openSync(mode: FileMode.write);
      try {
        while (size > 0) {
          final chunk = r.readChunk(size);
          sink.writeFromSync(chunk);
          size -= chunk.length;
          _bytes += chunk.length;
        }
      } finally {
        sink.flushSync();
        sink.closeSync();
      }
      _files++;
      _rememberMode(path, mode, _defaultFileMode);
    } catch (e) {
      _fail('file "$path": $e');
      r.seek(dataEnd); // partial writes must not desync the stream
    }
  }

  /// Registers [path] for the batched chmod pass unless its mode already
  /// equals what file creation gave it ([defaultMode]).
  void _rememberMode(String path, int mode, int defaultMode) {
    final m = mode & 0xfff; // 0o7777: keep setuid/setgid/sticky bits
    if (m == 0 || m == defaultMode) return;
    _modeGroups.putIfAbsent(m.toRadixString(8), () => <String>[]).add(path);
  }

  Future<void> _applyModes() async {
    if (_modeGroups.isEmpty) return;
    final chmod = Platform.isAndroid ? '/system/bin/chmod' : 'chmod';
    for (final entry in _modeGroups.entries) {
      final mode = entry.key;
      final paths = entry.value;
      for (var i = 0; i < paths.length; i += 400) {
        final batch = paths.skip(i).take(400).toList();
        try {
          final result = await Process.run(chmod, [mode, ...batch]);
          if (result.exitCode != 0) {
            _fail(
              'chmod $mode batch failed: '
              '${(result.stderr as String).trim().split('\n').first}',
            );
          }
        } catch (e) {
          _fail('chmod $mode batch: $e');
        }
      }
    }
  }

  /// Hard links cannot be created by Android apps (SELinux denies link(2)),
  /// and a dangling link would break dpkg: copy the target's bytes instead.
  Future<void> _resolveHardlinks() async {
    for (final (target, path) in _pendingHardlinks) {
      final resolved = _resolveLinkTarget(target, path);
      try {
        if (resolved == null) {
          throw 'target outside rootfs';
        }
        final src = File(resolved);
        if (!src.existsSync()) {
          throw 'target missing';
        }
        Directory(File(path).parent.path).createSync(recursive: true);
        src.copySync(path);
      } catch (e) {
        _fail('hard link "$path" -> "$target": $e');
      }
    }
  }

  /// Hard-link targets in tar are absolute ("/usr/lib/…") or relative to the
  /// archive root ("usr/bin/perl"); both are re-rooted into [destDir]. Some
  /// tar writers name the target relative to the link's directory or by bare
  /// basename, so those are the fallbacks. [linkPath] is the host path of the
  /// link being created; [target] is the guest-scope name from the archive.
  String? _resolveLinkTarget(String target, String linkPath) {
    final linkDir = _dirName(linkPath);
    String? guest(String name) {
      final safe = _sanitize(name);
      return safe == null ? null : '$destDir/$safe';
    }

    String? nextToLink(String name) {
      // only simple names ("gzip", "real"), no "..": the link's directory
      // is a host path and the name may not climb out of it
      if (name.isEmpty || name.contains('..')) return null;
      return '$linkDir/$name';
    }

    final candidates = <String?>[
      if (target.startsWith('/')) guest(target),
      guest(target), // GNU tar: relative to the archive root
      nextToLink(target), // relative to the link's own directory
      nextToLink(_basename(target)), // bare basename
    ];
    for (final c in candidates) {
      if (c == null) continue;
      if (FileSystemEntity.typeSync(c, followLinks: false) ==
          FileSystemEntityType.file) {
        return c;
      }
    }
    return null;
  }

  // ---------------------------------------------------------- helpers

  void _fail(String message) {
    _errors++;
    if (_sampleErrors.length < 8) _sampleErrors.add(message);
  }

  static String _dirName(String path) {
    final i = path.lastIndexOf('/');
    return i <= 0 ? '' : path.substring(0, i);
  }

  static String _basename(String path) {
    final i = path.lastIndexOf('/');
    return i < 0 ? path : path.substring(i + 1);
  }

  /// Drops "./" segments, empty parts and trailing slashes; returns null when
  /// the name would escape the destination (".." at the root).
  static String? _sanitize(String raw) {
    if (raw.isEmpty) return null;
    final parts = <String>[];
    for (final seg in raw.split('/')) {
      if (seg.isEmpty || seg == '.') continue;
      if (seg == '..') {
        if (parts.isEmpty) return null;
        parts.removeLast();
        continue;
      }
      parts.add(seg);
    }
    if (parts.isEmpty) return null;
    return parts.join('/');
  }

  static bool _checksumOk(Uint8List h) {
    final stored = _octal(h, 148, 8);
    var unsigned = 0;
    var signed = 0;
    for (var i = 0; i < 512; i++) {
      // The checksum field itself counts as eight spaces.
      final v = (i >= 148 && i < 156) ? 0x20 : h[i];
      unsigned += v;
      signed += v < 128 ? v : v - 256; // some old tars used signed chars
    }
    return stored == unsigned || stored == signed;
  }

  static String _string(Uint8List h, int start, int len) {
    var end = start;
    final stop = start + len;
    while (end < stop && h[end] != 0) {
      end++;
    }
    return utf8.decode(h.sublist(start, end), allowMalformed: true);
  }

  static String _cString(Uint8List b) {
    var end = 0;
    while (end < b.length && b[end] != 0) {
      end++;
    }
    return utf8.decode(b.sublist(0, end), allowMalformed: true);
  }

  static int _octal(Uint8List h, int start, int len) {
    // GNU base-256 encoding: high bit of the first byte set.
    if (h[start] & 0x80 != 0) {
      var v = 0;
      for (var i = start; i < start + len; i++) {
        v = (v << 8) | h[i];
      }
      return v;
    }
    final s = _string(h, start, len).trim();
    return s.isEmpty ? 0 : int.tryParse(s, radix: 8) ?? 0;
  }

  /// PAX records: `"<len> <key>=<value>\n"` where len includes its own
  /// digits, the space and the trailing newline.
  static Map<String, String> _parsePax(Uint8List data) {
    final out = <String, String>{};
    final text = utf8.decode(data, allowMalformed: true);
    var pos = 0;
    while (pos < text.length) {
      final space = text.indexOf(' ', pos);
      if (space <= 0) break;
      final len = int.tryParse(text.substring(pos, space));
      if (len == null || len <= 0 || pos + len > text.length) break;
      final record = text.substring(space + 1, pos + len);
      final eq = record.indexOf('=');
      if (eq > 0) {
        var value = record.substring(eq + 1);
        if (value.endsWith('\n')) {
          value = value.substring(0, value.length - 1);
        }
        out[record.substring(0, eq)] = value;
      }
      pos += len;
    }
    return out;
  }
}

/// Random access over the decompressed archive: blocks, raw data regions and
/// seekable positions, so a failed entry can never desync the stream.
class _BlockReader {
  _BlockReader(this._data);

  static const int _block = 512;

  final Uint8List _data;
  int pos = 0;

  /// Next 512-byte block, or null at EOF.
  Uint8List? readBlock() {
    if (pos + _block > _data.length) return null;
    final b = Uint8List.sublistView(_data, pos, pos + _block);
    pos += _block;
    return b;
  }

  int align(int p) => (p + _block - 1) ~/ _block * _block;

  void seek(int p) => pos = p < _data.length ? p : _data.length;

  /// Raw [size]-byte region (metadata records are small by definition).
  Uint8List readBytes(int size) {
    final end = pos + size > _data.length ? _data.length : pos + size;
    final out = Uint8List.sublistView(_data, pos, end);
    pos = end;
    return out;
  }

  /// Up to [size] bytes in one view (the archive is already in memory).
  Uint8List readChunk(int size) => readBytes(size);
}
