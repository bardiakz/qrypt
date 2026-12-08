import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:qrypt/services/memory_wiper.dart';
import 'package:qrypt/services/settings/settings_storage_service.dart';

/// Result metadata returned after writing text to the system clipboard.
class ClipboardCopyResult {
  final bool markedSensitive;
  final bool autoClearScheduled;
  final Duration? clearAfter;

  const ClipboardCopyResult({
    required this.markedSensitive,
    required this.autoClearScheduled,
    this.clearAfter,
  });
}

/// Manages clipboard writes with opt-out sensitive data protection.
///
/// Strictly intended for **secret keys** and **decrypted plaintext** when
/// `isSensitive == true`. Non-sensitive payloads (ciphertexts, public keys,
/// obfuscation maps) bypass sensitive flags and auto-clear timers completely.
class ClipboardSecurityService {
  static const MethodChannel _channel = MethodChannel(
    'io.github.bardiakz.qrypt/clipboard_security',
  );

  static const Duration defaultAutoClearDuration = Duration(seconds: 60);

  static Timer? _clearTimer;
  static int _clearGeneration = 0;
  static Uint8List? _pendingSensitiveNonce;
  static Uint8List? _pendingSensitiveDigest;

  /// Whether Android 13+ `ClipDescription.EXTRA_IS_SENSITIVE` channel support
  /// is available on the current platform.
  static bool get supportsAndroidSensitiveFlag =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Whether a sensitive clipboard auto-clear timer is currently scheduled.
  static bool get hasPendingAutoClear =>
      _clearTimer != null && _clearTimer!.isActive;

  /// Cancels any scheduled sensitive clipboard clear timer and wipes stored
  /// comparison digest material.
  static void cancelPendingClear() {
    _clearTimer?.cancel();
    _clearTimer = null;
    _clearGeneration++;
    MemoryWiper.wipeBytes(_pendingSensitiveNonce);
    _pendingSensitiveNonce = null;
    MemoryWiper.wipeBytes(_pendingSensitiveDigest);
    _pendingSensitiveDigest = null;
  }

  static Uint8List _computeSaltedDigest(Uint8List nonce, String text) {
    final textBytes = Uint8List.fromList(utf8.encode(text));
    try {
      final combined = Uint8List(nonce.length + textBytes.length);
      try {
        combined.setRange(0, nonce.length, nonce);
        combined.setRange(nonce.length, combined.length, textBytes);
        return Uint8List.fromList(sha256.convert(combined).bytes);
      } finally {
        MemoryWiper.wipeBytes(combined);
      }
    } finally {
      MemoryWiper.wipeBytes(textBytes);
    }
  }

  static bool _constantTimeEquals(Uint8List a, Uint8List b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }

  /// Copies [text] to the clipboard.
  ///
  /// When [isSensitive] is `true` and the user has **Protect Sensitive Clipboard**
  /// enabled in Settings (enabled by default):
  /// - Marks the clipboard entry as sensitive (`EXTRA_IS_SENSITIVE`) on Android.
  /// - Schedules an auto-clear timer (60 seconds by default) that clears the
  ///   clipboard **only** if it still contains the exact copied secret.
  ///   Comparison uses a per-copy salted SHA-256 digest so the plaintext secret
  ///   is not retained in static memory during the timer window.
  ///
  /// When [isSensitive] is `false` (ciphertexts, public keys, obfuscation maps),
  /// or when the Settings toggle is disabled, writes directly via standard
  /// `Clipboard.setData` with no auto-clear timer.
  static Future<ClipboardCopyResult> copyText(
    String text, {
    required bool isSensitive,
    Duration? autoClearDuration,
  }) async {
    // Always cancel any prior timer so copying new content never causes an
    // older secret's timer to interfere.
    cancelPendingClear();

    final protectionEnabled = isSensitive
        ? await SettingsStorageService.isSensitiveClipboardProtectionEnabled()
        : false;

    if (!isSensitive || !protectionEnabled) {
      await Clipboard.setData(ClipboardData(text: text));
      return const ClipboardCopyResult(
        markedSensitive: false,
        autoClearScheduled: false,
      );
    }

    bool markedSensitive = false;
    if (supportsAndroidSensitiveFlag) {
      try {
        final nativeResult = await _channel.invokeMethod<bool>(
          'setSensitiveText',
          {'text': text, 'label': 'Qrypt Secret'},
        );
        markedSensitive = nativeResult ?? false;
      } on MissingPluginException {
        markedSensitive = false;
      } on PlatformException catch (e) {
        if (kDebugMode) {
          debugPrint('Failed to set Android sensitive clipboard flag: $e');
        }
        markedSensitive = false;
      }
    }

    if (!markedSensitive) {
      await Clipboard.setData(ClipboardData(text: text));
    }

    // Re-cancel right before scheduling so overlapping async copyText calls
    // cannot leak a prior timer or leave previous digest buffers unwiped.
    cancelPendingClear();

    final clearDuration = autoClearDuration ?? defaultAutoClearDuration;
    final rng = Random.secure();
    final nonce = Uint8List.fromList(
      List<int>.generate(16, (_) => rng.nextInt(256)),
    );
    final digest = _computeSaltedDigest(nonce, text);
    final generation = _clearGeneration;

    _pendingSensitiveNonce = nonce;
    _pendingSensitiveDigest = digest;
    _clearTimer = Timer(clearDuration, () {
      unawaited(_clearIfUnchanged(generation));
    });

    return ClipboardCopyResult(
      markedSensitive: markedSensitive,
      autoClearScheduled: true,
      clearAfter: clearDuration,
    );
  }

  static Future<void> _clearIfUnchanged(int generation) async {
    if (generation != _clearGeneration ||
        _pendingSensitiveNonce == null ||
        _pendingSensitiveDigest == null) {
      return;
    }

    final expectedNonce = _pendingSensitiveNonce!;
    final expectedDigest = _pendingSensitiveDigest!;
    _clearTimer = null;
    _pendingSensitiveNonce = null;
    _pendingSensitiveDigest = null;

    try {
      final current = await Clipboard.getData('text/plain');
      if (generation != _clearGeneration) {
        return;
      }
      final currentText = current?.text;
      if (currentText == null) {
        return;
      }

      final currentDigest = _computeSaltedDigest(expectedNonce, currentText);
      bool matches;
      try {
        matches = _constantTimeEquals(currentDigest, expectedDigest);
      } finally {
        MemoryWiper.wipeBytes(currentDigest);
      }

      if (!matches) {
        // User already copied something else; do not touch their clipboard.
        return;
      }

      bool clearedNatively = false;
      if (supportsAndroidSensitiveFlag) {
        try {
          final result = await _channel.invokeMethod<bool>('clearClipboard');
          clearedNatively = result ?? false;
        } on MissingPluginException {
          clearedNatively = false;
        } on PlatformException {
          clearedNatively = false;
        }
      }

      if (!clearedNatively) {
        await Clipboard.setData(const ClipboardData(text: ''));
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Failed to auto-clear sensitive clipboard: $e');
      }
    } finally {
      MemoryWiper.wipeBytes(expectedNonce);
      MemoryWiper.wipeBytes(expectedDigest);
    }
  }
}
