// SPDX-License-Identifier: MIT OR Apache-2.0

//! Byte layouts that are signed, hashed or used as associated data.
//!
//! Signatures never cover a protobuf encoding of a message, because two
//! encoders may produce different bytes for the same message. They cover
//! the layouts built here instead. Signed records (device list and
//! membership entries) are the exception: they travel as their encoded
//! bytes, and those exact bytes are signed. See docs/sync-protocol.md.

use crate::v1::Envelope;

/// Context prefix of an [`Envelope`] signature.
pub const ENVELOPE_CONTEXT: &[u8] = b"inkstead-env-v1";
/// Context prefix of a device authentication signature.
pub const AUTH_CONTEXT: &[u8] = b"inkstead-auth-v1";
/// Context prefix of a device list entry signature.
pub const DEVICE_LIST_CONTEXT: &[u8] = b"inkstead-devlist-v1";
/// Context prefix of a membership entry signature.
pub const MEMBERSHIP_CONTEXT: &[u8] = b"inkstead-member-v1";

fn put_bytes(out: &mut Vec<u8>, bytes: &[u8]) {
    let len = u32::try_from(bytes.len()).expect("field longer than 4 GiB");
    out.extend_from_slice(&len.to_be_bytes());
    out.extend_from_slice(bytes);
}

/// The bytes an [`Envelope`] signature covers: every field except `seq`
/// and `signature`, in field order, byte fields prefixed with their length
/// as a big-endian u32, integers big-endian.
pub fn envelope_signing_bytes(env: &Envelope) -> Vec<u8> {
    let mut out = Vec::with_capacity(ENVELOPE_CONTEXT.len() + 128 + env.ciphertext.len());
    out.extend_from_slice(ENVELOPE_CONTEXT);
    put_bytes(&mut out, &env.space_id);
    put_bytes(&mut out, &env.doc_tag);
    put_bytes(&mut out, &env.sender_device);
    out.extend_from_slice(&env.client_msg_id.to_be_bytes());
    out.extend_from_slice(&env.key_epoch.to_be_bytes());
    out.extend_from_slice(&(env.kind as u32).to_be_bytes());
    put_bytes(&mut out, &env.nonce);
    put_bytes(&mut out, &env.ciphertext);
    out
}

/// Associated data for the XChaCha20-Poly1305 encryption of an envelope
/// (SYN-07): `space_id ‖ doc_tag ‖ sender_device ‖ client_msg_id ‖
/// key_epoch ‖ kind`, integers big-endian, no length prefixes (all fields
/// have fixed sizes).
pub fn envelope_aad(
    space_id: &[u8],
    doc_tag: &[u8],
    sender_device: &[u8],
    client_msg_id: u64,
    key_epoch: u32,
    kind: i32,
) -> Vec<u8> {
    let mut out = Vec::with_capacity(80);
    out.extend_from_slice(space_id);
    out.extend_from_slice(doc_tag);
    out.extend_from_slice(sender_device);
    out.extend_from_slice(&client_msg_id.to_be_bytes());
    out.extend_from_slice(&key_epoch.to_be_bytes());
    out.extend_from_slice(&(kind as u32).to_be_bytes());
    out
}

/// The bytes a device signs to authenticate (WebSocket `Auth` and
/// `POST /v1/auth/token`).
pub fn auth_signing_bytes(
    challenge: &[u8],
    public_key: &[u8],
    time_ms: i64,
    server_url: &str,
) -> Vec<u8> {
    let mut out = Vec::with_capacity(AUTH_CONTEXT.len() + 96 + server_url.len());
    out.extend_from_slice(AUTH_CONTEXT);
    put_bytes(&mut out, challenge);
    put_bytes(&mut out, public_key);
    out.extend_from_slice(&time_ms.to_be_bytes());
    put_bytes(&mut out, server_url.as_bytes());
    out
}

/// The bytes the identity key signs for a device list entry: the context
/// followed by the entry's encoded bytes exactly as sent.
pub fn device_entry_signing_bytes(entry_bytes: &[u8]) -> Vec<u8> {
    [DEVICE_LIST_CONTEXT, entry_bytes].concat()
}

/// The bytes the signer's identity key signs for a membership entry.
pub fn membership_entry_signing_bytes(entry_bytes: &[u8]) -> Vec<u8> {
    [MEMBERSHIP_CONTEXT, entry_bytes].concat()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn envelope_layout_is_stable() {
        let env = Envelope {
            seq: 99,
            space_id: vec![1; 16],
            doc_tag: vec![2; 16],
            sender_device: vec![3; 32],
            client_msg_id: 7,
            key_epoch: 1,
            kind: 1,
            nonce: vec![4; 24],
            ciphertext: vec![5; 3],
            signature: vec![6; 64],
        };
        let bytes = envelope_signing_bytes(&env);
        assert_eq!(
            bytes.len(),
            15 + 4 + 16 + 4 + 16 + 4 + 32 + 8 + 4 + 4 + 4 + 24 + 4 + 3
        );
        assert!(bytes.starts_with(b"inkstead-env-v1\0\0\0\x10"));
        // seq and signature are not covered.
        let mut other = env.clone();
        other.seq = 1;
        other.signature.clear();
        assert_eq!(bytes, envelope_signing_bytes(&other));
        assert_eq!(
            envelope_aad(&env.space_id, &env.doc_tag, &env.sender_device, 7, 1, 1).len(),
            80
        );
    }
}
