// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qrypt_core/qrypt_core.dart';

import '../../providers/encryption_providers.dart';
import '../../services/obfuscation/custom_map_storage_service.dart';
import '../../services/obfuscation/custom_profile_labels.dart';
import '../../services/obfuscation/obfuscation_method_ui.dart';
import 'custom_map_picker_dialog.dart';
import 'obfuscation/obfuscation_method_picker.dart';

class ObfsDropdownButtonForm extends ConsumerWidget {
  const ObfsDropdownButtonForm({
    super.key,
    required this.selectedObfuscation,
    required this.primaryColor,
    this.isDecryptMode = false,
  });

  final ObfuscationMethod selectedObfuscation;
  final Color primaryColor;
  final bool isDecryptMode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final available = isDecryptMode
        ? ObfuscationService.selectableForDecrypt
        : ObfuscationService.selectableForEncrypt;

    final targetValue = isDecryptMode
        ? selectedObfuscation
        : selectedObfuscation.v2Equivalent;

    final effectiveValue = available.contains(targetValue)
        ? targetValue
        : (available.contains(ObfuscationService.defaultMethod)
              ? ObfuscationService.defaultMethod
              : available.first);

    final info = obfuscationMethodUiInfo(effectiveValue);

    return InkWell(
      key: const ValueKey('obfuscation-picker-field'),
      borderRadius: BorderRadius.circular(12),
      onTap: () async {
        final chosen = await showObfuscationMethodPicker(
          context,
          selected: effectiveValue,
          available: available,
          isDecryptMode: isDecryptMode,
          primaryColor: primaryColor,
        );
        if (chosen != null) {
          ref.read(selectedObfuscationProvider.notifier).state = chosen;
        }
      },
      child: InputDecorator(
        baseStyle: Theme.of(context).textTheme.titleMedium,
        decoration: InputDecoration(
          labelText: 'Obfuscation Method',
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: primaryColor, width: 2),
          ),
          suffixIcon: const Icon(Icons.arrow_drop_down),
        ),
        child: Text(
          info.shortLabel,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleMedium,
        ),
      ),
    );
  }
}

class EncryptionsDropdownButtonForm extends ConsumerWidget {
  const EncryptionsDropdownButtonForm({
    super.key,
    required this.selectedEncryption,
    required this.primaryColor,
  });

  final EncryptionMethod selectedEncryption;
  final Color primaryColor;

  static const List<EncryptionMethod> _preferredOrder = [
    EncryptionMethod.aesGcm,
    EncryptionMethod.mlKem,
    EncryptionMethod.rsa,
    EncryptionMethod.aesCbc,
    EncryptionMethod.aesCtr,
    EncryptionMethod.none,
  ];

  static String _labelFor(EncryptionMethod method) => switch (method) {
    EncryptionMethod.aesGcm => 'AES-GCM (Recommended)',
    EncryptionMethod.mlKem => 'ML-KEM (Kyber)',
    EncryptionMethod.rsa => 'RSA-OAEP-256',
    EncryptionMethod.aesCbc => 'AES-CBC (Unauthenticated)',
    EncryptionMethod.aesCtr => 'AES-CTR (Unauthenticated)',
    EncryptionMethod.none => 'None (No encryption)',
    _ => method.displayName,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(selectedEncryptionProvider);
    final effectiveValue = selected.isUserSelectable
        ? selected
        : EncryptionMethod.aesGcm;
    final orderedMethods = [
      for (final m in _preferredOrder)
        if (m.isUserSelectable) m,
      for (final m in EncryptionMethod.values)
        if (m.isUserSelectable && !_preferredOrder.contains(m)) m,
    ];

    return DropdownButtonFormField<EncryptionMethod>(
      value: effectiveValue,
      isExpanded: true,
      items: orderedMethods.map((alg) {
        return DropdownMenuItem(
          value: alg,
          child: Text(_labelFor(alg), overflow: TextOverflow.ellipsis),
        );
      }).toList(),
      onChanged: (val) {
        if (val != null) {
          ref.read(selectedEncryptionProvider.notifier).state = val;
        }
      },
      decoration: InputDecoration(
        labelText: 'Encryption Algorithm',
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: primaryColor, width: 2),
        ),
      ),
    );
  }
}

class CompressionsDropdownButtonForm extends ConsumerWidget {
  const CompressionsDropdownButtonForm({
    super.key,
    required this.selectedCompression,
    required this.primaryColor,
    this.enabled = true,
  });

  final CompressionMethod selectedCompression;
  final Color primaryColor;
  final bool enabled;

  static String _labelFor(CompressionMethod method) => switch (method) {
    CompressionMethod.none => 'None',
    CompressionMethod.gZip => 'GZip (Default)',
    CompressionMethod.lZ4 => 'LZ4',
    CompressionMethod.brotli => 'Brotli',
    CompressionMethod.zstd => 'Zstd',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DropdownButtonFormField<CompressionMethod>(
      value: enabled ? selectedCompression : CompressionMethod.none,
      isExpanded: true,
      items: CompressionMethod.values.map((alg) {
        return DropdownMenuItem(
          value: alg,
          child: Text(_labelFor(alg), overflow: TextOverflow.ellipsis),
        );
      }).toList(),
      onChanged: enabled
          ? (val) => ref.read(selectedCompressionProvider.notifier).state = val!
          : null,
      decoration: InputDecoration(
        labelText: enabled
            ? 'Compression Algorithm'
            : 'Compression (Locked to NONE for ML-KEM)',
        helperText: enabled
            ? null
            : 'KEM ciphertext is high-entropy bytes and bypasses compression',
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: primaryColor, width: 2),
        ),
      ),
    );
  }
}

class SignsDropdownButtonForm extends ConsumerWidget {
  const SignsDropdownButtonForm({
    super.key,
    required this.selectedSign,
    required this.primaryColor,
  });

  final SignMethod selectedSign;
  final Color primaryColor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DropdownButtonFormField<SignMethod>(
      initialValue: selectedSign,
      isExpanded: true,
      items: SignMethod.values.map((alg) {
        final label = alg == SignMethod.none ? 'None' : alg.displayName;
        return DropdownMenuItem(
          value: alg,
          child: Text(label, overflow: TextOverflow.ellipsis),
        );
      }).toList(),
      onChanged: (val) => ref.read(selectedSignProvider.notifier).state = val!,
      decoration: InputDecoration(
        labelText: 'Sign Algorithm',
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: primaryColor, width: 2),
        ),
      ),
    );
  }
}

class CustomMapDropdownButtonForm extends ConsumerWidget {
  const CustomMapDropdownButtonForm({super.key, required this.primaryColor});

  final Color primaryColor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedProfile = ref.watch(selectedCustomMapProvider);
    return ValueListenableBuilder<int>(
      valueListenable: CustomMapStorageService.instance.changes,
      builder: (context, _, _) {
        final profiles = CustomMapStorageService.instance.profiles;
        final supportedProfiles = profiles.where((p) => p.isSupported).toList();

        if (supportedProfiles.isEmpty) {
          if (selectedProfile != null) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              ref.read(selectedCustomMapProvider.notifier).state = null;
            });
          }
          final label = profiles.isEmpty
              ? 'No Custom Maps — Create or Import'
              : 'No Compatible Custom Maps — Create or Import';
          return OutlinedButton.icon(
            icon: const Icon(Icons.add),
            label: Text(label),
            style: OutlinedButton.styleFrom(
              foregroundColor: primaryColor,
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () async {
              final chosen = await showCustomMapPickerDialog(context);
              if (chosen != null) {
                ref.read(selectedCustomMapProvider.notifier).state = chosen;
              }
            },
          );
        }

        final effectiveProfile =
            (selectedProfile != null &&
                supportedProfiles.any((p) => p.id == selectedProfile.id))
            ? supportedProfiles.firstWhere((p) => p.id == selectedProfile.id)
            : supportedProfiles.first;

        if (selectedProfile != effectiveProfile) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            ref.read(selectedCustomMapProvider.notifier).state =
                effectiveProfile;
          });
        }

        return Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<CustomObfuscationProfile>(
                value: effectiveProfile,
                isExpanded: true,
                items: profiles.map((p) {
                  final badge = customProfileBadgeLabel(p);
                  return DropdownMenuItem(
                    value: p,
                    enabled: p.isSupported,
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            p.name,
                            overflow: TextOverflow.ellipsis,
                            style: p.isSupported
                                ? null
                                : TextStyle(
                                    color: Theme.of(context).disabledColor,
                                  ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            badge,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: p.isSupported
                                  ? Theme.of(
                                      context,
                                    ).colorScheme.onSurfaceVariant
                                  : Theme.of(context).disabledColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
                onChanged: (val) {
                  if (val != null && val.isSupported) {
                    ref.read(selectedCustomMapProvider.notifier).state = val;
                  }
                },
                decoration: InputDecoration(
                  labelText: 'Select Custom Map',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: primaryColor, width: 2),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              icon: const Icon(Icons.add_circle_outline),
              tooltip: 'Add / Import Map',
              onPressed: () async {
                final chosen = await showCustomMapPickerDialog(context);
                if (chosen != null) {
                  ref.read(selectedCustomMapProvider.notifier).state = chosen;
                }
              },
            ),
          ],
        );
      },
    );
  }
}
