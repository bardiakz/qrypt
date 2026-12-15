import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qrypt/models/Qrypt.dart';
import 'package:qrypt/models/aes_key.dart';
import 'package:qrypt/models/compression_method.dart';
import 'package:qrypt/models/encryption_method.dart';
import 'package:qrypt/models/kem_key_pair.dart';
import 'package:qrypt/models/ml_dsa_key_pair.dart';
import 'package:qrypt/models/obfuscation_method.dart';
import 'package:qrypt/models/rsa_key_pair.dart';
import 'package:qrypt/models/sign_method.dart';
import 'package:qrypt/providers/aes_providers.dart';
import 'package:qrypt/providers/encryption_providers.dart';
import 'package:qrypt/providers/kem_providers.dart';
import 'package:qrypt/providers/ml_dsa_providers.dart';
import 'package:qrypt/providers/resource_providers.dart';
import 'package:qrypt/providers/rsa_providers.dart';
import 'package:qrypt/services/obfuscation/custom_map_storage_service.dart';
import 'package:qrypt/services/obfuscation/v2_map_generator.dart';
import 'package:qrypt/services/oqs_bridge.dart';
import 'package:qrypt/services/secure_storage_config.dart';
import 'package:qrypt/services/settings/app_data_reset_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    await CustomMapStorageService.instance.loadAll();
  });

  group('AppDataResetService', () {
    test(
      'wipes Qrypt buffers, zeros ML-KEM/ML-DSA secret bytes, resets all key providers, increments wipe nonce, and clears storage',
      () async {
        // Seed secure storage with a custom map and an arbitrary secret key.
        final savedProfile = await CustomMapStorageService.instance.saveMap(
          name: 'Temp Wipe Map',
          map: V2MapGenerator.generate('latin'),
        );
        await qryptSecureStorage.write(key: 'test_secret_entry', value: 'abc');

        final container = ProviderContainer();
        addTearDown(container.dispose);

        // Populate sensitive Qrypt instances.
        final inputCompressedBuf = Uint8List.fromList([1, 2, 3, 4]);
        final inputSharedBuf = Uint8List.fromList([9, 8, 7, 6]);
        final encryptSharedBuf = Uint8List.fromList([5, 5, 5]);

        final inputQ = Qrypt(
          text: 'top secret input',
          encryption: EncryptionMethod.aesGcm,
          obfuscation: ObfuscationMethod.en2v2,
          compression: CompressionMethod.gZip,
          sign: SignMethod.none,
        )
          ..compressedText = inputCompressedBuf
          ..customKey = '1234567890123456'
          ..kemSharedSecret = inputSharedBuf;
        final encryptQ = Qrypt(
          text: 'ciphertext output',
          encryption: EncryptionMethod.aesGcm,
          obfuscation: ObfuscationMethod.en2v2,
          compression: CompressionMethod.gZip,
          sign: SignMethod.none,
        )..kemSharedSecret = encryptSharedBuf;
        final decryptQ = Qrypt(
          text: 'decrypted plaintext',
          encryption: EncryptionMethod.aesGcm,
          obfuscation: ObfuscationMethod.en2v2,
          compression: CompressionMethod.gZip,
          sign: SignMethod.none,
        );

        container.read(inputQryptProvider.notifier).state = inputQ;
        container.read(processedEncryptProvider.notifier).state = encryptQ;
        container.read(processedDecryptProvider.notifier).state = decryptQ;
        container.read(inputTextProvider.notifier).state = 'draft text';
        container.read(customEncryptAesKeyProvider.notifier).state =
            '1234567890123456';
        container.read(customDecryptAesKeyProvider.notifier).state =
            '1234567890123456';
        container.read(useCustomEncryptAesKeyProvider.notifier).state = true;
        container.read(useCustomDecryptAesKeyProvider.notifier).state = true;
        container.read(currentTextControllerProvider).text = 'live controller';
        container.read(selectedCustomMapProvider.notifier).state = savedProfile;

        final aesKey = AESKey(
          id: 'aes-1',
          name: 'Work AES',
          key: '1234567890123456',
          createdAt: DateTime(2025),
        );
        container.read(selectedAESEncryptKeyProvider.notifier).state = aesKey;
        container.read(selectedAESDecryptKeyProvider.notifier).state = aesKey;

        final rsaPair = RSAKeyPair(
          id: 'rsa-1',
          name: 'RSA Pair',
          publicKey: 'PUB',
          privateKey: 'PRIV',
          createdAt: DateTime(2025),
        );
        container.read(selectedRSAEncryptKeyPairProvider.notifier).state =
            rsaPair;
        container.read(selectedRSADecryptKeyPairProvider.notifier).state =
            rsaPair;
        container.read(selectedRSASignKeyPairProvider.notifier).state = rsaPair;
        container.read(rsaReceiverPublicKeyProvider.notifier).state = 'RCV';
        container.read(rsaDecryptPublicKeyProvider.notifier).state = 'DEC';
        container.read(rsaVerifyPublicKeyProvider.notifier).state = 'VER';

        final kemSecretEnc = Uint8List.fromList([11, 22, 33, 44]);
        final kemSecretDec = Uint8List.fromList([55, 66, 77, 88]);
        final dsaSecretSign = Uint8List.fromList([99, 100, 101, 102]);
        final dsaSecretVerify = Uint8List.fromList([103, 104, 105, 106]);

        container.read(selectedKemEncryptKeyPairProvider.notifier).state =
            QryptKEMKeyPair.create(
          name: 'KEM Enc',
          kemKeyPair: KEMKeyPair(
            publicKey: Uint8List.fromList([1, 2]),
            secretKey: kemSecretEnc,
          ),
        );
        container.read(selectedKemDecryptKeyPairProvider.notifier).state =
            QryptKEMKeyPair.create(
          name: 'KEM Dec',
          kemKeyPair: KEMKeyPair(
            publicKey: Uint8List.fromList([3, 4]),
            secretKey: kemSecretDec,
          ),
        );
        container.read(receiverKemPublicKeyProvider.notifier).state = 'KEM-RCV';
        container.read(decryptKemPublicKeyProvider.notifier).state = 'KEM-DEC';

        container.read(selectedMlDsaSignKeyPairProvider.notifier).state =
            QryptMLDSAKeyPair.create(
          name: 'DSA Sign',
          signatureKeyPair: SignatureKeyPair(
            publicKey: Uint8List.fromList([5, 6]),
            secretKey: dsaSecretSign,
          ),
          algorithm: 'ML-DSA-65',
        );
        container.read(selectedMlDsaVerifyKeyPairProvider.notifier).state =
            QryptMLDSAKeyPair.create(
          name: 'DSA Verify',
          signatureKeyPair: SignatureKeyPair(
            publicKey: Uint8List.fromList([7, 8]),
            secretKey: dsaSecretVerify,
          ),
          algorithm: 'ML-DSA-65',
        );
        container.read(verifyMlDsaPublicKeyProvider.notifier).state = 'DSA-VER';
        container.read(signMlDsaPublicKeyProvider.notifier).state = 'DSA-SGN';
        container.read(publicKeyProvider.notifier).state = 'LEGACY-PUB';

        final nonceBefore = container.read(memoryWipeNonceProvider);

        final completed = await AppDataResetService.instance.clearAllData(
          container,
        );

        expect(completed, isTrue);

        // Previous Qrypt buffers wiped in place and detached
        expect(inputQ.text, isEmpty);
        expect(inputQ.customKey, equals('noCustomKey'));
        expect(inputCompressedBuf, everyElement(0));
        expect(inputSharedBuf, everyElement(0));
        expect(inputQ.kemSharedSecret, isNull);
        expect(encryptQ.text, isEmpty);
        expect(encryptSharedBuf, everyElement(0));
        expect(encryptQ.kemSharedSecret, isNull);
        expect(decryptQ.text, isEmpty);

        // Fresh empty Qrypt state installed
        expect(container.read(inputQryptProvider).text, isEmpty);
        expect(container.read(processedEncryptProvider).text, isEmpty);
        expect(container.read(processedDecryptProvider).text, isEmpty);

        // Owned PQ secret key buffers zeroed in place
        expect(kemSecretEnc, everyElement(0));
        expect(kemSecretDec, everyElement(0));
        expect(dsaSecretSign, everyElement(0));
        expect(dsaSecretVerify, everyElement(0));

        // All text/key providers cleared
        expect(container.read(inputTextProvider), isEmpty);
        expect(container.read(customEncryptAesKeyProvider), isEmpty);
        expect(container.read(customDecryptAesKeyProvider), isEmpty);
        expect(container.read(useCustomEncryptAesKeyProvider), isFalse);
        expect(container.read(useCustomDecryptAesKeyProvider), isFalse);
        expect(container.read(currentTextControllerProvider).text, isEmpty);
        expect(container.read(selectedAESEncryptKeyProvider), isNull);
        expect(container.read(selectedAESDecryptKeyProvider), isNull);
        expect(container.read(selectedCustomMapProvider), isNull);
        expect(container.read(selectedRSAEncryptKeyPairProvider), isNull);
        expect(container.read(selectedRSADecryptKeyPairProvider), isNull);
        expect(container.read(selectedRSASignKeyPairProvider), isNull);
        expect(container.read(rsaReceiverPublicKeyProvider), isEmpty);
        expect(container.read(rsaDecryptPublicKeyProvider), isEmpty);
        expect(container.read(rsaVerifyPublicKeyProvider), isEmpty);
        expect(container.read(selectedKemEncryptKeyPairProvider), isNull);
        expect(container.read(selectedKemDecryptKeyPairProvider), isNull);
        expect(container.read(receiverKemPublicKeyProvider), isEmpty);
        expect(container.read(decryptKemPublicKeyProvider), isEmpty);
        expect(container.read(selectedMlDsaSignKeyPairProvider), isNull);
        expect(container.read(selectedMlDsaVerifyKeyPairProvider), isNull);
        expect(container.read(verifyMlDsaPublicKeyProvider), isEmpty);
        expect(container.read(signMlDsaPublicKeyProvider), isEmpty);
        expect(container.read(publicKeyProvider), isEmpty);

        // Wipe nonce incremented and secure storage + custom maps cleared
        expect(container.read(memoryWipeNonceProvider), equals(nonceBefore + 1));
        expect(await qryptSecureStorage.read(key: 'test_secret_entry'), isNull);
        expect(CustomMapStorageService.instance.profiles, isEmpty);
      },
    );

    test(
      'returns false and skips post-delete invalidation when caller unmounted',
      () async {
        await qryptSecureStorage.write(key: 'unmounted_entry', value: 'xyz');
        final container = ProviderContainer();
        addTearDown(container.dispose);

        final completed = await AppDataResetService.instance.clearAllData(
          container,
          isMounted: () => false,
        );

        expect(completed, isFalse);
        // Storage deletion still completes before the mounted check.
        expect(await qryptSecureStorage.read(key: 'unmounted_entry'), isNull);
      },
    );
  });
}
