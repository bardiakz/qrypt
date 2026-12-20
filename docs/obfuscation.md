# Obfuscation Formats & Design Decisions

Reference for Qrypt's obfuscation wire formats, pool revisions, and locked design tradeoffs (across `obfuscate ^1.3.0`, `qrypt_core ^0.4.0`, and `qrypt`).

> **Security scope:** Every obfuscation method in Qrypt (including rotating sentences and custom `obfslot:` seeds) provides **format masking only** — no confidentiality, integrity, or covert steganography. Always pair it with real encryption (`AES-GCM`, `ML-KEM`, or `RSA-OAEP-256`) and/or signatures (`ML-DSA`, `RSA-PSS`).

---

## Built-In Modes & Approximate Output Density

| Method | Enum | Style | Efficiency | Status |
|---|---|---|---|---|
| `None` / `Base64` | `none`, `b64` | Standard Base64 | ~1.33 chars/byte | Active (shortest raw length) |
| `EN1` / `FA1` (v2) | `en1v2`, `fa1v2` | Single letters (17-char map) | 2 letters/byte, no spaces | Active (shortest natural script) |
| `EN2 Compact` / `FA2 Compact` | `en2v3`, `fa2v3` | 1-slot positional words (`{0}`) | 1 word/byte | Active (shortest word output; recommended) |
| `EN3 Sentences` / `FA3 Sentences` | `en3`, `fa3` | 4-slot rotating templates (5 templates) | ~1–1.75 words/byte | Active |
| `EN2` / `FA2` (v2) | `en2v2`, `fa2v2` | 17-word hex-nibble map | 2 words/byte | Active (`defaultMethod` for ≤ 5.11 compat) |
| `ROT13` / `XOR` | `rot13`, `xor` | Basic transforms (`XOR` key `42`) | ~1–1.33 chars/byte | Active (under Basic & Legacy) |
| `EN1` / `EN2` / `FA1` / `FA2` (v1) | `en1`, `en2`, `fa1`, `fa2` | Legacy space-delimited maps | Variable | Decrypt-only |

- Never rename, reorder, or remove `ObfuscationMethod` enum entries: `.name` feeds the tag HMAC.
- Built-in routing tag table currently covers **1,680** pipeline combinations.

---

## Positional Slot Pools & Wire Format (`r1` Frozen)

Registered in `qrypt_core`'s `SlotPoolRegistry` (source wordlists in `qrypt_core/tool/wordlists/*.json`, locked by `slot_pools.lock.json`):

| Pool ID | Mode | Slots | Templates | `r1` Pool Counts |
|---|---|---|---|---|
| `en-w1` | `en2v3` | 1 (`Word`) | 1 (`{0}`) | `[288]` |
| `fa-w1` | `fa2v3` | 1 (`Word`) | 1 (`{0}`) | `[280]` |
| `en-s1` | `en3` | 4 (`Adjective`, `Person / Role`, `Past Verb`, `Object`) | 5 rotating | `[286, 277, 271, 277]` |
| `fa-s1` | `fa3` | 4 (`Person / Name`, `Food / Spice`, `Home / Tool`, `Clothing / Craft / Music`) | 5 rotating | `[280, 271, 277, 265]` |

- **Append-only growth:** Future revisions (`r2+`) must only append words to existing slots (or alias retired words) so existing `obfslot:v1:...r1:` seeds remain permanently decodable.
- **Deterministic PRNG:** `obfuscate` uses RFC 8439 ChaCha20 (`ChaCha20Prng.forSlot`) with 32-bit masked arithmetic and rejection sampling (not `dart:math.Random`) for VM/JS/Wasm parity.
- **Binary framing (`BinaryPayloadEnvelope`):**
  - `0x01`: Single lowercase even-length hex payload (raw bytes).
  - `0x02`: Colon-separated hex segments (e.g., AES `ct:iv`) with canonical unsigned 32-bit LEB128 lengths.
  - `0x03`: UTF-8 fallback (empty or non-hex strings).
- **Tag alignment:** `BinaryObfuscationDriver` pads the 3-byte routing tag to a multiple of `slotCount` (`3` bytes for 1-slot, `4` bytes for 4-slot) and encodes `[paddedTag + envelope]` in a single pass so rotating templates do not repeat Clause 0.

---

## Custom Profile Storage & Forward Safety

Stored in `FlutterSecureStorage` under `'custom_v2_obfuscation_profiles'`:

- **`V2MapPayload`:** Legacy/classic 17-entry substitution map (`v: 1` share JSON).
- **`SlotSeedPayload`:** `obfslot:v1:...` seed with optional custom rotating templates (bare `obfslot:` copy/import when using default templates, or `v: 2` share JSON).
- **`UnsupportedCustomPayload`:** Unrecognized future profile `kind` or unsupported `obfslot:` version/revision. Kept verbatim in storage and re-persisted untouched; disabled in dropdowns, pickers, and exports so older app versions never wipe future data.
- **Reactivity:** `CustomMapStorageService.changes` (`ValueNotifier<int>`) increments on `loadAll`, `saveProfile`, and `deleteMap`; `CustomMapDropdownButtonForm` listens via `ValueListenableBuilder<int>`.

---

## Key Design Decisions

1. **Why `ObfuscationService.defaultMethod` is still `en2v2` (not `en2v3` yet):**
   - `en2v3` landed in `qrypt` `5.12.0`. Flipping the Default Preset immediately would prevent un-updated `≤ 5.11.x` recipients from decoding default messages. Revisit flipping `defaultMethod` to `en2v3` (keeping `en2v2` as fallback) once `5.12.0+` is widely adopted.
   - Separately, manual mode's `selectedEncryptionProvider` defaults to `EncryptionMethod.aesGcm` (changed from `none` after `v5.13.0`).
2. **Why `XOR` stays fixed at key `42`:**
   - `TagManager` precomputes XOR-encoded routing tags using key `42` for auto-detect. A single-byte XOR key adds no meaningful confidentiality (256 possibilities) and would break zero-config auto-detect and backward compatibility with existing XOR messages. Users who want custom output should use `Custom Profile`.
3. **Why there is no 1-byte-per-letter `en1v3` codec:**
   - English has 26 lowercase letters and Persian has 32 — 256 byte values cannot map 1-to-1 to single letters in either script without resorting to fragile Unicode glyphs. `en1v2`/`fa1v2` already encode at 2 letters/byte with no spaces (shorter in character count than word modes), and base-26/base-32 would only save ~15–20%.
4. **Why `Base64`, `ROT13`, and `XOR` live in **Basic & Legacy** in the picker:**
   - Keeps the primary **English / Persian / Other** tabs uncluttered while keeping all active methods one tap away.
