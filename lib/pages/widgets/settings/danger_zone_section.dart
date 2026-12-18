// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../services/settings/app_data_reset_service.dart';

/// Danger Zone card providing two-step confirmation for permanent erasure of
/// all saved cryptographic keys, custom maps, settings, and in-memory buffers.
class DangerZoneSection extends ConsumerStatefulWidget {
  const DangerZoneSection({super.key});

  @override
  ConsumerState<DangerZoneSection> createState() => _DangerZoneSectionState();
}

class _DangerZoneSectionState extends ConsumerState<DangerZoneSection> {
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dangerBg = isDark
        ? Colors.red.shade900.withValues(alpha: 0.25)
        : Colors.red.shade50;
    final dangerBorder = isDark ? Colors.red.shade700 : Colors.red.shade200;
    final dangerFg = isDark ? Colors.red.shade200 : Colors.red.shade700;

    return Card(
      color: dangerBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: dangerBorder),
      ),
      child: Column(
        children: [
          ListTile(
            leading: Icon(Icons.delete_forever, color: dangerFg),
            title: Text(
              'Clear All Saved Data',
              style: TextStyle(color: dangerFg, fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              'This action cannot be undone',
              style: TextStyle(
                color: isDark
                    ? Colors.red.shade100.withValues(alpha: 0.85)
                    : Colors.red.shade900.withValues(alpha: 0.75),
              ),
            ),
            trailing: Icon(Icons.chevron_right, color: dangerFg),
            onTap: () => _showClearDataDialog(context),
          ),
        ],
      ),
    );
  }

  void _showClearDataDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Clear All Data'),
        content: const Text(
          'This will permanently delete all your saved cryptographic keys, custom obfuscation maps, and settings. '
          'This action cannot be undone.\n\n'
          'Are you sure you want to continue?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              _confirmClearData(context);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text('Clear Data'),
          ),
        ],
      ),
    );
  }

  void _confirmClearData(BuildContext context) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Final Confirmation'),
        content: const Text(
          'Are you sure you want to permanently delete all secure storage data?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              final container = ProviderScope.containerOf(
                context,
                listen: false,
              );
              Navigator.pop(dialogContext);
              final completed = await AppDataResetService.instance.clearAllData(
                container,
                isMounted: () => mounted,
              );
              if (completed && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Data cleared successfully')),
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
  }
}
