import 'dart:convert';

import 'dart:typed_data';

import '../core_logger.dart';

import '../../models/Qrypt.dart';
import '../../models/compression_method.dart';
import '../../models/encryption_method.dart';
import '../compression.dart';
import '../memory_wiper.dart';

/// Compression and decompression stage of the Qrypt processing pipeline.
///
/// Pure service logic with zero Flutter UI dependencies. Wipes intermediate
/// plaintext byte buffers before returning or throwing.
class CompressionStage {
  const CompressionStage();

  Qrypt compress(Qrypt qrypt) {
    final Uint8List utf8Bytes = utf8.encode(qrypt.text);
    final compMethod = qrypt.getCompressionMethod();
    if (compMethod == CompressionMethod.none) {
      qrypt.compressedText = utf8Bytes;
      return qrypt;
    }
    try {
      qrypt.compressedText = switch (compMethod) {
        CompressionMethod.none => utf8Bytes,
        CompressionMethod.gZip => Compression.gZipCompress(utf8Bytes),
        CompressionMethod.lZ4 => Compression.lz4Compress(utf8Bytes),
        CompressionMethod.brotli => Compression.brotliCompress(utf8Bytes),
        CompressionMethod.zstd => Compression.zstdCompress(utf8Bytes),
      };
      return qrypt;
    } finally {
      MemoryWiper.wipeBytes(utf8Bytes);
    }
  }

  Qrypt decompress(Qrypt qrypt) {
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
      if (kQryptDebugMode) {
        qryptLog(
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

    var preserveBinaryBytes = false;
    try {
      qrypt.text = utf8.decode(plaintextBytes);
    } on FormatException catch (e) {
      if (kQryptDebugMode) {
        qryptLog(
          'UTF-8 decode failed after ${compMethod.name} decompression: $e',
        );
      }
      if (compMethod == CompressionMethod.none) {
        // Preserve raw non-UTF-8 bytes for direct binary callers when no
        // compression codec was used; MemoryWiper.wipeQrypt wipes them on clear.
        qrypt.text = '';
        qrypt.deCompressedText = plaintextBytes;
        preserveBinaryBytes = true;
      } else {
        throw FormatException(
          'Decompressed bytes are not valid UTF-8: ${e.message}',
        );
      }
    } finally {
      if (!preserveBinaryBytes) {
        MemoryWiper.wipeBytes(plaintextBytes);
        qrypt.deCompressedText = const <int>[];
      }
    }
    return qrypt;
  }
}
