# Future v2 Envelope & Routing Tag Notes

> **Status:** Deferred design note — **not implemented**. Any change here is a breaking wire-format bump and must retain legacy v1 auto-decrypt compatibility.

Two related issues apply to Qrypt's current v1 routing tag (`TagManager.tagHashFor` in `qrypt_core`):

1. **Metadata integrity (`H2`):** Digital signatures cover only the message payload, not the routing tag or pipeline metadata (`encryption`, `compression`, `sign`, `obfuscation`). Swapping the tag on a signed message can pass signature verification before causing decoding errors or delivering raw compressed bytes.
2. **Repeated-prefix linkability:** Each tag is a deterministic 3-byte (6-hex-char) prefix derived with a hardcoded namespace key (`_tagHashSecret` in `qrypt_core`'s `crypto.dart`). Messages sent with the same preset always begin with identical words/tokens on a monitored channel.

*(Note: legacy `EncryptionMethod.rsaSign` is already hidden from UI pickers and kept for backward-compatible decryption; it should stay strictly decode-only in any future v2 envelope.)*

---

## Current Recommendation (No Format Change)

For monitored channels today, prefer **turning routing tags off (`useTag: false`) + using a custom `obfslot:` profile**. Trying to disguise a public tag header adds significant complexity while built-in wordlists and message sizes remain observable.

---

## Why Length-Based Salting Was Rejected

Salting the tag with message length / character count does not solve the problem reliably:

- **Fragile for auto-decrypt:** Minor transport edits (trailing spaces, newlines) break length matching.
- **Low entropy:** Message length is already visible to an observer, and equal-length messages still produce identical starting prefixes.

---

## Future v2 Header Options

All **1,680** built-in method combinations fit in **11 bits** (2 bytes). A future v2 envelope could replace the fixed 3-byte prefix with:

- **Metadata binding (solves `H2`):** Feed the canonical v2 header / pipeline metadata (and optional recipient fingerprint) into both **`AES-GCM` AAD** and the **signature input**. Low downside beyond the format bump itself.
- **Masked header options (for repeated prefixes):**
  1. **Unkeyed random salt (lightweight middle ground):** `masked = methodBits XOR first2Bytes(HMAC(appKey, salt))` with a per-message random salt. Defeats static prefix/keyword filters with zero key management, though anyone running Qrypt's source code can unmask it. Best scoped to byte/slot codecs only (`en2v3`, `fa2v3`, `en3`, `fa3`, `obfslot:`).
  2. **Keyed masked header (shared AES or channel secret):** Indistinguishable even against source-code analysis, but breaks pre-key mode detection UX and adds key-management complexity (especially for `RSA`/`ML-KEM`, where no symmetric key is shared beforehand).

### Trade-offs & Drawbacks to Keep in Mind

- **Double format maintenance:** Must keep the legacy v1 `TagManager` matcher alongside v2.
- **Pre-key UX loss (keyed option):** Live decrypt preview (`DecryptTagPreviewSection`) can no longer tell the user which encryption mode was used until the key is available.
- **Overhead vs. false positives:** Explicit salt + check bytes add extra words on short messages. Without check bytes, 1,680 valid combos out of 65,536 (16 bits) yields a **~2.5% false-positive rate per probe**.
- **Ciphertext-tail salt pitfall:** Deriving the salt from the ciphertext body/IV avoids extra bytes, but requires decoding the whole body first and breaks clean recognition of truncated messages.
- **Mixed-codec probing & legacy text codecs:** Auto-detect shifts from O(1) prefix lookup to probing codec families (and `codec × savedKey` when keyed), which is messier on legacy character/word substitution maps (`en1`/`en2`/`fa1`/`fa2`).
- **Remaining side signals:** Even with a masked header, built-in `EN2`/`FA3` wordlists, sentence templates, and message lengths still fingerprint Qrypt unless paired with a custom profile.
