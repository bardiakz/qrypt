// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:qrypt/main.dart';
import 'package:qrypt/providers/aes_providers.dart';
import 'package:qrypt/providers/encryption_providers.dart';
import 'package:qrypt/services/aes/aes_key_storage_service.dart';
import 'package:qrypt/services/obfuscate.dart';
import 'package:qrypt_core/qrypt_core.dart';

void main() {
  setUpAll(() async {
    FlutterSecureStorage.setMockInitialValues({
      'disclaimer_accepted_v1': 'true',
    });
    await Obfuscate.setAllMaps();
    TagManager.initializeTags();
  });

  testWidgets('App launches and renders EncryptionPage smoke test', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const ProviderScope(child: MyApp()));
    await tester.pumpAndSettle();

    expect(find.byType(MyApp), findsOneWidget);
  });

  testWidgets(
    'tapping Encrypt without key prompts CreateAESKeyDialog and cancel leaves isProcessing false',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      FlutterSecureStorage.setMockInitialValues({
        'disclaimer_accepted_v1': 'true',
      });
      await tester.pumpWidget(const ProviderScope(child: MyApp()));
      await tester.pumpAndSettle();

      // Enter text into the first textfield
      await tester.enterText(
        find.byType(TextField).first,
        'Test Secret Message',
      );
      await tester.pumpAndSettle();

      // Tap Encrypt button
      final encryptButton = find.widgetWithText(ElevatedButton, 'Encrypt');
      await tester.tap(encryptButton);
      await tester.pumpAndSettle();

      // Key creation dialog should be presented
      expect(find.text('Save AES Key'), findsOneWidget);

      // Tap Cancel on the dialog
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      // Verify dialog is gone
      expect(find.text('Save AES Key'), findsNothing);

      // Verify not stuck in processing state
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(
        find.text('Encryption cancelled: AES key required.'),
        findsOneWidget,
      );
    },
  );

  testWidgets('rapid double-tap on Encrypt only prompts for key once', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    FlutterSecureStorage.setMockInitialValues({});
    await tester.pumpWidget(const ProviderScope(child: MyApp()));
    await tester.pumpAndSettle();

    // Enter text
    await tester.enterText(find.byType(TextField).first, 'Double tap test');
    await tester.pumpAndSettle();

    // Fire onPressed twice concurrently while key retrieval is in-flight
    final encryptButton = find.widgetWithText(ElevatedButton, 'Encrypt');
    final button = tester.widget<ElevatedButton>(encryptButton);
    button.onPressed?.call();
    button.onPressed?.call();
    await tester.pumpAndSettle();

    // Verify exactly one dialog is open
    expect(find.text('Save AES Key'), findsOneWidget);

    // Cancel and clean up
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
  });

  testWidgets(
    'picking a 192-bit key from Encrypt prompt shows SnackBar and leaves Encrypt selection unset',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      FlutterSecureStorage.setMockInitialValues({
        'disclaimer_accepted_v1': 'true',
      });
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
          child: const MyApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byType(TextField).first,
        'Test Secret Message',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(ElevatedButton, 'Encrypt'));
      await tester.pumpAndSettle();

      // Management dialog opens because a saved key exists; pick Legacy Key.
      expect(
        find.textContaining('192-bit (24 bytes · decrypt-only)'),
        findsOneWidget,
      );
      await tester.tap(find.text('Legacy Key'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'AES-192 key "Legacy Key" is decrypt-only and wasn\'t selected for encryption. Choose or create a 128-bit or 256-bit key.',
        ),
        findsOneWidget,
      );
      expect(container.read(selectedAESEncryptKeyProvider), isNull);
      expect(container.read(customEncryptAesKeyProvider), isEmpty);
    },
  );
}
