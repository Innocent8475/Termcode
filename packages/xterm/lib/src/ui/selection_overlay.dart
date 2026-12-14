import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:xterm/src/core/buffer/cell_offset.dart';
import 'package:xterm/src/core/buffer/range.dart';
import 'package:xterm/src/terminal.dart';
import 'package:xterm/src/ui/controller.dart';
import 'package:xterm/src/ui/render.dart';

/// Android-style selection overlay for the terminal, layered on top of
/// TerminalView: two drag handles pinned to the ends of the selection and
/// a floating toolbar (Copy / Paste / Select all) that flips below the
/// selection when there is no room above it — the same placement rules a
/// SelectableRegion uses on Android. The overlay never mutates the
/// selection by itself; drags are forwarded through [onHandleDrag].
///
/// [renderTerminal] is a *lazy* lookup: the viewport's render object is
/// resolved only when there is a selection to draw (after the terminal
/// has mounted). Resolving it during the first build would hit the null
/// assertion in TerminalViewState.renderTerminal and blank the view.
class TerminalSelectionOverlay extends StatefulWidget {
  const TerminalSelectionOverlay({
    super.key,
    required this.renderTerminal,
    required this.controller,
    this.terminal,
    this.onPaste,
    this.onHandleDrag,
  });

  /// Resolves the viewport's [RenderTerminal] on demand. Never called
  /// during the first build — see the class comment.
  final RenderTerminal? Function() renderTerminal;

  /// Owns the selection; its notifications rebuild the overlay.
  final TerminalController controller;

  /// Terminal used for Copy (extract the selected text) and Select all.
  final Terminal? terminal;

  /// Called when the user taps Paste in the toolbar.
  final ValueChanged<String>? onPaste;

  /// Drag-to-reselect callback from the handles: [side] is which end moved,
  /// [cell] is the cell the handle was dragged to.
  final void Function(SelectionHandleSide side, CellOffset cell)?
      onHandleDrag;

  @override
  State<TerminalSelectionOverlay> createState() =>
      TerminalSelectionOverlayState();
}

class TerminalSelectionOverlayState
    extends State<TerminalSelectionOverlay> {
  /// Space between the selection rect and the toolbar.
  static const double _toolbarGap = 8.0;

  /// Handle radius in logical pixels — the size Android's own text
  /// selection handles use.
  static const double _handleRadius = 5.5;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerUpdate);
  }

  @override
  void didUpdateWidget(TerminalSelectionOverlay old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_onControllerUpdate);
      widget.controller.addListener(_onControllerUpdate);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerUpdate);
    super.dispose();
  }

  void _onControllerUpdate() {
    if (mounted) setState(() {});
  }

  BufferRange? get _selection => widget.controller.selection;

  @override
  Widget build(BuildContext context) {
    final selection = _selection;
    // No selection (the normal case): draw nothing and, crucially, resolve
    // no render objects — a first build with no selection must be inert.
    if (selection == null) return const SizedBox.shrink();

    // Resolve the viewport lazily, only once there is something to draw.
    final renderTerminal = widget.renderTerminal();
    if (renderTerminal == null) return const SizedBox.shrink();

    final cell = renderTerminal.cellSize;
    final from = renderTerminal.getOffset(selection.begin);
    final to = renderTerminal.getOffset(selection.end);

    final isReversed = selection.end.isBefore(selection.begin);
    final start = isReversed ? to : from;
    final finish = isReversed ? from : to;

    // The selection rectangle: from the first selected cell to the end of
    // the last selected cell (independent of drag direction).
    final rect = Rect.fromLTRB(
      math.min(start.dx, finish.dx),
      math.min(start.dy, finish.dy),
      math.max(start.dx, finish.dx) + cell.width,
      math.max(start.dy, finish.dy) + cell.height,
    );

    return LayoutBuilder(builder: (context, constraints) {
      final toolbarSize = _toolbarSize(context);
      final toolbarLeft = (rect.center.dx - toolbarSize.width / 2)
          .clamp(0.0, math.max(0.0, constraints.maxWidth - toolbarSize.width))
          .toDouble();

      // Toolbar above the selection when it fits, below otherwise.
      var toolbarTop = rect.top - _toolbarGap - toolbarSize.height;
      if (toolbarTop < 0) {
        toolbarTop = math.min(
          rect.bottom + _toolbarGap,
          math.max(0.0, constraints.maxHeight - toolbarSize.height),
        );
      }

      return Stack(clipBehavior: Clip.none, children: [
        Positioned(
          left: toolbarLeft,
          top: toolbarTop,
          child: _SelectionToolbar(
            copy: _copySelection,
            paste: widget.onPaste == null ? null : _pasteClipboard,
            selectAll: _selectAll,
          ),
        ),
        Positioned(
          left: rect.left - _handleRadius,
          top: rect.top + rect.height / 2 - _handleRadius,
          child: _buildHandle(SelectionHandleSide.start, rect),
        ),
        Positioned(
          // The end handle sits at the trailing edge of the selection.
          left: rect.right - _handleRadius,
          top: rect.bottom - cell.height + rect.height / 2 - _handleRadius,
          child: _buildHandle(SelectionHandleSide.end, rect),
        ),
      ]);
    });
  }

  /// Handle at one end of the selection: the drop-shaped glyph Android
  /// pins to selection edges, draggable to re-anchor that end.
  ///
  /// Drag mechanics: while the handle moves, the finger position relative
  /// to the OVERLAY (which is coterminous with the terminal render area)
  /// is converted to a cell; each move re-anchors that selection end to
  /// it. Pan details give positions relative to this small handle widget,
  /// so the anchor's own position inside the overlay is added first.
  Widget _buildHandle(SelectionHandleSide side, Rect rect) {
    // The handle's pin (its center) position within the overlay:
    final pinX = side == SelectionHandleSide.start
        ? rect.left // left edge of the selection
        : rect.right; // trailing edge
    final pinY = rect.top + rect.height / 2;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanUpdate: (details) {
        // Position of the finger within the overlay = pin + how far the
        // finger has moved since the drag began.
        final fingerInOverlay =
            Offset(pinX, pinY) + details.localPosition;
        final renderTerminal = widget.renderTerminal();
        if (renderTerminal == null) return;
        widget.onHandleDrag?.call(
          side,
          renderTerminal.getCellOffset(fingerInOverlay),
        );
      },
      child: CustomPaint(
        size: Size.square(_handleRadius * 2),
        painter: _HandlePainter(radius: _handleRadius),
      ),
    );
  }

  Size _toolbarSize(BuildContext context) {
    var width = 0.0;
    const height = 44.0;
    // Copy + Paste + Select all, ~68px per button + padding.
    width = (widget.onPaste != null ? 3 : 2) * 68.0 + 8.0;
    return Size(width, height);
  }

  void _copySelection() {
    final sel = _selection;
    if (sel == null) return;
    final text = widget.terminal?.buffer.getText(sel);
    if (text != null && text.isNotEmpty) {
      Clipboard.setData(ClipboardData(text: text));
    }
    widget.controller.clearSelection();
  }

  Future<void> _pasteClipboard() async {
    final data = await Clipboard.getData('text/plain');
    if (data?.text != null) {
      widget.onPaste?.call(data!.text!);
    }
    widget.controller.clearSelection();
  }

  void _selectAll() {
    final terminal = widget.terminal;
    if (terminal == null) return;
    final buffer = terminal.buffer;
    if (buffer.lines.length == 0) return;
    final last = buffer.lines[buffer.lines.length - 1];
    widget.controller.setSelection(
      buffer.createAnchor(0, 0),
      buffer.createAnchor(last.length, buffer.lines.length - 1),
    );
  }
}

enum SelectionHandleSide { start, end }

/// The floating toolbar. Kept private (no public API surface change).
class _SelectionToolbar extends StatelessWidget {
  const _SelectionToolbar({
    required this.copy,
    this.paste,
    required this.selectAll,
  });

  final VoidCallback copy;
  final VoidCallback? paste;
  final VoidCallback selectAll;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(6),
      elevation: 4,
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          _btn(Icons.copy, 'Copy', copy),
          if (paste != null) _btn(Icons.content_paste, 'Paste', paste!),
          _btn(Icons.select_all, 'Select all', selectAll),
        ]),
      ),
    );
  }

  Widget _btn(IconData icon, String label, VoidCallback fn) {
    return InkWell(
      onTap: fn,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Icon(icon, size: 18, color: const Color(0xFF2196F3)),
      ),
    );
  }
}

class _HandlePainter extends CustomPainter {
  const _HandlePainter({required this.radius});

  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF2196F3)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(radius, radius), radius, paint);
    // A slightly darker rim gives the handle definition on light
    // backgrounds, like Android's own handles.
    canvas.drawCircle(
      Offset(radius, radius),
      radius - 0.5,
      Paint()
        ..color = const Color(0xFF1976D2)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_HandlePainter old) => radius != old.radius;
}
