import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../secure_storage_config.dart';
import 'key_value_store.dart';

/// Flutter [KeyValueStore] adapter backed by [FlutterSecureStorage].
class FlutterSecureKeyValueStore extends KeyValueStore {
  final FlutterSecureStorage _storage;

  const FlutterSecureKeyValueStore([this._storage = qryptSecureStorage]);

  @override
  Future<String?> read({required String key}) => _storage.read(key: key);

  @override
  Future<void> write({required String key, required String? value}) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete({required String key}) => _storage.delete(key: key);

  @override
  Future<void> deleteAll() => _storage.deleteAll();
}

/// Flutter-runtime default [KeyValueStore] backed by [qryptSecureStorage].
const KeyValueStore platformDefaultKeyValueStore =
    FlutterSecureKeyValueStore(qryptSecureStorage);
