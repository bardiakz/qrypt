// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qrypt_core/qrypt_core.dart';
import 'package:qrypt/pages/widgets/aes/aes_key_management_dialog.dart';
import 'package:qrypt/pages/widgets/aes/aes_key_selector.dart';
import 'package:qrypt/pages/widgets/aes/create_aes_key_dialog.dart';
import 'package:qrypt/pages/widgets/encryption/custom_aes_key_field.dart';
import 'package:qrypt/providers/aes_providers.dart';
import 'package:qrypt/services/aes/aes_key_storage_service.dart';
import 'package:qrypt/services/encryption_coordinator.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
  });

  group('AESKeySelector Widget', () {
    testWidgets('shows empty state when no keys are saved', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: AESEncryptKeySelector(primaryColor: Colors.blue),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('AES Key (Encrypt)'), findsOneWidget);
      expect(find.text('No saved AES keys available'), findsOneWidget);
      expect(find.text('Create AES Key'), findsOneWidget);
    });

    testWidgets('shows dropdown with keys when keys exist', (
      WidgetTester tester,
    ) async {
      const storageService = AesKeyStorageService();
      await storageService.saveKey(
        AESKey(
          id: 'test-1',
          name: 'Primary Key',
          key: '12345678901234567890123456789012',
          createdAt: DateTime.now(),
        ),
      );

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: AESEncryptKeySelector(primaryColor: Colors.blue),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Primary Key (256-bit)'), findsOneWidget);
    });

    testWidgets(
      'AESDecryptKeySelector shows and allows selecting decrypt key',
      (WidgetTester tester) async {
        const storageService = AesKeyStorageService();
        await storageService.saveKey(
          AESKey(
            id: 'decrypt-1',
            name: 'Decrypt Shared Key',
            key: '12345678901234567890123456789012',
            createdAt: DateTime.now(),
          ),
        );

        AESKey? selectedKey;
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                body: AESDecryptKeySelector(
                  primaryColor: Colors.blue,
                  onKeyChanged: (k) => selectedKey = k,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('AES Key (Decrypt)'), findsOneWidget);
        expect(find.text('Decrypt Shared Key (256-bit)'), findsOneWidget);
        expect(selectedKey?.id, equals('decrypt-1'));
      },
    );

    testWidgets('allows selecting Custom / Manual Input from dropdown', (
      WidgetTester tester,
    ) async {
      const storageService = AesKeyStorageService();
      await storageService.saveKey(
        AESKey(
          id: 'test-custom',
          name: 'Saved Key',
          key: '12345678901234567890123456789012',
          createdAt: DateTime.now(),
        ),
      );

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: AESEncryptKeySelector(primaryColor: Colors.blue),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Saved Key (256-bit)'), findsOneWidget);

      await tester.tap(find.text('Saved Key (256-bit)'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Custom / Manual Input').last);
      await tester.pumpAndSettle();

      expect(find.text('Custom / Manual Input'), findsOneWidget);
    });
  });

  group('CreateAESKeyDialog Widget', () {
    testWidgets('toggles manual input stably', (WidgetTester tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(body: CreateAESKeyDialog(primaryColor: Colors.blue)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Initially in generate mode
      expect(find.text('Key Length'), findsOneWidget);
      expect(find.text('Manual Input / Paste'), findsOneWidget);

      // Toggle manual input switch
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();

      // Now in manual input mode
      expect(find.text('AES Secret Key'), findsOneWidget);
      expect(find.text('Key Length'), findsNothing);

      // Toggle back to generate mode
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();

      expect(find.text('Key Length'), findsOneWidget);
      expect(find.text('AES Secret Key'), findsNothing);
    });

    testWidgets('validates empty name and saves valid key', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(body: CreateAESKeyDialog(primaryColor: Colors.blue)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tap Save without name -> shows snackbar
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Please enter a name for the key'), findsOneWidget);

      // Enter name
      await tester.enterText(find.byType(TextField).first, 'My Custom AES Key');
      await tester.pumpAndSettle();

      // Tap Save
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      // Verify key was saved to storage
      const storageService = AesKeyStorageService();
      final savedKeys = await storageService.getKeys();
      expect(savedKeys.length, equals(1));
      expect(savedKeys.first.name, equals('My Custom AES Key'));
      expect(savedKeys.first.key.length, equals(44));
      expect(savedKeys.first.byteLength, equals(32));
      expect(savedKeys.first.bitLength, equals(256));
    });

    testWidgets(
      'renders key length dropdown without overflow on narrow screens',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                body: CreateAESKeyDialog(primaryColor: Colors.blue),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('256-bit (44-char Base64)'), findsOneWidget);

        // Open the dropdown menu
        await tester.tap(find.text('256-bit (44-char Base64)'));
        await tester.pumpAndSettle();

        // Recommended label is shown in the open menu item; AES-192 is decrypt-only.
        expect(
          find.text('256-bit (44-char Base64) - Recommended'),
          findsOneWidget,
        );
        expect(find.text('128-bit (24-char Base64)'), findsOneWidget);
        expect(find.text('192-bit (48-char Hex)'), findsNothing);

        // Select 128-bit
        await tester.tap(find.text('128-bit (24-char Base64)').last);
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('128-bit (24-char Base64)'), findsOneWidget);
      },
    );
  });

  group('AESKeyManagementDialog Widget', () {
    testWidgets('shows saved keys and allows deletion', (
      WidgetTester tester,
    ) async {
      const storageService = AesKeyStorageService();
      await storageService.saveKey(
        AESKey(
          id: 'delete-me',
          name: 'Temporary Key',
          key: '12345678901234567890123456789012',
          createdAt: DateTime.now(),
        ),
      );

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: AESKeyManagementDialog(primaryColor: Colors.blue),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Temporary Key'), findsOneWidget);

      // Tap delete icon
      await tester.tap(find.byIcon(Icons.delete));
      await tester.pumpAndSettle();

      // Confirm dialog should appear
      expect(find.text('Delete AES Key'), findsOneWidget);
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      // Verify deletion in storage
      final keys = await storageService.getKeys();
      expect(keys, isEmpty);
    });

    testWidgets('selecting a key calls onKeySelected and closes dialog', (
      WidgetTester tester,
    ) async {
      const storageService = AesKeyStorageService();
      final testKey = AESKey(
        id: 'select-me',
        name: 'Selected Test Key',
        key: '12345678901234567890123456789012',
        createdAt: DateTime.now(),
      );
      await storageService.saveKey(testKey);

      AESKey? chosen;
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: AESKeyManagementDialog(
                primaryColor: Colors.blue,
                onKeySelected: (k) {
                  chosen = k;
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Selected Test Key'), findsOneWidget);
      await tester.tap(find.text('Selected Test Key'));
      await tester.pumpAndSettle();

      expect(chosen?.id, equals('select-me'));
    });
  });

  group('AES-192 decrypt-only policy', () {
    test('isAes192Key detects 192-bit hex and UTF-8 keys and skips them on auto-select', () async {
      final key192Hex = generateRandomAesKey(length: 24);
      final key128 = generateRandomAesKey(length: 16);
      final key256 = generateRandomAesKey(length: 32);

      expect(EncryptionCoordinator.isAes192Key(key192Hex), isTrue);
      expect(
        EncryptionCoordinator.isAes192Key('123456789012345678901234'),
        isTrue,
      );
      expect(EncryptionCoordinator.isAes192Key(key128), isFalse);
      expect(EncryptionCoordinator.isAes192Key(key256), isFalse);
      expect(EncryptionCoordinator.isAes192Key('short'), isFalse);

      const storageService = AesKeyStorageService();
      final k192 = AESKey(
        id: 'legacy-192',
        name: 'Legacy 192',
        key: key192Hex,
        createdAt: DateTime.utc(2026, 1, 1),
      );
      await storageService.saveKey(k192);
      final coordinator = EncryptionCoordinator(aesKeyStorage: storageService);
      expect(await coordinator.resolveInitialAesKey(), isNull);
    });

    testWidgets(
      'CustomAesKeyField shows decrypt-only error in encrypt mode and accepts 192-bit in decrypt mode',
      (tester) async {
        final key192 = generateRandomAesKey(length: 24);
        final encryptController = TextEditingController(text: key192);
        final decryptController = TextEditingController(text: key192);

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                body: Column(
                  children: [
                    CustomAesKeyField(
                      controller: encryptController,
                      undoController: UndoHistoryController(),
                      primaryColor: Colors.blue,
                      isEncryptMode: true,
                    ),
                    CustomAesKeyField(
                      controller: decryptController,
                      undoController: UndoHistoryController(),
                      primaryColor: Colors.green,
                      isEncryptMode: false,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.text(
            'AES-192 is decrypt-only. Use a 128-bit or 256-bit key for encryption.',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'AESEncryptKeySelector leaves only-192-bit vault unselected with note and labels dropdown item',
      (tester) async {
        const storageService = AesKeyStorageService();
        await storageService.saveKey(
          AESKey(
            id: 'legacy-192',
            name: 'Legacy Key',
            key: generateRandomAesKey(length: 24),
            createdAt: DateTime.utc(2026, 1, 1),
          ),
        );

        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: Scaffold(
                body: AESEncryptKeySelector(primaryColor: Colors.blue),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(container.read(selectedAESEncryptKeyProvider), isNull);
        expect(find.text('Select AES key'), findsOneWidget);
        expect(
          find.text(
            'Only 192-bit keys are saved (decrypt-only). Create or enter a 128-bit or 256-bit key to encrypt.',
          ),
          findsOneWidget,
        );

        // Open dropdown and verify decrypt-only label, then explicitly select it.
        await tester.tap(find.byType(DropdownButtonFormField<AESKey>));
        await tester.pumpAndSettle();
        expect(
          find.text('Legacy Key (192-bit · decrypt-only)'),
          findsOneWidget,
        );

        await tester.tap(find.text('Legacy Key (192-bit · decrypt-only)'));
        await tester.pumpAndSettle();
        expect(
          find.text(
            'This 192-bit key is decrypt-only (legacy compatibility). Select or create a 128-bit or 256-bit key to encrypt.',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'AESEncryptKeySelector skips leading 192-bit key when a 256-bit key exists',
      (tester) async {
        const storageService = AesKeyStorageService();
        await storageService.saveKey(
          AESKey(
            id: 'legacy-192',
            name: 'Legacy Key',
            key: generateRandomAesKey(length: 24),
            createdAt: DateTime.utc(2026, 1, 1),
          ),
        );
        await storageService.saveKey(
          AESKey(
            id: 'modern-256',
            name: 'Modern Key',
            key: generateRandomAesKey(length: 32),
            createdAt: DateTime.utc(2026, 1, 2),
          ),
        );

        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: Scaffold(
                body: AESEncryptKeySelector(primaryColor: Colors.blue),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          container.read(selectedAESEncryptKeyProvider)?.id,
          equals('modern-256'),
        );
        expect(find.textContaining('decrypt-only'), findsNothing);
      },
    );

    testWidgets(
      'AESKeySelector(both) and AESKeyManagementDialog label 192-bit decrypt-only while Decrypt stays plain',
      (tester) async {
        const storageService = AesKeyStorageService();
        await storageService.saveKey(
          AESKey(
            id: 'legacy-192',
            name: 'Legacy Key',
            key: generateRandomAesKey(length: 24),
            createdAt: DateTime.utc(2026, 1, 1),
          ),
        );

        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                body: Column(
                  children: [
                    AESKeySelector(primaryColor: Colors.blue),
                    AESDecryptKeySelector(primaryColor: Colors.green),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Decrypt selector still auto-selects 192-bit with plain label.
        expect(find.text('Legacy Key (192-bit)'), findsOneWidget);
        // KeyManagementPage selector (both) shows the only-192 note and decrypt-only item label.
        expect(
          find.text(
            'Only 192-bit keys are saved (decrypt-only). Create or enter a 128-bit or 256-bit key to encrypt.',
          ),
          findsOneWidget,
        );
        await tester.tap(find.byType(DropdownButtonFormField<AESKey>).first);
        await tester.pumpAndSettle();
        expect(
          find.text('Legacy Key (192-bit · decrypt-only)'),
          findsOneWidget,
        );

        // Management dialog subtitle also labels 192-bit as decrypt-only.
        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                body: AESKeyManagementDialog(primaryColor: Colors.blue),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.textContaining('192-bit (24 bytes · decrypt-only)'),
          findsOneWidget,
        );
      },
    );

    testWidgets('CreateAESKeyDialog shows decrypt-only note for pasted 192-bit key', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: CreateAESKeyDialog(
                primaryColor: Colors.blue,
                initialKey: generateRandomAesKey(length: 24),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.textContaining('AES-192 is decrypt-only'),
        findsOneWidget,
      );
    });
  });
}
