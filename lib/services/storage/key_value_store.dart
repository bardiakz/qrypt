// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'default_key_value_store_stub.dart'
    if (dart.library.ui) 'default_key_value_store_flutter.dart'
    as default_store;

/// Pure-Dart asynchronous key-value persistence interface used by Qrypt core
/// key and obfuscation-map storage services.
///
/// The Flutter app supplies a `FlutterSecureStorage`-backed implementation,
/// while standalone pure-Dart callers and tests can inject
/// [InMemoryKeyValueStore] or any custom backend (e.g., encrypted file,
/// OS keyring, or database).
abstract class KeyValueStore {
  const KeyValueStore();

  Future<String?> read({required String key});
  Future<void> write({required String key, required String? value});
  Future<void> delete({required String key});
  Future<void> deleteAll();
}

/// Simple pure-Dart in-memory [KeyValueStore] suitable for headless usage,
/// CLI tools, and deterministic unit tests.
class InMemoryKeyValueStore extends KeyValueStore {
  final Map<String, String> _data;

  InMemoryKeyValueStore([Map<String, String>? initialValues])
    : _data = Map<String, String>.from(initialValues ?? const {});

  @override
  Future<String?> read({required String key}) async => _data[key];

  @override
  Future<void> write({required String key, required String? value}) async {
    if (value == null) {
      _data.remove(key);
    } else {
      _data[key] = value;
    }
  }

  @override
  Future<void> delete({required String key}) async {
    _data.remove(key);
  }

  @override
  Future<void> deleteAll() async {
    _data.clear();
  }

  /// Read-only snapshot of stored entries (useful for testing/inspection).
  Map<String, String> snapshot() => Map<String, String>.unmodifiable(_data);
}

/// Global registry for the default [KeyValueStore] used when callers omit an
/// explicit `storage` argument.
class QryptStorageRegistry {
  QryptStorageRegistry._();

  static KeyValueStore? _override;

  /// Active default store: returns the explicit override if set, otherwise the
  /// platform default (`FlutterSecureStorage` in Flutter runtimes,
  /// [InMemoryKeyValueStore] in pure-Dart runtimes).
  static KeyValueStore get defaultStore =>
      _override ?? default_store.platformDefaultKeyValueStore;

  /// Overrides the process-wide default store (pass `null` to restore the
  /// platform default).
  static void setDefaultStore(KeyValueStore? store) {
    _override = store;
  }
}

class _DelegatingDefaultKeyValueStore extends KeyValueStore {
  const _DelegatingDefaultKeyValueStore();

  @override
  Future<String?> read({required String key}) =>
      QryptStorageRegistry.defaultStore.read(key: key);

  @override
  Future<void> write({required String key, required String? value}) =>
      QryptStorageRegistry.defaultStore.write(key: key, value: value);

  @override
  Future<void> delete({required String key}) =>
      QryptStorageRegistry.defaultStore.delete(key: key);

  @override
  Future<void> deleteAll() => QryptStorageRegistry.defaultStore.deleteAll();
}

/// Const delegating [KeyValueStore] referencing
/// [QryptStorageRegistry.defaultStore].
const KeyValueStore defaultKeyValueStore = _DelegatingDefaultKeyValueStore();
