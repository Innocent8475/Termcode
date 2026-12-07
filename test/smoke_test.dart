import 'package:flutter_test/flutter_test.dart';
import 'package:termcode/config/app_config.dart';
import 'package:termcode/theme/app_colors.dart';
import 'package:termcode/utils/format_dart.dart';
import 'package:termcode/utils/language.dart';
import 'package:termcode/utils/paths.dart';

void main() {
  test('paths', () {
    expect(baseName('/a/b.txt'), 'b.txt');
    expect(dirName('/a/b.txt'), '/a');
    expect(relativeTo('/a/b/c', '/a'), 'b/c');
  });
  test('reindent', () {
    expect(reindent('void f() {\nx();\n}'), 'void f() {\n  x();\n}');
  });
  test('config merge keeps defaults', () {
    final c = AppConfig.merged({
      'radius': {'card': 10},
    });
    expect(c.radius('card'), 10);
    expect(c.radius('button'), 12);
  });
  test('colour parse', () {
    expect(AppColors.parseColor('#FFF')?.toARGB32(), 0xFFFFFFFF);
  });
  test('languages', () {
    expect(langForName('main.py').id, 'python');
    expect(langForName('app.ts').id, 'typescript');
    expect(langForName('index.html').id, 'xml');
    expect(langForName('Dockerfile').id, 'dockerfile');
  });
}
