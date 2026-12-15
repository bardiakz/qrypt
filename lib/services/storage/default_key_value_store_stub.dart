import 'key_value_store.dart';

/// Pure-Dart default [KeyValueStore] used when running outside Flutter
/// (`dart.library.ui` unavailable).
final KeyValueStore platformDefaultKeyValueStore = InMemoryKeyValueStore();
