// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'dart:convert';
import 'package:qrypt_core/qrypt_core.dart';
import '../storage/key_value_store.dart';

class MlDsaKeyStorageService {
  final KeyValueStore _storage;
  static const String _keyPairsKey = 'mldsa_key_pairs';

  const MlDsaKeyStorageService({
    KeyValueStore storage = defaultKeyValueStore,
  }) : _storage = storage;

  /// Strictly reads stored ML-DSA key pairs, throwing on storage or JSON errors
  /// instead of returning an empty list (prevents silent keystore wipes).
  Future<List<QryptMLDSAKeyPair>> _readKeyPairsStrict() async {
    final String? keyPairsJson = await _storage.read(key: _keyPairsKey);
    if (keyPairsJson == null || keyPairsJson.trim().isEmpty) return [];

    final decoded = jsonDecode(keyPairsJson);
    if (decoded is! List) {
      throw const FormatException(
        'Stored ML-DSA key pairs payload is not a JSON list',
      );
    }

    return decoded
        .map(
          (json) => QryptMLDSAKeyPair.fromJson(
            Map<String, dynamic>.from(json as Map),
          ),
        )
        .toList();
  }

  /// Retrieves all stored ML-DSA key pairs
  Future<List<QryptMLDSAKeyPair>> getKeyPairs() async {
    try {
      return await _readKeyPairsStrict();
    } catch (e) {
      qryptLog('Error loading ML-DSA key pairs: $e');
      return [];
    }
  }

  /// Saves a single ML-DSA key pair to storage
  Future<void> saveKeyPair(QryptMLDSAKeyPair keyPair) async {
    try {
      final keyPairs = await _readKeyPairsStrict();
      keyPairs.add(keyPair);
      await _saveKeyPairsList(keyPairs);
    } catch (e) {
      qryptLog('Error saving ML-DSA key pair: $e');
      rethrow;
    }
  }

  /// Deletes a ML-DSA key pair by ID
  Future<void> deleteKeyPair(String id) async {
    try {
      final keyPairs = await _readKeyPairsStrict();
      keyPairs.removeWhere((kp) => kp.id == id);
      await _saveKeyPairsList(keyPairs);
    } catch (e) {
      qryptLog('Error deleting ML-DSA key pair: $e');
      rethrow;
    }
  }

  /// Updates an existing ML-DSA key pair
  Future<void> updateKeyPair(QryptMLDSAKeyPair updatedKeyPair) async {
    try {
      final keyPairs = await _readKeyPairsStrict();
      final index = keyPairs.indexWhere((kp) => kp.id == updatedKeyPair.id);

      if (index != -1) {
        keyPairs[index] = updatedKeyPair;
        await _saveKeyPairsList(keyPairs);
      } else {
        throw Exception(
          'ML-DSA key pair with ID ${updatedKeyPair.id} not found',
        );
      }
    } catch (e) {
      qryptLog('Error updating ML-DSA key pair: $e');
      rethrow;
    }
  }

  /// Retrieves a specific ML-DSA key pair by ID
  Future<QryptMLDSAKeyPair?> getKeyPairById(String id) async {
    try {
      final keyPairs = await getKeyPairs();
      return keyPairs.firstWhere(
        (kp) => kp.id == id,
        orElse: () => throw StateError('ML-DSA key pair not found'),
      );
    } catch (e) {
      qryptLog('Error getting ML-DSA key pair by ID: $e');
      return null;
    }
  }

  /// Checks if a ML-DSA key pair with the given name already exists
  Future<bool> keyPairNameExists(String name) async {
    try {
      final keyPairs = await getKeyPairs();
      return keyPairs.any((kp) => kp.name.toLowerCase() == name.toLowerCase());
    } catch (e) {
      qryptLog('Error checking ML-DSA key pair name: $e');
      return false;
    }
  }

  /// Gets ML-DSA key pairs filtered by name (case-insensitive search)
  Future<List<QryptMLDSAKeyPair>> searchKeyPairsByName(
    String searchTerm,
  ) async {
    try {
      final keyPairs = await getKeyPairs();
      return keyPairs
          .where(
            (kp) => kp.name.toLowerCase().contains(searchTerm.toLowerCase()),
          )
          .toList();
    } catch (e) {
      qryptLog('Error searching ML-DSA key pairs: $e');
      return [];
    }
  }

  /// Gets ML-DSA key pairs filtered by algorithm
  Future<List<QryptMLDSAKeyPair>> getKeyPairsByAlgorithm(
    String algorithm,
  ) async {
    try {
      final keyPairs = await getKeyPairs();
      return keyPairs.where((kp) => kp.algorithm == algorithm).toList();
    } catch (e) {
      qryptLog('Error filtering ML-DSA key pairs by algorithm: $e');
      return [];
    }
  }

  /// Gets all unique algorithms used in stored key pairs
  Future<List<String>> getUsedAlgorithms() async {
    try {
      final keyPairs = await getKeyPairs();
      return keyPairs.map((kp) => kp.algorithm).toSet().toList()..sort();
    } catch (e) {
      qryptLog('Error getting used algorithms: $e');
      return [];
    }
  }

  /// Clears all stored ML-DSA key pairs
  Future<void> clearAllKeyPairs() async {
    try {
      await _storage.delete(key: _keyPairsKey);
    } catch (e) {
      qryptLog('Error clearing all ML-DSA key pairs: $e');
      rethrow;
    }
  }

  /// Gets storage statistics
  Future<Map<String, dynamic>> getStorageStats() async {
    try {
      final keyPairs = await getKeyPairs();
      final totalPublicKeySize = keyPairs.fold<int>(
        0,
        (sum, kp) => sum + kp.publicKeySize,
      );
      final totalSecretKeySize = keyPairs.fold<int>(
        0,
        (sum, kp) => sum + kp.secretKeySize,
      );

      return {
        'keyPairsCount': keyPairs.length,
        'totalPublicKeySize': totalPublicKeySize,
        'totalSecretKeySize': totalSecretKeySize,
        'totalSize': totalPublicKeySize + totalSecretKeySize,
        'algorithms': keyPairs.map((kp) => kp.algorithm).toSet().toList(),
        'averageKeyPairSize': keyPairs.isEmpty
            ? 0
            : (totalPublicKeySize + totalSecretKeySize) ~/ keyPairs.length,
      };
    } catch (e) {
      qryptLog('Error getting ML-DSA storage stats: $e');
      return {
        'keyPairsCount': 0,
        'totalPublicKeySize': 0,
        'totalSecretKeySize': 0,
        'totalSize': 0,
        'algorithms': <String>[],
        'averageKeyPairSize': 0,
      };
    }
  }

  /// Private helper method to save the complete list of key pairs
  Future<void> _saveKeyPairsList(List<QryptMLDSAKeyPair> keyPairs) async {
    try {
      final keyPairsJson = jsonEncode(
        keyPairs.map((kp) => kp.toJson()).toList(),
      );
      await _storage.write(key: _keyPairsKey, value: keyPairsJson);
    } catch (e) {
      if (kQryptDebugMode) {
        qryptLog('Error saving ML-DSA key pairs list: $e');
      }
      rethrow;
    }
  }
}
