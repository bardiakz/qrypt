// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qrypt_core/qrypt_core.dart';

import '../../../providers/encryption_providers.dart';
import '../../../providers/resource_providers.dart';
import '../../../services/obfuscation/custom_map_storage_service.dart';
import '../../../services/settings/settings_storage_service.dart';

/// Settings card for managing the local Encrypt & Decrypt Default Presets and
/// whether the app remembers the last selected option state across launches.
class EncryptionDefaultsSection extends ConsumerWidget {
  const EncryptionDefaultsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final encryptPreset = ref.watch(defaultPresetProvider);
    final decryptPreset = ref.watch(defaultDecryptPresetProvider);
    final rememberLastUsed = ref.watch(rememberLastUsedOptionsProvider);

    return ValueListenableBuilder<int>(
      valueListenable: CustomMapStorageService.instance.changes,
      builder: (context, _, _) {
        final profiles = CustomMapStorageService.instance.profiles;
        final resolvedEncryptPreset = encryptPreset.resolveAgainstProfiles(
          profiles,
        );
        final resolvedDecryptPreset = decryptPreset.resolveAgainstProfiles(
          profiles,
        );
        final encryptProfileMissing =
            encryptPreset.obfuscation == ObfuscationMethod.custom &&
            encryptPreset.findCustomProfile(profiles) == null;
        final decryptProfileMissing =
            decryptPreset.obfuscation == ObfuscationMethod.custom &&
            decryptPreset.findCustomProfile(profiles) == null;
        final encryptSummary =
            resolvedEncryptPreset.formatSubtitle(profiles: profiles) +
            (encryptProfileMissing
                ? ' (custom profile missing — using EN2 (v2))'
                : '');
        final decryptSummary =
            resolvedDecryptPreset.formatSubtitle(profiles: profiles) +
            (decryptProfileMissing
                ? ' (custom profile missing — using EN2 (v2))'
                : '');

        return Card(
          child: Column(
            children: [
              SwitchListTile(
                secondary: const Icon(Icons.history_outlined),
                title: const Text('Remember Last Used Options'),
                subtitle: const Text(
                  'Restores your last selected Encrypt and Decrypt options on launch (never saves text or keys). Overrides the Default Presets while enabled; turning this off clears saved state.',
                ),
                value: rememberLastUsed,
                onChanged: (bool value) async {
                  await ref
                      .read(rememberLastUsedOptionsProvider.notifier)
                      .setEnabled(value);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          value
                              ? 'Last used options will be remembered'
                              : 'Saved last used options cleared',
                        ),
                      ),
                    );
                  }
                },
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.lock_outline),
                title: const Text('Encrypt Default Preset'),
                subtitle: Text(
                  rememberLastUsed
                      ? '$encryptSummary\n(Overridden on launch while Remember Last Used is on)'
                      : '$encryptSummary\nEdit on the Encrypt screen (turn Default Preset off and tap Save as Default).',
                ),
                isThreeLine: true,
                trailing: encryptPreset.isBuiltInDefault
                    ? null
                    : TextButton(
                        onPressed: () async {
                          await ref
                              .read(defaultPresetProvider.notifier)
                              .resetToBuiltIn();
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Encrypt default reset to AES-GCM • GZip • EN2 (v2) • Tag',
                                ),
                              ),
                            );
                          }
                        },
                        child: const Text('Reset'),
                      ),
                onTap: () {
                  ref.read(encryptSessionOptionsProvider.notifier).state =
                      resolvedEncryptPreset;
                  if (ref.read(appModeProvider) == AppMode.encrypt) {
                    ref.read(defaultEncryptionProvider.notifier).state = false;
                    ref.read(selectedCompressionProvider.notifier).state =
                        resolvedEncryptPreset.compression;
                    ref.read(selectedEncryptionProvider.notifier).state =
                        resolvedEncryptPreset.encryption;
                    ref.read(selectedObfuscationProvider.notifier).state =
                        resolvedEncryptPreset.obfuscation;
                    ref.read(selectedSignProvider.notifier).state =
                        resolvedEncryptPreset.sign;
                    ref.read(useTagProvider.notifier).state =
                        resolvedEncryptPreset.useTag;
                    ref.read(selectedCustomMapProvider.notifier).state =
                        resolvedEncryptPreset.findCustomProfile(profiles);
                  } else {
                    ref.read(appModeProvider.notifier).state = AppMode.encrypt;
                    ref.read(defaultEncryptionProvider.notifier).state = false;
                    ref.read(useTagProvider.notifier).state =
                        resolvedEncryptPreset.useTag;
                  }
                  Navigator.of(context).maybePop();
                },
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.lock_open_outlined),
                title: const Text('Decrypt Default Preset'),
                subtitle: Text(
                  rememberLastUsed
                      ? '$decryptSummary\n(Overridden on launch while Remember Last Used is on)'
                      : '$decryptSummary\nEdit on the Decrypt screen (turn Auto-detect off and tap Save as Default).',
                ),
                isThreeLine: true,
                trailing: decryptPreset.isBuiltInDefault
                    ? null
                    : TextButton(
                        onPressed: () async {
                          await ref
                              .read(defaultDecryptPresetProvider.notifier)
                              .resetToBuiltIn();
                          ref
                                  .read(decryptSessionOptionsProvider.notifier)
                                  .state =
                              null;
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Decrypt default reset to Auto-detect (from Tag)',
                                ),
                              ),
                            );
                          }
                        },
                        child: const Text('Reset'),
                      ),
                onTap: () {
                  final editPreset = resolvedDecryptPreset.copyWith(
                    autoDetectTag: false,
                  );
                  ref.read(decryptSessionOptionsProvider.notifier).state =
                      editPreset;
                  if (ref.read(appModeProvider) == AppMode.decrypt) {
                    ref.read(autoDetectTagProvider.notifier).state = false;
                    ref.read(selectedCompressionProvider.notifier).state =
                        editPreset.compression;
                    ref.read(selectedEncryptionProvider.notifier).state =
                        editPreset.encryption;
                    ref.read(selectedObfuscationProvider.notifier).state =
                        editPreset.obfuscation;
                    ref.read(selectedSignProvider.notifier).state =
                        editPreset.sign;
                    ref.read(selectedCustomMapProvider.notifier).state =
                        editPreset.findCustomProfile(profiles);
                  } else {
                    ref.read(appModeProvider.notifier).state = AppMode.decrypt;
                    ref.read(autoDetectTagProvider.notifier).state = false;
                  }
                  Navigator.of(context).maybePop();
                },
              ),
            ],
          ),
        );
      },
    );
  }
}
