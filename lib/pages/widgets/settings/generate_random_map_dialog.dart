// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:obfuscate/obfuscate.dart' as obfs;
import 'package:qrypt_core/qrypt_core.dart';

import '../../../services/obfuscation/custom_map_storage_service.dart';
import '../../../services/obfuscation/custom_profile_labels.dart';

enum _CreateMode { slotSeed, classicV2 }

/// Dialog for generating and saving either a positional slot-seed custom
/// profile (compact words or rotating sentences, optionally with custom
/// sentence structures) or a classic 17-key v2 custom substitution map.
class GenerateRandomMapDialog extends StatefulWidget {
  const GenerateRandomMapDialog({super.key});

  @override
  State<GenerateRandomMapDialog> createState() =>
      _GenerateRandomMapDialogState();
}

class _GenerateRandomMapDialogState extends State<GenerateRandomMapDialog> {
  static const _v2PoolOptions = [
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

  static final Uint8List _previewBytes = Uint8List.fromList([
    12,
    45,
    78,
    102,
    134,
    167,
    199,
    223,
  ]);

  late final TextEditingController _nameController;
  late final TextEditingController _customTemplatesController;

  _CreateMode _mode = _CreateMode.slotSeed;
  String _selectedSlotPoolId = SlotPoolRegistry.enS1.id;
  String _selectedV2Pool = 'en-words';
  late obfs.SlotSeed _slotSeed;
  String _previewText = '';
  String? _templateErrorText;
  String? _errorText;
  bool _isGenerating = false;
  bool _isCustomName = false;

  @override
  void initState() {
    super.initState();
    _slotSeed = _freshSeedForPool(_selectedSlotPoolId);
    _nameController = TextEditingController(
      text: _defaultNameForSlotPool(_selectedSlotPoolId),
    );
    _customTemplatesController = TextEditingController();
    _refreshPreview();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _customTemplatesController.dispose();
    super.dispose();
  }

  obfs.SlotSeed _freshSeedForPool(String poolId) {
    final pool = SlotPoolRegistry.byId(poolId) ?? SlotPoolRegistry.enS1;
    return obfs.SlotSeed.generate(pool: pool, revision: pool.latestRevision);
  }

  List<String>? _parseCustomTemplateLines() {
    final raw = _customTemplatesController.text;
    final lines = raw
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    return lines.isEmpty ? null : lines;
  }

  void _refreshPreview() {
    final customTemplates = _parseCustomTemplateLines();
    try {
      final codec = ObfuscationService.buildSlotCodec(
        _slotSeed,
        customTemplates: customTemplates,
      );
      _previewText = codec.obfuscateBytes(_previewBytes);
      _templateErrorText = null;
    } on FormatException catch (e) {
      _previewText = '';
      _templateErrorText = e.message;
    } on obfs.ObfuscationException catch (e) {
      _previewText = '';
      _templateErrorText = e.message;
    }
  }

  String _defaultNameForSlotPool(String poolId) {
    final existingProfiles = CustomMapStorageService.instance.profiles;
    final baseName = switch (poolId) {
      'en-w1' => 'EN2 Compact Seed',
      'fa-w1' => 'FA2 Compact Seed',
      'en-s1' => 'EN3 Sentences Seed',
      'fa-s1' => 'FA3 Sentences Seed',
      _ =>
        '${SlotPoolRegistry.metadataFor(poolId)?.displayName ?? 'Slot'} Seed',
    };
    var count = 1;
    while (existingProfiles.any((p) => p.name == '$baseName $count')) {
      count++;
    }
    return '$baseName $count';
  }

  String _defaultNameForV2Pool(String pool) {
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
    var count = 1;
    while (existingProfiles.any((p) => p.name == '$baseName $count')) {
      count++;
    }
    return '$baseName $count';
  }

  void _onModeChanged(_CreateMode nextMode) {
    setState(() {
      _mode = nextMode;
      _errorText = null;
      if (!_isCustomName) {
        _nameController.text = _mode == _CreateMode.slotSeed
            ? _defaultNameForSlotPool(_selectedSlotPoolId)
            : _defaultNameForV2Pool(_selectedV2Pool);
      }
      if (_mode == _CreateMode.slotSeed) {
        _refreshPreview();
      }
    });
  }

  Widget _buildSlotSeedFields(BuildContext context) {
    final poolOptions = SlotPoolRegistry.all;
    final meta = SlotPoolRegistry.metadataFor(_selectedSlotPoolId);
    final slotLegend = meta == null
        ? ''
        : [
            for (var i = 0; i < meta.slotLabels.length; i++)
              '{$i}: ${meta.slotLabels[i]}',
          ].join(', ');
    final isRtl = meta?.language == 'fa';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          'Generates a compact, shareable positional slot seed for word or sentence obfuscation.',
          style: TextStyle(fontSize: 12),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: _selectedSlotPoolId,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Slot Pool',
            border: OutlineInputBorder(),
          ),
          items: poolOptions.map((pool) {
            return DropdownMenuItem<String>(
              value: pool.id,
              child: Text(
                slotPoolOptionLabel(pool.id),
                overflow: TextOverflow.ellipsis,
              ),
            );
          }).toList(),
          onChanged: (val) {
            if (val == null || val == _selectedSlotPoolId) return;
            setState(() {
              _selectedSlotPoolId = val;
              _slotSeed = _freshSeedForPool(val);
              _errorText = null;
              if (!_isCustomName) {
                _nameController.text = _defaultNameForSlotPool(val);
              }
              _refreshPreview();
            });
          },
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: SelectableText(
                _slotSeed.encode(),
                style: TextStyle(
                  fontSize: 11,
                  fontFamily: 'monospace',
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            TextButton.icon(
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text('Regenerate'),
              onPressed: _isGenerating
                  ? null
                  : () {
                      setState(() {
                        _slotSeed = _freshSeedForPool(_selectedSlotPoolId);
                        _refreshPreview();
                      });
                    },
            ),
          ],
        ),
        if (_previewText.isNotEmpty) ...[
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Theme.of(
                context,
              ).colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Sample preview',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 4),
                Directionality(
                  textDirection: isRtl ? TextDirection.rtl : TextDirection.ltr,
                  child: Text(
                    _previewText,
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 8),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          childrenPadding: const EdgeInsets.only(bottom: 8),
          title: const Text(
            'Custom Sentence Structures (Advanced)',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Slots: $slotLegend\n'
                'Enter 1–${SlotPoolRegistry.maxCustomTemplates} patterns (one per line). '
                'Placeholders must appear once each in ascending order.',
                style: TextStyle(
                  fontSize: 11,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _customTemplatesController,
              maxLines: 4,
              onChanged: (_) => setState(_refreshPreview),
              decoration: InputDecoration(
                hintText: meta != null && meta.slotLabels.length == 1
                    ? 'Leave blank for default ("{0}")'
                    : 'Leave blank for built-in rotating templates',
                border: const OutlineInputBorder(),
                errorText: _templateErrorText,
                errorMaxLines: 3,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildClassicV2Fields() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          'Generates a fresh, mathematically validated 17-key map using cryptographically secure randomness.',
          style: TextStyle(fontSize: 12),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: _selectedV2Pool,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Character / Word Pool',
            border: OutlineInputBorder(),
          ),
          items: _v2PoolOptions.map((opt) {
            return DropdownMenuItem<String>(
              value: opt.$1,
              child: Text(opt.$2, overflow: TextOverflow.ellipsis),
            );
          }).toList(),
          onChanged: (val) {
            if (val != null) {
              setState(() {
                _selectedV2Pool = val;
                if (!_isCustomName) {
                  _nameController.text = _defaultNameForV2Pool(val);
                }
              });
            }
          },
        ),
      ],
    );
  }

  Future<void> _onSavePressed() async {
    setState(() {
      _isGenerating = true;
      _errorText = null;
    });
    try {
      final CustomObfuscationProfile profile;
      if (_mode == _CreateMode.slotSeed) {
        final name = _nameController.text.trim().isEmpty
            ? _defaultNameForSlotPool(_selectedSlotPoolId)
            : _nameController.text.trim();
        final customTemplates = _parseCustomTemplateLines();
        profile = await CustomMapStorageService.instance.saveSlotProfile(
          name: name,
          seed: _slotSeed,
          customTemplates: customTemplates,
        );
      } else {
        final map = V2MapGenerator.generate(_selectedV2Pool);
        final name = _nameController.text.trim().isEmpty
            ? _defaultNameForV2Pool(_selectedV2Pool)
            : _nameController.text.trim();
        profile = await CustomMapStorageService.instance.saveMap(
          name: name,
          map: map,
        );
      }
      if (mounted) {
        Navigator.of(context).pop(profile);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isGenerating = false;
          _errorText = e
              .toString()
              .replaceFirst('FormatException: ', '')
              .replaceFirst('Exception: ', '')
              .replaceFirst('Bad state: ', '');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final saveDisabled =
        _isGenerating ||
        (_mode == _CreateMode.slotSeed && _templateErrorText != null);

    return AlertDialog(
      title: const Text('Generate Random Map'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<_CreateMode>(
                  segments: const [
                    ButtonSegment<_CreateMode>(
                      value: _CreateMode.slotSeed,
                      label: Text('Slot Seed'),
                    ),
                    ButtonSegment<_CreateMode>(
                      value: _CreateMode.classicV2,
                      label: Text('Classic v2'),
                    ),
                  ],
                  selected: {_mode},
                  onSelectionChanged: (selection) {
                    if (selection.isNotEmpty) {
                      _onModeChanged(selection.first);
                    }
                  },
                ),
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
              if (_mode == _CreateMode.slotSeed)
                _buildSlotSeedFields(context)
              else
                _buildClassicV2Fields(),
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
      ),
      actions: [
        TextButton(
          onPressed: _isGenerating ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: saveDisabled ? null : _onSavePressed,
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
