import 'dart:typed_data';

import '../../models/kem_key_pair.dart';
import '../../models/kyber_models.dart';
import '../core_logger.dart';
import '../oqs_bridge.dart';

/// Stateless pure-Dart ML-KEM post-quantum cryptographic operations
/// (key generation, encapsulation, decapsulation, validation) with zero
/// persistence dependencies.
class KemCryptoService {
  final String _algorithm;
  KEM? _kem;

  KemCryptoService({String algorithm = 'ML-KEM-768'}) : _algorithm = algorithm {
    _initializeKEM();
  }

  /// Initializes the native KEM instance.
  void _initializeKEM() {
    _kem = KEM.create(_algorithm);
    if (_kem == null) {
      throw Exception('Algorithm $_algorithm not supported');
    }
  }

  /// Disposes of the underlying native KEM instance when done.
  void dispose() {
    _kem?.dispose();
    _kem = null;
  }

  /// Gets the current algorithm name.
  String get algorithm => _algorithm;

  /// Generates a new ML-KEM key pair in memory without persisting it.
  QryptKEMKeyPair createKeyPair(
    String name, {
    String? description,
    String? algorithm,
  }) {
    final targetAlgorithm = algorithm ?? _algorithm;
    KEM? kemInstance;
    bool needsDispose = false;

    if (targetAlgorithm == _algorithm && _kem != null) {
      kemInstance = _kem;
    } else {
      kemInstance = KEM.create(targetAlgorithm);
      needsDispose = true;
    }

    if (kemInstance == null) {
      throw Exception('KEM not initialized for algorithm $targetAlgorithm');
    }

    try {
      final kemKeyPair = kemInstance.generateKeyPair();
      return QryptKEMKeyPair.create(
        name: name,
        kemKeyPair: kemKeyPair,
        description: description,
        algorithm: targetAlgorithm,
      );
    } finally {
      if (needsDispose) {
        kemInstance.dispose();
      }
    }
  }

  /// Validates that a KEM key pair works by testing encapsulation/decapsulation.
  /// Automatically detects or adapts to ML-KEM-512, ML-KEM-768, or ML-KEM-1024.
  Future<bool> validateKeyPair(KEMKeyPair keyPair, {String? algorithm}) async {
    final targetAlgorithm = algorithm ??
        MLKemKeySizeExtension.fromPublicKeyLength(keyPair.publicKey.length)
            ?.displayName ??
        _algorithm;

    KEM? kemInstance;
    bool needsDispose = false;

    if (targetAlgorithm == _algorithm && _kem != null) {
      kemInstance = _kem;
    } else {
      kemInstance = KEM.create(targetAlgorithm);
      needsDispose = true;
    }

    if (kemInstance == null) return false;

    try {
      final KEMEncapsulationResult encapsulationResult = kemInstance
          .encapsulate(keyPair.publicKey);
      final decapsulatedSecret = kemInstance.decapsulate(
        encapsulationResult.ciphertext,
        keyPair.secretKey,
      );
      return _listsEqual(encapsulationResult.sharedSecret, decapsulatedSecret);
    } catch (e) {
      qryptLog('Key validation error: $e');
      return false;
    } finally {
      if (needsDispose) {
        kemInstance.dispose();
      }
    }
  }

  /// Encapsulates a shared secret using a public key.
  /// Auto-detects the matching ML-KEM algorithm from public key length (800, 1184, 1568 bytes).
  dynamic encapsulateWithPublicKey(Uint8List publicKey) {
    final targetAlgorithm =
        MLKemKeySizeExtension.fromPublicKeyLength(publicKey.length)
            ?.displayName ??
        _algorithm;

    KEM? kemInstance;
    bool needsDispose = false;

    if (targetAlgorithm == _algorithm && _kem != null) {
      kemInstance = _kem;
    } else {
      kemInstance = KEM.create(targetAlgorithm);
      needsDispose = true;
    }

    if (kemInstance == null) {
      throw Exception('KEM not initialized for algorithm $targetAlgorithm');
    }

    try {
      return kemInstance.encapsulate(publicKey);
    } catch (e) {
      qryptLog('Encapsulation error: $e');
      rethrow;
    } finally {
      if (needsDispose) {
        kemInstance.dispose();
      }
    }
  }

  /// Decapsulates a shared secret using a secret key.
  /// Auto-detects the matching ML-KEM algorithm from secret key length (1632, 2400, 3168 bytes)
  /// or ciphertext length (768, 1088, 1568 bytes).
  Uint8List decapsulateWithSecretKey(
    Uint8List ciphertext,
    Uint8List secretKey,
  ) {
    final targetAlgorithm =
        MLKemKeySizeExtension.fromSecretKeyLength(secretKey.length)
            ?.displayName ??
        MLKemKeySizeExtension.fromCiphertextLength(ciphertext.length)
            ?.displayName ??
        _algorithm;

    KEM? kemInstance;
    bool needsDispose = false;

    if (targetAlgorithm == _algorithm && _kem != null) {
      kemInstance = _kem;
    } else {
      kemInstance = KEM.create(targetAlgorithm);
      needsDispose = true;
    }

    if (kemInstance == null) {
      throw Exception('KEM not initialized for algorithm $targetAlgorithm');
    }

    try {
      return kemInstance.decapsulate(ciphertext, secretKey);
    } catch (e) {
      qryptLog('Decapsulation error: $e');
      rethrow;
    } finally {
      if (needsDispose) {
        kemInstance.dispose();
      }
    }
  }

  /// Gets algorithm information with key sizes.
  Map<String, dynamic> getAlgorithmInfo() {
    final sizes = getAlgorithmSizes(_algorithm);
    return {
      'algorithm': _algorithm,
      'isInitialized': _kem != null,
      'publicKeySize': sizes['publicKeySize'],
      'secretKeySize': sizes['secretKeySize'],
      'ciphertextSize': sizes['ciphertextSize'],
      'sharedSecretSize': sizes['sharedSecretSize'],
    };
  }

  /// Gets the expected byte sizes for ML-KEM algorithms.
  Map<String, int> getAlgorithmSizes(String algorithm) {
    switch (algorithm) {
      case 'ML-KEM-512':
        return {
          'publicKeySize': 800,
          'secretKeySize': 1632,
          'ciphertextSize': 768,
          'sharedSecretSize': 32,
        };
      case 'ML-KEM-768':
        return {
          'publicKeySize': 1184,
          'secretKeySize': 2400,
          'ciphertextSize': 1088,
          'sharedSecretSize': 32,
        };
      case 'ML-KEM-1024':
        return {
          'publicKeySize': 1568,
          'secretKeySize': 3168,
          'ciphertextSize': 1568,
          'sharedSecretSize': 32,
        };
      default:
        return {
          'publicKeySize': 0,
          'secretKeySize': 0,
          'ciphertextSize': 0,
          'sharedSecretSize': 32,
        };
    }
  }

  bool _listsEqual(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// Checks if the current KEM instance is healthy.
  bool get isHealthy {
    if (_kem == null) return false;

    try {
      final testKeyPair = _kem!.generateKeyPair();
      final encResult = _kem!.encapsulate(testKeyPair.publicKey);
      final decResult = _kem!.decapsulate(
        encResult.ciphertext,
        testKeyPair.secretKey,
      );
      return _listsEqual(encResult.sharedSecret, decResult);
    } catch (_) {
      return false;
    }
  }

  /// Reinitializes the KEM instance if needed.
  Future<void> ensureHealthy() async {
    if (!isHealthy) {
      dispose();
      _initializeKEM();
    }
  }
}
