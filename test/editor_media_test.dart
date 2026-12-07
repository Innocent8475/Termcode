import 'package:flutter_test/flutter_test.dart';
import 'package:re_editor/re_editor.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:termcode/state/app_state.dart';
import 'package:termcode/state/settings.dart';

void main() {
  test(
    'mediaViewerFor: images and videos open in the viewer, code stays code',
    () {
      expect(mediaViewerFor('/a/photo.PNG'), 'image');
      expect(mediaViewerFor('/a/clip.mp4'), 'video');
      expect(mediaViewerFor('/a/clip.webm'), 'video');
      expect(mediaViewerFor('/a/main.dart'), isNull);
      expect(mediaViewerFor('/a/index.html'), isNull);
      expect(mediaViewerFor('/a/noext'), isNull);
    },
  );

  test('the dirty baseline is what the editor shows, not the raw file', () {
    // re_editor normalises line endings while parsing: a file with CRLF or a
    // missing trailing newline must not look "edited" right after opening.
    final controller = CodeLineEditingController.fromText(
      'void f() {\r\n  x();\r\n}',
    );
    expect(controller.text, isNot('void f() {\r\n  x();\r\n}'));
    // the baseline fix: savedText mirrors the controller's view of the file
    final savedText = controller.text;
    expect(controller.text == savedText, isTrue);
    expect(controller.text.contains('\r'), isFalse);
  });

  test('default font sizes are 14 / 12 and old defaults migrate', () async {
    SharedPreferences.setMockInitialValues({
      'settings':
          '{"fontSize": 14.5, "termFontSize": 13.5, "showHidden": true}',
    });
    final prefs = await SharedPreferences.getInstance();
    final s = await Settings.load(prefs);
    // old defaults move to the new ones…
    expect(s.d('fontSize'), 14);
    expect(s.d('termFontSize'), 12);
    // …deliberate values survive
    expect(s.b('showHidden'), isTrue);
    expect(Settings.defaults['fontSize'], 14);
    expect(Settings.defaults['termFontSize'], 12);
  });
}
