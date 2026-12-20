// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:qrypt_core/qrypt_core.dart';
import '../../../providers/encryption_providers.dart';
import '../../../providers/resource_providers.dart';
import '../../../services/obfuscation/custom_map_storage_service.dart';
import '../../../services/obfuscation/custom_profile_labels.dart';
import '../qr/qr_share_dialog.dart';
import 'edit_custom_profile_dialog.dart';
import 'generate_random_map_dialog.dart';
import 'import_custom_map_dialog.dart';

/// Settings card for generating, importing, exporting, sharing, and deleting
/// custom substitution obfuscation maps.
class ObfuscationMapSettingsSection extends ConsumerStatefulWidget {
  const ObfuscationMapSettingsSection({super.key});

  @override
  ConsumerState<ObfuscationMapSettingsSection> createState() =>
      _ObfuscationMapSettingsSectionState();
}

class _ObfuscationMapSettingsSectionState
    extends ConsumerState<ObfuscationMapSettingsSection> {
  @override
  Widget build(BuildContext context) {
    // Watch wipe nonce so clearing all data immediately refreshes this list.
    ref.watch(memoryWipeNonceProvider);

    return FutureBuilder<List<CustomObfuscationProfile>>(
      future: CustomMapStorageService.instance.loadAll(),
      builder: (context, snapshot) {
        final profiles =
            snapshot.data ?? CustomMapStorageService.instance.profiles;

        return Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ListTile(
                leading: Icon(Icons.map_outlined),
                title: Text('Custom Obfuscation Maps'),
                subtitle: Text(
                  'Generate, import, and share custom substitution maps. Built-in maps are locked.',
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ElevatedButton.icon(
                      icon: const Icon(Icons.casino_outlined, size: 18),
                      label: const Text('Generate Random Map'),
                      onPressed: () => _showGenerateRandomMapDialog(context),
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.file_download_outlined, size: 18),
                      label: const Text('Import Map'),
                      onPressed: () => _showImportMapDialog(context),
                    ),
                    if (profiles.any((p) => p.isSupported))
                      OutlinedButton.icon(
                        icon: const Icon(Icons.file_upload_outlined, size: 18),
                        label: const Text('Export All'),
                        onPressed: () => _exportAllMaps(context),
                      ),
                  ],
                ),
              ),
              const Divider(height: 1),
              if (profiles.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24.0),
                  child: Center(
                    child: Text(
                      'No custom maps created yet. Generate a random map or import one to get started.',
                      style: TextStyle(color: Colors.grey, fontSize: 13),
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              else
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: profiles.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final p = profiles[index];
                    final supported = p.isSupported;
                    final badge = customProfileBadgeLabel(p);
                    final date = formatCustomProfileDate(p.createdAt);
                    final bareSeed = CustomMapStorageService.instance
                        .exportShareableSeed(p);
                    final icon = !supported
                        ? Icons.update
                        : (p.isSlotSeed ? Icons.article_outlined : Icons.tune);
                    return ListTile(
                      leading: Icon(
                        icon,
                        color: supported
                            ? Theme.of(context).colorScheme.primary
                            : Theme.of(context).disabledColor,
                      ),
                      title: Text(p.name),
                      subtitle: Text(
                        '$badge • Created $date',
                        style: TextStyle(
                          fontSize: 12,
                          color: supported
                              ? null
                              : Theme.of(context).colorScheme.error,
                        ),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (supported)
                            IconButton(
                              icon: const Icon(Icons.edit_outlined),
                              tooltip: 'Edit',
                              onPressed: () =>
                                  _showEditProfileDialog(context, p),
                            ),
                          if (bareSeed != null)
                            IconButton(
                              icon: const Icon(Icons.copy),
                              tooltip: 'Copy short seed',
                              onPressed: () async {
                                await Clipboard.setData(
                                  ClipboardData(text: bareSeed),
                                );
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Copied "${p.name}" seed to clipboard',
                                      ),
                                    ),
                                  );
                                }
                              },
                            ),
                          IconButton(
                            icon: const Icon(Icons.qr_code_2),
                            tooltip: supported
                                ? 'Share / QR Code'
                                : 'Requires app update',
                            onPressed: supported
                                ? () => _showShareMapDialog(context, p)
                                : null,
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline),
                            color: Colors.red.shade600,
                            tooltip: 'Delete',
                            onPressed: () => _confirmDeleteMap(context, p),
                          ),
                        ],
                      ),
                    );
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _showGenerateRandomMapDialog(BuildContext context) async {
    final profile = await showDialog<CustomObfuscationProfile>(
      context: context,
      builder: (context) => const GenerateRandomMapDialog(),
    );
    if (profile != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Custom map "${profile.name}" generated and saved'),
        ),
      );
      if (mounted) setState(() {});
    }
  }

  Future<void> _showEditProfileDialog(
    BuildContext context,
    CustomObfuscationProfile profile,
  ) async {
    if (!profile.isSupported) return;
    final updated = await showDialog<CustomObfuscationProfile>(
      context: context,
      builder: (context) => EditCustomProfileDialog(profile: profile),
    );
    if (updated != null && context.mounted) {
      if (ref.read(selectedCustomMapProvider)?.id == updated.id) {
        ref.read(selectedCustomMapProvider.notifier).state = updated;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Updated "${updated.name}"')));
      if (mounted) setState(() {});
    }
  }

  Future<void> _showShareMapDialog(
    BuildContext context,
    CustomObfuscationProfile profile,
  ) async {
    if (!profile.isSupported) return;
    final shareJson = CustomMapStorageService.instance.exportMap(profile);

    await showQrShareDialog(
      context: context,
      title: 'Share: ${profile.name}',
      data: shareJson,
      kind: QrPayloadKind.obfuscationMap,
      subtitle:
          'Recipients must import this profile to decrypt messages obfuscated with it.',
      copySuccessMessage: 'Copied "${profile.name}" JSON to clipboard',
    );
  }

  Future<void> _showImportMapDialog(BuildContext context) async {
    final imported = await showDialog<List<CustomObfuscationProfile>>(
      context: context,
      builder: (context) => const ImportCustomMapDialog(),
    );
    if (imported != null && imported.isNotEmpty && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Successfully imported ${imported.length} custom map(s)',
          ),
        ),
      );
      if (mounted) setState(() {});
    }
  }

  Future<void> _exportAllMaps(BuildContext context) async {
    final bundleJson = await CustomMapStorageService.instance.exportAllMaps();
    await Clipboard.setData(ClipboardData(text: bundleJson));
    if (context.mounted) {
      final count = CustomMapStorageService.instance.profiles
          .where((p) => p.isSupported)
          .length;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Exported $count custom map(s) to clipboard')),
      );
    }
  }

  Future<void> _confirmDeleteMap(
    BuildContext context,
    CustomObfuscationProfile profile,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Delete Custom Map?'),
          content: Text(
            'Are you sure you want to delete "${profile.name}"? '
            'Messages obfuscated with this map cannot be decrypted unless re-imported.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text(
                'Delete',
                style: TextStyle(color: Colors.white),
              ),
            ),
          ],
        );
      },
    );

    if (confirmed == true) {
      await CustomMapStorageService.instance.deleteMap(profile.id);
      if (mounted) {
        setState(() {});
      }
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Deleted "${profile.name}"')));
      }
    }
  }
}
