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
import 'custom_map_picker_dialog.dart';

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

    return DropdownButtonFormField<ObfuscationMethod>(
      value: effectiveValue,
      items: available.map((obf) {
        return DropdownMenuItem(value: obf, child: Text(obf.displayName));
      }).toList(),
      onChanged: (val) {
        if (val != null) {
          ref.read(selectedObfuscationProvider.notifier).state = val;
        }
      },
      decoration: InputDecoration(
        labelText: 'Obfuscation Method',
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: primaryColor, width: 2),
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(selectedEncryptionProvider);
    final effectiveValue = selected.isUserSelectable
        ? selected
        : EncryptionMethod.aesGcm;

    return DropdownButtonFormField<EncryptionMethod>(
      value: effectiveValue,
      items: EncryptionMethod.values.where((alg) => alg.isUserSelectable).map((
        alg,
      ) {
        return DropdownMenuItem(value: alg, child: Text(alg.displayName));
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DropdownButtonFormField<CompressionMethod>(
      value: enabled ? selectedCompression : CompressionMethod.none,
      items: CompressionMethod.values.map((alg) {
        return DropdownMenuItem(
          value: alg,
          child: Text(alg.name.toUpperCase()),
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
      items: SignMethod.values.map((alg) {
        return DropdownMenuItem(value: alg, child: Text(alg.displayName));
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
        ref.read(selectedCustomMapProvider.notifier).state = effectiveProfile;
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
                            : TextStyle(color: Theme.of(context).disabledColor),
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
                              ? Theme.of(context).colorScheme.onSurfaceVariant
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
  }
}
