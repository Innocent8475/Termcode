import 'package:flutter_test/flutter_test.dart';
import 'package:termcode/utils/language.dart';
import 'package:termcode/utils/language_icon.dart';

void main() {
  test('vue uses the real Vue grammar with sublanguage registration', () {
    final lang = langForName('App.vue');
    expect(lang.id, 'vue');
    expect(lang.mode, isNotNull);
    // the vue grammar embeds js/ts/css/scss sublanguages
    expect(lang.mode!.subLanguage, isNotNull);
  });

  test('html and xml are distinct ids sharing the xml grammar', () {
    expect(langForName('index.html').id, 'xml');
    expect(langForName('index.html').label, 'HTML');
    expect(langForExt('svg').label, 'XML');
  });

  test('jsx/tsx resolve to js/ts grammars', () {
    expect(langForName('App.jsx').id, 'javascript');
    expect(langForName('App.tsx').id, 'typescript');
  });

  test('framework files highlight as their frameworks', () {
    expect(langForName('package.json').id, 'json');
    expect(langForName('go.mod'), isNotNull);
  });

  test('every supported language has a devicon logo', () {
    const exts = [
      'dart', 'py', 'js', 'ts', 'html', 'css', 'scss', 'vue', 'jsx', 'tsx',
      'rb', 'rs', 'go', 'java', 'kt', 'swift', 'php', 'c', 'h', 'cpp',
      'hpp', 'cs', 'lua', 'r', 'pl', 'scala', 'hs', 'ex', 'clj', 'ml',
      'jl', 'coffee', 'sh', 'bash', 'sql', 'graphql', 'css', 'less',
    ];
    for (final e in exts) {
      expect(languageIcon(e), isNotNull, reason: 'no devicon for .$e');
    }
  });

  test('config files map to framework logos', () {
    expect(frameworkIconForFile('package.json'), isNotNull);
    expect(frameworkIconForFile('pubspec.yaml'), isNotNull);
    expect(frameworkIconForFile('go.mod'), isNotNull);
    expect(frameworkIconForFile('Cargo.toml'), isNotNull);
    expect(frameworkIconForFile('webpack.config.js'), isNotNull);
  });
}
