import 'package:asn1lib/asn1lib.dart';
import 'package:encrypt/encrypt.dart' hide RSASigner;
import 'dart:typed_data';
import '../core_logger.dart';
import 'package:pointycastle/api.dart' hide Signer;
import 'package:pointycastle/asymmetric/api.dart';
import 'package:pointycastle/asymmetric/oaep.dart';
import 'package:pointycastle/asymmetric/rsa.dart';
import 'package:pointycastle/key_generators/rsa_key_generator.dart';
import 'package:pointycastle/random/fortuna_random.dart';
import 'package:pointycastle/key_generators/api.dart';
import 'package:pointycastle/digests/sha256.dart';
import 'package:pointycastle/signers/pss_signer.dart';
import 'package:uuid/uuid.dart';
import 'dart:convert';
import 'dart:math';

import '../../models/rsa_key_pair.dart';
import 'rsa_key_storage_service.dart';

class RSAKeyService {
  static const int minKeyBits = 2048;

  final RSAKeyStorageService _storageService;

  // Constructor with dependency injection for storage service
  RSAKeyService({RSAKeyStorageService? storageService})
    : _storageService = storageService ?? RSAKeyStorageService();

  void _assertMinKeySize(RSAPublicKey publicKey) {
    final bitLength = publicKey.modulus?.bitLength ?? 0;
    if (bitLength < minKeyBits) {
      throw ArgumentError(
        'RSA key size ($bitLength bits) is below the minimum required $minKeyBits bits.',
      );
    }
  }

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

  /// Helper method to create a secure random number generator
  FortunaRandom _createSecureRandom() {
    final secureRandom = FortunaRandom();
    final random = Random.secure();
    final seeds = <int>[];
    for (int i = 0; i < 32; i++) {
      seeds.add(random.nextInt(256));
    }
    secureRandom.seed(KeyParameter(Uint8List.fromList(seeds)));
    return secureRandom;
  }

  /// Converts an RSA public key to PKCS#8 PEM format
  String _encodePublicKeyToPem(RSAPublicKey publicKey) {
    // RSA algorithm identifier (same as before)
    final algorithmSeq = ASN1Sequence();
    final algorithmAsn1Obj = ASN1Object.fromBytes(
      Uint8List.fromList([
        0x06,
        0x09,
        0x2a,
        0x86,
        0x48,
        0x86,
        0xf7,
        0x0d,
        0x01,
        0x01,
        0x01,
      ]),
    );
    final paramsAsn1Obj = ASN1Object.fromBytes(
      Uint8List.fromList([0x05, 0x00]),
    );
    algorithmSeq.add(algorithmAsn1Obj);
    algorithmSeq.add(paramsAsn1Obj);

    final publicKeySeq = ASN1Sequence();
    publicKeySeq.add(ASN1Integer(publicKey.modulus!));
    publicKeySeq.add(ASN1Integer(publicKey.exponent!));
    final publicKeySeqBitString = ASN1BitString(publicKeySeq.encodedBytes);

    final topLevelSeq = ASN1Sequence();
    topLevelSeq.add(algorithmSeq);
    topLevelSeq.add(publicKeySeqBitString);

    final dataBase64 = base64.encode(topLevelSeq.encodedBytes);
    return '-----BEGIN PUBLIC KEY-----\n${_formatBase64(dataBase64)}\n-----END PUBLIC KEY-----';
  }

  /// Converts an RSA private key to PKCS#8 PEM format
  String _encodePrivateKeyToPem(RSAPrivateKey privateKey) {
    // Create the RSA private key sequence (PKCS#1)
    final rsaPrivateKeySeq = ASN1Sequence();
    rsaPrivateKeySeq.add(ASN1Integer(BigInt.from(0))); // version
    rsaPrivateKeySeq.add(ASN1Integer(privateKey.modulus!));
    rsaPrivateKeySeq.add(
      ASN1Integer(privateKey.publicExponent ?? BigInt.parse('65537')),
    );
    rsaPrivateKeySeq.add(ASN1Integer(privateKey.privateExponent!));
    rsaPrivateKeySeq.add(ASN1Integer(privateKey.p!));
    rsaPrivateKeySeq.add(ASN1Integer(privateKey.q!));
    rsaPrivateKeySeq.add(
      ASN1Integer(privateKey.privateExponent! % (privateKey.p! - BigInt.one)),
    );
    rsaPrivateKeySeq.add(
      ASN1Integer(privateKey.privateExponent! % (privateKey.q! - BigInt.one)),
    );
    rsaPrivateKeySeq.add(ASN1Integer(privateKey.q!.modInverse(privateKey.p!)));

    // PKCS#8 wrapper
    final version = ASN1Integer(BigInt.from(0));

    // Algorithm identifier for RSA
    final algorithmSeq = ASN1Sequence();
    final algorithmAsn1Obj = ASN1Object.fromBytes(
      Uint8List.fromList([
        0x06,
        0x09,
        0x2a,
        0x86,
        0x48,
        0x86,
        0xf7,
        0x0d,
        0x01,
        0x01,
        0x01,
      ]),
    );
    final paramsAsn1Obj = ASN1Object.fromBytes(
      Uint8List.fromList([0x05, 0x00]),
    );
    algorithmSeq.add(algorithmAsn1Obj);
    algorithmSeq.add(paramsAsn1Obj);

    // Private key as octet string
    final privateKeyOctetString = ASN1OctetString(
      rsaPrivateKeySeq.encodedBytes,
    );

    // Top-level PKCS#8 sequence
    final pkcs8Seq = ASN1Sequence();
    pkcs8Seq.add(version);
    pkcs8Seq.add(algorithmSeq);
    pkcs8Seq.add(privateKeyOctetString);

    final dataBase64 = base64.encode(pkcs8Seq.encodedBytes);
    return '-----BEGIN PRIVATE KEY-----\n${_formatBase64(dataBase64)}\n-----END PRIVATE KEY-----';
  }

  /// Formats base64 string into 64-character lines
  String _formatBase64(String base64String) {
    final regex = RegExp('.{1,64}');
    return regex
        .allMatches(base64String)
        .map((match) => match.group(0))
        .join('\n');
  }

  bool _isGenerating = false;

  /// Generates a new RSA key pair with the specified name and key size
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
      // Check if name already exists
      if (await keyPairNameExists(name)) {
        throw Exception('A key pair with the name "$name" already exists');
      }

      // Create RSA key generator
      final keyGen = RSAKeyGenerator();
      final secureRandom = _createSecureRandom();

      // Initialize key generator with parameters
      keyGen.init(
        ParametersWithRandom(
          RSAKeyGeneratorParameters(BigInt.parse('65537'), keySize, 64),
          secureRandom,
        ),
      );

      // Generate the key pair
      final keyPair = keyGen.generateKeyPair();
      final publicKey = keyPair.publicKey as RSAPublicKey;
      final privateKey = keyPair.privateKey as RSAPrivateKey;

      // Convert keys to PKCS#8 PEM format
      final publicKeyPem = _encodePublicKeyToPem(publicKey);
      final privateKeyPem = _encodePrivateKeyToPem(privateKey);

      final rsaKeyPair = RSAKeyPair(
        id: const Uuid().v4(),
        name: name,
        publicKey: publicKeyPem,
        privateKey: privateKeyPem,
        createdAt: DateTime.now(),
      );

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

  /// Imports an existing RSA key pair from PEM strings
  Future<RSAKeyPair> importKeyPair({
    required String name,
    required String publicKeyPem,
    required String privateKeyPem,
  }) async {
    try {
      // Check if name already exists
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

  /// Validates that a public and private key pair match using OAEP encryption
  bool validateKeyPair(String publicKeyPem, String privateKeyPem) {
    try {
      final parser = RSAKeyParser();
      final publicKey = parser.parse(publicKeyPem) as RSAPublicKey;
      final privateKey = parser.parse(privateKeyPem) as RSAPrivateKey;

      _assertMinKeySize(publicKey);

      // Test encryption/decryption with OAEP to validate the key pair
      final plaintext = 'test message for validation';
      final plaintextBytes = utf8.encode(plaintext);

      // Create OAEP cipher for encryption
      final cipher = OAEPEncoding.withSHA256(RSAEngine());
      cipher.init(true, PublicKeyParameter<RSAPublicKey>(publicKey));
      final encryptedBytes = cipher.process(Uint8List.fromList(plaintextBytes));

      // Create OAEP cipher for decryption
      final decryptCipher = OAEPEncoding.withSHA256(RSAEngine());
      decryptCipher.init(false, PrivateKeyParameter<RSAPrivateKey>(privateKey));
      final decryptedBytes = decryptCipher.process(encryptedBytes);

      final decrypted = utf8.decode(decryptedBytes);
      return decrypted == plaintext;
    } catch (e) {
      if (kQryptDebugMode) {
        qryptLog('Key validation error: $e');
      }
      return false;
    }
  }

  /// Encrypts plaintext using the public key with OAEP padding and SHA-256
  Future<String> encryptWithPublicKey(
    String plaintext,
    String publicKeyPem,
  ) async {
    try {
      final parser = RSAKeyParser();
      final publicKey = parser.parse(publicKeyPem) as RSAPublicKey;
      _assertMinKeySize(publicKey);

      final plaintextBytes = utf8.encode(plaintext);

      // Create OAEP cipher with SHA-256
      final cipher = OAEPEncoding.withSHA256(RSAEngine());
      cipher.init(true, PublicKeyParameter<RSAPublicKey>(publicKey));

      final encryptedBytes = cipher.process(Uint8List.fromList(plaintextBytes));
      return base64.encode(encryptedBytes);
    } catch (e) {
      if (kQryptDebugMode) {
        qryptLog('Encryption error: $e');
      }
      rethrow;
    }
  }

  /// Encrypts plaintext using a stored key pair's public key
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

  /// Decrypts ciphertext using the private key with OAEP padding and SHA-256
  Future<String> decryptWithPrivateKey(
    String ciphertext,
    String privateKeyPem,
  ) async {
    try {
      final parser = RSAKeyParser();
      final privateKey = parser.parse(privateKeyPem) as RSAPrivateKey;

      final encryptedBytes = base64.decode(ciphertext);

      // Create OAEP cipher with SHA-256
      final cipher = OAEPEncoding.withSHA256(RSAEngine());
      cipher.init(false, PrivateKeyParameter<RSAPrivateKey>(privateKey));

      final decryptedBytes = cipher.process(encryptedBytes);
      return utf8.decode(decryptedBytes);
    } catch (e) {
      if (kQryptDebugMode) {
        qryptLog('Decryption error: $e');
      }
      rethrow;
    }
  }

  /// Decrypts ciphertext using a stored key pair's private key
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

  /// Signs a message using RSA-PSS with SHA-256
  Future<String> signWithPrivateKey(
    String message,
    String privateKeyPem,
  ) async {
    try {
      final parser = RSAKeyParser();
      final privateKey = parser.parse(privateKeyPem) as RSAPrivateKey;

      final messageBytes = Uint8List.fromList(utf8.encode(message));

      final signer = PSSSigner(RSAEngine(), SHA256Digest(), SHA256Digest());
      signer.init(
        true,
        ParametersWithSaltConfiguration(
          PrivateKeyParameter<RSAPrivateKey>(privateKey),
          _createSecureRandom(),
          32,
        ),
      );

      final signature = signer.generateSignature(messageBytes);
      return base64.encode(signature.bytes);
    } catch (e) {
      qryptLog('Signing error: $e');
      rethrow;
    }
  }

  /// Signs a message using a stored key pair's private key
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

  /// Verifies a message signature using RSA-PSS with SHA-256
  Future<bool> verifyWithPublicKey(
    String message,
    String signature,
    String publicKeyPem,
  ) async {
    try {
      final parser = RSAKeyParser();
      final publicKey = parser.parse(publicKeyPem) as RSAPublicKey;

      final messageBytes = Uint8List.fromList(utf8.encode(message));
      final signatureBytes = base64.decode(signature);

      final verifier = PSSSigner(RSAEngine(), SHA256Digest(), SHA256Digest());
      verifier.init(
        false,
        ParametersWithSaltConfiguration(
          PublicKeyParameter<RSAPublicKey>(publicKey),
          _createSecureRandom(),
          32,
        ),
      );

      final pssSignature = PSSSignature(signatureBytes);
      return verifier.verifySignature(messageBytes, pssSignature);
    } catch (e) {
      if (kQryptDebugMode) {
        qryptLog('Verification error: $e');
      }
      return false;
    }
  }

  /// Verifies a message signature using a stored key pair's public key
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

  /// Gets the key size in bits for a given public key
  int getKeySize(String publicKeyPem) {
    try {
      final parser = RSAKeyParser();
      final publicKey = parser.parse(publicKeyPem) as RSAPublicKey;

      // Get the modulus from the key and calculate bit length
      final modulus = publicKey.n;
      return modulus?.bitLength ?? 0;
    } catch (e) {
      if (kQryptDebugMode) {
        qryptLog('Error getting key size: $e');
      }
      rethrow;
    }
  }

  /// Gets the key size for a stored key pair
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

  /// Encrypts data using hybrid encryption (RSA-OAEP + AES)
  /// This is useful for encrypting larger amounts of data
  Future<Map<String, String>> encryptLargeData(
    String plaintext,
    String publicKeyPem,
  ) async {
    try {
      // Generate a random AES key
      final aesKey = Key.fromSecureRandom(32);
      final iv = IV.fromSecureRandom(16);

      // Encrypt data with AES
      final aesEncrypter = Encrypter(AES(aesKey));
      final encryptedData = aesEncrypter.encrypt(plaintext, iv: iv);

      // Encrypt AES key with RSA-OAEP
      final encryptedAESKey = await encryptWithPublicKey(
        aesKey.base64,
        publicKeyPem,
      );

      return {
        'encryptedData': encryptedData.base64,
        'encryptedKey': encryptedAESKey,
        'iv': iv.base64,
      };
    } catch (e) {
      if (kQryptDebugMode) {
        qryptLog('Large data encryption error: $e');
      }
      rethrow;
    }
  }

  /// Decrypts data encrypted with hybrid encryption (RSA-OAEP + AES)
  Future<String> decryptLargeData(
    Map<String, String> encryptedPackage,
    String privateKeyPem,
  ) async {
    try {
      // Decrypt AES key with RSA-OAEP
      final aesKeyBase64 = await decryptWithPrivateKey(
        encryptedPackage['encryptedKey']!,
        privateKeyPem,
      );

      // Reconstruct AES components
      final aesKey = Key.fromBase64(aesKeyBase64);
      final iv = IV.fromBase64(encryptedPackage['iv']!);
      final encryptedData = Encrypted.fromBase64(
        encryptedPackage['encryptedData']!,
      );

      // Decrypt data with AES
      final aesEncrypter = Encrypter(AES(aesKey));
      return aesEncrypter.decrypt(encryptedData, iv: iv);
    } catch (e) {
      if (kQryptDebugMode) {
        qryptLog('Large data decryption error: $e');
      }
      rethrow;
    }
  }

  /// Encrypts large data using a stored public key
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

  /// Decrypts large data using a stored private key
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

  /// Normalizes a PEM string by standardizing line endings and removing invalid characters
  String normalizePem(String pem) {
    try {
      // Remove leading/trailing whitespace and normalize line endings to \n
      String normalized = pem.trim().replaceAll(RegExp(r'\r\n|\r|\n'), '\n');

      // Ensure PEM has correct header and footer
      if (!normalized.startsWith('-----BEGIN PUBLIC KEY-----\n') &&
          !normalized.startsWith('-----BEGIN PRIVATE KEY-----\n')) {
        throw const FormatException('Missing PEM header');
      }
      if (!normalized.endsWith('\n-----END PUBLIC KEY-----') &&
          !normalized.endsWith('\n-----END PRIVATE KEY-----')) {
        throw const FormatException('Missing PEM footer');
      }

      // Extract base64 content and validate
      final lines = normalized.split('\n');
      final base64Lines = lines
          .where(
            (line) =>
                !line.startsWith('-----BEGIN') &&
                !line.startsWith('-----END'),
          )
          .join('');
      if (base64Lines.isEmpty ||
          !RegExp(r'^[A-Za-z0-9+/=]+$').hasMatch(base64Lines)) {
        throw const FormatException('Invalid base64 content in PEM');
      }

      return normalized;
    } catch (e) {
      if (kQryptDebugMode) {
        qryptLog('PEM normalization error: $e');
      }
      rethrow;
    }
  }
}
