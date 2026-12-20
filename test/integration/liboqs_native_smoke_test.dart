// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:qrypt_core/qrypt_core.dart';

void main() {
  late InputHandler handler;
  late KemCryptoService kemService;
  late MlDsaCryptoService dsaService;
  late QryptKEMKeyPair kemKeyPair;
  late QryptMLDSAKeyPair dsaKeyPair;
  late QryptMLDSAKeyPair wrongDsaKeyPair;

  setUpAll(() {
    OqsLoader.initialize();
    QryptCore.initialize();
    handler = InputHandler();
    kemService = KemCryptoService();
    dsaService = MlDsaCryptoService(algorithm: 'ML-DSA-65');
    kemKeyPair = kemService.createKeyPair('smoke-kem', algorithm: 'ML-KEM-768');
    dsaKeyPair = dsaService.createKeyPair('smoke-dsa');
    wrongDsaKeyPair = dsaService.createKeyPair('smoke-dsa-wrong');
  });

  test('loads liboqs 0.17.x cleanly', () {
    final version = LibOQS.getVersion();
    expect(
      version.startsWith('0.17.'),
      isTrue,
      reason: 'Expected bundled liboqs 0.17.x, got "$version"',
    );
  });

  for (final obf in [ObfuscationMethod.en3, ObfuscationMethod.fa3]) {
    test(
      'ML-KEM-768 + ML-DSA-65 round-trip through InputHandler with ${obf.name}',
      () async {
        final encryptQ = Qrypt.withKem(
          text: '',
          obfuscation: obf,
          sign: SignMethod.mlDsa,
          useTag: true,
          kemReceiverPublicKey: base64.encode(kemKeyPair.publicKey),
        )..dsaKeyPair = dsaKeyPair;

        final encrypted = await handler.handleProcess(encryptQ);
        expect(encrypted.text, isNotEmpty);
        expect(encrypted.kemSharedSecret, isNotNull);
        expect(encrypted.kemSharedSecret!.length, equals(32));

        final decryptQ = Qrypt.autoDecrypt(text: encrypted.text)
          ..kemKeyPair = kemKeyPair
          ..dsaVerifyPublicKey = dsaKeyPair.publicKey;

        final decrypted = await handler.handleDeProcess(null, decryptQ, true);
        expect(decrypted.kemSharedSecret, equals(encrypted.kemSharedSecret));
        expect(decrypted.sign, equals(SignMethod.mlDsa));
        expect(decrypted.obfuscation, equals(obf));

        // Wrong ML-DSA public key must fail closed.
        final badVerifyQ = Qrypt.autoDecrypt(text: encrypted.text)
          ..kemKeyPair = kemKeyPair
          ..dsaVerifyPublicKey = wrongDsaKeyPair.publicKey;
        await expectLater(
          () => handler.handleDeProcess(null, badVerifyQ, true),
          throwsA(
            isA<Exception>().having(
              (e) => e.toString(),
              'message',
              contains('ML-DSA signature verification failed'),
            ),
          ),
        );
      },
    );
  }
}
