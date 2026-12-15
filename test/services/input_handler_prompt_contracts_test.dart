import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qrypt/models/Qrypt.dart';
import 'package:qrypt/models/aes_key.dart';
import 'package:qrypt/models/compression_method.dart';
import 'package:qrypt/models/custom_obfuscation_profile.dart';
import 'package:qrypt/models/encryption_method.dart';
import 'package:qrypt/models/obfuscation_method.dart';
import 'package:qrypt/models/rsa_key_pair.dart';
import 'package:qrypt/models/sign_method.dart';
import 'package:qrypt/providers/rsa_providers.dart';
import 'package:qrypt/services/aes/aes_key_storage_service.dart';
import 'package:qrypt/pages/widgets/flutter_input_handler.dart';
import 'package:qrypt/services/obfuscate.dart';
import 'package:qrypt/services/obfuscation/custom_map_storage_service.dart';
import 'package:qrypt/services/obfuscation/obfuscation_service.dart';
import 'package:qrypt/services/tag_manager.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late final RSAKeyPair rsaRecipient;
  late final RSAKeyPair rsaSender;

  const aesKeyA = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'; // 32 bytes
  const aesKeyB = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb'; // 32 bytes
  const wrongAesKey = 'cccccccccccccccccccccccccccccccc'; // 32 bytes

  const customMapMatching = <String, String>{
    '0': 'ant',
    '1': 'bat',
    '2': 'cat',
    '3': 'dog',
    '4': 'elk',
    '5': 'fox',
    '6': 'gnu',
    '7': 'hen',
    '8': 'ibis',
    '9': 'jay',
    'a': 'koi',
    'b': 'lynx',
    'c': 'moth',
    'd': 'newt',
    'e': 'owl',
    'f': 'pug',
    ':': 'yak',
  };

  const customMapOther = <String, String>{
    '0': 'red',
    '1': 'blue',
    '2': 'cyan',
    '3': 'gold',
    '4': 'gray',
    '5': 'jade',
    '6': 'lime',
    '7': 'mint',
    '8': 'navy',
    '9': 'onyx',
    'a': 'pink',
    'b': 'plum',
    'c': 'ruby',
    'd': 'sage',
    'e': 'teal',
    'f': 'wine',
    ':': 'zinc',
  };

  setUpAll(() async {
    FlutterSecureStorage.setMockInitialValues({});
    await Obfuscate.setAllMaps();
    TagManager.loadAllTags();
    await CustomMapStorageService.instance.loadAll();

    final vectorsJson = jsonDecode(
      File('test/compatibility/golden_vectors/v5_9_vectors.json')
          .readAsStringSync(),
    ) as Map<String, dynamic>;
    final recipientMap = vectorsJson['rsa_recipient'] as Map<String, dynamic>;
    final senderMap = vectorsJson['rsa_sender'] as Map<String, dynamic>;

    rsaRecipient = RSAKeyPair(
      id: 'prompt-contract-recipient',
      name: 'Prompt Contract Recipient',
      publicKey: recipientMap['public_key'] as String,
      privateKey: recipientMap['private_key'] as String,
      createdAt: DateTime(2026, 1, 1),
    );
    rsaSender = RSAKeyPair(
      id: 'prompt-contract-sender',
      name: 'Prompt Contract Sender',
      publicKey: senderMap['public_key'] as String,
      privateKey: senderMap['private_key'] as String,
      createdAt: DateTime(2026, 1, 1),
    );
  });

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    await CustomMapStorageService.instance.loadAll();
  });

  Future<BuildContext> pumpHost(
    WidgetTester tester, {
    List<RSAKeyPair> savedRsaKeys = const [],
  }) async {
    tester.view.physicalSize = const Size(900, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    late BuildContext captured;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          rsaKeyPairsProvider.overrideWith((ref) => Future.value(savedRsaKeys)),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) {
                captured = ctx;
                return const Text('Host');
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return captured;
  }

  group('InputHandler AES Trial-Decryption & Fallback Prompt Contracts', () {
    test(
      'AES-GCM falls through wrong pre-supplied key to trial-decrypt saved vault keys even when lastUsedKeyId differs',
      () async {
        const storage = AesKeyStorageService();
        await storage.saveKey(
          AESKey(
            id: 'key-a',
            name: 'Key A',
            key: aesKeyA,
            createdAt: DateTime(2026, 1, 1),
          ),
        );
        await storage.saveKey(
          AESKey(
            id: 'key-b',
            name: 'Key B',
            key: aesKeyB,
            createdAt: DateTime(2026, 1, 2),
          ),
        );
        // Point lastUsedKeyId to Key A while encrypting with Key B
        await storage.setLastUsedKeyId('key-a');

        final ih = FlutterInputHandler();
        final encQ = Qrypt.withTag(
          text: 'Vault trial decrypt fallback payload',
          encryption: EncryptionMethod.aesGcm,
          obfuscation: ObfuscationMethod.en2v2,
          compression: CompressionMethod.gZip,
          sign: SignMethod.none,
          useTag: true,
        )
          ..customKey = aesKeyB
          ..useCustomKey = true;
        final ciphertext = (await ih.handleProcess(encQ)).text;

        final decQ = Qrypt.autoDecrypt(text: ciphertext)
          ..customKey = wrongAesKey
          ..useCustomKey = true;

        final recovered = await ih.handleDeProcess(null, decQ, true);
        expect(recovered.text, equals('Vault trial decrypt fallback payload'));
        expect(recovered.customKey, equals(aesKeyB));
        expect(recovered.useCustomKey, isTrue);
      },
    );

    test(
      'AES-CBC and AES-CTR with wrong pre-supplied key fail closed headlessly without trial-decrypting vault',
      () async {
        const storage = AesKeyStorageService();
        await storage.saveKey(
          AESKey(
            id: 'key-b',
            name: 'Key B',
            key: aesKeyB,
            createdAt: DateTime(2026, 1, 2),
          ),
        );
        await storage.setLastUsedKeyId('key-b');

        final ih = FlutterInputHandler();
        for (final method in [EncryptionMethod.aesCbc, EncryptionMethod.aesCtr]) {
          final encQ = Qrypt.withTag(
            text: 'CBC/CTR fail-closed payload',
            encryption: method,
            obfuscation: ObfuscationMethod.none,
            compression: CompressionMethod.gZip,
            sign: SignMethod.none,
            useTag: true,
          )
            ..customKey = aesKeyB
            ..useCustomKey = true;
          final ciphertext = (await ih.handleProcess(encQ)).text;

          final decQ = Qrypt.autoDecrypt(text: ciphertext)
            ..customKey = wrongAesKey
            ..useCustomKey = true;

          await expectLater(
            () => ih.handleDeProcess(null, decQ, true),
            throwsA(isA<Exception>()),
            reason: '${method.name} must not silently recover without valid key',
          );
        }
      },
    );

    testWidgets(
      'AES-GCM dialog rejects wrong entered key and updates lastUsedKeyId when valid saved key is chosen',
      (tester) async {
        const storage = AesKeyStorageService();
        await storage.saveKey(
          AESKey(
            id: 'key-a',
            name: 'Key A',
            key: aesKeyA,
            createdAt: DateTime(2026, 1, 1),
          ),
        );
        await storage.setLastUsedKeyId('key-a');

        final ih = FlutterInputHandler();
        final encQ = Qrypt.withTag(
          text: 'Dialog key verification message',
          encryption: EncryptionMethod.aesGcm,
          obfuscation: ObfuscationMethod.none,
          compression: CompressionMethod.none,
          sign: SignMethod.none,
          useTag: true,
        )
          ..customKey = aesKeyB
          ..useCustomKey = true;
        final ciphertext = (await ih.handleProcess(encQ)).text;

        final ctx = await pumpHost(tester);

        // 1. Entering wrong key in dialog throws authentication mismatch error
        Object? err;
        final failFuture = ih
            .handleDeProcess(ctx, Qrypt.autoDecrypt(text: ciphertext), true)
            .catchError((e) {
              err = e;
              return Qrypt.autoDecrypt(text: '');
            });
        await tester.pumpAndSettle();

        expect(find.text('AES Key Required'), findsOneWidget);
        await tester.enterText(find.byType(TextField), wrongAesKey);
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Decrypt'));
        await tester.pumpAndSettle();
        await failFuture;

        expect(err, isA<Exception>());
        expect(
          err.toString(),
          contains('Decryption failed: invalid key or authentication mismatch'),
        );

        // 2. Save Key B, then decrypt via dialog entering Key B -> updates lastUsedKeyId
        await storage.saveKey(
          AESKey(
            id: 'key-b',
            name: 'Key B',
            key: aesKeyB,
            createdAt: DateTime(2026, 1, 2),
          ),
        );
        // Encrypt with AES-CBC (so trial-decrypt doesn't bypass dialog) and wrong pre-supplied key
        final cbcEnc = Qrypt.withTag(
          text: 'CBC last-used sync check',
          encryption: EncryptionMethod.aesCbc,
          obfuscation: ObfuscationMethod.none,
          compression: CompressionMethod.none,
          sign: SignMethod.none,
          useTag: true,
        )
          ..customKey = aesKeyB
          ..useCustomKey = true;
        final cbcCipher = (await ih.handleProcess(cbcEnc)).text;

        final decFuture = ih.handleDeProcess(
          ctx,
          Qrypt.autoDecrypt(text: cbcCipher),
          true,
        );
        await tester.pumpAndSettle();
        expect(find.text('AES Key Required'), findsOneWidget);
        await tester.enterText(find.byType(TextField), aesKeyB);
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Decrypt'));
        await tester.pumpAndSettle();

        final result = await decFuture;
        expect(result.text, equals('CBC last-used sync check'));
        expect(await storage.getLastUsedKeyId(), equals('key-b'));
      },
    );
  });

  group('InputHandler Custom Map Picker Fallback Contracts', () {
    testWidgets(
      'unknown custom tag prompts Custom Map Required dialog: cancel fails, wrong map fails, importing matching map succeeds',
      (tester) async {
        final ih = FlutterInputHandler();

        // Encrypt with customMapMatching while it is NOT registered in storage
        final encQ = Qrypt.withTag(
          text: 'Secret behind unregistered custom map',
          encryption: EncryptionMethod.aesGcm,
          obfuscation: ObfuscationMethod.custom,
          compression: CompressionMethod.gZip,
          sign: SignMethod.none,
          useTag: true,
          customMap: customMapMatching,
        )
          ..customKey = aesKeyA
          ..useCustomKey = true;
        final ciphertext = (await ih.handleProcess(encQ)).text;

        // Save an UNRELATED custom map so the picker lists a wrong choice
        await CustomMapStorageService.instance.saveMap(
          name: 'Wrong Colors Map',
          map: customMapOther,
        );

        final ctx = await pumpHost(tester);

        // Case 1: Cancel dialog -> FormatException('Invalid tag format')
        Object? cancelErr;
        final cancelFuture = ih
            .handleDeProcess(
              ctx,
              Qrypt.autoDecrypt(text: ciphertext)
                ..customKey = aesKeyA
                ..useCustomKey = true,
              true,
            )
            .catchError((e) {
              cancelErr = e;
              return Qrypt.autoDecrypt(text: '');
            });
        await tester.pumpAndSettle();
        expect(find.text('Custom Map Required'), findsOneWidget);
        await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
        await tester.pumpAndSettle();
        await cancelFuture;
        expect(cancelErr, isA<FormatException>());
        expect(cancelErr.toString(), contains('Invalid tag format'));

        // Case 2: Select non-matching map -> FormatException('The selected custom map does not match this message.')
        Object? mismatchErr;
        final mismatchFuture = ih
            .handleDeProcess(
              ctx,
              Qrypt.autoDecrypt(text: ciphertext)
                ..customKey = aesKeyA
                ..useCustomKey = true,
              true,
            )
            .catchError((e) {
              mismatchErr = e;
              return Qrypt.autoDecrypt(text: '');
            });
        await tester.pumpAndSettle();
        await tester.tap(find.text('Wrong Colors Map'));
        await tester.pumpAndSettle();
        await mismatchFuture;
        expect(mismatchErr, isA<FormatException>());
        expect(
          mismatchErr.toString(),
          contains('The selected custom map does not match this message.'),
        );

        // Case 3: Import matching map via picker -> succeeds
        final matchingJson = CustomMapStorageService.instance.exportMap(
          CustomObfuscationProfile(
            name: 'Imported Animal Map',
            map: customMapMatching,
          ),
        );
        final okFuture = ih.handleDeProcess(
          ctx,
          Qrypt.autoDecrypt(text: ciphertext)
            ..customKey = aesKeyA
            ..useCustomKey = true,
          true,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Import New Map'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), matchingJson);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Import & Use'));
        await tester.pumpAndSettle();

        final recovered = await okFuture;
        expect(recovered.text, equals('Secret behind unregistered custom map'));
        expect(recovered.obfuscation, equals(ObfuscationMethod.custom));
      },
    );
  });

  group('InputHandler RSA-PSS & RSA Key Prompt Contracts', () {
    testWidgets(
      'RSA-PSS auto-decrypt prompts sender verification key dialog and fails closed on headless or cancel',
      (tester) async {
        final ih = FlutterInputHandler();
        final encQ = Qrypt.withTag(
          text: 'Signed RSA-PSS prompt contract payload',
          encryption: EncryptionMethod.aesGcm,
          obfuscation: ObfuscationMethod.en2v2,
          compression: CompressionMethod.gZip,
          sign: SignMethod.rsaPss,
          useTag: true,
        )
          ..customKey = aesKeyA
          ..useCustomKey = true
          ..rsaSignKeyPair = rsaSender;
        final ciphertext = (await ih.handleProcess(encQ)).text;

        // Headless without verification key fails closed
        await expectLater(
          () => ih.handleDeProcess(
            null,
            Qrypt.autoDecrypt(text: ciphertext)
              ..customKey = aesKeyA
              ..useCustomKey = true,
            true,
          ),
          throwsA(
            isA<Exception>().having(
              (e) => e.toString(),
              'message',
              contains('No context to select RSA verification key'),
            ),
          ),
        );

        final ctx = await pumpHost(tester);

        // Cancel dialog fails closed
        Object? cancelErr;
        final cancelFuture = ih
            .handleDeProcess(
              ctx,
              Qrypt.autoDecrypt(text: ciphertext)
                ..customKey = aesKeyA
                ..useCustomKey = true,
              true,
            )
            .catchError((e) {
              cancelErr = e;
              return Qrypt.autoDecrypt(text: '');
            });
        await tester.pumpAndSettle();
        expect(find.text('Select RSA Verification Key'), findsOneWidget);
        await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
        await tester.pumpAndSettle();
        await cancelFuture;
        expect(cancelErr.toString(), contains('No key selected'));

        // Paste valid sender PEM and Confirm -> succeeds
        final okFuture = ih.handleDeProcess(
          ctx,
          Qrypt.autoDecrypt(text: ciphertext)
            ..customKey = aesKeyA
            ..useCustomKey = true,
          true,
        );
        await tester.pumpAndSettle();
        expect(find.text('Select RSA Verification Key'), findsOneWidget);
        await tester.enterText(find.byType(TextField), rsaSender.publicKey);
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Confirm'));
        await tester.pumpAndSettle();

        final recovered = await okFuture;
        expect(recovered.text, equals('Signed RSA-PSS prompt contract payload'));
        expect(recovered.sign, equals(SignMethod.rsaPss));
      },
    );

    testWidgets(
      'RSA-OAEP and legacy rsaSign auto-decrypt prompt RSAKeySelectionDialog and fail closed on headless or cancel',
      (tester) async {
        final ih = FlutterInputHandler();

        final rsaEncQ = Qrypt.withRSA(
          text: 'RSA prompt payload',
          encryption: EncryptionMethod.rsa,
          obfuscation: ObfuscationMethod.en2v2,
          compression: CompressionMethod.gZip,
          sign: SignMethod.none,
          useTag: true,
          rsaKeyPair: rsaSender,
          rsaReceiverPublicKey: rsaRecipient.publicKey,
        );
        final rsaCiphertext = (await ih.handleProcess(rsaEncQ)).text;

        // Headless without RSA private key fails closed
        await expectLater(
          () => ih.handleDeProcess(
            null,
            Qrypt.autoDecrypt(text: rsaCiphertext),
            true,
          ),
          throwsA(
            isA<Exception>().having(
              (e) => e.toString(),
              'message',
              contains('No context to select RSA key'),
            ),
          ),
        );

        final ctx = await pumpHost(tester, savedRsaKeys: [rsaRecipient]);

        // Cancel dialog fails closed
        Object? cancelErr;
        final cancelFuture = ih
            .handleDeProcess(ctx, Qrypt.autoDecrypt(text: rsaCiphertext), true)
            .catchError((e) {
              cancelErr = e;
              return Qrypt.autoDecrypt(text: '');
            });
        await tester.pumpAndSettle();
        expect(find.text('Select Decryption Key'), findsOneWidget);
        await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
        await tester.pumpAndSettle();
        await cancelFuture;
        expect(cancelErr.toString(), contains('No key pair selected'));

        // Select saved key pair -> succeeds
        final okFuture = ih.handleDeProcess(
          ctx,
          Qrypt.autoDecrypt(text: rsaCiphertext),
          true,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Use Selected'));
        await tester.pumpAndSettle();
        expect((await okFuture).text, equals('RSA prompt payload'));

        // Legacy rsaSign prompts for both recipient key pair AND sender public key
        final rsaSignEncQ = Qrypt.withRSA(
          text: 'Legacy rsaSign prompt payload',
          encryption: EncryptionMethod.rsaSign,
          obfuscation: ObfuscationMethod.en2v2,
          compression: CompressionMethod.gZip,
          sign: SignMethod.none,
          useTag: true,
          rsaKeyPair: rsaSender,
          rsaReceiverPublicKey: rsaRecipient.publicKey,
        );
        final rsaSignCiphertext = (await ih.handleProcess(rsaSignEncQ)).text;

        final legacyFuture = ih.handleDeProcess(
          ctx,
          Qrypt.autoDecrypt(text: rsaSignCiphertext),
          true,
        );
        await tester.pumpAndSettle();
        expect(find.text('Select Decryption Key'), findsOneWidget);
        await tester.enterText(find.byType(TextField), rsaSender.publicKey);
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Use Selected'));
        await tester.pumpAndSettle();
        expect((await legacyFuture).text, equals('Legacy rsaSign prompt payload'));
      },
    );
  });

  group('InputHandler Headless Post-Quantum Prompt Fail-Closed Guards', () {
    test(
      'ML-DSA and ML-KEM tagged payloads fail closed headlessly when required keys are missing',
      () async {
        final ih = FlutterInputHandler();

        final dsaTagHash = TagManager.tagHashFor(
          CompressionMethod.none,
          EncryptionMethod.none,
          SignMethod.mlDsa,
          ObfuscationMethod.none,
        );
        final dsaTaggedPayload =
            '${ObfuscationService.obfuscate(ObfuscationMethod.none, dsaTagHash)}dummy';

        await expectLater(
          () => ih.handleDeProcess(
            null,
            Qrypt.autoDecrypt(text: dsaTaggedPayload),
            true,
          ),
          throwsA(
            isA<Exception>().having(
              (e) => e.toString(),
              'message',
              contains('No context to select ML-DSA key'),
            ),
          ),
        );

        final kemTagHash = TagManager.tagHashFor(
          CompressionMethod.none,
          EncryptionMethod.mlKem,
          SignMethod.none,
          ObfuscationMethod.none,
        );
        final kemTaggedPayload =
            '${ObfuscationService.obfuscate(ObfuscationMethod.none, kemTagHash)}dummy';

        await expectLater(
          () => ih.handleDeProcess(
            null,
            Qrypt.autoDecrypt(text: kemTaggedPayload),
            true,
          ),
          throwsA(
            isA<Exception>().having(
              (e) => e.toString(),
              'message',
              contains('No context to select ML-KEM key'),
            ),
          ),
        );
      },
    );
  });
}
