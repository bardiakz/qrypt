// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'package:uuid/uuid.dart';

import 'package:qrypt_core/qrypt_core.dart';
import 'rsa_key_storage_service.dart';

/// App-level RSA key manager extending stateless [RsaCryptoService] with
/// persistent [RSAKeyStorageService] CRUD and stored-key helpers.
class RSAKeyService extends RsaCryptoService {
  static const int minKeyBits = RsaCryptoService.minKeyBits;

  final RSAKeyStorageService _storageService;

  RSAKeyService({RSAKeyStorageService? storageService})
    : _storageService = storageService ?? const RSAKeyStorageService();

  // Delegate storage operations to the storage service
  Future<List<RSAKeyPair>> getKeyPairs() => _storageService.getKeyPairs();

  Future<void> saveKeyPair(RSAKeyPair keyPair) =>
      _storageService.saveKeyPair(keyPair);

  Future<void> deleteKeyPair(String id) => _storageService.deleteKeyPair(id);

  Future<void> updateKeyPair(RSAKeyPair updatedKeyPair) =>
      _storageService.updateKeyPair(updatedKeyPair);

  Future<RSAKeyPair?> getKeyPairById(String id) =>
      _storageService.getKeyPairById(id);

  Future<void> clearAllKeyPairs() => _storageService.clearAllKeyPairs();

  // Additional storage convenience methods
  Future<bool> keyPairExists(String id) => _storageService.keyPairExists(id);

  Future<int> getKeyPairsCount() => _storageService.getKeyPairsCount();

  Future<bool> keyPairNameExists(String name) =>
      _storageService.keyPairNameExists(name);

  Future<List<RSAKeyPair>> searchKeyPairsByName(String searchTerm) =>
      _storageService.searchKeyPairsByName(searchTerm);

  bool _isGenerating = false;

  /// Generates a new RSA key pair with the specified name and key size, then persists it.
  Future<RSAKeyPair> generateKeyPair(String name, {int keySize = 2048}) async {
    if (keySize < minKeyBits) {
      throw ArgumentError(
        'RSA key size ($keySize bits) must be at least $minKeyBits bits.',
      );
    }
    if (_isGenerating) {
      throw Exception('Key generation already in progress');
    }
    try {
      _isGenerating = true;
      if (await keyPairNameExists(name)) {
        throw Exception('A key pair with the name "$name" already exists');
      }

      final rsaKeyPair = createKeyPair(name, keySize: keySize);
      await saveKeyPair(rsaKeyPair);
      return rsaKeyPair;
    } catch (e) {
      _isGenerating = false;
      if (kQryptDebugMode) {
        qryptLog('Error generating key pair: $e');
      }
      rethrow;
    } finally {
      _isGenerating = false;
    }
  }

  /// Imports an existing RSA key pair from PEM strings and persists it.
  Future<RSAKeyPair> importKeyPair({
    required String name,
    required String publicKeyPem,
    required String privateKeyPem,
  }) async {
    try {
      if (await keyPairNameExists(name)) {
        throw Exception('A key pair with the name "$name" already exists');
      }

      final keyBits = getKeySize(publicKeyPem);
      if (keyBits < minKeyBits) {
        throw ArgumentError(
          'RSA key size ($keyBits bits) is below the minimum required $minKeyBits bits.',
        );
      }

      if (!validateKeyPair(publicKeyPem, privateKeyPem)) {
        throw Exception('Invalid key pair - keys do not match');
      }

      final keyPair = RSAKeyPair(
        id: const Uuid().v4(),
        name: name,
        publicKey: publicKeyPem.trim(),
        privateKey: privateKeyPem.trim(),
        createdAt: DateTime.now(),
      );

      await saveKeyPair(keyPair);
      return keyPair;
    } catch (e) {
      if (kQryptDebugMode) {
        qryptLog('Error importing key pair: $e');
      }
      rethrow;
    }
  }

  /// Encrypts plaintext using a stored key pair's public key.
  Future<String> encryptWithStoredPublicKey(
    String plaintext,
    String keyPairId,
  ) async {
    try {
      final keyPair = await getKeyPairById(keyPairId);
      if (keyPair == null) {
        throw Exception('Key pair not found');
      }
      return await encryptWithPublicKey(plaintext, keyPair.publicKey);
    } catch (e) {
      if (kQryptDebugMode) {
        qryptLog('Encryption with stored key error: $e');
      }
      rethrow;
    }
  }

  /// Decrypts ciphertext using a stored key pair's private key.
  Future<String> decryptWithStoredPrivateKey(
    String ciphertext,
    String keyPairId,
  ) async {
    try {
      final keyPair = await getKeyPairById(keyPairId);
      if (keyPair == null) {
        throw Exception('Key pair not found');
      }
      return await decryptWithPrivateKey(ciphertext, keyPair.privateKey);
    } catch (e) {
      if (kQryptDebugMode) {
        qryptLog('Decryption with stored key error: $e');
      }
      rethrow;
    }
  }

  /// Signs a message using a stored key pair's private key.
  Future<String> signWithStoredPrivateKey(
    String message,
    String keyPairId,
  ) async {
    try {
      final keyPair = await getKeyPairById(keyPairId);
      if (keyPair == null) {
        throw Exception('Key pair not found');
      }
      return await signWithPrivateKey(message, keyPair.privateKey);
    } catch (e) {
      if (kQryptDebugMode) {
        qryptLog('Signing with stored key error: $e');
      }
      rethrow;
    }
  }

  /// Verifies a message signature using a stored key pair's public key.
  Future<bool> verifyWithStoredPublicKey(
    String message,
    String signature,
    String keyPairId,
  ) async {
    try {
      final keyPair = await getKeyPairById(keyPairId);
      if (keyPair == null) {
        return false;
      }
      return await verifyWithPublicKey(message, signature, keyPair.publicKey);
    } catch (e) {
      if (kQryptDebugMode) {
        qryptLog('Verification with stored key error: $e');
      }
      return false;
    }
  }

  /// Gets the key size for a stored key pair.
  Future<int> getStoredKeySize(String keyPairId) async {
    try {
      final keyPair = await getKeyPairById(keyPairId);
      if (keyPair == null) {
        throw Exception('Key pair not found');
      }
      return getKeySize(keyPair.publicKey);
    } catch (e) {
      if (kQryptDebugMode) {
        qryptLog('Error getting stored key size: $e');
      }
      rethrow;
    }
  }

  /// Encrypts large data using a stored public key.
  Future<Map<String, String>> encryptLargeDataWithStoredKey(
    String plaintext,
    String keyPairId,
  ) async {
    try {
      final keyPair = await getKeyPairById(keyPairId);
      if (keyPair == null) {
        throw Exception('Key pair not found');
      }
      return await encryptLargeData(plaintext, keyPair.publicKey);
    } catch (e) {
      if (kQryptDebugMode) {
        qryptLog('Large data encryption with stored key error: $e');
      }
      rethrow;
    }
  }

  /// Decrypts large data using a stored private key.
  Future<String> decryptLargeDataWithStoredKey(
    Map<String, String> encryptedPackage,
    String keyPairId,
  ) async {
    try {
      final keyPair = await getKeyPairById(keyPairId);
      if (keyPair == null) {
        throw Exception('Key pair not found');
      }
      return await decryptLargeData(encryptedPackage, keyPair.privateKey);
    } catch (e) {
      if (kQryptDebugMode) {
        qryptLog('Large data decryption with stored key error: $e');
      }
      rethrow;
    }
  }
}
