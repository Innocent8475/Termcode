import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../config/app_config.dart';
import '../state/app_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_text.dart';
import '../utils/paths.dart';
import '../widgets/round_button.dart';
import '../widgets/toast.dart';

/// Runs the open HTML / Markdown / SVG file: local server + WebView, reloads on save.
class PreviewScreen extends StatefulWidget {
  const PreviewScreen({super.key, required this.path});
  final String path;
  @override
  State<PreviewScreen> createState() => _PreviewScreenState();
}

class _ConsoleLine {
  const _ConsoleLine(this.level, this.text);
  final String level, text;
}

class _PreviewScreenState extends State<PreviewScreen> {
  WebViewController? _web;
  String? _url;
  String? _error;
  bool _loading = true;
  bool _console = false;
  int _width = 0; // 0 = full, else simulated device width
  final List<_ConsoleLine> _log = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  Future<void> _start() async {
    final app = AppScope.read(context);
    final colors = context.c;
    try {
      final url = await app.previewUrl(widget.path, colors);
      final ctl = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(colors.bg)
        ..setNavigationDelegate(NavigationDelegate(
          onPageStarted: (u) {
            if (mounted) {
              setState(() {
                _loading = true;
                _log.clear();
              });
            }
          },
          onPageFinished: (u) {
            if (mounted) {
              setState(() {
                _loading = false;
                _url = u;
              });
            }
          },
          onWebResourceError: (e) {
            if (mounted) setState(() => _error = e.description);
          },
        ))
        ..setOnConsoleMessage((m) {
          if (mounted) setState(() => _log.add(_ConsoleLine(m.level.name, m.message)));
        });
      await ctl.loadRequest(Uri.parse(url));
      if (mounted) {
        setState(() {
          _web = ctl;
          _url = url;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final m = MediaQuery.of(context);
    final g = context.gutter;
    Widget sizeBtn(int w, IconData icon) => RoundButton(
        icon: icon, selected: _width == w, onTap: () => setState(() => _width = w));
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
        body: Column(children: [
          Padding(
            padding: EdgeInsets.fromLTRB(g - 4, m.padding.top + 8, g - 4, 8),
            child: Row(children: [
              RoundButton(
                  icon: IconsaxPlusBroken.arrow_left_1,
                  onTap: () => Navigator.pop(context),
                  semanticLabel: 'Close preview'),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(baseName(widget.path),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.headerTitle.copyWith(color: c.ink)),
                  Text(_url ?? 'Starting server...',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.caption.copyWith(color: c.muted)),
                ]),
              ),
              sizeBtn(0, IconsaxPlusBroken.mobile),
              const SizedBox(width: 6),
              sizeBtn(768, IconsaxPlusBroken.element_equal),
              const SizedBox(width: 6),
              RoundButton(
                  icon: IconsaxPlusBroken.refresh,
                  onTap: () {
                    _web?.reload();
                  }),
              const SizedBox(width: 6),
              RoundButton(
                  icon: IconsaxPlusBroken.command_square,
                  selected: _console,
                  onTap: () => setState(() => _console = !_console)),
            ]),
          ),
          if (_loading && _error == null) LinearProgressIndicator(minHeight: 2, color: c.ink, backgroundColor: c.divider),
          Expanded(
            child: _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(_error!,
                          textAlign: TextAlign.center,
                          style: AppText.small.copyWith(color: c.danger)),
                    ),
                  )
                : _web == null
                    ? const SizedBox.shrink()
                    : Center(
                        child: Container(
                          width: _width == 0 ? double.infinity : _width.toDouble(),
                          decoration: BoxDecoration(
                            border: _width == 0 ? null : Border.symmetric(vertical: BorderSide(color: c.border)),
                          ),
                          child: WebViewWidget(controller: _web!),
                        ),
                      ),
          ),
          if (_console)
            Container(
              height: 170,
              width: double.infinity,
              decoration: BoxDecoration(
                color: c.surface,
                border: Border(top: BorderSide(color: c.border)),
              ),
              child: _log.isEmpty
                  ? Center(child: Text('Console is empty', style: AppText.small.copyWith(color: c.muted)))
                  : ListView.builder(
                      padding: const EdgeInsets.all(12),
                      itemCount: _log.length,
                      itemBuilder: (_, i) {
                        final l = _log[i];
                        final col = l.level == 'error'
                            ? c.danger
                            : l.level == 'warning'
                                ? c.syntax.number
                                : c.ink;
                        return Text(l.text, style: AppText.monoSmall.copyWith(color: col));
                      },
                    ),
            ),
          SizedBox(height: m.padding.bottom),
        ]),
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
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PreviewScreen(path: path)));
}
