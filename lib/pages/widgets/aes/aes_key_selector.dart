// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:qrypt_core/qrypt_core.dart';
import '../../../providers/aes_providers.dart';
import '../../../providers/encryption_providers.dart';
import '../../../providers/simple_state_provider.dart';
import '../../../resources/global_resources.dart';
import 'aes_key_management_dialog.dart';
import 'create_aes_key_dialog.dart';

enum AESKeyType { both, encrypt, decrypt }

class AESKeySelector extends ConsumerWidget {
  final Color primaryColor;
  final AESKeyType keyType;
  final String title;
  final void Function(AESKey)? onKeyChanged;

  const AESKeySelector({
    super.key,
    required this.primaryColor,
    this.keyType = AESKeyType.both,
    this.title = 'Saved AES Keys',
    this.onKeyChanged,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final keysAsync = ref.watch(aesKeysProvider);
    final selectedKey = ref.watch(_getSelectedProvider());

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: getContainerBackgroundColor(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: getBorderColor(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              IconButton(
                onPressed: () => _showKeyManagementDialog(context, ref),
                icon: Icon(Icons.key, color: primaryColor),
                tooltip: 'Manage AES Keys',
              ),
            ],
          ),
          const SizedBox(height: 12),
          keysAsync.when(
            data: (keys) {
              if (keys.isEmpty) {
                return Column(
                  children: [
                    const Text('No saved AES keys available'),
                    const SizedBox(height: 8),
                    ElevatedButton(
                      onPressed: () => _showCreateKeyDialog(context, ref),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primaryColor,
                        foregroundColor: Colors.white,
                      ),
                      child: const Text('Create AES Key'),
                    ),
                  ],
                );
              }

              // Deduplicate keys based on id
              final uniqueKeys = <String, AESKey>{};
              for (final k in keys) {
                uniqueKeys[k.id] = k;
              }
              final deduplicatedKeys = uniqueKeys.values.toList();

              AESKey? currentSelectedKey;
              if (selectedKey != null) {
                if (selectedKey.isCustom) {
                  currentSelectedKey = AESKey.custom;
                } else {
                  try {
                    currentSelectedKey = deduplicatedKeys.firstWhere(
                      (k) => k.id == selectedKey.id,
                    );
                  } catch (_) {
                    currentSelectedKey = null;
                  }
                }
              }

              final encryptEligibleKeys = keyType == AESKeyType.decrypt
                  ? deduplicatedKeys
                  : deduplicatedKeys.where((k) => k.byteLength != 24).toList();

              if (currentSelectedKey == null &&
                  encryptEligibleKeys.isNotEmpty) {
                final autoSelectedKey = encryptEligibleKeys.first;
                currentSelectedKey = autoSelectedKey;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  _updateSelectedProvider(ref, autoSelectedKey);
                });
              }

              final showOnly192Note =
                  keyType != AESKeyType.decrypt &&
                  currentSelectedKey == null &&
                  deduplicatedKeys.isNotEmpty &&
                  encryptEligibleKeys.isEmpty;
              final showSelected192Note =
                  keyType != AESKeyType.decrypt &&
                  currentSelectedKey != null &&
                  !currentSelectedKey.isCustom &&
                  currentSelectedKey.byteLength == 24;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DropdownButtonFormField<AESKey>(
                    initialValue: currentSelectedKey,
                    isExpanded: true,
                    decoration: InputDecoration(
                      hintText: 'Select AES key',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: BorderSide(color: primaryColor, width: 2),
                      ),
                    ),
                    items: [
                      ...deduplicatedKeys.map((k) {
                        final isDecryptOnly192 =
                            keyType != AESKeyType.decrypt && k.byteLength == 24;
                        return DropdownMenuItem<AESKey>(
                          value: k,
                          child: Text(
                            isDecryptOnly192
                                ? '${k.name} (192-bit · decrypt-only)'
                                : '${k.name} (${k.bitLength}-bit)',
                            overflow: TextOverflow.ellipsis,
                          ),
                        );
                      }),
                      DropdownMenuItem<AESKey>(
                        value: AESKey.custom,
                        child: const Text(
                          'Custom / Manual Input',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                    onChanged: (k) {
                      if (k != null) {
                        _updateSelectedProvider(ref, k);
                      }
                    },
                  ),
                  if (showOnly192Note || showSelected192Note) ...[
                    const SizedBox(height: 8),
                    Text(
                      showSelected192Note
                          ? 'This 192-bit key is decrypt-only (legacy compatibility). Select or create a 128-bit or 256-bit key to encrypt.'
                          : 'Only 192-bit keys are saved (decrypt-only). Create or enter a 128-bit or 256-bit key to encrypt.',
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              );
            },
            loading: () => const Center(
              child: Padding(
                padding: EdgeInsets.all(8.0),
                child: CircularProgressIndicator(),
              ),
            ),
            error: (error, stack) => Text('Error: $error'),
          ),
        ],
      ),
    );
  }

  NotifierProvider<SimpleNotifier<AESKey?>, AESKey?> _getSelectedProvider() {
    switch (keyType) {
      case AESKeyType.both:
      case AESKeyType.encrypt:
        return selectedAESEncryptKeyProvider;
      case AESKeyType.decrypt:
        return selectedAESDecryptKeyProvider;
    }
  }

  void _updateSelectedProvider(WidgetRef ref, AESKey? key) {
    if (key == null || key.isCustom) {
      final sentinel = key?.isCustom == true ? AESKey.custom : null;
      switch (keyType) {
        case AESKeyType.both:
          ref.read(selectedAESEncryptKeyProvider.notifier).state = sentinel;
          ref.read(selectedAESDecryptKeyProvider.notifier).state = sentinel;
          ref.read(customEncryptAesKeyProvider.notifier).state = '';
          ref.read(customDecryptAesKeyProvider.notifier).state = '';
          break;
        case AESKeyType.encrypt:
          ref.read(selectedAESEncryptKeyProvider.notifier).state = sentinel;
          ref.read(customEncryptAesKeyProvider.notifier).state = '';
          break;
        case AESKeyType.decrypt:
          ref.read(selectedAESDecryptKeyProvider.notifier).state = sentinel;
          ref.read(customDecryptAesKeyProvider.notifier).state = '';
          break;
      }
      return;
    }

    switch (keyType) {
      case AESKeyType.both:
        ref.read(selectedAESEncryptKeyProvider.notifier).state = key;
        ref.read(selectedAESDecryptKeyProvider.notifier).state = key;
        ref.read(customEncryptAesKeyProvider.notifier).state = key.key;
        ref.read(customDecryptAesKeyProvider.notifier).state = key.key;
        break;
      case AESKeyType.encrypt:
        ref.read(selectedAESEncryptKeyProvider.notifier).state = key;
        ref.read(customEncryptAesKeyProvider.notifier).state = key.key;
        break;
      case AESKeyType.decrypt:
        ref.read(selectedAESDecryptKeyProvider.notifier).state = key;
        ref.read(customDecryptAesKeyProvider.notifier).state = key.key;
        break;
    }
    onKeyChanged?.call(key);
  }

  void _showKeyManagementDialog(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (context) => AESKeyManagementDialog(
        primaryColor: primaryColor,
        onKeySelected: (key) => _updateSelectedProvider(ref, key),
      ),
    );
  }

  void _showCreateKeyDialog(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (context) => CreateAESKeyDialog(primaryColor: primaryColor),
    );
  }
}

class AESEncryptKeySelector extends StatelessWidget {
  final Color primaryColor;
  final void Function(AESKey)? onKeyChanged;

  const AESEncryptKeySelector({
    super.key,
    required this.primaryColor,
    this.onKeyChanged,
  });

  @override
  Widget build(BuildContext context) {
    return AESKeySelector(
      primaryColor: primaryColor,
      keyType: AESKeyType.encrypt,
      title: 'AES Key (Encrypt)',
      onKeyChanged: onKeyChanged,
    );
  }
}

class AESDecryptKeySelector extends StatelessWidget {
  final Color primaryColor;
  final void Function(AESKey)? onKeyChanged;

  const AESDecryptKeySelector({
    super.key,
    required this.primaryColor,
    this.onKeyChanged,
  });

  @override
  Widget build(BuildContext context) {
    return AESKeySelector(
      primaryColor: primaryColor,
      keyType: AESKeyType.decrypt,
      title: 'AES Key (Decrypt)',
      onKeyChanged: onKeyChanged,
    );
  }
}
