// SPDX-License-Identifier: AGPL-3.0-or-later

//! Small helpers: time, randomness, base64url and key checks.

use base64::Engine as _;
use base64::engine::general_purpose::URL_SAFE_NO_PAD;
use ed25519_dalek::{Signature, Verifier as _, VerifyingKey};

/// Current Unix time in milliseconds.
pub fn now_ms() -> i64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.as_millis() as i64)
        .unwrap_or(0)
}

/// `N` random bytes from the operating system.
pub fn random_bytes<const N: usize>() -> [u8; N] {
    let mut buf = [0u8; N];
    getrandom::fill(&mut buf).expect("operating system random number generator");
    buf
}

pub fn b64(bytes: &[u8]) -> String {
    URL_SAFE_NO_PAD.encode(bytes)
}

pub fn unb64(text: &str) -> Option<Vec<u8>> {
    URL_SAFE_NO_PAD.decode(text.trim_end_matches('=')).ok()
}

/// Decodes base64url and checks the length.
pub fn unb64_len(text: &str, len: usize) -> Option<Vec<u8>> {
    unb64(text).filter(|b| b.len() == len)
}

/// Verifies a strict Ed25519 signature by a 32-byte public key.
pub fn verify(public_key: &[u8], message: &[u8], signature: &[u8]) -> bool {
    let Ok(pk) = <[u8; 32]>::try_from(public_key) else {
        return false;
    };
    let Ok(sig) = <[u8; 64]>::try_from(signature) else {
        return false;
    };
    let Ok(key) = VerifyingKey::from_bytes(&pk) else {
        return false;
    };
    let sig = Signature::from_bytes(&sig);
    key.verify_strict(message, &sig).is_ok() && key.verify(message, &sig).is_ok()
}

/// Hash used for the device list and membership chains.
pub fn chain_hash(entry_bytes: &[u8]) -> [u8; 32] {
    *blake3::hash(entry_bytes).as_bytes()
}

/// Hash under which secrets (tokens, invites) are stored.
pub fn secret_hash(secret: &str) -> Vec<u8> {
    blake3::hash(secret.as_bytes()).as_bytes().to_vec()
}

/// Percent-encodes a string for use as a URL query value.
pub fn percent_encode(text: &str) -> String {
    let mut out = String::with_capacity(text.len() * 3);
    for b in text.bytes() {
        if b.is_ascii_alphanumeric() || matches!(b, b'-' | b'_' | b'.' | b'~') {
            out.push(b as char);
        } else {
            out.push_str(&format!("%{b:02X}"));
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn base64_round_trip() {
        let bytes = random_bytes::<16>();
        let text = b64(&bytes);
        assert_eq!(text.len(), 22);
        assert_eq!(unb64_len(&text, 16).unwrap(), bytes);
        assert!(unb64_len(&text, 32).is_none());
    }

    #[test]
    fn percent_encoding() {
        assert_eq!(
            percent_encode("https://a.b/c d"),
            "https%3A%2F%2Fa.b%2Fc%20d"
        );
    }
}
