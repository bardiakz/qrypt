/// Pure-Dart debug/platform flags and pluggable diagnostic logger for Qrypt core.
///
/// Replaces `package:flutter/foundation.dart` (`kDebugMode`, `kIsWeb`,
/// `debugPrint`) inside core crypto, pipeline, compression, obfuscation, and
/// storage modules so `qrypt_core` can run without the Flutter SDK.
library;

/// Whether assertions are enabled (equivalent to Flutter's `kDebugMode`).
bool get kQryptDebugMode {
  var debug = false;
  assert(() {
    debug = true;
    return true;
  }());
  return debug;
}

/// Whether the code is running on the Dart web runtime (JS or Wasm),
/// equivalent to Flutter's `kIsWeb`.
const bool kQryptIsWeb = identical(0, 0.0);

/// Optional custom log sink (for example, routing core diagnostics to
/// Flutter's `debugPrint` or a structured logger).
typedef QryptLogSink = void Function(String message);

/// Configurable log sink. When `null`, [qryptLog] prints only in debug builds
/// and is a no-op in release builds.
QryptLogSink? qryptLogSink;

/// Emits a diagnostic log message from Qrypt core.
void qryptLog(String message) {
  final sink = qryptLogSink;
  if (sink != null) {
    sink(message);
    return;
  }
  if (kQryptDebugMode) {
    // ignore: avoid_print
    print(message);
  }
}
