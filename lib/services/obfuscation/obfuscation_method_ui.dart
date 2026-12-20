// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'package:qrypt_core/qrypt_core.dart';

/// Top-level groups displayed in the obfuscation method picker.
enum ObfuscationUiCategory { english, persian, other, basicAndLegacy }

/// Human-friendly presentation metadata for an [ObfuscationMethod].
///
/// Kept in the UI layer so `qrypt_core` enum names (which feed tag HMACs) and
/// library labels stay untouched.
final class ObfuscationMethodUiInfo {
  const ObfuscationMethodUiInfo({
    required this.title,
    required this.shortLabel,
    required this.subtitle,
    required this.category,
    this.isRecommended = false,
    this.isRtlPreview = false,
    this.fallbackExample,
  });

  final String title;
  final String shortLabel;
  final String subtitle;
  final ObfuscationUiCategory category;
  final bool isRecommended;
  final bool isRtlPreview;
  final String? fallbackExample;
}

/// Returns presentation metadata for [method].
ObfuscationMethodUiInfo obfuscationMethodUiInfo(ObfuscationMethod method) {
  return switch (method) {
    ObfuscationMethod.en2v3 => const ObfuscationMethodUiInfo(
      title: 'Compact Words',
      shortLabel: 'English · Compact Words',
      subtitle: 'Shortest word output · half the size of Classic v2',
      category: ObfuscationUiCategory.english,
      isRecommended: true,
    ),
    ObfuscationMethod.en3 => const ObfuscationMethodUiInfo(
      title: 'Sentences',
      shortLabel: 'English · Sentences',
      subtitle: 'Rotating sentence templates that read naturally',
      category: ObfuscationUiCategory.english,
    ),
    ObfuscationMethod.en1v2 => const ObfuscationMethodUiInfo(
      title: 'Letters',
      shortLabel: 'English · Letters',
      subtitle: 'Compact single letters (2 per byte, no spaces)',
      category: ObfuscationUiCategory.english,
    ),
    ObfuscationMethod.fa2v3 => const ObfuscationMethodUiInfo(
      title: 'Compact Words',
      shortLabel: 'Persian · Compact Words',
      subtitle: 'Shortest Persian word output · half the size of Classic v2',
      category: ObfuscationUiCategory.persian,
      isRtlPreview: true,
    ),
    ObfuscationMethod.fa3 => const ObfuscationMethodUiInfo(
      title: 'Sentences',
      shortLabel: 'Persian · Sentences',
      subtitle: 'Rotating Persian sentence templates',
      category: ObfuscationUiCategory.persian,
      isRtlPreview: true,
    ),
    ObfuscationMethod.fa1v2 => const ObfuscationMethodUiInfo(
      title: 'Letters',
      shortLabel: 'Persian · Letters',
      subtitle: 'Compact Persian single letters (2 per byte, no spaces)',
      category: ObfuscationUiCategory.persian,
      isRtlPreview: true,
    ),
    ObfuscationMethod.custom => const ObfuscationMethodUiInfo(
      title: 'Custom Profile',
      shortLabel: 'Custom Profile',
      subtitle: 'Use a saved slot seed or custom v2 map',
      category: ObfuscationUiCategory.other,
    ),
    ObfuscationMethod.none => const ObfuscationMethodUiInfo(
      title: 'None',
      shortLabel: 'None',
      subtitle: 'Keep output as standard Base64 / raw format',
      category: ObfuscationUiCategory.other,
    ),
    ObfuscationMethod.en2v2 => const ObfuscationMethodUiInfo(
      title: 'English · Classic Words (v2)',
      shortLabel: 'English · Classic Words (v2)',
      subtitle: '17-word format · compatible with Qrypt ≤ 5.11',
      category: ObfuscationUiCategory.basicAndLegacy,
    ),
    ObfuscationMethod.fa2v2 => const ObfuscationMethodUiInfo(
      title: 'Persian · Classic Words (v2)',
      shortLabel: 'Persian · Classic Words (v2)',
      subtitle: '17-word Persian format · compatible with Qrypt ≤ 5.11',
      category: ObfuscationUiCategory.basicAndLegacy,
      isRtlPreview: true,
    ),
    ObfuscationMethod.b64 => const ObfuscationMethodUiInfo(
      title: 'Base64',
      shortLabel: 'Base64',
      subtitle: 'Basic ASCII encoding wrapper',
      category: ObfuscationUiCategory.basicAndLegacy,
    ),
    ObfuscationMethod.rot13 => const ObfuscationMethodUiInfo(
      title: 'ROT13',
      shortLabel: 'ROT13',
      subtitle: 'Simple 13-letter rotation',
      category: ObfuscationUiCategory.basicAndLegacy,
    ),
    ObfuscationMethod.xor => const ObfuscationMethodUiInfo(
      title: 'XOR',
      shortLabel: 'XOR',
      subtitle: 'Bitwise XOR with fixed key',
      category: ObfuscationUiCategory.basicAndLegacy,
    ),
    ObfuscationMethod.en1 => const ObfuscationMethodUiInfo(
      title: 'English · Letters (Legacy v1)',
      shortLabel: 'English · Letters (Legacy v1)',
      subtitle: 'Decode older v1 messages only',
      category: ObfuscationUiCategory.basicAndLegacy,
    ),
    ObfuscationMethod.en2 => const ObfuscationMethodUiInfo(
      title: 'English · Words (Legacy v1)',
      shortLabel: 'English · Words (Legacy v1)',
      subtitle: 'Decode older v1 messages only',
      category: ObfuscationUiCategory.basicAndLegacy,
    ),
    ObfuscationMethod.fa1 => const ObfuscationMethodUiInfo(
      title: 'Persian · Letters (Legacy v1)',
      shortLabel: 'Persian · Letters (Legacy v1)',
      subtitle: 'Decode older v1 messages only',
      category: ObfuscationUiCategory.basicAndLegacy,
      isRtlPreview: true,
    ),
    ObfuscationMethod.fa2 => const ObfuscationMethodUiInfo(
      title: 'Persian · Words (Legacy v1)',
      shortLabel: 'Persian · Words (Legacy v1)',
      subtitle: 'Decode older v1 messages only',
      category: ObfuscationUiCategory.basicAndLegacy,
      isRtlPreview: true,
    ),
  };
}

/// Ordered list of methods displayed in each picker section.
const Map<ObfuscationUiCategory, List<ObfuscationMethod>>
obfuscationCategoryOrder = {
  ObfuscationUiCategory.english: [
    ObfuscationMethod.en2v3,
    ObfuscationMethod.en3,
    ObfuscationMethod.en1v2,
  ],
  ObfuscationUiCategory.persian: [
    ObfuscationMethod.fa2v3,
    ObfuscationMethod.fa3,
    ObfuscationMethod.fa1v2,
  ],
  ObfuscationUiCategory.other: [
    ObfuscationMethod.custom,
    ObfuscationMethod.none,
  ],
  ObfuscationUiCategory.basicAndLegacy: [
    ObfuscationMethod.en2v2,
    ObfuscationMethod.fa2v2,
    ObfuscationMethod.b64,
    ObfuscationMethod.rot13,
    ObfuscationMethod.xor,
    ObfuscationMethod.en1,
    ObfuscationMethod.en2,
    ObfuscationMethod.fa1,
    ObfuscationMethod.fa2,
  ],
};

/// Generates a real 1-line sample output for [method], or `null` if unavailable.
String? buildObfuscationPreview(ObfuscationMethod method) {
  if (method == ObfuscationMethod.custom || method == ObfuscationMethod.none) {
    return null;
  }
  if (!ObfuscationService.isAvailable(method)) {
    return obfuscationMethodUiInfo(method).fallbackExample;
  }
  try {
    // 6 hex chars ('a1b2c3') packs to 4 bytes on BinaryPayloadEnvelope (1 exact
    // 4-slot sentence on en3/fa3 and 4 words on en2v3/fa2v3).
    final sample = method.isHexMapped ? 'a1b2c3' : 'hello';
    final encoded = ObfuscationService.obfuscate(method, sample).trim();
    if (encoded.isEmpty) return null;
    return encoded.replaceAll(RegExp(r'\s+'), ' ');
  } catch (_) {
    return obfuscationMethodUiInfo(method).fallbackExample;
  }
}
