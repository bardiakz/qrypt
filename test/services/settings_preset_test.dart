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
import 'package:package_info_plus/package_info_plus.dart';
import 'package:qrypt/services/settings/encrypt_preset.dart';
import 'package:qrypt/pages/encryption_page.dart';
import 'package:qrypt/pages/settings_page.dart';
import 'package:qrypt/providers/encryption_providers.dart';
import 'package:qrypt/providers/resource_providers.dart';
import 'package:qrypt/providers/simple_state_provider.dart';
import 'package:qrypt/services/encryption_coordinator.dart';
import 'package:qrypt/services/obfuscate.dart';
import 'package:qrypt/services/settings/app_data_reset_service.dart';
import 'package:qrypt/services/settings/decrypt_preset.dart';
import 'package:qrypt/services/settings/settings_storage_service.dart';
import 'package:qrypt/services/storage/key_value_store.dart';
import 'package:qrypt_core/qrypt_core.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    FlutterSecureStorage.setMockInitialValues({});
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
      version: '5.14.1',
      buildNumber: '39',
      buildSignature: '',
    );
    QryptStorageRegistry.setDefaultStore(InMemoryKeyValueStore());
  });

  tearDown(() {
    QryptStorageRegistry.setDefaultStore(null);
  });

  group('EncryptPreset model invariants', () {
    test('built-in default formats identically to legacy subtitle', () {
      expect(
        EncryptPreset.builtInDefault.formatSubtitle(),
        equals('AES-GCM • GZip • EN2 (v2) • Tag'),
      );
      expect(EncryptPreset.builtInDefault.isBuiltInDefault, isTrue);
      expect(
        EncryptPreset.builtInDefault.isUnencryptedOrUnauthenticated,
        isFalse,
      );
    });

    test(
      'normalizes mlKem compression, rsaSign, v1 obfuscation, and custom IDs',
      () {
        final mlKem = EncryptPreset(
          encryption: EncryptionMethod.mlKem,
          compression: CompressionMethod.brotli,
          sign: SignMethod.none,
          obfuscation: ObfuscationMethod.en2,
          useTag: true,
        );
        expect(mlKem.compression, equals(CompressionMethod.none));
        expect(mlKem.obfuscation, equals(ObfuscationMethod.en2v2));

        final legacyRsaSign = EncryptPreset(
          encryption: EncryptionMethod.rsaSign,
          compression: CompressionMethod.gZip,
          sign: SignMethod.none,
          obfuscation: ObfuscationMethod.b64,
          customProfileId: 'ignored-when-not-custom',
          useTag: false,
        );
        expect(legacyRsaSign.encryption, equals(EncryptionMethod.aesGcm));
        expect(legacyRsaSign.customProfileId, isNull);

        final customMissingId = EncryptPreset(
          encryption: EncryptionMethod.aesGcm,
          compression: CompressionMethod.gZip,
          sign: SignMethod.none,
          obfuscation: ObfuscationMethod.custom,
          useTag: true,
        );
        expect(customMissingId.obfuscation, equals(ObfuscationMethod.en2v2));
      },
    );

    test('flags unencrypted and unsigned unauthenticated AES presets', () {
      expect(
        EncryptPreset(
          encryption: EncryptionMethod.none,
          compression: CompressionMethod.none,
          sign: SignMethod.none,
          obfuscation: ObfuscationMethod.b64,
          useTag: true,
        ).isUnencryptedOrUnauthenticated,
        isTrue,
      );
      expect(
        EncryptPreset(
          encryption: EncryptionMethod.aesCbc,
          compression: CompressionMethod.gZip,
          sign: SignMethod.none,
          obfuscation: ObfuscationMethod.b64,
          useTag: true,
        ).isUnencryptedOrUnauthenticated,
        isTrue,
      );
      expect(
        EncryptPreset(
          encryption: EncryptionMethod.aesCbc,
          compression: CompressionMethod.gZip,
          sign: SignMethod.rsaPss,
          obfuscation: ObfuscationMethod.b64,
          useTag: true,
        ).isUnencryptedOrUnauthenticated,
        isFalse,
      );
    });

    test('JSON round-trips v1 and rejects unknown schema versions', () {
      final preset = EncryptPreset(
        encryption: EncryptionMethod.aesGcm,
        compression: CompressionMethod.zstd,
        sign: SignMethod.mlDsa,
        obfuscation: ObfuscationMethod.custom,
        customProfileId: 'prof-123',
        useTag: false,
      );
      final encoded = preset.toJson();
      expect(encoded['v'], equals(1));
      expect(EncryptPreset.fromJson(encoded), equals(preset));
      expect(EncryptPreset.fromJson({...encoded, 'v': 2}), isNull);
    });

    test(
      'falls back to defaultMethod when custom profile is deleted or unsupported',
      () {
        final unsupported = CustomObfuscationProfile.fromStorageJson({
          'id': 'future-1',
          'kind': 'future_codec',
          'name': 'Future',
        })!;
        final preset = EncryptPreset(
          encryption: EncryptionMethod.aesGcm,
          compression: CompressionMethod.gZip,
          sign: SignMethod.none,
          obfuscation: ObfuscationMethod.custom,
          customProfileId: 'future-1',
          useTag: true,
        );
        final resolved = preset.resolveAgainstProfiles([unsupported]);
        expect(resolved.obfuscation, equals(ObfuscationService.defaultMethod));
        expect(resolved.customProfileId, isNull);
      },
    );
  });

  group('SettingsStorageService atomic preset & remember-last-used', () {
    test(
      'migrates legacy individual keys with gZip fallback and resets cleanly',
      () async {
        final store = InMemoryKeyValueStore({
          'default_encryption_method': 'aesGcm',
          'default_obfuscation_method': 'b64',
        });
        final migrated = await SettingsStorageService.getDefaultPreset(
          store: store,
        );
        expect(migrated.encryption, equals(EncryptionMethod.aesGcm));
        expect(migrated.compression, equals(CompressionMethod.gZip));
        expect(migrated.obfuscation, equals(ObfuscationMethod.b64));
        expect(migrated.useTag, isTrue);

        await SettingsStorageService.resetDefaultPreset(store: store);
        expect(
          await SettingsStorageService.getDefaultPreset(store: store),
          equals(EncryptPreset.builtInDefault),
        );
        expect(store.snapshot(), isEmpty);
      },
    );

    test(
      'falls back to built-in default on corrupt JSON and clears snapshot when remember disabled',
      () async {
        final store = InMemoryKeyValueStore({
          'default_encrypt_preset_v1': '{not-json',
        });
        expect(
          await SettingsStorageService.getDefaultPreset(store: store),
          equals(EncryptPreset.builtInDefault),
        );

        expect(
          await SettingsStorageService.getRememberLastUsedOptions(store: store),
          isFalse,
        );
        await SettingsStorageService.setRememberLastUsedOptions(
          true,
          store: store,
        );
        final lastUsed = LastUsedEncryptOptions(
          defaultEncryption: false,
          options: EncryptPreset(
            encryption: EncryptionMethod.aesGcm,
            compression: CompressionMethod.brotli,
            sign: SignMethod.none,
            obfuscation: ObfuscationMethod.xor,
            useTag: false,
          ),
        );
        await SettingsStorageService.saveLastUsedEncryptOptions(
          lastUsed,
          store: store,
        );
        expect(
          await SettingsStorageService.getLastUsedEncryptOptions(store: store),
          equals(lastUsed),
        );

        await SettingsStorageService.setRememberLastUsedOptions(
          false,
          store: store,
        );
        expect(
          await SettingsStorageService.getLastUsedEncryptOptions(store: store),
          isNull,
        );
      },
    );

    test(
      'StartupEncryptState prefers last-used only when remember is enabled',
      () {
        final customDefault = EncryptPreset(
          encryption: EncryptionMethod.aesGcm,
          compression: CompressionMethod.brotli,
          sign: SignMethod.none,
          obfuscation: ObfuscationMethod.b64,
          useTag: true,
        );
        final lastUsed = LastUsedEncryptOptions(
          defaultEncryption: false,
          options: EncryptPreset(
            encryption: EncryptionMethod.aesGcm,
            compression: CompressionMethod.lZ4,
            sign: SignMethod.none,
            obfuscation: ObfuscationMethod.rot13,
            useTag: false,
          ),
        );

        final offState = StartupEncryptState.resolve(
          defaultPreset: customDefault,
          rememberLastUsedOptions: false,
          lastUsed: lastUsed,
          profiles: const [],
        );
        expect(offState.defaultEncryption, isTrue);
        expect(offState.activeOptions, equals(customDefault));

        final onState = StartupEncryptState.resolve(
          defaultPreset: customDefault,
          rememberLastUsedOptions: true,
          lastUsed: lastUsed,
          profiles: const [],
        );
        expect(onState.defaultEncryption, isFalse);
        expect(onState.activeOptions, equals(lastUsed.options));
      },
    );

    test(
      'buildEncryptPayload honors saved defaultPreset when defaultEncryption is true',
      () {
        final coordinator = EncryptionCoordinator();
        final customDefault = EncryptPreset(
          encryption: EncryptionMethod.aesGcm,
          compression: CompressionMethod.brotli,
          sign: SignMethod.none,
          obfuscation: ObfuscationMethod.b64,
          useTag: false,
        );
        final payload = coordinator.buildEncryptPayload(
          EncryptPayloadRequest(
            inputText: 'compact test',
            defaultEncryption: true,
            defaultPreset: customDefault,
            selectedEncryption: EncryptionMethod.none,
            selectedObfuscation: ObfuscationMethod.en2v2,
            selectedCompression: CompressionMethod.none,
            selectedSign: SignMethod.none,
            useTagManually: true,
            aesKeyToUse: generateRandomAesKey(),
          ),
        );
        expect(payload.encryption, equals(EncryptionMethod.aesGcm));
        expect(payload.compression, equals(CompressionMethod.brotli));
        expect(payload.obfuscation, equals(ObfuscationMethod.b64));
        expect(payload.useTag, isFalse);
      },
    );

    test(
      'AppDataResetService.clearAllData resets default preset and remember toggle',
      () async {
        final store = InMemoryKeyValueStore();
        QryptStorageRegistry.setDefaultStore(store);
        final container = ProviderContainer();
        addTearDown(container.dispose);

        await container
            .read(defaultPresetProvider.notifier)
            .savePreset(
              EncryptPreset(
                encryption: EncryptionMethod.aesGcm,
                compression: CompressionMethod.zstd,
                sign: SignMethod.none,
                obfuscation: ObfuscationMethod.b64,
                useTag: false,
              ),
            );
        await container
            .read(rememberLastUsedOptionsProvider.notifier)
            .setEnabled(true);
        expect(container.read(rememberLastUsedOptionsProvider), isTrue);

        await AppDataResetService.instance.clearAllData(container);
        expect(store.snapshot(), isEmpty);
        // Allow invalidated notifiers to reload from empty storage.
        expect(
          container.read(defaultPresetProvider),
          equals(EncryptPreset.builtInDefault),
        );
        expect(container.read(rememberLastUsedOptionsProvider), isFalse);
        await Future<void>.delayed(Duration.zero);
        expect(
          container.read(defaultPresetProvider),
          equals(EncryptPreset.builtInDefault),
        );
        expect(container.read(rememberLastUsedOptionsProvider), isFalse);
        expect(container.read(defaultEncryptionProvider), isTrue);
        expect(
          container.read(selectedObfuscationProvider),
          equals(ObfuscationService.defaultMethod),
        );
      },
    );

    test('JSON serialization contains no secret keys', () {
      final preset = EncryptPreset(
        encryption: EncryptionMethod.aesGcm,
        compression: CompressionMethod.gZip,
        sign: SignMethod.none,
        obfuscation: ObfuscationMethod.b64,
        useTag: true,
      );
      final encoded = jsonEncode(preset.toJson());
      expect(encoded, isNot(contains('key')));
      expect(encoded, isNot(contains('secret')));
    });
  });

  group('EncryptConfigSection & SettingsPage preset widgets', () {
    testWidgets(
      'displays custom Default Preset subtitle, saves Base64 default, confirms None default, and resets',
      (tester) async {
        tester.view.physicalSize = const Size(900, 2200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final customPreset = EncryptPreset(
          encryption: EncryptionMethod.aesGcm,
          compression: CompressionMethod.brotli,
          sign: SignMethod.none,
          obfuscation: ObfuscationMethod.b64,
          useTag: true,
        );
        final container = ProviderContainer(
          overrides: [
            defaultPresetProvider.overrideWith(
              () => DefaultPresetNotifier(customPreset),
            ),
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

        expect(find.text('AES-GCM • Brotli • Base64 • Tag'), findsOneWidget);

        // Toggle Default Preset OFF -> preloads saved custom preset
        await tester.tap(find.byType(Switch).first);
        await tester.pumpAndSettle();
        expect(
          container.read(selectedCompressionProvider),
          equals(CompressionMethod.brotli),
        );
        expect(
          container.read(selectedObfuscationProvider),
          equals(ObfuscationMethod.b64),
        );

        // Change compression while keeping AES-GCM + Base64 and save directly (no warning dialog)
        container.read(selectedCompressionProvider.notifier).state =
            CompressionMethod.zstd;
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('save-default-preset-button')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Save Unauthenticated Default?'), findsNothing);
        expect(
          container.read(defaultPresetProvider).compression,
          equals(CompressionMethod.zstd),
        );
        expect(
          container.read(defaultPresetProvider).obfuscation,
          equals(ObfuscationMethod.b64),
        );

        // Switch to None encryption and tap Save as Default -> confirmation dialog appears
        container.read(selectedEncryptionProvider.notifier).state =
            EncryptionMethod.none;
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('save-default-preset-button')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Save Unauthenticated Default?'), findsOneWidget);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(
          container.read(defaultPresetProvider).encryption,
          equals(EncryptionMethod.aesGcm),
        );

        // Reset Default restores built-in preset
        await tester.tap(
          find.byKey(const ValueKey('reset-default-preset-button')),
        );
        await tester.pumpAndSettle();
        expect(
          container.read(defaultPresetProvider),
          equals(EncryptPreset.builtInDefault),
        );
      },
    );

    testWidgets(
      'SettingsPage renders Encryption Defaults and toggles Remember Last Used',
      (tester) async {
        tester.view.physicalSize = const Size(900, 1800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final store = InMemoryKeyValueStore();
        QryptStorageRegistry.setDefaultStore(store);

        final container = ProviderContainer(
          overrides: [
            selectedObfuscationProvider.overrideWith(
              () => SimpleNotifier<ObfuscationMethod>(ObfuscationMethod.b64),
            ),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: SettingsPage()),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Encryption Defaults'), findsOneWidget);
        expect(find.text('Remember Last Used Options'), findsOneWidget);
        expect(find.text('Encrypt Default Preset'), findsOneWidget);
        expect(find.text('Decrypt Default Preset'), findsOneWidget);
        expect(
          find.textContaining('AES-GCM • GZip • EN2 (v2) • Tag'),
          findsOneWidget,
        );
        expect(find.textContaining('Auto-detect (from Tag)'), findsOneWidget);

        await tester.tap(find.text('Remember Last Used Options'));
        await tester.pumpAndSettle();
        expect(container.read(rememberLastUsedOptionsProvider), isTrue);
        final saved = await SettingsStorageService.getLastUsedEncryptOptions(
          store: store,
        );
        expect(saved?.options.obfuscation, equals(ObfuscationMethod.b64));
      },
    );

    test(
      'DecryptPreset preserves legacy v1 obfuscation and round-trips v1 JSON',
      () {
        final preset = DecryptPreset(
          autoDetectTag: false,
          encryption: EncryptionMethod.aesCbc,
          compression: CompressionMethod.brotli,
          sign: SignMethod.rsaPss,
          obfuscation: ObfuscationMethod.en2,
        );
        expect(preset.obfuscation, equals(ObfuscationMethod.en2));
        expect(preset.isBuiltInDefault, isFalse);
        final encoded = preset.toJson();
        expect(DecryptPreset.fromJson(encoded), equals(preset));
        expect(DecryptPreset.fromJson({...encoded, 'v': 2}), isNull);
        expect(
          jsonEncode(encoded),
          allOf(isNot(contains('key')), isNot(contains('secret'))),
        );
        expect(preset.formatSubtitle(), contains('Manual • AES-CBC • Brotli'));
      },
    );

    test(
      'clearAllData and remember=false clear both Encrypt and Decrypt presets',
      () async {
        final store = InMemoryKeyValueStore();
        QryptStorageRegistry.setDefaultStore(store);
        final container = ProviderContainer();
        addTearDown(container.dispose);

        await container
            .read(defaultDecryptPresetProvider.notifier)
            .savePreset(
              DecryptPreset(
                autoDetectTag: false,
                encryption: EncryptionMethod.aesGcm,
                compression: CompressionMethod.none,
                sign: SignMethod.none,
                obfuscation: ObfuscationMethod.en2,
              ),
            );
        await container
            .read(rememberLastUsedOptionsProvider.notifier)
            .setEnabled(true);
        await SettingsStorageService.saveLastUsedDecryptOptions(
          DecryptPreset(
            autoDetectTag: false,
            encryption: EncryptionMethod.none,
            compression: CompressionMethod.none,
            sign: SignMethod.none,
            obfuscation: ObfuscationMethod.b64,
          ),
          store: store,
        );

        await SettingsStorageService.setRememberLastUsedOptions(
          false,
          store: store,
        );
        expect(
          await SettingsStorageService.getLastUsedDecryptOptions(store: store),
          isNull,
        );

        await AppDataResetService.instance.clearAllData(container);
        expect(store.snapshot(), isEmpty);
        expect(container.read(autoDetectTagProvider), isTrue);
        expect(container.read(decryptSessionOptionsProvider), isNull);
        expect(
          container.read(defaultDecryptPresetProvider),
          equals(DecryptPreset.builtInDefault),
        );
      },
    );

    testWidgets(
      'cold restart loads saved Encrypt and Decrypt defaults independently without clobbering',
      (tester) async {
        tester.view.physicalSize = const Size(900, 2200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final store = InMemoryKeyValueStore();
        QryptStorageRegistry.setDefaultStore(store);

        final savedEncrypt = EncryptPreset(
          encryption: EncryptionMethod.aesGcm,
          compression: CompressionMethod.brotli,
          sign: SignMethod.none,
          obfuscation: ObfuscationMethod.b64,
          useTag: false,
        );
        final savedDecrypt = DecryptPreset(
          autoDetectTag: false,
          encryption: EncryptionMethod.aesGcm,
          compression: CompressionMethod.none,
          sign: SignMethod.none,
          obfuscation: ObfuscationMethod.en2,
        );
        await SettingsStorageService.saveDefaultPreset(
          savedEncrypt,
          store: store,
        );
        await SettingsStorageService.saveDefaultDecryptPreset(
          savedDecrypt,
          store: store,
        );

        // Simulate main() startup loading.
        final encStartup = await SettingsStorageService.loadStartupEncryptState(
          profiles: const [],
          store: store,
        );
        final decStartup = await SettingsStorageService.loadStartupDecryptState(
          profiles: const [],
          rememberLastUsedOptions: encStartup.rememberLastUsedOptions,
          store: store,
        );

        final container = ProviderContainer(
          overrides: [
            defaultPresetProvider.overrideWith(
              () => DefaultPresetNotifier(encStartup.defaultPreset),
            ),
            defaultDecryptPresetProvider.overrideWith(
              () => DefaultDecryptPresetNotifier(decStartup.defaultPreset),
            ),
            rememberLastUsedOptionsProvider.overrideWith(
              () => RememberLastUsedOptionsNotifier(
                encStartup.rememberLastUsedOptions,
              ),
            ),
            defaultEncryptionProvider.overrideWith(
              () => SimpleNotifier<bool>(encStartup.defaultEncryption),
            ),
            autoDetectTagProvider.overrideWith(
              () =>
                  SimpleNotifier<bool>(decStartup.activeOptions.autoDetectTag),
            ),
            if (decStartup.hasActiveOverride)
              decryptSessionOptionsProvider.overrideWith(
                () => SimpleNotifier<DecryptPreset?>(decStartup.activeOptions),
              ),
            useTagProvider.overrideWith(
              () => SimpleNotifier<bool>(encStartup.activeOptions.useTag),
            ),
            selectedEncryptionProvider.overrideWith(
              () => SimpleNotifier<EncryptionMethod>(
                encStartup.activeOptions.encryption,
              ),
            ),
            selectedCompressionProvider.overrideWith(
              () => SimpleNotifier<CompressionMethod>(
                encStartup.activeOptions.compression,
              ),
            ),
            selectedSignProvider.overrideWith(
              () => SimpleNotifier<SignMethod>(encStartup.activeOptions.sign),
            ),
            selectedObfuscationProvider.overrideWith(
              () => SimpleNotifier<ObfuscationMethod>(
                encStartup.activeOptions.obfuscation,
              ),
            ),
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

        // Encrypt immediately displays saved custom default before toggling anything.
        expect(find.text('Default Preset'), findsOneWidget);
        expect(find.text('Custom'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('reset-default-preset-button')),
          findsOneWidget,
        );
        expect(find.text('AES-GCM • Brotli • Base64 • No Tag'), findsOneWidget);

        // Switching to Decrypt loads Decrypt's tagless legacy default.
        await tester.tap(find.text('Decrypt'));
        await tester.pumpAndSettle();
        expect(container.read(autoDetectTagProvider), isFalse);
        expect(
          container.read(selectedObfuscationProvider),
          equals(ObfuscationMethod.en2),
        );
        expect(
          container.read(selectedCompressionProvider),
          equals(CompressionMethod.none),
        );
        expect(
          find.byKey(const ValueKey('save-decrypt-default-preset-button')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('reset-decrypt-default-preset-button')),
          findsOneWidget,
        );

        // Switching back to Encrypt restores Encrypt's options untouched.
        await tester.tap(find.text('Encrypt'));
        await tester.pumpAndSettle();
        expect(
          container.read(selectedObfuscationProvider),
          equals(ObfuscationMethod.b64),
        );
        expect(
          container.read(selectedCompressionProvider),
          equals(CompressionMethod.brotli),
        );
        expect(container.read(useTagProvider), isFalse);

        // Switching to Decrypt and resetting restores Auto-detect default.
        container.read(appModeProvider.notifier).state = AppMode.decrypt;
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('reset-decrypt-default-preset-button')),
        );
        await tester.pumpAndSettle();
        expect(
          container.read(defaultDecryptPresetProvider),
          equals(DecryptPreset.builtInDefault),
        );
      },
    );

    testWidgets(
      'missing custom profile hint and matching Custom badge render cleanly at 360px width',
      (tester) async {
        tester.view.physicalSize = const Size(360, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final missingEnc = EncryptPreset(
          encryption: EncryptionMethod.aesGcm,
          compression: CompressionMethod.gZip,
          sign: SignMethod.none,
          obfuscation: ObfuscationMethod.custom,
          customProfileId: 'deleted-profile',
          useTag: true,
        );
        final missingDec = DecryptPreset(
          autoDetectTag: false,
          encryption: EncryptionMethod.aesGcm,
          compression: CompressionMethod.gZip,
          sign: SignMethod.none,
          obfuscation: ObfuscationMethod.custom,
          customProfileId: 'deleted-profile',
        );

        final container = ProviderContainer(
          overrides: [
            defaultPresetProvider.overrideWith(
              () => DefaultPresetNotifier(missingEnc),
            ),
            defaultDecryptPresetProvider.overrideWith(
              () => DefaultDecryptPresetNotifier(missingDec),
            ),
            autoDetectTagProvider.overrideWith(
              () => SimpleNotifier<bool>(false),
            ),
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

        expect(find.text('Custom'), findsOneWidget);
        expect(
          find.textContaining('custom profile missing — using EN2 (v2)'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        container.read(appModeProvider.notifier).state = AppMode.decrypt;
        await tester.pumpAndSettle();
        expect(find.text('Custom'), findsOneWidget);
        expect(
          find.textContaining('custom profile missing — using EN2 (v2)'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: SettingsPage()),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.textContaining('custom profile missing — using EN2 (v2)'),
          findsNWidgets(2),
        );
        expect(tester.takeException(), isNull);
      },
    );
  });
}
