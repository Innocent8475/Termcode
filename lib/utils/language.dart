import 'package:material_ui/material_ui.dart';
import 'package:re_editor/re_editor.dart';
import 'package:re_highlight/languages/bash.dart';
import 'package:re_highlight/languages/c.dart';
import 'package:re_highlight/languages/cpp.dart';
import 'package:re_highlight/languages/csharp.dart';
import 'package:re_highlight/languages/css.dart';
import 'package:re_highlight/languages/dart.dart';
import 'package:re_highlight/languages/diff.dart';
import 'package:re_highlight/languages/dockerfile.dart';
import 'package:re_highlight/languages/go.dart';
import 'package:re_highlight/languages/gradle.dart';
import 'package:re_highlight/languages/ini.dart';
import 'package:re_highlight/languages/java.dart';
import 'package:re_highlight/languages/javascript.dart';
import 'package:re_highlight/languages/json.dart';
import 'package:re_highlight/languages/kotlin.dart';
import 'package:re_highlight/languages/lua.dart';
import 'package:re_highlight/languages/makefile.dart';
import 'package:re_highlight/languages/markdown.dart';
import 'package:re_highlight/languages/php.dart';
import 'package:re_highlight/languages/properties.dart';
import 'package:re_highlight/languages/python.dart';
import 'package:re_highlight/languages/ruby.dart';
import 'package:re_highlight/languages/rust.dart';
import 'package:re_highlight/languages/scss.dart';
import 'package:re_highlight/languages/sql.dart';
import 'package:re_highlight/languages/swift.dart';
import 'package:re_highlight/languages/graphql.dart';
import 'package:re_highlight/languages/stylus.dart';
import 'package:re_highlight/languages/typescript.dart';
import 'package:re_highlight/languages/vue.dart';
import 'package:re_highlight/languages/xml.dart';
import 'package:re_highlight/languages/yaml.dart';
import 'package:re_highlight/re_highlight.dart';

import '../theme/app_colors.dart';
import 'paths.dart';

class Lang {
  const Lang(this.label, this.id, {this.mode, this.comment = '//'});
  final String label;
  final String id;
  final Mode? mode;

  /// Line comment prefix ('' = none).
  final String comment;
}

/// Language from a file name (special names first, then the extension).
Lang langForName(String name) {
  final n = name.toLowerCase();
  if (n == 'dockerfile')
    return Lang('Dockerfile', 'dockerfile', mode: langDockerfile, comment: '#');
  if (n == 'makefile')
    return Lang('Makefile', 'makefile', mode: langMakefile, comment: '#');
  if (n == '.bashrc' || n == '.zshrc' || n == '.profile')
    return Lang('Shell', 'bash', mode: langBash, comment: '#');
  if (n == '.gitignore' || n == '.env')
    return const Lang('Plain text', 'plain', comment: '#');
  return langForExt(extOf(n));
}

Lang langForExt(String ext) {
  switch (ext) {
    case 'dart':
      return Lang('Dart', 'dart', mode: langDart);
    case 'py':
    case 'pyw':
      return Lang('Python', 'python', mode: langPython, comment: '#');
    case 'js':
    case 'mjs':
    case 'cjs':
    case 'jsx':
      return Lang('JavaScript', 'javascript', mode: langJavascript);
    case 'ts':
    case 'tsx':
      return Lang('TypeScript', 'typescript', mode: langTypescript);
    case 'vue':
      // a Vue single-file component: the REAL Vue grammar. The template is
      // xml and the script/style bodies switch to their own sublanguages
      // (javascript/typescript/css/scss/stylus), which must be registered
      // alongside in highlightThemeFor or they render as plain text.
      return Lang('Vue', 'vue', mode: langVue, comment: '');
    case 'astro':
      // no astro grammar in re_highlight 0.0.3; the xml grammar is the
      // closest real markup highlight for its template.
      return Lang('Astro', 'xml', mode: langXml, comment: '');
    case 'svelte':
      return Lang('Svelte', 'xml', mode: langXml, comment: '');
    case 'html':
    case 'htm':
      // html files: the xml grammar has html as an alias, and its
      // script/style rules switch to the javascript/css sublanguages
      // registered in highlightThemeFor - real html highlighting.
      return Lang('HTML', 'xml', mode: langXml, comment: '');
    case 'xml':
    case 'svg':
      return Lang('XML', 'xml', mode: langXml, comment: '');
    case 'css':
      return Lang('CSS', 'css', mode: langCss, comment: '');
    case 'scss':
    case 'sass':
      return Lang('SCSS', 'scss', mode: langScss);
    case 'json':
    case 'jsonc':
      return Lang('JSON', 'json', mode: langJson, comment: '');
    case 'yaml':
    case 'yml':
      return Lang('YAML', 'yaml', mode: langYaml, comment: '#');
    case 'md':
    case 'markdown':
      return Lang('Markdown', 'markdown', mode: langMarkdown, comment: '');
    case 'sh':
    case 'bash':
    case 'zsh':
      return Lang('Shell', 'bash', mode: langBash, comment: '#');
    case 'java':
      return Lang('Java', 'java', mode: langJava);
    case 'kt':
    case 'kts':
      return Lang('Kotlin', 'kotlin', mode: langKotlin);
    case 'gradle':
      return Lang('Gradle', 'gradle', mode: langGradle);
    case 'go':
      return Lang('Go', 'go', mode: langGo);
    case 'rs':
      return Lang('Rust', 'rust', mode: langRust);
    case 'c':
    case 'h':
      return Lang('C', 'c', mode: langC);
    case 'cpp':
    case 'cc':
    case 'cxx':
    case 'hpp':
      return Lang('C++', 'cpp', mode: langCpp);
    case 'cs':
      return Lang('C#', 'csharp', mode: langCsharp);
    case 'php':
      return Lang('PHP', 'php', mode: langPhp);
    case 'rb':
      return Lang('Ruby', 'ruby', mode: langRuby, comment: '#');
    case 'swift':
      return Lang('Swift', 'swift', mode: langSwift);
    case 'sql':
      return Lang('SQL', 'sql', mode: langSql, comment: '--');
    case 'lua':
      return Lang('Lua', 'lua', mode: langLua, comment: '--');
    case 'ini':
    case 'toml':
    case 'cfg':
      return Lang('INI', 'ini', mode: langIni, comment: '#');
    case 'properties':
      return Lang(
        'Properties',
        'properties',
        mode: langProperties,
        comment: '#',
      );
    case 'diff':
    case 'patch':
      return Lang('Diff', 'diff', mode: langDiff, comment: '');
    default:
      return const Lang('Plain text', 'plain', comment: '');
  }
}

/// Highlight theme built from the active theme JSON.
CodeHighlightTheme? highlightThemeFor(Lang lang, AppColors c) {
  if (lang.mode == null) return null;
  final s = c.syntax;

  // Sublanguages each host grammar embeds. re_editor only registers the
  // languages present in this theme, and a subLanguage that is not
  // registered is silently skipped - which is exactly why the css and js
  // inside html, vue, jsx and tsx files used to render as plain text.
  final subLanguages = <String, Mode>{
    'javascript': langJavascript,
    'typescript': langTypescript,
    'css': langCss,
    'scss': langScss,
    'xml': langXml,
    'graphql': langGraphql,
    'stylus': langStylus,
    'bash': langBash,
    'json': langJson,
  };
  final embeds = switch (lang.id) {
    'xml' || 'vue' => const [
        'javascript', 'typescript', 'css', 'scss',
        'xml', 'graphql', 'stylus', 'json',
      ],
    'javascript' => const ['javascript', 'css', 'xml', 'graphql', 'json'],
    'typescript' => const ['javascript', 'css', 'xml', 'graphql', 'json'],
    'markdown' => const ['xml', 'javascript', 'css', 'json', 'bash'],
    _ => const <String>[],
  };
  TextStyle t(Color col, {FontStyle? italic}) =>
      TextStyle(color: col, fontStyle: italic);
  final languages = <String, CodeHighlightThemeMode>{
    lang.id: CodeHighlightThemeMode(mode: lang.mode!),
  };
  for (final name in embeds) {
    final mode = subLanguages[name];
    if (mode != null) languages[name] = CodeHighlightThemeMode(mode: mode);
  }
  return CodeHighlightTheme(
    languages: languages,
    theme: {
      'root': TextStyle(color: c.ink),
      'keyword': t(s.keyword),
      'built_in': t(s.type),
      'type': t(s.type),
      'class': t(s.type),
      'title.class_': t(s.type),
      'class-title': t(s.type),
      'title': t(s.type),
      'title.function_': t(c.ink),
      'literal': t(s.literal),
      'string': t(s.string),
      'regexp': t(s.string),
      'subst': t(c.ink),
      'meta': t(s.meta),
      'meta-string': t(s.string),
      'number': t(s.number),
      'symbol': t(s.number),
      'attr': t(s.type),
      'attribute': t(s.type),
      'name': t(s.keyword),
      'tag': t(s.keyword),
      'selector-tag': t(s.keyword),
      'selector-class': t(s.type),
      'selector-id': t(s.type),
      'variable': t(c.ink),
      'section': t(s.keyword),
      'bullet': t(s.keyword),
      'link': t(s.type),
      'addition': t(s.string),
      'deletion': t(c.danger),
      'comment': t(s.comment, italic: FontStyle.italic),
      'doctag': t(s.comment, italic: FontStyle.italic),
      'quote': t(s.comment, italic: FontStyle.italic),
      'emphasis': const TextStyle(fontStyle: FontStyle.italic),
      'strong': const TextStyle(fontWeight: FontWeight.w500),
    },
  );
}

// ------------------------------------------------------------------ prompts

const _dartWords = [
  'abstract',
  'async',
  'await',
  'class',
  'const',
  'enum',
  'extends',
  'extension',
  'factory',
  'final',
  'implements',
  'import',
  'late',
  'mixin',
  'override',
  'required',
  'return',
  'static',
  'super',
  'switch',
  'throw',
  'typedef',
  'void',
  'yield',
  'Future',
  'Stream',
  'String',
  'Widget',
  'BuildContext',
  'StatelessWidget',
  'StatefulWidget',
  'State',
  'Scaffold',
  'Column',
  'Row',
  'Container',
  'Text',
  'Padding',
  'Center',
  'Expanded',
  'SizedBox',
  'ListView',
  'setState',
  'initState',
  'dispose',
  'build',
  'print',
  'debugPrint',
  'MaterialApp',
  'Navigator',
  'Icon',
];

const _pyWords = [
  'print',
  'len',
  'range',
  'enumerate',
  'zip',
  'map',
  'filter',
  'sorted',
  'reversed',
  'sum',
  'min',
  'max',
  'abs',
  'round',
  'open',
  'input',
  'int',
  'float',
  'str',
  'list',
  'dict',
  'set',
  'tuple',
  'bool',
  'isinstance',
  'type',
  'super',
  'self',
  'lambda',
  'yield',
  'async',
  'await',
  'with',
  'import',
  'from',
  'class',
  'def',
  'return',
  'raise',
  'try',
  'except',
  'finally',
  'None',
  'True',
  'False',
  '__init__',
  '__name__',
  '__main__',
  'append',
  'extend',
  'join',
  'split',
  'strip',
  'format',
  'items',
  'keys',
  'values',
  'pass',
  'break',
  'continue',
  'global',
  'nonlocal',
];

const _jsWords = [
  'const',
  'let',
  'var',
  'function',
  'return',
  'async',
  'await',
  'class',
  'extends',
  'import',
  'export',
  'default',
  'from',
  'new',
  'this',
  'typeof',
  'instanceof',
  'null',
  'undefined',
  'true',
  'false',
  'try',
  'catch',
  'finally',
  'throw',
  'switch',
  'case',
  'break',
  'continue',
  'for',
  'while',
  'if',
  'else',
  'Promise',
  'Array',
  'Object',
  'String',
  'Number',
  'Boolean',
  'Map',
  'Set',
  'JSON',
  'Math',
  'Date',
  'console',
  'document',
  'window',
  'require',
  'module',
  'exports',
  'process',
  'setTimeout',
  'setInterval',
  'fetch',
  'addEventListener',
  'querySelector',
  'getElementById',
  'forEach',
  'filter',
  'reduce',
  'push',
  'includes',
  'length',
  // Node.js
  'Buffer',
  '__dirname',
  '__filename',
  'global',
  'path',
  'fs',
  'http',
  'https',
  'url',
  'events',
  'stream',
  'express',
  'app',
  'router',
  'middleware',
  'next',
  'res',
  'req',
  // React / JSX
  'React',
  'Component',
  'Fragment',
  'useState',
  'useEffect',
  'useRef',
  'useMemo',
  'useCallback',
  'useContext',
  'useReducer',
  'props',
  'state',
  'render',
  'key',
  'children',
  'createElement',
  'createRoot',
  'StrictMode',
  'contextType',
  'propTypes',
  'defaultProps',
  'displayName',
  // Vue
  'Vue',
  'ref',
  'computed',
  'reactive',
  'watch',
  'provide',
  'inject',
  'defineProps',
  'defineEmits',
  'setup',
  'emit',
  'emits',
  'slots',
  'template',
  'script',
];

const _tsExtra = [
  'interface',
  'type',
  'enum',
  'implements',
  'readonly',
  'private',
  'public',
  'protected',
  'abstract',
  'namespace',
  'declare',
  'keyof',
  'unknown',
  'never',
  'any',
  'void',
  'string',
  'number',
  'boolean',
];

const _htmlWords = [
  'html',
  'head',
  'body',
  'title',
  'meta',
  'link',
  'script',
  'style',
  'div',
  'span',
  'p',
  'a',
  'img',
  'ul',
  'ol',
  'li',
  'table',
  'tr',
  'td',
  'th',
  'form',
  'input',
  'button',
  'label',
  'select',
  'option',
  'textarea',
  'h1',
  'h2',
  'h3',
  'h4',
  'section',
  'article',
  'header',
  'footer',
  'nav',
  'main',
  'aside',
  'canvas',
  'video',
  'audio',
  'iframe',
  'class',
  'id',
  'href',
  'src',
  'alt',
  'type',
  'name',
  'value',
  'placeholder',
  'onclick',
  'style',
  'charset',
  'viewport',
  'content',
  'rel',
  'stylesheet',
  'DOCTYPE',
];

const _cssWords = [
  'display',
  'flex',
  'grid',
  'block',
  'inline',
  'none',
  'position',
  'absolute',
  'relative',
  'fixed',
  'sticky',
  'width',
  'height',
  'min-width',
  'max-width',
  'margin',
  'padding',
  'border',
  'border-radius',
  'background',
  'background-color',
  'color',
  'font-size',
  'font-family',
  'font-weight',
  'text-align',
  'justify-content',
  'align-items',
  'flex-direction',
  'gap',
  'overflow',
  'opacity',
  'transition',
  'transform',
  'box-shadow',
  'z-index',
  'cursor',
  'content',
  'var',
  'calc',
  '@media',
  '@keyframes',
  'hover',
  'important',
  'center',
  'solid',
  'auto',
];

const _genericWords = {
  'java': [
    'public',
    'private',
    'protected',
    'static',
    'final',
    'class',
    'interface',
    'extends',
    'implements',
    'void',
    'String',
    'int',
    'boolean',
    'new',
    'return',
    'System',
    'ArrayList',
    'HashMap',
    'List',
    'Map',
    'override',
    'try',
    'catch',
    'throws',
  ],
  'kotlin': [
    'fun',
    'val',
    'var',
    'class',
    'object',
    'interface',
    'data',
    'sealed',
    'when',
    'is',
    'in',
    'null',
    'return',
    'override',
    'suspend',
    'companion',
    'println',
    'listOf',
    'mapOf',
    'String',
    'Int',
    'Boolean',
  ],
  'go': [
    'func',
    'package',
    'import',
    'var',
    'const',
    'type',
    'struct',
    'interface',
    'map',
    'chan',
    'go',
    'defer',
    'return',
    'range',
    'make',
    'append',
    'len',
    'fmt',
    'Println',
    'Printf',
    'error',
    'nil',
    'string',
    'int',
  ],
  'rust': [
    'fn',
    'let',
    'mut',
    'pub',
    'struct',
    'enum',
    'impl',
    'trait',
    'use',
    'mod',
    'match',
    'Option',
    'Result',
    'Some',
    'None',
    'Ok',
    'Err',
    'self',
    'Self',
    'String',
    'Vec',
    'println',
    'unwrap',
    'async',
    'await',
  ],
  'cpp': [
    'include',
    'using',
    'namespace',
    'std',
    'class',
    'struct',
    'template',
    'typename',
    'public',
    'private',
    'virtual',
    'const',
    'auto',
    'nullptr',
    'vector',
    'string',
    'cout',
    'cin',
    'endl',
    'return',
    'int',
    'void',
  ],
  'c': [
    'include',
    'define',
    'struct',
    'typedef',
    'enum',
    'static',
    'const',
    'void',
    'int',
    'char',
    'float',
    'double',
    'return',
    'sizeof',
    'NULL',
    'printf',
    'scanf',
    'malloc',
    'free',
  ],
  'php': [
    'function',
    'class',
    'public',
    'private',
    'protected',
    'static',
    'namespace',
    'use',
    'echo',
    'return',
    'foreach',
    'array',
    'isset',
    'empty',
    'null',
    'true',
    'false',
    '\$this',
    'require',
    'include',
  ],
  'bash': [
    'echo',
    'cd',
    'ls',
    'cat',
    'grep',
    'sed',
    'awk',
    'chmod',
    'mkdir',
    'rm',
    'cp',
    'mv',
    'export',
    'source',
    'if',
    'then',
    'else',
    'fi',
    'for',
    'do',
    'done',
    'while',
    'case',
    'esac',
    'function',
    'exit',
  ],
  'sql': [
    'SELECT',
    'FROM',
    'WHERE',
    'INSERT',
    'INTO',
    'VALUES',
    'UPDATE',
    'SET',
    'DELETE',
    'CREATE',
    'TABLE',
    'ALTER',
    'DROP',
    'JOIN',
    'LEFT',
    'ON',
    'GROUP',
    'ORDER',
    'BY',
    'LIMIT',
    'COUNT',
    'AND',
    'OR',
    'NOT',
    'NULL',
  ],
};

List<CodeKeywordPrompt> promptsFor(Lang lang) {
  final List<String> words;
  switch (lang.id) {
    case 'dart':
      words = _dartWords;
    case 'python':
      words = _pyWords;
    case 'javascript':
      words = _jsWords;
    case 'typescript':
      words = [..._jsWords, ..._tsExtra];
    case 'xml':
      words = _htmlWords;
    case 'css':
    case 'scss':
      words = _cssWords;
    default:
      words = _genericWords[lang.id] ?? const [];
  }
  return [for (final w in words) CodeKeywordPrompt(word: w)];
}

List<CodePrompt> _members(List<String> names) => [
  for (final n in names) CodeFieldPrompt(word: n, type: 'member'),
];

/// Member completion after `object.`
Map<String, List<CodePrompt>> relatedFor(Lang lang) {
  switch (lang.id) {
    case 'javascript':
    case 'typescript':
      return {
        'console': _members([
          'log',
          'error',
          'warn',
          'info',
          'table',
          'time',
          'timeEnd',
        ]),
        'document': _members([
          'getElementById',
          'querySelector',
          'querySelectorAll',
          'createElement',
          'addEventListener',
          'body',
          'title',
        ]),
        'Math': _members([
          'floor',
          'ceil',
          'round',
          'random',
          'max',
          'min',
          'abs',
          'sqrt',
          'pow',
          'PI',
        ]),
        'JSON': _members(['stringify', 'parse']),
        'Object': _members(['keys', 'values', 'entries', 'assign', 'freeze']),
        'Array': _members(['isArray', 'from', 'of']),
        'Promise': _members(['all', 'race', 'resolve', 'reject', 'allSettled']),
        'process': _members(['argv', 'env', 'exit', 'cwd', 'stdout']),
        // Node.js: the core module surface after require('…')
        'fs': _members([
          'readFile',
          'writeFile',
          'readdir',
          'stat',
          'mkdir',
          'unlink',
          'createReadStream',
          'createWriteStream',
          'promises',
        ]),
        'path': _members([
          'join',
          'resolve',
          'dirname',
          'basename',
          'extname',
          'sep',
        ]),
        'http': _members(['createServer', 'get', 'request', 'STATUS_CODES']),
        'express': _members([
          'listen',
          'get',
          'post',
          'put',
          'delete',
          'use',
          'static',
          'json',
          'urlencoded',
        ]),
        'res': _members([
          'send',
          'json',
          'status',
          'end',
          'sendFile',
          'redirect',
          'setHeader',
        ]),
        'req': _members([
          'params',
          'query',
          'body',
          'headers',
          'url',
          'method',
        ]),
        'Buffer': _members(['from', 'alloc', 'concat', 'isBuffer']),
        // React hooks + component surface after `React.` / `use…`
        'React': _members([
          'useState',
          'useEffect',
          'useContext',
          'useReducer',
          'useCallback',
          'useMemo',
          'useRef',
          'createContext',
          'createElement',
          'Fragment',
          'StrictMode',
          'memo',
          'lazy',
        ]),
        'Vue': _members([
          'ref',
          'reactive',
          'computed',
          'watch',
          'watchEffect',
          'provide',
          'inject',
          'defineComponent',
          'createApp',
          'nextTick',
        ]),
      };
    case 'python':
      return {
        'os': _members([
          'path',
          'listdir',
          'getcwd',
          'environ',
          'makedirs',
          'remove',
          'system',
        ]),
        'sys': _members(['argv', 'exit', 'path', 'stdin', 'stdout', 'version']),
        'json': _members(['loads', 'dumps', 'load', 'dump']),
        'math': _members([
          'sqrt',
          'pi',
          'floor',
          'ceil',
          'sin',
          'cos',
          'log',
          'pow',
        ]),
        'random': _members(['randint', 'choice', 'random', 'shuffle', 'seed']),
        'time': _members(['time', 'sleep', 'strftime', 'perf_counter']),
      };
    case 'dart':
      return {
        'Navigator': _members(['of', 'push', 'pop', 'pushNamed']),
        'Colors': _members([
          'red',
          'blue',
          'green',
          'white',
          'black',
          'transparent',
          'grey',
        ]),
        'Theme': _members(['of']),
      };
  }
  return const {};
}

/// Insert-sheet snippets per language: (label, body).
List<(String, String)> snippetsFor(Lang lang) {
  switch (lang.id) {
    case 'dart':
      return const [
        ('main', 'void main() {\n  \n}\n'),
        (
          'stless',
          'class MyWidget extends StatelessWidget {\n  const MyWidget({super.key});\n\n  @override\n  Widget build(BuildContext context) {\n    return const Placeholder();\n  }\n}\n',
        ),
        (
          'stful',
          'class MyWidget extends StatefulWidget {\n  const MyWidget({super.key});\n\n  @override\n  State<MyWidget> createState() => _MyWidgetState();\n}\n\nclass _MyWidgetState extends State<MyWidget> {\n  @override\n  Widget build(BuildContext context) {\n    return const Placeholder();\n  }\n}\n',
        ),
        ('for', 'for (var i = 0; i < 10; i++) {\n  \n}'),
        ('if', 'if (true) {\n  \n}'),
        ('try', 'try {\n  \n} catch (e) {\n  \n}'),
      ];
    case 'python':
      return const [
        ('def', 'def name(args):\n    pass\n'),
        ('class', 'class Name:\n    def __init__(self):\n        pass\n'),
        ('main', "if __name__ == '__main__':\n    main()\n"),
        ('for', 'for i in range(10):\n    pass\n'),
        ('with open', "with open('file.txt') as f:\n    data = f.read()\n"),
        ('try', 'try:\n    pass\nexcept Exception as e:\n    print(e)\n'),
      ];
    case 'xml':
      return const [
        (
          'html5',
          '<!doctype html>\n<html lang="en">\n<head>\n  <meta charset="utf-8">\n  <meta name="viewport" content="width=device-width, initial-scale=1">\n  <title>Document</title>\n  <link rel="stylesheet" href="style.css">\n</head>\n<body>\n  \n  <script src="app.js"></script>\n</body>\n</html>\n',
        ),
        ('div', '<div class=""></div>'),
        ('link css', '<link rel="stylesheet" href="style.css">'),
        ('script', '<script src="app.js"></script>'),
        ('button', '<button type="button" onclick=""></button>'),
        ('ul', '<ul>\n  <li></li>\n</ul>'),
      ];
    case 'javascript':
    case 'typescript':
      return const [
        ('function', 'function name(args) {\n  \n}\n'),
        ('arrow', 'const name = (args) => {\n  \n};\n'),
        ('class', 'class Name {\n  constructor() {\n    \n  }\n}\n'),
        (
          'fetch',
          "fetch('/api')\n  .then((r) => r.json())\n  .then((data) => console.log(data));\n",
        ),
        ('for of', 'for (const item of items) {\n  \n}'),
        ('log', 'console.log();'),
        // React function component + hooks
        (
          'rfc',
          'function Component(props) {\n  return (\n    <div>\n      \n    </div>\n  );\n}\n\nexport default Component;\n',
        ),
        ('useState', "const [state, setState] = useState(null);\n"),
        ('useEffect', 'useEffect(() => {\n  \n}, []);\n'),
        (
          'didMount',
          'useEffect(() => {\n  \n  return () => {\n    \n  };\n}, []);\n',
        ),
        // Vue 3 composition API
        (
          'vsetup',
          '<script setup>\nimport { ref } from \'vue\';\n\nconst msg = ref(\'Hello\');\n</script>\n\n<template>\n  <div>{{ msg }}</div>\n</template>\n',
        ),
        ('vref', "const name = ref('value');\n"),
        ('vcomputed', 'const name = computed(() => {\n  return ;\n});\n'),
        // Node.js
        (
          'nhttp',
          "const http = require('http');\n\nhttp\n  .createServer((req, res) => {\n    res.writeHead(200, { 'Content-Type': 'text/plain' });\n    res.end('Hello');\n  })\n  .listen(3000);\n",
        ),
        (
          'nexpress',
          "const express = require('express');\nconst app = express();\n\napp.get('/', (req, res) => {\n  res.send('Hello');\n});\n\napp.listen(3000);\n",
        ),
        (
          'nreadfile',
          "fs.readFile(path, 'utf8', (err, data) => {\n  if (err) throw err;\n  console.log(data);\n});\n",
        ),
        (
          'nreadfileasync',
          "const data = await fs.promises.readFile(path, 'utf8');\n",
        ),
      ];
    case 'css':
    case 'scss':
      return const [
        (
          'flex center',
          'display: flex;\njustify-content: center;\nalign-items: center;\n',
        ),
        (
          'grid',
          'display: grid;\ngrid-template-columns: repeat(auto-fit, minmax(160px, 1fr));\ngap: 16px;\n',
        ),
        ('media', '@media (max-width: 600px) {\n  \n}\n'),
        ('reset', '* {\n  box-sizing: border-box;\n  margin: 0;\n}\n'),
      ];
    case 'markdown':
      return const [
        ('table', '| Column | Column |\n| --- | --- |\n| Cell | Cell |\n'),
        ('code', '```\n\n```\n'),
        ('link', '[text](https://)'),
        ('image', '![alt](path.png)'),
        ('checklist', '- [ ] Task\n- [x] Done\n'),
      ];
    case 'bash':
      return const [
        ('shebang', '#!/bin/sh\n'),
        ('if', 'if [ -f "\$1" ]; then\n  echo "ok"\nfi\n'),
        ('for', 'for f in *; do\n  echo "\$f"\ndone\n'),
      ];
  }
  return const [];
}
