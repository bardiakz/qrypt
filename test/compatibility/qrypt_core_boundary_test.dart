import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:qrypt/qrypt_core.dart';

/// Pure-Dart boundary guard & headless execution test for `qrypt_core`.
///
/// Guarantees that every file in the core cryptographic/pipeline/storage/model
/// surface remains 100% free of Flutter SDK, Riverpod, UI, and
/// `flutter_secure_storage` imports so `qrypt_core` can be extracted into a
/// standalone Dart package at any time.
void main() {
  group('qrypt_core pure-Dart import boundary', () {
    final coreFiles = <String>[
      'lib/qrypt_core.dart',
      ..._listDartFiles('lib/models'),
      ..._listDartFiles('lib/resources/obfuscation'),
      ..._listDartFiles('lib/services/aes'),
      ..._listDartFiles('lib/services/rsa'),
      ..._listDartFiles('lib/services/kem'),
      ..._listDartFiles('lib/services/ml_dsa'),
      ..._listDartFiles('lib/services/obfuscation'),
      ..._listDartFiles('lib/services/pipeline'),
      'lib/services/aes_encryption.dart',
      'lib/services/compression.dart',
      'lib/services/compression_io.dart',
      'lib/services/compression_web.dart',
      'lib/services/core_logger.dart',
      'lib/services/crypto.dart',
      'lib/services/encryption_coordinator.dart',
      'lib/services/input_handler.dart',
      'lib/services/memory_wiper.dart',
      'lib/services/obfuscate.dart',
      'lib/services/oqs_bridge.dart',
      'lib/services/oqs_bridge_io.dart',
      'lib/services/oqs_bridge_stub.dart',
      'lib/services/oqs_loader.dart',
      'lib/services/oqs_loader_io.dart',
      'lib/services/oqs_loader_stub.dart',
      'lib/services/storage/key_value_store.dart',
      'lib/services/storage/default_key_value_store_stub.dart',
      'lib/services/tag_manager.dart',
    ];

    final forbiddenImportPatterns = <RegExp>[
      RegExp(r'''import\s+['"]package:flutter/'''),
      RegExp(r'''import\s+['"]package:flutter_riverpod/'''),
      RegExp(r'''import\s+['"]package:flutter_secure_storage/'''),
      RegExp(r'''import\s+['"][^'"]*global_resources\.dart['"]'''),
      RegExp(r'''import\s+['"][^'"]*secure_storage_config\.dart['"]'''),
      RegExp(r'''import\s+['"][^'"]*/pages/'''),
      RegExp(r'''import\s+['"][^'"]*/providers/'''),
    ];

    test('core surface contains zero Flutter, Riverpod, or UI imports', () {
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
            'Pure-Dart qrypt_core boundary violated:\n${violations.join('\n')}',
      );
    });
  });

  group('qrypt_core headless pure-Dart execution (InMemoryKeyValueStore)', () {
    late InMemoryKeyValueStore store;

    setUp(() async {
      store = InMemoryKeyValueStore();
      QryptStorageRegistry.setDefaultStore(store);
      CustomMapStorageService.instance.setStorage(store);
      ObfuscationMapRepository.instance.setStorage(store);
      await ObfuscationService.initialize();
      TagManager.loadAllTags();
      await CustomMapStorageService.instance.loadAll();
    });

    tearDown(() {
      QryptStorageRegistry.setDefaultStore(null);
      CustomMapStorageService.instance.setStorage(null);
      ObfuscationMapRepository.instance.setStorage(null);
    });

    test(
      'encrypts, stores keys, and decrypts end-to-end without Flutter storage',
      () async {
        final aesStorage = AesKeyStorageService(storage: store);
        final generatedKey = aesStorage.createRandomKey(
          name: 'Headless Core Key',
          length: 32,
        );
        expect(validateAesKey(generatedKey.key), isNull);

        await aesStorage.saveKey(generatedKey);
        await aesStorage.setLastUsedKeyId(generatedKey.id);

        final loadedKeys = await aesStorage.getKeys();
        expect(loadedKeys.length, 1);
        expect(loadedKeys.first.id, generatedKey.id);
        expect(store.snapshot().containsKey('aes_keys'), isTrue);

        final handler = InputHandler(aesKeyStorage: aesStorage);
        final encryptModel = Qrypt.withTag(
          text: 'Pure-Dart qrypt_core headless roundtrip!',
          encryption: EncryptionMethod.aesGcm,
          compression: CompressionMethod.gZip,
          obfuscation: ObfuscationMethod.en2,
          sign: SignMethod.none,
          useTag: true,
        )
          ..customKey = generatedKey.key
          ..useCustomKey = true;

        final encrypted = await handler.handleProcess(encryptModel);
        expect(encrypted.text.isNotEmpty, isTrue);

        final decryptModel = Qrypt.autoDecrypt(text: encrypted.text);

        final decrypted = await handler.handleDeProcess(
          null,
          decryptModel,
          true,
        );
        expect(decrypted.text, 'Pure-Dart qrypt_core headless roundtrip!');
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
