// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:qrypt/pages/encryption_page.dart';
import 'package:qrypt/pages/settings_page.dart';
import 'package:qrypt/providers/resource_providers.dart';
import 'package:qrypt/services/obfuscate.dart';
import 'package:qrypt/services/settings/app_data_reset_service.dart';
import 'package:qrypt/services/settings/settings_storage_service.dart';
import 'package:qrypt/services/storage/key_value_store.dart';
import 'package:qrypt_core/qrypt_core.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await Obfuscate.setAllMaps();
    TagManager.initializeTags();
  });

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({
      'disclaimer_accepted_v1': 'true',
    });
    PackageInfo.setMockInitialValues(
      appName: 'Qrypt',
      packageName: 'com.example.qrypt',
      version: '5.15.0',
      buildNumber: '40',
      buildSignature: '',
    );
    QryptStorageRegistry.setDefaultStore(InMemoryKeyValueStore());
  });

  tearDown(() {
    QryptStorageRegistry.setDefaultStore(null);
  });

  testWidgets(
    'full-screen swipe switches modes when enabled and restricts to header when off',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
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

      expect(container.read(fullScreenSwipeProvider), isTrue);
      expect(container.read(appModeProvider), equals(AppMode.encrypt));

      // Swipe left in the lower body area switches to Decrypt when enabled.
      await tester.fling(find.byType(ListView), const Offset(-300, 0), 1000);
      await tester.pumpAndSettle();
      expect(container.read(appModeProvider), equals(AppMode.decrypt));

      // Disable full-screen swipe and confirm body swipe no longer switches mode.
      await container.read(fullScreenSwipeProvider.notifier).setEnabled(false);
      await tester.pumpAndSettle();

      await tester.fling(find.byType(ListView), const Offset(300, 0), 1000);
      await tester.pumpAndSettle();
      expect(container.read(appModeProvider), equals(AppMode.decrypt));

      // Swiping on the top header bar still switches back to Encrypt.
      await tester.flingFrom(const Offset(100, 40), const Offset(300, 0), 1000);
      await tester.pumpAndSettle();
      expect(container.read(appModeProvider), equals(AppMode.encrypt));
    },
  );

  testWidgets('SettingsPage toggles Full-Screen Swipe', (tester) async {
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final store = InMemoryKeyValueStore();
    QryptStorageRegistry.setDefaultStore(store);

    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: SettingsPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Full-Screen Swipe'), findsOneWidget);
    await tester.tap(find.text('Full-Screen Swipe'));
    await tester.pumpAndSettle();

    expect(container.read(fullScreenSwipeProvider), isFalse);
    expect(
      await SettingsStorageService.isFullScreenSwipeEnabled(store: store),
      isFalse,
    );
  });

  test('full-screen swipe defaults On on mobile and Off on desktop', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    expect(
      await SettingsStorageService.isFullScreenSwipeEnabled(
        store: InMemoryKeyValueStore(),
      ),
      isTrue,
    );

    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    expect(
      await SettingsStorageService.isFullScreenSwipeEnabled(
        store: InMemoryKeyValueStore(),
      ),
      isFalse,
    );
  });

  test('clearAllData resets Full-Screen Swipe back to default on', () async {
    final store = InMemoryKeyValueStore();
    QryptStorageRegistry.setDefaultStore(store);
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await container.read(fullScreenSwipeProvider.notifier).setEnabled(false);
    expect(
      await SettingsStorageService.isFullScreenSwipeEnabled(store: store),
      isFalse,
    );

    await AppDataResetService.instance.clearAllData(container);
    expect(
      await SettingsStorageService.isFullScreenSwipeEnabled(store: store),
      isTrue,
    );
    expect(container.read(fullScreenSwipeProvider), isTrue);
  });
}
