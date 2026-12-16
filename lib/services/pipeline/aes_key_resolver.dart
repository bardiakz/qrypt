import '../../models/aes_key.dart';

/// Optional key-lookup hook used by `CryptoStage` / `InputHandler` for
/// AES-GCM saved-key trial decryption and recording the last-used key ID.
///
/// `qrypt_core` ships no persistence layer; applications (such as the Qrypt
/// Flutter app, a CLI keyring, or a messaging app) can supply an
/// [AesKeyResolver] when automatic trial decryption over saved keys is desired,
/// or omit it for completely stateless operation.
abstract class AesKeyResolver {
  const AesKeyResolver();

  /// Returns candidate saved AES keys to try during AES-GCM trial decryption.
  Future<List<AESKey>> getSavedKeys();

  /// Returns the ID of the most recently used saved AES key (tried first),
  /// or `null` if unknown.
  Future<String?> getLastUsedKeyId() async => null;

  /// Records the ID of a saved AES key that matched during interactive entry.
  Future<void> setLastUsedKeyId(String id) async {}
}

/// Stateless in-memory [AesKeyResolver] backed by an explicit list of keys.
class StaticAesKeyResolver extends AesKeyResolver {
  final List<AESKey> keys;
  final String? lastUsedKeyId;

  const StaticAesKeyResolver(this.keys, {this.lastUsedKeyId});

  @override
  Future<List<AESKey>> getSavedKeys() async => keys;

  @override
  Future<String?> getLastUsedKeyId() async => lastUsedKeyId;
}
