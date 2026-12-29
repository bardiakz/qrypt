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
import '../../../services/settings/encrypt_preset.dart';
import '../../../providers/aes_providers.dart';
import '../../../providers/encryption_providers.dart';
import '../../../resources/constants.dart';
import '../../../resources/global_resources.dart';
import '../../../services/obfuscation/custom_map_storage_service.dart';
import '../../../services/obfuscation/encrypt_output_estimate.dart';
import '../../../services/settings/settings_storage_service.dart';
import '../Dropdown_button_forms.dart';
import '../aes/aes_key_selector.dart';
import '../ml_dsa/ml_dsa_key_selector.dart';
import '../rsa/rsa_key_selector.dart';
import 'custom_aes_key_field.dart';
import 'encryption_security_warning_banner.dart';
import 'public_key_share_sections.dart';

/// Configuration controls and primary Encrypt action button for Encrypt mode.
class EncryptConfigSection extends ConsumerWidget {
  final Color primaryColor;
  final TextEditingController customAesKeyController;
  final UndoHistoryController customAesKeyUndoController;
  final TextEditingController mlKemPublicKeyController;
  final TextEditingController encryptPublicKeyController;
  final VoidCallback onEncryptPressed;

  const EncryptConfigSection({
    super.key,
    required this.primaryColor,
    required this.customAesKeyController,
    required this.customAesKeyUndoController,
    required this.mlKemPublicKeyController,
    required this.encryptPublicKeyController,
    required this.onEncryptPressed,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final defaultEncryption = ref.watch(defaultEncryptionProvider);
    final savedDefaultPreset = ref.watch(defaultPresetProvider);
    final useTagManually = ref.watch(useTagProvider);
    final isProcessing = ref.watch(isProcessingProvider);
    final selectedEncryption = ref.watch(selectedEncryptionProvider);
    final selectedObfuscation = ref.watch(selectedObfuscationProvider);
    final encryptObfuscation = selectedObfuscation.v2Equivalent;
    final selectedCompression = ref.watch(selectedCompressionProvider);
    final selectedSign = ref.watch(selectedSignProvider);
    final selectedEncryptKey = ref.watch(selectedAESEncryptKeyProvider);
    final selectedCustomProfile = ref.watch(selectedCustomMapProvider);
    final inputText = ref.watch(inputTextProvider);
    final isCustomEncryptKey =
        selectedEncryptKey == null || selectedEncryptKey.isCustom;

    return ValueListenableBuilder<int>(
      valueListenable: CustomMapStorageService.instance.changes,
      builder: (context, _, _) {
        final profiles = CustomMapStorageService.instance.profiles;
        final encryptProfileMissing =
            savedDefaultPreset.obfuscation == ObfuscationMethod.custom &&
            savedDefaultPreset.findCustomProfile(profiles) == null;
        final resolvedDefaultPreset = savedDefaultPreset.resolveAgainstProfiles(
          profiles,
        );

        final effectiveEnc = defaultEncryption
            ? resolvedDefaultPreset.encryption
            : selectedEncryption;
        final effectiveComp = defaultEncryption
            ? resolvedDefaultPreset.compression
            : selectedCompression;
        final effectiveSign = defaultEncryption
            ? resolvedDefaultPreset.sign
            : selectedSign;
        final effectiveObf = defaultEncryption
            ? resolvedDefaultPreset.obfuscation
            : encryptObfuscation;
        final effectiveUseTag = defaultEncryption
            ? resolvedDefaultPreset.useTag
            : useTagManually;
        final effectiveCustomProfile = defaultEncryption
            ? resolvedDefaultPreset.findCustomProfile(profiles)
            : selectedCustomProfile;
        final isEffectiveMLKemMode = effectiveEnc == EncryptionMethod.mlKem;
        final showDefaultSwitch = defaultEncryption || !isEffectiveMLKemMode;
        final outputEstimate = estimateEncryptDisplayLabel(
          plaintext: inputText,
          encryption: effectiveEnc,
          compression: effectiveComp,
          sign: effectiveSign,
          obfuscation: effectiveObf,
          useTag: effectiveUseTag,
          customProfile: effectiveCustomProfile,
        );

    final currentManualPreset = EncryptPreset(
      encryption: selectedEncryption,
      compression: selectedCompression,
      sign: selectedSign,
      obfuscation: encryptObfuscation,
      customProfileId: selectedCustomProfile?.id,
      useTag: useTagManually,
    );

    Widget buildKeyAndWarningSections() {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // AES Key Section
          if (effectiveEnc == EncryptionMethod.aesGcm ||
              effectiveEnc == EncryptionMethod.aesCbc ||
              effectiveEnc == EncryptionMethod.aesCtr) ...[
            if (effectiveEnc != EncryptionMethod.aesGcm &&
                effectiveSign == SignMethod.none) ...[
              const SizedBox(height: AppConstants.smallPadding),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppConstants.defaultPadding,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.info_outline,
                      size: 16,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Unauthenticated mode (no integrity check). Use AES-GCM or add a signature.',
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: AppConstants.defaultPadding),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppConstants.defaultPadding,
              ),
              child: AESEncryptKeySelector(
                primaryColor: primaryColor,
                onKeyChanged: (k) {
                  customAesKeyController.text = k.key;
                },
              ),
            ),
            if (isCustomEncryptKey) ...[
              const SizedBox(height: AppConstants.defaultPadding),
              CustomAesKeyField(
                key: const ValueKey('custom-aes-encrypt'),
                controller: customAesKeyController,
                undoController: customAesKeyUndoController,
                primaryColor: primaryColor,
                isEncryptMode: true,
              ),
            ],
          ],

          // ML-KEM recipient public key field
          if (effectiveEnc == EncryptionMethod.mlKem) ...[
            const SizedBox(height: AppConstants.defaultPadding),
            buildPublicKeyField(
              context: context,
              controller: mlKemPublicKeyController,
              primaryColor: primaryColor,
              onChanged: (val) {},
              validationPattern: r'^[A-Za-z0-9+/=\n\r\s-]+',
              isEncryptMode: true,
              labelText: 'Recipient\'s ML-KEM Public Key',
            ),
            const SizedBox(height: AppConstants.defaultPadding),
            EncryptPublicKeyShareSection(
              primaryColor: primaryColor,
              method: EncryptionMethod.mlKem,
            ),
          ],

          // RSA specific fields
          if (effectiveEnc == EncryptionMethod.rsa ||
              effectiveEnc == EncryptionMethod.rsaSign) ...[
            if (effectiveEnc == EncryptionMethod.rsaSign) ...[
              const SizedBox(height: AppConstants.defaultPadding),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppConstants.defaultPadding,
                ),
                child: RSAEncryptKeySelector(primaryColor: primaryColor),
              ),
            ],
            const SizedBox(height: AppConstants.defaultPadding),
            buildPublicKeyField(
              context: context,
              controller: encryptPublicKeyController,
              primaryColor: primaryColor,
              onChanged: (val) {
                try {
                  final normalized = val.trim().replaceAll(
                    RegExp(r'\r\n|\r|\n'),
                    '\n',
                  );
                  ref.read(publicKeyProvider.notifier).state = normalized;
                } catch (e) {
                  if (kDebugMode) {
                    debugPrint('Error normalizing public key: $e');
                  }
                }
              },
              validationPattern:
                  r'^-----BEGIN PUBLIC KEY-----\n[A-Za-z0-9+/=\n]+\n-----END PUBLIC KEY-----',
              isEncryptMode: true,
            ),
            if (effectiveEnc == EncryptionMethod.rsa) ...[
              const SizedBox(height: AppConstants.defaultPadding),
              EncryptPublicKeyShareSection(
                primaryColor: primaryColor,
                method: EncryptionMethod.rsa,
              ),
            ],
          ],

          // Signing key selector when default preset enables signing
          if (defaultEncryption && effectiveSign == SignMethod.rsaPss) ...[
            const SizedBox(height: AppConstants.defaultPadding),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppConstants.defaultPadding,
              ),
              child: RSASignKeySelector(primaryColor: primaryColor),
            ),
          ],
          if (defaultEncryption && effectiveSign == SignMethod.mlDsa) ...[
            const SizedBox(height: AppConstants.defaultPadding),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppConstants.defaultPadding,
              ),
              child: MlDsaSignKeySelector(primaryColor: primaryColor),
            ),
          ],

          if (effectiveEnc == EncryptionMethod.none &&
              effectiveObf == ObfuscationMethod.none) ...[
            const SizedBox(height: AppConstants.smallPadding),
            const EncryptionSecurityWarningBanner(
              message:
                  'Warning: No encryption or obfuscation is selected. Output will be Base64-encoded by default.',
            ),
          ] else if (effectiveEnc == EncryptionMethod.none) ...[
            const SizedBox(height: AppConstants.smallPadding),
            const EncryptionSecurityWarningBanner(
              message:
                  'Warning: Encryption is disabled. Obfuscation only disguises format and does not provide cryptographic confidentiality.',
            ),
          ],
        ],
      );
    }

    Future<void> saveCurrentAsDefault() async {
      if (encryptObfuscation == ObfuscationMethod.custom &&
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

      if (currentManualPreset.isUnencryptedOrUnauthenticated) {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Save Unauthenticated Default?'),
            content: Text(
              currentManualPreset.encryption == EncryptionMethod.none
                  ? 'Encryption is disabled in this preset. Output will not be confidential. Save it as your default preset anyway?'
                  : 'This preset uses an unauthenticated AES mode without a signature (no integrity check). Save it as your default preset anyway?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('Save Default'),
              ),
            ],
          ),
        );
        if (confirmed != true || !context.mounted) return;
      }

      await ref
          .read(defaultPresetProvider.notifier)
          .savePreset(currentManualPreset);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Default preset saved: ${currentManualPreset.formatSubtitle(profiles: profiles, resolvedCustomProfile: selectedCustomProfile)}',
            ),
          ),
        );
      }
    }

    Widget buildResetDefaultButton() {
      return TextButton.icon(
        key: const ValueKey('reset-default-preset-button'),
        onPressed: () async {
          await ref.read(defaultPresetProvider.notifier).resetToBuiltIn();
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Default preset reset to AES-GCM • GZip • EN2 (v2) • Tag',
                ),
              ),
            );
          }
        },
        icon: const Icon(Icons.restore, size: 18),
        label: const Text('Reset Default'),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showDefaultSwitch) ...[
          buildSwitchContainer(
            context: context,
            title: 'Default Preset',
            badgeLabel: savedDefaultPreset.isBuiltInDefault ? null : 'Custom',
            subtitle:
                resolvedDefaultPreset.formatSubtitle(
                  profiles: profiles,
                  resolvedCustomProfile: effectiveCustomProfile,
                ) +
                (encryptProfileMissing
                    ? ' (custom profile missing — using EN2 (v2))'
                    : ''),
            value: defaultEncryption,
            onChanged: (val) {
              ref.read(defaultEncryptionProvider.notifier).state = val;

              // When leaving default mode, preload the active default preset
              // so the visible options match what Default Preset uses.
              if (!val) {
                ref.read(selectedCompressionProvider.notifier).state =
                    resolvedDefaultPreset.compression;
                ref.read(selectedEncryptionProvider.notifier).state =
                    resolvedDefaultPreset.encryption;
                ref.read(selectedObfuscationProvider.notifier).state =
                    resolvedDefaultPreset.obfuscation;
                ref.read(selectedSignProvider.notifier).state =
                    resolvedDefaultPreset.sign;
                ref.read(useTagProvider.notifier).state =
                    resolvedDefaultPreset.useTag;
                ref.read(selectedCustomMapProvider.notifier).state =
                    resolvedDefaultPreset.findCustomProfile(profiles);
              }
            },
            primaryColor: primaryColor,
          ),
          if (defaultEncryption && !savedDefaultPreset.isBuiltInDefault)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppConstants.defaultPadding,
              ),
              child: Align(
                alignment: Alignment.centerRight,
                child: buildResetDefaultButton(),
              ),
            ),
          if (defaultEncryption) buildKeyAndWarningSections(),
          const SizedBox(height: AppConstants.defaultPadding),
        ],

        if (!defaultEncryption) ...[
          // Include Tag Switch
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppConstants.defaultPadding,
            ),
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppConstants.defaultPadding,
                vertical: AppConstants.smallPadding,
              ),
              decoration: BoxDecoration(
                color: useTagManually
                    ? primaryColor.withValues(alpha: 0.1)
                    : getContainerBackgroundColor(context),
                borderRadius: BorderRadius.circular(AppConstants.borderRadius),
                border: Border.all(
                  color: useTagManually
                      ? primaryColor.withValues(alpha: 0.3)
                      : getBorderColor(context),
                ),
              ),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Include Tag',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  Switch(
                    value: useTagManually,
                    onChanged: (val) =>
                        ref.read(useTagProvider.notifier).state = val,
                    activeThumbColor: primaryColor,
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: AppConstants.defaultPadding),

          // Compression dropdown (locked to NONE for ML-KEM)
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

          // Key selectors for AES / ML-KEM / RSA (shared helper)
          buildKeyAndWarningSections(),

          // Signs dropdown (for all except rsaSign)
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
            if (selectedSign == SignMethod.rsaPss) ...[
              const SizedBox(height: AppConstants.defaultPadding),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppConstants.defaultPadding,
                ),
                child: RSASignKeySelector(primaryColor: primaryColor),
              ),
            ],
            if (selectedSign == SignMethod.mlDsa) ...[
              const SizedBox(height: AppConstants.defaultPadding),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppConstants.defaultPadding,
                ),
                child: MlDsaSignKeySelector(primaryColor: primaryColor),
              ),
            ],
          ],

          // Obfuscation dropdown
          const SizedBox(height: AppConstants.defaultPadding),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppConstants.defaultPadding,
            ),
            child: ObfsDropdownButtonForm(
              selectedObfuscation: encryptObfuscation,
              primaryColor: primaryColor,
            ),
          ),

          if (encryptObfuscation == ObfuscationMethod.custom) ...[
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
                if (!savedDefaultPreset.isBuiltInDefault)
                  buildResetDefaultButton(),
                TextButton.icon(
                  key: const ValueKey('save-default-preset-button'),
                  onPressed:
                      currentManualPreset == savedDefaultPreset
                      ? null
                      : saveCurrentAsDefault,
                  icon: const Icon(Icons.bookmark_add_outlined, size: 18),
                  label: Text(
                    currentManualPreset == savedDefaultPreset
                        ? 'Saved as Default'
                        : 'Save as Default',
                  ),
                ),
              ],
            ),
          ),
        ],

        if (outputEstimate != null) ...[
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppConstants.defaultPadding,
            ),
            child: Row(
              children: [
                Icon(
                  Icons.straighten,
                  size: 14,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Estimated output: $outputEstimate',
                    key: const ValueKey('encrypt-output-estimate'),
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppConstants.smallPadding),
        ] else
          const SizedBox(height: AppConstants.defaultPadding),

        // Primary Encrypt Action Button
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppConstants.defaultPadding,
          ),
          width: double.infinity,
          child: Tooltip(
            message: isEffectiveMLKemMode
                ? 'Encapsulate & Encrypt (Ctrl+Enter)'
                : 'Encrypt (Ctrl+Enter)',
            child: ElevatedButton(
              onPressed: isProcessing ? null : onEncryptPressed,
              style: ElevatedButton.styleFrom(
                backgroundColor: primaryColor,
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
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(isEffectiveMLKemMode ? Icons.key : Icons.lock),
                        const SizedBox(width: AppConstants.smallPadding),
                        Flexible(
                          child: Text(
                            isEffectiveMLKemMode
                                ? 'Encapsulate & Encrypt'
                                : 'Encrypt',
                            style: const TextStyle(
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
