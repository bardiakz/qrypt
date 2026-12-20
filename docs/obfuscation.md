# Obfuscation Formats & Design Decisions

Reference for Qrypt's obfuscation wire formats, pool revisions, and locked design tradeoffs (across `obfuscate ^1.3.0`, `qrypt_core ^0.4.0`, and `qrypt`).

> **Security scope:** Every obfuscation method in Qrypt (including rotating sentences and custom `obfslot:` seeds) provides **format masking only** — no confidentiality, integrity, or covert steganography. Always pair it with real encryption (`AES-GCM`, `ML-KEM`, or `RSA-OAEP-256`) and/or signatures (`ML-DSA`, `RSA-PSS`).

---

## Built-In Modes & Approximate Output Density

| Method | Enum | Style | Efficiency | Status |
|---|---|---|---|---|
| `None` | `none` | Pass-through (upstream output as-is) | 1x upstream (~1.33 chars/byte for Base64 crypto) | Active (shortest raw length) |
| `EN1` / `FA1` (v2) | `en1v2`, `fa1v2` | Single letters (17-char hex map) | 2 letters/byte, no spaces | Active (shortest natural script) |
| `EN2 Compact` / `FA2 Compact` | `en2v3`, `fa2v3` | 1-slot positional words (`{0}`) | 1 word/byte | Active (shortest word output; recommended) |
| `EN3 Sentences` / `FA3 Sentences` | `en3`, `fa3` | 4-slot rotating templates (5 templates) | 1.5–1.75 words/byte (avg 1.65 EN / 1.70 FA) | Active |
| `EN2` / `FA2` (v2) | `en2v2`, `fa2v2` | 17-word hex-nibble map | 2 words/byte | Active (`defaultMethod` for ≤ 5.11 compat) |
| `Base64` / `ROT13` / `XOR` | `b64`, `rot13`, `xor` | Basic transforms (`XOR` fixed key `42`) | ~1–1.33x upstream text | Active (under Basic & Legacy) |
| `EN1` / `EN2` / `FA1` / `FA2` (v1) | `en1`, `en2`, `fa1`, `fa2` | Legacy hex-nibble char/word maps | Variable | Decrypt-only |

- **Enum immutability:** Never rename, reorder, or remove `ObfuscationMethod` entries — `.name` feeds the tag HMAC.
- **Tag budget:** Built-in routing tags currently cover **1,680** combinations (`5 compressions × 7 encryptions × 3 signs × 16 built-in methods`). Each new built-in method adds **+105** global tags; custom profiles add **+0**.

---

## Positional Slot Pools & Wire Format (`r1` Frozen)

Registered in `qrypt_core`'s `SlotPoolRegistry` (source wordlists in `qrypt_core/tool/wordlists/*.json`, locked by `slot_pools.lock.json`):

| Pool ID | Mode | Slots | Templates | `r1` Pool Counts |
|---|---|---|---|---|
| `en-w1` | `en2v3` | 1 (`Word`) | 1 (`{0}`) | `[288]` |
| `fa-w1` | `fa2v3` | 1 (`Word`) | 1 (`{0}`) | `[280]` |
| `en-s1` | `en3` | 4 (`Adjective`, `Person / Role`, `Past Verb`, `Object`) | 5 rotating | `[286, 277, 271, 277]` |
| `fa-s1` | `fa3` | 4 (`Person / Name`, `Food / Spice`, `Home / Tool`, `Clothing / Craft / Music`) | 5 rotating | `[280, 271, 277, 265]` |

- **Append-only pools (`r1` → `r2+`):** Future revisions must only append words to the end of existing slots so `obfslot:v1:...r1:` seeds and frozen built-in presets stay permanently decodable. Treat `poolAliases` as an emergency-only word fix — un-updated older apps will not recognize replaced words until updated.
- **Frozen templates:** Never edit a shipped sentence template in-place. Add a new `poolId` (e.g., `en-s2`, `fa-s2`) referencing the same underlying word arrays in memory.
- **Pool curation invariants:** English pools use ASCII `a-z` only; Persian pools and glue words use only the 32 NFC/NFD-stable letters in `kV2CharPools['persian']` (no `آ`, hamza, ZWNJ, or diacritics). Slots within a pool must be strictly disjoint, and flat pools (`en-w1`, `fa-w1`) must exclude sentence glue words and built-in v2 words.
- **Deterministic PRNG:** `obfuscate` uses RFC 8439 ChaCha20 (`ChaCha20Prng.forSlot`) with 32-bit masked arithmetic and rejection sampling (not `dart:math.Random`) for VM/JS/Wasm parity.
- **Binary framing (`BinaryPayloadEnvelope`):**
  - `0x01`: Single lowercase even-length hex payload (raw bytes).
  - `0x02`: Colon-separated hex segments (e.g., AES `ct:iv`) with canonical unsigned 32-bit LEB128 lengths (arithmetic decoding for `dart2js` safety).
  - `0x03`: UTF-8 fallback (empty or non-hex strings).
  - `0x04+`: Reserved for future native binary crypto/PQC/signature framing without adding routing tags.
- **Tag alignment & decode boundary:** `BinaryObfuscationDriver` pads the 3-byte routing tag with `0x01` bytes to a multiple of `slotCount` (`3` bytes for 1-slot, `4` bytes for 4-slot) and encodes `[paddedTag + envelope]` in a single pass so rotating templates do not repeat Clause 0. **Never `substring` a slot tag before decoding** — always decode from Clause 0 on the full string and verify/strip `tagByteLength` bytes. In `TagManager`, `matchedTag` / `hasKnownTagPrefix` remain text-only for legacy safety; unified text + slot callers use `matchBuiltInTag` / `matchCustomTag` / `hasAnyKnownTagPrefix`.
- **Codec extensibility:** `ObfuscationDriver` (`TextObfuscationDriver` / `BinaryObfuscationDriver`) isolates obfuscation from encryption, compression, and signing so future higher-compaction codecs (asymmetric bit-packing, CFG/Markov) plug in without changing upstream stages.

---

## Custom Profile Storage & Forward Safety

Stored in `FlutterSecureStorage` under `'custom_v2_obfuscation_profiles'`:

- **`V2MapPayload`:** Classic 17-entry substitution map (`v: 1` share JSON; legacy stored entries without `'kind'` load here automatically).
- **`SlotSeedPayload`:** `obfslot:v1:...` seed with optional user custom rotating templates (placeholders must stay in ascending `{0}..{N}` order). Default-template profiles can be shared as bare `obfslot:` strings or `v: 2` JSON/QR; profiles with custom templates require `v: 2` JSON/QR.
- **`UnsupportedCustomPayload`:** Unrecognized future profile `kind` or unsupported `obfslot:` version/revision. Kept verbatim in storage and re-persisted untouched; disabled in dropdowns, pickers, and exports so older app versions never wipe future data.
- **Reactivity:** `CustomMapStorageService.changes` (`ValueNotifier<int>`) increments on mutations (`loadAll`, `saveProfile`, `deleteMap`, and future `updateProfile`); `CustomMapDropdownButtonForm` listens via `ValueListenableBuilder<int>`.

---

## Key Design Decisions

1. **Why rotating templates landed in `obfuscate 1.3.0` before shipping `en3` / `fa3`:**
   - Single-template sentence output becomes noticeably repetitive on long ciphertexts, and shipping a temporary single-template preset first would have forced adding new built-in enums later (+210 global routing tags).
2. **Why `ObfuscationService.defaultMethod` is still `en2v2` (not `en2v3` yet):**
   - `en2v3` landed in `qrypt` `5.12.0`. Flipping the Default Preset immediately would prevent un-updated `≤ 5.11.x` recipients from decoding default messages. Revisit flipping `defaultMethod` to `en2v3` (keeping `en2v2` as fallback) once `5.12.0+` is widely adopted.
   - Separately, manual mode's `selectedEncryptionProvider` defaults to `EncryptionMethod.aesGcm` (changed from `none` after `v5.13.0`).
3. **Why `XOR` stays fixed at key `42`:**
   - `TagManager` precomputes XOR-encoded routing tags using key `42` for auto-detect. A single-byte XOR key adds no meaningful confidentiality (256 possibilities) and changing it would break zero-config auto-detect and backward compatibility. Users who want custom output should use a `Custom Profile`.
4. **Why there is no 1-byte-per-letter `en1v3` codec:**
   - English has 26 lowercase letters and Persian has 32 — 256 byte values cannot map 1-to-1 to single letters in either script without fragile Unicode glyphs. `en1v2`/`fa1v2` already encode at 2 letters/byte with no spaces, and base-26/base-32 would only save ~15–20%.
5. **Why `Base64`, `ROT13`, and `XOR` live in Basic & Legacy in the picker:**
   - Keeps the primary **English / Persian / Other** tabs uncluttered while keeping all active methods one tap away.
