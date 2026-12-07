// SPDX-License-Identifier: GPL-3.0-or-later

//! Keys and encryption for sync (SYN-07), with `dryoc`.
//!
//! - Device key: Ed25519 from a 32-byte seed. Signs envelopes and
//!   authenticates. Box key: X25519 from its own seed, receives keyboxes.
//! - Identity key: Ed25519 of the person; signs the device list.
//! - Library key (per epoch): 32 random bytes. Subkeys come from
//!   `crypto_kdf_derive_from_key` with context `inkstlk1`: 1 `doc`,
//!   2 `blob`, 3 `bid`, 4 `tag`, 5 `aw`, 6 `name`. The tag key is taken from
//!   epoch 1 and never changes, so document tags stay stable.
//! - Payload of an update: `docId` and the Yrs update (v2), zstd-compressed
//!   above 1 KiB, padded to a multiple of 256 bytes, encrypted with
//!   XChaCha20-Poly1305 and the envelope's associated data.

use dryoc::classic::crypto_aead_xchacha20poly1305_ietf as aead;
use dryoc::classic::crypto_box::{crypto_box_seal, crypto_box_seal_open, crypto_box_seed_keypair};
use dryoc::classic::crypto_generichash::crypto_generichash;
use dryoc::classic::crypto_kdf::crypto_kdf_derive_from_key;
use dryoc::classic::crypto_sign::{
    crypto_sign_detached, crypto_sign_seed_keypair, crypto_sign_verify_detached,
};
use dryoc::constants::{CRYPTO_AEAD_XCHACHA20POLY1305_IETF_ABYTES, CRYPTO_BOX_SEALBYTES};

use crate::error::{Error, Result};

/// Subkey ids under context `inkstlk1`.
pub(crate) mod subkey {
    pub const DOC: u64 = 1;
    pub const BLOB: u64 = 2;
    pub const BID: u64 = 3;
    pub const TAG: u64 = 4;
    /// Presence and other ephemeral messages.
    pub const AW: u64 = 5;
    /// Reserved for the encrypted library name in a profile (not used yet).
    #[allow(dead_code)]
    pub const NAME: u64 = 6;
}

const LIBRARY_CONTEXT: &[u8; 8] = b"inkstlk1";
const PERSON_META_CONTEXT: &[u8; 8] = b"inkstpm1";
const PAIR_CONTEXT: &[u8; 8] = b"inkpair1";
const NONCE: usize = 24;
const PAD: usize = 256;
const COMPRESS_ABOVE: usize = 1024;

pub(crate) fn crypto_err(what: &str) -> Error {
    Error::Sync(format!("{what} failed"))
}

/// Random bytes from the operating system.
pub(crate) fn random<const N: usize>() -> [u8; N] {
    let mut out = [0u8; N];
    dryoc::rng::copy_randombytes(&mut out);
    out
}

/// An Ed25519 key pair made from a seed.
#[derive(Clone)]
pub(crate) struct SignKey {
    pub public: [u8; 32],
    secret: [u8; 64],
}

impl SignKey {
    pub fn from_seed(seed: &[u8; 32]) -> Self {
        let (public, secret) = crypto_sign_seed_keypair(seed);
        SignKey { public, secret }
    }

    pub fn sign(&self, message: &[u8]) -> Vec<u8> {
        let mut sig = [0u8; 64];
        let _ = crypto_sign_detached(&mut sig, message, &self.secret);
        sig.to_vec()
    }
}

pub(crate) fn verify(public: &[u8], message: &[u8], signature: &[u8]) -> bool {
    let (Ok(pk), Ok(sig)) = (
        <[u8; 32]>::try_from(public),
        <[u8; 64]>::try_from(signature),
    ) else {
        return false;
    };
    crypto_sign_verify_detached(&sig, message, &pk).is_ok()
}

/// An X25519 key pair made from a seed, for sealed boxes.
#[derive(Clone)]
pub(crate) struct BoxKey {
    pub public: [u8; 32],
    secret: [u8; 32],
}

impl BoxKey {
    pub fn from_seed(seed: &[u8; 32]) -> Self {
        let (public, secret) = crypto_box_seed_keypair(seed);
        BoxKey { public, secret }
    }

    pub fn open(&self, sealed: &[u8]) -> Result<Vec<u8>> {
        if sealed.len() < CRYPTO_BOX_SEALBYTES {
            return Err(crypto_err("opening a keybox"));
        }
        let mut out = vec![0u8; sealed.len() - CRYPTO_BOX_SEALBYTES];
        crypto_box_seal_open(&mut out, sealed, &self.public, &self.secret)
            .map_err(|_| crypto_err("opening a keybox"))?;
        Ok(out)
    }
}

/// Seals `message` for the holder of the X25519 key `public`.
pub(crate) fn seal(message: &[u8], public: &[u8]) -> Result<Vec<u8>> {
    let pk = <[u8; 32]>::try_from(public).map_err(|_| crypto_err("sealing a keybox"))?;
    let mut out = vec![0u8; message.len() + CRYPTO_BOX_SEALBYTES];
    crypto_box_seal(&mut out, message, &pk).map_err(|_| crypto_err("sealing a keybox"))?;
    Ok(out)
}

fn kdf(key: &[u8; 32], context: &[u8; 8], id: u64) -> [u8; 32] {
    let mut out = [0u8; 32];
    let _ = crypto_kdf_derive_from_key(&mut out, id, context, key);
    out
}

/// A subkey of a library key.
pub(crate) fn library_subkey(key: &[u8; 32], id: u64) -> [u8; 32] {
    kdf(key, LIBRARY_CONTEXT, id)
}

/// The key that encrypts device names in the device list, known to every
/// device of the person.
pub(crate) fn person_meta_key(identity_seed: &[u8; 32]) -> [u8; 32] {
    kdf(identity_seed, PERSON_META_CONTEXT, 1)
}

/// The pairing channel key (docs/sync-protocol.md 7.3).
pub(crate) fn pair_channel_key(secret: &[u8; 32]) -> [u8; 32] {
    kdf(secret, PAIR_CONTEXT, 1)
}

/// The blinded document id: the first 16 bytes of keyed BLAKE2b.
pub(crate) fn doc_tag(tag_key: &[u8; 32], doc_id: &str) -> [u8; 16] {
    let mut full = [0u8; 32];
    let _ = crypto_generichash(&mut full, doc_id.as_bytes(), Some(tag_key));
    let mut out = [0u8; 16];
    out.copy_from_slice(&full[..16]);
    out
}

/// `nonce ‖ XChaCha20-Poly1305(message)`.
pub(crate) fn encrypt(key: &[u8; 32], message: &[u8], ad: &[u8]) -> Result<Vec<u8>> {
    let nonce: [u8; NONCE] = random();
    let mut out = vec![0u8; NONCE + message.len() + CRYPTO_AEAD_XCHACHA20POLY1305_IETF_ABYTES];
    out[..NONCE].copy_from_slice(&nonce);
    aead::crypto_aead_xchacha20poly1305_ietf_encrypt(
        &mut out[NONCE..],
        message,
        Some(ad),
        &nonce,
        key,
    )
    .map_err(|_| crypto_err("encryption"))?;
    Ok(out)
}

/// Like [`encrypt`] with a given nonce. Only for content-addressed data
/// (blobs), where the nonce is derived from the content's keyed hash: the
/// same nonce then only ever goes with the same message.
pub(crate) fn encrypt_with_nonce(
    key: &[u8; 32],
    nonce: &[u8; NONCE],
    message: &[u8],
    ad: &[u8],
) -> Result<Vec<u8>> {
    let mut out = vec![0u8; NONCE + message.len() + CRYPTO_AEAD_XCHACHA20POLY1305_IETF_ABYTES];
    out[..NONCE].copy_from_slice(nonce);
    aead::crypto_aead_xchacha20poly1305_ietf_encrypt(
        &mut out[NONCE..],
        message,
        Some(ad),
        nonce,
        key,
    )
    .map_err(|_| crypto_err("encryption"))?;
    Ok(out)
}

/// Opens what [`encrypt`] made.
pub(crate) fn decrypt(key: &[u8; 32], sealed: &[u8], ad: &[u8]) -> Result<Vec<u8>> {
    if sealed.len() < NONCE + CRYPTO_AEAD_XCHACHA20POLY1305_IETF_ABYTES {
        return Err(crypto_err("decryption"));
    }
    let nonce: [u8; NONCE] = sealed[..NONCE]
        .try_into()
        .map_err(|_| crypto_err("decryption"))?;
    let mut out = vec![0u8; sealed.len() - NONCE - CRYPTO_AEAD_XCHACHA20POLY1305_IETF_ABYTES];
    aead::crypto_aead_xchacha20poly1305_ietf_decrypt(
        &mut out,
        &sealed[NONCE..],
        Some(ad),
        &nonce,
        key,
    )
    .map_err(|_| crypto_err("decryption"))?;
    Ok(out)
}

/// Encrypts with a separate nonce, as an envelope carries it.
pub(crate) fn encrypt_detached_nonce(
    key: &[u8; 32],
    message: &[u8],
    ad: &[u8],
) -> Result<(Vec<u8>, Vec<u8>)> {
    let sealed = encrypt(key, message, ad)?;
    Ok((sealed[..NONCE].to_vec(), sealed[NONCE..].to_vec()))
}

pub(crate) fn decrypt_detached_nonce(
    key: &[u8; 32],
    nonce: &[u8],
    ciphertext: &[u8],
    ad: &[u8],
) -> Result<Vec<u8>> {
    if nonce.len() != NONCE {
        return Err(crypto_err("decryption"));
    }
    let mut sealed = Vec::with_capacity(NONCE + ciphertext.len());
    sealed.extend_from_slice(nonce);
    sealed.extend_from_slice(ciphertext);
    decrypt(key, &sealed, ad)
}

/// Plaintext of an update message: `version 1 ‖ flags (1 = zstd) ‖
/// u16 docId length ‖ docId ‖ body`, padded: the whole is prefixed with its
/// length (u32) and filled with zeros up to a multiple of 256 bytes.
pub(crate) fn pack_payload(doc_id: &str, update: &[u8]) -> Vec<u8> {
    let (flags, body) = if update.len() > COMPRESS_ABOVE {
        match zstd::bulk::compress(update, 3) {
            Ok(c) if c.len() < update.len() => (1u8, c),
            _ => (0u8, update.to_vec()),
        }
    } else {
        (0u8, update.to_vec())
    };
    let id = doc_id.as_bytes();
    let mut inner = Vec::with_capacity(4 + id.len() + body.len());
    inner.push(1);
    inner.push(flags);
    inner.extend_from_slice(&(id.len() as u16).to_be_bytes());
    inner.extend_from_slice(id);
    inner.extend_from_slice(&body);
    let mut out = Vec::with_capacity(inner.len() + 4 + PAD);
    out.extend_from_slice(&(inner.len() as u32).to_be_bytes());
    out.extend_from_slice(&inner);
    let padded = out.len().div_ceil(PAD) * PAD;
    out.resize(padded, 0);
    out
}

/// Reads what [`pack_payload`] made: the document id and the update.
pub(crate) fn unpack_payload(bytes: &[u8]) -> Option<(String, Vec<u8>)> {
    let len = u32::from_be_bytes(bytes.get(..4)?.try_into().ok()?) as usize;
    let inner = bytes.get(4..4 + len)?;
    if *inner.first()? != 1 {
        return None;
    }
    let flags = *inner.get(1)?;
    let id_len = u16::from_be_bytes(inner.get(2..4)?.try_into().ok()?) as usize;
    let id = std::str::from_utf8(inner.get(4..4 + id_len)?)
        .ok()?
        .to_owned();
    let body = inner.get(4 + id_len..)?;
    let update = if flags & 1 == 1 {
        zstd::bulk::decompress(body, 256 * 1024 * 1024).ok()?
    } else {
        body.to_vec()
    };
    Some((id, update))
}

const CROCKFORD: &[u8; 32] = b"0123456789ABCDEFGHJKMNPQRSTVWXYZ";

/// Crockford base32 of `bytes` (whose bit length is a multiple of 5),
/// in groups of 4 characters joined by `-`.
pub(crate) fn crockford_groups(bytes: &[u8]) -> String {
    let mut chars = Vec::new();
    let mut acc: u32 = 0;
    let mut bits = 0;
    for &b in bytes {
        acc = (acc << 8) | u32::from(b);
        bits += 8;
        while bits >= 5 {
            bits -= 5;
            chars.push(CROCKFORD[((acc >> bits) & 31) as usize] as char);
        }
    }
    if bits > 0 {
        chars.push(CROCKFORD[((acc << (5 - bits)) & 31) as usize] as char);
    }
    chars
        .chunks(4)
        .map(|c| c.iter().collect::<String>())
        .collect::<Vec<_>>()
        .join("-")
}

/// Reads Crockford base32 typed by a person: case, `-` and spaces do not
/// matter, `O` reads as `0`, `I` and `L` as `1`.
pub(crate) fn crockford_decode(text: &str, bytes: usize) -> Option<Vec<u8>> {
    let mut acc: u64 = 0;
    let mut bits = 0;
    let mut out = Vec::with_capacity(bytes);
    for c in text.chars() {
        let c = c.to_ascii_uppercase();
        let c = match c {
            '-' | ' ' | '\u{2010}' | '\u{2013}' => continue,
            'O' => '0',
            'I' | 'L' => '1',
            c => c,
        };
        let v = CROCKFORD.iter().position(|&x| x as char == c)? as u64;
        acc = (acc << 5) | v;
        bits += 5;
        if bits >= 8 {
            bits -= 8;
            out.push((acc >> bits) as u8);
            acc &= (1 << bits) - 1;
        }
    }
    (out.len() == bytes).then_some(out)
}

/// Recovery code (SYN-08): 28 random bytes and a 2-byte checksum, as 12
/// groups of 4 Crockford base32 characters.
pub(crate) fn recovery_code(secret: &[u8; 28]) -> String {
    let check = blake3::hash(secret);
    let mut bytes = secret.to_vec();
    bytes.extend_from_slice(&check.as_bytes()[..2]);
    crockford_groups(&bytes)
}

/// The secret of a recovery code, when its checksum is right.
pub(crate) fn parse_recovery_code(code: &str) -> Option<[u8; 28]> {
    let bytes = crockford_decode(code, 30)?;
    let (secret, check) = bytes.split_at(28);
    (blake3::hash(secret).as_bytes()[..2] == *check).then(|| secret.try_into().ok())?
}

/// `recoveryId` and the recovery key from a recovery secret.
pub(crate) fn recovery_keys(secret: &[u8; 28]) -> ([u8; 32], [u8; 32]) {
    (
        blake3::derive_key("inkstead recovery id v1", secret),
        blake3::derive_key("inkstead recovery key v1", secret),
    )
}

/// Pair id and secret from the 20 bytes of a typed pairing code
/// (docs/sync-protocol.md 7.2).
/// The 6-digit code both screens show while pairing (SYN-06,
/// docs/sync-protocol.md 7.3): from the secret and the encrypted
/// `PairRequest` frame, so a device that joined with a photographed code
/// shows a different number.
pub(crate) fn confirm_code(secret: &[u8; 32], request_frame: &[u8]) -> String {
    let mut hasher = blake3::Hasher::new();
    hasher.update(secret);
    hasher.update(request_frame);
    let hash = hasher.finalize();
    let n = u32::from_be_bytes(hash.as_bytes()[..4].try_into().unwrap_or_default());
    format!("{:06}", n % 1_000_000)
}

pub(crate) fn pair_from_code(code: &[u8]) -> ([u8; 16], [u8; 32]) {
    let id = blake3::derive_key("inkstead pair id v1", code);
    let mut pair_id = [0u8; 16];
    pair_id.copy_from_slice(&id[..16]);
    (pair_id, blake3::derive_key("inkstead pair secret v1", code))
}

/// Deterministic human-verifiable fingerprint of a device's public key
/// (SYN-07): the first 12 bytes (96 bits) of `BLAKE3(device_pk)` as 6 groups
/// of 4 uppercase hex characters (`3F2A 9C10 77B4 E1D0 5A6C 0B93`).
///
/// The first 8 bytes match the pairing QR fingerprint `f` (`docs/sync-protocol.md`).
pub(crate) fn device_fingerprint(device_pk: &[u8]) -> String {
    use std::fmt::Write as _;

    let hash = blake3::hash(device_pk);
    let bytes = &hash.as_bytes()[..12];
    let mut out = String::with_capacity(29);
    for (i, chunk) in bytes.chunks_exact(2).enumerate() {
        if i > 0 {
            out.push(' ');
        }
        let _ = write!(out, "{:02X}{:02X}", chunk[0], chunk[1]);
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn payloads_round_trip() {
        for len in [0usize, 10, 2000, 70_000] {
            let update: Vec<u8> = (0..len).map(|i| (i % 7) as u8).collect();
            let packed = pack_payload("md:i-01ABC", &update);
            assert_eq!(packed.len() % 256, 0);
            assert_eq!(
                unpack_payload(&packed),
                Some(("md:i-01ABC".to_owned(), update))
            );
        }
        let key: [u8; 32] = random();
        let sealed = encrypt(&key, b"hello", b"ad").unwrap();
        assert_eq!(decrypt(&key, &sealed, b"ad").unwrap(), b"hello");
        assert!(decrypt(&key, &sealed, b"other").is_err());
        let tag = doc_tag(&key, "manifest");
        assert_eq!(tag, doc_tag(&key, "manifest"));
        assert_ne!(tag, doc_tag(&key, "settings"));
    }

    #[test]
    fn keys_and_codes() {
        let sign = SignKey::from_seed(&[7; 32]);
        let sig = sign.sign(b"message");
        assert!(verify(&sign.public, b"message", &sig));
        assert!(!verify(&sign.public, b"other", &sig));
        let boxed = BoxKey::from_seed(&[9; 32]);
        let sealed = seal(b"library key", &boxed.public).unwrap();
        assert_eq!(boxed.open(&sealed).unwrap(), b"library key");

        let secret: [u8; 28] = random();
        let code = recovery_code(&secret);
        assert_eq!(code.len(), 12 * 4 + 11);
        assert_eq!(parse_recovery_code(&code), Some(secret));
        assert_eq!(
            parse_recovery_code(&code.to_lowercase().replace('-', " ")),
            Some(secret)
        );
        let mut wrong = code.clone().into_bytes();
        wrong[0] = if wrong[0] == b'A' { b'B' } else { b'A' };
        assert_eq!(
            parse_recovery_code(&String::from_utf8(wrong).unwrap()),
            None
        );

        let pair: [u8; 20] = random();
        let typed = crockford_groups(&pair);
        assert_eq!(typed.len(), 8 * 4 + 7);
        assert_eq!(crockford_decode(&typed, 20).unwrap(), pair);
    }

    #[test]
    fn device_fingerprint_is_deterministic_grouped_hex() {
        let a = SignKey::from_seed(&[11; 32]);
        let b = SignKey::from_seed(&[22; 32]);
        let fp_a1 = device_fingerprint(&a.public);
        let fp_a2 = device_fingerprint(&a.public);
        let fp_b = device_fingerprint(&b.public);
        assert_eq!(fp_a1, fp_a2);
        assert_ne!(fp_a1, fp_b);
        assert_eq!(fp_a1.len(), 29);
        let groups: Vec<&str> = fp_a1.split(' ').collect();
        assert_eq!(groups.len(), 6);
        assert!(
            groups
                .iter()
                .all(|g| g.len() == 4 && g.bytes().all(|c| matches!(c, b'0'..=b'9' | b'A'..=b'F')))
        );
        // Matches the first 12 bytes of BLAKE3(device_pk).
        let digest = blake3::hash(&a.public);
        let expected: String = digest.as_bytes()[..12]
            .chunks_exact(2)
            .map(|c| format!("{:02X}{:02X}", c[0], c[1]))
            .collect::<Vec<_>>()
            .join(" ");
        assert_eq!(fp_a1, expected);
    }
}
