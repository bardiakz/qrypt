import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../models/Qrypt.dart';
import '../models/rsa_key_pair.dart';

/// Utilities for clearing sensitive in-memory buffers, UI controllers, undo
/// stacks, and [Qrypt] pipeline containers.
///
/// ### Runtime Guarantees & Dart VM Limitations
/// - **Mutable byte buffers (`Uint8List` / growable `List<int>`)** are
///   deterministically overwritten with zeros in-place via [wipeBytes].
/// - **UI controllers, undo stacks, and state containers** have all strong
///   references dropped via [wipeTextController] (paired with controller
///   replacement to flush Flutter's `UndoHistory` stack) and [wipeQrypt],
///   preventing recovery via Undo (`Ctrl+Z`/`Cmd+Z`), mode switching, or stale
///   Riverpod state, and making prior objects immediately eligible for GC.
/// - **Dart `String` immutability:** Dart strings are immutable objects on the
///   managed VM heap and cannot be zeroed in-place from Dart code (and OS/IME
///   input pipelines may temporarily buffer typed text). Dropping all
///   references, clearing undo history, disabling IME personalized learning,
///   and zeroing owned byte buffers provides the strongest deterministic
///   hygiene available in Dart/Flutter.
class MemoryWiper {
  MemoryWiper._();

  /// Overwrites every byte in [buffer] with `0` in-place when [buffer] is
  /// non-null, non-empty, and mutable.
  ///
  /// Safely ignores unmodifiable lists (such as `const <int>[]` or
  /// `UnmodifiableUint8ListView`) without throwing.
  static void wipeBytes(List<int>? buffer) {
    if (buffer == null || buffer.isEmpty) return;
    try {
      buffer.fillRange(0, buffer.length, 0);
    } on UnsupportedError {
      // Unmodifiable list/view cannot be overwritten in-place.
    }
  }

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

  /// Zeroes all owned mutable byte buffers on [qrypt] and resets every text,
  /// key, and payload reference so no sensitive material remains reachable.
  ///
  /// Shared key-pair objects ([Qrypt.kemKeyPair], [Qrypt.dsaKeyPair]) are
  /// detached without mutating their underlying key material, because those
  /// instances may still be owned by key-management providers.
  static void wipeQrypt(Qrypt? qrypt) {
    if (qrypt == null) return;

    wipeBytes(qrypt.compressedText);
    qrypt.compressedText = Uint8List(0);

    wipeBytes(qrypt.deCompressedText);
    qrypt.deCompressedText = const <int>[];

    wipeBytes(qrypt.kemSharedSecret);
    qrypt.kemSharedSecret = null;

    wipeBytes(qrypt.ciphertext);
    qrypt.ciphertext = null;

    qrypt.text = '';
    qrypt.inputCiphertext = '';
    qrypt.customKey = 'noCustomKey';
    qrypt.useCustomKey = false;
    qrypt.tag = '';
    qrypt.customMap = null;

    qrypt.rsaKeyPair = RSAKeyPair.empty;
    qrypt.rsaSignKeyPair = null;
    qrypt.rsaReceiverPublicKey = 'noPublicKey';
    qrypt.rsaSenderPublicKey = 'noPublicKey';
    qrypt.rsaVerifyPublicKey = null;

    qrypt.kemReceiverPublicKey = 'noPublicKey';
    qrypt.kemKeyPair = null;

    qrypt.dsaKeyPair = null;
    qrypt.dsaVerifyPublicKey = null;
  }

  /// Creates a metadata-only copy of [source] containing only pipeline enum
  /// fields (with empty text and no keys or byte buffers), suitable for
  /// displaying decryption summary badges without retaining decrypted plaintext.
  static Qrypt metadataOnlyCopy(Qrypt source) {
    return Qrypt(
      text: '',
      encryption: source.encryption,
      obfuscation: source.obfuscation,
      compression: source.compression,
      sign: source.sign,
    );
  }
}
