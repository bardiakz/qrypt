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
import 'package:qrypt/pages/widgets/Dropdown_button_forms.dart';
import 'package:qrypt/providers/encryption_providers.dart';
import 'package:qrypt/providers/simple_state_provider.dart';
import 'package:qrypt/services/obfuscate.dart';
import 'package:qrypt/services/obfuscation/obfuscation_method_ui.dart';
import 'package:qrypt_core/qrypt_core.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    FlutterSecureStorage.setMockInitialValues({});
    await Obfuscate.setAllMaps();
    TagManager.initializeTags();
  });

  Widget buildHarness({
    required ProviderContainer container,
    bool isDecryptMode = false,
  }) {
    return UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: Consumer(
              builder: (context, ref, _) {
                final selected = ref.watch(selectedObfuscationProvider);
                return ObfsDropdownButtonForm(
                  selectedObfuscation: selected,
                  primaryColor: Colors.blue,
                  isDecryptMode: isDecryptMode,
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  test(
    'every ObfuscationMethod has UI metadata and appears in category order',
    () {
      final ordered = obfuscationCategoryOrder.values.expand((v) => v).toSet();
      expect(ordered, equals(ObfuscationMethod.values.toSet()));

      for (final method in ObfuscationMethod.values) {
        final info = obfuscationMethodUiInfo(method);
        expect(info.title, isNotEmpty);
        expect(info.shortLabel, isNotEmpty);
        expect(info.subtitle, isNotEmpty);
        if (method == ObfuscationMethod.custom ||
            method == ObfuscationMethod.none) {
          expect(buildObfuscationPreview(method), isNull);
        } else {
          final preview = buildObfuscationPreview(method);
          expect(
            preview,
            isNotNull,
            reason: 'Expected preview for ${method.name}',
          );
          expect(preview, isNotEmpty);
        }
      }
    },
  );

  testWidgets('switches Language tabs, renders previews, and selects en2v3', (
    tester,
  ) async {
    final container = ProviderContainer(
      overrides: [
        selectedObfuscationProvider.overrideWith(
          () => SimpleNotifier<ObfuscationMethod>(ObfuscationMethod.en2v3),
        ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(buildHarness(container: container));
    expect(find.text('English · Compact Words'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('obfuscation-picker-field')));
    await tester.pumpAndSettle();

    // English tab active by default with Recommended badge & collapsed Basic & Legacy
    expect(find.text('Recommended'), findsOneWidget);
    expect(find.byKey(const ValueKey('obfs-option-en2v3')), findsOneWidget);
    expect(find.byKey(const ValueKey('obfs-option-en3')), findsOneWidget);
    expect(find.byKey(const ValueKey('obfs-option-en1v2')), findsOneWidget);
    expect(find.byKey(const ValueKey('obfs-option-en2v2')), findsNothing);

    // Switch to Persian tab
    await tester.tap(find.text('Persian'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('obfs-option-fa2v3')), findsOneWidget);
    expect(find.byKey(const ValueKey('obfs-option-fa3')), findsOneWidget);
    expect(find.byKey(const ValueKey('obfs-option-fa1v2')), findsOneWidget);

    // Switch to Other tab and select Custom Profile
    await tester.tap(find.text('Other'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('obfs-option-custom')), findsOneWidget);
    expect(find.byKey(const ValueKey('obfs-option-none')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('obfs-option-custom')));
    await tester.pumpAndSettle();

    expect(
      container.read(selectedObfuscationProvider),
      ObfuscationMethod.custom,
    );
    expect(find.text('Custom Profile'), findsOneWidget);
  });

  testWidgets(
    'fits cleanly on narrow 360px screen and opens Basic & Legacy on demand',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer(
        overrides: [
          selectedObfuscationProvider.overrideWith(
            () => SimpleNotifier<ObfuscationMethod>(ObfuscationMethod.en2v3),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(buildHarness(container: container));
      await tester.tap(find.byKey(const ValueKey('obfuscation-picker-field')));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Basic & Legacy'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('obfs-option-en2v2')), findsOneWidget);
      expect(find.byKey(const ValueKey('obfs-option-b64')), findsOneWidget);
      expect(find.byKey(const ValueKey('obfs-option-rot13')), findsOneWidget);
      expect(find.byKey(const ValueKey('obfs-option-xor')), findsOneWidget);
      expect(find.byKey(const ValueKey('obfs-option-en2')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
