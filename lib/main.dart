// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qrypt/pages/encryption_page.dart';
import 'package:qrypt/providers/resource_providers.dart';
import 'package:qrypt_core/qrypt_core.dart';
import 'package:qrypt/providers/encryption_providers.dart';
import 'package:qrypt/providers/simple_state_provider.dart';
import 'package:qrypt/services/obfuscate.dart';
import 'package:qrypt/services/obfuscation/custom_map_storage_service.dart';
import 'package:qrypt/services/screen_security_service.dart';
import 'package:qrypt/services/settings/settings_storage_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (ScreenSecurityService.isSupported) {
    final screenSecurityEnabled =
        await SettingsStorageService.isScreenSecurityEnabled();
    await ScreenSecurityService.setSecureScreen(screenSecurityEnabled);
  }
  await Obfuscate.setAllMaps();
  Compression.setNativeLibPaths();
  TagManager.initializeTags();
  await CustomMapStorageService.instance.initialize();
  // if (kDebugMode) {
  //   final storage = FlutterSecureStorage();
  //   await storage.deleteAll();
  // }
  OqsLoader.initialize();
  final profiles = CustomMapStorageService.instance.profiles;
  final startupState = await SettingsStorageService.loadStartupEncryptState(
    profiles: profiles,
  );
  final startupDecryptState =
      await SettingsStorageService.loadStartupDecryptState(
        profiles: profiles,
        rememberLastUsedOptions: startupState.rememberLastUsedOptions,
      );
  final fullScreenSwipeEnabled =
      await SettingsStorageService.isFullScreenSwipeEnabled();
  runApp(
    ProviderScope(
      overrides: [
        fullScreenSwipeProvider.overrideWith(
          () => FullScreenSwipeNotifier(fullScreenSwipeEnabled),
        ),
        defaultPresetProvider.overrideWith(
          () => DefaultPresetNotifier(startupState.defaultPreset),
        ),
        defaultDecryptPresetProvider.overrideWith(
          () => DefaultDecryptPresetNotifier(startupDecryptState.defaultPreset),
        ),
        rememberLastUsedOptionsProvider.overrideWith(
          () => RememberLastUsedOptionsNotifier(
            startupState.rememberLastUsedOptions,
          ),
        ),
        defaultEncryptionProvider.overrideWith(
          () => SimpleNotifier<bool>(startupState.defaultEncryption),
        ),
        autoDetectTagProvider.overrideWith(
          () => SimpleNotifier<bool>(startupDecryptState.activeOptions.autoDetectTag),
        ),
        if (startupDecryptState.hasActiveOverride)
          decryptSessionOptionsProvider.overrideWith(
            () => SimpleNotifier(startupDecryptState.activeOptions),
          ),
        useTagProvider.overrideWith(
          () => SimpleNotifier<bool>(startupState.activeOptions.useTag),
        ),
        selectedEncryptionProvider.overrideWith(
          () =>
              SimpleNotifier<EncryptionMethod>(
                startupState.activeOptions.encryption,
              ),
        ),
        selectedCompressionProvider.overrideWith(
          () =>
              SimpleNotifier<CompressionMethod>(
                startupState.activeOptions.compression,
              ),
        ),
        selectedSignProvider.overrideWith(
          () => SimpleNotifier<SignMethod>(startupState.activeOptions.sign),
        ),
        selectedObfuscationProvider.overrideWith(
          () =>
              SimpleNotifier<ObfuscationMethod>(
                startupState.activeOptions.obfuscation,
              ),
        ),
        selectedCustomMapProvider.overrideWith(
          () => SimpleNotifier<CustomObfuscationProfile?>(
            startupState.resolvedCustomProfile,
          ),
        ),
      ],
      child: const MyApp(),
    ),
  );
}

class MyApp extends ConsumerWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    return MaterialApp(
      title: 'Qrypt',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
        useMaterial3: true,
        // switchTheme: SwitchThemeData(
        //   thumbColor: WidgetStateProperty.all(Colors.white),
        //   trackColor: WidgetStateProperty.resolveWith((states) {
        //     if (states.contains(WidgetState.selected)) {
        //       return Colors.blue;
        //     }
        //     return Colors.grey.shade400;
        //   }),
        // ),
      ),
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.lightBlue,
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      themeMode: themeMode,
      home: const EncryptionPage(),
    );
  }
}
