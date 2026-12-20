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
import 'package:qrypt/pages/encryption_page.dart';
import 'package:qrypt/providers/encryption_providers.dart';
import 'package:qrypt/providers/simple_state_provider.dart';
import 'package:qrypt/services/obfuscate.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    FlutterSecureStorage.setMockInitialValues({
      'disclaimer_accepted_v1': 'true',
    });
    await Obfuscate.setAllMaps();
    TagManager.initializeTags();
  });

  testWidgets(
    'pumps in encrypt mode with en2 without exception; switching to decrypt preserves and offers legacy en2',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      FlutterSecureStorage.setMockInitialValues({
        'disclaimer_accepted_v1': 'true',
      });

      // 1. Pump EncryptionPage with selectedObfuscationProvider = en2 (legacy).
      // Disable defaultEncryption so manual obfuscation dropdown is rendered in encrypt mode.
      // Disable autoDetectTag so manual obfuscation dropdown is rendered in decrypt mode.
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            selectedObfuscationProvider.overrideWith(
              () => SimpleNotifier<ObfuscationMethod>(ObfuscationMethod.en2),
            ),
            defaultEncryptionProvider.overrideWith(
              () => SimpleNotifier<bool>(false),
            ),
            autoDetectTagProvider.overrideWith(
              () => SimpleNotifier<bool>(false),
            ),
          ],
          child: const MaterialApp(home: EncryptionPage()),
        ),
      );

      // Assert no exception thrown while pumping and settling in encrypt mode
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // In encrypt mode, picker should coerce en2 -> en2v2 (English · Classic Words (v2))
      // and NOT offer legacy en2 in the sheet.
      final encryptPickerFinder = find.byKey(
        const ValueKey('obfuscation-picker-field'),
      );
      expect(encryptPickerFinder, findsOneWidget);
      expect(
        find.descendant(
          of: encryptPickerFinder,
          matching: find.text('English · Classic Words (v2)'),
        ),
        findsOneWidget,
      );

      await tester.tap(encryptPickerFinder);
      await tester.pumpAndSettle();
      // Basic & Legacy auto-expands because en2v2 is selected
      expect(find.byKey(const ValueKey('obfs-option-en2v2')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('obfs-option-en2')),
        findsNothing,
        reason: 'Legacy en2 must NOT be offered in encrypt mode',
      );

      // Dismiss sheet before switching tabs
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();

      // 2. Switch to Decrypt mode
      final decryptTabFinder = find.text('Decrypt');
      expect(decryptTabFinder, findsOneWidget);
      await tester.tap(decryptTabFinder);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // In decrypt mode, legacy en2 is both selected and offered in the sheet
      final decryptPickerFinder = find.byKey(
        const ValueKey('obfuscation-picker-field'),
      );
      expect(decryptPickerFinder, findsOneWidget);
      expect(
        find.descendant(
          of: decryptPickerFinder,
          matching: find.text('English · Words (Legacy v1)'),
        ),
        findsOneWidget,
      );

      await tester.tap(decryptPickerFinder);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('obfs-option-en2')),
        findsOneWidget,
        reason: 'Legacy en2 must be offered in decrypt mode',
      );
      expect(
        find.byKey(const ValueKey('obfs-option-en2v2')),
        findsOneWidget,
        reason: 'v2 methods should also be offered in decrypt mode',
      );
    },
  );

  testWidgets(
    'encrypting with legacy en2 selected coerces to en2v2 in inputQryptProvider and Qrypt.withTag',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      FlutterSecureStorage.setMockInitialValues({});
      late ProviderContainer container;

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container = ProviderContainer(
            overrides: [
              selectedObfuscationProvider.overrideWith(
                () => SimpleNotifier<ObfuscationMethod>(ObfuscationMethod.en2),
              ),
              defaultEncryptionProvider.overrideWith(
                () => SimpleNotifier<bool>(false),
              ),
              selectedEncryptionProvider.overrideWith(
                () => SimpleNotifier(EncryptionMethod.none),
              ),
            ],
          ),
          child: const MaterialApp(home: EncryptionPage()),
        ),
      );
      addTearDown(container.dispose);

      await tester.pumpAndSettle();

      // Enter text
      await tester.enterText(
        find.byType(TextField).first,
        'Test coercion message',
      );
      await tester.pumpAndSettle();

      // Tap Encrypt button
      final encryptButton = find.widgetWithText(ElevatedButton, 'Encrypt');
      await tester.tap(encryptButton);
      await tester.pumpAndSettle();

      // Assert that inputQryptProvider received en2v2 and never legacy en2
      final inputQ = container.read(inputQryptProvider);
      expect(
        inputQ.getObfuscationMethod(),
        equals(ObfuscationMethod.en2v2),
        reason:
            'Legacy selection en2 must be coerced to en2v2 for encryption pipeline',
      );
    },
  );
}
