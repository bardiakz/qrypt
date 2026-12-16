# Qrypt — Project Context for Gemini / Antigravity

Supplement to `AGENTS.md` capturing key architecture, UX invariants, testing quirks, and release workflow details.

## Architecture & Recent Refactors (`v5.9.0+`)
- **Stateless Pure-Dart `qrypt_core` Boundary (`lib/qrypt_core.dart`, `lib/services/qrypt_core_init.dart`, `lib/services/pipeline/aes_key_resolver.dart`, `lib/services/core_logger.dart`)**:
  - The standalone `qrypt_core` surface (`lib/qrypt_core.dart`, `lib/models/**`, `lib/resources/obfuscation/**`, `lib/services/pipeline/**`, `aes/aes_key_utils.dart`, `aes_encryption.dart`, `compression*.dart`, `core_logger.dart`, `crypto.dart`, `input_handler.dart`, `kem/kem_crypto_service.dart`, `memory_wiper.dart`, `ml_dsa/ml_dsa_crypto_service.dart`, `obfuscation/obfuscation_service.dart`, `obfuscation/v2_map_generator.dart`, `oqs_*.dart`, `qrypt_core_init.dart`, `rsa/rsa_crypto_service.dart`, `tag_manager.dart`) is 100% pure Dart **and stateless/storage-free** — enforced by `test/compatibility/qrypt_core_boundary_test.dart` (forbids `package:flutter/`, `flutter_riverpod`, `flutter_secure_storage`, `global_resources.dart`, `secure_storage_config.dart`, `key_value_store.dart`, `*_storage_service.dart`, `obfuscation_map_repository.dart`, `encryption_coordinator.dart`, `/pages/`, and `/providers/`).
  - External consumers (CLI tools, messaging apps, standalone Dart services) bootstrap the core with `QryptCore.initialize(...)` and supply saved AES keys for trial decryption only when desired via `AesKeyResolver` (`StaticAesKeyResolver` or a custom implementation).
  - Stateless crypto bases (`RsaCryptoService`, `KemCryptoService`, `MlDsaCryptoService`) live in `qrypt_core`; storage-backed app wrappers (`RSAKeyService`, `KemKeyService`, `MlDsaKeyService`) extend them in the Flutter app. Similarly, `ObfuscationService` accepts optional `legacyMapOverrides` (forwarded by `Obfuscate.setAllMaps()` from `ObfuscationMapRepository`).
  - App-layer persistence (`KeyValueStore`, `QryptStorageRegistry`, `FlutterSecureKeyValueStore`, `AesKeyStorageService` implementing `AesKeyResolver`, `RSAKeyStorageService`, `KemKeyStorageService`, `MlDsaKeyStorageService`, `CustomMapStorageService`, `ObfuscationMapRepository`) and `EncryptionCoordinator` stay in the `qrypt` app, preserving exact storage keys and JSON schemas locked by `test/compatibility/storage_schema_compatibility_test.dart`.
  - Flutter-specific adapters live under `lib/pages/widgets/` (`FlutterInputHandler`, `FlutterPipelinePromptDelegate`, `FlutterMemoryWiper`).
- **Headless Crypto Pipeline (`lib/services/input_handler.dart`, `lib/services/pipeline/*`)**:
  - `InputHandler` is pure Dart and storage-free (accepting an optional `AesKeyResolver? aesKeyResolver`; skips trial decryption when `null`) and orchestrates `CompressionStage`, `CryptoStage`, `SignatureStage`, and `PayloadEncodingHelpers`.
  - Interactive key prompts and signature-verification status notifications flow through `PipelinePromptDelegate` (`lib/services/pipeline/pipeline_prompt_delegate.dart`), implemented in Flutter by `FlutterPipelinePromptDelegate` (with `FlutterInputHandler` in `lib/pages/widgets/flutter_input_handler.dart` passing `AesKeyStorageService` for `BuildContext`-based callers and `CustomAesKeyPromptDialog` in `lib/pages/widgets/aes/custom_aes_key_prompt_dialog.dart`) and testable without a widget tree via `HeadlessPipelinePromptDelegate`.
- **Main Screen & Coordinator (`lib/pages/encryption_page.dart`, `lib/services/encryption_coordinator.dart`, `lib/pages/widgets/encryption/*`)**:
  - `EncryptionCoordinator` owns AES key auto-selection/resolution, payload building (including legacy `en2` → `en2v2` coercion for encryption), execution, and `MemoryWiper` buffer cleanup.
  - `EncryptionPage` manages text/undo controllers (`memoryWipeNonceProvider` listener + `_isDisposed` in-flight guard), desktop keyboard shortcuts, and the top header bar (Key Management button, `modeSwitch`, Settings button), composing `EncryptConfigSection`, `DecryptConfigSection`, `CustomAesKeyField`, `AutoDetectAesKeyChip`, `EncryptionSecurityWarningBanner`, and `EncryptPublicKeyShareSection` / `AutoDetectPublicKeyShareSection`.
  - Horizontal swipe-to-switch (`_onSwipeLeft` / `_onSwipeRight`) is intentionally scoped to the top header bar so horizontal text-selection drags in Input/Output fields do not toggle modes.
  - `Encapsulate & Encrypt`, `Encrypt`, and `Decrypt` button labels use `Flexible` + ellipsis (`maxLines: 1`) and `modeSwitch` uses `FittedBox(fit: BoxFit.scaleDown)` to prevent horizontal RenderFlex overflow on narrow screens (`320px+`) and large text scales.
- **Dedicated Output Panel (`lib/pages/widgets/encryption_output_panel.dart`)**:
  - `EncryptionOutputPanel` renders the divider, optional `MLKemSharedSecretCard`, section header (Clear, Ciphertext QR Share in Encrypt mode, Copy), `DecryptPipelineSummary` (signature verification status + detected `encryption • compression • obfuscation` pill), and scrollable `SelectableText` output box.
  - Tap handlers read `processedEncryptProvider` / `processedDecryptProvider` lazily via `ref.read(...)` so in-place `.text` updates work consistently alongside state updates.
  - Copy passes `isSensitive: !isEncryptMode` so only decrypted plaintext (never ciphertexts, public keys, or obfuscation maps) activates `ClipboardSecurityService` (60s auto-clear + Android `EXTRA_IS_SENSITIVE`).
- **Public Key QR Sharing (`lib/pages/widgets/asymmetric_selector_header.dart`, `lib/pages/widgets/qr/qr_share_dialog.dart`)**:
  - `AsymmetricSelectorHeader` + `resolveSelectedKeyPair<T>` provide the 1-tap `Icons.qr_code_2` public-key share button (with active key name tooltip) across `RSAKeySelector`, `KemKeySelector`, and `MlDsaKeySelector`, hidden when empty/loading. Symmetric `AESKeySelector` must never expose QR/share shortcuts.
  - `PublicKeyShareCard`, `PublicKeyShareRow`, and `showPublicKeyChoiceDialog<T>` render the expandable/retractable (`initiallyExpanded: false`) public-key shortcut card in `EncryptionPage` for Manual Encrypt (`mlKem` / `rsa`) and Auto-Detect Decrypt (`RSA` / `ML-KEM` / `ML-DSA`), syncing active selections with `selectedRSADecryptKeyPairProvider`, `selectedKemDecryptKeyPairProvider`, and `selectedMlDsaSignKeyPairProvider`.
  - `QrShareDialog` enforces `QrPayloadKind` (`publicKey`, `ciphertext`, `obfuscationMap`), wraps titles up to 2 lines so key names do not truncate, and falls back from ECC Level M to Level L for dense post-quantum keys.
- **Settings & Secure Data Reset (`lib/pages/settings_page.dart`, `lib/services/settings/app_data_reset_service.dart`, `lib/pages/widgets/settings/*`)**:
  - `SettingsPage` is a thin layout shell composing `AppearanceSettingsSection`, `ObfuscationMapSettingsSection` (with `GenerateRandomMapDialog` and `ImportCustomMapDialog`), `SecuritySettingsSection`, `AboutSettingsSection`, and `DangerZoneSection`.
  - `AppDataResetService.clearAllData` centralizes permanent erasure ("Clear All Saved Data"): cancels pending clipboard clear, wipes `Qrypt` buffers, zeroes owned ML-KEM/ML-DSA secret key byte buffers, resets all key/text providers, increments `memoryWipeNonceProvider` (which also refreshes `ObfuscationMapSettingsSection`), deletes `qryptSecureStorage`, reloads custom maps, and restores `ScreenSecurityService`.

## Native Crypto & Platform Notes
- Post-quantum KEM/DSA uses `package:oqs` backed by `liboqs-0.16.0` loaded via `OqsLoader` (`lib/services/oqs_loader_io.dart` on native, stubbed on Web); both `OqsLoader.initialize` and `Compression.setNativeLibPaths` accept optional explicit path/search-directory overrides for standalone pure-Dart usage outside a Flutter bundle.
- Android release manifest (`android/app/src/main/AndroidManifest.xml`) disables backups (`android:allowBackup="false"`, `android:fullBackupContent="false"`, `dataExtractionRules`) and omits `INTERNET` permission.

## Testing & Analyzer Gotchas
- Prefer `flutter analyze --no-pub --no-fatal-infos lib/ test/` and `flutter test --no-pub` to avoid slow dependency resolution or spurious `pubspec.lock` / `android/.../GeneratedPluginRegistrant.java` diffs.
- Note that `Dropdown_button_forms.dart` currently uses `DropdownButtonFormField` without `isExpanded: true`; keep layout tests targeting full `EncryptionPage` (`Ahem` font) at `>=400px` unless those dropdowns are updated too, and test `modeSwitch` directly down to `320px`.
- In Riverpod widget tests, give any re-pumped `ProviderScope` with different overrides a distinct `Key` (e.g. `ValueKey`) so `ProviderContainer.updateOverrides` does not assert on override-count changes.
- In `testWidgets` that trigger sensitive clipboard writes (`isSensitive: true`), call `ClipboardSecurityService.cancelPendingClear()` at the end of the test body (before teardown) so FakeAsync's `!timersPending` check succeeds.

## Release Workflow (`.github/workflows/release.yml`)
- Pushing a `v*` tag runs `verify` (`flutter analyze --no-fatal-infos --no-fatal-warnings` + `flutter test`), then builds versioned artifacts across:
  - **Android** (`arm64-v8a`, `armeabi-v7a`, `x86_64` split APKs + `.aab`; requires `KEYSTORE_BASE64`, `KEYSTORE_PASSWORD`, `KEY_ALIAS`, `KEY_PASSWORD` secrets on tag builds).
  - **Linux** (`.tar.gz`, `.deb`, `.rpm` bundling `liboqs.so`).
  - **macOS** (`.zip` bundling `liboqs.dylib` + ad-hoc `codesign` re-seal of `liboqs.dylib` and the `.app` with `macos/Runner/Release.entitlements`).
  - **Windows** (portable `.zip` with `oqs.dll` + Inno Setup `.exe`).
- Outputs `qrypt-v<version>-SHA256SUMS.txt` and creates a **draft** GitHub Release by default.
- Before tagging `vX.Y.Z`, update `version:` in `pubspec.yaml`, add a `## [X.Y.Z]` section in `CHANGELOG.md`, and keep `web/manifest.json` metadata accurate.
