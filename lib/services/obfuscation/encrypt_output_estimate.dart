// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'dart:convert';

import 'package:obfuscate/obfuscate.dart' as obfs;
import 'package:qrypt_core/qrypt_core.dart';

int _utf8ByteLength(String text) {
  var total = 0;
  for (final rune in text.runes) {
    if (rune <= 0x7F) {
      total += 1;
    } else if (rune <= 0x7FF) {
      total += 2;
    } else if (rune <= 0xFFFF) {
      total += 3;
    } else {
      total += 4;
    }
  }
  return total;
}

int _unsignedLeb128Length(int value) {
  var v = value;
  var len = 1;
  while (v >= 0x80) {
    v >>>= 7;
    len++;
  }
  return len;
}

String? _cachedCustomSignature;
obfs.PositionalSlotCodec? _cachedCustomCodec;

obfs.PositionalSlotCodec? _getCachedCustomSlotCodec(
  CustomObfuscationProfile profile,
) {
  final payload = profile.payload;
  if (payload is! SlotSeedPayload) return null;
  final sig = profile.contentSignature;
  if (_cachedCustomSignature == sig && _cachedCustomCodec != null) {
    return _cachedCustomCodec;
  }
  try {
    final codec = ObfuscationService.buildSlotCodec(
      payload.seed,
      customTemplates: payload.customTemplates,
    );
    _cachedCustomSignature = sig;
    _cachedCustomCodec = codec;
    return codec;
  } catch (_) {
    return null;
  }
}

/// Computes a human-readable 1-line word-count estimate for Encrypt mode, or
/// returns `null` when the obfuscation method is non-word-based (`en1v2`,
/// `fa1v2`, `b64`, `rot13`, `xor`, `none`), input is empty, or custom profile
/// is unavailable/unsupported.
String? estimateEncryptOutputLabel({
  required String plaintext,
  required EncryptionMethod encryption,
  required CompressionMethod compression,
  required SignMethod sign,
  required ObfuscationMethod obfuscation,
  required bool useTag,
  CustomObfuscationProfile? customProfile,
}) {
  if (plaintext.isEmpty) return null;

  final isSlotBuiltIn = obfuscation.isSlotMapped;
  final isV2WordBuiltIn =
      obfuscation == ObfuscationMethod.en2v2 ||
      obfuscation == ObfuscationMethod.fa2v2 ||
      obfuscation == ObfuscationMethod.en2 ||
      obfuscation == ObfuscationMethod.fa2;
  final isCustom = obfuscation == ObfuscationMethod.custom;

  if (!isSlotBuiltIn && !isV2WordBuiltIn && !isCustom) {
    return null;
  }

  final plainLen = _utf8ByteLength(plaintext);
  final isCompressed =
      compression != CompressionMethod.none &&
      encryption != EncryptionMethod.mlKem;
  final hasWrapper =
      encryption == EncryptionMethod.rsa ||
      encryption == EncryptionMethod.rsaSign ||
      encryption == EncryptionMethod.mlKem ||
      sign != SignMethod.none;

  // Payload byte length before BinaryPayloadEnvelope framing.
  final int envelopeBytes;
  final int v2HexTokens;
  switch (encryption) {
    case EncryptionMethod.none:
      // CryptoStage outputs lowercase hex for all mapped obfuscation methods.
      envelopeBytes = 1 + plainLen; // 0x01 + raw bytes
      v2HexTokens = plainLen * 2;
    case EncryptionMethod.aesGcm:
      final ctLen = plainLen + 16; // GCM auth tag
      const ivLen = 12;
      envelopeBytes =
          2 +
          _unsignedLeb128Length(ctLen) +
          ctLen +
          _unsignedLeb128Length(ivLen) +
          ivLen;
      v2HexTokens = (ctLen * 2) + 1 + (ivLen * 2);
    case EncryptionMethod.aesCbc:
    case EncryptionMethod.aesCtr:
      final ctLen = ((plainLen ~/ 16) + 1) * 16; // PKCS7 block padding
      const ivLen = 16;
      envelopeBytes =
          2 +
          _unsignedLeb128Length(ctLen) +
          ctLen +
          _unsignedLeb128Length(ivLen) +
          ivLen;
      v2HexTokens = (ctLen * 2) + 1 + (ivLen * 2);
    case EncryptionMethod.rsa:
    case EncryptionMethod.rsaSign:
    case EncryptionMethod.mlKem:
      // Exclude key/encapsulation wrapper size; report base payload estimate.
      envelopeBytes = 1 + plainLen;
      v2HexTokens = plainLen * 2;
  }

  final int words;
  if (isCustom) {
    if (customProfile == null || !customProfile.isSupported) return null;
    if (customProfile.isSlotSeed) {
      final codec = _getCachedCustomSlotCodec(customProfile);
      if (codec == null) return null;
      final slotCount = codec.template.slotCount;
      final tagBytes = useTag
          ? ((3 + slotCount - 1) ~/ slotCount) * slotCount
          : 0;
      words = codec.estimateOutputWordCount(tagBytes + envelopeBytes);
    } else if (customProfile.isV2Map) {
      final isWordMap = customProfile.map.values.any((v) => v.runes.length > 1);
      if (!isWordMap) return null;
      words = v2HexTokens + (useTag ? 6 : 0);
    } else {
      return null;
    }
  } else if (isSlotBuiltIn) {
    if (!ObfuscationService.isAvailable(obfuscation)) return null;
    final driver = ObfuscationService.driverFor(obfuscation);
    if (driver is! BinaryObfuscationDriver) return null;
    final tagBytes = useTag ? driver.tagByteLength : 0;
    words = driver.codec.estimateOutputWordCount(tagBytes + envelopeBytes);
  } else {
    words = v2HexTokens + (useTag ? 6 : 0);
  }

  if (hasWrapper && isCompressed) {
    return '≤ $words words (before compression, excluding key/signature wrapper)';
  }
  if (hasWrapper) {
    return '~$words words (excluding key/signature wrapper)';
  }
  if (isCompressed) {
    return '≤ $words words (before compression)';
  }
  return '~$words words';
}

int _base64Length(int byteLength) => ((byteLength + 2) ~/ 3) * 4;

int _tagUtf8Length({
  required EncryptionMethod encryption,
  required CompressionMethod compression,
  required SignMethod sign,
  required ObfuscationMethod obfuscation,
  required bool useTag,
  CustomObfuscationProfile? customProfile,
}) {
  if (!useTag) return 0;
  try {
    final tag = Qrypt.withTag(
      text: '',
      encryption: encryption,
      compression: compression,
      sign: sign,
      obfuscation: obfuscation,
      useTag: true,
      customMap: customProfile?.isV2Map == true ? customProfile!.map : null,
      customProfile: customProfile,
    ).tag;
    return utf8.encode(tag).length;
  } catch (_) {
    return 0;
  }
}

int _tagCharLength({
  required EncryptionMethod encryption,
  required CompressionMethod compression,
  required SignMethod sign,
  required ObfuscationMethod obfuscation,
  required bool useTag,
  CustomObfuscationProfile? customProfile,
}) {
  if (!useTag) return 0;
  try {
    final tag = Qrypt.withTag(
      text: '',
      encryption: encryption,
      compression: compression,
      sign: sign,
      obfuscation: obfuscation,
      useTag: true,
      customMap: customProfile?.isV2Map == true ? customProfile!.map : null,
      customProfile: customProfile,
    ).tag;
    return tag.length;
  } catch (_) {
    return 0;
  }
}

/// Computes a human-readable 1-line character-count estimate for non-word
/// Encrypt modes (`en1v2`, `fa1v2`, `b64`, `rot13`, `xor`, `none`, and
/// single-character custom v2 maps), or returns `null` if unavailable.
String? estimateEncryptCharOutputLabel({
  required String plaintext,
  required EncryptionMethod encryption,
  required CompressionMethod compression,
  required SignMethod sign,
  required ObfuscationMethod obfuscation,
  required bool useTag,
  CustomObfuscationProfile? customProfile,
}) {
  if (plaintext.isEmpty) return null;

  final isSingleCharCustom =
      obfuscation == ObfuscationMethod.custom &&
      customProfile != null &&
      customProfile.isSupported &&
      customProfile.isV2Map &&
      customProfile.map.values.every((v) => v.runes.length == 1);
  final isNonWordBuiltIn =
      obfuscation == ObfuscationMethod.en1v2 ||
      obfuscation == ObfuscationMethod.fa1v2 ||
      obfuscation == ObfuscationMethod.b64 ||
      obfuscation == ObfuscationMethod.rot13 ||
      obfuscation == ObfuscationMethod.xor ||
      obfuscation == ObfuscationMethod.none;
  if (!isNonWordBuiltIn && !isSingleCharCustom) return null;

  final plainBytes = utf8.encode(plaintext);
  final plainLen = plainBytes.length;
  final isCompressed =
      compression != CompressionMethod.none &&
      encryption != EncryptionMethod.mlKem;
  final hasWrapper =
      encryption == EncryptionMethod.rsa ||
      encryption == EncryptionMethod.rsaSign ||
      encryption == EncryptionMethod.mlKem ||
      sign != SignMethod.none;

  final int chars;
  if (obfuscation == ObfuscationMethod.en1v2 ||
      obfuscation == ObfuscationMethod.fa1v2 ||
      isSingleCharCustom) {
    final int v2HexTokens;
    switch (encryption) {
      case EncryptionMethod.none:
      case EncryptionMethod.rsa:
      case EncryptionMethod.rsaSign:
      case EncryptionMethod.mlKem:
        v2HexTokens = plainLen * 2;
      case EncryptionMethod.aesGcm:
        v2HexTokens = ((plainLen + 16) * 2) + 1 + 24;
      case EncryptionMethod.aesCbc:
      case EncryptionMethod.aesCtr:
        final ctLen = ((plainLen ~/ 16) + 1) * 16;
        v2HexTokens = (ctLen * 2) + 1 + 32;
    }
    final tagChars = _tagCharLength(
      encryption: encryption,
      compression: compression,
      sign: sign,
      obfuscation: obfuscation,
      useTag: useTag,
      customProfile: customProfile,
    );
    chars = v2HexTokens + tagChars;
  } else {
    final int payloadUtf8Len;
    switch (encryption) {
      case EncryptionMethod.none:
      case EncryptionMethod.rsa:
      case EncryptionMethod.rsaSign:
      case EncryptionMethod.mlKem:
        if (obfuscation == ObfuscationMethod.b64) {
          // CryptoStage emits String.fromCharCodes(bytes); utf8.encode turns
          // bytes >= 0x80 into 2 UTF-8 bytes before Base64 encoding.
          payloadUtf8Len = utf8
              .encode(String.fromCharCodes(plainBytes))
              .length;
        } else {
          payloadUtf8Len = _base64Length(plainLen);
        }
      case EncryptionMethod.aesGcm:
        payloadUtf8Len = ((plainLen + 16) * 2) + 1 + 24;
      case EncryptionMethod.aesCbc:
      case EncryptionMethod.aesCtr:
        final ctLen = ((plainLen ~/ 16) + 1) * 16;
        payloadUtf8Len = (ctLen * 2) + 1 + 32;
    }
    if (obfuscation == ObfuscationMethod.b64 ||
        obfuscation == ObfuscationMethod.xor) {
      final tagUtf8Len = _tagUtf8Length(
        encryption: encryption,
        compression: compression,
        sign: sign,
        obfuscation: obfuscation,
        useTag: useTag,
        customProfile: customProfile,
      );
      chars = _base64Length(tagUtf8Len + payloadUtf8Len);
    } else {
      final tagChars = _tagCharLength(
        encryption: encryption,
        compression: compression,
        sign: sign,
        obfuscation: obfuscation,
        useTag: useTag,
        customProfile: customProfile,
      );
      chars = tagChars + payloadUtf8Len;
    }
  }

  if (hasWrapper && isCompressed) {
    return '≤ $chars chars (before compression, excluding key/signature wrapper)';
  }
  if (hasWrapper) {
    return '~$chars chars (excluding key/signature wrapper)';
  }
  if (isCompressed) {
    return '≤ $chars chars (before compression)';
  }
  return '~$chars chars';
}

/// Returns a word-count estimate for word/slot modes or a character-count
/// estimate for compact non-word modes (`b64`, `rot13`, `xor`, `none`, etc.).
String? estimateEncryptDisplayLabel({
  required String plaintext,
  required EncryptionMethod encryption,
  required CompressionMethod compression,
  required SignMethod sign,
  required ObfuscationMethod obfuscation,
  required bool useTag,
  CustomObfuscationProfile? customProfile,
}) {
  return estimateEncryptOutputLabel(
        plaintext: plaintext,
        encryption: encryption,
        compression: compression,
        sign: sign,
        obfuscation: obfuscation,
        useTag: useTag,
        customProfile: customProfile,
      ) ??
      estimateEncryptCharOutputLabel(
        plaintext: plaintext,
        encryption: encryption,
        compression: compression,
        sign: sign,
        obfuscation: obfuscation,
        useTag: useTag,
        customProfile: customProfile,
      );
}
