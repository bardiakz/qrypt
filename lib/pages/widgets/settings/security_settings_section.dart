// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../services/clipboard_security_service.dart';
import '../../../services/screen_security_service.dart';
import '../../../services/settings/settings_storage_service.dart';

/// Settings card for screen-capture protection, sensitive clipboard auto-clear,
/// and the web browser storage advisory notice.
class SecuritySettingsSection extends ConsumerWidget {
  const SecuritySettingsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final screenSecurityEnabled = ref.watch(screenSecurityProvider);
    final sensitiveClipboardEnabled = ref.watch(
      sensitiveClipboardProtectionProvider,
    );

    return Card(
      child: Column(
        children: [
          if (ScreenSecurityService.isSupported) ...[
            SwitchListTile(
              secondary: const Icon(Icons.security_outlined),
              title: const Text('Block Screenshots & Screen Recording'),
              subtitle: const Text(
                'Prevents screenshots, screen recording, and recents-screen previews (Android FLAG_SECURE).',
              ),
              value: screenSecurityEnabled,
              onChanged: (bool value) async {
                await ref
                    .read(screenSecurityProvider.notifier)
                    .setEnabled(value);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        value
                            ? 'Screenshot & screen-recording protection enabled'
                            : 'Screenshot & screen-recording protection disabled',
                      ),
                    ),
                  );
                }
              },
            ),
            const Divider(height: 1),
          ],
          SwitchListTile(
            secondary: const Icon(Icons.content_paste_off_outlined),
            title: const Text('Protect Sensitive Clipboard'),
            subtitle: Text(
              ClipboardSecurityService.supportsAndroidSensitiveFlag
                  ? 'Marks copied secret keys & decrypted plaintext as sensitive (Android 13+) and auto-clears after 60s. Ciphertexts and public keys are unaffected.'
                  : 'Automatically clears copied secret keys & decrypted plaintext after 60s. Ciphertexts and public keys are unaffected.',
            ),
            value: sensitiveClipboardEnabled,
            onChanged: (bool value) async {
              await ref
                  .read(sensitiveClipboardProtectionProvider.notifier)
                  .setEnabled(value);
              if (!value) {
                ClipboardSecurityService.cancelPendingClear();
              }
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      value
                          ? 'Sensitive clipboard protection enabled'
                          : 'Sensitive clipboard protection disabled',
                    ),
                  ),
                );
              }
            },
          ),
          if (kIsWeb) ...[
            const Divider(height: 1),
            const ListTile(
              leading: Icon(Icons.info_outline),
              title: Text('Web Browser Storage'),
              subtitle: Text(
                'Browser storage is not hardware-backed Keystore/Keychain storage. Use native desktop or mobile builds for sensitive keys.',
              ),
            ),
          ],
        ],
      ),
    );
  }
}
