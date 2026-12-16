import 'dart:convert';

import 'dart:typed_data';

import '../core_logger.dart';

import '../../models/Qrypt.dart';
import '../../models/encryption_method.dart';
import '../../models/sign_method.dart';
import '../ml_dsa/ml_dsa_crypto_service.dart';
import '../obfuscation/obfuscation_service.dart';
import '../rsa/rsa_crypto_service.dart';
import 'payload_encoding_helpers.dart';
import 'pipeline_prompt_delegate.dart';

/// Digital signature signing and verification stage (RSA-PSS & ML-DSA).
///
/// Decoupled from Flutter Material widgets; reports verification status via
/// [PipelinePromptDelegate.showStatusMessage] when a delegate is supplied.
class SignatureStage {
  const SignatureStage();

  Future<Qrypt> sign(Qrypt qrypt) async {
    switch (qrypt.getSignMethod()) {
      case SignMethod.none:
        return qrypt;
      case SignMethod.rsaPss:
        final rsa = RsaCryptoService();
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

        final originalMessage = extractSignableMessageBytes(
          qrypt,
          hexErrorLogPrefix: 'Hex parsing error in RSA sign',
          utf8ErrorLogPrefix: 'UTF8 encode error in RSA sign',
        );

        final String messageToSign = base64Encode(originalMessage);
        final String signature = await rsa.signWithPrivateKey(
          messageToSign,
          normalizedPrivateKey,
        );

        final signedPackage = <String, String>{
          'message': messageToSign,
          'signature': signature,
        };

        final signedPackageBytes = utf8.encode(jsonEncode(signedPackage));
        qrypt.text = encodeSignedPackageForObfuscation(
          signedPackageBytes,
          qrypt.getObfuscationMethod(),
        );

        return qrypt;
      case SignMethod.mlDsa:
        if (qrypt.dsaKeyPair == null || qrypt.dsaKeyPair!.secretKey.isEmpty) {
          throw Exception('No valid ML-DSA key pair provided for signing');
        }

        final secretKey = qrypt.dsaKeyPair!.secretKey;
        final detectedSignAlgorithm =
            MlDsaCryptoService.algorithmFromSecretKeyLength(secretKey.length);
        if (detectedSignAlgorithm == null) {
          throw FormatException(
            'Invalid ML-DSA secret key length (${secretKey.length} bytes). '
            'Expected 2560 (ML-DSA-44), 4032 (ML-DSA-65), or 4896 (ML-DSA-87) bytes.',
          );
        }

        final originalMessage = extractSignableMessageBytes(
          qrypt,
          hexErrorLogPrefix: 'Hex parsing error in sign',
          utf8ErrorLogPrefix: 'UTF8 encode error in sign',
        );

        // Sign the original message using the key's exact ML-DSA parameter set
        final MlDsaCryptoService dsa = MlDsaCryptoService(
          algorithm: detectedSignAlgorithm,
        );
        final Uint8List signature;
        try {
          signature = dsa.signMessage(originalMessage, secretKey);
        } finally {
          dsa.dispose();
        }

        final signedPackage = <String, String>{
          'message': base64Encode(originalMessage),
          'signature': base64Encode(signature),
        };

        final signedPackageBytes = utf8.encode(jsonEncode(signedPackage));
        qrypt.text = encodeSignedPackageForObfuscation(
          signedPackageBytes,
          qrypt.getObfuscationMethod(),
        );

        if (kQryptDebugMode && qrypt.getObfuscationMethod().isHexMapped) {
          qryptLog(
            'DSA Sign - Generated hex string length: ${qrypt.text.length}',
          );
          qryptLog(
            'DSA Sign - Encryption method: ${qrypt.getEncryptionMethod()}',
          );
        }

        return qrypt;
    }
  }

  Future<Qrypt> verify(
    Qrypt qrypt, {
    PipelinePromptDelegate? promptDelegate,
  }) async {
    switch (qrypt.getSignMethod()) {
      case SignMethod.none:
        return qrypt;
      case SignMethod.rsaPss:
        final rsa = RsaCryptoService();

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

          final packageJson = decodeSignedPackageJson(
            qrypt,
            hexErrorLogPrefix: 'Hex parsing or UTF8 decode error in RSA verify',
            base64Utf8ErrorLogPrefix: 'UTF8 decode error in RSA verify (base64)',
            otherErrorLogPrefix: 'Base64 or UTF8 decode error in RSA verify',
          );

          final Map<String, dynamic> signedPackage = jsonDecode(packageJson);
          if (!signedPackage.containsKey('message') ||
              !signedPackage.containsKey('signature')) {
            throw const FormatException(
              'Malformed signed package: missing message or signature.',
            );
          }

          final String messageToVerify = signedPackage['message'];
          final String signature = signedPackage['signature'];

          final bool isValid = await rsa.verifyWithPublicKey(
            messageToVerify,
            signature,
            normalizedPublicKey,
          );

          if (!isValid) {
            throw const FormatException(
              'RSA-PSS signature verification failed. Message may have been altered or forged (or was signed with an older version of Qrypt).',
            );
          }

          promptDelegate?.showStatusMessage(
            'RSA signature verification successful ✓',
          );
          if (kQryptDebugMode) {
            print('RSA signature verification successful ✓');
          }

          _restoreVerifiedMessage(qrypt, base64Decode(messageToVerify));
        } catch (e) {
          promptDelegate?.showStatusMessage(
            'Error during RSA verification: $e',
            isError: true,
          );
          if (kQryptDebugMode) {
            print('Error during RSA verification: $e');
          }
          throw Exception('RSA verification failed: $e');
        }

        return qrypt;
      case SignMethod.mlDsa:
        MlDsaCryptoService? dsa;
        try {
          if (qrypt.dsaVerifyPublicKey == null ||
              qrypt.dsaVerifyPublicKey!.isEmpty) {
            throw const FormatException(
              'ML-DSA public key is required for signature verification.',
            );
          }

          final verifyPubKey = qrypt.dsaVerifyPublicKey!;
          final detectedVerifyAlgorithm =
              MlDsaCryptoService.algorithmFromPublicKeyLength(verifyPubKey.length);
          if (detectedVerifyAlgorithm == null) {
            throw FormatException(
              'Invalid ML-DSA public key length (${verifyPubKey.length} bytes). '
              'Expected 1312 (ML-DSA-44), 1952 (ML-DSA-65), or 2592 (ML-DSA-87) bytes.',
            );
          }
          dsa = MlDsaCryptoService(algorithm: detectedVerifyAlgorithm);

          final packageJson = decodeSignedPackageJson(
            qrypt,
            hexErrorLogPrefix: 'Hex parsing or UTF8 decode error in verify',
            base64Utf8ErrorLogPrefix: 'UTF8 decode error in verify (base64)',
            otherErrorLogPrefix: 'Base64 or UTF8 decode error in verify',
          );

          final Map<String, dynamic> signedPackage = jsonDecode(packageJson);
          final Uint8List originalMessage =
              base64Decode(signedPackage['message']);
          final Uint8List signature = base64Decode(signedPackage['signature']);

          final bool isValid = dsa.verifySignature(
            originalMessage,
            signature,
            qrypt.dsaVerifyPublicKey!,
          );

          if (!isValid) {
            throw const FormatException(
              'ML-DSA signature verification failed. Message may have been altered or forged.',
            );
          }

          promptDelegate?.showStatusMessage(
            'DSA signature verification successful ✓',
          );
          if (kQryptDebugMode) {
            print('DSA signature verification successful ✓');
          }

          _restoreVerifiedMessage(qrypt, originalMessage);
        } catch (e) {
          promptDelegate?.showStatusMessage(
            'Error during DSA verification: $e',
            isError: true,
          );
          if (kQryptDebugMode) {
            print('Error during DSA verification: $e');
          }
          throw Exception('DSA verification failed: $e');
        } finally {
          dsa?.dispose();
        }

        return qrypt;
    }
  }

  void _restoreVerifiedMessage(Qrypt qrypt, Uint8List originalMessage) {
    if (qrypt.getEncryptionMethod() == EncryptionMethod.none) {
      qrypt.deCompressedText = originalMessage;
      qrypt.text = 'BINARY_DATA_PLACEHOLDER';
    } else {
      try {
        qrypt.text = utf8.decode(originalMessage);
      } catch (_) {
        qrypt.deCompressedText = originalMessage;
        qrypt.text = 'BINARY_DATA_PLACEHOLDER';
      }
    }
  }
}
