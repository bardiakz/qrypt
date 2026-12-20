# Qrypt — Project Context for Gemini / Antigravity

Supplement to `AGENTS.md` capturing key architecture, UX invariants, testing quirks, and release workflow details.

## Architecture & Recent Refactors (`v5.9.0+`)
- **Standalone Pure-Dart `qrypt_core` Package (`qrypt_core: ^0.4.0`, `lib/qrypt_core.dart`)**:
  - Also integrates `obfuscate: ^1.3.0` (`en2v3`, `fa2v3`, `en3`, `fa3`, `obfslot:` seeds, `BinaryPayloadEnvelope`, `1,680` tag combinations). See `docs/obfuscation.md` for wire formats and locked design decisions.
  - The stateless, pure-Dart cryptographic/pipeline core now lives in the external pub package `package:qrypt_core` (`bardiakz/qrypt_core`), re-exported by `lib/qrypt_core.dart` and verified against duplicate core files by `test/compatibility/qrypt_core_boundary_test.dart`.
  - External consumers (CLI tools, messaging apps, standalone Dart services) bootstrap `qrypt_core` with `QryptCore.initialize(...)` and supply saved AES keys for trial decryption only when desired via `AesKeyResolver` (`StaticAesKeyResolver` or a custom implementation).
  - Stateless crypto bases (`RsaCryptoService`, `KemCryptoService`, `MlDsaCryptoService`) live in `package:qrypt_core`; storage-backed app wrappers (`RSAKeyService`, `KemKeyService`, `MlDsaKeyService`) extend them in `qrypt/lib/services/`. Similarly, `ObfuscationService` accepts optional `legacyMapOverrides` (forwarded by `Obfuscate.setAllMaps()` from `ObfuscationMapRepository`).
  - App-layer persistence (`KeyValueStore`, `QryptStorageRegistry`, `FlutterSecureKeyValueStore`, `AesKeyStorageService` implementing `AesKeyResolver`, `RSAKeyStorageService`, `KemKeyStorageService`, `MlDsaKeyStorageService`, `CustomMapStorageService`, `ObfuscationMapRepository`) and `EncryptionCoordinator` stay in the `qrypt` app, preserving exact storage keys and JSON schemas locked by `test/compatibility/storage_schema_compatibility_test.dart`.
  - Flutter-specific adapters live under `lib/pages/widgets/` (`FlutterInputHandler`, `FlutterPipelinePromptDelegate`, `FlutterMemoryWiper`).
- **Headless Crypto Pipeline (`package:qrypt_core` `InputHandler`, `CompressionStage`, `CryptoStage`, `SignatureStage`, `PayloadEncodingHelpers`)**:
  - `InputHandler` lives in `package:qrypt_core` (pure Dart, storage-free, accepting an optional `AesKeyResolver? aesKeyResolver`; skips trial decryption when `null`).
  - Interactive key prompts and signature-verification status notifications flow through `PipelinePromptDelegate` (from `package:qrypt_core`), implemented in Flutter by `FlutterPipelinePromptDelegate` (with `FlutterInputHandler` in `lib/pages/widgets/flutter_input_handler.dart` passing `AesKeyStorageService` for `BuildContext`-based callers and `CustomAesKeyPromptDialog` in `lib/pages/widgets/aes/custom_aes_key_prompt_dialog.dart`) and testable without a widget tree via `HeadlessPipelinePromptDelegate`.
- **Main Screen & Coordinator (`lib/pages/encryption_page.dart`, `lib/services/encryption_coordinator.dart`, `lib/pages/widgets/encryption/*`)**:
  - `EncryptionCoordinator` owns AES key auto-selection/resolution, payload building (including legacy `en2` → `en2v2` coercion for encryption), execution, and `MemoryWiper` buffer cleanup.
  - `selectedEncryptionProvider` defaults to `EncryptionMethod.aesGcm`. `ObfuscationService.defaultMethod` remains `en2v2` (with `en2` fallback) until `5.12.0+` adoption allows flipping to `en2v3`.
  - Obfuscation selection uses `ObfsDropdownButtonForm` backed by `lib/pages/widgets/obfuscation/obfuscation_method_picker.dart` and `lib/services/obfuscation/obfuscation_method_ui.dart` (**English**, **Persian**, **Other**, plus collapsible **Basic & Legacy**; keep closed field styled with `Theme.of(context).textTheme.titleMedium` to match `DropdownButtonFormField`).
  - `CustomMapStorageService` exposes `ValueNotifier<int> changes` (bumped in `_setProfiles` on `loadAll`, `saveProfile`, and `deleteMap`); `CustomMapDropdownButtonForm` wraps its body in `ValueListenableBuilder<int>` so profile changes reflect immediately.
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
- Post-quantum KEM/DSA uses `package:oqs` backed by `liboqs-0.17.0` loaded via `OqsLoader` (`lib/services/oqs_loader_io.dart` on native, stubbed on Web); both `OqsLoader.initialize` and `Compression.setNativeLibPaths` accept optional explicit path/search-directory overrides for standalone pure-Dart usage outside a Flutter bundle.
- Android release manifest (`android/app/src/main/AndroidManifest.xml`) disables backups (`android:allowBackup="false"`, `android:fullBackupContent="false"`, `dataExtractionRules`) and omits `INTERNET` permission.

## Testing & Analyzer Gotchas
- `test/flutter_test_config.dart` calls `OqsLoader.initialize()` before tests run so tests touching `LibOQS` explicitly load `liboqs-0.17.0/` instead of falling back to any legacy binary in `bin/` (which is gitignored).
- Prefer `flutter analyze --no-pub --no-fatal-infos lib/ test/` and `flutter test --no-pub` to avoid slow dependency resolution or spurious `pubspec.lock` / `android/.../GeneratedPluginRegistrant.java` diffs (`.gitattributes` pins LF for the 4 generated plugin registrant files).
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
