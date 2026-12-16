import 'dart:typed_data';

import '../../models/ml_dsa_key_pair.dart';
import '../core_logger.dart';
import '../oqs_bridge.dart';

/// Stateless pure-Dart ML-DSA post-quantum digital signature primitives
/// (key generation, signing, verification, validation) with zero persistence
/// dependencies.
class MlDsaCryptoService {
  final String _algorithm;
  Signature? _signature;

  MlDsaCryptoService({String algorithm = 'ML-DSA-65'})
      : _algorithm = algorithm {
    _initializeSignature();
  }

  static const List<String> supportedParameterSets = [
    'ML-DSA-44',
    'ML-DSA-65',
    'ML-DSA-87',
  ];

  /// Detects the ML-DSA parameter set from a raw public key's byte length.
  static String? algorithmFromPublicKeyLength(int length) {
    switch (length) {
      case 1312:
        return 'ML-DSA-44';
      case 1952:
        return 'ML-DSA-65';
      case 2592:
        return 'ML-DSA-87';
      default:
        return null;
    }
  }

  /// Detects the ML-DSA parameter set from a raw secret key's byte length.
  static String? algorithmFromSecretKeyLength(int length) {
    switch (length) {
      case 2560:
        return 'ML-DSA-44';
      case 4032:
        return 'ML-DSA-65';
      case 4896:
        return 'ML-DSA-87';
      default:
        return null;
    }
  }

  /// Gets all supported ML-DSA algorithms reported by `liboqs`.
  static List<String> getSupportedAlgorithms() {
    return Signature.getSupportedSignatureAlgorithms()
        .where((alg) => alg.startsWith('ML-DSA'))
        .toList();
  }

  void _initializeSignature() {
    _signature = Signature.create(_algorithm);
    if (_signature == null) {
      throw Exception('ML-DSA algorithm $_algorithm not supported');
    }
  }

  /// Disposes of the underlying native Signature instance when done.
  void dispose() {
    _signature?.dispose();
    _signature = null;
  }

  /// Gets the current algorithm name.
  String get algorithm => _algorithm;

  /// Generates a new ML-DSA key pair in memory without persisting it.
  QryptMLDSAKeyPair createKeyPair(String name, {String? description}) {
    if (_signature == null) {
      throw Exception('ML-DSA Signature not initialized');
    }

    final signatureKeyPair = _signature!.generateKeyPair();
    return QryptMLDSAKeyPair.create(
      name: name,
      signatureKeyPair: signatureKeyPair,
      description: description,
      algorithm: _algorithm,
    );
  }

  /// Validates that an ML-DSA key pair works by testing sign/verify.
  Future<bool> validateKeyPair(SignatureKeyPair keyPair) async {
    if (_signature == null) return false;

    if (keyPair.publicKey.length != _signature!.publicKeyLength ||
        keyPair.secretKey.length != _signature!.secretKeyLength) {
      return false;
    }

    try {
      final testMessage = Uint8List.fromList('test message'.codeUnits);
      final signature = _signature!.sign(testMessage, keyPair.secretKey);
      return _signature!.verify(testMessage, signature, keyPair.publicKey);
    } catch (e) {
      if (kQryptDebugMode) {
        qryptLog('Key validation error: $e');
      }
      return false;
    }
  }

  /// Signs a message using a raw secret key.
  Uint8List signMessage(Uint8List message, Uint8List secretKey) {
    if (_signature == null) {
      throw Exception('ML-DSA Signature not initialized');
    }

    if (secretKey.length != _signature!.secretKeyLength) {
      throw FormatException(
        'Invalid ML-DSA secret key length (${secretKey.length} bytes) for $_algorithm; '
        'expected ${_signature!.secretKeyLength} bytes.',
      );
    }

    try {
      return _signature!.sign(message, secretKey);
    } catch (e) {
      if (kQryptDebugMode) {
        qryptLog('Signing error: $e');
      }
      rethrow;
    }
  }

  /// Verifies a signature using a raw public key.
  bool verifySignature(
    Uint8List message,
    Uint8List signature,
    Uint8List publicKey,
  ) {
    if (_signature == null) {
      throw Exception('ML-DSA Signature not initialized');
    }

    if (publicKey.length != _signature!.publicKeyLength) {
      throw FormatException(
        'Invalid ML-DSA public key length (${publicKey.length} bytes) for $_algorithm; '
        'expected ${_signature!.publicKeyLength} bytes.',
      );
    }

    try {
      return _signature!.verify(message, signature, publicKey);
    } catch (e) {
      if (kQryptDebugMode) {
        qryptLog('Verification error: $e');
      }
      rethrow;
    }
  }

  /// Gets algorithm information with key sizes.
  Map<String, dynamic> getAlgorithmInfo() {
    if (_signature == null) {
      return {
        'algorithm': _algorithm,
        'isInitialized': false,
        'publicKeySize': 0,
        'secretKeySize': 0,
        'maxSignatureSize': 0,
      };
    }

    return {
      'algorithm': _algorithm,
      'isInitialized': true,
      'publicKeySize': _signature!.publicKeyLength,
      'secretKeySize': _signature!.secretKeyLength,
      'maxSignatureSize': _signature!.maxSignatureLength,
    };
  }

  /// Gets the expected byte sizes for ML-DSA algorithms.
  Map<String, int> getAlgorithmSizes(String algorithm) {
    switch (algorithm) {
      case 'ML-DSA-44':
        return {
          'publicKeySize': 1312,
          'secretKeySize': 2560,
          'maxSignatureSize': 2420,
        };
      case 'ML-DSA-65':
        return {
          'publicKeySize': 1952,
          'secretKeySize': 4032,
          'maxSignatureSize': 3309,
        };
      case 'ML-DSA-87':
        return {
          'publicKeySize': 2592,
          'secretKeySize': 4896,
          'maxSignatureSize': 4627,
        };
      default:
        return {'publicKeySize': 0, 'secretKeySize': 0, 'maxSignatureSize': 0};
    }
  }

  /// Checks if the current Signature instance is healthy.
  bool get isHealthy {
    if (_signature == null) return false;

    try {
      final testKeyPair = _signature!.generateKeyPair();
      final testMessage = Uint8List.fromList('health check'.codeUnits);
      final signature = _signature!.sign(testMessage, testKeyPair.secretKey);
      return _signature!.verify(testMessage, signature, testKeyPair.publicKey);
    } catch (_) {
      return false;
    }
  }

  /// Reinitializes the Signature instance if needed.
  Future<void> ensureHealthy() async {
    if (!isHealthy) {
      dispose();
      _initializeSignature();
    }
  }
}
