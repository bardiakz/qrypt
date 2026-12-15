import 'dart:convert';

import '../models/Qrypt.dart';
import '../models/encryption_method.dart';
import '../models/kem_key_pair.dart';
import '../models/obfuscation_method.dart';
import '../models/sign_method.dart';
import 'aes/aes_key_storage_service.dart';
import 'core_logger.dart';
import 'obfuscation/obfuscation_service.dart';
import 'pipeline/compression_stage.dart';
import 'pipeline/crypto_stage.dart';
import 'pipeline/pipeline_prompt_delegate.dart';
import 'pipeline/signature_stage.dart';
import 'tag_manager.dart';

/// Pure-Dart orchestrator for Qrypt's forward
/// (compress -> encrypt -> sign -> tag -> obfuscate) and reverse
/// (deobfuscate/tag -> verify -> decrypt -> decompress) pipelines.
///
/// Interactive prompts and status notifications are delegated through
/// [PipelinePromptDelegate] so callers can run fully headless or plug in a
/// UI delegate (such as `FlutterPipelinePromptDelegate` in the Flutter app).
class InputHandler {
  final PipelinePromptDelegate? _defaultPromptDelegate;
  final CompressionStage _compressionStage;
  final CryptoStage _cryptoStage;
  final SignatureStage _signatureStage;

  InputHandler({
    AesKeyStorageService? aesKeyStorage,
    PipelinePromptDelegate? promptDelegate,
    CompressionStage compressionStage = const CompressionStage(),
    CryptoStage? cryptoStage,
    SignatureStage signatureStage = const SignatureStage(),
  })  : _defaultPromptDelegate = promptDelegate,
        _compressionStage = compressionStage,
        _cryptoStage = cryptoStage ??
            CryptoStage(aesKeyStorage: aesKeyStorage ?? AesKeyStorageService()),
        _signatureStage = signatureStage;

  PipelinePromptDelegate? _resolveDelegate([PipelinePromptDelegate? override]) {
    return override ?? _defaultPromptDelegate;
  }

  void _ensureInteractiveHostAvailable(PipelinePromptDelegate? delegate) {
    if (delegate != null &&
        delegate is! HeadlessPipelinePromptDelegate &&
        !delegate.isAvailable) {
      throw Exception('Decryption cancelled: UI context no longer mounted');
    }
  }

  Qrypt handleCompression(Qrypt qrypt) => _compressionStage.compress(qrypt);

  Future<Qrypt> handleEncrypt(Qrypt qrypt) =>
      _cryptoStage.encryptPayload(qrypt);

  Future<Qrypt> handleSign(Qrypt qrypt) => _signatureStage.sign(qrypt);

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

  Future<Qrypt> handleVerify(
    Qrypt qrypt, [
    PipelinePromptDelegate? promptDelegate,
  ]) =>
      handleVerifyWithDelegate(qrypt, _resolveDelegate(promptDelegate));

  Future<Qrypt> handleVerifyWithDelegate(
    Qrypt qrypt, [
    PipelinePromptDelegate? promptDelegate,
  ]) =>
      _signatureStage.verify(
        qrypt,
        promptDelegate: _resolveDelegate(promptDelegate),
      );

  Future<Qrypt> handleDecrypt(
    Qrypt qrypt, [
    PipelinePromptDelegate? promptDelegate,
  ]) =>
      handleDecryptWithDelegate(qrypt, _resolveDelegate(promptDelegate));

  Future<Qrypt> handleDecryptWithDelegate(
    Qrypt qrypt, [
    PipelinePromptDelegate? promptDelegate,
  ]) =>
      _cryptoStage.decryptPayload(
        qrypt,
        promptDelegate: _resolveDelegate(promptDelegate),
      );

  Qrypt handleDeCompression(Qrypt qrypt) => _compressionStage.decompress(qrypt);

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
    PipelinePromptDelegate? promptDelegate,
    Qrypt qrypt,
    bool useTag,
  ) =>
      handleDeProcessWithDelegate(
        qrypt,
        useTag,
        promptDelegate: _resolveDelegate(promptDelegate),
      );

  Future<Qrypt> handleDeProcessWithDelegate(
    Qrypt qrypt,
    bool useTag, {
    PipelinePromptDelegate? promptDelegate,
  }) async {
    final delegate = promptDelegate ?? _defaultPromptDelegate;

    if (!useTag) {
      qrypt = handleDeObfs(qrypt);
      if (qrypt.getSignMethod() != SignMethod.none) {
        qrypt = await handleVerifyWithDelegate(qrypt, delegate);
      }
      final decryptDelegate =
          (delegate != null && delegate.isAvailable) ? delegate : null;
      qrypt = await handleDecryptWithDelegate(qrypt, decryptDelegate);
      qrypt = handleDeCompression(qrypt);
      return qrypt;
    }

    qrypt = await _resolveTagAndDeobfuscate(qrypt, delegate);
    await _resolveVerificationKeyIfNeeded(qrypt, delegate);

    _ensureInteractiveHostAvailable(delegate);
    if (qrypt.getSignMethod() != SignMethod.none) {
      qrypt = await handleVerifyWithDelegate(qrypt, delegate);
    }

    await _resolveDecryptionKeyIfNeeded(qrypt, delegate);

    _ensureInteractiveHostAvailable(delegate);
    qrypt = await handleDecryptWithDelegate(qrypt, delegate);
    qrypt = handleDeCompression(qrypt);
    return qrypt;
  }

  Future<Qrypt> _resolveTagAndDeobfuscate(
    Qrypt qrypt,
    PipelinePromptDelegate? delegate,
  ) async {
    final tag = TagManager.matchedTag(qrypt.text);
    if (tag != null) {
      if (kQryptDebugMode) {
        print('tag is $tag');
      }
      qrypt.text = qrypt.text.substring(tag.length);
      if (kQryptDebugMode) {
        print('tag removed text: ${qrypt.text}');
      }
      final methods = TagManager.getMethodsFromTag(tag);
      qrypt.obfuscation = methods!.obfuscation;
      qrypt.encryption = methods.encryption;
      qrypt.compression = methods.compression;
      qrypt.sign = methods.sign;
      return handleDeObfs(qrypt);
    }

    // Check saved custom map tags
    final customMatch = TagManager.matchedCustomTag(qrypt.text);
    if (customMatch != null) {
      final matchedTag = customMatch.tag;
      final details = customMatch.match;
      if (kQryptDebugMode) {
        print(
          'custom tag matched: $matchedTag (map: ${details.profile.name})',
        );
      }
      qrypt.text = qrypt.text.substring(matchedTag.length);
      qrypt.obfuscation = ObfuscationMethod.custom;
      qrypt.encryption = details.methods.encryption;
      qrypt.compression = details.methods.compression;
      qrypt.sign = details.methods.sign;
      qrypt.customMap = details.profile.map;
      return handleDeObfs(qrypt);
    }

    if (delegate != null && delegate.isAvailable) {
      // Fallback: prompt user to pick or import a custom map
      final selectedProfile = await delegate.promptCustomMap(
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
        return handleDeObfs(qrypt);
      } else {
        throw const FormatException(
          'The selected custom map does not match this message.',
        );
      }
    }

    throw const FormatException('Invalid tag format');
  }

  Future<void> _resolveVerificationKeyIfNeeded(
    Qrypt qrypt,
    PipelinePromptDelegate? delegate,
  ) async {
    if (qrypt.sign == SignMethod.rsaPss) {
      final hasKey = (qrypt.rsaVerifyPublicKey != null &&
              qrypt.rsaVerifyPublicKey!.isNotEmpty) ||
          (qrypt.rsaSenderPublicKey.isNotEmpty &&
              qrypt.rsaSenderPublicKey != 'noPublicKey');
      if (!hasKey) {
        if (delegate == null || !delegate.isAvailable) {
          throw Exception(
            'Decryption cancelled: No context to select RSA verification key',
          );
        }
        final rsaSenderPublicKey = await delegate.promptRsaVerifyPublicKey(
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
      final hasKey = qrypt.dsaVerifyPublicKey != null &&
          qrypt.dsaVerifyPublicKey!.isNotEmpty;
      if (!hasKey) {
        if (delegate == null || !delegate.isAvailable) {
          throw Exception(
            'Decryption cancelled: No context to select ML-DSA key',
          );
        }
        final dsaSenderPublicKey = await delegate.promptMlDsaVerifyPublicKey(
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
  }

  Future<void> _resolveDecryptionKeyIfNeeded(
    Qrypt qrypt,
    PipelinePromptDelegate? delegate,
  ) async {
    if (qrypt.encryption == EncryptionMethod.rsa ||
        qrypt.encryption == EncryptionMethod.rsaSign) {
      if (qrypt.rsaKeyPair.privateKey.isEmpty ||
          qrypt.rsaKeyPair.privateKey == 'noPrivateKey') {
        if (delegate == null || !delegate.isAvailable) {
          throw Exception(
            'Decryption cancelled: No context to select RSA key',
          );
        }
        final selection = await delegate.promptRsaDecryptKeyPair(
          title: 'Select Decryption Key',
          message:
              'This content was encrypted with RSA. Please select the appropriate key pair for decryption.',
          publicKeyRequired: qrypt.encryption == EncryptionMethod.rsaSign,
        );
        if (selection == null) {
          throw Exception('Decryption cancelled: No key pair selected');
        }
        if (selection.senderPublicKey != null) {
          qrypt.rsaSenderPublicKey = selection.senderPublicKey!;
        }
        qrypt.rsaKeyPair = selection.keyPair;
      }
    }

    _ensureInteractiveHostAvailable(delegate);

    if (qrypt.encryption == EncryptionMethod.mlKem) {
      if (qrypt.kemKeyPair == null || qrypt.kemKeyPair!.secretKey.isEmpty) {
        if (delegate == null || !delegate.isAvailable) {
          throw Exception(
            'Decryption cancelled: No context to select ML-KEM key',
          );
        }
        final selectedKeyPair = await delegate.promptKemDecryptKeyPair(
          title: 'Select Decryption Key',
          message:
              'This content was encrypted with ML-KEM. Please select the appropriate key pair for decapsulation.',
        );
        if (selectedKeyPair == null) {
          throw Exception('Decryption cancelled: No key pair selected');
        }
        qrypt.kemKeyPair = selectedKeyPair;
      }
    }
  }

  Future<Qrypt> handleKemProcess(Qrypt krypt, String publicKey) =>
      _cryptoStage.encapsulateKem(krypt, publicKey);

  Future<Qrypt> handleKemDeProcess(Qrypt krypt, QryptKEMKeyPair keyPair) =>
      _cryptoStage.decapsulateKem(krypt, keyPair);

  static List<String> parseByColon(String input) => input.split(':');
}
