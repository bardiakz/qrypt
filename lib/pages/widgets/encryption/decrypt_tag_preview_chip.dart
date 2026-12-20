// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qrypt_core/qrypt_core.dart';

import '../../../providers/encryption_providers.dart';
import '../../../resources/constants.dart';
import '../../../resources/global_resources.dart';
import '../../../services/obfuscation/custom_map_storage_service.dart';
import '../../../services/obfuscation/obfuscation_method_ui.dart';

/// Hard cap on leading whitespace/invisible code units scanned in O(1).
const int maxLeadingTagScanChars = 2048;

/// Maximum prefix slice length handed to [TagManager] matchers.
const int maxTagPrefixSliceChars = 512;

bool _isSkippableLeadingChar(int unit) {
  // ASCII whitespace & common Unicode whitespace/invisible formatting marks.
  if (unit <= 0x20) return true;
  if (unit == 0x00A0 ||
      unit == 0x061C ||
      unit == 0x200B ||
      unit == 0x200E ||
      unit == 0x200F ||
      unit == 0xFEFF ||
      (unit >= 0x2000 && unit <= 0x200A) ||
      (unit >= 0x2028 && unit <= 0x2029) ||
      unit == 0x202F ||
      unit == 0x205F ||
      (unit >= 0x2066 && unit <= 0x2069) ||
      unit == 0x3000) {
    return true;
  }
  return false;
}

/// Bounded O(1) prefix extractor for live tag detection.
///
/// Returns:
/// - `''` when [raw] contains only whitespace/invisible characters (up to end).
/// - `null` when leading whitespace/invisible characters exceed
///   [maxLeadingTagScanChars] (avoids scanning multi-MB pasted inputs).
/// - Otherwise up to [maxTagPrefixSliceChars] characters starting at the first
///   significant character.
String? extractTagScanPrefix(String raw) {
  final limit = math.min(raw.length, maxLeadingTagScanChars);
  var start = 0;
  while (start < limit && _isSkippableLeadingChar(raw.codeUnitAt(start))) {
    start++;
  }
  if (start == raw.length) return '';
  if (start == maxLeadingTagScanChars) return null;
  final end = math.min(raw.length, start + maxTagPrefixSliceChars);
  return raw.substring(start, end);
}

enum DetectedTagKind { empty, builtIn, custom, unknown }

/// Result of classifying a decrypt input prefix via [TagManager].
final class DetectedTagInfo {
  const DetectedTagInfo({required this.kind, this.label, this.encryption});

  final DetectedTagKind kind;
  final String? label;
  final EncryptionMethod? encryption;

  bool get shouldShowAesKeyChip => switch (kind) {
    DetectedTagKind.empty || DetectedTagKind.unknown => true,
    DetectedTagKind.builtIn || DetectedTagKind.custom =>
      encryption == EncryptionMethod.aesGcm ||
          encryption == EncryptionMethod.aesCbc ||
          encryption == EncryptionMethod.aesCtr,
  };
}

String _compressionLabel(CompressionMethod c) => switch (c) {
  CompressionMethod.none => 'No compression',
  CompressionMethod.gZip => 'GZip',
  CompressionMethod.lZ4 => 'LZ4',
  CompressionMethod.brotli => 'Brotli',
  CompressionMethod.zstd => 'Zstd',
};

/// Classifies the leading prefix of [raw] against built-in and custom tags.
DetectedTagInfo classifyDecryptTagPrefix(String raw) {
  final prefix = extractTagScanPrefix(raw);
  if (prefix == '') {
    return const DetectedTagInfo(kind: DetectedTagKind.empty);
  }
  if (prefix == null) {
    return const DetectedTagInfo(kind: DetectedTagKind.unknown);
  }

  final builtIn = TagManager.matchBuiltInTag(prefix);
  if (builtIn != null) {
    final m = builtIn.methods;
    final parts = [
      m.encryption.displayName,
      _compressionLabel(m.compression),
      obfuscationMethodUiInfo(m.obfuscation).shortLabel,
      if (m.sign != SignMethod.none) m.sign.displayName,
    ];
    return DetectedTagInfo(
      kind: DetectedTagKind.builtIn,
      label: 'Tag detected: ${parts.join(' · ')}',
      encryption: m.encryption,
    );
  }

  final custom = TagManager.matchCustomTag(prefix);
  if (custom != null) {
    final m = custom.match.methods;
    final profileName = custom.match.profile.name;
    final parts = [
      'Custom "$profileName"',
      m.encryption.displayName,
      _compressionLabel(m.compression),
      if (m.sign != SignMethod.none) m.sign.displayName,
    ];
    return DetectedTagInfo(
      kind: DetectedTagKind.custom,
      label: 'Tag detected: ${parts.join(' · ')}',
      encryption: m.encryption,
    );
  }

  return const DetectedTagInfo(kind: DetectedTagKind.unknown);
}

/// Compact debounced live tag preview displayed in Auto-Detect Decrypt mode.
class DecryptTagPreviewSection extends ConsumerStatefulWidget {
  const DecryptTagPreviewSection({
    super.key,
    required this.primaryColor,
    required this.aesKeyChip,
  });

  final Color primaryColor;
  final Widget aesKeyChip;

  @override
  ConsumerState<DecryptTagPreviewSection> createState() =>
      _DecryptTagPreviewSectionState();
}

class _DecryptTagPreviewSectionState
    extends ConsumerState<DecryptTagPreviewSection> {
  Timer? _debounce;
  String _lastInput = '';
  DetectedTagInfo _info = const DetectedTagInfo(kind: DetectedTagKind.empty);

  @override
  void initState() {
    super.initState();
    CustomMapStorageService.instance.changes.addListener(_onProfilesChanged);
    _lastInput = ref.read(inputTextProvider);
    _info = classifyDecryptTagPrefix(_lastInput);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    CustomMapStorageService.instance.changes.removeListener(_onProfilesChanged);
    super.dispose();
  }

  void _onProfilesChanged() {
    if (!mounted) return;
    setState(() {
      _info = classifyDecryptTagPrefix(_lastInput);
    });
  }

  void _scheduleClassification(String text) {
    if (text == _lastInput) return;
    _lastInput = text;
    _debounce?.cancel();
    if (text.isEmpty) {
      setState(() {
        _info = const DetectedTagInfo(kind: DetectedTagKind.empty);
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 150), () {
      if (!mounted) return;
      setState(() {
        _info = classifyDecryptTagPrefix(_lastInput);
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<String>(inputTextProvider, (_, next) {
      _scheduleClassification(next);
    });

    final showChip = _info.kind != DetectedTagKind.empty;
    final showAesChip = _info.shouldShowAesKeyChip;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showChip) ...[
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppConstants.defaultPadding,
            ),
            child: _TagStatusChip(
              info: _info,
              primaryColor: widget.primaryColor,
            ),
          ),
          if (showAesChip) const SizedBox(height: AppConstants.smallPadding),
        ],
        if (showAesChip) widget.aesKeyChip,
      ],
    );
  }
}

class _TagStatusChip extends StatelessWidget {
  const _TagStatusChip({required this.info, required this.primaryColor});

  final DetectedTagInfo info;
  final Color primaryColor;

  @override
  Widget build(BuildContext context) {
    final isKnown =
        info.kind == DetectedTagKind.builtIn ||
        info.kind == DetectedTagKind.custom;
    final theme = Theme.of(context);
    final bgColor = isKnown
        ? primaryColor.withValues(alpha: 0.1)
        : getContainerBackgroundColor(context);
    final borderColor = isKnown
        ? primaryColor.withValues(alpha: 0.35)
        : getBorderColor(context);
    final icon = isKnown ? Icons.verified_outlined : Icons.help_outline;
    final iconColor = isKnown
        ? primaryColor
        : theme.colorScheme.onSurfaceVariant;
    final text = isKnown ? info.label! : 'No known tag detected';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(AppConstants.borderRadius),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: iconColor),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12,
                color: isKnown ? null : theme.colorScheme.onSurfaceVariant,
              ),
              overflow: TextOverflow.ellipsis,
              maxLines: 2,
            ),
          ),
        ],
      ),
    );
  }
}
