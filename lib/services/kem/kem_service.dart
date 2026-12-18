// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'dart:convert';
import 'dart:typed_data';

import 'package:qrypt_core/qrypt_core.dart';
import 'kem_key_storage_service.dart';

/// App-level ML-KEM key manager extending stateless [KemCryptoService] with
/// persistent [KemKeyStorageService] CRUD and stored-key helpers.
class KemKeyService extends KemCryptoService {
  final KemKeyStorageService _storageService;

  KemKeyService({
    KemKeyStorageService? storageService,
    super.algorithm = 'ML-KEM-768',
  }) : _storageService = storageService ?? const KemKeyStorageService();

  // Delegate storage operations to the storage service
  Future<List<QryptKEMKeyPair>> getKeyPairs() => _storageService.getKeyPairs();

  Future<void> saveKeyPair(QryptKEMKeyPair keyPair) =>
      _storageService.saveKeyPair(keyPair);

  Future<void> deleteKeyPair(String id) => _storageService.deleteKeyPair(id);

  Future<void> updateKeyPair(QryptKEMKeyPair updatedKeyPair) =>
      _storageService.updateKeyPair(updatedKeyPair);

  Future<QryptKEMKeyPair?> getKeyPairById(String id) =>
      _storageService.getKeyPairById(id);

  Future<List<QryptKEMKeyPair>> searchKeyPairsByName(String searchTerm) =>
      _storageService.searchKeyPairsByName(searchTerm);

  Future<void> clearAllKeyPairs() async {
    final keyPairs = await _storageService.getKeyPairs();
    for (final keyPair in keyPairs) {
      await _storageService.deleteKeyPair(keyPair.id);
    }
  }

  Future<bool> keyPairExists(String id) async {
    final keyPair = await _storageService.getKeyPairById(id);
    return keyPair != null;
  }

  Future<bool> keyPairNameExists(String name) async {
    final keyPairs = await _storageService.getKeyPairs();
    return keyPairs.any((kp) => kp.name.toLowerCase() == name.toLowerCase());
  }

  Future<int> getKeyPairsCount() async {
    final keyPairs = await _storageService.getKeyPairs();
    return keyPairs.length;
  }

  bool _isGenerating = false;

  /// Generates a new ML-KEM key pair with the specified name and algorithm, then persists it.
  Future<QryptKEMKeyPair> generateKeyPair(
    String name, {
    String? description,
    String? algorithm,
  }) async {
    if (_isGenerating) {
      throw Exception('Key generation already in progress');
    }

    try {
      _isGenerating = true;

      if (await keyPairNameExists(name)) {
        throw Exception('A key pair with the name "$name" already exists');
      }

      final qryptKeyPair = createKeyPair(
        name,
        description: description,
        algorithm: algorithm,
      );

      await saveKeyPair(qryptKeyPair);
      return qryptKeyPair;
    } catch (e) {
      qryptLog('Error generating key pair: $e');
      rethrow;
    } finally {
      _isGenerating = false;
    }
  }

  /// Imports an existing KEM key pair from raw bytes and persists it.
  Future<QryptKEMKeyPair> importKeyPair({
    required String name,
    required Uint8List publicKeyBytes,
    required Uint8List secretKeyBytes,
    String? description,
  }) async {
    try {
      if (await keyPairNameExists(name)) {
        throw Exception('A key pair with the name "$name" already exists');
      }

      final kemKeyPair = KEMKeyPair(
        publicKey: publicKeyBytes,
        secretKey: secretKeyBytes,
      );

      if (!await validateKeyPair(kemKeyPair)) {
        throw Exception('Invalid key pair - keys do not work together');
      }

      final qryptKeyPair = QryptKEMKeyPair.create(
        name: name,
        kemKeyPair: kemKeyPair,
        description: description,
        algorithm: algorithm,
      );

      await saveKeyPair(qryptKeyPair);
      return qryptKeyPair;
    } catch (e) {
      qryptLog('Error importing key pair: $e');
      rethrow;
    }
  }

  /// Encapsulates a shared secret using a stored key pair's public key.
  Future<dynamic> encapsulateWithStoredPublicKey(String keyPairId) async {
    try {
      final keyPair = await getKeyPairById(keyPairId);
      if (keyPair == null) {
        throw Exception('Key pair not found');
      }
      return encapsulateWithPublicKey(keyPair.publicKey);
    } catch (e) {
      qryptLog('Encapsulation with stored key error: $e');
      rethrow;
    }
  }

  /// Decapsulates a shared secret using a stored key pair's secret key.
  Future<Uint8List> decapsulateWithStoredSecretKey(
    Uint8List ciphertext,
    String keyPairId,
  ) async {
    try {
      final keyPair = await getKeyPairById(keyPairId);
      if (keyPair == null) {
        throw Exception('Key pair not found');
      }
      return decapsulateWithSecretKey(ciphertext, keyPair.secretKey);
    } catch (e) {
      qryptLog('Decapsulation with stored key error: $e');
      rethrow;
    }
  }

  /// Exports a stored key pair to a portable format (JSON with base64 encoded keys).
  Future<Map<String, dynamic>> exportKeyPair(String keyPairId) async {
    try {
      final keyPair = await getKeyPairById(keyPairId);
      if (keyPair == null) {
        throw Exception('Key pair not found');
      }

      return {
        'id': keyPair.id,
        'name': keyPair.name,
        'algorithm': keyPair.algorithm,
        'publicKey': base64Encode(keyPair.publicKey),
        'secretKey': base64Encode(keyPair.secretKey),
        'description': keyPair.description,
        'createdAt': keyPair.createdAt.toIso8601String(),
      };
    } catch (e) {
      qryptLog('Error exporting key pair: $e');
      rethrow;
    }
  }

  /// Gets storage information and statistics.
  Future<Map<String, dynamic>> getStorageInfo() async {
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
      qryptLog('Error getting storage info: $e');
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

  /// Gets key pairs sorted by creation date.
  Future<List<QryptKEMKeyPair>> getKeyPairsSortedByDate({
    bool ascending = false,
  }) async {
    try {
      final keyPairs = await getKeyPairs();
      keyPairs.sort(
        (a, b) => ascending
            ? a.createdAt.compareTo(b.createdAt)
            : b.createdAt.compareTo(a.createdAt),
      );
      return keyPairs;
    } catch (e) {
      qryptLog('Error sorting key pairs: $e');
      return [];
    }
  }

  bool _isValidKeyPairName(String name) {
    if (name.isEmpty || name.length > 100) return false;
    final validNameRegex = RegExp(r'^[a-zA-Z0-9\s\-_]+');
    return validNameRegex.hasMatch(name);
  }

  /// Creates and persists a key pair after validating its name.
  Future<QryptKEMKeyPair> generateValidatedKeyPair(
    String name, {
    String? description,
  }) async {
    if (!_isValidKeyPairName(name)) {
      throw Exception(
        'Invalid key pair name. Use only alphanumeric characters, spaces, hyphens, and underscores. Max length: 100 characters.',
      );
    }

    return generateKeyPair(name, description: description);
  }

  /// Gets a summary of all algorithms used in stored key pairs.
  Future<Map<String, int>> getAlgorithmSummary() async {
    try {
      final keyPairs = await getKeyPairs();
      final Map<String, int> summary = {};

      for (final keyPair in keyPairs) {
        final alg = keyPair.algorithm ?? 'Unknown';
        summary[alg] = (summary[alg] ?? 0) + 1;
      }

      return summary;
    } catch (e) {
      qryptLog('Error getting algorithm summary: $e');
      return {};
    }
  }
}
