import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../config/app_config.dart';
import '../state/app_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_text.dart';
import '../utils/paths.dart';
import '../widgets/app_button.dart';
import '../widgets/round_button.dart';
import '../widgets/sheets.dart';
import '../widgets/toast.dart';

/// Runs the open HTML / Markdown / SVG file: local server + WebView, reloads
/// on save. Behaves like a real browser: progress bar, back/forward stack,
/// an in-page error with Retry (subresource noise like missing favicons is
/// ignored), a device/desktop layout switch, eruda as the console and
/// "open in the system browser".
class PreviewScreen extends StatefulWidget {
  const PreviewScreen({super.key, required this.path});
  final String path;
  @override
  State<PreviewScreen> createState() => _PreviewScreenState();
}

class _PreviewScreenState extends State<PreviewScreen> {
  WebViewController? _web;
  String? _url;
  String? _error;
  bool _loading = true;
  bool _eruda = false;
  bool _canForward = false;
  int _width = 0; // 0 = full (phone), else simulated desktop width
  final _urlCtl = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  @override
  void dispose() {
    _urlCtl.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    final app = AppScope.read(context);
    final colors = context.c;
    try {
      final url = await app.previewUrl(widget.path, colors);
      final controller = WebViewController();
      controller
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(colors.bg)
        ..setNavigationDelegate(
          NavigationDelegate(
            onPageStarted: (u) {
              if (mounted) {
                setState(() {
                  _loading = true;
                  _error = null;
                });
              }
            },
            onPageFinished: (u) async {
              if (!mounted) return;
              setState(() {
                _loading = false;
                _url = u;
                // the address bar follows every navigation — typing only
                if (!_urlCtl.text.isNotEmpty || _urlCtl.text != u)
                  _urlCtl.text = u;
              });
              try {
                final fwd = await controller.canGoForward();
                final eruda = await controller.runJavaScriptReturningResult(
                  "sessionStorage.getItem('__eruda')==='1' ? 1 : 0",
                );
                if (mounted) {
                  setState(() {
                    _canForward = fwd;
                    _eruda = eruda.toString().contains('1');
                  });
                }
              } catch (_) {}
            },
            onWebResourceError: (e) {
              // Sub-resource failures (missing favicon, blocked ad requests,
              // cancelled images…) are not page errors — a real browser shows
              // the page anyway. Only main-frame failures get the error page.
              if (!mounted || e.isForMainFrame != true) return;
              setState(() {
                _loading = false;
                _error = e.description;
              });
            },
          ),
        );
      await controller.loadRequest(Uri.parse(url));
      if (mounted) {
        setState(() {
          _web = controller;
          _url = url;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  /// Switches the eruda console on/off: the flag lives in the page's
  /// sessionStorage, the reload applies it to the freshly loaded page.
  Future<void> _toggleEruda() async {
    final w = _web;
    if (w == null) return;
    setState(() => _eruda = !_eruda);
    try {
      await w.runJavaScript(
        _eruda
            ? "sessionStorage.setItem('__eruda','1')"
            : "sessionStorage.removeItem('__eruda')",
      );
      await w.reload();
    } catch (_) {}
  }

  Future<void> _openExternal() async {
    final u = _url;
    if (u == null) return;
    final ok = await launchUrl(
      Uri.parse(u),
      mode: LaunchMode.externalApplication,
    );
    if (ok != true && mounted)
      showToast(context, 'No browser app found for this link.');
  }

  /// Navigates the WebView to [url]: keeps the http(s) scheme (or adds
  /// https:// to a bare host), and the local server path stays reachable.
  Future<void> _goUrl(String url) async {
    final u = url.trim();
    if (u.isEmpty) return;
    var parsed = Uri.tryParse(u);
    if (parsed == null || (!parsed.hasScheme && !u.startsWith('/'))) {
      parsed = Uri.tryParse('https://$u');
    }
    if (parsed == null || !parsed.hasScheme) {
      if (mounted) showToast(context, 'That is not a valid URL.');
      return;
    }
    setState(() => _loading = true);
    try {
      await _web?.loadRequest(parsed);
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _more() {
    final urlCtl = TextEditingController(text: _url ?? '');
    showAppSheet<void>(
      context,
      builder: (ctx) {
        void run(VoidCallback fn) {
          Navigator.pop(ctx);
          fn();
        }

        return SheetList(
          children: [
            const SheetLabel('Preview'),
            // the current URL, editable: change it here, hit Go
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 44,
                      padding: const EdgeInsets.only(left: 14, right: 6),
                      decoration: BoxDecoration(
                        color: ctx.c.neutral,
                        borderRadius: ctx.rad('input'),
                      ),
                      child: TextField(
                        controller: urlCtl,
                        cursorColor: ctx.c.ink,
                        autocorrect: false,
                        enableSuggestions: false,
                        keyboardType: TextInputType.url,
                        textInputAction: TextInputAction.go,
                        style: AppText.input.copyWith(
                          color: ctx.c.ink,
                          fontSize: 15,
                        ),
                        onSubmitted: (u) => run(() => _goUrl(u)),
                        decoration: InputDecoration(
                          isDense: true,
                          border: InputBorder.none,
                          hintText: 'https://…',
                          hintStyle: AppText.input.copyWith(
                            color: ctx.c.hint,
                            fontSize: 15,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  AppButton(
                    label: 'Go',
                    onTap: () => run(() => _goUrl(urlCtl.text)),
                  ),
                ],
              ),
            ),
            SheetItem(
              icon: IconsaxPlusBroken.mobile,
              label: 'Phone layout',
              onTap: () => run(() => setState(() => _width = 0)),
              trailing: _width == 0
                  ? Icon(
                      IconsaxPlusBroken.tick_circle,
                      size: 22,
                      color: context.c.ink,
                    )
                  : null,
            ),
            SheetItem(
              icon: IconsaxPlusBroken.monitor,
              label: 'Desktop layout',
              subtitle: 'Renders pages at desktop width',
              onTap: () => run(() => setState(() => _width = 768)),
              trailing: _width != 0
                  ? Icon(
                      IconsaxPlusBroken.tick_circle,
                      size: 22,
                      color: context.c.ink,
                    )
                  : null,
            ),
            SheetItem(
              icon: IconsaxPlusBroken.command_square,
              label: 'Console (eruda)',
              subtitle: 'Full web console: log, network, elements',
              onTap: () => run(_toggleEruda),
              trailing: _eruda
                  ? Icon(
                      IconsaxPlusBroken.tick_circle,
                      size: 22,
                      color: context.c.ink,
                    )
                  : null,
            ),
            SheetItem(
              icon: IconsaxPlusBroken.arrow_right_3,
              label: 'Forward',
              disabled: !_canForward,
              onTap: () => run(() => _web?.goForward()),
            ),
            SheetItem(
              icon: IconsaxPlusBroken.external_drive,
              label: 'Open in browser',
              onTap: () => run(_openExternal),
            ),
            SheetItem(
              icon: IconsaxPlusBroken.refresh,
              label: 'Reload',
              onTap: () => run(() => _web?.reload()),
            ),
          ],
        );
      },
    ).whenComplete(urlCtl.dispose);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final m = MediaQuery.of(context);
    final g = context.gutter;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final w = _web;
        if (w != null && await w.canGoBack()) {
          await w.goBack();
        } else if (context.mounted) {
          Navigator.pop(context);
        }
      },
      child: Scaffold(
        backgroundColor: c.bg,
        body: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(g - 4, m.padding.top + 8, g - 4, 8),
              child: Row(
                children: [
                  RoundButton(
                    icon: IconsaxPlusBroken.arrow_left_1,
                    onTap: () => Navigator.pop(context),
                    semanticLabel: 'Close preview',
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          baseName(widget.path),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.headerTitle.copyWith(color: c.ink),
                        ),
                        // the URL is an editable field, not dead text: tap,
                        // type a new address, hit Go on the keyboard
                        TextField(
                          controller: _urlCtl,
                          cursorColor: c.ink,
                          autocorrect: false,
                          enableSuggestions: false,
                          keyboardType: TextInputType.url,
                          textInputAction: TextInputAction.go,
                          style: AppText.caption.copyWith(color: c.muted),
                          onSubmitted: (u) => _goUrl(u),
                          decoration: InputDecoration(
                            isDense: true,
                            border: InputBorder.none,
                            isCollapsed: true,
                            contentPadding: const EdgeInsets.only(top: 2),
                            hintText: 'http://localhost…',
                            hintStyle: AppText.caption.copyWith(
                              color: c.hint,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  RoundButton(
                    icon: IconsaxPlusBroken.refresh,
                    onTap: () => _web?.reload(),
                    semanticLabel: 'Reload',
                  ),
                  const SizedBox(width: 6),
                  RoundButton(
                    icon: IconsaxPlusBroken.more,
                    selected: _width != 0 || _eruda,
                    onTap: _more,
                    semanticLabel: 'More options',
                  ),
                ],
              ),
            ),
            if (_loading && _error == null)
              LinearProgressIndicator(
                minHeight: 2,
                color: c.ink,
                backgroundColor: c.divider,
              ),
            Expanded(
              child: _error != null
                  ? _errorPage(c)
                  : _web == null
                  ? const SizedBox.shrink()
                  : Center(
                      child: Container(
                        width: _width == 0
                            ? double.infinity
                            : _width.toDouble(),
                        decoration: BoxDecoration(
                          border: _width == 0
                              ? null
                              : Border.symmetric(
                                  vertical: BorderSide(color: c.border),
                                ),
                        ),
                        child: WebViewWidget(controller: _web!),
                      ),
                    ),
            ),
            SizedBox(height: m.padding.bottom),
          ],
        ),
      ),
    );
  }

  /// A browser-style error page: what failed, Retry and the raw message —
  /// subresource noise never lands here.
  Widget _errorPage(AppColors c) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: c.neutral,
                borderRadius: context.rad('card'),
              ),
              child: Icon(IconsaxPlusBroken.warning_2, size: 34, color: c.ink),
            ),
            const SizedBox(height: 18),
            Text(
              'This page did not load',
              style: AppText.pageTitle.copyWith(color: c.ink),
            ),
            const SizedBox(height: 6),
            Text(
              'The page could not be displayed.',
              textAlign: TextAlign.center,
              style: AppText.small.copyWith(color: c.muted),
            ),
            const SizedBox(height: 20),
            AppButton(
              label: 'Retry',
              icon: IconsaxPlusBroken.refresh,
              onTap: () {
                setState(() {
                  _error = null;
                  _loading = true;
                });
                _web?.reload();
              },
            ),
            const SizedBox(height: 14),
            Text(
              _error ?? '',
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: AppText.caption.copyWith(color: c.hint),
            ),
          ],
        ),
      ),
    );
  }
}

/// Opens the preview of [path] (HTML, Markdown, SVG).
void openPreview(BuildContext context, String path) {
  final app = AppScope.read(context);
  if (!app.hasProject) {
    showToast(context, 'Open a folder first');
    return;
  }
  Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => PreviewScreen(path: path)));
}
