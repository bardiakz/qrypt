import 'dart:convert';

import 'dart:typed_data';

import '../core_logger.dart';

import '../../models/Qrypt.dart';
import '../../models/encryption_method.dart';
import '../../models/obfuscation_method.dart';
import '../obfuscation/obfuscation_service.dart';

/// Encodes raw bytes as a lowercase two-hex-digit-per-byte string.
String bytesToHex(List<int> bytes) {
  final hexBuffer = StringBuffer();
  for (final byte in bytes) {
    hexBuffer.write(byte.toRadixString(16).padLeft(2, '0'));
  }
  return hexBuffer.toString();
}

/// Decodes a hex string into bytes, throwing a [FormatException] with
/// [errorMessage] if parsing fails.
Uint8List hexToBytes(
  String hex, {
  required String errorMessage,
  String? debugLabel,
}) {
  final bytes = <int>[];
  try {
    for (int i = 0; i < hex.length; i += 2) {
      final hexByte = hex.substring(i, i + 2);
      bytes.add(int.parse(hexByte, radix: 16));
    }
  } catch (e) {
    if (kQryptDebugMode && debugLabel != null) {
      qryptLog('$debugLabel: $e');
    }
    throw FormatException(errorMessage);
  }
  return Uint8List.fromList(bytes);
}

/// Extracts the canonical message bytes to sign from [qrypt] according to its
/// encryption and obfuscation representation.
Uint8List extractSignableMessageBytes(
  Qrypt qrypt, {
  required String hexErrorLogPrefix,
  required String utf8ErrorLogPrefix,
}) {
  final usesMappedObfuscation = qrypt.getObfuscationMethod().isHexMapped;
  final usesBase64Obfuscation =
      qrypt.getObfuscationMethod() == ObfuscationMethod.b64;

  if (qrypt.getEncryptionMethod() == EncryptionMethod.none) {
    if (qrypt.getObfuscationMethod() == ObfuscationMethod.none) {
      return utf8.encode(qrypt.text);
    } else if (usesMappedObfuscation) {
      return hexToBytes(
        qrypt.text,
        errorMessage: 'Invalid hex format for signing',
        debugLabel: hexErrorLogPrefix,
      );
    } else if (usesBase64Obfuscation) {
      return Uint8List.fromList(qrypt.text.codeUnits);
    } else {
      return base64Decode(qrypt.text);
    }
  } else {
    try {
      return utf8.encode(qrypt.text);
    } catch (e) {
      if (kQryptDebugMode) {
        qryptLog('$utf8ErrorLogPrefix: $e');
      }
      throw Exception('Invalid data for signing');
    }
  }
}

/// Encodes a UTF-8 JSON signed package into the string representation expected
/// by the downstream [obfuscation] stage.
String encodeSignedPackageForObfuscation(
  Uint8List signedPackageBytes,
  ObfuscationMethod obfuscation,
) {
  if (obfuscation.isHexMapped) {
    var hex = bytesToHex(signedPackageBytes);
    if (hex.length % 2 != 0) {
      hex = '0$hex';
    }
    return hex;
  } else if (obfuscation == ObfuscationMethod.b64) {
    return String.fromCharCodes(signedPackageBytes);
  } else {
    return base64Encode(signedPackageBytes);
  }
}

/// Decodes a signed package JSON string from [qrypt.text] according to the
/// obfuscation representation used during signing.
String decodeSignedPackageJson(
  Qrypt qrypt, {
  required String hexErrorLogPrefix,
  required String base64Utf8ErrorLogPrefix,
  required String otherErrorLogPrefix,
}) {
  final usesMappedObfuscation = qrypt.getObfuscationMethod().isHexMapped;
  final usesBase64Obfuscation =
      qrypt.getObfuscationMethod() == ObfuscationMethod.b64;

  if (usesMappedObfuscation) {
    final hexString = qrypt.text;
    if (hexString.length % 2 != 0) {
      throw FormatException(
        'Invalid hex string length: ${hexString.length}. Hex strings must have even length.',
      );
    }

    final bytes = <int>[];
    try {
      for (int i = 0; i < hexString.length; i += 2) {
        final hexByte = hexString.substring(i, i + 2);
        bytes.add(int.parse(hexByte, radix: 16));
      }
      return utf8.decode(bytes);
    } catch (e) {
      if (kQryptDebugMode) {
        print('$hexErrorLogPrefix: $e');
      }
      throw FormatException('Invalid format in verification: $e');
    }
  } else if (usesBase64Obfuscation) {
    try {
      return utf8.decode(qrypt.text.codeUnits);
    } catch (e) {
      if (kQryptDebugMode) {
        print('$base64Utf8ErrorLogPrefix: $e');
      }
      throw Exception('Invalid data in verification');
    }
  } else {
    try {
      return utf8.decode(base64Decode(qrypt.text));
    } catch (e) {
      if (kQryptDebugMode) {
        print('$otherErrorLogPrefix: $e');
      }
      throw Exception('Invalid data in verification');
    }
  }
}
