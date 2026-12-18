// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'dart:convert';
import 'package:uuid/uuid.dart';

import 'package:qrypt_core/qrypt_core.dart';
import '../storage/key_value_store.dart';

class AesKeyStorageService implements AesKeyResolver {
  final KeyValueStore _storage;
  static const String _keysKey = 'aes_keys';
  static const String _lastUsedKeyIdKey = 'aes_last_used_key_id';

  const AesKeyStorageService({
    KeyValueStore storage = defaultKeyValueStore,
  }) : _storage = storage;

  /// Strictly reads all stored AES keys, throwing on storage or JSON errors
  /// instead of returning an empty list (prevents silent keystore wipes).
  Future<List<AESKey>> _readKeysStrict() async {
    final String? keysJson = await _storage.read(key: _keysKey);
    if (keysJson == null || keysJson.trim().isEmpty) return [];

    final decoded = jsonDecode(keysJson);
    if (decoded is! List) {
      throw const FormatException('Stored AES keys payload is not a JSON list');
    }

    return decoded
        .map((json) => AESKey.fromJson(Map<String, dynamic>.from(json as Map)))
        .toList();
  }

  @override
  Future<List<AESKey>> getSavedKeys() => getKeys();

  /// Retrieves all stored AES keys
  Future<List<AESKey>> getKeys() async {
    try {
      return await _readKeysStrict();
    } catch (e) {
      qryptLog('Error loading AES keys: $e');
      return [];
    }
  }

  /// Saves a single AES key to storage with write-then-read verification
  Future<void> saveKey(AESKey key) async {
    try {
      final keys = await _readKeysStrict();
      // Replace if existing with same id, else add
      final index = keys.indexWhere((k) => k.id == key.id);
      if (index != -1) {
        keys[index] = key;
      } else {
        keys.add(key);
      }
      await _saveKeysList(keys);

      // Write-then-read verification invariant
      final verifiedKeys = await _readKeysStrict();
      if (!verifiedKeys.any((k) => k.id == key.id && k.key == key.key)) {
        throw StateError(
          'Secure storage write verification failed for AES key "${key.name}"',
        );
      }
    } catch (e) {
      qryptLog('Error saving AES key: $e');
      rethrow;
    }
  }

  /// Deletes an AES key by ID
  Future<void> deleteKey(String id) async {
    try {
      final keys = await _readKeysStrict();
      keys.removeWhere((k) => k.id == id);
      await _saveKeysList(keys);

      final lastUsed = await getLastUsedKeyId();
      if (lastUsed == id) {
        await _storage.delete(key: _lastUsedKeyIdKey);
      }
    } catch (e) {
      qryptLog('Error deleting AES key: $e');
      rethrow;
    }
  }

  /// Updates an existing AES key
  Future<void> updateKey(AESKey updatedKey) async {
    try {
      final keys = await _readKeysStrict();
      final index = keys.indexWhere((k) => k.id == updatedKey.id);

      if (index != -1) {
        keys[index] = updatedKey;
        await _saveKeysList(keys);
      } else {
        throw Exception('AES key with ID ${updatedKey.id} not found');
      }
    } catch (e) {
      qryptLog('Error updating AES key: $e');
      rethrow;
    }
  }

  /// Retrieves an AES key by ID
  Future<AESKey?> getKeyById(String id) async {
    try {
      final keys = await getKeys();
      return keys.firstWhere((k) => k.id == id);
    } catch (e) {
      return null;
    }
  }

  /// Gets the ID of the last successfully used AES key
  @override
  Future<String?> getLastUsedKeyId() async {
    try {
      return await _storage.read(key: _lastUsedKeyIdKey);
    } catch (e) {
      qryptLog('Error reading last used AES key ID: $e');
      return null;
    }
  }

  /// Records the ID of the last successfully used AES key
  @override
  Future<void> setLastUsedKeyId(String id) async {
    try {
      await _storage.write(key: _lastUsedKeyIdKey, value: id);
    } catch (e) {
      qryptLog('Error recording last used AES key ID: $e');
    }
  }

  /// Generates and creates a new AESKey instance
  AESKey createRandomKey({required String name, int length = 32}) {
    return AESKey(
      id: const Uuid().v4(),
      name: name,
      key: generateRandomAesKey(length: length),
      createdAt: DateTime.now(),
    );
  }

  /// Deletes all stored AES keys
  Future<void> clearAllKeys() async {
    try {
      await _storage.delete(key: _keysKey);
      await _storage.delete(key: _lastUsedKeyIdKey);
    } catch (e) {
      qryptLog('Error clearing AES keys: $e');
      rethrow;
    }
  }

  /// Helper method to save the list of keys to storage
  Future<void> _saveKeysList(List<AESKey> keys) async {
    final String keysJson = jsonEncode(keys.map((k) => k.toJson()).toList());
    await _storage.write(key: _keysKey, value: keysJson);
  }
}
