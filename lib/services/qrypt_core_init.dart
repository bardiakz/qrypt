import '../models/custom_obfuscation_profile.dart';
import '../models/obfuscation_method.dart';
import 'compression.dart';
import 'core_logger.dart';
import 'obfuscation/obfuscation_service.dart';
import 'oqs_loader.dart';
import 'tag_manager.dart';

/// One-call bootstrap helper for Qrypt's stateless pure-Dart core.
///
/// Initializes obfuscation codecs, tag lookup tables (including optional
/// caller-supplied custom v2 obfuscation profiles), and optionally configures
/// native `es_compression` and `liboqs` library paths without coupling to any
/// UI framework or storage backend.
class QryptCore {
  QryptCore._();

  /// Initializes Qrypt's core subsystems in the required dependency order:
  /// 1. Optional diagnostic [logSink]
  /// 2. Built-in obfuscation codecs (with optional [legacyMapOverrides])
  /// 3. Tag tables + optional [customProfiles]
  /// 4. Optional native compression (`es_compression`) and `liboqs` loaders
  static void initialize({
    Map<ObfuscationMethod, Map<String, String>> legacyMapOverrides = const {},
    List<CustomObfuscationProfile> customProfiles = const [],
    bool configureNativeCompression = false,
    String? nativeCompressionBasePath,
    List<String> nativeCompressionSearchPaths = const [],
    bool initializeLibOqs = false,
    String? libOqsLibraryPath,
    String? libOqsReleaseArchiveRoot,
    List<String> libOqsSearchPaths = const [],
    QryptLogSink? logSink,
  }) {
    if (logSink != null) {
      qryptLogSink = logSink;
    }

    ObfuscationService.initialize(legacyMapOverrides: legacyMapOverrides);
    TagManager.loadAllTags();
    TagManager.updateCustomTags(customProfiles);

    if (configureNativeCompression ||
        nativeCompressionBasePath != null ||
        nativeCompressionSearchPaths.isNotEmpty) {
      Compression.setNativeLibPaths(
        basePath: nativeCompressionBasePath,
        extraSearchPaths: nativeCompressionSearchPaths,
      );
    }

    if (initializeLibOqs ||
        libOqsLibraryPath != null ||
        libOqsReleaseArchiveRoot != null ||
        libOqsSearchPaths.isNotEmpty) {
      OqsLoader.initialize(
        libraryPath: libOqsLibraryPath,
        releaseArchiveRoot: libOqsReleaseArchiveRoot,
        extraSearchPaths: libOqsSearchPaths,
      );
    }
  }
}
