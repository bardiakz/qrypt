# Qrypt 🔐

[![Google Play](https://img.shields.io/badge/Google_Play-414141?style=for-the-badge&logo=data:image/svg%2Bxml;base64,PHN2ZyB4bWxucz0iaHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmciIHZpZXdCb3g9IjAgMCAyNCAyNCI%2BPHBhdGggZmlsbD0iIzAwRDJGRiIgZD0iTTMuNiAyTDEzLjQgMTIgMy42IDIyWiIvPjxwYXRoIGZpbGw9IiMwMEYwNzYiIGQ9Ik0zLjYgMkwxNi4xIDkuMiAxMy40IDEyWiIvPjxwYXRoIGZpbGw9IiNGRkJDMDAiIGQ9Ik0xNi4xIDkuMkwyMSAxMiAxNi4xIDE0LjggMTMuNCAxMloiLz48cGF0aCBmaWxsPSIjRkYzQTQ0IiBkPSJNMy42IDIyTDEzLjQgMTIgMTYuMSAxNC44WiIvPjwvc3ZnPg==)](https://play.google.com/store/apps/details?id=com.bardiakz.qrypt)
[![Flathub](https://img.shields.io/badge/Flathub-4A86CF?style=for-the-badge&logo=flathub&logoColor=white)](https://flathub.org/apps/io.github.bardiakz.Qrypt)
[![GitHub Release](https://img.shields.io/github/v/release/bardiakz/qrypt?style=for-the-badge&logo=github)](https://github.com/bardiakz/qrypt/releases)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg?style=for-the-badge)](LICENSE)

**⚠️ Disclaimer**: This tool is for educational and legitimate privacy use cases only. Users are responsible for compliance with local laws and regulations regarding encryption and data protection.

A flexible, **100% offline**, privacy-first Flutter application for text compression, encryption, digital signing, and obfuscation. Designed for scenarios where end-to-end encryption is missing, restricted, or unavailable, Qrypt puts full control in the user's hands to securely exchange messages across any communication channel (e.g., SMS, chat, email, forums).

---

## Download & Install 📲

- **Android**: [Google Play](https://play.google.com/store/apps/details?id=com.bardiakz.qrypt) or split APKs (`arm64-v8a`, `armeabi-v7a`, `x86_64`) on [GitHub Releases](https://github.com/bardiakz/qrypt/releases)
- **Linux**: [Flathub](https://flathub.org/apps/io.github.bardiakz.Qrypt) (`flatpak install flathub io.github.bardiakz.Qrypt`), or `.deb`, `.rpm`, and `.tar.gz` packages (`x86_64` & `aarch64`) on [GitHub Releases](https://github.com/bardiakz/qrypt/releases)
- **Windows**: Installer (`.exe`) and portable `.zip` (`x64`) on [GitHub Releases](https://github.com/bardiakz/qrypt/releases)
- **macOS**: App bundle (`.zip`) on [GitHub Releases](https://github.com/bardiakz/qrypt/releases)

All GitHub Release builds include a `qrypt-v<version>-SHA256SUMS.txt` manifest for verification.

---

## Features ✨

### 🔒 Encryption Methods
- **AES-GCM**: Advanced Encryption Standard with Galois/Counter Mode (authenticated encryption, recommended default).
- **AES-CBC**: AES with Cipher Block Chaining and cryptographically secure random IVs.
- **AES-CTR**: AES in Counter mode for streaming encryption with random IVs.
- **RSA-OAEP-256**: Asymmetric public-key encryption using PKCS#1 v2.1 OAEP padding with SHA-256 and configurable key sizes (2048, 3072, and 4096 bits), including pre-encryption payload size protection.
- **ML-KEM (Kyber)**: NIST-standardized (FIPS 203) post-quantum Key Encapsulation Mechanism supporting **ML-KEM-512**, **ML-KEM-768** (recommended default), and **ML-KEM-1024** with automatic parameter-set detection from recipient public keys. *(Compression is locked to `None` in ML-KEM mode because KEM ciphertexts are high-entropy bytes.)*
- **None**: Pass plaintext directly to the signing/obfuscation stages (displays an in-app security warning; falls back to Base64 if obfuscation is also `None`).

### ✍️ Digital Signatures (Authentication & Integrity)
Signatures are orthogonal to encryption—they follow the **Encrypt-then-Sign (EtS)** pipeline and can be composed with any encryption method or applied to standalone text:
- **ML-DSA (Dilithium)**: NIST-standardized (FIPS 204) lattice-based post-quantum digital signature algorithm supporting **ML-DSA-44**, **ML-DSA-65** (default), and **ML-DSA-87** with automatic parameter-set detection and fail-closed verification.
- **RSA-PSS (SHA-256)**: RSASSA-PSS (PKCS#1 v2.1 / RFC 8017, SHA-256 with 32-byte salt) across 2048, 3072, and 4096-bit keys with fail-closed verification.
- **None**: Unsigned message transmission.

### 🗜️ Compression Algorithms
- **Zstandard (Zstd)**: High-performance compression with excellent compression ratios.
- **Brotli**: Modern compression format with high efficiency.
- **GZip**: Industry-standard compression offering a balanced size-to-speed profile (used in the Default Preset).
- **LZ4**: Ultra-fast compression/decompression for latency-critical tasks.
- **None**: Uncompressed payload.

### 🎭 Obfuscation Techniques
- **Built-In Natural Language Substitution**: Token-based mapping using updated **v2** maps for encryption (**EN1**, **EN2** default, **FA1**, **FA2**), while preserving legacy **v1** map decoding for backward compatibility.
- **Custom Profiles**: Generate cryptographically random 17-key maps from 10 vetted character/word pools (English Words, Persian Words, Latin, Persian, Cyrillic, Greek, Hebrew, Armenian, Georgian, Hiragana), import/export JSON profiles with prefix-free collision validation, and share via QR code.
- **Base64**: Clean ASCII encoding.
- **ROT13**: Classical Caesar cipher alphabet rotation.
- **XOR**: Bitwise byte manipulation.
- **None**: Output raw ciphertext without masking (falls back to Base64 if encryption is also `None`).

### 🏷️ Smart Tagging, QR Sharing & Desktop Shortcuts
- **Deterministic Routing Tags**: 6-character HMAC routing tags covering 1,260 collision-free built-in algorithm combinations for exact pipeline identification.
- **Single-Tap Auto-Decryption**: Automatically parses algorithm combinations, selects keys, validates signatures, and displays a decrypt pipeline & verification summary.
- **Air-Gapped QR Sharing**: 1-tap QR code sharing for asymmetric/post-quantum public keys, encrypted ciphertexts, and custom obfuscation maps—with an enlargement toggle, full-screen pinch-to-zoom viewer, and ECC fallback (private keys and symmetric AES secrets are never exposed via QR).
- **Desktop Keyboard Shortcuts**: `Ctrl+Enter` (Encrypt/Decrypt), `Ctrl+M` (Switch Mode), `Ctrl+Shift+C` (Copy Output), and `Ctrl+L` (Clear Input).
- **Backward Compatibility**: Decrypts legacy combined `rsaSign` formats and legacy v1 obfuscation tags.

---

## Processing Pipeline 🏗️

Qrypt processes messages through a deterministic, layered pipeline (**Default Preset**: `AES-GCM • GZip • EN2 • Tag`):

```
┌──────────────┐     ┌─────────────┐     ┌────────────┐     ┌───────────────────┐     ┌─────────────┐     ┌──────────────┐
│  Input Text  │ ──> │ Compression │ ──> │ Encryption │ ──> │  Digital Signing  │ ──> │ Obfuscation │ ──> │ Final Output │
└──────────────┘     └─────────────┘     └────────────┘     └───────────────────┘     └─────────────┘     └──────────────┘
                        • None*             • AES-GCM          • None                    • Custom Maps       (Prepended with
                        • Zstd              • AES-CBC          • RSA-PSS (SHA-256)       • EN1 / EN2 (v2)    optional 6-char
                        • Brotli            • AES-CTR          • ML-DSA (44/65/87)       • FA1 / FA2 (v2)    routing tag)
                        • GZip              • RSA-OAEP-256                               • Base64 / ROT13
                        • LZ4               • ML-KEM (512/768/1024)                      • XOR / None
                                            • None
```

*\*Compression is locked to `None` when using ML-KEM.*

---

## Key Exchange Flow (ML-KEM) 🤝

Qrypt implements the NIST FIPS 203 post-quantum Key Encapsulation Mechanism (**ML-KEM-512**, **ML-KEM-768**, and **ML-KEM-1024**) to establish shared symmetric keys between parties without relying on classical Diffie-Hellman or RSA key exchange:

```
Alice (Sender)                                              Bob (Receiver)
──────────────                                              ──────────────
                                                   1. Generate ML-KEM Key Pair
                                                      ┌───────────────────────────┐
                                                      │ Public Key  / Private Key │
                                                      └─────────────┬─────────────┘
                                                                    │
                                Bob's Public Key                    │
                       ◄────────────────────────────────────────────┘
2. Encapsulate Secret
   ┌────────────────────────────────────────────────┐
   │ Encapsulate(Bob's Public Key)                  │
   │   ├── Shared Secret  (32 bytes / 256-bit AES)  │
   │   └── KEM Ciphertext (e.g. 1088B for ML-KEM-768)
   └────────────────────┬───────────────────────────┘
                        │
                        │   KEM Ciphertext (Tagged / Signed)
                        └───────────────────────────────────────────►
                                                            3. Decapsulate Secret
                                                               ┌───────────────────────────┐
                                                               │ Decapsulate(Ciphertext,   │
                                                               │             Private Key)  │
                                                               │   └── Shared Secret       │
                                                               └─────────────┬─────────────┘
                                                                             │
                            Both Parties Now Share:                          ▼
                   ┌──────────────────────────────────────┐        ┌──────────────────┐
                   │    Shared Secret (32-byte AES Key)   │ <====> │  Shared Secret   │
                   └──────────────────────────────────────┘        └──────────────────┘
```

* **One-Tap AES Key Conversion**: Senders and receivers can immediately save the derived 32-byte shared secret as a persistent 256-bit AES key.
* **Hybrid Authenticated Exchange**: The KEM package can be digitally signed with **ML-DSA** or **RSA-PSS** to verify sender identity and mitigate man-in-the-middle risks.

---

## Key Management 🔑

All keys are managed strictly on-device using platform-native secure storage (`FlutterSecureStorage` — Android Keystore, Apple Keychain with `unlocked_this_device`, Linux Secret Service via `libsecret`, Windows DPAPI):

* **AES Keys**: Generates, stores, and validates 128, 192, and 256-bit AES keys (supporting raw 16/24/32-byte UTF-8 text, 24-char Base64 for 128-bit, 48-char Hex for 192-bit, and 44-char Base64 or 64-char Hex for 256-bit).
* **RSA Key Pairs**: Generates 2048, 3072 (recommended default), or 4096-bit RSA keys. Supports PEM/PKCS#8 import/export and separate key pairs for encryption vs. digital signatures.
* **ML-KEM Keys**: Generates and encapsulates post-quantum ML-KEM-512, 768, and 1024 key pairs with immediate conversion of derived shared secrets to saved AES keys.
* **ML-DSA Keys**: Generates and manages post-quantum ML-DSA-44, 65, and 87 signature key pairs.
* **Custom Obfuscation Maps**: In-app generation, JSON import/export, prefix-free validation, and QR code sharing.

---

## Security & Privacy Details 🛡️

1. **100% Offline & Zero Telemetry**: Performs all operations locally on-device with zero network requests, analytics, or tracking (declared `offline-only` in AppStream metadata and built without `INTERNET` permission on Android releases). See [PRIVACY_POLICY.md](PRIVACY_POLICY.md).
2. **Zero Secret Hardcoding**: No static default encryption keys or `.env` files are bundled. All key material is generated or imported by the user.
3. **Fail-Closed Verification**: Digital signatures strictly fail closed—missing keys, mismatched lengths, corrupt signatures, or tampering immediately halts decompression and decryption.
4. **In-Memory Wiping & Undo Clearing**: Deterministically zeroes mutable byte buffers (`compressedText`, `deCompressedText`, `kemSharedSecret`, `ciphertext`) and swaps undo stacks on clear, reset, and page disposal so cleared secrets cannot be recovered via Undo.
5. **Sensitive Clipboard Protection**: Marks copied secret keys and decrypted plaintext as sensitive on Android 13+ (`EXTRA_IS_SENSITIVE`) and auto-clears the clipboard after 60 seconds if unchanged (verified via salted SHA-256 digest / native clip timestamp without retaining plaintext). Ciphertexts, public keys, and obfuscation maps are unaffected.
6. **Screen Security**: Enables Android `FLAG_SECURE` by default (configurable in Settings) to block screenshots, screen recordings, and recents-screen previews.
7. **Payload Bounds & Decompression Bomb Protection**: RSA-OAEP enforces maximum plaintext limits before encryption, and streaming decompression enforces a 25 MB ceiling and expansion guards across all compression codecs.
8. **Two-Step Data Erasure**: **Settings → Clear All Saved Data** permanently wipes all stored keys, custom maps, settings, pending clipboard timers, and in-memory secret buffers. *(Note: On Web, browser storage is not hardware-backed Keystore/Keychain storage; an in-app advisory banner recommends native builds for sensitive keys.)*

---

## Algorithms Summary 📊

### Ciphers
| Algorithm | Key Size / Spec | Type | Quantum-Resistant | Primary Use Case |
|---|---|---|:---:|---|
| **AES-GCM** | 128, 192, 256-bit | Symmetric | Yes* (256-bit) | Default bulk authenticated encryption |
| **AES-CBC** | 128, 192, 256-bit | Symmetric | Yes* (256-bit) | Standard block cipher |
| **AES-CTR** | 128, 192, 256-bit | Symmetric | Yes* (256-bit) | Stream cipher |
| **RSA-OAEP-256** | 2048, 3072, 4096-bit | Asymmetric | No | Asymmetric key transport / small payloads |
| **ML-KEM** | 512, 768, 1024 (FIPS 203 / Kyber) | Asymmetric | Yes | Post-quantum key encapsulation |

*\*AES-256 is quantum-safe: even with Grover's quadratic speedup (~2¹²⁸ operations), brute-force remains practically impossible.*

### Signatures
| Algorithm | Key Size / Spec | Quantum-Resistant | Standard |
|---|---|:---:|---|
| **RSA-PSS** | 2048, 3072, 4096-bit (SHA-256) | No | PKCS#1 v2.1 / RFC 8017 |
| **ML-DSA** | 44, 65, 87 (FIPS 204 / Dilithium) | Yes | NIST Post-Quantum Standard |

---

## Architecture & Contributing 📄

Qrypt's stateless, pure-Dart cryptographic, compression, obfuscation, and tagging pipeline is extracted into the standalone [`qrypt_core`](https://pub.dev/packages/qrypt_core) package (re-exported via `lib/qrypt_core.dart`), while the Flutter UI, Riverpod state management, and platform-native secure storage live in this repository.

Contributions, bug reports, and pull requests are welcome! Please follow the repository guidelines in [AGENTS.md](AGENTS.md) and verify changes before opening a PR:

```sh
flutter analyze --no-pub --no-fatal-infos lib/ test/
flutter test --no-pub
```

See [CHANGELOG.md](CHANGELOG.md) for release history and [LICENSE](LICENSE) for license terms.
