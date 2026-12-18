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
import '../../../resources/constants.dart';
import '../../../resources/global_resources.dart';
import '../aes/aes_key_management_dialog.dart';

/// Compact chip displayed in Auto-Detect Decrypt mode showing which AES key
/// will be preferred when an AES-tagged payload is detected, with a quick
/// "Change" button to pick another saved key.
class AutoDetectAesKeyChip extends ConsumerWidget {
  final Color primaryColor;
  final ValueChanged<AESKey> onKeySelected;

  const AutoDetectAesKeyChip({
    super.key,
    required this.primaryColor,
    required this.onKeySelected,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedDecrypt = ref.watch(selectedAESDecryptKeyProvider);
    final selectedEncrypt = ref.watch(selectedAESEncryptKeyProvider);
    final typedDecrypt = ref.watch(customDecryptAesKeyProvider).trim();

    final String keyLabel;
    if (selectedDecrypt != null && !selectedDecrypt.isCustom) {
      keyLabel = '${selectedDecrypt.name} (${selectedDecrypt.bitLength}-bit)';
    } else if (typedDecrypt.isNotEmpty) {
      keyLabel = 'Custom key';
    } else if (selectedEncrypt != null && !selectedEncrypt.isCustom) {
      keyLabel =
          '${selectedEncrypt.name} (${selectedEncrypt.bitLength}-bit, active)';
    } else {
      keyLabel = 'Auto (last used / prompt)';
    }

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppConstants.defaultPadding,
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: getContainerBackgroundColor(context),
          borderRadius: BorderRadius.circular(AppConstants.borderRadius),
          border: Border.all(color: getBorderColor(context)),
        ),
        child: Row(
          children: [
            Icon(Icons.vpn_key_outlined, size: 16, color: primaryColor),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'AES key (if AES-tagged): $keyLabel',
                style: const TextStyle(fontSize: 12),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            TextButton(
              onPressed: () {
                showDialog(
                  context: context,
                  builder: (ctx) => AESKeyManagementDialog(
                    primaryColor: primaryColor,
                    onKeySelected: onKeySelected,
                  ),
                );
              },
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              child: const Text('Change'),
            ),
          ],
        ),
      ),
    );
  }
}
