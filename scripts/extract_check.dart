// Reads a real tar.gz through TarExtractor (the pure-Dart fallback the
// Android installer uses when the system tar is missing) and checks the
// Noble image round-trips: entries extracted, no PAX junk, os-release
// intact. Run with: dart run scripts/extract_check.dart
import 'dart:io';

import 'package:termcode/terminal/tar_extract.dart';

Future<void> main() async {
  const image =
      '/home/z/my-project/tools/rootfs-check/ubuntu-base-24.04.5-arm64.tar.gz';
  final dest = Directory.systemTemp.createTempSync('noble-dart');
  final n = DateTime.now();
  final e = TarExtractor(dest.path);
  final report = await e.extractGzFile(image);
  final dt = DateTime.now().difference(n);
  print('ok=${report.ok} files=${report.files} dirs=${report.dirs} '
      'symlinks=${report.symlinks} errors=${report.errors} '
      'bytes=${report.bytes} in ${dt.inSeconds}s');

  // the same acceptance gates the installer applies
  const needed = [
    'usr/bin/bash',
    'usr/bin/env',
    'usr/bin/dpkg',
    'usr/bin/apt-get',
    'var/lib/dpkg/status',
    'etc/apt/sources.list.d/ubuntu.sources',
  ];
  var bad = 0;
  for (final p in needed) {
    if (!File('${dest.path}/$p').existsSync()) {
      print('MISSING $p');
      bad++;
    }
  }
  final osr = File('${dest.path}/etc/os-release').readAsStringSync();
  if (!osr.contains('VERSION="24.04.5 LTS (Noble Numbat)"')) {
    print('os-release wrong');
    bad++;
  }
  var junk = 0;
  for (final f in dest.listSync(recursive: true, followLinks: false)) {
    final n = f.path.split('/').last;
    if (n.startsWith('PaxHeaders') || n.startsWith('@PaxHeader')) junk++;
  }
  print('pax-junk=$junk missing=$bad');
  stdout.write('RESULT ${report.ok && bad == 0 && junk == 0 ? 'PASS' : 'FAIL'}');
  if (!report.ok || bad > 0 || junk > 0) exit(1);
}
