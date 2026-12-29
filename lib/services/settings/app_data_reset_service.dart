// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'package:qrypt_core/qrypt_core.dart';
import '../../providers/aes_providers.dart';
import '../../providers/encryption_providers.dart';
import '../../providers/kem_providers.dart';
import '../../providers/ml_dsa_providers.dart';
import '../../providers/resource_providers.dart';
import '../../providers/rsa_providers.dart';
import '../../pages/widgets/flutter_memory_wiper.dart';
import '../clipboard_security_service.dart';
import '../obfuscation/custom_map_storage_service.dart';
import '../screen_security_service.dart';
import '../secure_storage_config.dart';
import 'settings_storage_service.dart';

/// Coordinates permanent erasure of all saved keys, custom obfuscation maps,
/// settings, and in-memory sensitive buffers ("Clear All Saved Data").
class AppDataResetService {
  AppDataResetService._();
  static final AppDataResetService instance = AppDataResetService._();

  Qrypt _createEmptyQrypt() => Qrypt(
    text: '',
    encryption: EncryptionMethod.aesGcm,
    obfuscation: ObfuscationService.defaultMethod,
    compression: CompressionMethod.gZip,
    sign: SignMethod.none,
  );

  /// Executes the full secure wipe against [container].
  ///
  /// Returns `true` if the wipe completed while still mounted (or when
  /// [isMounted] is omitted), and `false` if aborted after storage erasure
  /// because the caller unmounted.
  Future<bool> clearAllData(
    ProviderContainer container, {
    bool Function()? isMounted,
    FlutterSecureStorage storage = qryptSecureStorage,
    CustomMapStorageService? customMapStorage,
  }) async {
    final mapStorage = customMapStorage ?? CustomMapStorageService.instance;
    ClipboardSecurityService.cancelPendingClear();

    final prevInput = container.read(inputQryptProvider);
    final prevEncrypt = container.read(processedEncryptProvider);
    final prevDecrypt = container.read(processedDecryptProvider);
    container.read(inputQryptProvider.notifier).state = _createEmptyQrypt();
    container.read(processedEncryptProvider.notifier).state =
        _createEmptyQrypt();
    container.read(processedDecryptProvider.notifier).state =
        _createEmptyQrypt();
    MemoryWiper.wipeQrypt(prevInput);
    MemoryWiper.wipeQrypt(prevEncrypt);
    MemoryWiper.wipeQrypt(prevDecrypt);

    container.read(inputTextProvider.notifier).state = '';
    container.read(customEncryptAesKeyProvider.notifier).state = '';
    container.read(customDecryptAesKeyProvider.notifier).state = '';
    container.read(useCustomEncryptAesKeyProvider.notifier).state = false;
    container.read(useCustomDecryptAesKeyProvider.notifier).state = false;
    FlutterMemoryWiper.wipeTextController(
      container.read(currentTextControllerProvider),
    );
    container.read(selectedAESEncryptKeyProvider.notifier).state = null;
    container.read(selectedAESDecryptKeyProvider.notifier).state = null;
    container.read(selectedCustomMapProvider.notifier).state = null;

    // Zero owned ML-KEM / ML-DSA secret key byte buffers on currently
    // selected key pairs before detaching them (all saved keys are
    // being permanently erased by deleteAll() below).
    final selectedKemEncrypt = container.read(
      selectedKemEncryptKeyPairProvider,
    );
    final selectedKemDecrypt = container.read(
      selectedKemDecryptKeyPairProvider,
    );
    final selectedDsaSign = container.read(selectedMlDsaSignKeyPairProvider);
    final selectedDsaVerify = container.read(
      selectedMlDsaVerifyKeyPairProvider,
    );
    MemoryWiper.wipeBytes(selectedKemEncrypt?.secretKey);
    MemoryWiper.wipeBytes(selectedKemDecrypt?.secretKey);
    MemoryWiper.wipeBytes(selectedDsaSign?.secretKey);
    MemoryWiper.wipeBytes(selectedDsaVerify?.secretKey);

    // Reset all asymmetric key-pair and pasted public-key providers.
    container.read(selectedRSAEncryptKeyPairProvider.notifier).state = null;
    container.read(selectedRSADecryptKeyPairProvider.notifier).state = null;
    container.read(selectedRSASignKeyPairProvider.notifier).state = null;
    container.read(rsaReceiverPublicKeyProvider.notifier).state = '';
    container.read(rsaDecryptPublicKeyProvider.notifier).state = '';
    container.read(rsaVerifyPublicKeyProvider.notifier).state = '';

    container.read(selectedKemEncryptKeyPairProvider.notifier).state = null;
    container.read(selectedKemDecryptKeyPairProvider.notifier).state = null;
    container.read(receiverKemPublicKeyProvider.notifier).state = '';
    container.read(decryptKemPublicKeyProvider.notifier).state = '';

    container.read(selectedMlDsaSignKeyPairProvider.notifier).state = null;
    container.read(selectedMlDsaVerifyKeyPairProvider.notifier).state = null;
    container.read(verifyMlDsaPublicKeyProvider.notifier).state = '';
    container.read(signMlDsaPublicKeyProvider.notifier).state = '';

    container.read(publicKeyProvider.notifier).state = '';

    container.read(memoryWipeNonceProvider.notifier).state =
        container.read(memoryWipeNonceProvider) + 1;

    await storage.deleteAll();
    if (identical(storage, qryptSecureStorage)) {
      await SettingsStorageService.clearPresetData();
      await SettingsStorageService.clearFullScreenSwipe();
    }
    if (isMounted != null && !isMounted()) return false;

    container.invalidate(rsaKeyPairsProvider);
    container.invalidate(kemKeyPairsProvider);
    container.invalidate(mlDsaKeyPairsProvider);
    container.invalidate(aesKeysProvider);
    container.invalidate(screenSecurityProvider);
    container.invalidate(sensitiveClipboardProtectionProvider);
    container.invalidate(fullScreenSwipeProvider);
    container.invalidate(defaultPresetProvider);
    container.invalidate(defaultDecryptPresetProvider);
    container.invalidate(rememberLastUsedOptionsProvider);
    container.read(defaultEncryptionProvider.notifier).state = true;
    container.read(useTagProvider.notifier).state = true;
    container.read(autoDetectTagProvider.notifier).state = true;
    container.read(encryptSessionOptionsProvider.notifier).state = null;
    container.read(decryptSessionOptionsProvider.notifier).state = null;
    container.read(selectedEncryptionProvider.notifier).state =
        EncryptionMethod.aesGcm;
    container.read(selectedCompressionProvider.notifier).state =
        CompressionMethod.gZip;
    container.read(selectedSignProvider.notifier).state = SignMethod.none;
    container.read(selectedObfuscationProvider.notifier).state =
        ObfuscationService.defaultMethod;

    await mapStorage.loadAll();
    if (ScreenSecurityService.isSupported) {
      await ScreenSecurityService.setSecureScreen(true);
    }

    return true;
  }
}
