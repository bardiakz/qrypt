import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:qrypt/models/Qrypt.dart';
import 'package:qrypt/models/aes_key.dart';
import 'package:qrypt/models/compression_method.dart';
import 'package:qrypt/models/encryption_method.dart';
import 'package:qrypt/models/kem_key_pair.dart';
import 'package:qrypt/models/ml_dsa_key_pair.dart';
import 'package:qrypt/models/obfuscation_method.dart';
import 'package:qrypt/models/sign_method.dart';
import 'package:qrypt/pages/encryption_page.dart';
import 'package:qrypt/pages/settings_page.dart';
import 'package:qrypt/providers/aes_providers.dart';
import 'package:qrypt/providers/encryption_providers.dart';
import 'package:qrypt/providers/resource_providers.dart';
import 'package:qrypt/services/input_handler.dart';
import 'package:qrypt/services/memory_wiper.dart';
import 'package:qrypt/services/obfuscate.dart';
import 'package:qrypt/services/oqs_bridge.dart';
import 'package:qrypt/services/tag_manager.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    PackageInfo.setMockInitialValues(
      appName: 'Qrypt',
      packageName: 'com.bardiakz.qrypt',
      version: '5.8.3',
      buildNumber: '31',
      buildSignature: '',
    );
    FlutterSecureStorage.setMockInitialValues({
      'disclaimer_accepted_v1': 'true',
    });
    await Obfuscate.setAllMaps();
    TagManager.initializeTags();
  });

  group('MemoryWiper unit tests', () {
    test('wipeBytes zeroes mutable Uint8List and List<int> in-place', () {
      final bytes = Uint8List.fromList(utf8.encode('Top Secret Plaintext'));
      final list = <int>[10, 20, 30, 40];

      MemoryWiper.wipeBytes(bytes);
      MemoryWiper.wipeBytes(list);

      expect(bytes, everyElement(equals(0)));
      expect(list, everyElement(equals(0)));
    });

    test('wipeBytes safely ignores null, empty, and unmodifiable lists', () {
      final unmodifiable = Uint8List.fromList([1, 2, 3]).asUnmodifiableView();

      expect(() => MemoryWiper.wipeBytes(null), returnsNormally);
      expect(() => MemoryWiper.wipeBytes(const <int>[]), returnsNormally);
      expect(() => MemoryWiper.wipeBytes(Uint8List(0)), returnsNormally);
      expect(() => MemoryWiper.wipeBytes(unmodifiable), returnsNormally);
    });

    test(
      'wipeQrypt zeroes owned byte buffers and detaches shared key pairs without mutating them',
      () {
        final compressedBuf = Uint8List.fromList(utf8.encode('compressed'));
        final decompressedBuf = Uint8List.fromList(utf8.encode('decrypted'));
        final sharedSecretBuf = Uint8List.fromList(List.filled(32, 0xAB));
        final ciphertextBuf = Uint8List.fromList(List.filled(64, 0xCD));

        final savedKemSecret = Uint8List.fromList([1, 2, 3, 4]);
        final savedKemPair = QryptKEMKeyPair(
          id: 'kem-1',
          name: 'Saved KEM',
          kemKeyPair: KEMKeyPair(
            publicKey: Uint8List.fromList([5, 6]),
            secretKey: savedKemSecret,
          ),
          createdAt: DateTime(2026, 1, 1),
        );

        final savedDsaSecret = Uint8List.fromList([7, 8, 9, 10]);
        final savedDsaPair = QryptMLDSAKeyPair.fromComponents(
          id: 'dsa-1',
          name: 'Saved DSA',
          publicKey: Uint8List.fromList([11, 12]),
          secretKey: savedDsaSecret,
          algorithm: 'ML-DSA-65',
          createdAt: DateTime(2026, 1, 1),
        );

        final q = Qrypt(
          text: 'Sensitive decrypted output',
          encryption: EncryptionMethod.aesGcm,
          obfuscation: ObfuscationMethod.en2v2,
          compression: CompressionMethod.gZip,
          sign: SignMethod.mlDsa,
        )
          ..compressedText = compressedBuf
          ..deCompressedText = decompressedBuf
          ..kemSharedSecret = sharedSecretBuf
          ..ciphertext = ciphertextBuf
          ..customKey = '0123456789abcdef0123456789abcdef'
          ..useCustomKey = true
          ..tag = 'TAG'
          ..kemKeyPair = savedKemPair
          ..dsaKeyPair = savedDsaPair;

        q.wipe();

        expect(compressedBuf, everyElement(equals(0)));
        expect(decompressedBuf, everyElement(equals(0)));
        expect(sharedSecretBuf, everyElement(equals(0)));
        expect(ciphertextBuf, everyElement(equals(0)));

        expect(q.text, isEmpty);
        expect(q.compressedText, isEmpty);
        expect(q.deCompressedText, isEmpty);
        expect(q.kemSharedSecret, isNull);
        expect(q.ciphertext, isNull);
        expect(q.customKey, equals('noCustomKey'));
        expect(q.useCustomKey, isFalse);
        expect(q.tag, isEmpty);
        expect(q.kemKeyPair, isNull);
        expect(q.dsaKeyPair, isNull);

        // Shared saved key pairs must NOT have been mutated.
        expect(savedKemSecret, equals([1, 2, 3, 4]));
        expect(savedDsaSecret, equals([7, 8, 9, 10]));
      },
    );

    test('metadataOnlyCopy copies pipeline enums without retaining text or buffers', () {
      final source = Qrypt(
        text: 'Decrypted confidential text',
        encryption: EncryptionMethod.aesGcm,
        obfuscation: ObfuscationMethod.en2v2,
        compression: CompressionMethod.gZip,
        sign: SignMethod.rsaPss,
      )..deCompressedText = Uint8List.fromList(utf8.encode('secret'));

      final copy = MemoryWiper.metadataOnlyCopy(source);

      expect(copy.text, isEmpty);
      expect(copy.deCompressedText, isEmpty);
      expect(copy.encryption, EncryptionMethod.aesGcm);
      expect(copy.obfuscation, ObfuscationMethod.en2v2);
      expect(copy.compression, CompressionMethod.gZip);
      expect(copy.sign, SignMethod.rsaPss);
    });

    test('InputHandler.handleDeCompression zeroes intermediate byte buffers after decoding', () {
      final ih = InputHandler();
      final rawBytes = Uint8List.fromList(utf8.encode('Plaintext bytes to wipe'));
      final q = Qrypt(
        text: '',
        encryption: EncryptionMethod.none,
        obfuscation: ObfuscationMethod.none,
        compression: CompressionMethod.none,
        sign: SignMethod.none,
      )..deCompressedText = rawBytes;

      final result = ih.handleDeCompression(q);

      expect(result.text, equals('Plaintext bytes to wipe'));
      expect(result.deCompressedText, isEmpty);
      expect(rawBytes, everyElement(equals(0)));
    });

    test(
      'InputHandler.handleDeCompression preserves raw bytes for CompressionMethod.none non-UTF-8 binary payloads',
      () {
        final ih = InputHandler();
        final binaryPayload = Uint8List.fromList([0xFF, 0xFE, 0x80, 0x00, 0xC3]);
        final q = Qrypt(
          text: '',
          encryption: EncryptionMethod.none,
          obfuscation: ObfuscationMethod.none,
          compression: CompressionMethod.none,
          sign: SignMethod.none,
        )..deCompressedText = binaryPayload;

        final result = ih.handleDeCompression(q);

        expect(result.text, isEmpty);
        expect(result.deCompressedText, equals([0xFF, 0xFE, 0x80, 0x00, 0xC3]));
        // Explicit wipe still zeroes the preserved binary buffer on clear
        result.wipe();
        expect(binaryPayload, everyElement(equals(0)));
        expect(result.deCompressedText, isEmpty);
      },
    );
  });

  group('EncryptionPage memory wipe widget tests', () {
    testWidgets(
      'clearing input wipes controller, undo history, and inputTextProvider so Undo cannot restore cleared text',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(900, 1600);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        FlutterSecureStorage.setMockInitialValues({
          'disclaimer_accepted_v1': 'true',
        });

        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: EncryptionPage()),
          ),
        );
        await tester.pumpAndSettle();

        final messageFieldFinder = find.byType(TextField).first;
        final messageField = tester.widget<TextField>(messageFieldFinder);
        expect(messageField.enableIMEPersonalizedLearning, isFalse);
        expect(messageField.undoController, isNotNull);

        await tester.tap(messageFieldFinder);
        await tester.pumpAndSettle();

        await tester.enterText(messageFieldFinder, 'First draft');
        await tester.pump(const Duration(milliseconds: 600));
        await tester.enterText(messageFieldFinder, 'Super secret input');
        // Wait past UndoHistory's 500ms throttle so edits commit to the undo stack
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pumpAndSettle();

        expect(container.read(inputTextProvider), equals('Super secret input'));
        expect(messageField.undoController!.value.canUndo, isTrue);

        // Tap Clear input button
        await tester.tap(find.byTooltip('Clear input (Ctrl+L)'));
        await tester.pumpAndSettle();

        final clearedField = tester.widget<TextField>(messageFieldFinder);
        expect(container.read(inputTextProvider), isEmpty);
        expect(clearedField.controller!.text, isEmpty);
        expect(clearedField.undoController!.value.canUndo, isFalse);

        // Attempting to undo must NOT resurrect the cleared plaintext
        clearedField.undoController!.undo();
        await tester.pumpAndSettle();
        expect(clearedField.controller!.text, isEmpty);
      },
    );

    testWidgets(
      'clearing decrypt output wipes processedDecryptProvider, inputQryptProvider, and prior Qrypt in-place',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(900, 1800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        FlutterSecureStorage.setMockInitialValues({
          'disclaimer_accepted_v1': 'true',
        });

        final testKey = AESKey(
          id: 'aes-wipe-1',
          name: 'Wipe Test Key',
          key: '0123456789abcdef0123456789abcdef',
          createdAt: DateTime(2026, 1, 1),
        );

        final container = ProviderContainer(
          overrides: [
            aesKeysProvider.overrideWith((ref) => Future.value([testKey])),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: EncryptionPage()),
          ),
        );
        await tester.pumpAndSettle();

        final storage = container.read(aesKeyStorageServiceProvider);
        await storage.saveKey(testKey);

        // Encrypt a secret message
        await tester.enterText(
          find.byType(TextField).first,
          'Confidential message 42',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Encrypt'));
        await tester.pumpAndSettle();

        final encryptResult = container.read(processedEncryptProvider);
        final ciphertext = encryptResult.text;
        expect(ciphertext, isNotEmpty);
        // Plaintext compressed bytes and key should already be cleared on encrypt output
        expect(encryptResult.compressedText, isEmpty);
        expect(encryptResult.customKey, equals('noCustomKey'));

        // Clear encrypt input: input clears while ciphertext output stays available
        await tester.tap(find.byTooltip('Clear input (Ctrl+L)'));
        await tester.pumpAndSettle();
        expect(container.read(inputTextProvider), isEmpty);
        expect(container.read(processedEncryptProvider).text, equals(ciphertext));

        // Switch to Decrypt mode and decrypt
        container.read(appModeProvider.notifier).state = AppMode.decrypt;
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField).first, ciphertext);
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Decrypt'));
        await tester.pumpAndSettle();

        final decryptedQrypt = container.read(processedDecryptProvider);
        final decryptInputQrypt = container.read(inputQryptProvider);
        expect(decryptedQrypt.text, equals('Confidential message 42'));
        expect(decryptedQrypt.deCompressedText, isEmpty);
        expect(decryptedQrypt.customKey, equals('noCustomKey'));
        expect(find.text('Confidential message 42'), findsOneWidget);

        // Tap Clear output
        await tester.tap(find.byTooltip('Clear output'));
        await tester.pumpAndSettle();

        // Both providers and the old Qrypt instance itself must be wiped
        expect(container.read(processedDecryptProvider).text, isEmpty);
        expect(container.read(inputQryptProvider).text, isEmpty);
        expect(decryptedQrypt.text, isEmpty);
        expect(decryptedQrypt.deCompressedText, isEmpty);
        expect(decryptInputQrypt.text, isEmpty);
        expect(find.text('Confidential message 42'), findsNothing);
        expect(
          find.text('Decrypted output will appear here...'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Settings Clear All Saved Data wipes both mode controllers, undo stacks, and custom AES key fields',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(900, 1800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        FlutterSecureStorage.setMockInitialValues({
          'disclaimer_accepted_v1': 'true',
        });

        final container = ProviderContainer(
          overrides: [
            aesKeysProvider.overrideWith((ref) => Future.value(<AESKey>[])),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: EncryptionPage()),
          ),
        );
        await tester.pumpAndSettle();

        // Enter text with undo history in Encrypt mode
        final messageFinder = find.byType(TextField).first;
        await tester.tap(messageFinder);
        await tester.pumpAndSettle();
        await tester.enterText(messageFinder, 'Encrypt draft');
        await tester.pump(const Duration(milliseconds: 600));
        await tester.enterText(messageFinder, 'Encrypt secret text');
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pumpAndSettle();
        expect(
          tester.widget<TextField>(messageFinder).undoController!.value.canUndo,
          isTrue,
        );

        // Switch off Default Preset and pick AES-GCM so Custom AES Key field is visible
        container.read(defaultEncryptionProvider.notifier).state = false;
        container.read(selectedEncryptionProvider.notifier).state =
            EncryptionMethod.aesGcm;
        await tester.pumpAndSettle();
        final customKeyFinder = find.widgetWithText(TextField, 'Custom AES Key');
        expect(customKeyFinder, findsOneWidget);
        await tester.enterText(
          customKeyFinder,
          '0123456789abcdef0123456789abcdef',
        );
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pumpAndSettle();

        // Switch to Decrypt mode and enter text with undo history there too
        container.read(appModeProvider.notifier).state = AppMode.decrypt;
        await tester.pumpAndSettle();
        await tester.tap(messageFinder);
        await tester.pumpAndSettle();
        await tester.enterText(messageFinder, 'Decrypt draft');
        await tester.pump(const Duration(milliseconds: 600));
        await tester.enterText(messageFinder, 'Decrypt ciphertext input');
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pumpAndSettle();

        // Navigate to Settings and tap Clear All Saved Data -> Confirm
        await tester.tap(find.byTooltip('Settings'));
        await tester.pumpAndSettle();
        expect(find.byType(SettingsPage), findsOneWidget);

        final clearBtn = find.text('Clear All Saved Data');
        await tester.scrollUntilVisible(
          clearBtn,
          300,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
        await tester.tap(clearBtn);
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Clear Data'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Confirm'));
        await tester.pumpAndSettle();

        expect(find.text('Final Confirmation'), findsNothing);
        expect(container.read(memoryWipeNonceProvider), equals(1));
        expect(container.read(inputTextProvider), isEmpty);

        // Return to EncryptionPage
        await tester.pageBack();
        await tester.pumpAndSettle();

        // Active mode (Decrypt) controller and undo history must be wiped
        final decryptField = tester.widget<TextField>(messageFinder);
        expect(decryptField.controller!.text, isEmpty);
        expect(decryptField.undoController!.value.canUndo, isFalse);
        decryptField.undoController!.undo();
        await tester.pumpAndSettle();
        expect(decryptField.controller!.text, isEmpty);

        // Switch back to Encrypt mode: inactive controller, undo stack, and
        // custom AES key field must ALSO have been wiped
        container.read(appModeProvider.notifier).state = AppMode.encrypt;
        await tester.pumpAndSettle();

        final encryptField = tester.widget<TextField>(messageFinder);
        expect(encryptField.controller!.text, isEmpty);
        expect(encryptField.undoController!.value.canUndo, isFalse);
        encryptField.undoController!.undo();
        await tester.pumpAndSettle();
        expect(encryptField.controller!.text, isEmpty);

        final clearedCustomKeyField = tester.widget<TextField>(customKeyFinder);
        expect(clearedCustomKeyField.controller!.text, isEmpty);
        expect(clearedCustomKeyField.undoController!.value.canUndo, isFalse);
      },
    );
  });
}
