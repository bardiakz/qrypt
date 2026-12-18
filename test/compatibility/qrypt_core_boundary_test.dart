// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:qrypt_core/qrypt_core.dart';

/// Boundary & integration smoke test verifying `qrypt` delegates its pure-Dart
/// stateless core to `package:qrypt_core/qrypt_core.dart` without duplicating
/// extracted core engine files inside `qrypt/lib/`.
void main() {
  group('qrypt_core package extraction boundary', () {
    const extractedDirs = <String>[
      'lib/models',
      'lib/resources/obfuscation',
      'lib/services/pipeline',
    ];

    const extractedFiles = <String>[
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

    test('lib/qrypt_core.dart re-exports package:qrypt_core and core files are not duplicated', () {
      final barrel = File('lib/qrypt_core.dart').readAsStringSync();
      expect(
        barrel,
        contains("export 'package:qrypt_core/qrypt_core.dart';"),
      );

      for (final dir in extractedDirs) {
        expect(
          Directory(dir).existsSync(),
          isFalse,
          reason: 'Core directory $dir should live in qrypt_core, not qrypt',
        );
      }

      for (final file in extractedFiles) {
        expect(
          File(file).existsSync(),
          isFalse,
          reason: 'Core file $file should live in qrypt_core, not qrypt',
        );
      }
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
