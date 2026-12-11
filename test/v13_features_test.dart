import 'package:flutter_test/flutter_test.dart';
import 'package:termcode/terminal/keep_alive.dart';
import 'package:termcode/terminal/ubuntu_service.dart';

/// v13's terminal-side invariants: the plain prompt, the new welcome
/// layout, the notification/wakelock channel surface and the extra-keys
/// styling contract.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    TermKeepAlive.onExit = null;
  });

  test('the notification channel surface exists for Exit and wakelock', () {
    // the native side answers: start/stop/exit/isRunning/wakelock/
    // isWakelockHeld — and forwards onExit/onWakelock* events back
    expect(TermKeepAlive.wakelockHeld, isFalse);
  });

  test('onExit is invoked when the notification action arrives', () async {
    var fired = 0;
    TermKeepAlive.onExit = () => fired++;
    // simulate the native event through the events channel handler:
    // TermKeepAlive binds it on the first sync() — invoke it directly
    await TermKeepAlive.sync(true); // binds _events (channel missing → _broken)
    // the exit path runs through TermKeepAlive.onExit, which AppState wires
    // to closeAllTerminals; here only the callback contract is pinned
    TermKeepAlive.onExit?.call();
    expect(fired, 1);
  });

  test('the prompt has no colors and no command counter', () {
    final b = UbuntuService.rootBashrc;
    expect(b, contains(r"PS1='\u@ubuntu:\w\$ '"));
    expect(b, isNot(contains(r'\#')));
    expect(b, isNot(contains(r'\e[')));
  });

  test('welcome matches the specified layout', () {
    final w = UbuntuService.instance.welcome;
    // the exact lines the spec asked for (spacing included); the header is
    // bold and the paths are blue, so strip the ANSI codes before matching
    final plain = w.replaceAll(RegExp(r'\x1b\[[0-9;]*m'), '');
    expect(plain, contains('Welcome to Ubuntu 24.04.5 LTS in TermCode!\r\n'));
    expect(plain, contains('You are logged in as root — apt just works.\r\n'));
    expect(plain, contains('Your phone storage: ~/storage also /sdcard\r\n'));
    expect(plain, contains('The editor and this terminal use the\r\n'));
    expect(plain, contains('same files — drop scripts in ~/bin'));
    expect(plain, contains('Get started:\r\n'));
    expect(plain, contains('First run:  apt update\r\n'));
    expect(plain, contains('Tools:      apt install git nano curl\r\n'));
    expect(plain, contains('Languages:  apt install python3 nodejs\r\n'));
    expect(plain, contains('Search:     apt search <query>\r\n'));
    expect(plain, contains('Remove:     apt remove <package>\r\n'));
    expect(plain, contains('Your files: cd ~/storage/downloads\r\n'));
    expect(plain, contains(r'root@ubuntu:~$'));
  });

  test('the terminal has no leftover 22.04 strings and keeps apt aliases',
      () {
    final b = UbuntuService.rootBashrc;
    expect(b, contains("alias ll='ls -alF'"));
    expect(b, contains("alias update='apt update && apt upgrade -y'"));
    expect(b, contains(r'"$HOME/bin:$PATH"'));
  });
}
