// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'package:qrypt_core/qrypt_core.dart';

/// Returns a concise human-readable type badge for a [CustomObfuscationProfile].
String customProfileBadgeLabel(CustomObfuscationProfile profile) {
  return switch (profile.payload) {
    V2MapPayload() => 'v2 Map · 17 entries',
    final SlotSeedPayload p => () {
      final base = switch (p.seed.poolId) {
        'en-w1' => 'EN2 Compact',
        'fa-w1' => 'FA2 Compact',
        'en-s1' => 'EN3 Sentences',
        'fa-s1' => 'FA3 Sentences',
        _ =>
          SlotPoolRegistry.metadataFor(p.seed.poolId)?.displayName ??
              p.seed.poolId,
      };
      return p.customTemplates != null ? '$base · Custom templates' : base;
    }(),
    UnsupportedCustomPayload() => 'Requires app update',
  };
}

/// Returns a short display label for a slot pool ID.
String slotPoolOptionLabel(String poolId) {
  final meta = SlotPoolRegistry.metadataFor(poolId);
  if (meta == null) return poolId;
  final langLabel = meta.language == 'fa' ? 'Persian' : 'English';
  return '${meta.displayName} · $langLabel ($poolId)';
}

/// Formats a profile's creation date as `YYYY-MM-DD`.
String formatCustomProfileDate(DateTime date) =>
    '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
