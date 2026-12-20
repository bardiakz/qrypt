// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../services/obfuscation/custom_map_storage_service.dart';

/// Dialog for importing a single custom obfuscation map or map bundle JSON.
class ImportCustomMapDialog extends StatefulWidget {
  const ImportCustomMapDialog({super.key});

  @override
  State<ImportCustomMapDialog> createState() => _ImportCustomMapDialogState();
}

class _ImportCustomMapDialogState extends State<ImportCustomMapDialog> {
  late final TextEditingController _controller;
  String? _errorText;
  bool _isImporting = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Import Custom Map'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Paste a share JSON (v1 or v2), a bundle JSON, or a short obfslot: seed string below.',
              style: TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _controller,
              maxLines: 6,
              decoration: const InputDecoration(
                hintText: 'obfslot:v1:... or {"v":2,"k":"slot_seed",...}',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                icon: const Icon(Icons.paste, size: 16),
                label: const Text('Paste from Clipboard'),
                onPressed: () async {
                  final data = await Clipboard.getData('text/plain');
                  if (data != null && data.text != null) {
                    _controller.text = data.text!;
                  }
                },
              ),
            ),
            if (_errorText != null) ...[
              const SizedBox(height: 8),
              Text(
                _errorText!,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                  fontSize: 12,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isImporting ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _isImporting
              ? null
              : () async {
                  setState(() {
                    _isImporting = true;
                    _errorText = null;
                  });
                  try {
                    final imported = await CustomMapStorageService.instance
                        .importAllMaps(_controller.text.trim());
                    if (imported.isEmpty) {
                      throw const FormatException(
                        'No valid maps found to import',
                      );
                    }
                    if (context.mounted) {
                      Navigator.of(context).pop(imported);
                    }
                  } catch (e) {
                    if (mounted) {
                      setState(() {
                        _isImporting = false;
                        _errorText = e
                            .toString()
                            .replaceFirst('FormatException: ', '')
                            .replaceFirst('Exception: ', '')
                            .replaceFirst('Bad state: ', '');
                      });
                    }
                  }
                },
          child: _isImporting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Import'),
        ),
      ],
    );
  }
}
