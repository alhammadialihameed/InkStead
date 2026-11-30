// SPDX-License-Identifier: GPL-3.0-or-later

//! Adding a device over the LAN, for a library without a server (SYN-06,
//! SYN-09).
//!
//! The QR code is the server pairing QR with `s=lan` and `a=` (the
//! offering device's addresses, `ip:port`, comma separated). The new
//! device connects to one of them, sends `P`, and runs
//! `Noise_NNpsk0_25519_ChaChaPoly_BLAKE2s` with the pairing channel key as
//! the PSK and `inkstead-lan-pair-v1 ‖ pair id` as the prologue. Inside,
//! the same `PairRequest` and `PairAccept` frames as through the server.
//! The offering device asks its user as for server pairing
//! (`pairing_request`, `answer_pairing`), with the same 6-digit code from
//! the secret and the request frame.

use std::collections::VecDeque;
use std::sync::Arc;
use std::time::Duration;

use inkstead_sync_proto::Message as _;
use inkstead_sync_proto::v1::{self as pb, PairFrame, pair_frame};
use tokio::io::AsyncWriteExt;
use tokio::net::TcpStream;

use super::wire::{self, Channel, KIND_PAIR, PAIR_PATTERN, spawn_reader};
use super::{lan_err, local_addresses};
use crate::error::{Error, Result};
use crate::sync::PairingOffer;
use crate::sync::asking::{Answer, Asked, NewDevice};
use crate::sync::config::Shared;
use crate::sync::crypto::{
    BoxKey, SignKey, confirm_code, crockford_groups, pair_channel_key, pair_from_code, random, seal,
};
use crate::sync::engine::Engine;
use crate::sync::mesh::LanOffer;
use crate::sync::pairing::OFFER_TIME;
use crate::util::{b64_encode, now_ms};

fn pair_prologue(pair_id: &[u8]) -> Vec<u8> {
    let mut p = b"inkstead-lan-pair-v1".to_vec();
    p.extend_from_slice(pair_id);
    p
}

fn percent_encode(text: &str) -> String {
    let mut out = String::new();
    for b in text.bytes() {
        if b.is_ascii_alphanumeric() || b"-._~".contains(&b) {
            out.push(b as char);
        } else {
            out.push_str(&format!("%{b:02X}"));
        }
    }
    out
}

fn percent_decode(text: &str) -> String {
    let bytes = text.as_bytes();
    let mut out = Vec::with_capacity(bytes.len());
    let mut i = 0;
    while i < bytes.len() {
        if bytes[i] == b'%'
            && i + 2 < bytes.len()
            && let Ok(v) = u8::from_str_radix(&text[i + 1..i + 3], 16)
        {
            out.push(v);
            i += 3;
            continue;
        }
        out.push(bytes[i]);
        i += 1;
    }
    String::from_utf8_lossy(&out).into_owned()
}

/// An offer for a library without a server: a QR code naming this
/// device's addresses.
pub(crate) fn offer(engine: &Arc<Engine>) -> Result<PairingOffer> {
    let cfg = engine.config();
    let code: [u8; 20] = random();
    let (pair_id, secret) = pair_from_code(&code);
    let fingerprint_hash = blake3::hash(&cfg.device().public);
    let expires_ms = now_ms() + OFFER_TIME.as_millis() as i64;
    *engine
        .mesh
        .lan_offer
        .lock()
        .unwrap_or_else(|e| e.into_inner()) = Some(LanOffer {
        pair_id,
        secret,
        expires_ms,
    });
    let addresses = engine
        .mesh
        .lan()
        .map(|l| local_addresses(l.port))
        .unwrap_or_default();
    let mut qr_payload = format!(
        "inkstead://pair?v=1&s=lan&p={}&k={}&f={}",
        b64_encode(&pair_id),
        b64_encode(&secret),
        b64_encode(&fingerprint_hash.as_bytes()[..8])
    );
    if !addresses.is_empty() {
        qr_payload.push_str("&a=");
        qr_payload.push_str(&percent_encode(&addresses.join(",")));
    }
    Ok(PairingOffer {
        qr_payload,
        code: crockford_groups(&code),
        // Six words need the server's relay to find this device.
        words: Vec::new(),
        expires_ms,
    })
}

/// The `a=` addresses of a QR payload.
pub(crate) fn offer_addresses(offer: &str) -> Vec<String> {
    let Some(query) = offer.trim().strip_prefix("inkstead://pair?") else {
        return Vec::new();
    };
    query
        .split('&')
        .filter_map(|part| part.strip_prefix("a="))
        .flat_map(|v| {
            percent_decode(v)
                .split(',')
                .map(str::to_owned)
                .collect::<Vec<_>>()
        })
        .filter(|a| !a.is_empty())
        .collect()
}

fn frame(frame: pair_frame::M) -> Vec<u8> {
    PairFrame { m: Some(frame) }.encode_to_vec()
}

/// The offering device's side of a pairing connection.
pub(crate) async fn respond(engine: &Arc<Engine>, mut stream: TcpStream) -> Result<()> {
    let offer = engine
        .mesh
        .lan_offer
        .lock()
        .unwrap_or_else(|e| e.into_inner())
        .clone()
        .filter(|o| o.expires_ms > now_ms())
        .ok_or_else(|| lan_err("no pairing offer is open"))?;
    let psk = pair_channel_key(&offer.secret);
    let p = pair_prologue(&offer.pair_id);
    let hs = snow::Builder::new(PAIR_PATTERN.parse().map_err(lan_err)?)
        .psk(0, &psk)
        .map_err(lan_err)?
        .prologue(&p)
        .map_err(lan_err)?
        .build_responder()
        .map_err(lan_err)?;
    let hs = tokio::time::timeout(Duration::from_secs(10), wire::handshake(&mut stream, hs))
        .await
        .map_err(|_| lan_err("handshake timed out"))??;
    let (reader, writer) = stream.into_split();
    let mut chan = Channel::new(hs.into_transport_mode().map_err(lan_err)?, writer);
    let mut frames = spawn_reader(reader);
    let mut pending = VecDeque::new();
    let first = tokio::time::timeout(
        Duration::from_secs(30),
        wire::next_message(&mut chan, &mut frames, &mut pending),
    )
    .await
    .map_err(|_| lan_err("no request"))??;
    let request = match PairFrame::decode(first.as_slice()).ok().and_then(|f| f.m) {
        Some(pair_frame::M::Request(r)) => r,
        _ => return Err(lan_err("unexpected pairing message")),
    };
    if request.device_pk.len() != 32 || request.box_pk.len() != 32 {
        let _ = chan
            .send(&frame(pair_frame::M::Reject(pb::PairReject {
                reason: "invalid keys".into(),
            })))
            .await;
        return Err(lan_err("the new device sent invalid keys"));
    }
    let Some(mut asked) = Asked::new(
        engine,
        &NewDevice {
            device_pk: &request.device_pk,
            box_pk: &request.box_pk,
            name: &request.name,
            platform: &request.platform,
            confirm_code: confirm_code(&offer.secret, &first),
        },
    ) else {
        let _ = chan
            .send(&frame(pair_frame::M::Reject(pb::PairReject {
                reason: "another device is being added".into(),
            })))
            .await;
        return Ok(());
    };
    // The answer, unless the new device leaves or time runs out.
    let left = async {
        frames.recv().await;
    };
    let until = tokio::time::Instant::now() + OFFER_TIME;
    let answer = asked.answer(until, left).await;
    drop(asked);
    let end = match answer {
        Answer::Yes => None,
        Answer::No => Some(pair_frame::M::Reject(pb::PairReject {
            reason: "not approved".into(),
        })),
        Answer::Expired => Some(pair_frame::M::Expired(pb::PairExpired {})),
        Answer::Left => return Ok(()),
    };
    if let Some(end) = end {
        let _ = chan.send(&frame(end)).await;
        return Ok(());
    }
    engine.mesh.add_device(
        engine,
        &request.device_pk,
        &request.box_pk,
        &request.name,
        &request.platform,
    )?;
    let cfg = engine.config();
    let mut keys = Vec::new();
    for epoch in cfg.shared.keys.keys() {
        if let Some(k) = cfg.shared.key(*epoch) {
            keys.push(pb::SealedKey {
                space_id: cfg.shared.space_id.clone(),
                epoch: *epoch,
                sealed: seal(&k, &request.box_pk)?,
            });
        }
    }
    let mut extra = cfg.shared.clone();
    extra.keys.clear();
    let accept = frame(pair_frame::M::Accept(pb::PairAccept {
        person_id: cfg.shared.person_id(),
        server_url: String::new(),
        keys,
        extra: serde_json::to_vec(&extra).map_err(|e| Error::Sync(e.to_string()))?,
    }));
    chan.send(&accept).await?;
    *engine
        .mesh
        .lan_offer
        .lock()
        .unwrap_or_else(|e| e.into_inner()) = None;
    // Give the frame time to leave before the socket closes.
    tokio::time::sleep(Duration::from_millis(200)).await;
    Ok(())
}

/// A new device that sent its keys over the LAN and waits for the other
/// device's user.
pub(crate) struct LanJoin {
    chan: Channel,
    frames: tokio::sync::mpsc::Receiver<Vec<u8>>,
    pending: VecDeque<Vec<u8>>,
    address: String,
    pub confirm_code: String,
}

/// The new device's side, first half: tries each address of the QR code
/// and sends this device's keys.
pub(crate) async fn start(
    offer: &str,
    pair_id: [u8; 16],
    secret: [u8; 32],
    device: &SignKey,
    boxes: &BoxKey,
    name: &str,
    platform: &str,
) -> Result<LanJoin> {
    let addresses = offer_addresses(offer);
    if addresses.is_empty() {
        return Err(Error::InvalidArgument(
            "To add a device over Wi-Fi, scan the QR code on your other device.".into(),
        ));
    }
    let psk = pair_channel_key(&secret);
    let p = pair_prologue(&pair_id);
    let mut last_error = lan_err("no address answered");
    for address in addresses {
        let connect = tokio::time::timeout(Duration::from_secs(3), TcpStream::connect(&address));
        let mut stream = match connect.await {
            Ok(Ok(s)) => s,
            Ok(Err(e)) => {
                last_error = lan_err(e);
                continue;
            }
            Err(_) => continue,
        };
        if stream.write_all(&[KIND_PAIR]).await.is_err() {
            continue;
        }
        let hs = snow::Builder::new(PAIR_PATTERN.parse().map_err(lan_err)?)
            .psk(0, &psk)
            .map_err(lan_err)?
            .prologue(&p)
            .map_err(lan_err)?
            .build_initiator()
            .map_err(lan_err)?;
        let hs =
            match tokio::time::timeout(Duration::from_secs(10), wire::handshake(&mut stream, hs))
                .await
            {
                Ok(Ok(hs)) => hs,
                Ok(Err(e)) => {
                    last_error = e;
                    continue;
                }
                Err(_) => continue,
            };
        let (reader, writer) = stream.into_split();
        let mut chan = Channel::new(hs.into_transport_mode().map_err(lan_err)?, writer);
        let frames = spawn_reader(reader);
        let request = frame(pair_frame::M::Request(pb::PairRequest {
            device_pk: device.public.to_vec(),
            box_pk: boxes.public.to_vec(),
            name: name.to_owned(),
            platform: platform.to_owned(),
        }));
        chan.send(&request).await?;
        return Ok(LanJoin {
            chan,
            frames,
            pending: VecDeque::new(),
            address,
            confirm_code: confirm_code(&secret, &request),
        });
    }
    Err(last_error)
}

impl LanJoin {
    /// The second half: waits for the answer and takes the keys. Returns
    /// them and the address that answered.
    pub(crate) async fn finish(mut self, boxes: &BoxKey) -> Result<(Shared, String)> {
        let reply = tokio::time::timeout(
            OFFER_TIME,
            wire::next_message(&mut self.chan, &mut self.frames, &mut self.pending),
        )
        .await
        .map_err(|_| Error::Sync("The other device did not answer in time.".into()))??;
        let accept = match PairFrame::decode(reply.as_slice()).ok().and_then(|f| f.m) {
            Some(pair_frame::M::Accept(a)) => a,
            Some(pair_frame::M::Reject(_)) => {
                return Err(Error::Sync("The other device did not add this one.".into()));
            }
            Some(pair_frame::M::Expired(_)) => {
                return Err(Error::Sync(
                    "The other device did not answer in time.".into(),
                ));
            }
            _ => return Err(lan_err("unexpected answer")),
        };
        let mut shared: Shared = serde_json::from_slice(&accept.extra)
            .map_err(|_| Error::Sync("the other device sent unreadable keys".into()))?;
        if shared.person_id() != accept.person_id {
            return Err(Error::Sync("the other device sent mismatching keys".into()));
        }
        for k in &accept.keys {
            if k.space_id != shared.space_id {
                continue;
            }
            let opened = boxes.open(&k.sealed)?;
            let key = <[u8; 32]>::try_from(opened.as_slice())
                .map_err(|_| Error::Sync("the other device sent an invalid key".into()))?;
            shared.set_key(k.epoch, &key);
        }
        if shared.keys.is_empty() {
            return Err(Error::Sync("the other device sent no library key".into()));
        }
        shared.server_url = String::new();
        Ok((shared, self.address))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn addresses_in_the_qr_code() {
        let list = "192.168.1.4:5000,[fe80::1]:5000,127.0.0.1:5000";
        let qr = format!(
            "inkstead://pair?v=1&s=lan&p=x&k=y&a={}",
            percent_encode(list)
        );
        assert_eq!(
            offer_addresses(&qr),
            vec!["192.168.1.4:5000", "[fe80::1]:5000", "127.0.0.1:5000"]
        );
        assert!(offer_addresses("inkstead://pair?v=1&s=lan").is_empty());
    }
}
