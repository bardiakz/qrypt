// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obfuscate/obfuscate.dart' as obfs;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:qrypt/pages/settings_page.dart';
import 'package:qrypt/pages/widgets/Dropdown_button_forms.dart';
import 'package:qrypt/pages/widgets/custom_map_picker_dialog.dart';
import 'package:qrypt/providers/encryption_providers.dart';
import 'package:qrypt/services/encryption_coordinator.dart';
import 'package:qrypt/services/obfuscate.dart';
import 'package:qrypt/services/obfuscation/custom_map_storage_service.dart';
import 'package:qrypt/services/secure_storage_config.dart';
import 'package:qrypt_core/qrypt_core.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const storageKey = 'custom_v2_obfuscation_profiles';
  const testAesKey = '0123456789abcdef0123456789abcdef';

  setUpAll(() async {
    FlutterSecureStorage.setMockInitialValues({});
    PackageInfo.setMockInitialValues(
      appName: 'Qrypt',
      packageName: 'com.example.qrypt',
      version: '5.11.0',
      buildNumber: '35',
      buildSignature: '',
    );
    await Obfuscate.setAllMaps();
    TagManager.initializeTags();
  });

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    await CustomMapStorageService.instance.loadAll();
  });

  obfs.SlotSeed freshSeed(String poolId) {
    final pool = SlotPoolRegistry.byId(poolId)!;
    return obfs.SlotSeed.generate(pool: pool, revision: pool.latestRevision);
  }

  group('CustomMapStorageService slot & forward-safety', () {
    test('saves, deduplicates, exports, and imports SlotSeedPayload', () async {
      final seed = freshSeed('en-s1');
      final p1 = await CustomMapStorageService.instance.saveSlotProfile(
        name: 'Default EN3',
        seed: seed,
      );

      // Identical content rejected.
      await expectLater(
        () => CustomMapStorageService.instance.saveSlotProfile(
          name: 'Dup EN3',
          seed: seed,
        ),
        throwsStateError,
      );

      // Same seed with distinct custom templates is NOT a duplicate.
      final p2 = await CustomMapStorageService.instance.saveSlotProfile(
        name: 'Custom Template EN3',
        seed: seed,
        customTemplates: const ['One {0} {1} {2} a {3}.'],
      );

      expect(
        CustomMapStorageService.instance.exportShareableSeed(p1),
        equals(seed.encode()),
      );
      expect(CustomMapStorageService.instance.exportShareableSeed(p2), isNull);

      final v2Json = CustomMapStorageService.instance.exportMap(p2);
      final bareSeed = seed.encode();
      final v2Map = V2MapGenerator.generate('latin');
      final p3 = await CustomMapStorageService.instance.saveMap(
        name: 'Classic Latin',
        map: v2Map,
      );
      expect(CustomMapStorageService.instance.exportShareableSeed(p3), isNull);

      final bundleJson = await CustomMapStorageService.instance.exportAllMaps();

      // Clear storage and re-import all 4 shapes.
      await CustomMapStorageService.instance.deleteMap(p1.id);
      await CustomMapStorageService.instance.deleteMap(p2.id);
      await CustomMapStorageService.instance.deleteMap(p3.id);
      expect(CustomMapStorageService.instance.profiles, isEmpty);

      final impBare = await CustomMapStorageService.instance.importMap(
        bareSeed,
      );
      expect(impBare.isSlotSeed, isTrue);
      expect((impBare.payload as SlotSeedPayload).customTemplates, isNull);

      final impV2Json = await CustomMapStorageService.instance.importMap(
        v2Json,
      );
      expect(impV2Json.name, equals('Custom Template EN3'));
      expect(
        (impV2Json.payload as SlotSeedPayload).customTemplates,
        equals(const ['One {0} {1} {2} a {3}.']),
      );

      final impBundleSingle = await CustomMapStorageService.instance.importMap(
        CustomMapStorageService.instance.exportMap(p3),
      );
      expect(impBundleSingle.isV2Map, isTrue);

      await CustomMapStorageService.instance.deleteMap(impBare.id);
      await CustomMapStorageService.instance.deleteMap(impV2Json.id);
      await CustomMapStorageService.instance.deleteMap(impBundleSingle.id);

      // Inject an unsupported entry into a mixed bundle and verify importAllMaps skips it.
      final bundle = Map<String, dynamic>.from(jsonDecode(bundleJson) as Map);
      final maps = List<dynamic>.from(bundle['maps'] as List)
        ..add({'v': 99, 'k': 'future_codec', 'n': 'Future'});
      bundle['maps'] = maps;

      final importedAll = await CustomMapStorageService.instance.importAllMaps(
        jsonEncode(bundle),
      );
      expect(importedAll, hasLength(3));
      expect(importedAll.where((p) => p.isSlotSeed), hasLength(2));
      expect(importedAll.where((p) => p.isV2Map), hasLength(1));

      // importAllMaps also accepts bare obfslot: seed directly.
      final anotherSeed = freshSeed('fa-w1');
      final impAllBare = await CustomMapStorageService.instance.importAllMaps(
        anotherSeed.encode(),
      );
      expect(impAllBare, hasLength(1));
      expect(impAllBare.first.isSlotSeed, isTrue);
    });

    test(
      'migrates legacy v2 maps without kind and preserves unsupported entries verbatim',
      () async {
        final legacyMap = V2MapGenerator.generate('latin');
        final futureRecord = {
          'id': 'future-1',
          'kind': 'markov_v9',
          'name': 'Future Profile',
          'customField': {
            'nested': [1, 2, 3],
          },
          'createdAt': '2026-01-01T00:00:00.000Z',
        };
        final futureSeedRecord = {
          'id': 'future-seed-1',
          'kind': 'slot_seed',
          'name': 'Future Seed',
          'seed': 'obfslot:v9:en-s1:r1:APJXy6oT43SKY_tasNbbKQ',
          'createdAt': '2026-01-02T00:00:00.000Z',
        };
        final legacyRecord = {
          'id': 'legacy-1',
          'name': 'Legacy Latin',
          'map': legacyMap,
          'poolsVersion': kV2PoolsVersion,
          'createdAt': '2025-12-01T00:00:00.000Z',
        };
        await qryptSecureStorage.write(
          key: storageKey,
          value: jsonEncode([legacyRecord, futureRecord, futureSeedRecord]),
        );

        final loaded = await CustomMapStorageService.instance.loadAll();
        expect(loaded, hasLength(3));
        expect(loaded[0].isV2Map, isTrue);
        expect(loaded[1].isSupported, isFalse);
        expect(loaded[2].isSupported, isFalse);

        // exportMap fails loudly on unsupported; exportAllMaps skips them.
        expect(
          () => CustomMapStorageService.instance.exportMap(loaded[1]),
          throwsUnsupportedError,
        );
        final exported =
            jsonDecode(await CustomMapStorageService.instance.exportAllMaps())
                as Map<String, dynamic>;
        expect((exported['maps'] as List), hasLength(1));

        // Save a new slot profile and delete the legacy one; future records persist verbatim.
        final newSlot = await CustomMapStorageService.instance.saveSlotProfile(
          name: 'New FA3',
          seed: freshSeed('fa-s1'),
        );
        await CustomMapStorageService.instance.deleteMap('legacy-1');

        final rawAfter =
            jsonDecode((await qryptSecureStorage.read(key: storageKey))!)
                as List<dynamic>;
        expect(rawAfter, hasLength(3));
        expect(rawAfter[0], equals(futureRecord));
        expect(rawAfter[1], equals(futureSeedRecord));
        expect((rawAfter[2] as Map)['id'], equals(newSlot.id));
      },
    );
  });

  group('EncryptionCoordinator built-in & custom slot roundtrips', () {
    test('encrypts and auto-decrypts all 4 built-in slot methods', () async {
      final coordinator = EncryptionCoordinator();
      for (final method in const [
        ObfuscationMethod.en2v3,
        ObfuscationMethod.fa2v3,
        ObfuscationMethod.en3,
        ObfuscationMethod.fa3,
      ]) {
        const msg = 'Slot roundtrip hello پیام فارسی';
        final encPayload = coordinator.buildEncryptPayload(
          EncryptPayloadRequest(
            inputText: msg,
            defaultEncryption: false,
            selectedEncryption: EncryptionMethod.aesGcm,
            selectedObfuscation: method,
            selectedCompression: CompressionMethod.gZip,
            selectedSign: SignMethod.none,
            useTagManually: true,
            aesKeyToUse: testAesKey,
          ),
        );
        final encRes = await coordinator.executeEncrypt(
          encPayload,
          captureKemSharedSecret: false,
        );
        final decPayload = coordinator.buildDecryptPayload(
          DecryptPayloadRequest(
            ciphertext: encRes.processed.text,
            autoDetectTag: true,
            selectedEncryption: EncryptionMethod.none,
            selectedObfuscation: ObfuscationMethod.none,
            selectedCompression: CompressionMethod.none,
            selectedSign: SignMethod.none,
            aesKeyToUse: testAesKey,
          ),
        );
        final decRes = await coordinator.executeDecrypt(
          decPayload,
          useTag: true,
          promptDelegate: const HeadlessPipelinePromptDelegate(),
        );
        expect(decRes.processed.text, equals(msg), reason: method.name);
        expect(decRes.summary.obfuscation, equals(method));
      }
    });

    test(
      'encrypts and decrypts custom SlotSeedPayload (default & custom templates)',
      () async {
        final coordinator = EncryptionCoordinator();
        final pDefault = await CustomMapStorageService.instance.saveSlotProfile(
          name: 'Coord Default',
          seed: freshSeed('en-w1'),
        );
        final pCustom = await CustomMapStorageService.instance.saveSlotProfile(
          name: 'Coord Custom',
          seed: freshSeed('en-s1'),
          customTemplates: const [
            'Our {0} {1} {2} this {3}.',
            'Maybe a {0} {1} {2} that {3}.',
          ],
        );

        for (final profile in [pDefault, pCustom]) {
          const msg = 'Custom slot payload check';
          final encPayload = coordinator.buildEncryptPayload(
            EncryptPayloadRequest(
              inputText: msg,
              defaultEncryption: false,
              selectedEncryption: EncryptionMethod.aesGcm,
              selectedObfuscation: ObfuscationMethod.custom,
              selectedCompression: CompressionMethod.none,
              selectedSign: SignMethod.none,
              useTagManually: true,
              aesKeyToUse: testAesKey,
              selectedCustomMap: profile,
            ),
          );
          expect(encPayload.customProfile, equals(profile));
          final encRes = await coordinator.executeEncrypt(
            encPayload,
            captureKemSharedSecret: false,
          );

          final decPayload = coordinator.buildDecryptPayload(
            DecryptPayloadRequest(
              ciphertext: encRes.processed.text,
              autoDetectTag: true,
              selectedEncryption: EncryptionMethod.none,
              selectedObfuscation: ObfuscationMethod.none,
              selectedCompression: CompressionMethod.none,
              selectedSign: SignMethod.none,
              aesKeyToUse: testAesKey,
            ),
          );
          final decRes = await coordinator.executeDecrypt(
            decPayload,
            useTag: true,
            promptDelegate: const HeadlessPipelinePromptDelegate(),
          );
          expect(decRes.processed.text, equals(msg), reason: profile.name);
        }
      },
    );

    test(
      'rejects UnsupportedCustomPayload in encrypt and decrypt builders',
      () {
        final coordinator = EncryptionCoordinator();
        final unsupported = CustomObfuscationProfile.fromPayload(
          name: 'Future',
          payload: UnsupportedCustomPayload(
            kind: 'future_v9',
            rawJson: const {'id': 'f', 'kind': 'future_v9'},
            reason: 'Unsupported',
          ),
        );

        expect(
          () => coordinator.buildEncryptPayload(
            EncryptPayloadRequest(
              inputText: 'hello',
              defaultEncryption: false,
              selectedEncryption: EncryptionMethod.none,
              selectedObfuscation: ObfuscationMethod.custom,
              selectedCompression: CompressionMethod.none,
              selectedSign: SignMethod.none,
              useTagManually: true,
              selectedCustomMap: unsupported,
            ),
          ),
          throwsA(isA<Exception>()),
        );

        expect(
          () => coordinator.buildDecryptPayload(
            DecryptPayloadRequest(
              ciphertext: 'hello',
              autoDetectTag: false,
              selectedEncryption: EncryptionMethod.none,
              selectedObfuscation: ObfuscationMethod.custom,
              selectedCompression: CompressionMethod.none,
              selectedSign: SignMethod.none,
              selectedCustomMap: unsupported,
            ),
          ),
          throwsA(isA<Exception>()),
        );
      },
    );
  });

  group('Custom slot profile UI widgets', () {
    testWidgets(
      'GenerateRandomMapDialog defaults to Slot Seed and validates custom templates',
      (tester) async {
        tester.view.physicalSize = const Size(900, 2200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          const ProviderScope(child: MaterialApp(home: SettingsPage())),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Generate Random Map'));
        await tester.pumpAndSettle();

        expect(find.text('Slot Pool'), findsOneWidget);
        expect(find.text('Sample preview'), findsOneWidget);

        await tester.tap(find.text('Custom Sentence Structures (Advanced)'));
        await tester.pumpAndSettle();

        // Invalid custom template disables save and displays inline error.
        final templateField = find.byType(TextField).last;
        await tester.enterText(templateField, 'Missing slots {2} {0}');
        await tester.pumpAndSettle();

        final saveBtn = tester.widget<ElevatedButton>(
          find.widgetWithText(ElevatedButton, 'Generate & Save'),
        );
        expect(saveBtn.onPressed, isNull);

        // Valid custom template re-enables save and saves SlotSeedPayload.
        await tester.enterText(templateField, 'Our {0} {1} {2} one {3}.');
        await tester.pumpAndSettle();

        await tester.tap(
          find.widgetWithText(ElevatedButton, 'Generate & Save'),
        );
        await tester.pumpAndSettle();

        final saved = CustomMapStorageService.instance.profiles;
        expect(saved, hasLength(1));
        expect(saved.first.isSlotSeed, isTrue);
        expect(find.textContaining('Custom templates'), findsOneWidget);
      },
    );

    testWidgets('Settings gates unsupported entries and copies bare seed', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(900, 2200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await qryptSecureStorage.write(
        key: storageKey,
        value: jsonEncode([
          {
            'id': 'u1',
            'kind': 'future_v9',
            'name': 'Future Only',
            'createdAt': '2026-01-01T00:00:00.000Z',
          },
        ]),
      );

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(home: SettingsPage(key: ValueKey('before-save'))),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Future Only'), findsOneWidget);
      expect(find.textContaining('Requires app update'), findsOneWidget);
      expect(find.text('Export All'), findsNothing);
      final qrBtn = tester.widget<IconButton>(
        find.widgetWithIcon(IconButton, Icons.qr_code_2),
      );
      expect(qrBtn.onPressed, isNull);

      // Adding a bare-seed slot profile shows Copy short seed button & Export All.
      await CustomMapStorageService.instance.saveSlotProfile(
        name: 'Bare EN2',
        seed: freshSeed('en-w1'),
      );
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(home: SettingsPage(key: ValueKey('after-save'))),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byTooltip('Copy short seed'), findsOneWidget);
      expect(find.text('Export All'), findsOneWidget);
    });

    testWidgets(
      'CustomMapDropdownButtonForm handles unsupported-only and mixed lists',
      (tester) async {
        await qryptSecureStorage.write(
          key: storageKey,
          value: jsonEncode([
            {
              'id': 'u1',
              'kind': 'future_v9',
              'name': 'Future Only',
              'createdAt': '2026-01-01T00:00:00.000Z',
            },
          ]),
        );
        await CustomMapStorageService.instance.loadAll();

        late ProviderContainer container;
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container = ProviderContainer(),
            child: const MaterialApp(
              home: Scaffold(
                body: CustomMapDropdownButtonForm(primaryColor: Colors.blue),
              ),
            ),
          ),
        );
        addTearDown(container.dispose);
        await tester.pumpAndSettle();

        expect(
          find.text('No Compatible Custom Maps — Create or Import'),
          findsOneWidget,
        );
        expect(container.read(selectedCustomMapProvider), isNull);

        // Now add a supported slot profile and rebuild: auto-selects supported profile.
        final slot = await CustomMapStorageService.instance.saveSlotProfile(
          name: 'Valid Slot',
          seed: freshSeed('en-s1'),
        );
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: Scaffold(
                body: CustomMapDropdownButtonForm(primaryColor: Colors.blue),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(container.read(selectedCustomMapProvider), equals(slot));
        expect(find.text('Valid Slot'), findsOneWidget);
        expect(find.text('EN3 Sentences'), findsOneWidget);
      },
    );

    testWidgets(
      'CustomMapPickerDialog disables unsupported entries and imports bare seed',
      (tester) async {
        tester.view.physicalSize = const Size(900, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await qryptSecureStorage.write(
          key: storageKey,
          value: jsonEncode([
            {
              'id': 'u1',
              'kind': 'future_v9',
              'name': 'Future Picker Entry',
              'createdAt': '2026-01-01T00:00:00.000Z',
            },
          ]),
        );

        await CustomMapStorageService.instance.loadAll();

        late BuildContext ctx;
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) {
                ctx = context;
                return const Scaffold(body: Text('Home'));
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        showCustomMapPickerDialog(ctx);
        await tester.pumpAndSettle();

        final tile = tester.widget<ListTile>(
          find.widgetWithText(ListTile, 'Future Picker Entry'),
        );
        expect(tile.enabled, isFalse);

        await tester.tap(find.text('Import New Map'));
        await tester.pumpAndSettle();

        final seed = freshSeed('fa-s1');
        await tester.enterText(find.byType(TextField), seed.encode());
        await tester.pumpAndSettle();
        await tester.tap(find.text('Import & Use'));
        await tester.pumpAndSettle();

        expect(
          CustomMapStorageService.instance.profiles.any((p) => p.isSlotSeed),
          isTrue,
        );
      },
    );
  });
}
