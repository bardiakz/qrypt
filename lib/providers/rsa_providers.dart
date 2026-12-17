import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qrypt/providers/simple_state_provider.dart';

import 'package:qrypt_core/qrypt_core.dart';
import '../services/rsa/rsa_key_service.dart';

final rsaKeyServiceProvider = Provider((ref) => RSAKeyService());

final rsaKeyPairsProvider = FutureProvider<List<RSAKeyPair>>((ref) async {
  final service = ref.read(rsaKeyServiceProvider);
  return await service.getKeyPairs();
});

final selectedRSAEncryptKeyPairProvider = simpleStateProvider<RSAKeyPair?>(
  null,
);
final selectedRSADecryptKeyPairProvider = simpleStateProvider<RSAKeyPair?>(
  null,
);
final selectedRSASignKeyPairProvider = simpleStateProvider<RSAKeyPair?>(
  null,
);
final rsaReceiverPublicKeyProvider = simpleStateProvider<String>('');
/// Public key PEM used for RSA decryption (replaces decryptPublicKeyGlobal)
final rsaDecryptPublicKeyProvider = simpleStateProvider<String>('');
final rsaVerifyPublicKeyProvider = simpleStateProvider<String>('');
