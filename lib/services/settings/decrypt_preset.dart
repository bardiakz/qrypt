// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'package:qrypt_core/qrypt_core.dart';

import '../obfuscation/obfuscation_method_ui.dart';

/// Immutable, non-secret decryption pipeline preset (schema v1).
///
/// Unlike [EncryptPreset], this keeps legacy v1 obfuscation methods (e.g.
/// `en2`, `fa2`) so users decrypting tagless legacy messages can save them as
/// their Decrypt default. Never stores ciphertext, plaintext, or keys.
final class DecryptPreset {
  static const int schemaVersion = 1;

  final bool autoDetectTag;
  final EncryptionMethod encryption;
  final CompressionMethod compression;
  final SignMethod sign;
  final ObfuscationMethod obfuscation;
  final String? customProfileId;

  const DecryptPreset._({
    required this.autoDetectTag,
    required this.encryption,
    required this.compression,
    required this.sign,
    required this.obfuscation,
    required this.customProfileId,
  });

  factory DecryptPreset({
    required bool autoDetectTag,
    required EncryptionMethod encryption,
    required CompressionMethod compression,
    required SignMethod sign,
    required ObfuscationMethod obfuscation,
    String? customProfileId,
  }) {
    final safeEnc = encryption.isUserSelectable
        ? encryption
        : EncryptionMethod.aesGcm;
    final safeComp = safeEnc == EncryptionMethod.mlKem
        ? CompressionMethod.none
        : compression;
    final safeObf =
        ObfuscationService.selectableForDecrypt.contains(obfuscation)
        ? obfuscation
        : ObfuscationService.defaultMethod;
    final trimmedId = customProfileId?.trim();
    final safeProfileId =
        safeObf == ObfuscationMethod.custom &&
            trimmedId != null &&
            trimmedId.isNotEmpty
        ? trimmedId
        : null;
    final finalObf =
        safeObf == ObfuscationMethod.custom && safeProfileId == null
        ? ObfuscationService.defaultMethod
        : safeObf;

    return DecryptPreset._(
      autoDetectTag: autoDetectTag,
      encryption: safeEnc,
      compression: safeComp,
      sign: sign,
      obfuscation: finalObf,
      customProfileId: finalObf == ObfuscationMethod.custom
          ? safeProfileId
          : null,
    );
  }

  /// Built-in default: Auto-detect settings from the message tag.
  static final DecryptPreset builtInDefault = DecryptPreset(
    autoDetectTag: true,
    encryption: EncryptionMethod.aesGcm,
    compression: CompressionMethod.gZip,
    sign: SignMethod.none,
    obfuscation: ObfuscationService.defaultMethod,
  );

  bool get isBuiltInDefault => this == builtInDefault;

  CustomObfuscationProfile? findCustomProfile(
    List<CustomObfuscationProfile> profiles,
  ) {
    if (obfuscation != ObfuscationMethod.custom || customProfileId == null) {
      return null;
    }
    for (final p in profiles) {
      if (p.id == customProfileId && p.isSupported) {
        return p;
      }
    }
    return null;
  }

  DecryptPreset resolveAgainstProfiles(
    List<CustomObfuscationProfile> profiles,
  ) {
    if (obfuscation != ObfuscationMethod.custom) return this;
    if (findCustomProfile(profiles) != null) return this;
    return DecryptPreset(
      autoDetectTag: autoDetectTag,
      encryption: encryption,
      compression: compression,
      sign: sign,
      obfuscation: ObfuscationService.defaultMethod,
    );
  }

  String formatSubtitle({
    List<CustomObfuscationProfile> profiles = const [],
    CustomObfuscationProfile? resolvedCustomProfile,
  }) {
    if (autoDetectTag) return 'Auto-detect (from Tag)';
    final encLabel = encryption == EncryptionMethod.none
        ? 'No Encryption'
        : encryption.displayName;
    final compLabel = switch (compression) {
      CompressionMethod.gZip => 'GZip',
      CompressionMethod.lZ4 => 'LZ4',
      CompressionMethod.brotli => 'Brotli',
      CompressionMethod.zstd => 'Zstd',
      CompressionMethod.none => 'No Compression',
    };
    final obfLabel = switch (obfuscation) {
      ObfuscationMethod.en2v2 => 'EN2 (v2)',
      ObfuscationMethod.none => 'No Obfuscation',
      ObfuscationMethod.custom => () {
        final match = resolvedCustomProfile ?? findCustomProfile(profiles);
        return match != null ? 'Custom (${match.name})' : 'Custom';
      }(),
      _ => obfuscationMethodUiInfo(obfuscation).shortLabel,
    };

    return [
      'Manual',
      encLabel,
      compLabel,
      obfLabel,
      if (sign != SignMethod.none) sign.displayName,
    ].join(' • ');
  }

  DecryptPreset copyWith({
    bool? autoDetectTag,
    EncryptionMethod? encryption,
    CompressionMethod? compression,
    SignMethod? sign,
    ObfuscationMethod? obfuscation,
    String? customProfileId,
    bool clearCustomProfileId = false,
  }) {
    return DecryptPreset(
      autoDetectTag: autoDetectTag ?? this.autoDetectTag,
      encryption: encryption ?? this.encryption,
      compression: compression ?? this.compression,
      sign: sign ?? this.sign,
      obfuscation: obfuscation ?? this.obfuscation,
      customProfileId: clearCustomProfileId
          ? null
          : (customProfileId ?? this.customProfileId),
    );
  }

  Map<String, dynamic> toJson() => {
    'v': schemaVersion,
    'autoDetectTag': autoDetectTag,
    'encryption': encryption.name,
    'compression': compression.name,
    'sign': sign.name,
    'obfuscation': obfuscation.name,
    if (customProfileId != null) 'customProfileId': customProfileId,
  };

  static DecryptPreset? fromJson(Map<String, dynamic> json) {
    if (json['v'] != schemaVersion) return null;
    final autoDetectTag = json['autoDetectTag'];
    final encName = json['encryption'];
    final compName = json['compression'];
    final signName = json['sign'];
    final obfName = json['obfuscation'];
    final customProfileId = json['customProfileId'];

    if (autoDetectTag is! bool ||
        encName is! String ||
        compName is! String ||
        signName is! String ||
        obfName is! String) {
      return null;
    }
    if (customProfileId != null && customProfileId is! String) {
      return null;
    }

    EncryptionMethod? enc;
    for (final e in EncryptionMethod.values) {
      if (e.name == encName) {
        enc = e;
        break;
      }
    }
    CompressionMethod? comp;
    for (final c in CompressionMethod.values) {
      if (c.name == compName) {
        comp = c;
        break;
      }
    }
    SignMethod? sign;
    for (final s in SignMethod.values) {
      if (s.name == signName) {
        sign = s;
        break;
      }
    }
    ObfuscationMethod? obf;
    for (final o in ObfuscationMethod.values) {
      if (o.name == obfName) {
        obf = o;
        break;
      }
    }

    if (enc == null || comp == null || sign == null || obf == null) {
      return null;
    }

    return DecryptPreset(
      autoDetectTag: autoDetectTag,
      encryption: enc,
      compression: comp,
      sign: sign,
      obfuscation: obf,
      customProfileId: customProfileId as String?,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DecryptPreset &&
          autoDetectTag == other.autoDetectTag &&
          encryption == other.encryption &&
          compression == other.compression &&
          sign == other.sign &&
          obfuscation == other.obfuscation &&
          customProfileId == other.customProfileId;

  @override
  int get hashCode => Object.hash(
    autoDetectTag,
    encryption,
    compression,
    sign,
    obfuscation,
    customProfileId,
  );
}

/// Initial Decrypt screen values resolved before `runApp`.
final class StartupDecryptState {
  final DecryptPreset defaultPreset;
  final DecryptPreset activeOptions;
  final bool hasActiveOverride;

  const StartupDecryptState({
    required this.defaultPreset,
    required this.activeOptions,
    required this.hasActiveOverride,
  });

  /// Resolves startup Decrypt state using the precedence:
  /// 1. Last-used Decrypt snapshot when [rememberLastUsedOptions] is enabled.
  /// 2. Saved [defaultPreset].
  factory StartupDecryptState.resolve({
    required DecryptPreset defaultPreset,
    required bool rememberLastUsedOptions,
    required DecryptPreset? lastUsed,
    required List<CustomObfuscationProfile> profiles,
  }) {
    final resolvedDefault = defaultPreset.resolveAgainstProfiles(profiles);
    if (rememberLastUsedOptions && lastUsed != null) {
      return StartupDecryptState(
        defaultPreset: resolvedDefault,
        activeOptions: lastUsed.resolveAgainstProfiles(profiles),
        hasActiveOverride: true,
      );
    }
    return StartupDecryptState(
      defaultPreset: resolvedDefault,
      activeOptions: resolvedDefault,
      hasActiveOverride: !resolvedDefault.isBuiltInDefault,
    );
  }
}
