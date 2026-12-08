import 'dart:convert';
import 'package:encrypt/encrypt.dart' as encrypt;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:qrypt/services/oqs_bridge.dart';
import 'package:qrypt/models/encryption_method.dart';
import 'package:qrypt/models/exceptions.dart';
import 'package:qrypt/models/kem_key_pair.dart';
import 'package:qrypt/services/compression.dart';
import 'package:qrypt/services/kem/kem_service.dart';
import 'package:qrypt/services/rsa/rsa_key_service.dart';
import 'package:qrypt/services/tag_manager.dart';
import '../models/Qrypt.dart';
import '../models/aes_key.dart';
import '../models/compression_method.dart';
import '../models/obfuscation_method.dart';
import '../models/sign_method.dart';
import '../pages/widgets/custom_map_picker_dialog.dart';
import '../pages/widgets/ml_dsa/ml_dsa_key_selection_dialog.dart';
import '../pages/widgets/ml_kem/kem_key_selection_dialog.dart';
import '../pages/widgets/rsa/RSA_key_selection_dialog.dart';
import '../pages/widgets/rsa/rsa_public_key_input_dialog.dart';
import 'aes/aes_key_storage_service.dart';
import 'aes_encryption.dart';
import 'memory_wiper.dart';
import 'ml_dsa/ml_dsa_key_service.dart';
import 'obfuscation/obfuscation_service.dart';
import '../resources/global_resources.dart';

class InputHandler {
  Qrypt handleCompression(Qrypt qrypt) {
    Uint8List compText;
    switch (qrypt.getCompressionMethod()) {
      case CompressionMethod.none:
        compText = utf8.encode(qrypt.text);
        qrypt.compressedText = compText;
        return qrypt;
      case CompressionMethod.gZip:
        compText = Compression.gZipCompress(utf8.encode(qrypt.text));
        qrypt.compressedText = compText;
        return qrypt;
      case CompressionMethod.lZ4:
        compText = Compression.lz4Compress(utf8.encode(qrypt.text));
        qrypt.compressedText = compText;
        return qrypt;
      case CompressionMethod.brotli:
        compText = Compression.brotliCompress(utf8.encode(qrypt.text));
        qrypt.compressedText = compText;
        return qrypt;
      case CompressionMethod.zstd:
        compText = Compression.zstdCompress(utf8.encode(qrypt.text));
        qrypt.compressedText = compText;
        return qrypt;
    }
  }

  Future<Qrypt> handleEncrypt(Qrypt qrypt) async {
    final encMethod = qrypt.getEncryptionMethod();
    final isAes =
        encMethod == EncryptionMethod.aesCbc ||
        encMethod == EncryptionMethod.aesCtr ||
        encMethod == EncryptionMethod.aesGcm;

    encrypt.Key? useKey;
    if (isAes) {
      if (!qrypt.useCustomKey ||
          qrypt.customKey.isEmpty ||
          qrypt.customKey == 'noCustomKey') {
        throw const MissingKeyException(
          'An AES key is required for encryption. Please select or generate an AES key.',
        );
      }
      useKey = parseAesKey(qrypt.customKey);
    }

    String? encryptedText = qrypt.text;
    bool usesMappedObfuscation = qrypt.getObfuscationMethod().isHexMapped;

    bool usesBase64Obfuscation =
        qrypt.getObfuscationMethod() == ObfuscationMethod.b64;
    switch (qrypt.getEncryptionMethod()) {
      case EncryptionMethod.none:
        if (qrypt.getObfuscationMethod() == ObfuscationMethod.none) {
          qrypt.text = base64.encode(qrypt.compressedText);
        } else if (usesMappedObfuscation) {
          // For mapped obfuscations, convert to hex using StringBuffer for efficiency
          StringBuffer hexBuffer = StringBuffer();
          for (var byte in qrypt.compressedText) {
            hexBuffer.write(byte.toRadixString(16).padLeft(2, '0'));
          }
          qrypt.text = hexBuffer.toString();
        } else if (usesBase64Obfuscation) {
          // For b64 obfuscation, keep as raw bytes (don't pre-encode)
          qrypt.text = String.fromCharCodes(qrypt.compressedText);
        } else {
          // For other obfuscations (rot13, xor, etc.), use base64
          qrypt.text = base64.encode(qrypt.compressedText);
        }
        return qrypt;
      case EncryptionMethod.aesCbc:
        Map<String, String> encMap = Aes.encryptAesCbc(
          qrypt.compressedText,
          useKey!,
        );
        encryptedText = '${encMap['ciphertext']}:${encMap['iv']!}';
        qrypt.text = encryptedText;
        return qrypt;

      case EncryptionMethod.aesCtr:
        Map<String, String> encMap = Aes.encryptAesCtr(
          qrypt.compressedText,
          useKey!,
        );
        encryptedText = '${encMap['ciphertext']}:${encMap['iv']!}';
        qrypt.text = encryptedText;
        return qrypt;
      case EncryptionMethod.aesGcm:
        Map<String, String> encMap = Aes.encryptAesGcm(
          qrypt.compressedText,
          useKey!,
        );
        encryptedText = '${encMap['ciphertext']}:${encMap['iv']!}';
        qrypt.text = encryptedText;
        return qrypt;
      case EncryptionMethod.rsa:
        try {
          // Check if a valid RSA public key is provided
          if (qrypt.rsaReceiverPublicKey.isEmpty ||
              qrypt.rsaReceiverPublicKey == "noPublicKey" ||
              !qrypt.rsaReceiverPublicKey.contains('BEGIN PUBLIC KEY')) {
            throw Exception('No valid RSA public key provided for encryption');
          }

          final rsaKeyService = RSAKeyService();

          // RSA-OAEP-SHA256 max raw plaintext = (keyBits / 8) - 2*32 - 2
          // Because compressedText is Base64-encoded before OAEP encryption
          // (4 ASCII chars per 3 input bytes, rounded up), the maximum
          // compressed payload size that fits in maxOaepBytes is
          // (maxOaepBytes ~/ 4) * 3.
          final keyBits = rsaKeyService.getKeySize(qrypt.rsaReceiverPublicKey);
          if (keyBits < RSAKeyService.minKeyBits) {
            throw FormatException(
              'RSA public key size ($keyBits bits) is below the minimum required ${RSAKeyService.minKeyBits} bits.',
            );
          }
          final maxOaepBytes = (keyBits ~/ 8) - 66;
          final maxCompressedBytes = (maxOaepBytes ~/ 4) * 3;
          if (qrypt.compressedText.length > maxCompressedBytes) {
            throw RsaPayloadTooLargeException(
              maxBytes: maxCompressedBytes,
              actualBytes: qrypt.compressedText.length,
            );
          }

          // Convert compressed bytes to string for RSA encryption
          String textToEncrypt = base64.encode(qrypt.compressedText);
          String encryptedResult = await rsaKeyService.encryptWithPublicKey(
            textToEncrypt,
            qrypt.rsaReceiverPublicKey,
          );

          // FIXED: Convert RSA result to appropriate format for obfuscation
          if (usesMappedObfuscation) {
            // Convert base64 RSA result to hex for mapped obfuscations
            Uint8List rsaBytes = base64.decode(encryptedResult);
            StringBuffer hexBuffer = StringBuffer();
            for (var byte in rsaBytes) {
              hexBuffer.write(byte.toRadixString(16).padLeft(2, '0'));
            }
            qrypt.text = hexBuffer.toString();
          } else if (usesBase64Obfuscation) {
            // For b64 obfuscation, decode base64 to raw string
            Uint8List rsaBytes = base64.decode(encryptedResult);
            qrypt.text = String.fromCharCodes(rsaBytes);
          } else {
            // For other obfuscations, keep as base64
            qrypt.text = encryptedResult;
          }

          return qrypt;
        } on RsaPayloadTooLargeException {
          rethrow;
        } catch (e) {
          if (kDebugMode) {
            print('RSA encryption failed: $e');
          }
          throw Exception('RSA encryption failed: $e');
        }
      case EncryptionMethod.rsaSign:
        try {
          if (qrypt.rsaReceiverPublicKey.isEmpty ||
              qrypt.rsaReceiverPublicKey == 'noPublicKey' ||
              !qrypt.rsaReceiverPublicKey.contains('BEGIN PUBLIC KEY')) {
            throw Exception('No valid RSA public key provided for encryption');
          }

          final normalizedPrivateKey = qrypt.rsaKeyPair.privateKey
              .trim()
              .replaceAll(RegExp(r'\r\n|\r|\n'), '\n');
          if (normalizedPrivateKey.isEmpty ||
              normalizedPrivateKey == 'n' ||
              !normalizedPrivateKey.contains('BEGIN PRIVATE KEY')) {
            throw Exception('No valid RSA private key provided for encryption');
          }

          RSAKeyService rsa = RSAKeyService();
          String textToEncrypt = base64.encode(qrypt.compressedText);

          //sign the data
          final String signature = await rsa.signWithPrivateKey(
            textToEncrypt,
            normalizedPrivateKey,
          );

          // Create a package containing both original data and signature
          final Map<String, String> signedPackage = {
            'data': textToEncrypt,
            'signature': signature,
          };

          // Convert to JSON string
          final String packageJson = jsonEncode(signedPackage);

          // encrypt the entire package using hybrid encryption
          Map<String, String> encryptedPackage = await rsa.encryptLargeData(
            packageJson,
            qrypt.rsaReceiverPublicKey,
          );

          // Combine the encrypted package into a single string
          String encryptedResult =
              '${encryptedPackage['encryptedData']}:${encryptedPackage['encryptedKey']}:${encryptedPackage['iv']}';

          // Convert RSA result to appropriate format for obfuscation
          if (usesMappedObfuscation) {
            Uint8List rsaBytes = utf8.encode(encryptedResult);
            StringBuffer hexBuffer = StringBuffer();
            for (var byte in rsaBytes) {
              hexBuffer.write(byte.toRadixString(16).padLeft(2, '0'));
            }
            qrypt.text = hexBuffer.toString();
          } else if (usesBase64Obfuscation) {
            qrypt.text = encryptedResult;
          } else {
            qrypt.text = base64.encode(utf8.encode(encryptedResult));
          }

          return qrypt;
        } catch (e) {
          if (kDebugMode) {
            print('RSA+Sign encryption failed: $e');
          }
          throw Exception('RSA+Sign encryption failed: $e');
        }
      case EncryptionMethod.mlKem:
        if (qrypt.kemReceiverPublicKey.isEmpty ||
            qrypt.kemReceiverPublicKey == 'noPublicKey') {
          throw Exception(
            'Recipient ML-KEM public key is required for KEM key exchange',
          );
        }

        final KemKeyService kem = KemKeyService();
        Uint8List recipientPublicKeyBytes;
        try {
          recipientPublicKeyBytes = base64.decode(qrypt.kemReceiverPublicKey.trim());
        } catch (e) {
          throw FormatException('Invalid Base64 format for ML-KEM public key: $e');
        }

        if (recipientPublicKeyBytes.length != 800 &&
            recipientPublicKeyBytes.length != 1184 &&
            recipientPublicKeyBytes.length != 1568) {
          throw FormatException(
            'Invalid ML-KEM public key length (${recipientPublicKeyBytes.length} bytes). '
            'Expected 800 (ML-KEM-512), 1184 (ML-KEM-768), or 1568 (ML-KEM-1024) bytes.',
          );
        }

        final encResult = kem.encapsulateWithPublicKey(recipientPublicKeyBytes);
        qrypt.ciphertext = encResult.ciphertext;
        qrypt.kemSharedSecret = encResult.sharedSecret;

        // Format KEM ciphertext (1088 bytes) for obfuscation
        if (usesMappedObfuscation) {
          final hexBuffer = StringBuffer();
          for (final byte in encResult.ciphertext) {
            hexBuffer.write(byte.toRadixString(16).padLeft(2, '0'));
          }
          qrypt.text = hexBuffer.toString();
        } else if (usesBase64Obfuscation) {
          qrypt.text = String.fromCharCodes(encResult.ciphertext);
        } else {
          qrypt.text = base64.encode(encResult.ciphertext);
        }
        return qrypt;
    }
  }

  Future<Qrypt> handleSign(Qrypt qrypt) async {
    switch (qrypt.getSignMethod()) {
      case SignMethod.none:
        return qrypt;
      case SignMethod.rsaPss:
        final rsa = RSAKeyService();
        final rawPrivateKey = (qrypt.rsaSignKeyPair != null &&
                qrypt.rsaSignKeyPair!.privateKey.isNotEmpty
            ? qrypt.rsaSignKeyPair!.privateKey
            : qrypt.rsaKeyPair.privateKey)
            .trim();
        final normalizedPrivateKey =
            rawPrivateKey.replaceAll(RegExp(r'\r\n|\r|\n'), '\n');

        if (normalizedPrivateKey.isEmpty ||
            normalizedPrivateKey == 'n' ||
            !normalizedPrivateKey.contains('BEGIN PRIVATE KEY')) {
          throw Exception('No valid RSA private key provided for signing');
        }

        bool usesMappedObfuscation = qrypt.getObfuscationMethod().isHexMapped;
        bool usesBase64Obfuscation =
            qrypt.getObfuscationMethod() == ObfuscationMethod.b64;

        Uint8List originalMessage;
        if (qrypt.getEncryptionMethod() == EncryptionMethod.none) {
          if (qrypt.getObfuscationMethod() == ObfuscationMethod.none) {
            originalMessage = utf8.encode(qrypt.text);
          } else if (usesMappedObfuscation) {
            List<int> bytes = [];
            try {
              for (int i = 0; i < qrypt.text.length; i += 2) {
                String hexByte = qrypt.text.substring(i, i + 2);
                bytes.add(int.parse(hexByte, radix: 16));
              }
            } catch (e) {
              if (kDebugMode) {
                print('Hex parsing error in RSA sign: $e');
              }
              throw FormatException('Invalid hex format for signing');
            }
            originalMessage = Uint8List.fromList(bytes);
          } else if (usesBase64Obfuscation) {
            originalMessage = Uint8List.fromList(qrypt.text.codeUnits);
          } else {
            originalMessage = base64Decode(qrypt.text);
          }
        } else {
          try {
            originalMessage = utf8.encode(qrypt.text);
          } catch (e) {
            if (kDebugMode) {
              print('UTF8 encode error in RSA sign: $e');
            }
            throw Exception('Invalid data for signing');
          }
        }

        final String messageToSign = base64Encode(originalMessage);
        final String signature = await rsa.signWithPrivateKey(
          messageToSign,
          normalizedPrivateKey,
        );

        Map<String, String> signedPackage = {
          'message': messageToSign,
          'signature': signature,
        };

        String signedPackageJson = jsonEncode(signedPackage);
        Uint8List signedPackageBytes = utf8.encode(signedPackageJson);

        if (usesMappedObfuscation) {
          StringBuffer hexBuffer = StringBuffer();
          for (var byte in signedPackageBytes) {
            hexBuffer.write(byte.toRadixString(16).padLeft(2, '0'));
          }
          qrypt.text = hexBuffer.toString();
          if (qrypt.text.length % 2 != 0) {
            qrypt.text = '0${qrypt.text}';
          }
        } else if (usesBase64Obfuscation) {
          qrypt.text = String.fromCharCodes(signedPackageBytes);
        } else {
          qrypt.text = base64Encode(signedPackageBytes);
        }

        return qrypt;
      case SignMethod.mlDsa:
        if (qrypt.dsaKeyPair == null || qrypt.dsaKeyPair!.secretKey.isEmpty) {
          throw Exception('No valid ML-DSA key pair provided for signing');
        }

        final secretKey = qrypt.dsaKeyPair!.secretKey;
        final detectedSignAlgorithm =
            MlDsaKeyService.algorithmFromSecretKeyLength(secretKey.length);
        if (detectedSignAlgorithm == null) {
          throw FormatException(
            'Invalid ML-DSA secret key length (${secretKey.length} bytes). '
            'Expected 2560 (ML-DSA-44), 4032 (ML-DSA-65), or 4896 (ML-DSA-87) bytes.',
          );
        }

        // Determine the format based on obfuscation method
        bool usesMappedObfuscation = qrypt.getObfuscationMethod().isHexMapped;

        bool usesBase64Obfuscation =
            qrypt.getObfuscationMethod() == ObfuscationMethod.b64;

        Uint8List originalMessage;

        // Extract the original message based on current format
        // Note: At this point, qrypt.text contains the encrypted data in string format
        // For AES: "ciphertext:iv" format
        // For no encryption with mapped obfuscation: hex string

        if (qrypt.getEncryptionMethod() == EncryptionMethod.none) {
          // Only for no encryption case, handle format conversion
          if (qrypt.getObfuscationMethod() == ObfuscationMethod.none) {
            originalMessage = utf8.encode(qrypt.text);
          } else if (usesMappedObfuscation) {
            // Convert hex string back to bytes
            List<int> bytes = [];
            try {
              for (int i = 0; i < qrypt.text.length; i += 2) {
                String hexByte = qrypt.text.substring(i, i + 2);
                bytes.add(int.parse(hexByte, radix: 16));
              }
            } catch (e) {
              if (kDebugMode) {
                print('Hex parsing error in sign: $e');
              }
              throw FormatException('Invalid hex format for signing');
            }
            originalMessage = Uint8List.fromList(bytes);
          } else if (usesBase64Obfuscation) {
            // Convert string back to bytes
            originalMessage = Uint8List.fromList(qrypt.text.codeUnits);
          } else {
            // Decode base64 to get original bytes
            originalMessage = base64Decode(qrypt.text);
          }
        } else {
          // For encrypted data (AES, RSA, etc.), the text is already in the correct format
          // Just convert the string to bytes for signing
          try {
            originalMessage = utf8.encode(qrypt.text);
          } catch (e) {
            if (kDebugMode) {
              print('UTF8 encode error in sign: $e');
            }
            throw Exception('Invalid data for signing');
          }
        }

        // Sign the original message using the key's exact ML-DSA parameter set
        final MlDsaKeyService dsa = MlDsaKeyService(
          algorithm: detectedSignAlgorithm,
        );
        final Uint8List signature;
        try {
          signature = dsa.signMessage(originalMessage, secretKey);
        } finally {
          dsa.dispose();
        }

        // Create signed package
        Map<String, String> signedPackage = {
          'message': base64Encode(originalMessage),
          'signature': base64Encode(signature),
        };

        // Encode the signed package and convert to appropriate format
        String signedPackageJson = jsonEncode(signedPackage);
        Uint8List signedPackageBytes = utf8.encode(signedPackageJson);

        // Format according to obfuscation method
        if (usesMappedObfuscation) {
          // Convert to hex for mapped obfuscations
          StringBuffer hexBuffer = StringBuffer();
          for (var byte in signedPackageBytes) {
            hexBuffer.write(byte.toRadixString(16).padLeft(2, '0'));
          }
          qrypt.text = hexBuffer.toString();

          if (kDebugMode) {
            print(
              'DSA Sign - Generated hex string length: ${qrypt.text.length}',
            );
            print(
              'DSA Sign - Encryption method: ${qrypt.getEncryptionMethod()}',
            );
          }

          // Verify the hex string has even length (should always be true)
          if (qrypt.text.length % 2 != 0) {
            if (kDebugMode) {
              print(
                'Warning: Generated hex string has odd length: ${qrypt.text.length}',
              );
            }
            // Pad with leading zero if odd
            qrypt.text = '0${qrypt.text}';
          }
        } else if (usesBase64Obfuscation) {
          // Keep as raw string for b64 obfuscation
          qrypt.text = String.fromCharCodes(signedPackageBytes);
        } else {
          // Use base64 for other obfuscations
          qrypt.text = base64Encode(signedPackageBytes);
        }

        return qrypt;
    }
  }

  Qrypt handleObfs(Qrypt qrypt) {
    if (qrypt.getObfuscationMethod() == ObfuscationMethod.custom) {
      final map = qrypt.customMap;
      if (map == null || map.isEmpty) {
        throw StateError(
          'Custom obfuscation selected but no custom map provided',
        );
      }
      final codec = ObfuscationService.buildV2Codec(map);
      qrypt.text = codec.encode(qrypt.text);
      return qrypt;
    }
    qrypt.text = ObfuscationService.obfuscate(
      qrypt.getObfuscationMethod(),
      qrypt.text,
    );
    return qrypt;
  }

  Qrypt handleDeObfs(Qrypt qrypt) {
    if (qrypt.getObfuscationMethod() == ObfuscationMethod.custom) {
      final map = qrypt.customMap;
      if (map == null || map.isEmpty) {
        throw StateError(
          'Custom obfuscation selected but no custom map provided',
        );
      }
      final codec = ObfuscationService.buildV2Codec(map);
      qrypt.text = codec.decode(qrypt.text);
      return qrypt;
    }
    qrypt.text = ObfuscationService.deobfuscate(
      qrypt.getObfuscationMethod(),
      qrypt.text,
    );
    return qrypt;
  }

  Future<Qrypt> handleVerify(Qrypt qrypt, [BuildContext? context]) async {
    switch (qrypt.getSignMethod()) {
      case SignMethod.none:
        return qrypt;
      case SignMethod.rsaPss:
        final rsa = RSAKeyService();

        try {
          final rawKey = (qrypt.rsaVerifyPublicKey != null &&
                  qrypt.rsaVerifyPublicKey!.isNotEmpty)
              ? qrypt.rsaVerifyPublicKey
              : (qrypt.rsaSenderPublicKey.isNotEmpty &&
                      qrypt.rsaSenderPublicKey != 'noPublicKey')
                  ? qrypt.rsaSenderPublicKey
                  : null;

          if (rawKey == null || rawKey.isEmpty) {
            throw const FormatException(
              'RSA public key is required for signature verification.',
            );
          }

          final normalizedPublicKey =
              rawKey.trim().replaceAll(RegExp(r'\r\n|\r|\n'), '\n');

          if (!normalizedPublicKey.contains('BEGIN PUBLIC KEY')) {
            throw const FormatException(
              'Invalid RSA public key format for signature verification.',
            );
          }

          bool usesMappedObfuscation = qrypt.getObfuscationMethod().isHexMapped;
          bool usesBase64Obfuscation =
              qrypt.getObfuscationMethod() == ObfuscationMethod.b64;

          String packageJson;

          if (usesMappedObfuscation) {
            String hexString = qrypt.text;
            if (hexString.length % 2 != 0) {
              throw FormatException(
                'Invalid hex string length: ${hexString.length}. Hex strings must have even length.',
              );
            }

            List<int> bytes = [];
            try {
              for (int i = 0; i < hexString.length; i += 2) {
                String hexByte = hexString.substring(i, i + 2);
                bytes.add(int.parse(hexByte, radix: 16));
              }
              packageJson = utf8.decode(bytes);
            } catch (e) {
              if (kDebugMode) {
                print('Hex parsing or UTF8 decode error in RSA verify: $e');
              }
              throw FormatException('Invalid format in verification: $e');
            }
          } else if (usesBase64Obfuscation) {
            try {
              packageJson = utf8.decode(qrypt.text.codeUnits);
            } catch (e) {
              if (kDebugMode) {
                print('UTF8 decode error in RSA verify (base64): $e');
              }
              throw Exception('Invalid data in verification');
            }
          } else {
            try {
              packageJson = utf8.decode(base64Decode(qrypt.text));
            } catch (e) {
              if (kDebugMode) {
                print('Base64 or UTF8 decode error in RSA verify: $e');
              }
              throw Exception('Invalid data in verification');
            }
          }

          Map<String, dynamic> signedPackage = jsonDecode(packageJson);
          if (!signedPackage.containsKey('message') ||
              !signedPackage.containsKey('signature')) {
            throw const FormatException(
              'Malformed signed package: missing message or signature.',
            );
          }

          final String messageToVerify = signedPackage['message'];
          final String signature = signedPackage['signature'];

          bool isValid = await rsa.verifyWithPublicKey(
            messageToVerify,
            signature,
            normalizedPublicKey,
          );

          if (!isValid) {
            throw const FormatException(
              'RSA-PSS signature verification failed. Message may have been altered or forged (or was signed with an older version of Qrypt).',
            );
          }

          if (context != null && context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('RSA signature verification successful ✓'),
                backgroundColor: Colors.green,
              ),
            );
          }
          if (kDebugMode) {
            print('RSA signature verification successful ✓');
          }

          Uint8List originalMessage = base64Decode(messageToVerify);
          if (qrypt.getEncryptionMethod() == EncryptionMethod.none) {
            qrypt.deCompressedText = originalMessage;
            qrypt.text = "BINARY_DATA_PLACEHOLDER";
          } else {
            try {
              String originalDataString = utf8.decode(originalMessage);
              qrypt.text = originalDataString;
            } catch (e) {
              qrypt.deCompressedText = originalMessage;
              qrypt.text = "BINARY_DATA_PLACEHOLDER";
            }
          }
        } catch (e) {
          if (context != null && context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Error during RSA verification: $e'),
                backgroundColor: Colors.red,
              ),
            );
          }
          if (kDebugMode) {
            print('Error during RSA verification: $e');
          }
          throw Exception('RSA verification failed: $e');
        }

        return qrypt;
      case SignMethod.mlDsa:
        MlDsaKeyService? dsa;
        try {
          // CHECK: Ensure public key is available before verification
          if (qrypt.dsaVerifyPublicKey == null ||
              qrypt.dsaVerifyPublicKey!.isEmpty) {
            throw const FormatException(
              'ML-DSA public key is required for signature verification.',
            );
          }

          final verifyPubKey = qrypt.dsaVerifyPublicKey!;
          final detectedVerifyAlgorithm =
              MlDsaKeyService.algorithmFromPublicKeyLength(verifyPubKey.length);
          if (detectedVerifyAlgorithm == null) {
            throw FormatException(
              'Invalid ML-DSA public key length (${verifyPubKey.length} bytes). '
              'Expected 1312 (ML-DSA-44), 1952 (ML-DSA-65), or 2592 (ML-DSA-87) bytes.',
            );
          }
          dsa = MlDsaKeyService(algorithm: detectedVerifyAlgorithm);

          // Determine format and decode accordingly
          bool usesMappedObfuscation = qrypt.getObfuscationMethod().isHexMapped;

          bool usesBase64Obfuscation =
              qrypt.getObfuscationMethod() == ObfuscationMethod.b64;

          String packageJson;

          if (usesMappedObfuscation) {
            // Convert hex back to bytes then to string
            String hexString = qrypt.text;

            if (kDebugMode) {
              print(
                'DSA Verify - Original hex string length: ${hexString.length}',
              );
              print(
                'DSA Verify - Hex string preview: ${hexString.length > 100 ? "${hexString.substring(0, 100)}..." : hexString}',
              );
            }

            // Ensure hex string has even length
            if (hexString.length % 2 != 0) {
              if (kDebugMode) {
                print(
                  'DSA Verify - ERROR: Hex string has odd length: ${hexString.length}',
                );
                print(
                  'DSA Verify - Last 50 chars: ${hexString.substring(hexString.length - 50)}',
                );
              }
              throw FormatException(
                'Invalid hex string length: ${hexString.length}. Hex strings must have even length.',
              );
            }

            List<int> bytes = [];
            try {
              for (int i = 0; i < hexString.length; i += 2) {
                String hexByte = hexString.substring(i, i + 2);
                bytes.add(int.parse(hexByte, radix: 16));
              }
              packageJson = utf8.decode(bytes);
            } catch (e) {
              if (kDebugMode) {
                print('Hex parsing or UTF8 decode error in verify: $e');
              }
              throw FormatException('Invalid format in verification: $e');
            }
          } else if (usesBase64Obfuscation) {
            // Convert string back to bytes then decode
            try {
              packageJson = utf8.decode(qrypt.text.codeUnits);
            } catch (e) {
              if (kDebugMode) {
                print('UTF8 decode error in verify (base64): $e');
              }
              throw Exception('Invalid data in verification');
            }
          } else {
            // Decode base64 then convert to string
            try {
              packageJson = utf8.decode(base64Decode(qrypt.text));
            } catch (e) {
              if (kDebugMode) {
                print('Base64 or UTF8 decode error in verify: $e');
              }
              throw Exception('Invalid data in verification');
            }
          }

          // Parse the signed package
          Map<String, dynamic> signedPackage = jsonDecode(packageJson);

          // Extract message and signature
          Uint8List originalMessage = base64Decode(signedPackage['message']);
          Uint8List signature = base64Decode(signedPackage['signature']);

          if (kDebugMode) {
            print(
              'DSA Verify - Original message length: ${originalMessage.length}',
            );
            print(
              'DSA Verify - Original message preview: ${originalMessage.take(50).map((b) => b.toRadixString(16).padLeft(2, '0')).join('')}',
            );

            // Try to decode as string to see if it's text data
            try {
              String messageAsString = utf8.decode(originalMessage);
              print(
                'DSA Verify - Message as string preview: ${messageAsString.length > 100 ? "${messageAsString.substring(0, 100)}..." : messageAsString}',
              );
            } catch (e) {
              print(
                'DSA Verify - Message is not valid UTF-8 text (likely binary data)',
              );
            }
          }

          // Verify the signature - now safe to use ! operator
          bool isValid = dsa.verifySignature(
            originalMessage, // The original message
            signature, // The signature
            qrypt.dsaVerifyPublicKey!, // The public key for verification
          );

          if (!isValid) {
            throw const FormatException(
              'ML-DSA signature verification failed. Message may have been altered or forged.',
            );
          }

          if (context != null && context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('DSA signature verification successful ✓'),
                backgroundColor: Colors.green,
              ),
            );
          }
          if (kDebugMode) {
            print('DSA signature verification successful ✓');
          }

          // Return the original message - this should be the encrypted data (like "ciphertext:iv")
          // or compressed binary data for encryption.none
          if (qrypt.getEncryptionMethod() == EncryptionMethod.none) {
            // For no encryption, the original message is compressed binary data
            // We need to set it in qrypt.deCompressedText for decompression to work
            qrypt.deCompressedText = originalMessage;
            // Set a placeholder text that won't be used
            qrypt.text = "BINARY_DATA_PLACEHOLDER";

            if (kDebugMode) {
              print(
                'DSA Verify - Set binary data for decompression, length: ${originalMessage.length}',
              );
            }
          } else {
            // For encrypted data, convert back to string format for further processing
            try {
              String originalDataString = utf8.decode(originalMessage);
              qrypt.text = originalDataString;

              if (kDebugMode) {
                print(
                  'DSA Verify - Set encrypted data string: ${originalDataString.length > 50 ? "${originalDataString.substring(0, 50)}..." : originalDataString}',
                );
              }
            } catch (e) {
              if (kDebugMode) {
                print(
                  'DSA Verify - Failed to decode as UTF-8, treating as binary: $e',
                );
              }
              // If it fails to decode as UTF-8, treat as binary
              qrypt.deCompressedText = originalMessage;
              qrypt.text = "BINARY_DATA_PLACEHOLDER";
            }
          }
        } catch (e) {
          if (context != null && context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Error during DSA verification: $e'),
                backgroundColor: Colors.red,
              ),
            );
          }
          if (kDebugMode) {
            print('Error during DSA verification: $e');
          }
          throw Exception('DSA verification failed: $e');
        } finally {
          dsa?.dispose();
        }

        return qrypt;
    }
  }

  Future<Qrypt> handleDecrypt(Qrypt qrypt, [BuildContext? buildContext]) async {
    if (qrypt.text == "BINARY_DATA_PLACEHOLDER") {
      if (kDebugMode) {
        print(
          'Decrypt - Using data from DSA verification, length: ${qrypt.deCompressedText.length}',
        );
      }
      return qrypt; // Skip decryption as data is already decompressed
    }

    bool usesMappedObfuscation = qrypt.getObfuscationMethod().isHexMapped;

    bool usesBase64Obfuscation =
        qrypt.getObfuscationMethod() == ObfuscationMethod.b64;

    switch (qrypt.getEncryptionMethod()) {
      case EncryptionMethod.none:
        if (usesMappedObfuscation) {
          // Convert hex back to bytes
          List<int> bytes = [];
          try {
            for (int i = 0; i < qrypt.text.length; i += 2) {
              String hexByte = qrypt.text.substring(i, i + 2);
              bytes.add(int.parse(hexByte, radix: 16));
            }
          } catch (e) {
            if (kDebugMode) {
              print('Hex parsing error in decrypt: $e');
            }
            throw FormatException('Invalid hex format in decryption');
          }
          qrypt.deCompressedText = Uint8List.fromList(bytes);
        } else if (usesBase64Obfuscation) {
          // For b64 obfuscation, convert string back to bytes
          qrypt.deCompressedText = Uint8List.fromList(qrypt.text.codeUnits);
        } else {
          // For other obfuscations, decode base64
          qrypt.deCompressedText = base64.decode(qrypt.text);
        }
        return qrypt;

      case EncryptionMethod.aesCbc:
      case EncryptionMethod.aesCtr:
      case EncryptionMethod.aesGcm:
        List<String> parts = parseByColon(qrypt.text);
        if (parts.length != 2) {
          throw FormatException(
            'Invalid AES format - expected format: ciphertext:iv',
          );
        }

        // STEP 1: Direct decryption if a key was already supplied
        if (qrypt.useCustomKey &&
            qrypt.customKey.isNotEmpty &&
            qrypt.customKey != 'noCustomKey') {
          final decryptKey = parseAesKey(qrypt.customKey);
          final decryptedData = _decryptWithAESKey(
            qrypt.getEncryptionMethod(),
            parts[0],
            parts[1],
            decryptKey,
          );

          if (decryptedData != null) {
            qrypt.deCompressedText = decryptedData;
            return qrypt;
          }

          // If pre-selected key fails:
          // For CBC/CTR, if no dialog context is available, fail closed immediately.
          // Otherwise, fall through so the user can select/provide the correct key (Step 3).
          if (qrypt.getEncryptionMethod() != EncryptionMethod.aesGcm &&
              (buildContext == null || !buildContext.mounted)) {
            throw Exception('AES decryption failed: invalid key');
          }
        }

        // STEP 2: Key was not provided.
        // For AES-GCM (AEAD), trial-decrypt against saved keys (last-used first)
        if (qrypt.getEncryptionMethod() == EncryptionMethod.aesGcm) {
          try {
            final storage = const AesKeyStorageService();
            final savedKeys = await storage.getKeys();
            final lastUsedId = await storage.getLastUsedKeyId();

            if (lastUsedId != null) {
              final lastIdx = savedKeys.indexWhere((k) => k.id == lastUsedId);
              if (lastIdx > 0) {
                final lastKey = savedKeys.removeAt(lastIdx);
                savedKeys.insert(0, lastKey);
              }
            }

            for (final savedKey in savedKeys) {
              try {
                final decryptedData = _decryptWithAESKey(
                  EncryptionMethod.aesGcm,
                  parts[0],
                  parts[1],
                  parseAesKey(savedKey.key),
                );
                if (decryptedData != null) {
                  qrypt.deCompressedText = decryptedData;
                  qrypt.customKey = savedKey.key;
                  qrypt.useCustomKey = true;
                  if (kDebugMode) {
                    print(
                      '✓ Decryption successful with saved key: ${savedKey.name}',
                    );
                  }
                  return qrypt;
                }
              } catch (_) {
                // Ignore trial decryption error on GCM
              }
            }
          } catch (e) {
            if (kDebugMode) {
              print(
                'Trial decryption against saved keys encountered error: $e',
              );
            }
          }
        }

        // STEP 3: Prompt user for key if context is available
        if (buildContext != null && buildContext.mounted) {
          final enteredKey = await _showCustomKeyDialog(buildContext);
          if (enteredKey != null && enteredKey.isNotEmpty) {
            final customEncryptKey = parseAesKey(enteredKey);
            final decryptedData = _decryptWithAESKey(
              qrypt.getEncryptionMethod(),
              parts[0],
              parts[1],
              customEncryptKey,
            );

            if (decryptedData != null) {
              qrypt.deCompressedText = decryptedData;
              qrypt.customKey = enteredKey;
              qrypt.useCustomKey = true;
              try {
                final storage = const AesKeyStorageService();
                final savedKeys = await storage.getKeys();
                final matches = savedKeys.where((k) => k.key == enteredKey);
                if (matches.isNotEmpty) {
                  await storage.setLastUsedKeyId(matches.first.id);
                }
              } catch (_) {}
              return qrypt;
            } else {
              throw Exception(
                'Decryption failed: invalid key or authentication mismatch. '
                '(If this ciphertext was encrypted with Qrypt v4\'s default key, please use a v4.x release).',
              );
            }
          } else {
            throw const MissingKeyException(
              'Decryption cancelled: no AES key was provided.',
            );
          }
        } else {
          throw const MissingKeyException(
            'An AES key is required for decryption. Please select or supply a key.',
          );
        }

      case EncryptionMethod.rsa:
        try {
          if (qrypt.rsaKeyPair.privateKey.isEmpty ||
              qrypt.rsaKeyPair.privateKey == "noPrivateKey") {
            throw Exception('No valid RSA private key provided for decryption');
          }

          RSAKeyService rsa = RSAKeyService();
          String rsaInputText;
          if (usesMappedObfuscation) {
            // Convert hex back to base64
            List<int> bytes = [];
            try {
              for (int i = 0; i < qrypt.text.length; i += 2) {
                String hexByte = qrypt.text.substring(i, i + 2);
                bytes.add(int.parse(hexByte, radix: 16));
              }
            } catch (e) {
              if (kDebugMode) {
                print('Hex parsing error in RSA decrypt: $e');
              }
              throw FormatException('Invalid hex format in RSA decryption');
            }
            rsaInputText = base64.encode(bytes);
          } else if (usesBase64Obfuscation) {
            // Convert raw string back to base64
            rsaInputText = base64.encode(qrypt.text.codeUnits);
          } else {
            // Already in base64 format
            rsaInputText = qrypt.text;
          }

          // Decrypt the RSA encrypted text
          String decryptedResult = await rsa.decryptWithPrivateKey(
            rsaInputText,
            qrypt.rsaKeyPair.privateKey,
          );

          // The decrypted result is base64 encoded compressed data
          qrypt.deCompressedText = base64.decode(decryptedResult);
          return qrypt;
        } catch (e) {
          if (kDebugMode) {
            print('RSA decryption failed: $e');
          }
          throw Exception('RSA decryption failed: $e');
        }

      case EncryptionMethod.rsaSign:
        try {
          // Validate keys
          if (qrypt.rsaKeyPair.privateKey.isEmpty ||
              qrypt.rsaKeyPair.privateKey == 'noPrivateKey' ||
              !qrypt.rsaKeyPair.privateKey.contains('BEGIN PRIVATE KEY')) {
            throw Exception('No valid RSA private key provided for decryption');
          }

          if (qrypt.rsaSenderPublicKey.isEmpty ||
              qrypt.rsaSenderPublicKey == 'noPublicKey' ||
              !qrypt.rsaSenderPublicKey.contains('BEGIN PUBLIC KEY') ||
              qrypt.rsaSenderPublicKey == 'n') {
            throw Exception(
              'No valid RSA public key provided for signature verification',
            );
          }

          RSAKeyService rsa = RSAKeyService();

          // Convert obfuscated text back to encrypted format
          String rsaInputText;
          if (usesMappedObfuscation) {
            List<int> bytes = [];
            try {
              for (int i = 0; i < qrypt.text.length; i += 2) {
                String hexByte = qrypt.text.substring(i, i + 2);
                bytes.add(int.parse(hexByte, radix: 16));
              }
              rsaInputText = utf8.decode(bytes);
            } catch (e) {
              if (kDebugMode) {
                print(
                  'Hex parsing or UTF8 decode error in RSA+Sign decrypt: $e',
                );
              }
              throw FormatException(
                'Invalid format in RSA+Sign decryption: $e',
              );
            }
          } else if (usesBase64Obfuscation) {
            rsaInputText = qrypt.text;
          } else {
            try {
              rsaInputText = utf8.decode(base64.decode(qrypt.text));
            } catch (e) {
              if (kDebugMode) {
                print('Base64 or UTF8 decode error in RSA+Sign decrypt: $e');
              }
              throw Exception('Invalid data in RSA+Sign decryption');
            }
          }

          // Parse the hybrid encryption format
          List<String> parts = parseByColon(rsaInputText);
          if (parts.length != 3) {
            throw FormatException(
              'Invalid RSA+Sign hybrid encryption format. Expected format: encryptedData:encryptedKey:iv',
            );
          }

          // Reconstruct the encrypted package
          Map<String, String> encryptedPackage = {
            'encryptedData': parts[0],
            'encryptedKey': parts[1],
            'iv': parts[2],
          };

          // Decrypt the package
          String decryptedPackageJson = await rsa.decryptLargeData(
            encryptedPackage,
            qrypt.rsaKeyPair.privateKey,
          );

          // Parse the JSON package
          Map<String, dynamic> signedPackage = jsonDecode(decryptedPackageJson);
          String originalData = signedPackage['data'];
          String signature = signedPackage['signature'];

          // Verify the signature
          bool isSignatureValid = await rsa.verifyWithPublicKey(
            originalData,
            signature,
            qrypt.rsaSenderPublicKey,
          );

          if (!isSignatureValid) {
            throw const FormatException(
              'RSA signature verification failed. Message may have been altered or forged.',
            );
          }

          if (kDebugMode) {
            print('Signature verification successful ✓');
          }
          if (buildContext != null && buildContext.mounted) {
            ScaffoldMessenger.of(buildContext).showSnackBar(
              const SnackBar(
                content: Text('Signature verification successful ✓'),
                backgroundColor: Colors.green,
              ),
            );
          }

          // The original data is base64 encoded compressed data
          qrypt.deCompressedText = base64.decode(originalData);
          return qrypt;
        } catch (e) {
          if (kDebugMode) {
            print('RSA+Sign decryption failed: $e');
          }
          throw Exception('RSA+Sign decryption failed: $e');
        }
      case EncryptionMethod.mlKem:
        try {
          if (qrypt.kemKeyPair == null ||
              qrypt.kemKeyPair!.secretKey.isEmpty) {
            if (buildContext != null && buildContext.mounted) {
              final selectedKeyPair = await showKemKeySelectionDialog(
                context: buildContext,
                primaryColor: Colors.blue,
                title: 'Select Decryption Key',
                message:
                    'Please select an ML-KEM key pair to decapsulate this secret.',
                publicKeyRequired: false,
              );
              if (selectedKeyPair != null) {
                qrypt.kemKeyPair = selectedKeyPair;
              }
            }
            if (qrypt.kemKeyPair == null ||
                qrypt.kemKeyPair!.secretKey.isEmpty) {
              throw Exception('No valid ML-KEM key pair provided for decapsulation');
            }
          }

          Uint8List ciphertextBytes;
          if (usesMappedObfuscation) {
            List<int> bytes = [];
            try {
              for (int i = 0; i < qrypt.text.length; i += 2) {
                String hexByte = qrypt.text.substring(i, i + 2);
                bytes.add(int.parse(hexByte, radix: 16));
              }
            } catch (e) {
              if (kDebugMode) {
                print('Hex parsing error in ML-KEM decapsulation: $e');
              }
              throw FormatException('Invalid hex format in ML-KEM decapsulation');
            }
            ciphertextBytes = Uint8List.fromList(bytes);
          } else if (usesBase64Obfuscation) {
            ciphertextBytes = Uint8List.fromList(qrypt.text.codeUnits);
          } else {
            try {
              ciphertextBytes = base64.decode(qrypt.text.trim());
            } catch (e) {
              throw FormatException('Invalid Base64 format in ML-KEM decapsulation: $e');
            }
          }

          final skLength = qrypt.kemKeyPair!.secretKey.length;
          final ctLength = ciphertextBytes.length;
          final bool isMismatch = (ctLength == 768 && skLength != 1632) ||
              (ctLength == 1088 && skLength != 2400) ||
              (ctLength == 1568 && skLength != 3168);
          if (isMismatch) {
            throw FormatException(
              'Key mismatch: Selected key "${qrypt.kemKeyPair!.name}" (${qrypt.kemKeyPair!.algorithm ?? "$skLength-byte key"}) '
              'does not match the ciphertext parameter set ($ctLength bytes).',
            );
          }

          final KemKeyService kem = KemKeyService();
          final sharedSecret = kem.decapsulateWithSecretKey(
            ciphertextBytes,
            qrypt.kemKeyPair!.secretKey,
          );

          qrypt.kemSharedSecret = sharedSecret;
          qrypt.ciphertext = ciphertextBytes;
          qrypt.text = base64.encode(sharedSecret);
          qrypt.deCompressedText = Uint8List.fromList(utf8.encode(qrypt.text));
          return qrypt;
        } catch (e) {
          if (kDebugMode) {
            print('ML-KEM decapsulation failed: $e');
          }
          throw Exception('ML-KEM decapsulation failed: $e');
        }
    }
  }

  Qrypt handleDeCompression(Qrypt qrypt) {
    final compMethod = qrypt.getCompressionMethod();
    final List<int> previousBytes = qrypt.deCompressedText;
    final List<int> rawBytes;

    try {
      rawBytes = switch (compMethod) {
        CompressionMethod.none => previousBytes,
        CompressionMethod.gZip => Compression.gZipDeCompress(previousBytes),
        CompressionMethod.lZ4 => Compression.lz4DeCompress(previousBytes),
        CompressionMethod.brotli => Compression.brotliDeCompress(previousBytes),
        CompressionMethod.zstd => Compression.zstdDeCompress(previousBytes),
      };
    } on DecompressionBombException catch (e) {
      MemoryWiper.wipeBytes(previousBytes);
      qrypt.deCompressedText = const <int>[];
      throw FormatException(
        'Decompression aborted: Payload exceeds safety limit of '
        '${(e.maxBytes / (1024 * 1024)).toStringAsFixed(0)} MB.',
      );
    } on FormatException catch (e) {
      if (kDebugMode) {
        debugPrint(
          'Decompression failed (${compMethod.name}, '
          '${previousBytes.length} input bytes): ${e.message}',
        );
      }
      MemoryWiper.wipeBytes(previousBytes);
      qrypt.deCompressedText = const <int>[];
      final isAuthenticated =
          qrypt.getEncryptionMethod() == EncryptionMethod.aesGcm;
      final hint = isAuthenticated
          ? 'AES-GCM authentication succeeded, so the stream failed inside the ${compMethod.name} decoder.'
          : 'The payload may be truncated, corrupted, or decrypted with the wrong key.';
      throw FormatException(
        'Decompression (${compMethod.name}) failed: ${e.message}. $hint',
      );
    }

    if (!identical(previousBytes, rawBytes)) {
      MemoryWiper.wipeBytes(previousBytes);
    }

    final Uint8List plaintextBytes =
        rawBytes is Uint8List ? rawBytes : Uint8List.fromList(rawBytes);
    if (!identical(rawBytes, plaintextBytes)) {
      MemoryWiper.wipeBytes(rawBytes);
    }

    try {
      qrypt.text = utf8.decode(plaintextBytes);
    } on FormatException catch (e) {
      if (kDebugMode) {
        debugPrint('UTF-8 decode failed after ${compMethod.name} decompression: $e');
      }
      if (compMethod == CompressionMethod.none) {
        qrypt.text = '';
      } else {
        throw FormatException(
          'Decompressed bytes are not valid UTF-8: ${e.message}',
        );
      }
    } finally {
      MemoryWiper.wipeBytes(plaintextBytes);
      qrypt.deCompressedText = const <int>[];
    }
    return qrypt;
  }

  Future<Qrypt> handleProcess(Qrypt qrypt) async {
    qrypt = handleCompression(qrypt);

    qrypt = await handleEncrypt(qrypt);

    if (qrypt.getSignMethod() != SignMethod.none) {
      qrypt = await handleSign(qrypt);
    }
    qrypt.text = qrypt.tag + qrypt.text;
    qrypt = handleObfs(qrypt);
    return qrypt;
  }

  Future<Qrypt> handleDeProcess(
    BuildContext? context,
    Qrypt qrypt,
    bool useTag,
  ) async {
    Color primaryColor = Colors.blue;
    if (!useTag) {
      qrypt = handleDeObfs(qrypt);
      if (qrypt.getSignMethod() != SignMethod.none) {
        qrypt = await handleVerify(qrypt, context);
      }
      final decryptContext =
          (context != null && context.mounted) ? context : null;
      qrypt = await handleDecrypt(qrypt, decryptContext);
      qrypt = handleDeCompression(qrypt);
    } else {
      String? tag = TagManager.matchedTag(qrypt.text);
      if (tag != null) {
        if (kDebugMode) {
          print('tag is $tag');
        }
        qrypt.text = qrypt.text.substring(tag.length);
        if (kDebugMode) {
          print('tag removed text: ${qrypt.text}');
        }
        final methods = TagManager.getMethodsFromTag(tag);
        qrypt.obfuscation = methods!.obfuscation;
        qrypt.encryption = methods.encryption;
        qrypt.compression = methods.compression;
        qrypt.sign = methods.sign;
        qrypt = handleDeObfs(qrypt);
      } else {
        // Check saved custom map tags
        final customMatch = TagManager.matchedCustomTag(qrypt.text);
        if (customMatch != null) {
          final matchedTag = customMatch.tag;
          final details = customMatch.match;
          if (kDebugMode) {
            print('custom tag matched: $matchedTag (map: ${details.profile.name})');
          }
          qrypt.text = qrypt.text.substring(matchedTag.length);
          qrypt.obfuscation = ObfuscationMethod.custom;
          qrypt.encryption = details.methods.encryption;
          qrypt.compression = details.methods.compression;
          qrypt.sign = details.methods.sign;
          qrypt.customMap = details.profile.map;
          qrypt = handleDeObfs(qrypt);
        } else if (context != null) {
          // Fallback: prompt user to pick or import a custom map
          final selectedProfile = await showCustomMapPickerDialog(
            context,
            title: 'Custom Map Required',
            message:
                'No matching built-in or known custom tag found. If this message uses a custom map, please select or import it.',
          );
          if (selectedProfile == null) {
            throw const FormatException('Invalid tag format');
          }

          final mapTags = TagManager.computeCustomTagsForMap(selectedProfile.map);
          String? foundTag;
          CustomTagMethods? foundMethods;
          for (final entry in mapTags.entries) {
            if (qrypt.text.startsWith(entry.key)) {
              foundTag = entry.key;
              foundMethods = entry.value;
              break;
            }
          }

          if (foundTag != null) {
            qrypt.text = qrypt.text.substring(foundTag.length);
            qrypt.obfuscation = ObfuscationMethod.custom;
            qrypt.encryption = foundMethods!.encryption;
            qrypt.compression = foundMethods.compression;
            qrypt.sign = foundMethods.sign;
            qrypt.customMap = selectedProfile.map;
            qrypt = handleDeObfs(qrypt);
          } else {
            throw const FormatException(
              'The selected custom map does not match this message.',
            );
          }
        } else {
          throw const FormatException('Invalid tag format');
        }
      }
      if (qrypt.sign == SignMethod.rsaPss) {
        final hasKey = (qrypt.rsaVerifyPublicKey != null &&
                qrypt.rsaVerifyPublicKey!.isNotEmpty) ||
            (qrypt.rsaSenderPublicKey.isNotEmpty &&
                qrypt.rsaSenderPublicKey != 'noPublicKey');
        if (!hasKey) {
          if (context == null || !context.mounted) {
            throw Exception(
              'Decryption cancelled: No context to select RSA verification key',
            );
          }
          String? rsaSenderPublicKey = await showRSAPublicKeyInputDialog(
            context: context,
            primaryColor: primaryColor,
            title: 'Select RSA Verification Key',
            message:
                'This content was signed with RSA-PSS. Please select or paste the sender\'s public key for verification.',
          );
          if (rsaSenderPublicKey == null || rsaSenderPublicKey.isEmpty) {
            throw Exception('Decryption cancelled: No key selected');
          }
          qrypt.rsaVerifyPublicKey = rsaSenderPublicKey;
        }
      }
      if (qrypt.sign == SignMethod.mlDsa) {
        final hasKey =
            qrypt.dsaVerifyPublicKey != null &&
            qrypt.dsaVerifyPublicKey!.isNotEmpty;
        if (!hasKey) {
          if (context == null || !context.mounted) {
            throw Exception(
              'Decryption cancelled: No context to select ML-DSA key',
            );
          }
          String? dsaSenderPublicKey = await showMlDsaPublicKeyInputDialog(
            context: context,
            primaryColor: primaryColor,
            title: 'Select Verification Key',
            message:
                'This content was signed with DSA. Please select the appropriate key pair for verification.',
          );
          if (dsaSenderPublicKey == null) {
            throw Exception('Decryption cancelled: No key pair selected');
          }
          qrypt.dsaVerifyPublicKey = base64Decode(dsaSenderPublicKey);
        }
      }
      if (context != null && !context.mounted) {
        throw Exception('Decryption cancelled: UI context no longer mounted');
      }
      if (qrypt.getSignMethod() != SignMethod.none) {
        qrypt = await handleVerify(qrypt, context);
      }
      if (qrypt.encryption == EncryptionMethod.rsa ||
          qrypt.encryption == EncryptionMethod.rsaSign) {
        if (qrypt.rsaKeyPair.privateKey.isEmpty ||
            qrypt.rsaKeyPair.privateKey == 'noPrivateKey') {
          if (context == null || !context.mounted) {
            throw Exception(
              'Decryption cancelled: No context to select RSA key',
            );
          }
          final selectedKeyPair = await showRSAKeySelectionDialog(
            context: context,
            primaryColor: primaryColor,
            title: 'Select Decryption Key',
            message:
                'This content was encrypted with RSA. Please select the appropriate key pair for decryption.',
            publicKeyRequired: qrypt.encryption == EncryptionMethod.rsaSign,
            onPublicKeySelected: (key) {
              qrypt.rsaSenderPublicKey = key;
            },
          );
          if (selectedKeyPair == null) {
            throw Exception('Decryption cancelled: No key pair selected');
          }
          qrypt.rsaKeyPair = selectedKeyPair;
        }
      }
      if (context != null && !context.mounted) {
        throw Exception('Decryption cancelled: UI context no longer mounted');
      }
      if (qrypt.encryption == EncryptionMethod.mlKem) {
        if (qrypt.kemKeyPair == null ||
            qrypt.kemKeyPair!.secretKey.isEmpty) {
          if (context == null || !context.mounted) {
            throw Exception(
              'Decryption cancelled: No context to select ML-KEM key',
            );
          }
          final selectedKeyPair = await showKemKeySelectionDialog(
            context: context,
            primaryColor: primaryColor,
            title: 'Select Decryption Key',
            message:
                'This content was encrypted with ML-KEM. Please select the appropriate key pair for decapsulation.',
            publicKeyRequired: false,
          );
          if (selectedKeyPair == null) {
            throw Exception('Decryption cancelled: No key pair selected');
          }
          qrypt.kemKeyPair = selectedKeyPair;
        }
      }
      if (context != null && !context.mounted) {
        throw Exception('Decryption cancelled: UI context no longer mounted');
      }
      qrypt = await handleDecrypt(qrypt, context);
      qrypt = handleDeCompression(qrypt);
    }
    return qrypt;
  }

  Future<Qrypt> handleKemProcess(Qrypt krypt, String publicKey) async {
    KemKeyService kem = KemKeyService();
    Uint8List uint8PublicKey = base64Decode(publicKey);
    KEMEncapsulationResult encResult = kem.encapsulateWithPublicKey(
      uint8PublicKey,
    );
    Qrypt qrypt = Qrypt.forKem(
      ciphertext: encResult.ciphertext,
      kemSharedSecret: encResult.sharedSecret,
    );
    return qrypt;
  }

  Future<Qrypt> handleKemDeProcess(Qrypt krypt, QryptKEMKeyPair keyPair) async {
    KemKeyService kem = KemKeyService();
    Uint8List uint8Ciphertext = base64Decode(krypt.inputCiphertext);
    debugPrint(keyPair.secretKey.length.toString());
    Uint8List sharedSecret = kem.decapsulateWithSecretKey(
      uint8Ciphertext,
      keyPair.secretKey,
    );

    Qrypt qrypt = Qrypt.forKemDecrypt(kemSharedSecret: sharedSecret);
    return qrypt;
  }

  static List<String> parseByColon(String input) => input.split(':');

  Uint8List? _decryptWithAESKey(
    EncryptionMethod method,
    String ciphertext,
    String iv,
    encrypt.Key key,
  ) {
    try {
      if (kDebugMode) {
        print('Attempting AES decryption with method: $method');
        print('Ciphertext length: ${ciphertext.length}');
        print('IV length: ${iv.length}');
      }

      switch (method) {
        case EncryptionMethod.aesCbc:
          final result = Aes.decryptAesCbc(ciphertext, iv, key);
          // Convert List<int> to Uint8List if needed
          if (result is! Uint8List) {
            return Uint8List.fromList(result);
          }
          return result;

        case EncryptionMethod.aesCtr:
          final result = Aes.decryptAesCtr(ciphertext, iv, key);
          // Convert List<int> to Uint8List if needed
          if (result is! Uint8List) {
            return Uint8List.fromList(result);
          }
          return result;

        case EncryptionMethod.aesGcm:
          final result = Aes.decryptAesGcm(ciphertext, iv, key);
          if (result == null) {
            if (kDebugMode) {
              print(
                'AES-GCM decryption returned null - likely authentication failure',
              );
            }
            return null;
          }
          // Convert List<int> to Uint8List if needed
          if (result is! Uint8List) {
            return Uint8List.fromList(result);
          }
          return result;

        default:
          if (kDebugMode) {
            print('Invalid AES encryption method: $method');
          }
          throw Exception('Invalid AES encryption method: $method');
      }
    } catch (e) {
      if (kDebugMode) {
        print('AES decryption error with method $method: $e');
      }
      // Return null on any decryption error to trigger custom key prompt
      return null;
    }
  }

  Future<String?> _showCustomKeyDialog(BuildContext context) async {
    final TextEditingController keyController = TextEditingController();
    String? errorText;
    final storage = const AesKeyStorageService();
    final List<AESKey> savedKeys = await storage.getKeys();
    final lastUsedId = await storage.getLastUsedKeyId();
    if (!context.mounted) return null;
    AESKey? selectedSavedKey;
    if (lastUsedId != null) {
      final matches = savedKeys.where((k) => k.id == lastUsedId);
      if (matches.isNotEmpty) {
        selectedSavedKey = matches.first;
        keyController.text = selectedSavedKey.key;
        errorText = validateAesKey(selectedSavedKey.key);
      }
    } else if (savedKeys.length == 1) {
      selectedSavedKey = savedKeys.first;
      keyController.text = selectedSavedKey.key;
      errorText = validateAesKey(selectedSavedKey.key);
    }

    return showDialog<String>(
      context: context,
      barrierDismissible: false, // Force user to make a choice
      builder: (BuildContext context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: const Row(
                children: [
                  Icon(Icons.key, color: Colors.orange, size: 24),
                  SizedBox(width: 8),
                  Text('AES Key Required'),
                ],
              ),
              content: SizedBox(
                width: double.maxFinite,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'An AES key is required to decrypt this content. Select a saved key or enter one manually.\n\nNote: Messages encrypted with Qrypt v4\'s built-in default key cannot be decrypted in v5+. Please use a v4.x release for those messages.',
                        style: TextStyle(fontSize: 14),
                      ),
                      const SizedBox(height: 16),
                      if (savedKeys.isNotEmpty) ...[
                        DropdownButtonFormField<AESKey>(
                          initialValue: selectedSavedKey,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Choose Saved Key',
                            prefixIcon: Icon(Icons.bookmark_outline),
                            border: OutlineInputBorder(),
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                          ),
                          hint: const Text('Select a saved key...'),
                          items: savedKeys.map((k) {
                            return DropdownMenuItem<AESKey>(
                              value: k,
                              child: Text('${k.name} (${k.bitLength}-bit)'),
                            );
                          }).toList(),
                          onChanged: (k) {
                            if (k != null) {
                              setState(() {
                                selectedSavedKey = k;
                                keyController.text = k.key;
                                errorText = validateAesKey(k.key);
                              });
                            }
                          },
                        ),
                        const SizedBox(height: 12),
                        const Row(
                          children: [
                            Expanded(child: Divider()),
                            Padding(
                              padding: EdgeInsets.symmetric(horizontal: 8),
                              child: Text(
                                'OR ENTER MANUALLY',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: Colors.grey,
                                ),
                              ),
                            ),
                            Expanded(child: Divider()),
                          ],
                        ),
                        const SizedBox(height: 12),
                      ],
                      TextField(
                        controller: keyController,
                        decoration: InputDecoration(
                          labelText: 'Enter Custom AES Key',
                          hintText:
                              '16/24/32 chars, or 24/44 Base64, 48/64 Hex',
                          prefixIcon: const Icon(Icons.vpn_key),
                          border: const OutlineInputBorder(),
                          errorText: errorText,
                          helperText: keyController.text.isEmpty ||
                                  validateAesKey(keyController.text) != null
                              ? null
                              : () {
                                  final t = keyController.text.trim();
                                  if (t.length == 24 && t.endsWith('==')) {
                                    return 'Valid AES key (128-bit Base64)';
                                  }
                                  if (t.length == 48) {
                                    return 'Valid AES key (192-bit Hex)';
                                  }
                                  if (t.length == 44) {
                                    return 'Valid AES key (256-bit Base64)';
                                  }
                                  if (t.length == 64) {
                                    return 'Valid AES key (256-bit Hex)';
                                  }
                                  return 'Valid AES key (${utf8.encode(t).length * 8}-bit)';
                                }(),
                        ),
                        obscureText: true, // Obscure input for security
                        maxLines: 1,
                        autofocus: savedKeys.isEmpty,
                        onChanged: (value) {
                          setState(() {
                            selectedSavedKey = null;
                            errorText = validateAesKey(value);
                          });
                        },
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '• AES-128: 16 bytes (or 24-char Base64)\n• AES-192: 24 bytes (or 48-char Hex)\n• AES-256: 32 bytes (or 44-char Base64 / 64-char Hex)',
                        style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(null),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: errorText != null ||
                          keyController.text.trim().isEmpty ||
                          validateAesKey(keyController.text.trim()) != null
                      ? null
                      : () {
                          final key = keyController.text.trim();
                          if (validateAesKey(key) == null) {
                            Navigator.of(context).pop(key);
                          }
                        },
                  child: const Text('Decrypt'),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
