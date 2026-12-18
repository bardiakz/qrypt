// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'dart:convert';
import 'dart:typed_data';

import 'package:qrypt_core/qrypt_core.dart';
import 'ml_dsa_key_storage_service.dart';

/// App-level ML-DSA key manager extending stateless [MlDsaCryptoService] with
/// persistent [MlDsaKeyStorageService] CRUD and stored-key helpers.
class MlDsaKeyService extends MlDsaCryptoService {
  final MlDsaKeyStorageService _storageService;

  MlDsaKeyService({
    MlDsaKeyStorageService? storageService,
    super.algorithm = 'ML-DSA-65',
  }) : _storageService = storageService ?? const MlDsaKeyStorageService();

  static const List<String> supportedParameterSets =
      MlDsaCryptoService.supportedParameterSets;

  static String? algorithmFromPublicKeyLength(int length) =>
      MlDsaCryptoService.algorithmFromPublicKeyLength(length);

  static String? algorithmFromSecretKeyLength(int length) =>
      MlDsaCryptoService.algorithmFromSecretKeyLength(length);

  static List<String> getSupportedAlgorithms() =>
      MlDsaCryptoService.getSupportedAlgorithms();

  // Delegate storage operations to the storage service
  Future<List<QryptMLDSAKeyPair>> getKeyPairs() =>
      _storageService.getKeyPairs();

  Future<void> saveKeyPair(QryptMLDSAKeyPair keyPair) =>
      _storageService.saveKeyPair(keyPair);

  Future<void> deleteKeyPair(String id) => _storageService.deleteKeyPair(id);

  Future<void> updateKeyPair(QryptMLDSAKeyPair updatedKeyPair) =>
      _storageService.updateKeyPair(updatedKeyPair);

  Future<QryptMLDSAKeyPair?> getKeyPairById(String id) =>
      _storageService.getKeyPairById(id);

  Future<List<QryptMLDSAKeyPair>> searchKeyPairsByName(String searchTerm) =>
      _storageService.searchKeyPairsByName(searchTerm);

  Future<List<QryptMLDSAKeyPair>> getKeyPairsByAlgorithm(String algorithm) =>
      _storageService.getKeyPairsByAlgorithm(algorithm);

  Future<void> clearAllKeyPairs() async {
    await _storageService.clearAllKeyPairs();
  }

  Future<bool> keyPairExists(String id) async {
    final keyPair = await _storageService.getKeyPairById(id);
    return keyPair != null;
  }

  Future<bool> keyPairNameExists(String name) async {
    return await _storageService.keyPairNameExists(name);
  }

  Future<int> getKeyPairsCount() async {
    final keyPairs = await _storageService.getKeyPairs();
    return keyPairs.length;
  }

  bool _isGenerating = false;

  /// Generates a new ML-DSA key pair with the specified name and persists it.
  Future<QryptMLDSAKeyPair> generateKeyPair(
    String name, {
    String? description,
  }) async {
    if (_isGenerating) {
      throw Exception('Key generation already in progress');
    }

    try {
      _isGenerating = true;

      if (await keyPairNameExists(name)) {
        throw Exception('A key pair with the name "$name" already exists');
      }

      final qryptKeyPair = createKeyPair(name, description: description);
      await saveKeyPair(qryptKeyPair);
      return qryptKeyPair;
    } catch (e) {
      qryptLog('Error generating ML-DSA key pair: $e');
      rethrow;
    } finally {
      _isGenerating = false;
    }
  }

  /// Imports an existing ML-DSA key pair from raw bytes and persists it.
  Future<QryptMLDSAKeyPair> importKeyPair({
    required String name,
    required Uint8List publicKeyBytes,
    required Uint8List secretKeyBytes,
    String? description,
  }) async {
    try {
      if (await keyPairNameExists(name)) {
        throw Exception('A key pair with the name "$name" already exists');
      }

      final signatureKeyPair = SignatureKeyPair(
        publicKey: publicKeyBytes,
        secretKey: secretKeyBytes,
      );

      if (!await validateKeyPair(signatureKeyPair)) {
        throw Exception('Invalid key pair - keys do not work together');
      }

      final qryptKeyPair = QryptMLDSAKeyPair.create(
        name: name,
        signatureKeyPair: signatureKeyPair,
        description: description,
        algorithm: algorithm,
      );

      await saveKeyPair(qryptKeyPair);
      return qryptKeyPair;
    } catch (e) {
      qryptLog('Error importing ML-DSA key pair: $e');
      rethrow;
    }
  }

  /// Signs a message using a stored key pair's secret key.
  Future<Uint8List> signMessageWithStoredKey(
    Uint8List message,
    String keyPairId,
  ) async {
    try {
      final keyPair = await getKeyPairById(keyPairId);
      if (keyPair == null) {
        throw Exception('Key pair not found');
      }
      if (keyPair.algorithm == algorithm) {
        return signMessage(message, keyPair.secretKey);
      }
      final scoped = MlDsaCryptoService(algorithm: keyPair.algorithm);
      try {
        return scoped.signMessage(message, keyPair.secretKey);
      } finally {
        scoped.dispose();
      }
    } catch (e) {
      if (kQryptDebugMode) {
        qryptLog('Signing with stored key error: $e');
      }
      rethrow;
    }
  }

  /// Verifies a signature using a stored key pair's public key.
  Future<bool> verifySignatureWithStoredKey(
    Uint8List message,
    Uint8List signature,
    String keyPairId,
  ) async {
    try {
      final keyPair = await getKeyPairById(keyPairId);
      if (keyPair == null) {
        throw Exception('Key pair not found');
      }
      if (keyPair.algorithm == algorithm) {
        return verifySignature(message, signature, keyPair.publicKey);
      }
      final scoped = MlDsaCryptoService(algorithm: keyPair.algorithm);
      try {
        return scoped.verifySignature(message, signature, keyPair.publicKey);
      } finally {
        scoped.dispose();
      }
    } catch (e) {
      if (kQryptDebugMode) {
        qryptLog('Verification with stored key error: $e');
      }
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
      qryptLog('Error exporting ML-DSA key pair: $e');
      rethrow;
    }
  }

  /// Gets storage information and statistics.
  Future<Map<String, dynamic>> getStorageInfo() async {
    try {
      return await _storageService.getStorageStats();
    } catch (e) {
      qryptLog('Error getting ML-DSA storage info: $e');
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
  Future<List<QryptMLDSAKeyPair>> getKeyPairsSortedByDate({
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
      qryptLog('Error sorting ML-DSA key pairs: $e');
      return [];
    }
  }

  bool _isValidKeyPairName(String name) {
    if (name.isEmpty || name.length > 100) return false;
    final validNameRegex = RegExp(r'^[a-zA-Z0-9\s\-_]+$');
    return validNameRegex.hasMatch(name);
  }

  /// Creates and persists a key pair after validating its name.
  Future<QryptMLDSAKeyPair> generateValidatedKeyPair(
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
        final alg = keyPair.algorithm;
        summary[alg] = (summary[alg] ?? 0) + 1;
      }

      return summary;
    } catch (e) {
      qryptLog('Error getting ML-DSA algorithm summary: $e');
      return {};
    }
  }

  /// Signs a string message using a stored key pair.
  Future<Uint8List> signStringMessage(String message, String keyPairId) async {
    final messageBytes = Uint8List.fromList(utf8.encode(message));
    return signMessageWithStoredKey(messageBytes, keyPairId);
  }

  /// Verifies a string message signature using a stored key pair.
  Future<bool> verifyStringMessage(
    String message,
    Uint8List signature,
    String keyPairId,
  ) async {
    final messageBytes = Uint8List.fromList(utf8.encode(message));
    return verifySignatureWithStoredKey(messageBytes, signature, keyPairId);
  }

  /// Batch sign multiple messages with the same stored key.
  Future<List<Uint8List>> batchSignMessages(
    List<Uint8List> messages,
    String keyPairId,
  ) async {
    final List<Uint8List> signatures = [];

    for (final message in messages) {
      final signature = await signMessageWithStoredKey(message, keyPairId);
      signatures.add(signature);
    }

    return signatures;
  }

  /// Batch verify multiple message-signature pairs with the same stored key.
  Future<List<bool>> batchVerifySignatures(
    List<Uint8List> messages,
    List<Uint8List> signatures,
    String keyPairId,
  ) async {
    if (messages.length != signatures.length) {
      throw Exception(
        'Messages and signatures lists must have the same length',
      );
    }

    final List<bool> results = [];

    for (int i = 0; i < messages.length; i++) {
      final isValid = await verifySignatureWithStoredKey(
        messages[i],
        signatures[i],
        keyPairId,
      );
      results.add(isValid);
    }

    return results;
  }
}
