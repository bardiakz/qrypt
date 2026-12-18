// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:qrypt_core/qrypt_core.dart';
import 'package:qrypt/pages/encryption_page.dart';
import 'package:qrypt/pages/settings_page.dart';
import 'package:qrypt/providers/aes_providers.dart';
import 'package:qrypt/providers/encryption_providers.dart';
import 'package:qrypt/providers/resource_providers.dart';
import 'package:qrypt/providers/rsa_providers.dart';
import 'package:qrypt/services/aes/aes_key_storage_service.dart';
import 'package:qrypt/services/clipboard_security_service.dart';
import 'package:qrypt/services/obfuscate.dart';
import 'package:qrypt/services/obfuscation/custom_map_storage_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late final RSAKeyPair rsaSignPair;

  setUpAll(() async {
    PackageInfo.setMockInitialValues(
      appName: 'Qrypt',
      packageName: 'com.bardiakz.qrypt',
      version: '5.9.0',
      buildNumber: '32',
      buildSignature: '',
    );
    FlutterSecureStorage.setMockInitialValues({
      'disclaimer_accepted_v1': 'true',
    });
    await Obfuscate.setAllMaps();
    TagManager.initializeTags();
    await CustomMapStorageService.instance.loadAll();

    final vectorsJson = jsonDecode(
      File('test/compatibility/golden_vectors/v5_9_vectors.json')
          .readAsStringSync(),
    ) as Map<String, dynamic>;
    final senderMap = vectorsJson['rsa_sender'] as Map<String, dynamic>;
    rsaSignPair = RSAKeyPair(
      id: 'ui-roundtrip-rsa-sender',
      name: 'UI Roundtrip Sign Key',
      publicKey: senderMap['public_key'] as String,
      privateKey: senderMap['private_key'] as String,
      createdAt: DateTime(2026, 1, 1),
    );
  });

  setUp(() async {
    ClipboardSecurityService.cancelPendingClear();
    FlutterSecureStorage.setMockInitialValues({
      'disclaimer_accepted_v1': 'true',
    });
    await CustomMapStorageService.instance.loadAll();
  });

  tearDown(() {
    ClipboardSecurityService.cancelPendingClear();
  });

  group('EncryptionPage Pre-Decoupling Invariants', () {
    testWidgets(
      'turning off Default Preset prefills Manual mode with AES-GCM, GZip, EN2v2, Sign=none, and Tag=true',
      (tester) async {
        tester.view.physicalSize = const Size(900, 2000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final container = ProviderContainer();
        addTearDown(container.dispose);

        // Pre-dirty manual providers while Default Preset is still ON
        container.read(defaultEncryptionProvider.notifier).state = true;
        container.read(selectedCompressionProvider.notifier).state =
            CompressionMethod.none;
        container.read(selectedEncryptionProvider.notifier).state =
            EncryptionMethod.aesCbc;
        container.read(selectedObfuscationProvider.notifier).state =
            ObfuscationMethod.rot13;
        container.read(selectedSignProvider.notifier).state = SignMethod.rsaPss;
        container.read(useTagProvider.notifier).state = false;

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: EncryptionPage()),
          ),
        );
        await tester.pumpAndSettle();

        // Tap the Default Preset Switch to enter Manual mode
        final defaultSwitch = find.byType(Switch).first;
        await tester.tap(defaultSwitch);
        await tester.pumpAndSettle();

        expect(container.read(defaultEncryptionProvider), isFalse);
        expect(
          container.read(selectedCompressionProvider),
          equals(CompressionMethod.gZip),
        );
        expect(
          container.read(selectedEncryptionProvider),
          equals(EncryptionMethod.aesGcm),
        );
        expect(
          container.read(selectedObfuscationProvider),
          equals(ObfuscationService.defaultMethod),
        );
        expect(container.read(selectedSignProvider), equals(SignMethod.none));
        expect(container.read(useTagProvider), isTrue);
      },
    );

    testWidgets(
      'displays distinct security warning banners for Encryption=None and double-None Base64 fallback',
      (tester) async {
        tester.view.physicalSize = const Size(900, 2000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final container = ProviderContainer();
        addTearDown(container.dispose);

        container.read(defaultEncryptionProvider.notifier).state = false;
        container.read(selectedEncryptionProvider.notifier).state =
            EncryptionMethod.aesGcm;
        container.read(selectedObfuscationProvider.notifier).state =
            ObfuscationMethod.en2v2;

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: EncryptionPage()),
          ),
        );
        await tester.pumpAndSettle();

        const base64Warning =
            'Warning: No encryption or obfuscation is selected. Output will be Base64-encoded by default.';
        const obfOnlyWarning =
            'Warning: Encryption is disabled. Obfuscation only disguises format and does not provide cryptographic confidentiality.';

        // AES-GCM -> neither warning shown
        expect(find.text(base64Warning), findsNothing);
        expect(find.text(obfOnlyWarning), findsNothing);

        // Encryption=None + Obfuscation=EN2v2 -> obfuscation-only warning shown
        container.read(selectedEncryptionProvider.notifier).state =
            EncryptionMethod.none;
        await tester.pumpAndSettle();
        expect(find.text(obfOnlyWarning), findsOneWidget);
        expect(find.text(base64Warning), findsNothing);

        // Encryption=None + Obfuscation=None -> Base64 fallback warning shown
        container.read(selectedObfuscationProvider.notifier).state =
            ObfuscationMethod.none;
        await tester.pumpAndSettle();
        expect(find.text(base64Warning), findsOneWidget);
        expect(find.text(obfOnlyWarning), findsNothing);
      },
    );

    testWidgets(
      'displays subtle unauthenticated notice only for AES-CBC/AES-CTR without signing',
      (tester) async {
        tester.view.physicalSize = const Size(900, 2000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final container = ProviderContainer();
        addTearDown(container.dispose);

        container.read(defaultEncryptionProvider.notifier).state = false;
        container.read(selectedEncryptionProvider.notifier).state =
            EncryptionMethod.aesGcm;
        container.read(selectedSignProvider.notifier).state = SignMethod.none;

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: EncryptionPage()),
          ),
        );
        await tester.pumpAndSettle();

        const unauthenticatedNotice =
            'Unauthenticated mode (no integrity check). Use AES-GCM or add a signature.';

        // AES-GCM + Sign=None -> hidden
        expect(find.text(unauthenticatedNotice), findsNothing);

        // AES-CBC + Sign=None -> shown
        container.read(selectedEncryptionProvider.notifier).state =
            EncryptionMethod.aesCbc;
        await tester.pumpAndSettle();
        expect(find.text(unauthenticatedNotice), findsOneWidget);

        // AES-CBC + Sign=RSA-PSS -> hidden
        container.read(selectedSignProvider.notifier).state = SignMethod.rsaPss;
        await tester.pumpAndSettle();
        expect(find.text(unauthenticatedNotice), findsNothing);

        // AES-CTR + Sign=None -> shown
        container.read(selectedSignProvider.notifier).state = SignMethod.none;
        container.read(selectedEncryptionProvider.notifier).state =
            EncryptionMethod.aesCtr;
        await tester.pumpAndSettle();
        expect(find.text(unauthenticatedNotice), findsOneWidget);

        // AES-CTR + Sign=ML-DSA -> hidden
        container.read(selectedSignProvider.notifier).state = SignMethod.mlDsa;
        await tester.pumpAndSettle();
        expect(find.text(unauthenticatedNotice), findsNothing);
      },
    );

    testWidgets(
      'horizontal swipe toggles mode ONLY on top header bar, never inside Input TextField',
      (tester) async {
        tester.view.physicalSize = const Size(900, 1800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: EncryptionPage()),
          ),
        );
        await tester.pumpAndSettle();

        expect(container.read(appModeProvider), equals(AppMode.encrypt));

        // Fling left across Input TextField -> must NOT switch mode
        await tester.fling(find.byType(TextField).first, const Offset(-400, 0), 1200);
        await tester.pumpAndSettle();
        expect(container.read(appModeProvider), equals(AppMode.encrypt));

        // Fling left across header mode switch -> MUST switch to Decrypt
        await tester.fling(find.text('Encrypt').first, const Offset(-400, 0), 1200);
        await tester.pumpAndSettle();
        expect(container.read(appModeProvider), equals(AppMode.decrypt));

        // Fling right across header mode switch -> MUST switch back to Encrypt
        await tester.fling(find.text('Decrypt').first, const Offset(400, 0), 1200);
        await tester.pumpAndSettle();
        expect(container.read(appModeProvider), equals(AppMode.encrypt));
      },
    );

    testWidgets(
      'encrypting with missing or deleted saved AES key intercepts with key dialog and fails cleanly on cancel',
      (tester) async {
        tester.view.physicalSize = const Size(900, 1800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final deletedKey = AESKey(
          id: 'deleted-aes-1',
          name: 'Deleted Key',
          key: '0123456789abcdef0123456789abcdef',
          createdAt: DateTime(2026, 1, 1),
        );

        final container = ProviderContainer(
          overrides: [
            aesKeysProvider.overrideWith((ref) => Future.value(<AESKey>[])),
          ],
        );
        addTearDown(container.dispose);

        // Select a key that is NOT present in AesKeyStorageService (simulating deletion)
        container.read(selectedAESEncryptKeyProvider.notifier).state = deletedKey;

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: EncryptionPage()),
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField).first, 'Needs real key');
        await tester.pumpAndSettle();

        await tester.tap(find.widgetWithText(ElevatedButton, 'Encrypt'));
        await tester.pumpAndSettle();

        // Deleted key must be cleared and CreateAESKeyDialog opened because vault is empty
        expect(container.read(selectedAESEncryptKeyProvider), isNull);
        expect(find.text('Create AES Key'), findsOneWidget);

        // Cancel dialog -> snackbar shown and processing remains false
        await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
        await tester.pumpAndSettle();

        expect(find.text('Encryption cancelled: AES key required.'), findsOneWidget);
        expect(container.read(isProcessingProvider), isFalse);
        expect(container.read(processedEncryptProvider).text, isEmpty);
      },
    );

    testWidgets(
      'full UI encrypt -> auto-detect decrypt roundtrip with RSA-PSS shows Signature Verified badge and Clear Output resets it',
      (tester) async {
        tester.view.physicalSize = const Size(900, 2200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final aesKey = AESKey(
          id: 'ui-e2e-aes-1',
          name: 'UI E2E Key',
          key: '0123456789abcdef0123456789abcdef',
          createdAt: DateTime(2026, 1, 1),
        );
        const aesStorage = AesKeyStorageService();
        await aesStorage.saveKey(aesKey);

        final container = ProviderContainer(
          overrides: [
            aesKeysProvider.overrideWith((ref) => Future.value([aesKey])),
            rsaKeyPairsProvider.overrideWith((ref) => Future.value([rsaSignPair])),
          ],
        );
        addTearDown(container.dispose);

        container.read(defaultEncryptionProvider.notifier).state = false;
        container.read(selectedCompressionProvider.notifier).state =
            CompressionMethod.gZip;
        container.read(selectedEncryptionProvider.notifier).state =
            EncryptionMethod.aesGcm;
        container.read(selectedObfuscationProvider.notifier).state =
            ObfuscationMethod.en2v2;
        container.read(selectedSignProvider.notifier).state = SignMethod.rsaPss;
        container.read(useTagProvider.notifier).state = true;
        container.read(selectedAESEncryptKeyProvider.notifier).state = aesKey;
        container.read(selectedRSASignKeyPairProvider.notifier).state =
            rsaSignPair;

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: EncryptionPage()),
          ),
        );
        await tester.pumpAndSettle();

        const plaintext = 'End-to-end signed UI roundtrip 2026!';
        await tester.enterText(find.byType(TextField).first, plaintext);
        await tester.pumpAndSettle();

        final encryptBtn = find.widgetWithText(ElevatedButton, 'Encrypt');
        await tester.ensureVisible(encryptBtn);
        await tester.tap(encryptBtn);
        await tester.pumpAndSettle();

        final ciphertext = container.read(processedEncryptProvider).text;
        expect(ciphertext, isNotEmpty);

        // Switch to Auto-Detect Decrypt mode
        container.read(appModeProvider.notifier).state = AppMode.decrypt;
        container.read(autoDetectTagProvider.notifier).state = true;
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField).first, ciphertext);
        await tester.pumpAndSettle();

        // Tap Decrypt -> prompts for RSA verification public key.
        // Note: while the dialog is open, isProcessingProvider is true and
        // renders a spinning CircularProgressIndicator, so use finite pumps
        // until Confirm completes the decrypt future.
        final decryptBtn = find.widgetWithText(ElevatedButton, 'Decrypt');
        await tester.ensureVisible(decryptBtn);
        await tester.tap(decryptBtn);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.text('Select RSA Verification Key'), findsOneWidget);
        final dialogField = find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        );
        await tester.enterText(dialogField, rsaSignPair.publicKey);
        await tester.pump();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Confirm'));
        await tester.pumpAndSettle();

        expect(container.read(processedDecryptProvider).text, equals(plaintext));
        expect(find.text(plaintext), findsOneWidget);
        expect(find.text('Signature Verified (RSA-PSS)'), findsOneWidget);

        // Clear output resets decrypted text AND signature badge
        final clearOutputBtn = find.byTooltip('Clear output');
        await tester.ensureVisible(clearOutputBtn);
        await tester.tap(clearOutputBtn);
        await tester.pumpAndSettle();

        expect(find.text(plaintext), findsNothing);
        expect(find.text('Signature Verified (RSA-PSS)'), findsNothing);
      },
    );
  });

  group('SettingsPage Pre-Decoupling Invariants', () {
    testWidgets(
      'invalid custom map JSON displays error cleanly; deleting saved map unregisters its tags',
      (tester) async {
        tester.view.physicalSize = const Size(900, 2000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        const sampleMap = <String, String>{
          '0': 'aa',
          '1': 'ab',
          '2': 'ac',
          '3': 'ad',
          '4': 'ae',
          '5': 'af',
          '6': 'ag',
          '7': 'ah',
          '8': 'ai',
          '9': 'aj',
          'a': 'ak',
          'b': 'al',
          'c': 'am',
          'd': 'an',
          'e': 'ao',
          'f': 'ap',
          ':': 'aq',
        };
        await CustomMapStorageService.instance.saveMap(
          name: 'Deletable Map',
          map: sampleMap,
        );
        expect(TagManager.knownCustomTags, isNotEmpty);

        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(home: SettingsPage()),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Open Import Map dialog and submit malformed JSON
        await tester.tap(find.text('Import Map'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), '{not valid json');
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Import'));
        await tester.pumpAndSettle();

        // Dialog remains open with error, existing saved map untouched
        expect(find.text('Import Custom Map'), findsOneWidget);
        expect(CustomMapStorageService.instance.profiles.length, equals(1));

        await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
        await tester.pumpAndSettle();

        // 2. Delete the saved custom map
        expect(find.text('Deletable Map'), findsOneWidget);
        await tester.tap(find.byIcon(Icons.delete_outline).first);
        await tester.pumpAndSettle();
        expect(find.text('Delete Custom Map?'), findsOneWidget);

        await tester.tap(find.widgetWithText(ElevatedButton, 'Delete'));
        await tester.pumpAndSettle();

        expect(CustomMapStorageService.instance.profiles, isEmpty);
        expect(TagManager.knownCustomTags, isEmpty);
        expect(find.text('Deleted "Deletable Map"'), findsOneWidget);
      },
    );

    testWidgets(
      'disabling Protect Sensitive Clipboard cancels any pending auto-clear timer immediately',
      (tester) async {
        tester.view.physicalSize = const Size(900, 2000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        const nativeClipboardChannel = MethodChannel(
          'io.github.bardiakz.qrypt/clipboard_security',
        );
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (call) async {
              return null;
            });
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(nativeClipboardChannel, (call) async {
              if (call.method == 'setSensitiveText') {
                return <String, dynamic>{
                  'markedSensitive': true,
                  'timestamp': 123456,
                };
              }
              return true;
            });
        addTearDown(() {
          ClipboardSecurityService.cancelPendingClear();
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform, null);
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(nativeClipboardChannel, null);
        });

        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(home: SettingsPage()),
          ),
        );
        await tester.pumpAndSettle();

        // Schedule a pending sensitive clipboard timer after SettingsPage mounts
        await tester.runAsync(() async {
          await ClipboardSecurityService.copyText(
            'PendingSensitiveSecret',
            isSensitive: true,
            autoClearDuration: const Duration(seconds: 60),
          );
        });
        expect(ClipboardSecurityService.hasPendingAutoClear, isTrue);

        final clipboardTile = find.widgetWithText(
          SwitchListTile,
          'Protect Sensitive Clipboard',
        );
        expect(clipboardTile, findsOneWidget);
        await tester.tap(clipboardTile);
        await tester.pumpAndSettle();

        expect(ClipboardSecurityService.hasPendingAutoClear, isFalse);
      },
    );

    testWidgets(
      'AboutSettingsSection displays MPL-2.0 license entry and opens license dialog',
      (tester) async {
        tester.view.physicalSize = const Size(900, 2000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(home: SettingsPage()),
          ),
        );
        await tester.pumpAndSettle();

        final licenseTile = find.widgetWithText(
          ListTile,
          'Mozilla Public License 2.0 (MPL-2.0)',
        );
        expect(licenseTile, findsOneWidget);

        await tester.ensureVisible(licenseTile);
        await tester.tap(licenseTile);
        await tester.pumpAndSettle();

        expect(find.text('License (MPL-2.0)'), findsOneWidget);
        expect(
          find.textContaining('https://github.com/bardiakz/qrypt'),
          findsOneWidget,
        );
        expect(
          find.widgetWithText(TextButton, 'Third-Party Licenses'),
          findsOneWidget,
        );

        await tester.tap(find.widgetWithText(TextButton, 'Close'));
        await tester.pumpAndSettle();
      },
    );
  });
}
