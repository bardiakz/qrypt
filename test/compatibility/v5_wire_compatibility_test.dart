import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qrypt/models/Qrypt.dart';
import 'package:qrypt/models/compression_method.dart';
import 'package:qrypt/models/encryption_method.dart';
import 'package:qrypt/models/obfuscation_method.dart';
import 'package:qrypt/models/rsa_key_pair.dart';
import 'package:qrypt/models/sign_method.dart';
import 'package:qrypt/resources/obfuscation/built_in_v2_maps.dart';
import 'package:qrypt/services/input_handler.dart';
import 'package:qrypt/services/obfuscate.dart';
import 'package:qrypt/services/obfuscation/custom_map_storage_service.dart';
import 'package:qrypt/services/tag_manager.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late final Map<String, dynamic> suite;
  late final Map<String, String> keys;
  late final RSAKeyPair rsaRecipient;
  late final RSAKeyPair rsaSender;
  late final Map<String, String> customMap;
  late final List<Map<String, dynamic>> vectors;
  late final InputHandler inputHandler;

  setUpAll(() async {
    FlutterSecureStorage.setMockInitialValues({});
    await Obfuscate.setAllMaps();
    TagManager.loadAllTags();
    await CustomMapStorageService.instance.loadAll();

    inputHandler = InputHandler();

    final file = File('test/compatibility/golden_vectors/v5_9_vectors.json');
    expect(
      file.existsSync(),
      isTrue,
      reason: 'Frozen v5.9.0 golden vectors file must exist',
    );
    suite = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    keys = Map<String, String>.from(suite['keys'] as Map);

    final recipientJson = suite['rsa_recipient'] as Map<String, dynamic>;
    rsaRecipient = RSAKeyPair(
      id: 'frozen-recipient',
      name: 'Frozen Recipient',
      publicKey: recipientJson['public_key'] as String,
      privateKey: recipientJson['private_key'] as String,
      createdAt: DateTime.utc(2026, 12, 13),
    );
    final senderJson = suite['rsa_sender'] as Map<String, dynamic>;
    rsaSender = RSAKeyPair(
      id: 'frozen-sender',
      name: 'Frozen Sender',
      publicKey: senderJson['public_key'] as String,
      privateKey: senderJson['private_key'] as String,
      createdAt: DateTime.utc(2026, 12, 13),
    );
    customMap = Map<String, String>.from(suite['custom_map'] as Map);
    vectors = (suite['vectors'] as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();

    // Register the frozen custom map in storage so tagged custom-map auto-detect resolves it
    await CustomMapStorageService.instance.saveMap(
      name: 'Frozen NATO Custom Map',
      map: customMap,
    );
  });

  group('v5.9.0 Frozen Golden Vectors (Decrypt-Only Compatibility)', () {
    test(
      'every frozen v5.9.0 vector decrypts deterministically with exact pipeline metadata',
      () async {
        expect(vectors.length, greaterThanOrEqualTo(16));

        for (final vec in vectors) {
          final id = vec['id'] as String;
          final ciphertext = vec['ciphertext'] as String;
          final expectedPlaintext = vec['plaintext'] as String;
          final expectedComp = CompressionMethod.values.firstWhere(
            (m) => m.name == vec['compression'],
          );
          final expectedEnc = EncryptionMethod.values.firstWhere(
            (m) => m.name == vec['encryption'],
          );
          final expectedSign = SignMethod.values.firstWhere(
            (m) => m.name == vec['sign'],
          );
          final expectedObf = ObfuscationMethod.values.firstWhere(
            (m) => m.name == vec['obfuscation'],
          );
          final useTag = vec['use_tag'] as bool;
          final keyId = vec['key_id'] as String?;
          final usesRsaRecipient = vec['uses_rsa_recipient'] == true;
          final usesRsaSender = vec['uses_rsa_sender'] == true;
          final usesCustomMap = vec['uses_custom_map'] == true;

          late Qrypt q;
          if (useTag) {
            q = Qrypt.autoDecrypt(text: ciphertext);
          } else {
            q = Qrypt.withTag(
              text: ciphertext,
              compression: expectedComp,
              encryption: expectedEnc,
              obfuscation: expectedObf,
              sign: expectedSign,
              useTag: false,
              customMap: usesCustomMap ? customMap : null,
            );
          }

          if (keyId != null) {
            q.customKey = keys[keyId]!;
            q.useCustomKey = true;
          }
          if (usesRsaRecipient) {
            q.rsaKeyPair = rsaRecipient;
          }
          if (usesRsaSender) {
            if (expectedSign == SignMethod.rsaPss) {
              q.rsaVerifyPublicKey = rsaSender.publicKey;
            }
            if (expectedEnc == EncryptionMethod.rsaSign) {
              q.rsaSenderPublicKey = rsaSender.publicKey;
            }
          }

          final result = await inputHandler.handleDeProcess(null, q, useTag);

          expect(
            result.text,
            equals(expectedPlaintext),
            reason: 'Vector $id failed plaintext recovery',
          );
          expect(
            result.compression,
            equals(expectedComp),
            reason: 'Vector $id compression metadata mismatch',
          );
          expect(
            result.encryption,
            equals(expectedEnc),
            reason: 'Vector $id encryption metadata mismatch',
          );
          expect(
            result.sign,
            equals(expectedSign),
            reason: 'Vector $id sign metadata mismatch',
          );
          expect(
            result.obfuscation,
            equals(expectedObf),
            reason: 'Vector $id obfuscation metadata mismatch',
          );
        }
      },
    );

    test(
      'RSA-PSS signed vector fails closed with wrong verification key',
      () async {
        final vec = vectors.firstWhere(
          (v) => v['id'] == 'v5_9_aes_gcm_rsa_pss_ets_en2v2',
        );
        final q = Qrypt.autoDecrypt(text: vec['ciphertext'] as String)
          ..customKey = keys[vec['key_id'] as String]!
          ..useCustomKey = true
          // Wrong public key (recipient instead of sender)
          ..rsaVerifyPublicKey = rsaRecipient.publicKey;

        await expectLater(
          () => inputHandler.handleDeProcess(null, q, true),
          throwsA(
            isA<Exception>().having(
              (e) => e.toString().toLowerCase(),
              'message',
              contains('signature verification failed'),
            ),
          ),
        );
      },
    );

    test(
      'legacy rsaSign vector fails closed with wrong sender verification key',
      () async {
        final vec = vectors.firstWhere(
          (v) => v['id'] == 'v5_9_legacy_rsa_sign_hybrid_en2v2',
        );
        final q = Qrypt.autoDecrypt(text: vec['ciphertext'] as String)
          ..rsaKeyPair = rsaRecipient
          // Wrong sender public key
          ..rsaSenderPublicKey = rsaRecipient.publicKey;

        await expectLater(
          () => inputHandler.handleDeProcess(null, q, true),
          throwsA(
            isA<Exception>().having(
              (e) => e.toString().toLowerCase(),
              'message',
              contains('signature verification failed'),
            ),
          ),
        );
      },
    );

    test(
      'RSA-OAEP-256 vector fails with wrong private key',
      () async {
        final vec = vectors.firstWhere(
          (v) => v['id'] == 'v5_9_rsa_oaep256_gzip_en2v2',
        );
        final q = Qrypt.autoDecrypt(text: vec['ciphertext'] as String)
          ..rsaKeyPair = rsaSender; // Wrong private key

        await expectLater(
          () => inputHandler.handleDeProcess(null, q, true),
          throwsA(anything),
        );
      },
    );

    test(
      'custom map v1 single JSON and bundle JSON import cleanly without schema drift',
      () async {
        FlutterSecureStorage.setMockInitialValues({});
        await CustomMapStorageService.instance.loadAll();

        final singleJson = suite['custom_map_v1_single_json'] as String;
        final importedSingle = await CustomMapStorageService.instance.importMap(
          singleJson,
        );
        expect(importedSingle.name, equals('Frozen NATO Custom Map'));
        expect(importedSingle.map, equals(customMap));

        // Reset storage and test bundle import
        FlutterSecureStorage.setMockInitialValues({});
        await CustomMapStorageService.instance.loadAll();

        final bundleJson = suite['custom_map_v1_bundle_json'] as String;
        final importedBundle = await CustomMapStorageService.instance
            .importAllMaps(bundleJson);
        expect(importedBundle.length, equals(1));
        expect(importedBundle.first.map, equals(customMap));
      },
    );
  });

  group('Built-in v2 Obfuscation Map Stability Invariants', () {
    String hashCanonicalMap(Map<String, String> map) {
      final sortedKeys = map.keys.toList()..sort();
      final canonical = sortedKeys.map((k) => '$k:${map[k]}').join('|');
      return sha256.convert(utf8.encode(canonical)).toString();
    }

    test('all four v2 built-in maps retain 17 exact hex+colon keys and unique values', () {
      const expectedKeys = {
        '0', '1', '2', '3', '4', '5', '6', '7',
        '8', '9', 'a', 'b', 'c', 'd', 'e', 'f', ':',
      };
      for (final m in [
        ObfuscationMethod.en1v2,
        ObfuscationMethod.en2v2,
        ObfuscationMethod.fa1v2,
        ObfuscationMethod.fa2v2,
      ]) {
        final map = builtInV2MapForMethod(m);
        expect(map.keys.toSet(), equals(expectedKeys), reason: '${m.name} key set drifted');
        expect(map.values.toSet().length, equals(17), reason: '${m.name} duplicate token detected');
        expect(hashCanonicalMap(map), isNotEmpty);
      }
    });
  });
}
