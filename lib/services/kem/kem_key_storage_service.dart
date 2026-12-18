// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'dart:convert';

import 'package:qrypt_core/qrypt_core.dart';
import '../storage/key_value_store.dart';

class KemKeyStorageService {
  final KeyValueStore _storage;
  static const String _keyPairsKey = 'kem_key_pairs';

  const KemKeyStorageService({
    KeyValueStore storage = defaultKeyValueStore,
  }) : _storage = storage;

  /// Strictly reads stored KEM key pairs, throwing on storage or JSON errors
  /// instead of returning an empty list (prevents silent keystore wipes).
  Future<List<QryptKEMKeyPair>> _readKeyPairsStrict() async {
    final String? keyPairsJson = await _storage.read(key: _keyPairsKey);
    if (keyPairsJson == null || keyPairsJson.trim().isEmpty) return [];

    final decoded = jsonDecode(keyPairsJson);
    if (decoded is! List) {
      throw const FormatException(
        'Stored KEM key pairs payload is not a JSON list',
      );
    }

    return decoded
        .map(
          (json) =>
              QryptKEMKeyPair.fromJson(Map<String, dynamic>.from(json as Map)),
        )
        .toList();
  }

  /// Retrieves all stored KEM key pairs
  Future<List<QryptKEMKeyPair>> getKeyPairs() async {
    try {
      return await _readKeyPairsStrict();
    } catch (e) {
      qryptLog('Error loading key pairs: $e');
      return [];
    }
  }

  /// Saves a single KEM key pair to storage
  Future<void> saveKeyPair(QryptKEMKeyPair keyPair) async {
    try {
      final keyPairs = await _readKeyPairsStrict();
      keyPairs.add(keyPair);
      await _saveKeyPairsList(keyPairs);
    } catch (e) {
      qryptLog('Error saving key pair: $e');
      rethrow;
    }
  }

  /// Deletes a KEM key pair by ID
  Future<void> deleteKeyPair(String id) async {
    try {
      final keyPairs = await _readKeyPairsStrict();
      keyPairs.removeWhere((kp) => kp.id == id);
      await _saveKeyPairsList(keyPairs);
    } catch (e) {
      qryptLog('Error deleting key pair: $e');
      rethrow;
    }
  }

  /// Updates an existing KEM key pair
  Future<void> updateKeyPair(QryptKEMKeyPair updatedKeyPair) async {
    try {
      final keyPairs = await _readKeyPairsStrict();
      final index = keyPairs.indexWhere((kp) => kp.id == updatedKeyPair.id);

      if (index != -1) {
        keyPairs[index] = updatedKeyPair;
        await _saveKeyPairsList(keyPairs);
      } else {
        throw Exception('Key pair with ID ${updatedKeyPair.id} not found');
      }
    } catch (e) {
      qryptLog('Error updating key pair: $e');
      rethrow;
    }
  }

  /// Retrieves a specific KEM key pair by ID
  Future<QryptKEMKeyPair?> getKeyPairById(String id) async {
    try {
      final keyPairs = await getKeyPairs();
      return keyPairs.firstWhere(
        (kp) => kp.id == id,
        orElse: () => throw StateError('Key pair not found'),
      );
    } catch (e) {
      qryptLog('Error getting key pair by ID: $e');
      return null;
    }
  }

  /// Checks if a key pair with the given name already exists
  Future<bool> keyPairNameExists(String name) async {
    try {
      final keyPairs = await getKeyPairs();
      return keyPairs.any((kp) => kp.name.toLowerCase() == name.toLowerCase());
    } catch (e) {
      qryptLog('Error checking key pair name: $e');
      return false;
    }
  }

  /// Gets key pairs filtered by name (case-insensitive search)
  Future<List<QryptKEMKeyPair>> searchKeyPairsByName(String searchTerm) async {
    try {
      final keyPairs = await getKeyPairs();
      return keyPairs
          .where(
            (kp) => kp.name.toLowerCase().contains(searchTerm.toLowerCase()),
          )
          .toList();
    } catch (e) {
      qryptLog('Error searching key pairs: $e');
      return [];
    }
  }

  /// Private helper method to save the complete list of key pairs
  Future<void> _saveKeyPairsList(List<QryptKEMKeyPair> keyPairs) async {
    try {
      final keyPairsJson = jsonEncode(
        keyPairs.map((kp) => kp.toJson()).toList(),
      );
      await _storage.write(key: _keyPairsKey, value: keyPairsJson);
    } catch (e) {
      if (kQryptDebugMode) {
        qryptLog('Error saving key pairs list: $e');
      }
      rethrow;
    }
  }
}
