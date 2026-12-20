// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:obfuscate/obfuscate.dart' as obfs;
import 'package:qrypt_core/qrypt_core.dart';

import '../storage/key_value_store.dart';

class CustomMapStorageService {
  CustomMapStorageService._();

  static final CustomMapStorageService instance = CustomMapStorageService._();

  KeyValueStore _storage = defaultKeyValueStore;
  static const String _storageKey = 'custom_v2_obfuscation_profiles';

  /// Overrides the backing [KeyValueStore] (pass `null` to restore
  /// [defaultKeyValueStore]).
  void setStorage(KeyValueStore? store) {
    _storage = store ?? defaultKeyValueStore;
    _initialized = false;
  }

  List<CustomObfuscationProfile> _cachedProfiles = [];
  bool _initialized = false;
  bool _loadFailed = false;

  /// Incremented whenever the in-memory profile list changes (load, save, delete).
  final ValueNotifier<int> changes = ValueNotifier<int>(0);

  void _setProfiles(List<CustomObfuscationProfile> next) {
    _cachedProfiles = next;
    TagManager.updateCustomTags(_cachedProfiles);
    changes.value++;
  }

  List<CustomObfuscationProfile> get profiles =>
      List.unmodifiable(_cachedProfiles);

  Future<List<CustomObfuscationProfile>> initialize() async {
    if (_initialized && !_loadFailed) return profiles;
    return await loadAll();
  }

  /// Loads all saved custom profiles from secure storage.
  ///
  /// Legacy records without `'kind'` load as [V2MapPayload]. Future/unknown
  /// kinds or unsupported `slot_seed` versions/revisions are preserved as
  /// [UnsupportedCustomPayload] without triggering load failure.
  Future<List<CustomObfuscationProfile>> loadAll() async {
    try {
      final raw = await _storage.read(key: _storageKey);
      if (raw == null || raw.trim().isEmpty) {
        _initialized = true;
        _loadFailed = false;
        _setProfiles([]);
        return profiles;
      }

      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        _initialized = true;
        _loadFailed = true;
        _setProfiles([]);
        return profiles;
      }

      final list = <CustomObfuscationProfile>[];
      for (final item in decoded) {
        if (item is Map) {
          final profile = CustomObfuscationProfile.fromStorageJson(
            Map<String, dynamic>.from(item),
          );
          if (profile != null) {
            list.add(profile);
          }
        }
      }

      _initialized = true;
      _loadFailed = false;
      _setProfiles(list);
      return profiles;
    } catch (e) {
      qryptLog('Error loading custom obfuscation profiles: $e');
      _initialized = true;
      _loadFailed = true;
      _setProfiles([]);
      return profiles;
    }
  }

  /// Validates, deduplicates, checks tag collisions, and persists [profile]
  /// (either [V2MapPayload] or [SlotSeedPayload]).
  Future<CustomObfuscationProfile> saveProfile(
    CustomObfuscationProfile profile, {
    bool skipCollisionCheck = false,
  }) async {
    await initialize();
    if (_loadFailed) {
      throw StateError(
        'Cannot save custom profile because existing stored profiles could not be loaded safely.',
      );
    }

    switch (profile.payload) {
      case final V2MapPayload p:
        final problems = ObfuscationService.validateV2Map(p.map);
        if (problems.isNotEmpty) {
          throw FormatException('Invalid map rules:\n${problems.join('\n')}');
        }
      case final SlotSeedPayload p:
        try {
          ObfuscationService.buildSlotCodec(
            p.seed,
            customTemplates: p.customTemplates,
          );
        } on obfs.ObfuscationException catch (e) {
          throw FormatException(e.message);
        }
      case final UnsupportedCustomPayload p:
        throw UnsupportedError(
          'Cannot save unsupported custom profile "${p.kind}": ${p.reason}',
        );
    }

    for (final existing in _cachedProfiles) {
      if (existing.contentSignature == profile.contentSignature) {
        throw StateError(
          'A custom profile with identical content already exists ("${existing.name}")',
        );
      }
    }

    if (!skipCollisionCheck) {
      final collision = TagManager.checkCustomProfileCollisions(profile);
      if (collision != null) {
        throw StateError('Custom profile tag collision detected: $collision');
      }
    }

    final updated = List<CustomObfuscationProfile>.from(_cachedProfiles)
      ..add(profile);

    await _persist(updated);
    _setProfiles(updated);

    return profile;
  }

  /// Saves a new custom 17-entry v2 substitution map.
  Future<CustomObfuscationProfile> saveMap({
    required String name,
    required Map<String, String> map,
    int poolsVersion = kV2PoolsVersion,
    bool skipCollisionCheck = false,
  }) async {
    final newProfile = CustomObfuscationProfile(
      name: name,
      map: Map.unmodifiable(map),
      poolsVersion: poolsVersion,
    );
    return saveProfile(newProfile, skipCollisionCheck: skipCollisionCheck);
  }

  /// Saves a new custom positional slot seed profile (with optional rotating
  /// [customTemplates]).
  Future<CustomObfuscationProfile> saveSlotProfile({
    required String name,
    required obfs.SlotSeed seed,
    List<String>? customTemplates,
    bool skipCollisionCheck = false,
  }) async {
    final newProfile = CustomObfuscationProfile.slotSeed(
      name: name,
      seed: seed,
      customTemplates: customTemplates,
    );
    return saveProfile(newProfile, skipCollisionCheck: skipCollisionCheck);
  }

  /// Updates an existing supported custom profile in place, preserving its
  /// original [CustomObfuscationProfile.id] and
  /// [CustomObfuscationProfile.createdAt].
  Future<CustomObfuscationProfile> updateProfile(
    CustomObfuscationProfile updated, {
    bool skipCollisionCheck = false,
  }) async {
    await initialize();
    if (_loadFailed) {
      throw StateError(
        'Cannot update custom profile because existing stored profiles could not be loaded safely.',
      );
    }

    final existingIndex = _cachedProfiles.indexWhere((p) => p.id == updated.id);
    if (existingIndex == -1) {
      throw StateError(
        'Cannot update custom profile "${updated.name}": no profile found with id "${updated.id}".',
      );
    }

    final existing = _cachedProfiles[existingIndex];
    final trimmedName = updated.name.trim();
    if (trimmedName.isEmpty) {
      throw const FormatException('Profile name must not be empty.');
    }

    final CustomObfuscationProfile preserved;
    switch (updated.payload) {
      case final V2MapPayload p:
        final problems = ObfuscationService.validateV2Map(p.map);
        if (problems.isNotEmpty) {
          throw FormatException('Invalid map rules:\n${problems.join('\n')}');
        }
        preserved = CustomObfuscationProfile(
          id: existing.id,
          name: trimmedName,
          map: Map.unmodifiable(p.map),
          poolsVersion: p.poolsVersion,
          createdAt: existing.createdAt,
        );
      case final SlotSeedPayload p:
        try {
          ObfuscationService.buildSlotCodec(
            p.seed,
            customTemplates: p.customTemplates,
          );
        } on obfs.ObfuscationException catch (e) {
          throw FormatException(e.message);
        }
        preserved = CustomObfuscationProfile.slotSeed(
          id: existing.id,
          name: trimmedName,
          seed: p.seed,
          customTemplates: p.customTemplates,
          createdAt: existing.createdAt,
        );
      case final UnsupportedCustomPayload p:
        throw UnsupportedError(
          'Cannot update unsupported custom profile "${p.kind}": ${p.reason}',
        );
    }

    for (final other in _cachedProfiles) {
      if (other.id != preserved.id &&
          other.contentSignature == preserved.contentSignature) {
        throw StateError(
          'A custom profile with identical content already exists ("${other.name}")',
        );
      }
    }

    if (!skipCollisionCheck) {
      final collision = TagManager.checkCustomProfileCollisions(
        preserved,
        excludeProfileId: preserved.id,
      );
      if (collision != null) {
        throw StateError('Custom profile tag collision detected: $collision');
      }
    }

    final nextList = List<CustomObfuscationProfile>.from(_cachedProfiles);
    nextList[existingIndex] = preserved;

    await _persist(nextList);
    _setProfiles(nextList);

    return preserved;
  }

  /// Deletes a saved custom profile by ID while preserving any remaining
  /// [UnsupportedCustomPayload] entries verbatim.
  Future<void> deleteMap(String id) async {
    await initialize();
    if (_loadFailed) {
      throw StateError(
        'Cannot delete custom map because existing stored maps could not be loaded safely.',
      );
    }
    final updated = _cachedProfiles.where((p) => p.id != id).toList();
    await _persist(updated);
    _setProfiles(updated);
  }

  /// Exports a single supported profile to indented share JSON (`v: 1` or `v: 2`).
  ///
  /// Throws [UnsupportedError] for [UnsupportedCustomPayload].
  String exportMap(CustomObfuscationProfile profile) {
    if (!profile.isSupported) {
      throw UnsupportedError(
        'Cannot export "${profile.name}": this custom profile requires a newer version of Qrypt.',
      );
    }
    return const JsonEncoder.withIndent('  ').convert(profile.toShareJson());
  }

  /// Returns the compact bare `obfslot:...` string when [profile] is a
  /// [SlotSeedPayload] using default pool templates, or `null` otherwise.
  String? exportShareableSeed(CustomObfuscationProfile profile) {
    final payload = profile.payload;
    if (payload is SlotSeedPayload && payload.customTemplates == null) {
      return payload.seed.encode();
    }
    return null;
  }

  /// Exports all supported saved profiles as a single share bundle JSON.
  ///
  /// Any [UnsupportedCustomPayload] records in storage are skipped cleanly.
  Future<String> exportAllMaps() async {
    await initialize();
    final supported = _cachedProfiles.where((p) => p.isSupported).toList();
    final bundle = {
      'v': 1,
      'maps': supported.map((p) => p.toShareJson()).toList(),
    };
    return const JsonEncoder.withIndent('  ').convert(bundle);
  }

  /// Imports a single custom profile from:
  /// 1. Bare `obfslot:...` seed string
  /// 2. Single `v: 2` slot seed share JSON
  /// 3. Single `v: 1` v2 map share JSON
  /// 4. Bundle JSON (imports the first entry)
  Future<CustomObfuscationProfile> importMap(String rawInput) async {
    await initialize();
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('Import input is empty.');
    }

    if (trimmed.startsWith('${obfs.SlotSeed.wirePrefix}:')) {
      try {
        final profile = CustomObfuscationProfile.parseShareInput(trimmed);
        return await saveProfile(profile);
      } on obfs.ObfuscationException catch (e) {
        throw FormatException(e.message);
      }
    }

    final dynamic decoded = jsonDecode(trimmed);
    if (decoded is! Map) {
      throw const FormatException('Expected JSON object or obfslot: seed.');
    }
    final map = Map<String, dynamic>.from(decoded);

    if (map['maps'] is List) {
      final list = map['maps'] as List;
      if (list.isEmpty) {
        throw const FormatException('Bundle contains no maps');
      }
      final first = list.first;
      if (first is! Map) {
        throw const FormatException('Invalid map entry in bundle');
      }
      try {
        final profile = CustomObfuscationProfile.fromShareJson(
          Map<String, dynamic>.from(first),
        );
        return await saveProfile(profile);
      } on obfs.ObfuscationException catch (e) {
        throw FormatException(e.message);
      }
    }

    try {
      final profile = CustomObfuscationProfile.fromShareJson(map);
      return await saveProfile(profile);
    } on obfs.ObfuscationException catch (e) {
      throw FormatException(e.message);
    }
  }

  /// Imports all valid profiles from a bundle JSON, a single share JSON
  /// (`v: 1` or `v: 2`), or a bare `obfslot:...` seed string.
  Future<List<CustomObfuscationProfile>> importAllMaps(String rawInput) async {
    await initialize();
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('Import input is empty.');
    }

    if (trimmed.startsWith('${obfs.SlotSeed.wirePrefix}:')) {
      return [await importMap(trimmed)];
    }

    final dynamic decoded = jsonDecode(trimmed);
    if (decoded is! Map) {
      throw const FormatException('Expected JSON object or obfslot: seed.');
    }
    final map = Map<String, dynamic>.from(decoded);

    final imported = <CustomObfuscationProfile>[];

    if (map['maps'] is List) {
      final list = map['maps'] as List;
      for (final item in list) {
        if (item is Map) {
          try {
            final profile = CustomObfuscationProfile.fromShareJson(
              Map<String, dynamic>.from(item),
            );
            final saved = await saveProfile(profile);
            imported.add(saved);
          } catch (e) {
            qryptLog('Skipping invalid profile in bundle: $e');
          }
        }
      }
    } else {
      final saved = await importMap(trimmed);
      imported.add(saved);
    }

    return imported;
  }

  Future<void> _persist(List<CustomObfuscationProfile> list) async {
    final raw = jsonEncode(list.map((p) => p.toStorageJson()).toList());
    await _storage.write(key: _storageKey, value: raw);
  }
}
