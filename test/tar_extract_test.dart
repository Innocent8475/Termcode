import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:termcode/terminal/tar_extract.dart';

// tar modes are octal; Dart has no octal literals, so hex is used.
const m644 = 0x1a4; // 0644
const m755 = 0x1ed; // 0755
const m700 = 0x1c0; // 0700
const m600 = 0x180; // 0600
const m4755 = 0x9ed; // 04755 (setuid)
const m2755 = 0x5ed; // 02755 (setgid)

/// Minimal ustar/PAX writer used to build the test archives.
class TarBuilder {
  TarBuilder();

  // Dart has no octal literals and '\0' is not a NUL escape (it is the
  // string "0"), so NULs are spelled out explicitly.
  static const String nul = '\u0000';

  final BytesBuilder _out = BytesBuilder();

  void header(
    String name, {
    int mode = m644,
    required int size,
    int type = 0x30, // '0'
    String linkname = '',
    String prefix = '',
  }) {
    final h = Uint8List(512);
    void put(int off, String s, int len) {
      final b = ascii.encode(s);
      h.setRange(off, off + (b.length < len ? b.length : len), b);
    }

    put(0, name, 100);
    put(100, '${mode.toRadixString(8).padLeft(7, '0')}$nul', 8);
    put(108, '0000000$nul', 8); // uid
    put(116, '0000000$nul', 8); // gid
    put(124, '${size.toRadixString(8).padLeft(11, '0')}$nul', 12);
    put(136, '00000000000$nul', 12); // mtime
    h[156] = type;
    put(157, linkname, 100);
    put(257, 'ustar$nul', 6);
    put(263, '00', 2);
    put(265, 'z', 32); // uname
    put(297, 'z', 32); // gname
    put(329, '0000000$nul', 8); // devmajor
    put(337, '0000000$nul', 8); // devminor
    put(345, prefix, 155);
    for (var i = 148; i < 156; i++) {
      h[i] = 0x20; // checksum field counts as spaces
    }
    var sum = 0;
    for (final b in h) {
      sum += b;
    }
    put(148, '${sum.toRadixString(8).padLeft(6, '0')}$nul ', 8);
    _out.add(h);
  }

  void data(String content) {
    final b = utf8.encode(content);
    _out.add(b);
    final pad = (512 - b.length % 512) % 512;
    if (pad > 0) _out.add(Uint8List(pad));
  }

  void file(String name, String content, {int mode = m644}) {
    header(name, size: content.length, mode: mode);
    data(content);
  }

  void dir(String name, {int mode = 0x1ed}) {
    header(name, size: 0, type: 0x35, mode: mode); // '5'
  }

  void symlink(String name, String target) {
    header(name, size: 0, type: 0x32, linkname: target); // '2'
  }

  void hardlink(String name, String target) {
    header(name, size: 0, type: 0x31, linkname: target); // '1'
  }

  /// A PAX per-entry record, named like GNU tar names them — the exact
  /// shape that used to be extracted as a "PaxHeaders" entry.
  void paxEntry(String pseudoName, Map<String, String> records) {
    final buf = StringBuffer();
    records.forEach((k, v) {
      final body = '$k=$v\n';
      // the record length includes its own digits and the space
      var len = body.length + 1;
      while ('$len'.length + 1 + body.length != len) {
        len++;
      }
      buf.write('$len $body');
    });
    final s = buf.toString();
    header(pseudoName, size: s.length, type: 0x78); // 'x'
    data(s);
  }

  void gnuLongName(String longName, {bool link = false}) {
    final s = '$longName$nul';
    header('././@LongLink', size: s.length, type: link ? 0x4b : 0x4c);
    data(s);
  }

  void end() {
    _out.add(Uint8List(1024)); // two zero blocks
  }

  Uint8List bytes() => _out.toBytes();
}

Future<(TarExtractReport, Directory)> extract(Uint8List tar) async {
  final tmp = Directory.systemTemp.createTempSync('tar_extract_test');
  final tgz = File('${tmp.path}/a.tar.gz');
  tgz.writeAsBytesSync(gzip.encode(tar));
  final dest = Directory('${tmp.path}/out')..createSync();
  final report = await TarExtractor(dest.path).extractGzFile(tgz.path);
  return (report, dest);
}

void main() {
  test('regular files, directories, symlinks and exact modes', () async {
    final t = TarBuilder()
      ..dir('etc')
      ..file('etc/motd', 'hello\n', mode: m644)
      ..file('usr/bin/tool', '#!/bin/sh\n', mode: m755)
      ..file('root/secret', 'x', mode: m700)
      ..file('var/lock', '', mode: m600)
      ..symlink('etc/alt', '/etc/motd')
      ..symlink('usr/bin/tool-link', 'tool');
    t.end();
    final (r, dest) = await extract(t.bytes());
    expect(r.ok, isTrue, reason: r.sampleErrors.join('; '));
    expect(r.files, 4);
    expect(r.dirs, 1);
    expect(r.symlinks, 2);
    expect(modeOf('${dest.path}/usr/bin/tool'), 'rwxr-xr-x');
    expect(modeOf('${dest.path}/etc/motd'), 'rw-r--r--');
    expect(modeOf('${dest.path}/root/secret'), 'rwx------');
    expect(modeOf('${dest.path}/var/lock'), 'rw-------');
    expect(File('${dest.path}/var/lock').readAsStringSync(), '');
    expect(Link('${dest.path}/etc/alt').targetSync(), '/etc/motd');
    expect(Link('${dest.path}/usr/bin/tool-link').targetSync(), 'tool');
  });

  test(
    'PAX records are metadata: no PaxHeaders junk, overrides applied',
    () async {
      // exactly the shape of the ubuntu-base tarball: a PAX record named
      // "<dir>/PaxHeaders.XXX/<file>" followed by the real file
      final t = TarBuilder()
        ..dir('etc/dpkg')
        ..paxEntry('./PaxHeaders/etc/dpkg/dpkg.cfg', {
          'mtime': '1650362560.492139887',
          'atime': '1650362560.492139887',
        })
        ..file('etc/dpkg/dpkg.cfg', 'quiet\n', mode: m644)
        // long path that only fits through a PAX path record
        ..paxEntry('etc/deep/PaxHeaders.987/l', {
          'path': 'a/' * 80 + 'leaf.txt',
        })
        ..file('l', 'content', mode: m644);
      t.end();
      final (r, dest) = await extract(t.bytes());
      expect(r.ok, isTrue, reason: r.sampleErrors.join('; '));
      var pax = 0;
      for (final e in dest.listSync(recursive: true, followLinks: false)) {
        final n = e.path.split('/').last;
        if (n.startsWith('PaxHeaders') || n.startsWith('@PaxHeader')) pax++;
      }
      expect(pax, 0, reason: 'PAX record was extracted as a real entry');
      expect(
        File('${dest.path}/etc/dpkg/dpkg.cfg').readAsStringSync(),
        'quiet\n',
      );
      expect(
        File('${dest.path}/${'a/' * 80}leaf.txt').readAsStringSync(),
        'content',
      );
    },
  );

  test('PAX linkpath drives a symlink target', () async {
    final t = TarBuilder()
      ..file('usr/bin/real', 'data', mode: m755)
      ..paxEntry('usr/bin/PaxHeaders.2/l', {'linkpath': 'real'})
      ..symlink('l', 'placeholder');
    t.end();
    final (r, dest) = await extract(t.bytes());
    expect(r.ok, isTrue, reason: r.sampleErrors.join('; '));
    expect(Link('${dest.path}/l').targetSync(), 'real');
  });

  test('hard links are materialised as real copies of their target', () async {
    final t = TarBuilder()
      ..file('usr/bin/perl', 'PERLDATA', mode: m755)
      ..hardlink('usr/bin/perl5.34.0', 'usr/bin/perl') // root-relative
      ..file('usr/bin/gzip', 'GZ', mode: m755)
      ..hardlink('usr/bin/uncompress', 'gzip') // relative to the link's dir
      ..hardlink('usr/bin/abs', '/usr/bin/perl'); // absolute target
    t.end();
    final (r, dest) = await extract(t.bytes());
    expect(r.ok, isTrue, reason: r.sampleErrors.join('; '));
    expect(r.hardlinks, 3);
    expect(
      File('${dest.path}/usr/bin/perl5.34.0').readAsStringSync(),
      'PERLDATA',
    );
    expect(File('${dest.path}/usr/bin/uncompress').readAsStringSync(), 'GZ');
    expect(File('${dest.path}/usr/bin/abs').readAsStringSync(), 'PERLDATA');
    // modes must match the target (0755), not a default 0644
    expect(modeOf('${dest.path}/usr/bin/uncompress'), 'rwxr-xr-x');
  });

  test('GNU long names and long link targets', () async {
    final long = List.filled(30, 'verylongdirectoryname').join('/');
    final t = TarBuilder()
      ..gnuLongName('$long/deep-file.txt')
      ..file('short', 'payload', mode: m644)
      ..gnuLongName('$long/../target', link: true)
      ..symlink('alias', 'x');
    t.end();
    final (r, dest) = await extract(t.bytes());
    expect(r.ok, isTrue, reason: r.sampleErrors.join('; '));
    expect(
      File('${dest.path}/$long/deep-file.txt').readAsStringSync(),
      'payload',
    );
    // linknames are stored verbatim: no resolution, no re-rooting
    expect(Link('${dest.path}/alias').targetSync(), '$long/../target');
  });

  test('ustar prefix field is joined with the name', () async {
    final t = TarBuilder()
      ..header('bash', prefix: 'usr/bin', size: 2, mode: m755);
    t.data('ok');
    t.end();
    final (r, dest) = await extract(t.bytes());
    expect(r.ok, isTrue, reason: r.sampleErrors.join('; '));
    expect(File('${dest.path}/usr/bin/bash').readAsStringSync(), 'ok');
  });

  test('path traversal is refused, absolute names are re-rooted', () async {
    final t = TarBuilder()
      ..file('../escape.txt', 'evil')
      ..file('/absolute.txt', 're-rooted', mode: m644)
      ..file('ok/../also-ok.txt', 'dotdot inside', mode: m644)
      ..file('a/../../b', 'would climb out', mode: m644);
    t.end();
    final (r, dest) = await extract(t.bytes());
    // both "../escape.txt" and "a/../../b" escape the destination root
    expect(r.errors, 2, reason: r.sampleErrors.join('; '));
    expect(File('${dest.path}/absolute.txt').readAsStringSync(), 're-rooted');
    expect(
      File('${dest.path}/also-ok.txt').readAsStringSync(),
      'dotdot inside',
    );
    expect(File('${dest.path}/b').existsSync(), isFalse);
    expect(File('${dest.parent.path}/escape.txt').existsSync(), isFalse);
  });

  test(
    'a corrupted header aborts with an error instead of scraping junk',
    () async {
      final t = TarBuilder()..file('good.txt', 'good');
      t.end();
      final bytes = t.bytes();
      bytes[20] = 0x41; // any byte change invalidates the stored checksum
      final (r, _) = await extract(bytes);
      expect(r.ok, isFalse);
      expect(r.sampleErrors.first, contains('corrupt archive'));
    },
  );

  test('setuid/setgid bits survive the mode pass', () async {
    final t = TarBuilder()
      ..file('usr/bin/su', 'su', mode: m4755)
      ..file('usr/bin/sgid', 'sg', mode: m2755);
    t.end();
    final (r, dest) = await extract(t.bytes());
    expect(r.ok, isTrue, reason: r.sampleErrors.join('; '));
    // Dart's modeString prefixes setuid/setgid with "(suid)"/"(guid)"
    expect(modeOf('${dest.path}/usr/bin/su'), '(suid) rwxr-xr-x');
    expect(modeOf('${dest.path}/usr/bin/sgid'), '(guid) rwxr-xr-x');
  });

  test('empty archive extracts to an empty, successful report', () async {
    final t = TarBuilder();
    t.end();
    final (r, _) = await extract(t.bytes());
    expect(r.ok, isTrue);
    expect(r.files + r.dirs + r.symlinks + r.hardlinks, 0);
  });
}

String modeOf(String path) => File(path).statSync().modeString();
