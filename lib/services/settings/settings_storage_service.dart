// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qrypt_core/qrypt_core.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:qrypt/services/settings/decrypt_preset.dart';
import 'package:qrypt/services/settings/encrypt_preset.dart';
import 'package:qrypt/providers/encryption_providers.dart';
import 'package:qrypt/providers/resource_providers.dart';
import 'package:qrypt/services/obfuscation/custom_map_storage_service.dart';
import 'package:qrypt/services/screen_security_service.dart';
import 'package:qrypt/services/secure_storage_config.dart';
import 'package:qrypt/services/storage/key_value_store.dart';

/// Serializes and coalesces async key-value writes so rapid option changes
/// never finish out of order or spam platform secure storage.
class _CoalescedKeyWriter {
  final Future<void> Function(String? value) _writeFn;
  bool _inFlight = false;
  bool _hasPending = false;
  String? _pendingValue;
  Completer<void>? _pendingWaiter;

  _CoalescedKeyWriter(this._writeFn);

  Future<void> enqueue(String? value) {
    _pendingValue = value;
    _hasPending = true;
    final waiter = _pendingWaiter ??= Completer<void>();
    if (!_inFlight) {
      _drain();
    }
    return waiter.future;
  }

  Future<void> _drain() async {
    _inFlight = true;
    try {
      while (_hasPending) {
        final next = _pendingValue;
        final waiter = _pendingWaiter;
        _hasPending = false;
        _pendingValue = null;
        _pendingWaiter = null;
        try {
          await _writeFn(next);
          waiter?.complete();
        } catch (e, st) {
          waiter?.completeError(e, st);
        }
      }
    } finally {
      _inFlight = false;
    }
  }
}

// Storage service for persisting settings
class SettingsStorageService {
  static const FlutterSecureStorage _storage = qryptSecureStorage;

  static const String _defaultPresetV1Key = 'default_encrypt_preset_v1';
  static const String _defaultDecryptPresetV1Key = 'default_decrypt_preset_v1';
  static const String _rememberLastUsedKey = 'remember_last_used_options';
  static const String _lastUsedOptionsV1Key = 'last_used_encrypt_options_v1';
  static const String _lastUsedDecryptOptionsV1Key =
      'last_used_decrypt_options_v1';

  // Legacy individual keys kept for read-only migration fallback.
  static const String _defaultEncryptionKey = 'default_encryption_method';
  static const String _defaultObfuscationKey = 'default_obfuscation_method';
  static const String _defaultCompressionKey = 'default_compression_method';
  static const String _defaultSignKey = 'default_sign_method';
  static const String _disclaimerAcceptedKey = 'disclaimer_accepted_v1';
  static const String _screenSecurityKey = 'android_flag_secure_enabled';
  static const String _sensitiveClipboardProtectionKey =
      'sensitive_clipboard_protection_enabled';
  static const String _fullScreenSwipeKey = 'full_screen_swipe_enabled';

  static final _CoalescedKeyWriter _defaultPresetWriter = _CoalescedKeyWriter(
    (value) async {
      if (value == null) {
        await defaultKeyValueStore.delete(key: _defaultPresetV1Key);
      } else {
        await defaultKeyValueStore.write(
          key: _defaultPresetV1Key,
          value: value,
        );
      }
    },
  );

  static final _CoalescedKeyWriter _lastUsedWriter = _CoalescedKeyWriter((
    value,
  ) async {
    if (value == null) {
      await defaultKeyValueStore.delete(key: _lastUsedOptionsV1Key);
    } else {
      await defaultKeyValueStore.write(
        key: _lastUsedOptionsV1Key,
        value: value,
      );
    }
  });

  static final _CoalescedKeyWriter _defaultDecryptPresetWriter =
      _CoalescedKeyWriter((value) async {
        if (value == null) {
          await defaultKeyValueStore.delete(key: _defaultDecryptPresetV1Key);
        } else {
          await defaultKeyValueStore.write(
            key: _defaultDecryptPresetV1Key,
            value: value,
          );
        }
      });

  static final _CoalescedKeyWriter _lastUsedDecryptWriter = _CoalescedKeyWriter(
    (value) async {
      if (value == null) {
        await defaultKeyValueStore.delete(key: _lastUsedDecryptOptionsV1Key);
      } else {
        await defaultKeyValueStore.write(
          key: _lastUsedDecryptOptionsV1Key,
          value: value,
        );
      }
    },
  );

  /// Whether Android screenshot/screen-recording protection (`FLAG_SECURE`)
  /// is enabled. Defaults to `true` (secure by default) until toggled off.
  static Future<bool> isScreenSecurityEnabled() async {
    try {
      final value = await _storage.read(key: _screenSecurityKey);
      if (value == null) return true;
      return value != 'false';
    } catch (_) {
      return true;
    }
  }

  static Future<void> setScreenSecurityEnabled(bool enabled) async {
    try {
      await _storage.write(
        key: _screenSecurityKey,
        value: enabled ? 'true' : 'false',
      );
    } catch (_) {}
  }

  /// Whether sensitive clipboard protection (Android 13+ `EXTRA_IS_SENSITIVE`
  /// and 60s auto-clear for copied secret keys and decrypted plaintext) is
  /// enabled. Defaults to `true` until toggled off in Settings.
  static Future<bool> isSensitiveClipboardProtectionEnabled() async {
    try {
      final value = await _storage.read(key: _sensitiveClipboardProtectionKey);
      if (value == null) return true;
      return value != 'false';
    } catch (_) {
      return true;
    }
  }

  static Future<void> setSensitiveClipboardProtectionEnabled(
    bool enabled,
  ) async {
    try {
      await _storage.write(
        key: _sensitiveClipboardProtectionKey,
        value: enabled ? 'true' : 'false',
      );
    } catch (_) {}
  }

  /// Platform-aware default for full-screen swipe navigation: enabled on
  /// mobile touch devices (Android/iOS) and disabled on desktop/web where
  /// horizontal dragging commonly selects text.
  static bool get defaultFullScreenSwipeEnabled =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  /// Whether horizontal swiping anywhere on Encrypt/Decrypt switches modes.
  /// Defaults to `true` on mobile and `false` on desktop/web; when `false`,
  /// swipe switching stays limited to the top header bar.
  static Future<bool> isFullScreenSwipeEnabled({KeyValueStore? store}) async {
    final target = store ?? defaultKeyValueStore;
    try {
      final value = await target.read(key: _fullScreenSwipeKey);
      if (value == null) return defaultFullScreenSwipeEnabled;
      return value != 'false';
    } catch (_) {
      return defaultFullScreenSwipeEnabled;
    }
  }

  static Future<void> setFullScreenSwipeEnabled(
    bool enabled, {
    KeyValueStore? store,
  }) async {
    final target = store ?? defaultKeyValueStore;
    try {
      await target.write(
        key: _fullScreenSwipeKey,
        value: enabled ? 'true' : 'false',
      );
    } catch (_) {}
  }

  static Future<void> clearFullScreenSwipe({KeyValueStore? store}) async {
    final target = store ?? defaultKeyValueStore;
    try {
      await target.delete(key: _fullScreenSwipeKey);
    } catch (_) {}
  }

  static Future<bool> isDisclaimerAccepted() async {
    try {
      final value = await _storage.read(key: _disclaimerAcceptedKey);
      return value == 'true';
    } catch (e) {
      return false;
    }
  }

  static Future<void> setDisclaimerAccepted(bool accepted) async {
    try {
      await _storage.write(
        key: _disclaimerAcceptedKey,
        value: accepted ? 'true' : 'false',
      );
    } catch (e) {}
  }

  static Future<EncryptionMethod> getDefaultEncryptionMethod() async {
    try {
      final value = await _storage.read(key: _defaultEncryptionKey);
      if (value != null) {
        return EncryptionMethod.values.firstWhere(
          (e) => e.name == value,
          orElse: () => EncryptionMethod.aesGcm,
        );
      }
    } catch (e) {}
    return EncryptionMethod.aesGcm;
  }

  static Future<void> setDefaultEncryptionMethod(
    EncryptionMethod method,
  ) async {
    await _storage.write(key: _defaultEncryptionKey, value: method.name);
  }

  static Future<ObfuscationMethod> getDefaultObfuscationMethod() async {
    try {
      final value = await _storage.read(key: _defaultObfuscationKey);
      if (value != null) {
        final parsed = ObfuscationMethod.values.firstWhere(
          (e) => e.name == value && e != ObfuscationMethod.custom,
          orElse: () => ObfuscationService.defaultMethod,
        );
        final eq = parsed.v2Equivalent;
        return eq == ObfuscationMethod.custom
            ? ObfuscationService.defaultMethod
            : eq;
      }
    } catch (e) {}
    return ObfuscationService.defaultMethod;
  }

  static Future<void> setDefaultObfuscationMethod(
    ObfuscationMethod method,
  ) async {
    await _storage.write(key: _defaultObfuscationKey, value: method.name);
  }

  static Future<CompressionMethod> getDefaultCompressionMethod() async {
    try {
      final value = await _storage.read(key: _defaultCompressionKey);
      if (value != null) {
        return CompressionMethod.values.firstWhere(
          (e) => e.name == value,
          orElse: () => CompressionMethod.gZip,
        );
      }
    } catch (e) {}
    return CompressionMethod.gZip;
  }

  static Future<void> setDefaultCompressionMethod(
    CompressionMethod method,
  ) async {
    await _storage.write(key: _defaultCompressionKey, value: method.name);
  }

  static Future<SignMethod> getDefaultSignMethod() async {
    try {
      final value = await _storage.read(key: _defaultSignKey);
      if (value != null) {
        return SignMethod.values.firstWhere(
          (e) => e.name == value,
          orElse: () => SignMethod.none,
        );
      }
    } catch (e) {}
    return SignMethod.none;
  }

  static Future<void> setDefaultSignMethod(SignMethod method) async {
    await _storage.write(key: _defaultSignKey, value: method.name);
  }

  /// Loads the persisted atomic [EncryptPreset] (`default_encrypt_preset_v1`),
  /// migrating once on read from the 4 legacy individual keys if present.
  static Future<EncryptPreset> getDefaultPreset({KeyValueStore? store}) async {
    final target = store ?? defaultKeyValueStore;
    try {
      final raw = await target.read(key: _defaultPresetV1Key);
      if (raw != null && raw.trim().isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          final parsed = EncryptPreset.fromJson(
            Map<String, dynamic>.from(decoded),
          );
          if (parsed != null) return parsed;
        }
        return EncryptPreset.builtInDefault;
      }

      final legacyEnc = await target.read(key: _defaultEncryptionKey);
      final legacyObf = await target.read(key: _defaultObfuscationKey);
      final legacyComp = await target.read(key: _defaultCompressionKey);
      final legacySign = await target.read(key: _defaultSignKey);
      if (legacyEnc != null ||
          legacyObf != null ||
          legacyComp != null ||
          legacySign != null) {
        final enc = EncryptionMethod.values.firstWhere(
          (e) => e.name == legacyEnc,
          orElse: () => EncryptionMethod.aesGcm,
        );
        final obf = ObfuscationMethod.values.firstWhere(
          (e) => e.name == legacyObf && e != ObfuscationMethod.custom,
          orElse: () => ObfuscationService.defaultMethod,
        );
        final comp = CompressionMethod.values.firstWhere(
          (e) => e.name == legacyComp,
          orElse: () => CompressionMethod.gZip,
        );
        final sign = SignMethod.values.firstWhere(
          (e) => e.name == legacySign,
          orElse: () => SignMethod.none,
        );
        return EncryptPreset(
          encryption: enc,
          compression: comp,
          sign: sign,
          obfuscation: obf,
          useTag: true,
        );
      }
    } catch (_) {}
    return EncryptPreset.builtInDefault;
  }

  static Future<void> saveDefaultPreset(
    EncryptPreset preset, {
    KeyValueStore? store,
  }) async {
    final encoded = jsonEncode(preset.toJson());
    if (store != null) {
      await store.write(key: _defaultPresetV1Key, value: encoded);
    } else {
      await _defaultPresetWriter.enqueue(encoded);
    }
  }

  static Future<void> resetDefaultPreset({KeyValueStore? store}) async {
    final target = store ?? defaultKeyValueStore;
    if (store != null) {
      await target.delete(key: _defaultPresetV1Key);
    } else {
      await _defaultPresetWriter.enqueue(null);
    }
    try {
      await target.delete(key: _defaultEncryptionKey);
      await target.delete(key: _defaultObfuscationKey);
      await target.delete(key: _defaultCompressionKey);
      await target.delete(key: _defaultSignKey);
    } catch (_) {}
  }

  /// Whether Encrypt mode restores the last-used option state on launch.
  /// Defaults to `false` so launches start from the Default Preset unless opted in.
  static Future<bool> getRememberLastUsedOptions({KeyValueStore? store}) async {
    final target = store ?? defaultKeyValueStore;
    try {
      final value = await target.read(key: _rememberLastUsedKey);
      return value == 'true';
    } catch (_) {
      return false;
    }
  }

  static Future<void> setRememberLastUsedOptions(
    bool enabled, {
    KeyValueStore? store,
  }) async {
    final target = store ?? defaultKeyValueStore;
    try {
      await target.write(
        key: _rememberLastUsedKey,
        value: enabled ? 'true' : 'false',
      );
      if (!enabled) {
        await clearLastUsedEncryptOptions(store: store);
        await clearLastUsedDecryptOptions(store: store);
      }
    } catch (_) {}
  }

  static Future<LastUsedEncryptOptions?> getLastUsedEncryptOptions({
    KeyValueStore? store,
  }) async {
    final target = store ?? defaultKeyValueStore;
    try {
      final raw = await target.read(key: _lastUsedOptionsV1Key);
      if (raw == null || raw.trim().isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return LastUsedEncryptOptions.fromJson(
          Map<String, dynamic>.from(decoded),
        );
      }
    } catch (_) {}
    return null;
  }

  static Future<void> saveLastUsedEncryptOptions(
    LastUsedEncryptOptions options, {
    KeyValueStore? store,
  }) async {
    final encoded = jsonEncode(options.toJson());
    try {
      if (store != null) {
        await store.write(key: _lastUsedOptionsV1Key, value: encoded);
      } else {
        await _lastUsedWriter.enqueue(encoded);
      }
    } catch (_) {}
  }

  static Future<void> clearLastUsedEncryptOptions({
    KeyValueStore? store,
  }) async {
    try {
      if (store != null) {
        await store.delete(key: _lastUsedOptionsV1Key);
      } else {
        await _lastUsedWriter.enqueue(null);
      }
    } catch (_) {}
  }

  /// Loads the persisted atomic [DecryptPreset] (`default_decrypt_preset_v1`).
  static Future<DecryptPreset> getDefaultDecryptPreset({
    KeyValueStore? store,
  }) async {
    final target = store ?? defaultKeyValueStore;
    try {
      final raw = await target.read(key: _defaultDecryptPresetV1Key);
      if (raw != null && raw.trim().isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          final parsed = DecryptPreset.fromJson(
            Map<String, dynamic>.from(decoded),
          );
          if (parsed != null) return parsed;
        }
      }
    } catch (_) {}
    return DecryptPreset.builtInDefault;
  }

  static Future<void> saveDefaultDecryptPreset(
    DecryptPreset preset, {
    KeyValueStore? store,
  }) async {
    final encoded = jsonEncode(preset.toJson());
    if (store != null) {
      await store.write(key: _defaultDecryptPresetV1Key, value: encoded);
    } else {
      await _defaultDecryptPresetWriter.enqueue(encoded);
    }
  }

  static Future<void> resetDefaultDecryptPreset({KeyValueStore? store}) async {
    if (store != null) {
      await store.delete(key: _defaultDecryptPresetV1Key);
    } else {
      await _defaultDecryptPresetWriter.enqueue(null);
    }
  }

  static Future<DecryptPreset?> getLastUsedDecryptOptions({
    KeyValueStore? store,
  }) async {
    final target = store ?? defaultKeyValueStore;
    try {
      final raw = await target.read(key: _lastUsedDecryptOptionsV1Key);
      if (raw == null || raw.trim().isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return DecryptPreset.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {}
    return null;
  }

  static Future<void> saveLastUsedDecryptOptions(
    DecryptPreset preset, {
    KeyValueStore? store,
  }) async {
    final encoded = jsonEncode(preset.toJson());
    try {
      if (store != null) {
        await store.write(key: _lastUsedDecryptOptionsV1Key, value: encoded);
      } else {
        await _lastUsedDecryptWriter.enqueue(encoded);
      }
    } catch (_) {}
  }

  static Future<void> clearLastUsedDecryptOptions({
    KeyValueStore? store,
  }) async {
    try {
      if (store != null) {
        await store.delete(key: _lastUsedDecryptOptionsV1Key);
      } else {
        await _lastUsedDecryptWriter.enqueue(null);
      }
    } catch (_) {}
  }

  /// Erases default presets (Encrypt & Decrypt), legacy preset keys,
  /// remember-last-used toggle, and saved last-used snapshots, serialized
  /// behind any in-flight writes.
  static Future<void> clearPresetData({KeyValueStore? store}) async {
    final target = store ?? defaultKeyValueStore;
    await resetDefaultPreset(store: store);
    await resetDefaultDecryptPreset(store: store);
    await clearLastUsedEncryptOptions(store: store);
    await clearLastUsedDecryptOptions(store: store);
    try {
      await target.delete(key: _rememberLastUsedKey);
    } catch (_) {}
  }

  /// Loads and resolves initial Decrypt options before `runApp`.
  static Future<StartupDecryptState> loadStartupDecryptState({
    List<CustomObfuscationProfile>? profiles,
    bool? rememberLastUsedOptions,
    KeyValueStore? store,
  }) async {
    final preset = await getDefaultDecryptPreset(store: store);
    final remember =
        rememberLastUsedOptions ??
        await getRememberLastUsedOptions(store: store);
    final lastUsed = remember
        ? await getLastUsedDecryptOptions(store: store)
        : null;
    return StartupDecryptState.resolve(
      defaultPreset: preset,
      rememberLastUsedOptions: remember,
      lastUsed: lastUsed,
      profiles: profiles ?? CustomMapStorageService.instance.profiles,
    );
  }

  /// Loads and resolves initial Encrypt options before `runApp`.
  static Future<StartupEncryptState> loadStartupEncryptState({
    List<CustomObfuscationProfile>? profiles,
    KeyValueStore? store,
  }) async {
    final preset = await getDefaultPreset(store: store);
    final remember = await getRememberLastUsedOptions(store: store);
    final lastUsed = remember
        ? await getLastUsedEncryptOptions(store: store)
        : null;
    return StartupEncryptState.resolve(
      defaultPreset: preset,
      rememberLastUsedOptions: remember,
      lastUsed: lastUsed,
      profiles: profiles ?? CustomMapStorageService.instance.profiles,
    );
  }
}

// State notifier for managing default encryption settings
class DefaultEncryptionSettingsNotifier
    extends Notifier<AsyncValue<Map<String, dynamic>>> {
  @override
  AsyncValue<Map<String, dynamic>> build() {
    _loadSettings();
    return const AsyncValue.loading();
  }

  Future<void> _loadSettings() async {
    try {
      final encryption =
          await SettingsStorageService.getDefaultEncryptionMethod();
      final obfuscation =
          await SettingsStorageService.getDefaultObfuscationMethod();
      final compression =
          await SettingsStorageService.getDefaultCompressionMethod();
      final sign = await SettingsStorageService.getDefaultSignMethod();

      state = AsyncValue.data({
        'encryption': encryption,
        'obfuscation': obfuscation,
        'compression': compression,
        'sign': sign,
      });
    } catch (e, stackTrace) {
      state = AsyncValue.error(e, stackTrace);
    }
  }

  Future<void> setDefaultEncryption(EncryptionMethod method) async {
    try {
      await SettingsStorageService.setDefaultEncryptionMethod(method);
      await _loadSettings(); // Reload to ensure consistency
    } catch (e, stackTrace) {
      state = AsyncValue.error(e, stackTrace);
    }
  }

  Future<void> setDefaultObfuscation(ObfuscationMethod method) async {
    try {
      await SettingsStorageService.setDefaultObfuscationMethod(method);
      await _loadSettings();
    } catch (e, stackTrace) {
      state = AsyncValue.error(e, stackTrace);
    }
  }

  Future<void> setDefaultCompression(CompressionMethod method) async {
    try {
      await SettingsStorageService.setDefaultCompressionMethod(method);
      await _loadSettings();
    } catch (e, stackTrace) {
      state = AsyncValue.error(e, stackTrace);
    }
  }

  Future<void> setDefaultSign(SignMethod method) async {
    try {
      await SettingsStorageService.setDefaultSignMethod(method);
      await _loadSettings();
    } catch (e, stackTrace) {
      state = AsyncValue.error(e, stackTrace);
    }
  }
}

/// Manages Android `FLAG_SECURE` (screenshot & screen-recording protection) state.
class ScreenSecurityNotifier extends Notifier<bool> {
  bool _userUpdated = false;

  @override
  bool build() {
    _userUpdated = false;
    _load();
    return true;
  }

  Future<void> _load() async {
    final enabled = await SettingsStorageService.isScreenSecurityEnabled();
    if (!_userUpdated && ref.mounted) {
      state = enabled;
      await ScreenSecurityService.setSecureScreen(enabled);
    }
  }

  Future<void> setEnabled(bool enabled) async {
    _userUpdated = true;
    state = enabled;
    await SettingsStorageService.setScreenSecurityEnabled(enabled);
    await ScreenSecurityService.setSecureScreen(enabled);
  }
}

final screenSecurityProvider = NotifierProvider<ScreenSecurityNotifier, bool>(
  ScreenSecurityNotifier.new,
);

/// Manages sensitive clipboard protection state (default ON).
class SensitiveClipboardProtectionNotifier extends Notifier<bool> {
  bool _userUpdated = false;

  @override
  bool build() {
    _userUpdated = false;
    _load();
    return true;
  }

  Future<void> _load() async {
    final enabled =
        await SettingsStorageService.isSensitiveClipboardProtectionEnabled();
    if (!_userUpdated && ref.mounted) {
      state = enabled;
    }
  }

  Future<void> setEnabled(bool enabled) async {
    _userUpdated = true;
    state = enabled;
    await SettingsStorageService.setSensitiveClipboardProtectionEnabled(
      enabled,
    );
  }
}

final sensitiveClipboardProtectionProvider =
    NotifierProvider<SensitiveClipboardProtectionNotifier, bool>(
      SensitiveClipboardProtectionNotifier.new,
    );

/// Manages whether horizontal swiping anywhere on Encrypt/Decrypt switches modes.
/// Defaults to `true` on mobile (Android/iOS) and `false` on desktop/web.
class FullScreenSwipeNotifier extends Notifier<bool> {
  final bool? _initialValue;
  bool _userUpdated = false;

  FullScreenSwipeNotifier([this._initialValue]);

  @override
  bool build() {
    _userUpdated = false;
    final initial = _initialValue;
    if (initial != null) return initial;
    _load();
    return SettingsStorageService.defaultFullScreenSwipeEnabled;
  }

  Future<void> _load() async {
    final enabled = await SettingsStorageService.isFullScreenSwipeEnabled();
    if (!_userUpdated && ref.mounted) {
      state = enabled;
    }
  }

  Future<void> setEnabled(bool enabled) async {
    _userUpdated = true;
    state = enabled;
    await SettingsStorageService.setFullScreenSwipeEnabled(enabled);
  }
}

final fullScreenSwipeProvider = NotifierProvider<FullScreenSwipeNotifier, bool>(
  FullScreenSwipeNotifier.new,
);

/// Manages the user's editable local Default Preset (`AES-GCM • GZip • EN2 (v2) • Tag`
/// unless customized).
class DefaultPresetNotifier extends Notifier<EncryptPreset> {
  final EncryptPreset? _initialPreset;
  bool _userUpdated = false;

  DefaultPresetNotifier([this._initialPreset]);

  @override
  EncryptPreset build() {
    _userUpdated = false;
    final initial = _initialPreset;
    if (initial != null) return initial;
    _load();
    return EncryptPreset.builtInDefault;
  }

  Future<void> _load() async {
    final loaded = await SettingsStorageService.getDefaultPreset();
    if (!_userUpdated && ref.mounted) {
      state = loaded;
    }
  }

  Future<void> savePreset(EncryptPreset preset) async {
    _userUpdated = true;
    state = preset;
    await SettingsStorageService.saveDefaultPreset(preset);
  }

  Future<void> resetToBuiltIn() async {
    _userUpdated = true;
    state = EncryptPreset.builtInDefault;
    await SettingsStorageService.resetDefaultPreset();
  }
}

final defaultPresetProvider =
    NotifierProvider<DefaultPresetNotifier, EncryptPreset>(
      DefaultPresetNotifier.new,
    );

/// Manages the user's editable local Decrypt Default Preset (`Auto-detect
/// (from Tag)` unless customized).
class DefaultDecryptPresetNotifier extends Notifier<DecryptPreset> {
  final DecryptPreset? _initialPreset;
  bool _userUpdated = false;

  DefaultDecryptPresetNotifier([this._initialPreset]);

  @override
  DecryptPreset build() {
    _userUpdated = false;
    final initial = _initialPreset;
    if (initial != null) return initial;
    _load();
    return DecryptPreset.builtInDefault;
  }

  Future<void> _load() async {
    final loaded = await SettingsStorageService.getDefaultDecryptPreset();
    if (!_userUpdated && ref.mounted) {
      state = loaded;
    }
  }

  Future<void> savePreset(DecryptPreset preset) async {
    _userUpdated = true;
    state = preset;
    await SettingsStorageService.saveDefaultDecryptPreset(preset);
  }

  Future<void> resetToBuiltIn() async {
    _userUpdated = true;
    state = DecryptPreset.builtInDefault;
    await SettingsStorageService.resetDefaultDecryptPreset();
  }
}

final defaultDecryptPresetProvider =
    NotifierProvider<DefaultDecryptPresetNotifier, DecryptPreset>(
      DefaultDecryptPresetNotifier.new,
    );

/// Manages the opt-in "Remember Last Used Options" toggle (default OFF).
class RememberLastUsedOptionsNotifier extends Notifier<bool> {
  final bool? _initialValue;
  bool _userUpdated = false;

  RememberLastUsedOptionsNotifier([this._initialValue]);

  @override
  bool build() {
    _userUpdated = false;
    final initial = _initialValue;
    if (initial != null) return initial;
    _load();
    return false;
  }

  Future<void> _load() async {
    final enabled = await SettingsStorageService.getRememberLastUsedOptions();
    if (!_userUpdated && ref.mounted) {
      state = enabled;
    }
  }

  Future<void> setEnabled(bool enabled) async {
    _userUpdated = true;
    state = enabled;
    await SettingsStorageService.setRememberLastUsedOptions(enabled);
    if (enabled && ref.mounted) {
      if (ref.read(appModeProvider) == AppMode.encrypt) {
        final snapshot = captureCurrentEncryptOptions(ref);
        await SettingsStorageService.saveLastUsedEncryptOptions(snapshot);
        final decryptSession = ref.read(decryptSessionOptionsProvider);
        if (decryptSession != null) {
          await SettingsStorageService.saveLastUsedDecryptOptions(
            decryptSession,
          );
        }
      } else {
        final decryptSnapshot = captureCurrentDecryptOptions(ref);
        await SettingsStorageService.saveLastUsedDecryptOptions(
          decryptSnapshot,
        );
        final encryptSession = ref.read(encryptSessionOptionsProvider);
        if (encryptSession != null) {
          await SettingsStorageService.saveLastUsedEncryptOptions(
            LastUsedEncryptOptions(
              defaultEncryption: ref.read(defaultEncryptionProvider),
              options: encryptSession,
            ),
          );
        }
      }
    }
  }
}

final rememberLastUsedOptionsProvider =
    NotifierProvider<RememberLastUsedOptionsNotifier, bool>(
      RememberLastUsedOptionsNotifier.new,
    );

/// Captures the current non-secret Encrypt screen option state.
LastUsedEncryptOptions captureCurrentEncryptOptions(Ref ref) {
  final preset = EncryptPreset(
    encryption: ref.read(selectedEncryptionProvider),
    compression: ref.read(selectedCompressionProvider),
    sign: ref.read(selectedSignProvider),
    obfuscation: ref.read(selectedObfuscationProvider),
    customProfileId: ref.read(selectedCustomMapProvider)?.id,
    useTag: ref.read(useTagProvider),
  );
  return LastUsedEncryptOptions(
    defaultEncryption: ref.read(defaultEncryptionProvider),
    options: preset,
  );
}

/// Captures the current non-secret Encrypt screen option state from a [WidgetRef].
LastUsedEncryptOptions captureCurrentEncryptOptionsFromWidget(WidgetRef ref) {
  final preset = EncryptPreset(
    encryption: ref.read(selectedEncryptionProvider),
    compression: ref.read(selectedCompressionProvider),
    sign: ref.read(selectedSignProvider),
    obfuscation: ref.read(selectedObfuscationProvider),
    customProfileId: ref.read(selectedCustomMapProvider)?.id,
    useTag: ref.read(useTagProvider),
  );
  return LastUsedEncryptOptions(
    defaultEncryption: ref.read(defaultEncryptionProvider),
    options: preset,
  );
}

/// Captures the current non-secret Decrypt screen option state.
DecryptPreset captureCurrentDecryptOptions(Ref ref) {
  return DecryptPreset(
    autoDetectTag: ref.read(autoDetectTagProvider),
    encryption: ref.read(selectedEncryptionProvider),
    compression: ref.read(selectedCompressionProvider),
    sign: ref.read(selectedSignProvider),
    obfuscation: ref.read(selectedObfuscationProvider),
    customProfileId: ref.read(selectedCustomMapProvider)?.id,
  );
}

/// Captures the current non-secret Decrypt screen option state from a [WidgetRef].
DecryptPreset captureCurrentDecryptOptionsFromWidget(WidgetRef ref) {
  return DecryptPreset(
    autoDetectTag: ref.read(autoDetectTagProvider),
    encryption: ref.read(selectedEncryptionProvider),
    compression: ref.read(selectedCompressionProvider),
    sign: ref.read(selectedSignProvider),
    obfuscation: ref.read(selectedObfuscationProvider),
    customProfileId: ref.read(selectedCustomMapProvider)?.id,
  );
}
