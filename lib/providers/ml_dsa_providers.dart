// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qrypt_core/qrypt_core.dart';
import 'package:qrypt/providers/simple_state_provider.dart';

import '../services/ml_dsa/ml_dsa_key_service.dart';

final mlDsaKeyServiceProvider = Provider((ref) => MlDsaKeyService());

final mlDsaKeyPairsProvider = FutureProvider<List<QryptMLDSAKeyPair>>((
  ref,
) async {
  final service = ref.read(mlDsaKeyServiceProvider);
  return await service.getKeyPairs();
});

final selectedMlDsaSignKeyPairProvider =
    simpleStateProvider<QryptMLDSAKeyPair?>(null);
final selectedMlDsaVerifyKeyPairProvider =
    simpleStateProvider<QryptMLDSAKeyPair?>(null);
/// Public key PEM used for ML-DSA verification (replaces verifyMlDsaPublicKeyGlobal)
final verifyMlDsaPublicKeyProvider = simpleStateProvider<String>('');
final mlDsaVerifyPublicKeyProvider = verifyMlDsaPublicKeyProvider;
final signMlDsaPublicKeyProvider = simpleStateProvider<String>('');
