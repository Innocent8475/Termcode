import 'package:flutter/widgets.dart' show ScrollController, VoidCallback;

/// The live vertical scroll positions of the open code editors, keyed by
/// tab path. AppState reads them to persist where the user was; the editor
/// view registers/unregisters as tabs show and hide. One editor is on
/// screen at a time, so at most one entry lives here.
class CodeScroll {
  CodeScroll._();
  static final Map<String, ScrollController> _byPath = {};

  /// Registers [sc] as the live scroller of [path] (the editor of that
  /// tab is on screen). Returns the un-register callback.
  static VoidCallback bind(String path, ScrollController sc) {
    _byPath[path] = sc;
    return () {
      if (_byPath[path] == sc) _byPath.remove(path);
    };
  }

  /// The live scroller of [path], null when its editor is off screen.
  static ScrollController? of(String path) => _byPath[path];
}
