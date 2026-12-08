import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:termcode/state/app_state.dart';
import 'package:termcode/state/settings.dart';
import 'package:termcode/storage/fs_entry.dart';
import 'package:termcode/storage/local_file_service.dart';
import 'package:termcode/storage/memory_file_service.dart';
import 'package:termcode/storage/transfer.dart';
import 'package:termcode/terminal/term_session.dart';

/// v8 features: terminal-as-tab default, minimize (no kill), scrollback
/// setting, symlink flags, and the cross-storage clipboard of the file
/// manager.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'the terminal has no placement setting anymore (always a tab)',
    () async {
      // v10: termPlacement is gone; old blobs that still carry it load fine
      // and the stale value is ignored (no default, no reader)
      expect(Settings.defaults.containsKey('termPlacement'), isFalse);
      SharedPreferences.setMockInitialValues({
        'settings': '{"fontSize": 14, "termPlacement": "drawer"}',
      });
      final s = await Settings.load(await SharedPreferences.getInstance());
      expect(s.s('termPlacement'), '');
      expect(s.b('pinchZoom'), isFalse); // the new gate, off by default
    },
  );

  test('the scrollback setting reaches the terminal session', () {
    expect(TermSession('1', maxLines: 500).terminal.maxLines, 500);
    expect(TermSession('1', maxLines: 5000).terminal.maxLines, 5000);
  });

  test('FsEntry carries the symlink flag', () {
    expect(
      const FsEntry(path: '/a', name: 'a', isDir: true).isSymlink,
      isFalse,
    );
    expect(
      const FsEntry(
        path: '/a',
        name: 'a',
        isDir: true,
        isSymlink: true,
      ).isSymlink,
      isTrue,
    );
  });

  test(
    'LocalFileService marks symlinks; a link to a folder resolves as a folder',
    () async {
      final dir = await Directory.systemTemp.createTemp('termcode_links');
      await Directory('${dir.path}/real').create();
      await Link('${dir.path}/sdcard').create('${dir.path}/real');
      await File('${dir.path}/f.txt').writeAsString('x');
      final svc = LocalFileService(
        rootPath: dir.path,
        id: 'test',
        label: 'Test',
      );
      final entries = await svc.list(dir.path);
      final link = entries.firstWhere((e) => e.name == 'sdcard');
      expect(link.isSymlink, isTrue);
      expect(
        link.isDir,
        isTrue,
      ); // resolved through the link, like Termux /sdcard
      final file = entries.firstWhere((e) => e.name == 'f.txt');
      expect(file.isSymlink, isFalse);
    },
  );

  test(
    'cross-storage copy: files and folders travel between services',
    () async {
      final a = MemoryFileService();
      final b = MemoryFileService();
      await a.createDir('/demo/extra');
      await a.createDir('/demo/extra/inner');
      await a.writeText('/demo/extra/inner/file.txt', 'hello');
      await a.writeText('/demo/extra/top.txt', 'top');
      await copyAcross(a, '/demo/extra', b, '/demo/copy');
      final l = await b.list('/demo/copy');
      expect(l.map((e) => e.name).toSet(), {'inner', 'top.txt'});
      expect(await b.readText('/demo/copy/inner/file.txt'), 'hello');
    },
  );

  test('pasteInto copies the clipboard into an arbitrary storage', () async {
    SharedPreferences.setMockInitialValues({});
    final app = await AppState.create();
    final from = MemoryFileService();
    final to = MemoryFileService();
    await app.openProject(from, '/demo/hello_app');
    app.copyToClipboard(['/demo/hello_app/README.md'], cut: false);
    final n = await app.pasteInto(to, '/demo/Downloads');
    expect(n, 1);
    expect(
      await to.readText('/demo/Downloads/README.md'),
      contains('hello_app'),
    );
    app.dispose();
  });

  test(
    'hiding the terminal only minimizes it — the session survives',
    () async {
      SharedPreferences.setMockInitialValues({});
      final app = await AppState.create();
      expect(app.termVisible, isFalse);
      app.terms.add(TermSession('1', maxLines: 500));
      app.activeTerm = 0;
      // the terminal is always a tab: toggle shows and minimizes the view only
      app.toggleTerminal(true);
      expect(app.showTermTab, isTrue);
      expect(app.termVisible, isTrue);
      app.toggleTerminal(false);
      expect(app.showTermTab, isFalse);
      expect(app.termVisible, isFalse);
      expect(app.terms, hasLength(1)); // still running, nothing was killed
      app.dispose();
    },
  );

  test(
    'closeTerminalTab drops the keep-alive once the last shell is gone',
    () async {
      SharedPreferences.setMockInitialValues({});
      final app = await AppState.create();
      app.terms.add(TermSession('1', maxLines: 500));
      app.terms.add(TermSession('2', maxLines: 500));
      app.setActiveTerm(1);
      expect(app.showTermTab, isTrue); // picking a pill shows the terminal
      expect(app.currentTerm!.title, '2');
      app.closeTerminalTab(1);
      expect(app.currentTerm!.title, '1'); // clamped back to the live session
      app.closeTerminalTab(0);
      expect(app.terms, isEmpty);
      expect(app.showTermTab, isFalse); // nothing left to show
      app.dispose();
    },
  );
}
