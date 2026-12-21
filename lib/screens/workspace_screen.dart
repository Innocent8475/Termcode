import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../config/app_config.dart';
import '../state/app_state.dart';
import '../theme/app_colors.dart';
import '../widgets/sheets.dart';
import 'editor_view.dart';
import 'sidebar.dart';

/// Push drawer: the sidebar sits behind, the editor card slides right to reveal it.
/// Drag tracking is hard-clamped, with a simple ease-out on release (no spring).
class WorkspaceScreen extends StatefulWidget {
  const WorkspaceScreen({super.key});
  @override
  State<WorkspaceScreen> createState() => _WorkspaceScreenState();
}

class _WorkspaceScreenState extends State<WorkspaceScreen>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  bool _confirmingExit = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _t.dispose();
    super.dispose();
  }

  /// The app went to the background (or is about to be killed): snapshot
  /// the terminal tabs and stash dirty buffers NOW, not at next focus —
  /// after a kill there is no next focus.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      AppScope.read(context).persistForShutdown();
    }
  }
  late final AnimationController _t = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  );

  double _drawerWidth(BuildContext context) {
    final cfg = context.cfg;
    return (MediaQuery.sizeOf(context).width * cfg.space('drawerFraction'))
        .clamp(cfg.space('drawerMin'), cfg.space('drawerMax'))
        .toDouble();
  }

  void _open() => _t.animateTo(1, curve: Curves.easeOutCubic);
  void _close() => _t.animateTo(0, curve: Curves.easeOutCubic);
  void _toggle() => _t.value > 0.5 ? _close() : _open();

  void _dragUpdate(DragUpdateDetails d, double w) {
    _t.value = (_t.value + d.delta.dx / w).clamp(0.0, 1.0).toDouble();
  }

  void _dragEnd(DragEndDetails d, double w) {
    final v = d.velocity.pixelsPerSecond.dx / w;
    final open = v.abs() > 0.8 ? v > 0 : _t.value > 0.5;
    open ? _open() : _close();
  }



  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final w = _drawerWidth(context);
    final screenW = MediaQuery.sizeOf(context).width;
    return AnimatedBuilder(
      animation: _t,
      builder: (context, _) {
        final t = _t.value;
        return PopScope(
          canPop: t == 0 && !_confirmingExit,
          onPopInvokedWithResult: (didPop, _) async {
            if (didPop) return;
            if (t > 0) {
              _close();
              return;
            }
            // back at the root: ask once before killing the app — the
            // terminal sessions (and any unsaved work) die with it
            final app = AppScope.read(context);
            if (!app.settings.b('confirmExit')) {
              SystemNavigator.pop();
              return;
            }
            _confirmingExit = true;
            final ok = await confirmDialog(
              context,
              title: 'Exit TermCode?',
              message: app.terms.any((x) => x.alive)
                  ? 'Terminal sessions stop running. Unsaved files stay '
                      'stashed and come back on the next start.'
                  : 'Unsaved files stay stashed and come back on the next '
                      'start.',
              confirmLabel: 'Exit',
              destructive: true,
            );
            _confirmingExit = false;
            if (!context.mounted) return;
            if (ok) SystemNavigator.pop();
          },
          child: Scaffold(
            backgroundColor: c.bg,
            resizeToAvoidBottomInset: false,
            body: Stack(
              children: [
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: w,
                  child: GestureDetector(
                    onHorizontalDragUpdate: (d) => _dragUpdate(d, w),
                    onHorizontalDragEnd: (d) => _dragEnd(d, w),
                    child: Transform.translate(
                      offset: Offset(-(1 - t) * 36, 0),
                      child: Opacity(
                        opacity: (0.4 + t * 0.6).clamp(0.0, 1.0).toDouble(),
                        child: Sidebar(onClose: _close),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: w * t,
                  top: 0,
                  bottom: 0,
                  width: screenW,
                  child: Container(
                    decoration: BoxDecoration(
                      color: c.bg,
                      borderRadius: BorderRadius.horizontal(
                        left: Radius.circular(
                          context.cfg.radius('editorCard') * t,
                        ),
                      ),
                      border: t > 0
                          ? Border.all(color: c.border.fade(t), width: 1)
                          : null,
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: EditorView(onMenu: _toggle, drawerT: t),
                  ),
                ),
                if (t > 0)
                  Positioned(
                    left: w * t,
                    top: 0,
                    bottom: 0,
                    right: 0,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _close,
                      onHorizontalDragUpdate: (d) => _dragUpdate(d, w),
                      onHorizontalDragEnd: (d) => _dragEnd(d, w),
                    ),
                  ),
                if (t == 0)
                  Positioned(
                    left: 0,
                    top: 0,
                    bottom: 0,
                    width: 22,
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onHorizontalDragUpdate: (d) => _dragUpdate(d, w),
                      onHorizontalDragEnd: (d) => _dragEnd(d, w),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
