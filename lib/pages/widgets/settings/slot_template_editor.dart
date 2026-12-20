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

/// Fixed sample bytes used for live positional-slot template previews.
final Uint8List slotSamplePreviewBytes = Uint8List.fromList([
  12,
  45,
  78,
  102,
  134,
  167,
  199,
  223,
]);

/// Parses newline-separated custom template patterns, trimming blanks and
/// returning `null` when empty.
List<String>? parseSlotTemplateLines(String raw) {
  final lines = raw
      .split('\n')
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty)
      .toList();
  return lines.isEmpty ? null : lines;
}

/// Validates [rawTemplates] against [seed] and builds a live sample preview.
({String preview, String? error}) evaluateSlotTemplatePreview(
  obfs.SlotSeed seed,
  String rawTemplates,
) {
  final customTemplates = parseSlotTemplateLines(rawTemplates);
  try {
    final codec = ObfuscationService.buildSlotCodec(
      seed,
      customTemplates: customTemplates,
    );
    return (preview: codec.obfuscateBytes(slotSamplePreviewBytes), error: null);
  } on FormatException catch (e) {
    return (preview: '', error: e.message);
  } on obfs.ObfuscationException catch (e) {
    return (preview: '', error: e.message);
  }
}

/// Reusable live sample preview box for a positional slot codec.
class SlotSamplePreviewBox extends StatelessWidget {
  const SlotSamplePreviewBox({
    super.key,
    required this.previewText,
    required this.isRtl,
  });

  final String previewText;
  final bool isRtl;

  @override
  Widget build(BuildContext context) {
    if (previewText.isEmpty) return const SizedBox.shrink();
    return Container(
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
            child: Text(previewText, style: const TextStyle(fontSize: 12)),
          ),
        ],
      ),
    );
  }
}

/// Reusable custom sentence-template editor with slot legend and live error
/// display shared between `GenerateRandomMapDialog` and `EditCustomProfileDialog`.
class SlotTemplateEditorFields extends StatelessWidget {
  const SlotTemplateEditorFields({
    super.key,
    required this.poolId,
    required this.controller,
    required this.errorText,
    required this.onChanged,
  });

  final String poolId;
  final TextEditingController controller;
  final String? errorText;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final meta = SlotPoolRegistry.metadataFor(poolId);
    final slotLegend = meta == null
        ? '{0}'
        : [
            for (var i = 0; i < meta.slotLabels.length; i++)
              '{$i}: ${meta.slotLabels[i]}',
          ].join(', ');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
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
          controller: controller,
          maxLines: 4,
          onChanged: onChanged,
          decoration: InputDecoration(
            hintText: meta != null && meta.slotLabels.length == 1
                ? 'Leave blank for default ("{0}")'
                : 'Leave blank for built-in rotating templates',
            border: const OutlineInputBorder(),
            errorText: errorText,
            errorMaxLines: 3,
          ),
        ),
      ],
    );
  }
}
