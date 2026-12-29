// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qrypt_core/qrypt_core.dart';
import 'package:qrypt/providers/simple_state_provider.dart';
import 'package:qrypt/services/settings/decrypt_preset.dart';
import 'package:qrypt/services/settings/encrypt_preset.dart';


export 'key_input_providers.dart';

final defaultEncryptionProvider = simpleStateProvider<bool>(true);
final useTagProvider = simpleStateProvider<bool>(true);

final autoDetectTagProvider = simpleStateProvider<bool>(true);
final encryptSessionOptionsProvider = simpleStateProvider<EncryptPreset?>(null);
final decryptSessionOptionsProvider = simpleStateProvider<DecryptPreset?>(null);
final inputTextProvider = simpleStateProvider<String>('');
final isProcessingProvider = simpleStateProvider<bool>(false);

// Advanced settings
final publicKeyRequiredProvider = simpleStateProvider<bool>(false);
final selectedEncryptionProvider = simpleStateProvider<EncryptionMethod>(
  EncryptionMethod.aesGcm,
);
final selectedObfuscationProvider = simpleStateProvider<ObfuscationMethod>(
  ObfuscationMethod.none,
);
final selectedCustomMapProvider =
    simpleStateProvider<CustomObfuscationProfile?>(null);
final selectedCompressionProvider = simpleStateProvider<CompressionMethod>(
  CompressionMethod.gZip,
);
final selectedSignProvider = simpleStateProvider<SignMethod>(SignMethod.none);
final publicKeyProvider = simpleStateProvider<String>('');
final inputQryptProvider = simpleStateProvider<Qrypt>(
  Qrypt(
    text: '',
    encryption: EncryptionMethod.aesGcm,
    obfuscation: ObfuscationService.defaultMethod,
    compression: CompressionMethod.gZip,
    sign: SignMethod.none,
  ),
);
final processedEncryptProvider = simpleStateProvider<Qrypt>(
  Qrypt(
    text: '',
    encryption: EncryptionMethod.aesGcm,
    obfuscation: ObfuscationService.defaultMethod,
    compression: CompressionMethod.gZip,
    sign: SignMethod.none,
  ),
);
final processedDecryptProvider = simpleStateProvider<Qrypt>(
  Qrypt(
    text: '',
    encryption: EncryptionMethod.aesGcm,
    obfuscation: ObfuscationService.defaultMethod,
    compression: CompressionMethod.gZip,
    sign: SignMethod.none,
  ),
);

final customEncryptAesKeyProvider = simpleStateProvider<String>('');
final useCustomEncryptAesKeyProvider = simpleStateProvider<bool>(false);
final customDecryptAesKeyProvider = simpleStateProvider<String>('');
final useCustomDecryptAesKeyProvider = simpleStateProvider<bool>(false);

final isMLKemModeProvider = Provider<bool>((ref) {
  return ref.watch(selectedEncryptionProvider) == EncryptionMethod.mlKem;
});
