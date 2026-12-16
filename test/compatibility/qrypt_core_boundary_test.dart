import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:qrypt/qrypt_core.dart';

/// Pure-Dart, stateless boundary guard & headless execution test for
/// `qrypt_core`.
///
/// Guarantees that every file in the standalone `qrypt_core` surface remains
/// 100% free of Flutter SDK, Riverpod, UI, and persistence/storage imports so
/// `qrypt_core` can be published as a stateless Dart package (like `obfuscate`
/// and `oqs`) for Flutter apps, `qrypt_cli`, and messaging applications.
void main() {
  group('qrypt_core pure-Dart & storage-free import boundary', () {
    final coreFiles = <String>[
      'lib/qrypt_core.dart',
      ..._listDartFiles('lib/models'),
      ..._listDartFiles('lib/resources/obfuscation'),
      ..._listDartFiles('lib/services/pipeline'),
      'lib/services/aes/aes_key_utils.dart',
      'lib/services/aes_encryption.dart',
      'lib/services/compression.dart',
      'lib/services/compression_io.dart',
      'lib/services/compression_web.dart',
      'lib/services/core_logger.dart',
      'lib/services/crypto.dart',
      'lib/services/input_handler.dart',
      'lib/services/kem/kem_crypto_service.dart',
      'lib/services/memory_wiper.dart',
      'lib/services/ml_dsa/ml_dsa_crypto_service.dart',
      'lib/services/obfuscation/obfuscation_service.dart',
      'lib/services/obfuscation/v2_map_generator.dart',
      'lib/services/oqs_bridge.dart',
      'lib/services/oqs_bridge_io.dart',
      'lib/services/oqs_bridge_stub.dart',
      'lib/services/oqs_loader.dart',
      'lib/services/oqs_loader_io.dart',
      'lib/services/oqs_loader_stub.dart',
      'lib/services/qrypt_core_init.dart',
      'lib/services/rsa/rsa_crypto_service.dart',
      'lib/services/tag_manager.dart',
    ];

    final forbiddenImportPatterns = <RegExp>[
      RegExp(r'''import\s+['"]package:flutter/'''),
      RegExp(r'''import\s+['"]package:flutter_riverpod/'''),
      RegExp(r'''import\s+['"]package:flutter_secure_storage/'''),
      RegExp(r'''import\s+['"][^'"]*global_resources\.dart['"]'''),
      RegExp(r'''import\s+['"][^'"]*secure_storage_config\.dart['"]'''),
      RegExp(r'''import\s+['"][^'"]*key_value_store\.dart['"]'''),
      RegExp(r'''import\s+['"][^'"]*_storage_service\.dart['"]'''),
      RegExp(r'''import\s+['"][^'"]*obfuscation_map_repository\.dart['"]'''),
      RegExp(r'''import\s+['"][^'"]*encryption_coordinator\.dart['"]'''),
      RegExp(r'''import\s+['"][^'"]*/pages/'''),
      RegExp(r'''import\s+['"][^'"]*/providers/'''),
    ];

    test('core surface contains zero Flutter, Riverpod, UI, or storage imports', () {
      expect(coreFiles, isNotEmpty);
      final violations = <String>[];

      for (final relPath in coreFiles) {
        final file = File(relPath);
        expect(file.existsSync(), isTrue, reason: 'Expected core file $relPath');

        final lines = file.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          final line = lines[i].trim();
          if (line.startsWith('//') || line.startsWith('///')) continue;
          for (final pattern in forbiddenImportPatterns) {
            if (pattern.hasMatch(line)) {
              violations.add('$relPath:${i + 1}: $line');
            }
          }
        }
      }

      expect(
        violations,
        isEmpty,
        reason:
            'Stateless pure-Dart qrypt_core boundary violated:\n${violations.join('\n')}',
      );
    });
  });

  group('qrypt_core stateless headless execution (QryptCore.initialize)', () {
    setUp(() {
      QryptCore.initialize();
    });

    test(
      'encrypts and decrypts end-to-end with direct key and StaticAesKeyResolver',
      () async {
        final rawKey = generateRandomAesKey(length: 32);
        expect(validateAesKey(rawKey), isNull);

        final savedKey = AESKey(
          id: 'cli-key-1',
          name: 'CLI Key',
          key: rawKey,
          createdAt: DateTime.utc(2026, 12, 15),
        );

        final handler = InputHandler();
        final encryptModel = Qrypt.withTag(
          text: 'Stateless qrypt_core CLI roundtrip!',
          encryption: EncryptionMethod.aesGcm,
          compression: CompressionMethod.gZip,
          obfuscation: ObfuscationMethod.en2v2,
          sign: SignMethod.none,
          useTag: true,
        )
          ..customKey = rawKey
          ..useCustomKey = true;

        final encrypted = await handler.handleProcess(encryptModel);
        expect(encrypted.text.isNotEmpty, isTrue);

        // 1. Direct stateless decrypt (no resolver, no storage)
        final directDecrypt = Qrypt.autoDecrypt(text: encrypted.text)
          ..customKey = rawKey
          ..useCustomKey = true;
        final directResult = await handler.handleDeProcess(
          null,
          directDecrypt,
          true,
        );
        expect(directResult.text, 'Stateless qrypt_core CLI roundtrip!');

        // 2. Trial-decrypt via stateless StaticAesKeyResolver (e.g. CLI keyring)
        final resolverHandler = InputHandler(
          aesKeyResolver: StaticAesKeyResolver(
            [savedKey],
            lastUsedKeyId: savedKey.id,
          ),
        );
        final autoDecrypt = Qrypt.autoDecrypt(text: encrypted.text);
        final resolverResult = await resolverHandler.handleDeProcess(
          null,
          autoDecrypt,
          true,
        );
        expect(resolverResult.text, 'Stateless qrypt_core CLI roundtrip!');
      },
    );

    test(
      'Compression.resolveNativeLibBasePath prioritizes extraSearchPaths',
      () {
        final tempRoot = Directory.systemTemp.createTempSync(
          'qrypt_core_native_paths_',
        );
        try {
          final customDir = Directory(p.join(tempRoot.path, 'custom_libs'))
            ..createSync(recursive: true);
          final execDir = Directory(p.join(tempRoot.path, 'app'))
            ..createSync(recursive: true);
          final execLibDir = Directory(p.join(execDir.path, 'lib'))
            ..createSync(recursive: true);

          const expected = [
            'eslz4-linux64.so',
            'esbrotli-linux64.so',
            'eszstd-linux64.so',
          ];
          for (final lib in expected) {
            File(p.join(customDir.path, lib)).writeAsStringSync('custom');
            File(p.join(execLibDir.path, lib)).writeAsStringSync('exec');
          }

          final resolved = Compression.resolveNativeLibBasePath(
            execDir: execDir.path,
            expectedLibs: expected,
            extraSearchPaths: [customDir.path],
          );
          expect(resolved, customDir.path);
        } finally {
          tempRoot.deleteSync(recursive: true);
        }
      },
    );
  });
}

List<String> _listDartFiles(String dirPath) {
  final dir = Directory(dirPath);
  if (!dir.existsSync()) return const [];
  final files =
      dir
          .listSync(recursive: true)
          .whereType<File>()
          .map((f) => f.path.replaceAll('\\', '/'))
          .where((p) => p.endsWith('.dart'))
          .toList()
        ..sort();
  return files;
}
