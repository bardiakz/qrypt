import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qrypt/models/Qrypt.dart';
import 'package:qrypt/models/compression_method.dart';
import 'package:qrypt/models/custom_obfuscation_profile.dart';
import 'package:qrypt/models/encryption_method.dart';
import 'package:qrypt/models/exceptions.dart';
import 'package:qrypt/models/kem_key_pair.dart';
import 'package:qrypt/models/obfuscation_method.dart';
import 'package:qrypt/models/rsa_key_pair.dart';
import 'package:qrypt/models/sign_method.dart';
import 'package:qrypt/services/input_handler.dart';
import 'package:qrypt/services/obfuscate.dart';
import 'package:qrypt/services/obfuscation/custom_map_storage_service.dart';
import 'package:qrypt/services/pipeline/pipeline_prompt_delegate.dart';
import 'package:qrypt/services/tag_manager.dart';

class _FakePipelinePromptDelegate implements PipelinePromptDelegate {
  bool available = true;
  final Future<CustomObfuscationProfile?> Function(String title, String message)?
      onPromptCustomMap;
  final Future<String?> Function()? onPromptAesKey;
  final Future<String?> Function(String title, String message)?
      onPromptRsaVerifyPublicKey;
  final Future<RsaDecryptKeySelection?> Function(
    String title,
    String message,
    bool publicKeyRequired,
  )? onPromptRsaDecryptKeyPair;

  final List<({String message, bool isError})> statusMessages = [];

  _FakePipelinePromptDelegate({
    this.onPromptCustomMap,
    this.onPromptAesKey,
    this.onPromptRsaVerifyPublicKey,
    this.onPromptRsaDecryptKeyPair,
  });

  @override
  bool get isAvailable => available;

  @override
  Future<CustomObfuscationProfile?> promptCustomMap({
    required String title,
    required String message,
  }) async =>
      onPromptCustomMap != null ? onPromptCustomMap!(title, message) : null;

  @override
  Future<String?> promptAesKey() async =>
      onPromptAesKey != null ? onPromptAesKey!() : null;

  @override
  Future<String?> promptRsaVerifyPublicKey({
    required String title,
    required String message,
  }) async =>
      onPromptRsaVerifyPublicKey != null
          ? onPromptRsaVerifyPublicKey!(title, message)
          : null;

  @override
  Future<String?> promptMlDsaVerifyPublicKey({
    required String title,
    required String message,
  }) async =>
      null;

  @override
  Future<RsaDecryptKeySelection?> promptRsaDecryptKeyPair({
    required String title,
    required String message,
    required bool publicKeyRequired,
  }) async =>
      onPromptRsaDecryptKeyPair != null
          ? onPromptRsaDecryptKeyPair!(title, message, publicKeyRequired)
          : null;

  @override
  Future<QryptKEMKeyPair?> promptKemDecryptKeyPair({
    required String title,
    required String message,
  }) async =>
      null;

  @override
  void showStatusMessage(String message, {bool isError = false}) {
    statusMessages.add((message: message, isError: isError));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late final RSAKeyPair recipientRsa;
  late final RSAKeyPair senderRsa;

  setUpAll(() async {
    FlutterSecureStorage.setMockInitialValues({});
    await Obfuscate.setAllMaps();
    TagManager.initializeTags();
    await CustomMapStorageService.instance.loadAll();

    final vectorsJson = jsonDecode(
      File('test/compatibility/golden_vectors/v5_9_vectors.json')
          .readAsStringSync(),
    ) as Map<String, dynamic>;
    final recipientMap = vectorsJson['rsa_recipient'] as Map<String, dynamic>;
    final senderMap = vectorsJson['rsa_sender'] as Map<String, dynamic>;

    recipientRsa = RSAKeyPair(
      id: 'delegate-recipient',
      name: 'Delegate Recipient',
      publicKey: recipientMap['public_key'] as String,
      privateKey: recipientMap['private_key'] as String,
      createdAt: DateTime(2026, 1, 1),
    );
    senderRsa = RSAKeyPair(
      id: 'delegate-sender',
      name: 'Delegate Sender',
      publicKey: senderMap['public_key'] as String,
      privateKey: senderMap['private_key'] as String,
      createdAt: DateTime(2026, 1, 1),
    );
  });

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    await CustomMapStorageService.instance.loadAll();
  });

  group('InputHandler PipelinePromptDelegate (Zero-BuildContext) Tests', () {
    test(
      'custom map fallback + AES key prompt work completely headlessly via delegate',
      () async {
        const customMap = <String, String>{
          '0': 'ba',
          '1': 'bb',
          '2': 'bc',
          '3': 'bd',
          '4': 'be',
          '5': 'bf',
          '6': 'bg',
          '7': 'bh',
          '8': 'bi',
          '9': 'bj',
          'a': 'bk',
          'b': 'bl',
          'c': 'bm',
          'd': 'bn',
          'e': 'bo',
          'f': 'bp',
          ':': 'bq',
        };
        const aesKey = '0123456789abcdef0123456789abcdef';

        // Encrypt using an unindexed custom map and AES-CBC
        final ihEncrypt = InputHandler();
        final input = Qrypt.withTag(
          text: 'Headless delegate custom map + AES-CBC',
          compression: CompressionMethod.gZip,
          encryption: EncryptionMethod.aesCbc,
          obfuscation: ObfuscationMethod.custom,
          useTag: true,
          sign: SignMethod.none,
          customMap: customMap,
        )
          ..customKey = aesKey
          ..useCustomKey = true;
        final encrypted = await ihEncrypt.handleProcess(input);

        var customMapPromptCount = 0;
        var aesPromptCount = 0;
        final delegate = _FakePipelinePromptDelegate(
          onPromptCustomMap: (title, message) async {
            customMapPromptCount++;
            return CustomObfuscationProfile(
              id: 'fake-profile-1',
              name: 'Unindexed Map',
              map: customMap,
              createdAt: DateTime(2026, 1, 1),
            );
          },
          onPromptAesKey: () async {
            aesPromptCount++;
            return aesKey;
          },
        );

        final ihDecrypt = InputHandler(promptDelegate: delegate);
        final decrypted = await ihDecrypt.handleDeProcessWithDelegate(
          Qrypt.autoDecrypt(text: encrypted.text),
          true,
        );

        expect(decrypted.text, equals('Headless delegate custom map + AES-CBC'));
        expect(customMapPromptCount, equals(1));
        expect(aesPromptCount, equals(1));
      },
    );

    test(
      'RSA-PSS verification delegates key prompt and emits success/error status messages without BuildContext',
      () async {
        const aesKey = '0123456789abcdef0123456789abcdef';
        final ihEncrypt = InputHandler();
        final signed = await ihEncrypt.handleProcess(
          Qrypt.withTag(
            text: 'Headless RSA-PSS signed payload',
            compression: CompressionMethod.gZip,
            encryption: EncryptionMethod.aesGcm,
            obfuscation: ObfuscationMethod.en2v2,
            useTag: true,
            sign: SignMethod.rsaPss,
          )
            ..customKey = aesKey
            ..useCustomKey = true
            ..rsaSignKeyPair = senderRsa,
        );

        final okDelegate = _FakePipelinePromptDelegate(
          onPromptRsaVerifyPublicKey: (_, _) async => senderRsa.publicKey,
          onPromptAesKey: () async => aesKey,
        );
        final decrypted = await InputHandler().handleDeProcessWithDelegate(
          Qrypt.autoDecrypt(text: signed.text),
          true,
          promptDelegate: okDelegate,
        );

        expect(decrypted.text, equals('Headless RSA-PSS signed payload'));
        expect(
          okDelegate.statusMessages,
          contains((
            message: 'RSA signature verification successful ✓',
            isError: false,
          )),
        );

        // Wrong verification key emits error status and fails closed
        final badDelegate = _FakePipelinePromptDelegate(
          onPromptRsaVerifyPublicKey: (_, _) async => recipientRsa.publicKey,
          onPromptAesKey: () async => aesKey,
        );
        await expectLater(
          InputHandler().handleDeProcessWithDelegate(
            Qrypt.autoDecrypt(text: signed.text),
            true,
            promptDelegate: badDelegate,
          ),
          throwsA(
            isA<Exception>().having(
              (e) => e.toString().toLowerCase(),
              'message',
              contains('signature verification failed'),
            ),
          ),
        );
        expect(badDelegate.statusMessages.any((m) => m.isError), isTrue);
      },
    );

    test(
      'legacy rsaSign decryption delegates key-pair + sender public key selection and emits status',
      () async {
        final ihEncrypt = InputHandler();
        final encrypted = await ihEncrypt.handleProcess(
          Qrypt.withRSA(
            text: 'Headless legacy rsaSign payload',
            compression: CompressionMethod.gZip,
            encryption: EncryptionMethod.rsaSign,
            obfuscation: ObfuscationMethod.en2v2,
            useTag: true,
            sign: SignMethod.none,
            rsaKeyPair: senderRsa,
            rsaReceiverPublicKey: recipientRsa.publicKey,
          ),
        );

        bool? sawPublicKeyRequired;
        final delegate = _FakePipelinePromptDelegate(
          onPromptRsaDecryptKeyPair: (_, _, publicKeyRequired) async {
            sawPublicKeyRequired = publicKeyRequired;
            return RsaDecryptKeySelection(
              keyPair: recipientRsa,
              senderPublicKey: senderRsa.publicKey,
            );
          },
        );

        final decrypted = await InputHandler().handleDeProcessWithDelegate(
          Qrypt.autoDecrypt(text: encrypted.text),
          true,
          promptDelegate: delegate,
        );

        expect(sawPublicKeyRequired, isTrue);
        expect(decrypted.text, equals('Headless legacy rsaSign payload'));
        expect(
          delegate.statusMessages,
          contains((
            message: 'Signature verification successful ✓',
            isError: false,
          )),
        );
      },
    );

    test(
      'mid-flight delegate becoming unavailable aborts with UI context no longer mounted',
      () async {
        const aesKey = '0123456789abcdef0123456789abcdef';
        final signed = await InputHandler().handleProcess(
          Qrypt.withTag(
            text: 'Unmounted mid-flight test',
            compression: CompressionMethod.none,
            encryption: EncryptionMethod.aesGcm,
            obfuscation: ObfuscationMethod.en2v2,
            useTag: true,
            sign: SignMethod.rsaPss,
          )
            ..customKey = aesKey
            ..useCustomKey = true
            ..rsaSignKeyPair = senderRsa,
        );

        late final _FakePipelinePromptDelegate delegate;
        delegate = _FakePipelinePromptDelegate(
          onPromptRsaVerifyPublicKey: (_, _) async {
            // Simulate host widget unmounting while dialog was open
            delegate.available = false;
            return senderRsa.publicKey;
          },
        );

        await expectLater(
          InputHandler().handleDeProcessWithDelegate(
            Qrypt.autoDecrypt(text: signed.text),
            true,
            promptDelegate: delegate,
          ),
          throwsA(
            isA<Exception>().having(
              (e) => e.toString(),
              'message',
              contains('UI context no longer mounted'),
            ),
          ),
        );
      },
    );

    test(
      'HeadlessPipelinePromptDelegate succeeds when keys are pre-supplied and fails closed when missing',
      () async {
        const aesKey = '0123456789abcdef0123456789abcdef';
        final ih = InputHandler(
          promptDelegate: const HeadlessPipelinePromptDelegate(),
        );

        final encrypted = await ih.handleProcess(
          Qrypt.withTag(
            text: 'Explicit headless delegate test',
            compression: CompressionMethod.gZip,
            encryption: EncryptionMethod.aesGcm,
            obfuscation: ObfuscationMethod.en2v2,
            useTag: true,
            sign: SignMethod.none,
          )
            ..customKey = aesKey
            ..useCustomKey = true,
        );

        // Pre-supplied key succeeds without triggering UI-unmounted errors
        final decrypted = await ih.handleDeProcessWithDelegate(
          Qrypt.autoDecrypt(text: encrypted.text)
            ..customKey = aesKey
            ..useCustomKey = true,
          true,
        );
        expect(decrypted.text, equals('Explicit headless delegate test'));

        // Missing key fails closed with MissingKeyException
        await expectLater(
          ih.handleDeProcessWithDelegate(
            Qrypt.autoDecrypt(text: encrypted.text),
            true,
          ),
          throwsA(isA<MissingKeyException>()),
        );
      },
    );
  });
}
