import '../../models/custom_obfuscation_profile.dart';
import '../../models/kem_key_pair.dart';
import '../../models/rsa_key_pair.dart';

/// Result returned when the user selects an RSA decryption key pair (and, for
/// legacy `rsaSign` payloads, the sender's verification public key).
class RsaDecryptKeySelection {
  final RSAKeyPair keyPair;
  final String? senderPublicKey;

  const RsaDecryptKeySelection({
    required this.keyPair,
    this.senderPublicKey,
  });
}

/// UI-agnostic contract used by the cryptographic pipeline when interactive
/// user input (keys, custom obfuscation maps) or status feedback is needed.
///
/// Implementations may be Flutter dialogs (`FlutterPipelinePromptDelegate`),
/// headless stubs (`HeadlessPipelinePromptDelegate`), or custom fakes in unit
/// tests.
abstract interface class PipelinePromptDelegate {
  /// Whether the interactive host is still mounted/available to show prompts.
  bool get isAvailable;

  /// Prompts the user to pick or import a custom obfuscation map when no
  /// built-in or known custom tag matched.
  Future<CustomObfuscationProfile?> promptCustomMap({
    required String title,
    required String message,
  });

  /// Prompts the user to choose a saved AES key or enter one manually.
  Future<String?> promptAesKey();

  /// Prompts the user to select or paste the sender's RSA public key (PEM)
  /// for RSA-PSS signature verification.
  Future<String?> promptRsaVerifyPublicKey({
    required String title,
    required String message,
  });

  /// Prompts the user to select or paste the sender's ML-DSA public key
  /// (Base64-encoded) for signature verification.
  Future<String?> promptMlDsaVerifyPublicKey({
    required String title,
    required String message,
  });

  /// Prompts the user to choose an RSA key pair for decryption (and optionally
  /// the sender's public key when [publicKeyRequired] is true).
  Future<RsaDecryptKeySelection?> promptRsaDecryptKeyPair({
    required String title,
    required String message,
    required bool publicKeyRequired,
  });

  /// Prompts the user to choose an ML-KEM key pair for decapsulation.
  Future<QryptKEMKeyPair?> promptKemDecryptKeyPair({
    required String title,
    required String message,
  });

  /// Reports non-blocking status feedback (e.g., signature verified).
  void showStatusMessage(String message, {bool isError = false});
}

/// Non-interactive delegate for headless callers, CLI scripts, and pure unit
/// tests. Always reports [isAvailable] as `false` and fails closed on prompts.
class HeadlessPipelinePromptDelegate implements PipelinePromptDelegate {
  const HeadlessPipelinePromptDelegate();

  @override
  bool get isAvailable => false;

  @override
  Future<CustomObfuscationProfile?> promptCustomMap({
    required String title,
    required String message,
  }) async =>
      null;

  @override
  Future<String?> promptAesKey() async => null;

  @override
  Future<String?> promptRsaVerifyPublicKey({
    required String title,
    required String message,
  }) async =>
      null;

  @override
  Future<String?> promptMlDsaVerifyPublicKey({
    required String title,
    required String message,
  }) async =>
      null;

  @override
  Future<RsaDecryptKeySelection?> promptRsaDecryptKeyPair({
    required String title,
    required String message,
    required bool publicKeyRequired,
  }) async =>
      null;

  @override
  Future<QryptKEMKeyPair?> promptKemDecryptKeyPair({
    required String title,
    required String message,
  }) async =>
      null;

  @override
  void showStatusMessage(String message, {bool isError = false}) {}
}
