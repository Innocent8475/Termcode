import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:termcode/state/app_state.dart';
import 'package:termcode/storage/memory_file_service.dart';
import 'package:termcode/terminal/ubuntu_service.dart';

/// v11: a normal user in the container, preview tabs (an untouched tab
/// makes room for the next file), tapping the active file tab while the
/// terminal is on screen, and the file manager's copy/cut state fixes.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<AppState> app() async {
    SharedPreferences.setMockInitialValues({});
    final a = await AppState.create();
    final svc = MemoryFileService();
    await a.openProject(svc, '/demo/hello_app');
    return a;
  }

  test('the container: root login, /home/dev start, plain apt', () {
    // v16: the "normal user + sudo" road is gone for good — PRoot cannot
    // host a real sudo, so the shell is root and `apt install` just works
    expect(UbuntuService.instance.home, endsWith('rootfs/home/dev'));
    expect(
      UbuntuService.instance.systemRoot,
      UbuntuService.instance.rootfs,
    ); // the file manager browses /
    final launch = UbuntuService.instance.launchArgs().join(' ');
    expect(launch, contains(' -0 ')); // root
    // no faked login uid anymore — only `env -i` may contain an -i
    expect(RegExp(r' -i \d+:\d+ ').hasMatch(launch), isFalse);
    expect(launch, contains('HOME=/home/dev'));
    expect(launch, contains('-w /home/dev')); // the required default cwd
  });

  test('an untouched tab makes room for the next opened file', () async {
    final a = await app();
    await a.openFile('/demo/hello_app/README.md');
    expect(a.tabs, hasLength(1));
    expect(a.tabs.single.preview, isTrue); // opened to look at
    await a.openFile('/demo/hello_app/lib/main.dart');
    // the untouched preview was replaced, not piled onto
    expect(a.tabs, hasLength(1));
    expect(a.tabs.single.path, '/demo/hello_app/lib/main.dart');
    a.dispose();
  });

  test('editing pins the tab; "Keep open" pins it too', () async {
    final a = await app();
    final t = await a.openFile('/demo/hello_app/README.md');
    t.controller.text = '${t.controller.text}\nedited';
    await Future<void>.delayed(
      const Duration(milliseconds: 250),
    ); // the dirty debounce
    expect(t.preview, isFalse); // edited: it stays now
    expect(t.dirty, isTrue);
    a.dispose();

    final b = await app();
    final t2 = await b.openFile('/demo/hello_app/README.md');
    b.pinTab(t2);
    expect(t2.preview, isFalse);
    await b.openFile('/demo/hello_app/lib/main.dart');
    expect(b.tabs, hasLength(2)); // pinned: not replaced
    b.dispose();
  });

  test('re-opening an open preview tab pins it', () async {
    final a = await app();
    await a.openFile('/demo/hello_app/README.md');
    await a.openFile('/demo/hello_app/README.md'); // deliberate re-open
    expect(a.tabs, hasLength(1));
    expect(a.tabs.single.preview, isFalse);
    a.dispose();
  });

  test('a session restores only tabs that earned their place', () async {
    final a = await app();
    await a.openFile('/demo/hello_app/README.md', preview: false);
    await a.openFile('/demo/hello_app/lib/main.dart'); // untouched preview
    final raw = a.prefs.getString('session')!;
    final t = (jsonDecode(raw) as Map)['t'] as List;
    // v21 sessions: full tab descriptors (path + cursor + dirty buffer)
    final paths = t.map((e) => (e as Map)['p'] as String).toList();
    expect(paths, ['/demo/hello_app/README.md']); // the preview is not saved
    a.dispose();
  });

  test(
    'tapping the active file tab while the terminal is shown switches back',
    () async {
      final a = await app();
      await a.openFile('/demo/hello_app/README.md');
      expect(a.activeIndex, 0);
      a.toggleTerminal(true); // terminal view on (no session needed)
      expect(a.showTermTab, isTrue);
      a.setActive(0); // the same tab — must still leave the terminal view
      expect(a.showTermTab, isFalse);
      a.dispose();
    },
  );

  test(
    'cut + paste into the same folder is a no-op, not a "copy" rename',
    () async {
      final a = await app();
      a.copyToClipboard(['/demo/hello_app/README.md'], cut: true);
      expect(a.isCut('/demo/hello_app/README.md'), isTrue);
      final n = await a.paste('/demo/hello_app');
      expect(n, 1);
      expect(await a.fs!.exists('/demo/hello_app/README.md'), isTrue);
      expect(await a.fs!.exists('/demo/hello_app/README copy.md'), isFalse);
      expect(a.isCut('/demo/hello_app/README.md'), isFalse); // clip consumed
      a.dispose();
    },
  );
}
