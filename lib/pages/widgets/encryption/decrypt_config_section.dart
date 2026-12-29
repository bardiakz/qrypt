// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:qrypt_core/qrypt_core.dart';
import '../../../providers/aes_providers.dart';
import '../../../providers/encryption_providers.dart';
import '../../../providers/rsa_providers.dart';
import '../../../resources/constants.dart';
import '../../../resources/global_resources.dart';
import '../../../services/obfuscation/custom_map_storage_service.dart';
import '../../../services/settings/decrypt_preset.dart';
import '../../../services/settings/settings_storage_service.dart';
import '../Dropdown_button_forms.dart';
import '../aes/aes_key_selector.dart';
import '../ml_kem/kem_key_selector.dart';
import '../rsa/rsa_key_selector.dart';
import 'auto_detect_aes_key_chip.dart';
import 'custom_aes_key_field.dart';
import 'decrypt_tag_preview_chip.dart';
import 'public_key_share_sections.dart';

/// Configuration controls and primary Decrypt action button for Decrypt mode.
class DecryptConfigSection extends ConsumerWidget {
  final Color primaryColor;
  final TextEditingController customDecryptAesKeyController;
  final UndoHistoryController customDecryptAesKeyUndoController;
  final TextEditingController decryptPublicKeyController;
  final TextEditingController rsaVerifyPublicKeyController;
  final TextEditingController dsaPublicKeyController;
  final VoidCallback onDecryptPressed;

  const DecryptConfigSection({
    super.key,
    required this.primaryColor,
    required this.customDecryptAesKeyController,
    required this.customDecryptAesKeyUndoController,
    required this.decryptPublicKeyController,
    required this.rsaVerifyPublicKeyController,
    required this.dsaPublicKeyController,
    required this.onDecryptPressed,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final autoDetectTag = ref.watch(autoDetectTagProvider);
    final savedDecryptPreset = ref.watch(defaultDecryptPresetProvider);
    final isProcessing = ref.watch(isProcessingProvider);
    final selectedEncryption = ref.watch(selectedEncryptionProvider);
    final selectedObfuscation = ref.watch(selectedObfuscationProvider);
    final selectedCompression = ref.watch(selectedCompressionProvider);
    final selectedSign = ref.watch(selectedSignProvider);
    final selectedCustomProfile = ref.watch(selectedCustomMapProvider);
    final selectedDecryptKey = ref.watch(selectedAESDecryptKeyProvider);
    final isCustomDecryptKey =
        selectedDecryptKey == null || selectedDecryptKey.isCustom;

    return ValueListenableBuilder<int>(
      valueListenable: CustomMapStorageService.instance.changes,
      builder: (context, _, _) {
        final profiles = CustomMapStorageService.instance.profiles;
        final decryptProfileMissing =
            savedDecryptPreset.obfuscation == ObfuscationMethod.custom &&
            savedDecryptPreset.findCustomProfile(profiles) == null;
        final resolvedDecryptPreset = savedDecryptPreset.resolveAgainstProfiles(
          profiles,
        );
    final currentDecryptPreset = DecryptPreset(
      autoDetectTag: autoDetectTag,
      encryption: selectedEncryption,
      compression: selectedCompression,
      sign: selectedSign,
      obfuscation: selectedObfuscation,
      customProfileId: selectedCustomProfile?.id,
    );

    Future<void> saveCurrentDecryptAsDefault() async {
      if (!autoDetectTag &&
          selectedObfuscation == ObfuscationMethod.custom &&
          (selectedCustomProfile == null ||
              !selectedCustomProfile.isSupported)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Select a supported custom profile before saving as default.',
            ),
          ),
        );
        return;
      }

      await ref
          .read(defaultDecryptPresetProvider.notifier)
          .savePreset(currentDecryptPreset);
      ref.read(decryptSessionOptionsProvider.notifier).state =
          currentDecryptPreset;
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Decrypt default saved: ${currentDecryptPreset.formatSubtitle(profiles: profiles, resolvedCustomProfile: selectedCustomProfile)}',
            ),
          ),
        );
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        buildSwitchContainer(
          context: context,
          title: 'Auto-detect Settings (from Tag)',
          badgeLabel: savedDecryptPreset.isBuiltInDefault ? null : 'Custom',
          subtitle: savedDecryptPreset.isBuiltInDefault
              ? null
              : 'Default: ${resolvedDecryptPreset.formatSubtitle(profiles: profiles)}'
                    '${decryptProfileMissing ? ' (custom profile missing — using EN2 (v2))' : ''}',
          value: autoDetectTag,
          onChanged: (val) {
            ref.read(autoDetectTagProvider.notifier).state = val;
            if (!val) {
              ref.read(selectedCompressionProvider.notifier).state =
                  resolvedDecryptPreset.compression;
              ref.read(selectedEncryptionProvider.notifier).state =
                  resolvedDecryptPreset.encryption;
              ref.read(selectedObfuscationProvider.notifier).state =
                  resolvedDecryptPreset.obfuscation;
              ref.read(selectedSignProvider.notifier).state =
                  resolvedDecryptPreset.sign;
              ref.read(selectedCustomMapProvider.notifier).state =
                  resolvedDecryptPreset.findCustomProfile(profiles);
              ref.read(decryptSessionOptionsProvider.notifier).state =
                  resolvedDecryptPreset.copyWith(autoDetectTag: false);
            }
          },
          primaryColor: primaryColor,
        ),
        if (autoDetectTag) ...[
          const SizedBox(height: AppConstants.smallPadding),
          DecryptTagPreviewSection(
            primaryColor: primaryColor,
            aesKeyChip: AutoDetectAesKeyChip(
              primaryColor: primaryColor,
              onKeySelected: (key) {
                ref.read(selectedAESDecryptKeyProvider.notifier).state = key;
                customDecryptAesKeyController.text = key.key;
                ref.read(customDecryptAesKeyProvider.notifier).state = key.key;
              },
            ),
          ),
          AutoDetectPublicKeyShareSection(primaryColor: primaryColor),
        ],
        if (autoDetectTag && !savedDecryptPreset.isBuiltInDefault) ...[
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppConstants.defaultPadding,
            ),
            child: Wrap(
              spacing: 8,
              alignment: WrapAlignment.end,
              children: [
                TextButton.icon(
                  key: const ValueKey('reset-decrypt-default-preset-button'),
                  onPressed: () async {
                    await ref
                        .read(defaultDecryptPresetProvider.notifier)
                        .resetToBuiltIn();
                    ref.read(decryptSessionOptionsProvider.notifier).state =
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
                  icon: const Icon(Icons.restore, size: 18),
                  label: const Text('Reset Default'),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: AppConstants.defaultPadding),

        if (!autoDetectTag) ...[
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppConstants.defaultPadding,
            ),
            child: CompressionsDropdownButtonForm(
              selectedCompression: selectedCompression,
              primaryColor: primaryColor,
              enabled: selectedEncryption != EncryptionMethod.mlKem,
            ),
          ),

          const SizedBox(height: AppConstants.defaultPadding),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppConstants.defaultPadding,
            ),
            child: EncryptionsDropdownButtonForm(
              selectedEncryption: selectedEncryption,
              primaryColor: primaryColor,
            ),
          ),

          // AES Key Section for Decrypt
          if (selectedEncryption == EncryptionMethod.aesGcm ||
              selectedEncryption == EncryptionMethod.aesCbc ||
              selectedEncryption == EncryptionMethod.aesCtr) ...[
            const SizedBox(height: AppConstants.defaultPadding),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppConstants.defaultPadding,
              ),
              child: AESDecryptKeySelector(
                primaryColor: primaryColor,
                onKeyChanged: (k) {
                  customDecryptAesKeyController.text = k.key;
                },
              ),
            ),
            if (isCustomDecryptKey) ...[
              const SizedBox(height: AppConstants.defaultPadding),
              CustomAesKeyField(
                key: const ValueKey('custom-aes-decrypt'),
                controller: customDecryptAesKeyController,
                undoController: customDecryptAesKeyUndoController,
                primaryColor: primaryColor,
                isEncryptMode: false,
              ),
            ],
          ],

          // ML-KEM key selector for manual decrypt
          if (selectedEncryption == EncryptionMethod.mlKem) ...[
            const SizedBox(height: AppConstants.defaultPadding),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppConstants.defaultPadding,
              ),
              child: KemDecryptKeySelector(primaryColor: primaryColor),
            ),
          ],

          // RSA decrypt configurations
          if (selectedEncryption == EncryptionMethod.rsa ||
              selectedEncryption == EncryptionMethod.rsaSign) ...[
            const SizedBox(height: AppConstants.defaultPadding),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppConstants.defaultPadding,
              ),
              child: RSADecryptKeySelector(primaryColor: primaryColor),
            ),
            if (selectedEncryption == EncryptionMethod.rsaSign) ...[
              const SizedBox(height: AppConstants.defaultPadding),
              buildPublicKeyField(
                context: context,
                controller: decryptPublicKeyController,
                primaryColor: primaryColor,
                onChanged: (val) {
                  try {
                    final normalized = val.trim().replaceAll(
                      RegExp(r'\r\n|\r|\n'),
                      '\n',
                    );
                    ref.read(rsaDecryptPublicKeyProvider.notifier).state =
                        normalized;
                  } catch (e) {
                    if (kDebugMode) {
                      debugPrint('Error normalizing public key: $e');
                    }
                  }
                },
                validationPattern:
                    r'^-----BEGIN PUBLIC KEY-----\n[A-Za-z0-9+/=\n]+\n-----END PUBLIC KEY-----',
                isEncryptMode: false,
              ),
            ],
          ],

          if (selectedEncryption != EncryptionMethod.rsaSign) ...[
            const SizedBox(height: AppConstants.defaultPadding),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppConstants.defaultPadding,
              ),
              child: SignsDropdownButtonForm(
                selectedSign: selectedSign,
                primaryColor: primaryColor,
              ),
            ),
          ],

          if (selectedSign == SignMethod.rsaPss) ...[
            const SizedBox(height: AppConstants.defaultPadding),
            buildPublicKeyField(
              context: context,
              controller: rsaVerifyPublicKeyController,
              primaryColor: primaryColor,
              onChanged: (val) {
                try {
                  final normalized = val.trim().replaceAll(
                    RegExp(r'\r\n|\r|\n'),
                    '\n',
                  );
                  ref.read(rsaVerifyPublicKeyProvider.notifier).state =
                      normalized;
                } catch (e) {
                  if (kDebugMode) {
                    debugPrint('Error normalizing RSA verify key: $e');
                  }
                }
              },
              validationPattern: r'^[A-Za-z0-9+/=\n\r\s-]+',
              isEncryptMode: false,
              labelText: 'RSA Sender Public Key (Verify)',
            ),
          ],

          if (selectedSign == SignMethod.mlDsa) ...[
            const SizedBox(height: AppConstants.defaultPadding),
            buildPublicKeyField(
              context: context,
              controller: dsaPublicKeyController,
              primaryColor: primaryColor,
              onChanged: (val) {
                ref.read(verifyMlDsaPublicKeyProvider.notifier).state =
                    dsaPublicKeyController.text;
              },
              validationPattern: r'^[A-Za-z0-9+/=\n\r\s-]+',
              isEncryptMode: false,
            ),
          ],

          const SizedBox(height: AppConstants.defaultPadding),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppConstants.defaultPadding,
            ),
            child: ObfsDropdownButtonForm(
              selectedObfuscation: selectedObfuscation,
              primaryColor: primaryColor,
              isDecryptMode: true,
            ),
          ),

          if (selectedObfuscation == ObfuscationMethod.custom) ...[
            const SizedBox(height: AppConstants.smallPadding),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppConstants.defaultPadding,
              ),
              child: CustomMapDropdownButtonForm(primaryColor: primaryColor),
            ),
          ],

          const SizedBox(height: AppConstants.smallPadding),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppConstants.defaultPadding,
            ),
            child: Wrap(
              spacing: 8,
              alignment: WrapAlignment.end,
              children: [
                if (!savedDecryptPreset.isBuiltInDefault)
                  TextButton.icon(
                    key: const ValueKey('reset-decrypt-default-preset-button'),
                    onPressed: () async {
                      await ref
                          .read(defaultDecryptPresetProvider.notifier)
                          .resetToBuiltIn();
                      ref.read(decryptSessionOptionsProvider.notifier).state =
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
                    icon: const Icon(Icons.restore, size: 18),
                    label: const Text('Reset Default'),
                  ),
                TextButton.icon(
                  key: const ValueKey('save-decrypt-default-preset-button'),
                  onPressed: currentDecryptPreset == savedDecryptPreset
                      ? null
                      : saveCurrentDecryptAsDefault,
                  icon: const Icon(Icons.bookmark_add_outlined, size: 18),
                  label: Text(
                    currentDecryptPreset == savedDecryptPreset
                        ? 'Saved as Default'
                        : 'Save as Default',
                  ),
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: AppConstants.defaultPadding),
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppConstants.defaultPadding,
          ),
          width: double.infinity,
          child: Tooltip(
            message: 'Decrypt (Ctrl+Enter)',
            child: ElevatedButton(
              onPressed: isProcessing ? null : onDecryptPressed,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.all(AppConstants.defaultPadding),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(
                    AppConstants.borderRadius,
                  ),
                ),
              ),
              child: isProcessing
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.lock_open),
                        SizedBox(width: AppConstants.smallPadding),
                        Flexible(
                          child: Text(
                            'Decrypt',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                            overflow: TextOverflow.ellipsis,
                            maxLines: 1,
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ],
    );
      },
    );
  }
}
