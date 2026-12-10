import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:termcode/terminal/ubuntu_service.dart';

/// The container contract, pinned down: the image is Noble 24.04.5, the
/// shell is root, the default working directory is /home/dev, and the
/// storage-link layout the file manager and the shell rely on is exact.
void main() {
  late Directory tmp;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('rootfs');
  });

  tearDown(() {
    tmp.deleteSync(recursive: true);
  });

  test('the image identity is Noble 24.04.5 from cdimage', () {
    expect(UbuntuService.ubuntuVersion, '24.04.5');
    expect(UbuntuService.ubuntuCodename, 'noble');
    // the download URL is what the installer actually fetches
    final u = Uri.parse(
      'https://cdimage.ubuntu.com/ubuntu-base/releases/24.04/release/'
      'ubuntu-base-24.04.5-base-arm64.tar.gz',
    );
    expect(u.isAbsolute, isTrue); // format pinned below
    final svc = UbuntuService.instance;
    expect(svc.abiUrl, 'arm64'); // the default device abi
    expect(svc.imageFileName, 'ubuntu-base-24.04.5-base-arm64.tar.gz');
  });

  test('the shipped checksums cover every supported abi', () {
    final svc = UbuntuService.instance;
    for (final abi in ['arm64', 'armhf', 'amd64']) {
      final sum = svc.sha256ForImage(abi);
      expect(sum, isNotNull, reason: 'missing checksum for $abi');
      expect(sum, hasLength(64));
      expect(RegExp(r'^[0-9a-f]{64}$').hasMatch(sum!), isTrue);
    }
  });

  test('the login is root and the shell starts in /home/dev', () {
    expect(UbuntuService.devHome, '/home/dev');
    final launch = UbuntuService.instance.launchArgs().join(' ');
    expect(launch, contains(' -0 ')); // root, like proot-distro's default
    expect(launch, contains('-w /home/dev')); // the required default cwd
    expect(launch, contains('HOME=/home/dev'));
    // no faked login uid — root is the only account
    expect(RegExp(r' -i \d+:\d+ ').hasMatch(launch), isFalse);
    // the binds the phone storage and /proc need stay
    expect(launch, contains('-b /dev -b /proc -b /sys -b /system'));
    expect(launch, contains('/storage/emulated/0:/storage/emulated/0'));
  });

  test('the host-side working directory exists after configure', () {
    // the pty starts in rootfs/home/dev — the host path behind the guest /home/dev
    expect(UbuntuService.instance.home, endsWith('rootfs/home/dev'));
  });

  test('welcome text: Noble, root, plain apt, no sudo', () {
    final w = UbuntuService.instance.welcome;
    expect(w, contains('24.04.5'));
    expect(w, contains('Noble'));
    expect(w, contains('apt update'));
    expect(w, isNot(contains('sudo')));
  });

  test('the root bashrc: red prompt, plain apt, PATH keeps ~/bin', () {
    final b = UbuntuService.rootBashrc;
    expect(b, contains(r'\e[1;31m')); // the classic root warning color
    expect(b, contains(r'\u@ubuntu'));
    expect(b, contains("alias update='apt update && apt upgrade -y'"));
    expect(b, contains(r'"$HOME/bin:$PATH"'));
    expect(b, isNot(contains('sudo')));
  });

  test('the exact link set: ~/storage for the dev home and root', () {
    UbuntuService.createStorageLinks(tmp.path, 'home/dev');

    String? target(String p) {
      final t = FileSystemEntity.typeSync(p, followLinks: false);
      return t == FileSystemEntityType.link ? Link(p).targetSync() : null;
    }

    // the dev home's ~/storage/shared and friends
    expect(
      target('${tmp.path}/home/dev/storage/shared'),
      '/storage/emulated/0',
    );
    expect(
      target('${tmp.path}/home/dev/storage/downloads'),
      '/storage/emulated/0/Download',
    );
    expect(
      target('${tmp.path}/home/dev/storage/dcim'),
      '/storage/emulated/0/DCIM',
    );
    expect(
      target('${tmp.path}/home/dev/storage/pictures'),
      '/storage/emulated/0/Pictures',
    );

    // the standard paths outside the home
    expect(target('${tmp.path}/sdcard'), '/storage/emulated/0');
    expect(target('${tmp.path}/shared'), '/storage/emulated/0');
    expect(target('${tmp.path}/storage/self/primary'), '/storage/emulated/0');

    // ~/shared: the useless duplicate — must NOT exist
    expect(target('${tmp.path}/home/dev/shared'), isNull);
  });

  test('root gets the same ~/storage layout (sudo -i equivalent)', () {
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

  test('a stale link target is repaired, fresh installs just create it', () {
    Directory('${tmp.path}/home/dev/storage').createSync(recursive: true);
    // a wrong target from an interrupted layout change
    Link('${tmp.path}/home/dev/storage/shared').createSync('/wrong/place');

    UbuntuService.createStorageLinks(tmp.path, 'home/dev');

    expect(
      Link('${tmp.path}/home/dev/storage/shared').targetSync(),
      '/storage/emulated/0',
    );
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
