import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qrypt/models/aes_key.dart';
import 'package:qrypt/models/compression_method.dart';
import 'package:qrypt/models/encryption_method.dart';
import 'package:qrypt/models/obfuscation_method.dart';
import 'package:qrypt/models/sign_method.dart';
import 'package:qrypt/services/aes/aes_key_storage_service.dart';
import 'package:qrypt/services/encryption_coordinator.dart';
import 'package:qrypt/services/obfuscate.dart';
import 'package:qrypt/services/obfuscation/custom_map_storage_service.dart';
import 'package:qrypt/services/obfuscation/obfuscation_service.dart';
import 'package:qrypt/services/pipeline/pipeline_prompt_delegate.dart';
import 'package:qrypt/services/tag_manager.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    FlutterSecureStorage.setMockInitialValues({});
    await Obfuscate.setAllMaps();
    TagManager.initializeTags();
    await CustomMapStorageService.instance.loadAll();
  });

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    await CustomMapStorageService.instance.loadAll();
  });

  group('EncryptionCoordinator pure orchestration tests', () {
    test(
      'resolveInitialAesKey prefers lastUsedKeyId and falls back to sole saved key',
      () async {
        const storage = AesKeyStorageService();
        final coordinator = EncryptionCoordinator(aesKeyStorage: storage);

        expect(await coordinator.resolveInitialAesKey(), isNull);

        final k1 = AESKey(
          id: 'k1',
          name: 'First',
          key: '0123456789abcdef0123456789abcdef',
          createdAt: DateTime(2026, 1, 1),
        );
        await storage.saveKey(k1);
        expect((await coordinator.resolveInitialAesKey())?.id, equals('k1'));

        final k2 = AESKey(
          id: 'k2',
          name: 'Second',
          key: 'fedcba9876543210fedcba9876543210',
          createdAt: DateTime(2026, 1, 2),
        );
        await storage.saveKey(k2);
        expect(await coordinator.resolveInitialAesKey(), isNull);

        await storage.setLastUsedKeyId('k2');
        expect((await coordinator.resolveInitialAesKey())?.id, equals('k2'));
      },
    );

    test(
      'resolveEncryptAesKey flags deleted saved key and falls back cleanly to typed key or user prompt',
      () async {
        const storage = AesKeyStorageService();
        final coordinator = EncryptionCoordinator(aesKeyStorage: storage);

        final ghostKey = AESKey(
          id: 'deleted-id',
          name: 'Ghost',
          key: '0123456789abcdef0123456789abcdef',
          createdAt: DateTime(2026, 1, 1),
        );

        // Deleted saved key with no typed key -> needs user prompt & flags deletion
        final resPrompt = await coordinator.resolveEncryptAesKey(
          selectedKey: ghostKey,
          typedKey: '',
        );
        expect(resPrompt.selectedKeyWasDeleted, isTrue);
        expect(resPrompt.needsUserPrompt, isTrue);
        expect(resPrompt.hasSavedKeys, isFalse);

        // Deleted saved key with typed key -> uses typed key without prompting
        final resTyped = await coordinator.resolveEncryptAesKey(
          selectedKey: ghostKey,
          typedKey: '0123456789abcdef0123456789abcdef',
        );
        expect(resTyped.selectedKeyWasDeleted, isTrue);
        expect(resTyped.needsUserPrompt, isFalse);
        expect(resTyped.aesKeyToUse, equals('0123456789abcdef0123456789abcdef'));
      },
    );

    test(
      'resolveDecryptAesKey prioritizes saved decrypt key -> typed -> active encrypt -> last used',
      () async {
        const storage = AesKeyStorageService();
        final coordinator = EncryptionCoordinator(aesKeyStorage: storage);

        final savedKey = AESKey(
          id: 'last-used-1',
          name: 'Last Used',
          key: '0123456789abcdef0123456789abcdef',
          createdAt: DateTime(2026, 1, 1),
        );
        await storage.saveKey(savedKey);
        await storage.setLastUsedKeyId(savedKey.id);

        final fromLastUsed = await coordinator.resolveDecryptAesKey(
          selectedDecryptKey: null,
          typedDecryptKey: '',
          activeEncryptKey: null,
        );
        expect(fromLastUsed.aesKeyToUse, equals(savedKey.key));
        expect(fromLastUsed.selectedDecryptKeyWasDeleted, isFalse);

        final deletedDecrypt = AESKey(
          id: 'gone-1',
          name: 'Gone',
          key: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
          createdAt: DateTime(2026, 1, 1),
        );
        final fallback = await coordinator.resolveDecryptAesKey(
          selectedDecryptKey: deletedDecrypt,
          typedDecryptKey: 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
          activeEncryptKey: null,
        );
        expect(fallback.selectedDecryptKeyWasDeleted, isTrue);
        expect(fallback.aesKeyToUse, equals('bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb'));
      },
    );

    test(
      'buildEncryptPayload + executeEncrypt -> buildDecryptPayload + executeDecrypt roundtrips and wipes intermediate buffers',
      () async {
        final coordinator = EncryptionCoordinator();
        const aesKey = '0123456789abcdef0123456789abcdef';

        final encPayload = coordinator.buildEncryptPayload(
          const EncryptPayloadRequest(
            inputText: 'Coordinator Phase 2 roundtrip secret!',
            defaultEncryption: true,
            selectedEncryption: EncryptionMethod.aesCbc, // ignored in default mode
            selectedObfuscation: ObfuscationMethod.rot13, // ignored in default mode
            selectedCompression: CompressionMethod.none, // ignored in default mode
            selectedSign: SignMethod.none,
            useTagManually: false,
            aesKeyToUse: aesKey,
          ),
        );

        expect(encPayload.encryption, equals(EncryptionMethod.aesGcm));
        expect(encPayload.compression, equals(CompressionMethod.gZip));
        expect(
          encPayload.obfuscation,
          equals(ObfuscationService.defaultMethod),
        );
        expect(encPayload.useTag, isTrue);

        final encResult = await coordinator.executeEncrypt(
          encPayload,
          captureKemSharedSecret: false,
        );
        expect(encResult.processed.text, isNotEmpty);
        expect(encResult.processed.compressedText, isEmpty);
        expect(encResult.processed.customKey, equals('noCustomKey'));
        expect(encResult.processed.useCustomKey, isFalse);

        final decPayload = coordinator.buildDecryptPayload(
          DecryptPayloadRequest(
            ciphertext: encResult.processed.text,
            autoDetectTag: true,
            selectedEncryption: EncryptionMethod.none,
            selectedObfuscation: ObfuscationMethod.none,
            selectedCompression: CompressionMethod.none,
            selectedSign: SignMethod.none,
            aesKeyToUse: aesKey,
          ),
        );

        final decResult = await coordinator.executeDecrypt(
          decPayload,
          useTag: true,
          promptDelegate: const HeadlessPipelinePromptDelegate(),
        );

        expect(
          decResult.processed.text,
          equals('Coordinator Phase 2 roundtrip secret!'),
        );
        expect(decResult.processed.customKey, equals('noCustomKey'));
        expect(decResult.processed.useCustomKey, isFalse);
        expect(decResult.summary.text, isEmpty);
        expect(decResult.summary.encryption, equals(EncryptionMethod.aesGcm));
        expect(decResult.summary.compression, equals(CompressionMethod.gZip));
      },
    );

    test(
      'buildEncryptPayload coerces legacy en2 to en2v2 and validates missing keys',
      () {
        final coordinator = EncryptionCoordinator();

        final coerced = coordinator.buildEncryptPayload(
          const EncryptPayloadRequest(
            inputText: 'legacy coercion',
            defaultEncryption: false,
            selectedEncryption: EncryptionMethod.none,
            selectedObfuscation: ObfuscationMethod.en2,
            selectedCompression: CompressionMethod.none,
            selectedSign: SignMethod.none,
            useTagManually: true,
          ),
        );
        expect(coerced.obfuscation, equals(ObfuscationMethod.en2v2));

        expect(
          () => coordinator.buildEncryptPayload(
            const EncryptPayloadRequest(
              inputText: 'missing kem key',
              defaultEncryption: false,
              selectedEncryption: EncryptionMethod.mlKem,
              selectedObfuscation: ObfuscationMethod.en2v2,
              selectedCompression: CompressionMethod.none,
              selectedSign: SignMethod.none,
              useTagManually: true,
            ),
          ),
          throwsA(isA<Exception>()),
        );
      },
    );
  });
}
