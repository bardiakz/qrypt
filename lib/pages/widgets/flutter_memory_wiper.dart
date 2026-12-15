import 'package:flutter/widgets.dart';

/// Flutter-specific controller wiping helpers complementing pure-Dart
/// `MemoryWiper`.
class FlutterMemoryWiper {
  FlutterMemoryWiper._();

  /// Clears a [TextEditingController]'s text, selection, and IME composing
  /// region.
  ///
  /// Note: Flutter's `UndoHistory` clears its internal undo/redo stack when a
  /// `TextField`'s `TextEditingController` instance is replaced, so callers
  /// clearing sensitive text fields should also swap in a fresh controller pair
  /// (`TextEditingController` + `UndoHistoryController`) and dispose the old
  /// ones on the next frame.
  static void wipeTextController(TextEditingController controller) {
    controller.value = TextEditingValue.empty;
  }
}
