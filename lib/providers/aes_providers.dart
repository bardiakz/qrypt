// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qrypt_core/qrypt_core.dart';
import 'package:qrypt/providers/simple_state_provider.dart';
import '../services/aes/aes_key_storage_service.dart';

final aesKeyStorageServiceProvider = Provider<AesKeyStorageService>(
  (ref) => const AesKeyStorageService(),
);

final aesKeysProvider = FutureProvider<List<AESKey>>((ref) async {
  final service = ref.read(aesKeyStorageServiceProvider);
  return await service.getKeys();
});

final selectedAESEncryptKeyProvider = simpleStateProvider<AESKey?>(null);
final selectedAESDecryptKeyProvider = simpleStateProvider<AESKey?>(null);
