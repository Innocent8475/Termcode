import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:markdown/markdown.dart' as md;

import 'dart:ui' show Color;

import '../theme/app_colors.dart';
import '../utils/paths.dart';

/// Real local HTTP server for the HTML / Markdown preview. Serves the project
/// folder (also from FTP, through [read]) and prefers unsaved editor text.
class PreviewServer {
  PreviewServer({required this.root, required this.read, required this.colors});

  final String root;
  final Future<Uint8List?> Function(String absPath) read;
  AppColors colors;

  HttpServer? _server;
  int version = 0;

  int? get port => _server?.port;
  bool get running => _server != null;

  Future<void> start() async {
    if (_server != null) return;
    final s = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server = s;
    s.listen(_handle, onError: (_) {});
  }

  void bump() => version++;

  Future<void> stop() async {
    await _server?.close(force: true);
    _server = null;
  }

  String urlFor(String filePath, {bool markdown = false}) {
    final rel = relativeTo(filePath, root);
    final enc = rel.split('/').map(Uri.encodeComponent).join('/');
    return 'http://127.0.0.1:$port/$enc${markdown ? '?__md=1' : ''}';
  }

  Future<void> _handle(HttpRequest req) async {
    final res = req.response;
    try {
      if (req.uri.path == '/__version') {
        res
          ..headers.contentType = ContentType.text
          ..headers.set('Cache-Control', 'no-store')
          ..write('$version');
        await res.close();
        return;
      }
      final segs = req.uri.pathSegments.where((s) => s.isNotEmpty).toList();
      if (segs.any((s) => s == '..')) {
        res.statusCode = HttpStatus.forbidden;
        await res.close();
        return;
      }
      var path = segs.isEmpty ? root : joinPath(root, segs.join('/'));
      var bytes = await read(path);
      if (bytes == null &&
          (req.uri.path.endsWith('/') || extOf(baseName(path)).isEmpty)) {
        path = joinPath(path, 'index.html');
        bytes = await read(path);
      }
      if (bytes == null) {
        res
          ..statusCode = HttpStatus.notFound
          ..headers.contentType = ContentType.html
          ..write(
            _page(
              'Not found',
              '<h2>404</h2><p>${const HtmlEscape().convert(req.uri.path)} was not found in the project.</p>',
            ),
          );
        await res.close();
        return;
      }
      final ext = extOf(baseName(path));
      res.headers.set('Cache-Control', 'no-store');
      if (ext == 'md' && req.uri.queryParameters.containsKey('__md')) {
        final html = md.markdownToHtml(
          utf8.decode(bytes, allowMalformed: true),
          extensionSet: md.ExtensionSet.gitHubFlavored,
        );
        res
          ..headers.contentType = ContentType.html
          ..write(_inject(_mdPage(baseName(path), html)));
      } else if (ext == 'html' || ext == 'htm') {
        res
          ..headers.contentType = ContentType.html
          ..write(_inject(utf8.decode(bytes, allowMalformed: true)));
      } else {
        res.headers.contentType = _mime(ext);
        res.add(bytes);
      }
      await res.close();
    } catch (e) {
      try {
        res.statusCode = HttpStatus.internalServerError;
        await res.close();
      } catch (_) {}
    }
  }

  static const _reload =
      "<script>(function(){var v=null;setInterval(function(){fetch('/__version',{cache:'no-store'}).then(function(r){return r.text()}).then(function(t){if(v===null)v=t;else if(v!==t)location.reload();}).catch(function(){});},700);})();</script>";

  /// Loads eruda (the mobile web console) when the preview screen asked for
  /// it: the flag lives in sessionStorage, so it survives reloads and applies
  /// to every page of this preview until switched off.
  static const _eruda =
      "<script>(function(){try{if(sessionStorage.getItem('__eruda')==='1'){"
      "var s=document.createElement('script');"
      "s.src='https://cdn.jsdelivr.net/npm/eruda@3.4.1/eruda.min.js';"
      "s.onload=function(){eruda.init();};"
      "s.onerror=function(){setTimeout(function(){var r=document.createElement('script');"
      "r.src='https://cdn.jsdelivr.net/npm/eruda@3/eruda.min.js';"
      "r.onload=function(){eruda.init();};"
      "(document.head||document.documentElement).appendChild(r);},800);};"
      "(document.head||document.documentElement).appendChild(s);}}catch(e){}})();</script>";

  String _inject(String html) {
    final i = html.toLowerCase().lastIndexOf('</body>');
    final tail = '$_reload$_eruda';
    return i < 0
        ? '$html$tail'
        : '${html.substring(0, i)}$tail${html.substring(i)}';
  }

  String _hex(Color c) =>
      '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

  String _page(String title, String body) =>
      '''<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>$title</title><style>body{font-family:system-ui,sans-serif;background:${_hex(colors.bg)};color:${_hex(colors.ink)};padding:24px}</style></head><body>$body</body></html>''';

  String _mdPage(String title, String body) {
    final c = colors;
    return '''<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>$title</title><style>
*{box-sizing:border-box}
body{margin:0;background:${_hex(c.bg)};color:${_hex(c.ink)};font:16px/1.65 system-ui,-apple-system,sans-serif;-webkit-text-size-adjust:100%}
main{max-width:780px;margin:0 auto;padding:22px 18px 80px}
h1,h2,h3,h4{line-height:1.25;margin:1.6em 0 .6em;font-weight:600}
h1{font-size:1.9em;padding-bottom:.3em;border-bottom:1px solid ${_hex(c.border)}}
h2{font-size:1.5em;padding-bottom:.25em;border-bottom:1px solid ${_hex(c.border)}}
a{color:${_hex(c.handle)}}
p,ul,ol,blockquote,pre,table{margin:0 0 1em}
code{font-family:ui-monospace,Menlo,monospace;font-size:.9em;background:${_hex(c.neutral)};padding:.15em .4em;border-radius:6px}
pre{background:${_hex(c.neutral)};padding:14px;border-radius:10px;overflow:auto}
pre code{background:none;padding:0}
blockquote{margin-left:0;padding:.1em 1em;border-left:4px solid ${_hex(c.border)};color:${_hex(c.muted)}}
table{border-collapse:collapse;display:block;overflow:auto}
th,td{border:1px solid ${_hex(c.border)};padding:8px 12px}
th{background:${_hex(c.neutral)}}
img{max-width:100%}
hr{border:0;border-top:1px solid ${_hex(c.border)};margin:2em 0}
input[type=checkbox]{margin-right:.5em}
</style></head><body><main>$body</main>$_reload$_eruda</body></html>''';
  }

  ContentType _mime(String ext) {
    switch (ext) {
      case 'css':
        return ContentType('text', 'css', charset: 'utf-8');
      case 'js':
      case 'mjs':
        return ContentType('application', 'javascript', charset: 'utf-8');
      case 'json':
        return ContentType('application', 'json', charset: 'utf-8');
      case 'svg':
        return ContentType('image', 'svg+xml');
      case 'png':
        return ContentType('image', 'png');
      case 'jpg':
      case 'jpeg':
        return ContentType('image', 'jpeg');
      case 'gif':
        return ContentType('image', 'gif');
      case 'webp':
        return ContentType('image', 'webp');
      case 'ico':
        return ContentType('image', 'x-icon');
      case 'woff':
        return ContentType('font', 'woff');
      case 'woff2':
        return ContentType('font', 'woff2');
      case 'ttf':
        return ContentType('font', 'ttf');
      case 'wasm':
        return ContentType('application', 'wasm');
      case 'xml':
        return ContentType('text', 'xml', charset: 'utf-8');
      default:
        return ContentType('text', 'plain', charset: 'utf-8');
    }
  }
}
