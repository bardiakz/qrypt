// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:qrypt_core/qrypt_core.dart';

import '../../../services/obfuscation/custom_map_storage_service.dart';
import 'slot_template_editor.dart';

/// Dialog for editing a supported [CustomObfuscationProfile] in place.
///
/// - For [V2MapPayload]: edits the name while keeping the 17-entry map immutable.
/// - For [SlotSeedPayload]: edits the name and optional custom sentence
///   templates while keeping the underlying seed immutable.
class EditCustomProfileDialog extends StatefulWidget {
  const EditCustomProfileDialog({super.key, required this.profile});

  final CustomObfuscationProfile profile;

  @override
  State<EditCustomProfileDialog> createState() =>
      _EditCustomProfileDialogState();
}

class _EditCustomProfileDialogState extends State<EditCustomProfileDialog> {
  late final TextEditingController _nameController;
  TextEditingController? _customTemplatesController;
  String _previewText = '';
  String? _templateErrorText;
  String? _errorText;
  bool _isSaving = false;

  late final List<String>? _initialTemplates;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.profile.name);
    final payload = widget.profile.payload;
    if (payload is SlotSeedPayload) {
      _initialTemplates = payload.customTemplates;
      _customTemplatesController = TextEditingController(
        text: payload.customTemplates?.join('\n') ?? '',
      );
      _refreshPreview();
    } else {
      _initialTemplates = null;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _customTemplatesController?.dispose();
    super.dispose();
  }

  void _refreshPreview() {
    final payload = widget.profile.payload;
    final controller = _customTemplatesController;
    if (payload is! SlotSeedPayload || controller == null) return;
    final result = evaluateSlotTemplatePreview(payload.seed, controller.text);
    _previewText = result.preview;
    _templateErrorText = result.error;
  }

  bool get _templatesChanged {
    final controller = _customTemplatesController;
    if (controller == null) return false;
    final current = parseSlotTemplateLines(controller.text);
    if (_initialTemplates == null && current == null) return false;
    if (_initialTemplates == null || current == null) return true;
    return !listEquals(_initialTemplates, current);
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _errorText = 'Please enter a name for the profile.');
      return;
    }

    final payload = widget.profile.payload;
    final CustomObfuscationProfile updated;

    if (payload is SlotSeedPayload) {
      _refreshPreview();
      if (_templateErrorText != null) {
        setState(() => _errorText = null);
        return;
      }
      updated = CustomObfuscationProfile.slotSeed(
        id: widget.profile.id,
        name: name,
        seed: payload.seed,
        customTemplates: parseSlotTemplateLines(
          _customTemplatesController!.text,
        ),
        createdAt: widget.profile.createdAt,
      );
    } else if (payload is V2MapPayload) {
      updated = CustomObfuscationProfile(
        id: widget.profile.id,
        name: name,
        map: payload.map,
        poolsVersion: payload.poolsVersion,
        createdAt: widget.profile.createdAt,
      );
    } else {
      setState(
        () => _errorText =
            'This custom profile requires a newer version of Qrypt.',
      );
      return;
    }

    setState(() {
      _isSaving = true;
      _errorText = null;
    });

    try {
      final saved = await CustomMapStorageService.instance.updateProfile(
        updated,
      );
      if (mounted) {
        Navigator.of(context).pop(saved);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorText = e.toString();
          _isSaving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final payload = widget.profile.payload;
    final isSlot = payload is SlotSeedPayload;
    final meta = isSlot
        ? SlotPoolRegistry.metadataFor(payload.seed.poolId)
        : null;
    final isRtl = meta?.language == 'fa';

    return AlertDialog(
      title: const Text('Edit Custom Profile'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _nameController,
                enabled: !_isSaving,
                decoration: const InputDecoration(
                  labelText: 'Profile Name',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              if (isSlot) ...[
                Text(
                  'Seed: ${payload.seed.encode()}',
                  style: TextStyle(
                    fontSize: 11,
                    fontFamily: 'monospace',
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                SlotSamplePreviewBox(previewText: _previewText, isRtl: isRtl),
                const SizedBox(height: 12),
                const Text(
                  'Custom Sentence Structures',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                SlotTemplateEditorFields(
                  poolId: payload.seed.poolId,
                  controller: _customTemplatesController!,
                  errorText: _templateErrorText,
                  onChanged: (_) => setState(_refreshPreview),
                ),
                if (_templatesChanged) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Changing sentence templates changes how messages are encoded; recipients will need the updated share code.',
                    style: TextStyle(
                      fontSize: 11,
                      color: Theme.of(context).colorScheme.tertiary,
                    ),
                  ),
                ],
              ] else ...[
                Text(
                  'The 17-entry substitution map is locked so existing tags and messages keep decoding.',
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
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
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _isSaving ? null : _save,
          child: _isSaving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Save Changes'),
        ),
      ],
    );
  }
}
