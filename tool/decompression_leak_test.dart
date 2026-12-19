// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

// Standalone benchmark to verify memory stability and leak-freedom
// over 1,000 aborted decompression bomb iterations across all codecs.
// Run manually via:
// dart run --packages=.dart_tool/package_config.json tool/decompression_leak_test.dart

import 'dart:io';
import 'dart:typed_data';
import 'package:qrypt_core/qrypt_core.dart';

void main() {
  print('=== 1,000-ITERATION DECOMPRESSION ABORT BENCHMARK ===');
  Compression.setNativeLibPaths();

  // Create 500 KB repetitive payload
  final rawData = Uint8List(500 * 1024);
  for (int i = 0; i < rawData.length; i++) {
    rawData[i] = i % 256;
  }

  final gzipCompressed = Compression.gZipCompress(rawData);
  final brotliCompressed = Compression.brotliCompress(rawData);
  final lz4Compressed = Compression.lz4Compress(rawData);
  final zstdCompressed = Compression.zstdCompress(rawData);

  const lowLimit = 10 * 1024; // 10 KB limit to trigger early abort

  final codecs = <String, (List<int> compressed, List<int> Function(List<int>, {int maxBytes}) decompress)>{
    'GZip': (gzipCompressed, Compression.gZipDeCompress),
    'Brotli': (brotliCompressed, Compression.brotliDeCompress),
    'LZ4': (lz4Compressed, Compression.lz4DeCompress),
    'Zstd': (zstdCompressed, Compression.zstdDeCompress),
  };

  for (final entry in codecs.entries) {
    final name = entry.key;
    final compressed = entry.value.$1;
    final decompress = entry.value.$2;

    final rssBefore = ProcessInfo.currentRss;
    for (int i = 0; i < 1000; i++) {
      try {
        decompress(compressed, maxBytes: lowLimit);
      } on DecompressionBombException {
        // Expected early abort
      }
    }
    final rssAfter = ProcessInfo.currentRss;
    final diffMB = (rssAfter - rssBefore) / (1024 * 1024);
    print('$name: 1,000 aborts completed without crash.');
    print('  RSS before: ${(rssBefore / 1024 / 1024).toStringAsFixed(2)} MB, after: ${(rssAfter / 1024 / 1024).toStringAsFixed(2)} MB (delta: ${diffMB.toStringAsFixed(2)} MB)');
  }

  print('\nBenchmark completed successfully.');
}
