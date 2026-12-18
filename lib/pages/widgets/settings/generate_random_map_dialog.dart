// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'package:flutter/material.dart';

import '../../../services/obfuscation/custom_map_storage_service.dart';
import 'package:qrypt_core/qrypt_core.dart';

/// Dialog for generating and saving a cryptographically random 17-key custom
/// obfuscation map from a selected character or word pool.
class GenerateRandomMapDialog extends StatefulWidget {
  const GenerateRandomMapDialog({super.key});

  @override
  State<GenerateRandomMapDialog> createState() =>
      _GenerateRandomMapDialogState();
}

class _GenerateRandomMapDialogState extends State<GenerateRandomMapDialog> {
  static const _poolOptions = [
    ('en-words', 'English Words (282 words)'),
    ('fa-words', 'Persian Words (220 words)'),
    ('latin', 'Latin Characters (26 chars)'),
    ('persian', 'Persian Characters (32 chars)'),
    ('cyrillic', 'Cyrillic Characters (40 chars)'),
    ('greek', 'Greek Characters (24 chars)'),
    ('hebrew', 'Hebrew Characters (27 chars)'),
    ('armenian', 'Armenian Characters (38 chars)'),
    ('georgian', 'Georgian Characters (33 chars)'),
    ('hiragana', 'Hiragana Characters (58 chars)'),
  ];

  late final TextEditingController _nameController;
  String _selectedPool = 'en-words';
  String? _errorText;
  bool _isGenerating = false;
  bool _isCustomName = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(
      text: _defaultNameForPool(_selectedPool),
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  String _defaultNameForPool(String pool) {
    final existingProfiles = CustomMapStorageService.instance.profiles;
    final baseName = switch (pool) {
      'en-words' => 'English Words Map',
      'fa-words' => 'Persian Words Map',
      'latin' => 'Latin Chars Map',
      'persian' => 'Persian Chars Map',
      'cyrillic' => 'Cyrillic Chars Map',
      'greek' => 'Greek Chars Map',
      'hebrew' => 'Hebrew Chars Map',
      'armenian' => 'Armenian Chars Map',
      'georgian' => 'Georgian Chars Map',
      'hiragana' => 'Hiragana Chars Map',
      _ => 'Custom Map',
    };
    int count = 1;
    while (existingProfiles.any((p) => p.name == '$baseName $count')) {
      count++;
    }
    return '$baseName $count';
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Generate Random Map'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Generates a fresh, mathematically validated 17-key map using cryptographically secure randomness.',
              style: TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _nameController,
              onChanged: (val) {
                _isCustomName = val.trim().isNotEmpty;
              },
              decoration: const InputDecoration(
                labelText: 'Map Name',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _selectedPool,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Character / Word Pool',
                border: OutlineInputBorder(),
              ),
              items: _poolOptions.map((opt) {
                return DropdownMenuItem<String>(
                  value: opt.$1,
                  child: Text(opt.$2, overflow: TextOverflow.ellipsis),
                );
              }).toList(),
              onChanged: (val) {
                if (val != null) {
                  setState(() {
                    _selectedPool = val;
                    if (!_isCustomName) {
                      _nameController.text = _defaultNameForPool(val);
                    }
                  });
                }
              },
            ),
            if (_errorText != null) ...[
              const SizedBox(height: 10),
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
          onPressed: _isGenerating ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _isGenerating
              ? null
              : () async {
                  setState(() {
                    _isGenerating = true;
                    _errorText = null;
                  });
                  try {
                    final map = V2MapGenerator.generate(_selectedPool);
                    final name = _nameController.text.trim().isEmpty
                        ? _defaultNameForPool(_selectedPool)
                        : _nameController.text.trim();
                    final profile = await CustomMapStorageService.instance
                        .saveMap(name: name, map: map);
                    if (context.mounted) {
                      Navigator.of(context).pop(profile);
                    }
                  } catch (e) {
                    if (mounted) {
                      setState(() {
                        _isGenerating = false;
                        _errorText = e
                            .toString()
                            .replaceFirst('Exception: ', '')
                            .replaceFirst('Bad state: ', '');
                      });
                    }
                  }
                },
          child: _isGenerating
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Generate & Save'),
        ),
      ],
    );
  }
}
