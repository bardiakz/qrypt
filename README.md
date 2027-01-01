# Qrypt 🔐

[![Google Play](https://img.shields.io/badge/Google_Play-414141?style=for-the-badge&logo=data:image/svg%2Bxml;base64,PHN2ZyB4bWxucz0iaHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmciIHZpZXdCb3g9IjAgMCAyNCAyNCI%2BPHBhdGggZmlsbD0iIzAwRDJGRiIgZD0iTTMuNiAyTDEzLjQgMTIgMy42IDIyWiIvPjxwYXRoIGZpbGw9IiMwMEYwNzYiIGQ9Ik0zLjYgMkwxNi4xIDkuMiAxMy40IDEyWiIvPjxwYXRoIGZpbGw9IiNGRkJDMDAiIGQ9Ik0xNi4xIDkuMkwyMSAxMiAxNi4xIDE0LjggMTMuNCAxMloiLz48cGF0aCBmaWxsPSIjRkYzQTQ0IiBkPSJNMy42IDIyTDEzLjQgMTIgMTYuMSAxNC44WiIvPjwvc3ZnPg==)](https://play.google.com/store/apps/details?id=com.bardiakz.qrypt)
[![Flathub](https://img.shields.io/badge/Flathub-4A86CF?style=for-the-badge&logo=flathub&logoColor=white)](https://flathub.org/apps/io.github.bardiakz.Qrypt)
[![GitHub Release](https://img.shields.io/github/v/release/bardiakz/qrypt?style=for-the-badge&logo=github)](https://github.com/bardiakz/qrypt/releases)
[![License: MPL 2.0](https://img.shields.io/badge/License-MPL_2.0-brightgreen.svg?style=for-the-badge)](LICENSE)

Offline Flutter app for compressing, encrypting, signing, and obfuscating text. Built for exchanging messages over channels where end-to-end encryption is unavailable, restricted or monitored (SMS, email, forums, etc.).

**⚠️ Disclaimer**: This tool is for educational and legitimate privacy use cases only. It has not undergone a formal third-party security audit. Users are responsible for compliance with local laws and regulations regarding encryption and data protection.

---

## Screenshots

| Encrypt (`AES-GCM • GZip • EN3 Sentences • Tag`) | Auto-Detect Decrypt |
| :---: | :---: |
| <img src="docs/Screenshots/S1%20%281%29.png" alt="Qrypt Encrypt screen showing plaintext turned into English sentences with EN3 and AES-GCM" width="400"> | <img src="docs/Screenshots/S1%20%282%29.png" alt="Qrypt Decrypt screen auto-detecting AES-GCM, GZip, and EN3 from the tag and recovering the plaintext" width="400"> |

---

## Download & Install

- **Android:** [Google Play](https://play.google.com/store/apps/details?id=com.bardiakz.qrypt) or split APKs (`arm64-v8a`, `armeabi-v7a`, `x86_64`) on [GitHub Releases](https://github.com/bardiakz/qrypt/releases)
- **Linux:** [Flathub](https://flathub.org/apps/io.github.bardiakz.Qrypt) (`flatpak install flathub io.github.bardiakz.Qrypt`), or `.deb`, `.rpm`, and `.tar.gz` packages (`x86_64`, `aarch64`) on [GitHub Releases](https://github.com/bardiakz/qrypt/releases)
- **Windows:** Installer (`.exe`) and portable `.zip` (`x64`) on [GitHub Releases](https://github.com/bardiakz/qrypt/releases)
- **macOS:** App bundle (`.zip`) on [GitHub Releases](https://github.com/bardiakz/qrypt/releases)

All GitHub Release builds include a `qrypt-v<version>-SHA256SUMS.txt` manifest.

---

## Features

### Encryption
- **AES-GCM** (default), **AES-CBC**, and **AES-CTR** with 128 or 256-bit keys and random IVs *(192-bit keys become decrypt-only starting in v5.16.0 for legacy compatibility)*.
- **RSA-OAEP-256** (2048, 3072, 4096-bit) with pre-encryption payload size checks.
- **ML-KEM** (FIPS 203): 512, 768 (default), and 1024 with automatic parameter-set detection from recipient public keys. Compression is locked to `None` in ML-KEM mode.
- **None:** Passes plaintext directly to signing/obfuscation (shows an in-app warning; falls back to Base64 if obfuscation is also `None`).

### Digital Signatures
Signatures follow an **Encrypt-then-Sign (EtS)** pipeline, can be combined with any cipher or used standalone, and fail closed on verification errors:
- **ML-DSA** (FIPS 204): 44, 65 (default), and 87 with automatic parameter-set detection.
- **RSA-PSS** (SHA-256, 32-byte salt): 2048, 3072, and 4096-bit keys.
- **None:** Unsigned output.

### Compression
- **GZip** (default), **Zstd**, **Brotli**, **LZ4**, or **None**.

### Obfuscation
- **Positional word & sentence modes (recommended):** `EN2 Compact` (`en2v3`), `FA2 Compact` (`fa2v3`), `EN3 Sentences` (`en3`), and `FA3 Sentences` (`fa3`), powered by `obfuscate` `^1.3.0` (1 byte per word, 256 words per slot — half the word count of Classic v2).
- **Classic v2 maps:** `EN1` / `FA1` (single-letter tokens, 2 letters/byte with no spaces) and `EN2` / `FA2` (`en2v2` default preset for compatibility with Qrypt ≤ 5.11). Legacy v1 decoding is kept for backward compatibility.
- **Custom profiles:** Save and share either **`obfslot:` Slot Seed profiles** (with optional custom rotating sentence templates, live preview, and bare seed copy/import) or **17-entry v2 maps** from 10 pools (English/Persian words, Latin, Persian, Cyrillic, Greek, Hebrew, Armenian, Georgian, Hiragana), with JSON/QR sharing, collision checks, and forward-safe storage for future profile versions.
- **Grouped picker & basic transforms:** Language-grouped obfuscation picker (**English**, **Persian**, **Other**) with live 1-line previews (RTL for Persian) and a collapsible **Basic & Legacy** drawer (`en2v2`/`fa2v2`, `Base64`, `ROT13`, `XOR` with fixed key `42`, and decrypt-only v1 modes). See [docs/obfuscation.md](docs/obfuscation.md) for wire formats and design notes.

### Tagging, QR Sharing & Shortcuts
- **Routing tags:** Optional 6-character HMAC tags covering 1,680 built-in pipeline combinations for one-tap auto-decryption and verification.
- **QR sharing:** Share public keys, ciphertexts, and custom obfuscation maps via QR (with full-screen zoom and ECC fallback). Private keys and symmetric AES keys are never exported via QR.
- **Desktop shortcuts:** `Ctrl+Enter` (Encrypt/Decrypt), `Ctrl+M` (Switch Mode), `Ctrl+Shift+C` (Copy Output), `Ctrl+L` (Clear Input).
- **Backward compatibility:** Decodes legacy combined `rsaSign` payloads and v1 obfuscation tags.

---

## Processing Pipeline

Default preset: `AES-GCM • GZip • EN2 (v2) • Tag` *(manual mode also defaults encryption to `AES-GCM`)*

```mermaid
flowchart LR
  A["Input Text"] --> B["Compression*"]
  B --> C["Encryption"]
  C --> D["Signing (EtS)"]
  D --> E["Prepend Tag"]
  E --> F["Obfuscation"]
  F --> G["Output"]
```

- **Compression:** `GZip`, `Zstd`, `Brotli`, `LZ4`, or `None` *(\*locked to `None` when using ML-KEM)*
- **Encryption:** `AES-GCM`, `AES-CBC`, `AES-CTR`, `RSA-OAEP-256`, `ML-KEM`, or `None`
- **Signing:** `ML-DSA`, `RSA-PSS`, or `None` *(Encrypt-then-Sign)*
- **Tag:** Optional 6-character HMAC routing hint prepended before obfuscation
- **Obfuscation:** `EN2 Compact`/`FA2 Compact`, `EN3`/`FA3` rotating sentences, `EN1`/`FA1`/`EN2 (v2)`/`FA2 (v2)`, custom `obfslot:` seeds or v2 maps, `Base64`, `ROT13`, `XOR`, or `None`

---

## Key Exchange Flow (ML-KEM)

```mermaid
sequenceDiagram
  participant Alice as Alice (Sender)
  participant Bob as Bob (Receiver)
  Note over Bob: 1. Generate ML-KEM key pair (512 / 768 / 1024)
  Bob->>Alice: Public Key
  Note over Alice: 2. Encapsulate → 32B Secret + KEM Ciphertext
  Alice->>Bob: KEM Ciphertext (optionally signed)
  Note over Bob: 3. Decapsulate → 32B Secret
  Note over Alice,Bob: Both can save the 32B secret as a 256-bit AES key
```

Sign the KEM package with **ML-DSA** or **RSA-PSS** to verify sender identity and mitigate MITM attacks.

---

## Key Management

Keys are stored locally using `FlutterSecureStorage` (Android Keystore, Apple Keychain with `unlocked_this_device`, Linux Secret Service via `libsecret`, Windows DPAPI):

- **AES:** 128 and 256-bit keys for encryption; 192-bit keys become decrypt-only starting in v5.16.0 for legacy compatibility (supports raw UTF-8, Base64, and Hex formats).
- **RSA:** 2048, 3072 (default), and 4096-bit key pairs with PEM/PKCS#8 import/export and separate keys for encryption and signing.
- **ML-KEM & ML-DSA:** On-device generation and management for all standard parameter sets.
- **Custom profiles:** Local generation, JSON/seed import & export, and QR sharing (`obfslot:` Slot Seed profiles and 17-entry v2 maps).

---

## Security & Privacy

1. **Offline only:** Zero network requests, analytics, or telemetry (`offline-only` in AppStream metadata; built without `INTERNET` permission on Android). See [PRIVACY_POLICY.md](PRIVACY_POLICY.md).
2. **No bundled secrets:** No hardcoded keys or `.env` files.
3. **Fail-closed verification:** Missing keys, corrupt signatures, or tampering halt decompression and decryption immediately.
4. **Memory & undo clearing:** Zeroes mutable secret byte buffers (`compressedText`, `deCompressedText`, `kemSharedSecret`, `ciphertext`) and resets undo stacks on clear, reset, and page disposal (best-effort: immutable Dart `String` values on the managed heap rely on garbage collection).
5. **Clipboard protection:** Marks copied secrets and decrypted plaintext as sensitive on Android 13+ (`EXTRA_IS_SENSITIVE`) and auto-clears the clipboard after 60 seconds if unchanged.
6. **Screen security:** Enables Android `FLAG_SECURE` by default (configurable in Settings).
7. **Payload bounds:** Enforces RSA-OAEP plaintext limits and a 25 MB streaming decompression cap across all codecs.
8. **Data erasure:** **Settings -> Clear All Saved Data** wipes stored keys, custom maps, settings, pending clipboard timers, and in-memory buffers. *(On Web, browser storage is not hardware-backed; use native builds for sensitive keys.)*
9. **Audit status:** No formal third-party cryptographic audit has been performed.

### Limitations & Threat Model
- **Optional routing tags:** Routing tags (6 hex chars / 3 bytes) are optional, unauthenticated, deterministic pipeline hints for single-tap decryption—not a security boundary. Signatures do not bind the tag metadata, and messages using the same preset start with the same prefix. Check the `Signed` badge if authenticity matters, or turn tags off (paired with a custom `obfslot:` profile) for zero pipeline metadata and no repeated prefix. *(See [docs/v2-envelope-and-tag-notes.md](docs/v2-envelope-and-tag-notes.md) for future v2 design notes.)*
- **Cipher modes & `pointycastle` status:** `AES-GCM` provides authenticated encryption, while `AES-CBC` and `AES-CTR` are unauthenticated unless paired with a signature. Upstream `pointycastle` (used via `qrypt_core`) is no longer actively maintained (no known vulnerabilities affect Qrypt's current usage); a future migration to a maintained backend (such as `webcrypto` / BoringSSL) is planned.
- **AES-192 decrypt-only (starting in v5.16.0):** New encryption will be restricted to AES-128 and AES-256 because the Web Crypto API and BoringSSL omit AES-192. Existing AES-192 keys and messages remain decryptable for backward compatibility.
- **High-entropy AES keys required:** Qrypt does not run a password KDF (e.g. Argon2id/scrypt) on AES keys. Use the built-in key generator or derive keys externally before entering raw UTF-8 strings.
- **Compress-then-encrypt:** Compression runs before encryption (practical for manual messages, though avoid compressing secrets mixed with attacker-controlled input if length leakage matters).
- **Stateless messaging:** Qrypt is a stateless copy-paste utility with no automatic forward secrecy or ratcheting unless keys are rotated manually (e.g., via ML-KEM).
- **Obfuscation scope:** Word-, letter-, and rotating-sentence formats (`EN1`/`EN2`/`EN3`/`FA1`/`FA2`/`FA3`, including custom `obfslot:` profiles) are text-masking formats for transport compatibility, not covert steganography.

---

## Algorithms

### Ciphers
| Algorithm | Key Size / Spec | Type | Post-Quantum |
|---|---|---|:---:|
| **AES-GCM** | 128, 256-bit *(192-bit decrypt-only in v5.16.0+)* | Symmetric | Yes* (256-bit) |
| **AES-CBC** | 128, 256-bit *(192-bit decrypt-only in v5.16.0+)* | Symmetric | Yes* (256-bit) |
| **AES-CTR** | 128, 256-bit *(192-bit decrypt-only in v5.16.0+)* | Symmetric | Yes* (256-bit) |
| **RSA-OAEP-256** | 2048, 3072, 4096-bit | Asymmetric | No |
| **ML-KEM** | 512, 768, 1024 (FIPS 203) | Asymmetric | Yes |

*\*AES-256 retains ~128-bit effective security against Grover's algorithm.*

### Signatures
| Algorithm | Key Size / Spec | Post-Quantum | Standard |
|---|---|:---:|---|
| **RSA-PSS** | 2048, 3072, 4096-bit (SHA-256) | No | RFC 8017 |
| **ML-DSA** | 44, 65, 87 (FIPS 204) | Yes | NIST FIPS 204 |

---

## Architecture & Contributing

The pure-Dart crypto, compression, obfuscation, and tagging pipeline was moved to [`qrypt_core`](https://pub.dev/packages/qrypt_core) (re-exported via `lib/qrypt_core.dart`). This repository contains the Flutter UI, Riverpod state management, and platform secure storage integration.

Before opening a pull request, run:

```sh
flutter analyze --no-pub --no-fatal-infos lib/ test/
flutter test --no-pub
```

See [CHANGELOG.md](CHANGELOG.md) and [LICENSE](LICENSE).
