// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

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
