// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qrypt_core/qrypt_core.dart';
import 'package:qrypt/providers/simple_state_provider.dart';

import '../services/kem/kem_service.dart';

final kemKeyServiceProvider = Provider((ref) => KemKeyService());

final kemKeyPairsProvider = FutureProvider<List<QryptKEMKeyPair>>((ref) async {
  final service = ref.read(kemKeyServiceProvider);
  return await service.getKeyPairs();
});

final selectedKemEncryptKeyPairProvider = simpleStateProvider<QryptKEMKeyPair?>(
  null,
);
final selectedKemDecryptKeyPairProvider = simpleStateProvider<QryptKEMKeyPair?>(
  null,
);
final receiverKemPublicKeyProvider = simpleStateProvider<String>('');
/// Public key PEM used for ML-KEM decryption (replaces decryptKemPublicKeyGlobal)
final decryptKemPublicKeyProvider = simpleStateProvider<String>('');
final kemDecryptPublicKeyProvider = decryptKemPublicKeyProvider;
