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

  test('the sudo shim is gone and the welcome shows plain apt', () {
    // v15: the v11–v14 sudo experiment is retired — root logs in directly,
    // so no shim may exist to resurrect the old failure mode
    expect(UbuntuService.instance.hasSudoShim, isFalse);
    final w = UbuntuService.instance.welcome;
    expect(w, isNot(contains('sudo')));
    expect(w, contains('apt update'));
    expect(w, contains('as root'));
  });

  test('the root home pins the migration target', () {
    // _setupRoot moves old /home/user contents into /root — the getters
    // are what both the terminal start and the file manager rely on
    expect(UbuntuService.instance.home, endsWith('/root'));
  });

  test('the root bashrc: red prompt, plain apt, PATH keeps ~/bin', () {
    final b = UbuntuService.rootBashrc;
    expect(b, contains(r'\e[1;31m')); // the classic root warning color
    expect(b, contains(r'\u@ubuntu'));
    expect(b, contains("alias update='apt update && apt upgrade -y'"));
    expect(b, contains(r'"$HOME/bin:$PATH"'));
    expect(b, isNot(contains('sudo'))); // v15: sudo is gone
  });

  test('mergeGroups names every gid the kernel reports', () {
    final out = UbuntuService.mergeGroups('root:x:0:\nuser:x:1000:\n', {
      0,
      3003,
      9997,
      20576,
    });
    expect(out, contains('root:x:0:')); // untouched
    expect(out, contains('aid_inet:x:3003:')); // the known names
    expect(out, contains('aid_everybody:x:9997:'));
    expect(out, contains('android_20576:x:20576:')); // app-specific gids
    // idempotent: a second pass adds nothing
    expect(UbuntuService.mergeGroups(out, {0, 3003, 9997, 20576}), out);
  });
}
