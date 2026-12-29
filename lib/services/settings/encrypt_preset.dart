// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'package:qrypt_core/qrypt_core.dart';

import '../obfuscation/obfuscation_method_ui.dart';

/// Immutable, non-secret encryption pipeline preset (schema v1).
///
/// Never stores plaintext, ciphertext, or cryptographic keys — only method
/// selections, tag flag, and an optional custom obfuscation profile ID.
final class EncryptPreset {
  static const int schemaVersion = 1;

  final EncryptionMethod encryption;
  final CompressionMethod compression;
  final SignMethod sign;
  final ObfuscationMethod obfuscation;
  final String? customProfileId;
  final bool useTag;

  const EncryptPreset._({
    required this.encryption,
    required this.compression,
    required this.sign,
    required this.obfuscation,
    required this.customProfileId,
    required this.useTag,
  });

  /// Constructs a normalized [EncryptPreset]:
  /// - Replaces non-selectable encryption methods (e.g. legacy `rsaSign`) with
  ///   [EncryptionMethod.aesGcm].
  /// - Coerces [compression] to [CompressionMethod.none] for ML-KEM.
  /// - Normalizes legacy v1 obfuscation methods via `.v2Equivalent`.
  /// - Drops [customProfileId] when [obfuscation] is not `custom`.
  factory EncryptPreset({
    required EncryptionMethod encryption,
    required CompressionMethod compression,
    required SignMethod sign,
    required ObfuscationMethod obfuscation,
    String? customProfileId,
    required bool useTag,
  }) {
    final safeEnc = encryption.isUserSelectable
        ? encryption
        : EncryptionMethod.aesGcm;
    final safeComp = safeEnc == EncryptionMethod.mlKem
        ? CompressionMethod.none
        : compression;
    final safeObf = obfuscation.v2Equivalent;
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

    return EncryptPreset._(
      encryption: safeEnc,
      compression: safeComp,
      sign: sign,
      obfuscation: finalObf,
      customProfileId: finalObf == ObfuscationMethod.custom
          ? safeProfileId
          : null,
      useTag: useTag,
    );
  }

  /// Built-in default preset: `AES-GCM • GZip • EN2 (v2) • Tag`.
  static final EncryptPreset builtInDefault = EncryptPreset(
    encryption: EncryptionMethod.aesGcm,
    compression: CompressionMethod.gZip,
    sign: SignMethod.none,
    obfuscation: ObfuscationService.defaultMethod,
    useTag: true,
  );

  bool get isBuiltInDefault => this == builtInDefault;

  /// Whether saving this preset as Default Preset warrants a confirmation
  /// warning (unencrypted `none`, or unsigned unauthenticated `aesCbc`/`aesCtr`).
  bool get isUnencryptedOrUnauthenticated =>
      encryption == EncryptionMethod.none ||
      ((encryption == EncryptionMethod.aesCbc ||
              encryption == EncryptionMethod.aesCtr) &&
          sign == SignMethod.none);

  /// Finds the saved supported custom profile referenced by [customProfileId],
  /// or returns `null` when not custom or missing/unsupported.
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

  /// Returns a usable preset against [profiles], falling back to
  /// [ObfuscationService.defaultMethod] if a referenced custom profile was
  /// deleted or is unsupported.
  EncryptPreset resolveAgainstProfiles(
    List<CustomObfuscationProfile> profiles,
  ) {
    if (obfuscation != ObfuscationMethod.custom) return this;
    if (findCustomProfile(profiles) != null) return this;
    return EncryptPreset(
      encryption: encryption,
      compression: compression,
      sign: sign,
      obfuscation: ObfuscationService.defaultMethod,
      useTag: useTag,
    );
  }

  /// Compact human-readable summary matching the Default Preset card style
  /// (e.g. `AES-GCM • GZip • EN2 (v2) • Tag`).
  String formatSubtitle({
    List<CustomObfuscationProfile> profiles = const [],
    CustomObfuscationProfile? resolvedCustomProfile,
  }) {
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
      encLabel,
      compLabel,
      obfLabel,
      if (sign != SignMethod.none) sign.displayName,
      useTag ? 'Tag' : 'No Tag',
    ].join(' • ');
  }

  EncryptPreset copyWith({
    EncryptionMethod? encryption,
    CompressionMethod? compression,
    SignMethod? sign,
    ObfuscationMethod? obfuscation,
    String? customProfileId,
    bool clearCustomProfileId = false,
    bool? useTag,
  }) {
    return EncryptPreset(
      encryption: encryption ?? this.encryption,
      compression: compression ?? this.compression,
      sign: sign ?? this.sign,
      obfuscation: obfuscation ?? this.obfuscation,
      customProfileId: clearCustomProfileId
          ? null
          : (customProfileId ?? this.customProfileId),
      useTag: useTag ?? this.useTag,
    );
  }

  Map<String, dynamic> toJson() => {
    'v': schemaVersion,
    'encryption': encryption.name,
    'compression': compression.name,
    'sign': sign.name,
    'obfuscation': obfuscation.name,
    if (customProfileId != null) 'customProfileId': customProfileId,
    'useTag': useTag,
  };

  /// Parses a versioned preset JSON map, returning `null` for unsupported
  /// schema versions or invalid payloads.
  static EncryptPreset? fromJson(Map<String, dynamic> json) {
    if (json['v'] != schemaVersion) return null;
    final encName = json['encryption'];
    final compName = json['compression'];
    final signName = json['sign'];
    final obfName = json['obfuscation'];
    final useTag = json['useTag'];
    final customProfileId = json['customProfileId'];

    if (encName is! String ||
        compName is! String ||
        signName is! String ||
        obfName is! String ||
        useTag is! bool) {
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

    return EncryptPreset(
      encryption: enc,
      compression: comp,
      sign: sign,
      obfuscation: obf,
      customProfileId: customProfileId as String?,
      useTag: useTag,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is EncryptPreset &&
          encryption == other.encryption &&
          compression == other.compression &&
          sign == other.sign &&
          obfuscation == other.obfuscation &&
          customProfileId == other.customProfileId &&
          useTag == other.useTag;

  @override
  int get hashCode => Object.hash(
    encryption,
    compression,
    sign,
    obfuscation,
    customProfileId,
    useTag,
  );
}

/// Snapshot of the last selected Encrypt screen state (schema v1).
final class LastUsedEncryptOptions {
  static const int schemaVersion = 1;

  final bool defaultEncryption;
  final EncryptPreset options;

  const LastUsedEncryptOptions({
    required this.defaultEncryption,
    required this.options,
  });

  Map<String, dynamic> toJson() => {
    'v': schemaVersion,
    'defaultEncryption': defaultEncryption,
    'options': options.toJson(),
  };

  static LastUsedEncryptOptions? fromJson(Map<String, dynamic> json) {
    if (json['v'] != schemaVersion) return null;
    final defaultEncryption = json['defaultEncryption'];
    final rawOptions = json['options'];
    if (defaultEncryption is! bool || rawOptions is! Map) return null;
    final parsed = EncryptPreset.fromJson(
      Map<String, dynamic>.from(rawOptions),
    );
    if (parsed == null) return null;
    return LastUsedEncryptOptions(
      defaultEncryption: defaultEncryption,
      options: parsed,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LastUsedEncryptOptions &&
          defaultEncryption == other.defaultEncryption &&
          options == other.options;

  @override
  int get hashCode => Object.hash(defaultEncryption, options);
}

/// Initial Encrypt screen provider values resolved before `runApp`.
final class StartupEncryptState {
  final EncryptPreset defaultPreset;
  final bool rememberLastUsedOptions;
  final bool defaultEncryption;
  final EncryptPreset activeOptions;
  final CustomObfuscationProfile? resolvedCustomProfile;

  const StartupEncryptState({
    required this.defaultPreset,
    required this.rememberLastUsedOptions,
    required this.defaultEncryption,
    required this.activeOptions,
    required this.resolvedCustomProfile,
  });

  /// Resolves startup state using the precedence:
  /// 1. Last-used snapshot when [rememberLastUsedOptions] is enabled and valid.
  /// 2. Saved [defaultPreset].
  factory StartupEncryptState.resolve({
    required EncryptPreset defaultPreset,
    required bool rememberLastUsedOptions,
    required LastUsedEncryptOptions? lastUsed,
    required List<CustomObfuscationProfile> profiles,
  }) {
    final resolvedDefault = defaultPreset.resolveAgainstProfiles(profiles);
    if (rememberLastUsedOptions && lastUsed != null) {
      final resolvedLast = lastUsed.options.resolveAgainstProfiles(profiles);
      final active = lastUsed.defaultEncryption
          ? resolvedDefault
          : resolvedLast;
      return StartupEncryptState(
        defaultPreset: resolvedDefault,
        rememberLastUsedOptions: true,
        defaultEncryption: lastUsed.defaultEncryption,
        activeOptions: active,
        resolvedCustomProfile: active.findCustomProfile(profiles),
      );
    }
    return StartupEncryptState(
      defaultPreset: resolvedDefault,
      rememberLastUsedOptions: rememberLastUsedOptions,
      defaultEncryption: true,
      activeOptions: resolvedDefault,
      resolvedCustomProfile: resolvedDefault.findCustomProfile(profiles),
    );
  }
}
