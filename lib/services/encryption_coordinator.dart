// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'dart:convert';
import 'dart:typed_data';

import 'package:qrypt_core/qrypt_core.dart';
import 'settings/encrypt_preset.dart';
import 'aes/aes_key_storage_service.dart';

/// Result of resolving which AES key to use before starting encryption.
class ResolvedEncryptAesKey {
  final String aesKeyToUse;
  final AESKey? validatedSavedKey;
  final bool selectedKeyWasDeleted;
  final bool needsUserPrompt;
  final bool hasSavedKeys;

  const ResolvedEncryptAesKey({
    required this.aesKeyToUse,
    required this.validatedSavedKey,
    required this.selectedKeyWasDeleted,
    required this.needsUserPrompt,
    required this.hasSavedKeys,
  });
}

/// Result of resolving which AES key (if any) to pre-attach before decryption.
class ResolvedDecryptAesKey {
  final String aesKeyToUse;
  final bool selectedDecryptKeyWasDeleted;

  const ResolvedDecryptAesKey({
    required this.aesKeyToUse,
    required this.selectedDecryptKeyWasDeleted,
  });
}

/// Snapshot of user-selected encryption inputs used to build a [Qrypt] payload.
class EncryptPayloadRequest {
  final String inputText;
  final bool defaultEncryption;
  final EncryptPreset? defaultPreset;
  final EncryptionMethod selectedEncryption;
  final ObfuscationMethod selectedObfuscation;
  final CompressionMethod selectedCompression;
  final SignMethod selectedSign;
  final bool useTagManually;
  final String aesKeyToUse;
  final CustomObfuscationProfile? selectedCustomMap;
  final String kemReceiverPublicKey;
  final RSAKeyPair? selectedRsaEncryptKeyPair;
  final String rsaReceiverPublicKey;
  final RSAKeyPair? selectedRsaSignKeyPair;
  final QryptMLDSAKeyPair? selectedMlDsaSignKeyPair;

  const EncryptPayloadRequest({
    required this.inputText,
    required this.defaultEncryption,
    this.defaultPreset,
    required this.selectedEncryption,
    required this.selectedObfuscation,
    required this.selectedCompression,
    required this.selectedSign,
    required this.useTagManually,
    this.aesKeyToUse = '',
    this.selectedCustomMap,
    this.kemReceiverPublicKey = '',
    this.selectedRsaEncryptKeyPair,
    this.rsaReceiverPublicKey = '',
    this.selectedRsaSignKeyPair,
    this.selectedMlDsaSignKeyPair,
  });
}

/// Snapshot of user-selected decryption inputs used to build a [Qrypt] payload.
class DecryptPayloadRequest {
  final String ciphertext;
  final bool autoDetectTag;
  final EncryptionMethod selectedEncryption;
  final ObfuscationMethod selectedObfuscation;
  final CompressionMethod selectedCompression;
  final SignMethod selectedSign;
  final String aesKeyToUse;
  final CustomObfuscationProfile? selectedCustomMap;
  final QryptKEMKeyPair? selectedKemDecryptKeyPair;
  final RSAKeyPair? selectedRsaDecryptKeyPair;
  final String rsaDecryptPublicKey;
  final String rsaVerifyPublicKey;
  final String mlDsaVerifyPublicKey;

  const DecryptPayloadRequest({
    required this.ciphertext,
    required this.autoDetectTag,
    required this.selectedEncryption,
    required this.selectedObfuscation,
    required this.selectedCompression,
    required this.selectedSign,
    this.aesKeyToUse = '',
    this.selectedCustomMap,
    this.selectedKemDecryptKeyPair,
    this.selectedRsaDecryptKeyPair,
    this.rsaDecryptPublicKey = '',
    this.rsaVerifyPublicKey = '',
    this.mlDsaVerifyPublicKey = '',
  });
}

/// Output of a completed encryption pipeline run (with sensitive intermediate
/// buffers already zeroed).
class EncryptExecutionResult {
  final Qrypt processed;
  final String encodedKemSharedSecret;

  const EncryptExecutionResult({
    required this.processed,
    required this.encodedKemSharedSecret,
  });
}

/// Output of a completed decryption pipeline run (with sensitive intermediate
/// key/secret buffers already zeroed).
class DecryptExecutionResult {
  final Qrypt processed;
  final Qrypt summary;
  final String encodedKemSharedSecret;

  const DecryptExecutionResult({
    required this.processed,
    required this.summary,
    required this.encodedKemSharedSecret,
  });
}

/// Coordinates key resolution, [Qrypt] payload construction, pipeline execution,
/// and intermediate buffer wiping for [EncryptionPage] without depending on
/// Flutter Material widgets or [BuildContext].
class EncryptionCoordinator {
  final InputHandler _inputHandler;
  final AesKeyStorageService _aesKeyStorage;

  EncryptionCoordinator({
    InputHandler? inputHandler,
    AesKeyStorageService aesKeyStorage = const AesKeyStorageService(),
  }) : _aesKeyStorage = aesKeyStorage,
       _inputHandler =
           inputHandler ?? InputHandler(aesKeyResolver: aesKeyStorage);

  static bool isAesMethod(EncryptionMethod method) =>
      method == EncryptionMethod.aesGcm ||
      method == EncryptionMethod.aesCbc ||
      method == EncryptionMethod.aesCtr;

  /// Whether [key] is a valid 192-bit (24-byte / 48-char Hex) AES key.
  /// AES-192 is kept decrypt-only for legacy compatibility ahead of migrating
  /// off `pointycastle` to Web Crypto / BoringSSL (which omit AES-192).
  static bool isAes192Key(String key) {
    final trimmed = key.trim();
    if (trimmed.isEmpty || validateAesKey(trimmed) != null) return false;
    return AESKey(
          id: '',
          name: '',
          key: trimmed,
          createdAt: DateTime.utc(1970),
        ).byteLength ==
        24;
  }

  static Qrypt createEmptyQrypt() => Qrypt(
    text: '',
    encryption: EncryptionMethod.aesGcm,
    obfuscation: ObfuscationService.defaultMethod,
    compression: CompressionMethod.gZip,
    sign: SignMethod.none,
  );

  /// Resolves the initial saved AES key to auto-select when [EncryptionPage]
  /// mounts (last-used encrypt-eligible key if still present, or the sole
  /// encrypt-eligible saved key). Skips decrypt-only 192-bit keys.
  Future<AESKey?> resolveInitialAesKey() async {
    final keys = (await _aesKeyStorage.getKeys())
        .where((k) => k.byteLength != 24)
        .toList();
    if (keys.isEmpty) return null;

    final lastUsedId = await _aesKeyStorage.getLastUsedKeyId();
    if (lastUsedId != null) {
      for (final k in keys) {
        if (k.id == lastUsedId) {
          return k;
        }
      }
    }
    if (keys.length == 1) {
      return keys.first;
    }
    return null;
  }

  /// Re-validates the active saved AES key against storage (in case it was
  /// deleted) and falls back to [typedKey] or flags that the UI must prompt
  /// the user to select/create a key.
  Future<ResolvedEncryptAesKey> resolveEncryptAesKey({
    required AESKey? selectedKey,
    required String typedKey,
  }) async {
    AESKey? activeKey = selectedKey;
    String aesKeyToUse = '';
    bool selectedKeyWasDeleted = false;

    if (activeKey != null && !activeKey.isCustom) {
      final storedKey = await _aesKeyStorage.getKeyById(activeKey.id);
      if (storedKey != null) {
        activeKey = storedKey;
        aesKeyToUse = storedKey.key;
      } else {
        activeKey = null;
        selectedKeyWasDeleted = true;
      }
    } else if (activeKey?.isCustom == true) {
      activeKey = null;
    }

    final cleanTypedKey = typedKey.trim();
    if (aesKeyToUse.isEmpty && cleanTypedKey.isNotEmpty) {
      aesKeyToUse = cleanTypedKey;
    }

    if (aesKeyToUse.isEmpty) {
      final savedKeys = await _aesKeyStorage.getKeys();
      return ResolvedEncryptAesKey(
        aesKeyToUse: '',
        validatedSavedKey: null,
        selectedKeyWasDeleted: selectedKeyWasDeleted,
        needsUserPrompt: true,
        hasSavedKeys: savedKeys.isNotEmpty,
      );
    }

    return ResolvedEncryptAesKey(
      aesKeyToUse: aesKeyToUse,
      validatedSavedKey: activeKey,
      selectedKeyWasDeleted: selectedKeyWasDeleted,
      needsUserPrompt: false,
      hasSavedKeys: false,
    );
  }

  /// Resolves the best-effort AES key to pre-attach for decryption:
  /// saved decrypt key (re-validated) -> typed decrypt key -> active encrypt
  /// key -> last-used key from storage.
  Future<ResolvedDecryptAesKey> resolveDecryptAesKey({
    required AESKey? selectedDecryptKey,
    required String typedDecryptKey,
    required AESKey? activeEncryptKey,
  }) async {
    AESKey? effectiveDecryptKey = selectedDecryptKey;
    bool selectedDecryptKeyWasDeleted = false;

    if (effectiveDecryptKey != null && !effectiveDecryptKey.isCustom) {
      final stored = await _aesKeyStorage.getKeyById(effectiveDecryptKey.id);
      if (stored != null) {
        effectiveDecryptKey = stored;
      } else {
        effectiveDecryptKey = null;
        selectedDecryptKeyWasDeleted = true;
      }
    } else if (effectiveDecryptKey?.isCustom == true) {
      effectiveDecryptKey = null;
    }

    String decryptKeyToUse =
        (effectiveDecryptKey != null && effectiveDecryptKey.key.isNotEmpty)
        ? effectiveDecryptKey.key
        : typedDecryptKey.trim();

    if (decryptKeyToUse.isEmpty) {
      if (activeEncryptKey != null &&
          !activeEncryptKey.isCustom &&
          activeEncryptKey.key.isNotEmpty) {
        decryptKeyToUse = activeEncryptKey.key;
      } else {
        final lastId = await _aesKeyStorage.getLastUsedKeyId();
        if (lastId != null) {
          final lastKey = await _aesKeyStorage.getKeyById(lastId);
          if (lastKey != null && lastKey.key.isNotEmpty) {
            decryptKeyToUse = lastKey.key;
          }
        }
      }
    }

    return ResolvedDecryptAesKey(
      aesKeyToUse: decryptKeyToUse,
      selectedDecryptKeyWasDeleted: selectedDecryptKeyWasDeleted,
    );
  }

  /// Persists the most recently used saved AES key ID after successful encrypt.
  Future<void> recordLastUsedAesKey(String keyId) =>
      _aesKeyStorage.setLastUsedKeyId(keyId);

  /// Builds and validates the input [Qrypt] container for forward encryption.
  Qrypt buildEncryptPayload(EncryptPayloadRequest request) {
    final preset = request.defaultEncryption
        ? (request.defaultPreset ?? EncryptPreset.builtInDefault)
        : null;
    final effectiveEncryption = preset?.encryption ?? request.selectedEncryption;
    final effectiveObfuscation =
        (preset?.obfuscation ?? request.selectedObfuscation).v2Equivalent;
    final effectiveCompression =
        preset?.compression ?? request.selectedCompression;
    final effectiveSign = preset?.sign ?? request.selectedSign;
    final effectiveUseTag = preset?.useTag ?? request.useTagManually;
    final selectedEncryption = effectiveEncryption;
    final isRsaSign = selectedEncryption == EncryptionMethod.rsaSign;
    final isAes = isAesMethod(selectedEncryption);

    CustomObfuscationProfile? resolveCustomProfile() {
      if (effectiveObfuscation != ObfuscationMethod.custom) return null;
      final profile = request.selectedCustomMap;
      if (profile == null) {
        throw Exception(
          'Please select or import a custom profile for Custom obfuscation.',
        );
      }
      if (!profile.isSupported) {
        throw Exception(
          'This custom profile requires a newer version of Qrypt.',
        );
      }
      return profile;
    }

    final customProfile = resolveCustomProfile();
    final customMap = customProfile?.isV2Map == true
        ? customProfile!.map
        : null;

    final Qrypt payload;
    if (selectedEncryption == EncryptionMethod.mlKem) {
      final recipientPubKey = request.kemReceiverPublicKey.trim();
      if (recipientPubKey.isEmpty) {
        throw Exception('Please enter the recipient\'s ML-KEM public key');
      }
      payload = Qrypt.withKem(
        text: request.inputText,
        obfuscation: effectiveObfuscation,
        sign: effectiveSign,
        useTag: effectiveUseTag,
        customMap: customMap,
        customProfile: customProfile,
        kemReceiverPublicKey: recipientPubKey,
      );
    } else if (selectedEncryption == EncryptionMethod.rsa || isRsaSign) {
      final selectedKeyPair = request.selectedRsaEncryptKeyPair;
      if (isRsaSign && selectedKeyPair == null) {
        throw Exception('Please select an RSA key pair');
      }

      final rsaReceiversPublicKey = request.rsaReceiverPublicKey.trim();
      if (rsaReceiversPublicKey.isEmpty) {
        throw Exception('Please enter the receiver\'s public key');
      }
      if (!rsaReceiversPublicKey.contains('BEGIN PUBLIC KEY')) {
        throw Exception(
          'Invalid public key format. Please ensure it\'s in PEM format.',
        );
      }

      payload = Qrypt.withRSA(
        text: request.inputText,
        encryption: selectedEncryption,
        obfuscation: effectiveObfuscation,
        compression: effectiveCompression,
        sign: effectiveSign,
        useTag: effectiveUseTag,
        customMap: customMap,
        customProfile: customProfile,
        rsaKeyPair: selectedKeyPair ?? RSAKeyPair.empty,
        rsaReceiverPublicKey: rsaReceiversPublicKey,
      );
    } else {
      final q = Qrypt.withTag(
        text: request.inputText,
        encryption: selectedEncryption,
        obfuscation: effectiveObfuscation,
        compression: effectiveCompression,
        sign: effectiveSign,
        useTag: effectiveUseTag,
        customMap: customMap,
        customProfile: customProfile,
      );
      if (isAes) {
        q.customKey = request.aesKeyToUse;
        q.useCustomKey = true;
      }
      payload = q;
    }

    if (effectiveSign == SignMethod.rsaPss) {
      payload.rsaSignKeyPair = request.selectedRsaSignKeyPair;
    }
    if (effectiveSign == SignMethod.mlDsa) {
      payload.dsaKeyPair = request.selectedMlDsaSignKeyPair;
    }

    return payload;
  }

  /// Builds and validates the input [Qrypt] container for reverse decryption.
  Qrypt buildDecryptPayload(DecryptPayloadRequest request) {
    if (request.autoDetectTag) {
      final autoQrypt = Qrypt.autoDecrypt(text: request.ciphertext);
      if (request.aesKeyToUse.isNotEmpty) {
        autoQrypt.customKey = request.aesKeyToUse;
        autoQrypt.useCustomKey = true;
      }
      return autoQrypt;
    }

    final manualQrypt = Qrypt.withTag(
      text: request.ciphertext,
      encryption: request.selectedEncryption,
      obfuscation: request.selectedObfuscation,
      compression: request.selectedCompression,
      sign: request.selectedSign,
      useTag: false,
    );

    if (request.selectedObfuscation == ObfuscationMethod.custom) {
      final customProfile = request.selectedCustomMap;
      if (customProfile == null) {
        throw Exception('Please select a custom profile to decrypt.');
      }
      if (!customProfile.isSupported) {
        throw Exception(
          'This custom profile requires a newer version of Qrypt.',
        );
      }
      manualQrypt.customProfile = customProfile;
      manualQrypt.customMap = customProfile.isV2Map ? customProfile.map : null;
    }

    if (isAesMethod(request.selectedEncryption) &&
        request.aesKeyToUse.isNotEmpty) {
      manualQrypt.customKey = request.aesKeyToUse;
      manualQrypt.useCustomKey = true;
    }

    if (request.selectedEncryption == EncryptionMethod.mlKem &&
        request.selectedKemDecryptKeyPair != null) {
      manualQrypt.kemKeyPair = request.selectedKemDecryptKeyPair;
    }

    if (request.selectedEncryption == EncryptionMethod.rsa ||
        request.selectedEncryption == EncryptionMethod.rsaSign) {
      final selectedRsaKey = request.selectedRsaDecryptKeyPair;
      if (selectedRsaKey == null) {
        throw Exception('Please select an RSA key pair for decryption');
      }
      manualQrypt.rsaKeyPair = selectedRsaKey;
    }

    if (request.selectedEncryption == EncryptionMethod.rsaSign &&
        request.rsaDecryptPublicKey.isNotEmpty) {
      manualQrypt.rsaSenderPublicKey = request.rsaDecryptPublicKey;
    }

    if (request.selectedSign == SignMethod.rsaPss &&
        request.rsaVerifyPublicKey.isNotEmpty) {
      manualQrypt.rsaVerifyPublicKey = request.rsaVerifyPublicKey;
    }

    if (request.selectedSign == SignMethod.mlDsa) {
      final rawVerifyKey = request.mlDsaVerifyPublicKey.trim();
      if (rawVerifyKey.isEmpty) {
        throw Exception(
          'Please enter the sender\'s ML-DSA public key for verification',
        );
      }
      try {
        manualQrypt.dsaVerifyPublicKey = base64Decode(rawVerifyKey);
      } on FormatException {
        throw const FormatException(
          'Invalid Base64 format for ML-DSA verification public key',
        );
      }
    }

    return manualQrypt;
  }

  /// Runs the encryption pipeline and immediately zeroes intermediate
  /// plaintext/compressed bytes, custom key strings, and raw KEM secret bytes.
  Future<EncryptExecutionResult> executeEncrypt(
    Qrypt input, {
    required bool captureKemSharedSecret,
  }) async {
    final processed = await _inputHandler.handleProcess(input);
    MemoryWiper.wipeBytes(processed.compressedText);
    processed.compressedText = Uint8List(0);
    processed.customKey = 'noCustomKey';
    processed.useCustomKey = false;

    String encodedSecret = '';
    if (captureKemSharedSecret &&
        processed.kemSharedSecret != null &&
        processed.kemSharedSecret!.isNotEmpty) {
      encodedSecret = base64.encode(processed.kemSharedSecret!);
    }
    MemoryWiper.wipeBytes(processed.kemSharedSecret);
    processed.kemSharedSecret = null;

    return EncryptExecutionResult(
      processed: processed,
      encodedKemSharedSecret: encodedSecret,
    );
  }

  /// Runs the decryption pipeline via [promptDelegate] and immediately zeroes
  /// custom key strings and raw KEM shared secret buffers while returning a
  /// metadata-only summary snapshot.
  Future<DecryptExecutionResult> executeDecrypt(
    Qrypt input, {
    required bool useTag,
    PipelinePromptDelegate? promptDelegate,
  }) async {
    final deProcessed = await _inputHandler.handleDeProcessWithDelegate(
      input,
      useTag,
      promptDelegate: promptDelegate,
    );
    deProcessed.customKey = 'noCustomKey';
    deProcessed.useCustomKey = false;

    final encodedKemSecret =
        deProcessed.kemSharedSecret != null &&
            deProcessed.kemSharedSecret!.isNotEmpty
        ? base64.encode(deProcessed.kemSharedSecret!)
        : '';
    MemoryWiper.wipeBytes(deProcessed.kemSharedSecret);
    deProcessed.kemSharedSecret = null;

    return DecryptExecutionResult(
      processed: deProcessed,
      summary: MemoryWiper.metadataOnlyCopy(deProcessed),
      encodedKemSharedSecret: encodedKemSecret,
    );
  }
}
