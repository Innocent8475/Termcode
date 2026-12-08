import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:termcode/terminal/ubuntu_service.dart';

/// The storage-link layout inside the Ubuntu rootfs, pinned down: the login
/// user's `~/storage/shared` (and its sibling folder links) stay normal, the
/// duplicate `~/shared` is removed, and the container-root `/shared`
/// shortcut stays.
void main() {
  late Directory tmp;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('rootfs');
  });

  tearDown(() {
    tmp.deleteSync(recursive: true);
  });

  test('the exact link set: ~/storage stays, only ~/shared is removed', () {
    UbuntuService.createStorageLinks(tmp.path, 'home/user');

    String? target(String p) {
      final t = FileSystemEntity.typeSync(p, followLinks: false);
      return t == FileSystemEntityType.link ? Link(p).targetSync() : null;
    }

    // the login user's ~/storage/shared and friends: normal, as always
    expect(
      target('${tmp.path}/home/user/storage/shared'),
      '/storage/emulated/0',
    );
    expect(
      target('${tmp.path}/home/user/storage/downloads'),
      '/storage/emulated/0/Download',
    );
    expect(
      target('${tmp.path}/home/user/storage/dcim'),
      '/storage/emulated/0/DCIM',
    );
    expect(
      target('${tmp.path}/home/user/storage/pictures'),
      '/storage/emulated/0/Pictures',
    );

    // the standard paths outside the home
    expect(target('${tmp.path}/sdcard'), '/storage/emulated/0');
    expect(target('${tmp.path}/shared'), '/storage/emulated/0');
    expect(target('${tmp.path}/storage/self/primary'), '/storage/emulated/0');

    // ~/shared: the useless duplicate — must NOT exist
    expect(target('${tmp.path}/home/user/shared'), isNull);
  });

  test('root (the sudo -i home) gets the same ~/storage layout', () {
    UbuntuService.createStorageLinks(tmp.path, 'root');

    expect(
      Link('${tmp.path}/root/storage/shared').targetSync(),
      '/storage/emulated/0',
    );
    expect(
      Link('${tmp.path}/root/storage/downloads').targetSync(),
      '/storage/emulated/0/Download',
    );
  });

  test('an old install with ~/shared is migrated, not just fresh installs', () {
    // what v9 left behind: ~/shared next to the real ~/storage
    Directory('${tmp.path}/home/user').createSync(recursive: true);
    Link('${tmp.path}/home/user/shared').createSync('/storage/emulated/0');

    UbuntuService.createStorageLinks(tmp.path, 'home/user');

    // gone after the repair …
    expect(
      FileSystemEntity.typeSync(
        '${tmp.path}/home/user/shared',
        followLinks: false,
      ),
      FileSystemEntityType.notFound,
    );
    // … while ~/storage/shared keeps working
    expect(
      Link('${tmp.path}/home/user/storage/shared').targetSync(),
      '/storage/emulated/0',
    );
  });

  test('uidFromPasswd reads the login user, missing names are null', () {
    expect(
      UbuntuService.uidFromPasswd(
        'root:x:0:0:root:/root:/bin/bash\n'
            'user:x:1000:1000::/home/user:/bin/bash\n',
        'user',
      ),
      1000,
    );
    expect(
      UbuntuService.uidFromPasswd('root:x:0:0:root:/root\n', 'user'),
      isNull,
    );
  });

  test('the sudo shim re-launches proot with a fake root id', () {
    final s = UbuntuService.sudoShim;
    // it must fake root (what apt/dpkg check) via the bundled proot …
    expect(s, contains('-0'));
    expect(s, contains('/opt/termcode/proot'));
    // … with the loader env a nested proot needs
    expect(s, contains('PROOT_LOADER=/opt/termcode/loader.so'));
    expect(s, contains('PROOT_NO_SECCOMP=1'));
    // and an interactive root shell for `sudo -i` / `sudo su`
    expect(s, contains(r'"$1" = "-i"'));
  });

  test("the user's prompt is green and root's is red", () {
    expect(UbuntuService.userBashrc, contains(r'\u@ubuntu'));
    expect(UbuntuService.userBashrc, contains('sudo apt update'));
    expect(UbuntuService.rootBashrc, contains(r'\e[1;31m'));
  });
}
