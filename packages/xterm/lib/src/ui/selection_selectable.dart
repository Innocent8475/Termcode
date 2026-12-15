// Selectable protocol bridge for RenderTerminal: plugs the terminal into
// Flutter's own selection system, so the OS-native selection experience —
// the framework's drag handles, magnifier, and adaptive context menu —
// comes from the same widgets an Android text surface uses, instead of a
// hand-rolled overlay.
//
// The terminal grid is not a TextSpan tree, so content offsets here are
// *cell* offsets flattened row-major: the (0,0)-based linear index maps to
// CellOffset(index % viewWidth, index ~/ viewWidth). Selection events
// arrive in global coordinates; globalToLocal + getCellOffset translate
// them back to grid positions.

part of 'render.dart';

/// The [Selectable] protocol on top of the terminal's own
/// [TerminalController] selection state. The gesture side (long-press to
/// select a word, drag handles) is driven by the framework's
/// SelectableRegion; the terminal's own long-press word selection is kept
/// for direct touch and writes into the same controller state.
mixin _TerminalSelectableMixin on RenderBox implements Selectable {
  TerminalController get selectionController;
  Terminal get selectableTerminal;

  // ---- Selectable bookkeeping -----------------------------------------

  final Set<VoidCallback> _selectionListeners = <VoidCallback>{};
  SelectionGeometry _selectionGeometry = const SelectionGeometry(
    status: SelectionStatus.none,
    hasContent: false,
  );

  @override
  SelectionGeometry get value => _selectionGeometry;

  @override
  void addListener(VoidCallback listener) =>
      _selectionListeners.add(listener);

  @override
  void removeListener(VoidCallback listener) =>
      _selectionListeners.remove(listener);

  void notifySelectionListeners() =>
      _selectionListeners.toList().forEach((f) => f());

  @override
  void dispose() {
    _selectionListeners.clear();
    super.dispose();
  }

  // Layer links for the OS-native selection handles; the framework pushes
  // them and we must paint them as LeaderLayer anchors at the selection
  // edges so the handle overlays track the terminal.
  LayerLink? _startHandleLayerLink;
  LayerLink? _endHandleLayerLink;

  @override
  void pushHandleLayers(LayerLink? startHandle, LayerLink? endHandle) {
    if (_startHandleLayerLink != startHandle ||
        _endHandleLayerLink != endHandle) {
      _startHandleLayerLink = startHandle;
      _endHandleLayerLink = endHandle;
      // The framework pushes layer links during tree finalization, which can
      // race past this render object's disposal — never mark a disposed
      // object as needing paint.
      if (debugDisposed != true) {
        markNeedsPaint();
      }
    }
  }

  // ---- Geometry ---------------------------------------------------------

  // `size` and `getTransformTo` come from RenderBox itself.

  @override
  List<Rect> get boundingBoxes {
    final sel = selectionController.selection?.normalized;
    if (sel == null) return const <Rect>[];
    return _selectionRectsFor(sel);
  }

  List<Rect> _selectionRectsFor(BufferRange sel) {
    final rects = <Rect>[];
    final cell = (this as RenderTerminal).cellSize;
    for (final segment in sel.toSegments()) {
      final start = segment.start ?? 0;
      final end = segment.end ?? (this as RenderTerminal).viewWidth;
      final top = (this as RenderTerminal).getOffset(
        CellOffset(start, segment.line),
      ).dy;
      rects.add(
        Rect.fromLTWH(_paddingLeft, top, (end - start) * cell.width, cell.height),
      );
    }
    return rects;
  }

  double get _paddingLeft => (this as RenderTerminal).paddingLeft;

  /// Linear cell-index of [offset] in the flattened grid.
  int _cellIndex(CellOffset c) =>
      c.y * viewWidth + c.x.clamp(0, viewWidth);

  int get viewWidth => selectableTerminal.viewWidth;

  @override
  int get contentLength =>
      selectableTerminal.buffer.lines.length * viewWidth;

  // ---- Event dispatch ---------------------------------------------------

  @override
  SelectionResult dispatchSelectionEvent(SelectionEvent event) {
    final renderTerminal = this as RenderTerminal;
    final controller = selectionController;
    final previous = controller.selection;

    switch (event.type) {
      case SelectionEventType.clear:
        controller.clearSelection();
        break;

      case SelectionEventType.selectAll:
        final lastLine = selectableTerminal.buffer.lines.length - 1;
        if (lastLine >= 0) {
          final base = selectableTerminal.buffer.createAnchorFromOffset(
            const CellOffset(0, 0),
          );
          // The end anchor sits after the last cell of the last line.
          final extent = selectableTerminal.buffer.createAnchorFromOffset(
            CellOffset(viewWidth, lastLine),
          );
          controller.setSelection(base, extent);
        }
        break;

      case SelectionEventType.selectWord:
        final e = event as SelectWordSelectionEvent;
        final local = renderTerminal.globalToLocal(e.globalPosition);
        renderTerminal.selectWord(local);
        break;

      case SelectionEventType.selectParagraph:
        // A terminal line ≈ a paragraph.
        final e = event as SelectParagraphSelectionEvent;
        final local = renderTerminal.globalToLocal(e.globalPosition);
        renderTerminal.selectWord(local);
        break;

      case SelectionEventType.startEdgeUpdate:
      case SelectionEventType.endEdgeUpdate:
        final e = event as SelectionEdgeUpdateEvent;
        final local = renderTerminal.globalToLocal(e.globalPosition);
        final cell = renderTerminal.getCellOffset(local);
        final isEnd = event.type == SelectionEventType.endEdgeUpdate;
        final isReversed = _currentSelectionReversed;
        final anchorSide = isEnd == !isReversed;
        _updateSelectionEdge(cell, isEndEdge: anchorSide);
        break;

      case SelectionEventType.granularlyExtendSelection:
      case SelectionEventType.directionallyExtendSelection:
        // The toolbar never sends these on mobile; cell grids have no
        // character-granularity to honor them with anyway.
        break;
    }

    if (controller.selection != previous) {
      _didChangeSelection();
    }
    return SelectionResult.end;
  }

  bool get _currentSelectionReversed {
    final sel = selectionController.selection;
    if (sel == null) return false;
    return sel.end.isBefore(sel.begin);
  }

  /// Sets one edge of the selection to [cell] (character granularity: one
  /// cell), keeping the opposite edge in place.
  void _updateSelectionEdge(CellOffset cell, {required bool isEndEdge}) {
    final controller = selectionController;
    final sel = controller.selection;
    final clamped = CellOffset(
      cell.x.clamp(0, viewWidth - 1),
      cell.y.clamp(0, selectableTerminal.buffer.lines.length - 1),
    );

    if (sel == null) {
      // A collapsed selection at the touched cell — exactly what an
      // EditableText does on first touch-drag.
      controller.setSelection(
        selectableTerminal.buffer.createAnchorFromOffset(clamped),
        selectableTerminal.buffer.createAnchorFromOffset(
          CellOffset(clamped.x + 1, clamped.y),
        ),
      );
      return;
    }

    final normalized = sel.normalized;
    final keep = isEndEdge ? normalized.begin : normalized.end;
    final moving = clamped;
    final base = isEndEdge ? keep : moving;
    final extent = isEndEdge ? moving : keep;
    controller.setSelection(
      selectableTerminal.buffer.createAnchorFromOffset(base),
      selectableTerminal.buffer.createAnchorFromOffset(extent),
    );
  }

  // ---- Content ----------------------------------------------------------

  @override
  SelectedContent? getSelectedContent() {
    final sel = selectionController.selection?.normalized;
    if (sel == null || sel.isCollapsed) return null;
    return SelectedContent(plainText: _selectedText(sel));
  }

  @override
  SelectedContentRange? getSelection() {
    final sel = selectionController.selection?.normalized;
    if (sel == null) return null;
    return SelectedContentRange(
      startOffset: _cellIndex(sel.begin),
      endOffset: _cellIndex(sel.end),
    );
  }

  String _selectedText(BufferRange sel) {
    return selectableTerminal.buffer.getText(sel);
  }

  // ---- Notifications ---------------------------------------------------

  /// Called by the owning render object whenever the controller's selection
  /// (or the scroll offset / terminal size that moves it) changes so the
  /// framework can reposition the native handles.
  void updateSelectionGeometry() {
    final sel = selectionController.selection?.normalized;
    final cell = (this as RenderTerminal).cellSize;
    if (sel == null) {
      _selectionGeometry = const SelectionGeometry(
        status: SelectionStatus.none,
        hasContent: true,
      );
    } else {
      final renderTerminal = this as RenderTerminal;
      final startPt = renderTerminal.getOffset(sel.begin);
      final endPt = renderTerminal.getOffset(sel.end);
      final reversed = _currentSelectionReversed;
      final start = SelectionPoint(
        localPosition: startPt,
        lineHeight: cell.height,
        handleType: reversed
            ? TextSelectionHandleType.right
            : TextSelectionHandleType.left,
      );
      final end = SelectionPoint(
        localPosition: endPt.translate(cell.width, 0),
        lineHeight: cell.height,
        handleType: reversed
            ? TextSelectionHandleType.left
            : TextSelectionHandleType.right,
      );
      _selectionGeometry = SelectionGeometry(
        startSelectionPoint: start,
        endSelectionPoint: end,
        selectionRects: _selectionRectsFor(sel),
        status: SelectionStatus.uncollapsed,
        hasContent: true,
      );
    }
    notifySelectionListeners();
  }

  void _didChangeSelection() {
    updateSelectionGeometry();
    (this as RenderTerminal).markNeedsPaint();
  }
}
