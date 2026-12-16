import 'dart:convert';

import 'package:encrypt/encrypt.dart' as encrypt;
import 'dart:typed_data';

import '../core_logger.dart';

import '../../models/Qrypt.dart';
import '../../models/aes_key.dart';
import '../../models/encryption_method.dart';
import '../../models/exceptions.dart';
import '../../models/kem_key_pair.dart';
import '../../models/obfuscation_method.dart';
import '../aes_encryption.dart';
import '../kem/kem_crypto_service.dart';
import '../obfuscation/obfuscation_service.dart';
import '../oqs_bridge.dart';
import '../rsa/rsa_crypto_service.dart';
import 'aes_key_resolver.dart';
import 'payload_encoding_helpers.dart';
import 'pipeline_prompt_delegate.dart';

/// Encryption, decryption, and KEM encapsulation/decapsulation stage of the
/// Qrypt pipeline.
///
/// Decoupled from Flutter Material dialogs, SnackBars, and persistence layers;
/// delegates interactive key prompts through [PipelinePromptDelegate] and
/// optional saved-key trial decryption through [AesKeyResolver].
class CryptoStage {
  final AesKeyResolver? _aesKeyResolver;

  const CryptoStage({
    AesKeyResolver? aesKeyResolver,
  }) : _aesKeyResolver = aesKeyResolver;

  Future<Qrypt> encryptPayload(Qrypt qrypt) async {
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

    final usesMappedObfuscation = qrypt.getObfuscationMethod().isHexMapped;
    final usesBase64Obfuscation =
        qrypt.getObfuscationMethod() == ObfuscationMethod.b64;

    switch (encMethod) {
      case EncryptionMethod.none:
        if (qrypt.getObfuscationMethod() == ObfuscationMethod.none) {
          qrypt.text = base64.encode(qrypt.compressedText);
        } else if (usesMappedObfuscation) {
          qrypt.text = bytesToHex(qrypt.compressedText);
        } else if (usesBase64Obfuscation) {
          qrypt.text = String.fromCharCodes(qrypt.compressedText);
        } else {
          qrypt.text = base64.encode(qrypt.compressedText);
        }
        return qrypt;

      case EncryptionMethod.aesCbc:
        final encMap = Aes.encryptAesCbc(qrypt.compressedText, useKey!);
        qrypt.text = '${encMap['ciphertext']}:${encMap['iv']!}';
        return qrypt;

      case EncryptionMethod.aesCtr:
        final encMap = Aes.encryptAesCtr(qrypt.compressedText, useKey!);
        qrypt.text = '${encMap['ciphertext']}:${encMap['iv']!}';
        return qrypt;

      case EncryptionMethod.aesGcm:
        final encMap = Aes.encryptAesGcm(qrypt.compressedText, useKey!);
        qrypt.text = '${encMap['ciphertext']}:${encMap['iv']!}';
        return qrypt;

      case EncryptionMethod.rsa:
        try {
          if (qrypt.rsaReceiverPublicKey.isEmpty ||
              qrypt.rsaReceiverPublicKey == 'noPublicKey' ||
              !qrypt.rsaReceiverPublicKey.contains('BEGIN PUBLIC KEY')) {
            throw Exception('No valid RSA public key provided for encryption');
          }

          final rsaKeyService = RsaCryptoService();
          final keyBits = rsaKeyService.getKeySize(qrypt.rsaReceiverPublicKey);
          if (keyBits < RsaCryptoService.minKeyBits) {
            throw FormatException(
              'RSA public key size ($keyBits bits) is below the minimum required ${RsaCryptoService.minKeyBits} bits.',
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

          final textToEncrypt = base64.encode(qrypt.compressedText);
          final encryptedResult = await rsaKeyService.encryptWithPublicKey(
            textToEncrypt,
            qrypt.rsaReceiverPublicKey,
          );

          if (usesMappedObfuscation) {
            qrypt.text = bytesToHex(base64.decode(encryptedResult));
          } else if (usesBase64Obfuscation) {
            qrypt.text = String.fromCharCodes(base64.decode(encryptedResult));
          } else {
            qrypt.text = encryptedResult;
          }

          return qrypt;
        } on RsaPayloadTooLargeException {
          rethrow;
        } catch (e) {
          if (kQryptDebugMode) {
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

          final rsa = RsaCryptoService();
          final textToEncrypt = base64.encode(qrypt.compressedText);
          final signature = await rsa.signWithPrivateKey(
            textToEncrypt,
            normalizedPrivateKey,
          );

          final packageJson = jsonEncode(<String, String>{
            'data': textToEncrypt,
            'signature': signature,
          });

          final encryptedPackage = await rsa.encryptLargeData(
            packageJson,
            qrypt.rsaReceiverPublicKey,
          );

          final encryptedResult =
              '${encryptedPackage['encryptedData']}:${encryptedPackage['encryptedKey']}:${encryptedPackage['iv']}';

          if (usesMappedObfuscation) {
            qrypt.text = bytesToHex(utf8.encode(encryptedResult));
          } else if (usesBase64Obfuscation) {
            qrypt.text = encryptedResult;
          } else {
            qrypt.text = base64.encode(utf8.encode(encryptedResult));
          }

          return qrypt;
        } catch (e) {
          if (kQryptDebugMode) {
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

        final kem = KemCryptoService();
        final Uint8List recipientPublicKeyBytes;
        try {
          recipientPublicKeyBytes =
              base64.decode(qrypt.kemReceiverPublicKey.trim());
        } catch (e) {
          throw FormatException(
            'Invalid Base64 format for ML-KEM public key: $e',
          );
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

        if (usesMappedObfuscation) {
          qrypt.text = bytesToHex(encResult.ciphertext);
        } else if (usesBase64Obfuscation) {
          qrypt.text = String.fromCharCodes(encResult.ciphertext);
        } else {
          qrypt.text = base64.encode(encResult.ciphertext);
        }
        return qrypt;
    }
  }

  Future<Qrypt> decryptPayload(
    Qrypt qrypt, {
    PipelinePromptDelegate? promptDelegate,
  }) async {
    if (qrypt.text == 'BINARY_DATA_PLACEHOLDER') {
      if (kQryptDebugMode) {
        print(
          'Decrypt - Using data from DSA verification, length: ${qrypt.deCompressedText.length}',
        );
      }
      return qrypt;
    }

    final usesMappedObfuscation = qrypt.getObfuscationMethod().isHexMapped;
    final usesBase64Obfuscation =
        qrypt.getObfuscationMethod() == ObfuscationMethod.b64;

    switch (qrypt.getEncryptionMethod()) {
      case EncryptionMethod.none:
        if (usesMappedObfuscation) {
          qrypt.deCompressedText = hexToBytes(
            qrypt.text,
            errorMessage: 'Invalid hex format in decryption',
            debugLabel: 'Hex parsing error in decrypt',
          );
        } else if (usesBase64Obfuscation) {
          qrypt.deCompressedText = Uint8List.fromList(qrypt.text.codeUnits);
        } else {
          qrypt.deCompressedText = base64.decode(qrypt.text);
        }
        return qrypt;

      case EncryptionMethod.aesCbc:
      case EncryptionMethod.aesCtr:
      case EncryptionMethod.aesGcm:
        return _decryptAes(qrypt, promptDelegate: promptDelegate);

      case EncryptionMethod.rsa:
        try {
          if (qrypt.rsaKeyPair.privateKey.isEmpty ||
              qrypt.rsaKeyPair.privateKey == 'noPrivateKey') {
            throw Exception('No valid RSA private key provided for decryption');
          }

          final rsa = RsaCryptoService();
          final String rsaInputText;
          if (usesMappedObfuscation) {
            final bytes = hexToBytes(
              qrypt.text,
              errorMessage: 'Invalid hex format in RSA decryption',
              debugLabel: 'Hex parsing error in RSA decrypt',
            );
            rsaInputText = base64.encode(bytes);
          } else if (usesBase64Obfuscation) {
            rsaInputText = base64.encode(qrypt.text.codeUnits);
          } else {
            rsaInputText = qrypt.text;
          }

          final decryptedResult = await rsa.decryptWithPrivateKey(
            rsaInputText,
            qrypt.rsaKeyPair.privateKey,
          );

          qrypt.deCompressedText = base64.decode(decryptedResult);
          return qrypt;
        } catch (e) {
          if (kQryptDebugMode) {
            print('RSA decryption failed: $e');
          }
          throw Exception('RSA decryption failed: $e');
        }

      case EncryptionMethod.rsaSign:
        try {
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

          final rsa = RsaCryptoService();
          final String rsaInputText;
          if (usesMappedObfuscation) {
            try {
              final bytes = hexToBytes(
                qrypt.text,
                errorMessage: 'Invalid format in RSA+Sign decryption',
              );
              rsaInputText = utf8.decode(bytes);
            } catch (e) {
              if (kQryptDebugMode) {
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
              if (kQryptDebugMode) {
                print('Base64 or UTF8 decode error in RSA+Sign decrypt: $e');
              }
              throw Exception('Invalid data in RSA+Sign decryption');
            }
          }

          final parts = rsaInputText.split(':');
          if (parts.length != 3) {
            throw const FormatException(
              'Invalid RSA+Sign hybrid encryption format. Expected format: encryptedData:encryptedKey:iv',
            );
          }

          final decryptedPackageJson = await rsa.decryptLargeData(
            <String, String>{
              'encryptedData': parts[0],
              'encryptedKey': parts[1],
              'iv': parts[2],
            },
            qrypt.rsaKeyPair.privateKey,
          );

          final Map<String, dynamic> signedPackage =
              jsonDecode(decryptedPackageJson);
          final String originalData = signedPackage['data'];
          final String signature = signedPackage['signature'];

          final isSignatureValid = await rsa.verifyWithPublicKey(
            originalData,
            signature,
            qrypt.rsaSenderPublicKey,
          );

          if (!isSignatureValid) {
            throw const FormatException(
              'RSA signature verification failed. Message may have been altered or forged.',
            );
          }

          if (kQryptDebugMode) {
            print('Signature verification successful ✓');
          }
          promptDelegate?.showStatusMessage(
            'Signature verification successful ✓',
          );

          qrypt.deCompressedText = base64.decode(originalData);
          return qrypt;
        } catch (e) {
          if (kQryptDebugMode) {
            print('RSA+Sign decryption failed: $e');
          }
          throw Exception('RSA+Sign decryption failed: $e');
        }

      case EncryptionMethod.mlKem:
        try {
          if (qrypt.kemKeyPair == null ||
              qrypt.kemKeyPair!.secretKey.isEmpty) {
            if (promptDelegate != null && promptDelegate.isAvailable) {
              final selectedKeyPair =
                  await promptDelegate.promptKemDecryptKeyPair(
                title: 'Select Decryption Key',
                message:
                    'Please select an ML-KEM key pair to decapsulate this secret.',
              );
              if (selectedKeyPair != null) {
                qrypt.kemKeyPair = selectedKeyPair;
              }
            }
            if (qrypt.kemKeyPair == null ||
                qrypt.kemKeyPair!.secretKey.isEmpty) {
              throw Exception(
                'No valid ML-KEM key pair provided for decapsulation',
              );
            }
          }

          final Uint8List ciphertextBytes;
          if (usesMappedObfuscation) {
            ciphertextBytes = hexToBytes(
              qrypt.text,
              errorMessage: 'Invalid hex format in ML-KEM decapsulation',
              debugLabel: 'Hex parsing error in ML-KEM decapsulation',
            );
          } else if (usesBase64Obfuscation) {
            ciphertextBytes = Uint8List.fromList(qrypt.text.codeUnits);
          } else {
            try {
              ciphertextBytes = base64.decode(qrypt.text.trim());
            } catch (e) {
              throw FormatException(
                'Invalid Base64 format in ML-KEM decapsulation: $e',
              );
            }
          }

          final skLength = qrypt.kemKeyPair!.secretKey.length;
          final ctLength = ciphertextBytes.length;
          final isMismatch =
              (ctLength == 768 && skLength != 1632) ||
              (ctLength == 1088 && skLength != 2400) ||
              (ctLength == 1568 && skLength != 3168);
          if (isMismatch) {
            throw FormatException(
              'Key mismatch: Selected key "${qrypt.kemKeyPair!.name}" (${qrypt.kemKeyPair!.algorithm ?? "$skLength-byte key"}) '
              'does not match the ciphertext parameter set ($ctLength bytes).',
            );
          }

          final kem = KemCryptoService();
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
          if (kQryptDebugMode) {
            print('ML-KEM decapsulation failed: $e');
          }
          throw Exception('ML-KEM decapsulation failed: $e');
        }
    }
  }

  Future<Qrypt> encapsulateKem(Qrypt krypt, String publicKey) async {
    final kem = KemCryptoService();
    final uint8PublicKey = base64Decode(publicKey);
    final KEMEncapsulationResult encResult = kem.encapsulateWithPublicKey(
      uint8PublicKey,
    );
    return Qrypt.forKem(
      ciphertext: encResult.ciphertext,
      kemSharedSecret: encResult.sharedSecret,
    );
  }

  Future<Qrypt> decapsulateKem(Qrypt krypt, QryptKEMKeyPair keyPair) async {
    final kem = KemCryptoService();
    final uint8Ciphertext = base64Decode(krypt.inputCiphertext);
    qryptLog(keyPair.secretKey.length.toString());
    final sharedSecret = kem.decapsulateWithSecretKey(
      uint8Ciphertext,
      keyPair.secretKey,
    );
    return Qrypt.forKemDecrypt(kemSharedSecret: sharedSecret);
  }

  Future<Qrypt> _decryptAes(
    Qrypt qrypt, {
    PipelinePromptDelegate? promptDelegate,
  }) async {
    final parts = qrypt.text.split(':');
    if (parts.length != 2) {
      throw const FormatException(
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

      // For CBC/CTR, if no interactive prompt is available, fail closed.
      if (qrypt.getEncryptionMethod() != EncryptionMethod.aesGcm &&
          (promptDelegate == null || !promptDelegate.isAvailable)) {
        throw Exception('AES decryption failed: invalid key');
      }
    }

    // STEP 2: For AES-GCM (AEAD), trial-decrypt against saved keys (last-used first)
    final resolver = _aesKeyResolver;
    if (qrypt.getEncryptionMethod() == EncryptionMethod.aesGcm &&
        resolver != null) {
      try {
        final savedKeys = List<AESKey>.from(await resolver.getSavedKeys());
        final lastUsedId = await resolver.getLastUsedKeyId();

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
              if (kQryptDebugMode) {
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
        if (kQryptDebugMode) {
          print(
            'Trial decryption against saved keys encountered error: $e',
          );
        }
      }
    }

    // STEP 3: Prompt user for key if an interactive delegate is available
    if (promptDelegate != null && promptDelegate.isAvailable) {
      final enteredKey = await promptDelegate.promptAesKey();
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
          if (resolver != null) {
            try {
              final savedKeys = await resolver.getSavedKeys();
              final matches = savedKeys.where((k) => k.key == enteredKey);
              if (matches.isNotEmpty) {
                await resolver.setLastUsedKeyId(matches.first.id);
              }
            } catch (_) {}
          }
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
  }

  Uint8List? _decryptWithAESKey(
    EncryptionMethod method,
    String ciphertext,
    String iv,
    encrypt.Key key,
  ) {
    try {
      if (kQryptDebugMode) {
        print('Attempting AES decryption with method: $method');
        print('Ciphertext length: ${ciphertext.length}');
        print('IV length: ${iv.length}');
      }

      switch (method) {
        case EncryptionMethod.aesCbc:
          final result = Aes.decryptAesCbc(ciphertext, iv, key);
          return result is Uint8List ? result : Uint8List.fromList(result);

        case EncryptionMethod.aesCtr:
          final result = Aes.decryptAesCtr(ciphertext, iv, key);
          return result is Uint8List ? result : Uint8List.fromList(result);

        case EncryptionMethod.aesGcm:
          final result = Aes.decryptAesGcm(ciphertext, iv, key);
          if (result == null) {
            if (kQryptDebugMode) {
              print(
                'AES-GCM decryption returned null - likely authentication failure',
              );
            }
            return null;
          }
          return result is Uint8List ? result : Uint8List.fromList(result);

        default:
          if (kQryptDebugMode) {
            print('Invalid AES encryption method: $method');
          }
          throw Exception('Invalid AES encryption method: $method');
      }
    } catch (e) {
      if (kQryptDebugMode) {
        print('AES decryption error with method $method: $e');
      }
      return null;
    }
  }
}
