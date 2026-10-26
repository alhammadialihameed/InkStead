// SPDX-License-Identifier: GPL-3.0-or-later

//! Adding a device (SYN-06, docs/sync-protocol.md 7).
//!
//! The device that already syncs makes a 160-bit code. Its typed form is 8
//! groups of 4 Crockford base32 characters; the QR payload carries the pair
//! id and secret derived from it, so both lead to the same pairing slot on
//! the server. The two devices talk through the server's relay, encrypted
//! with a key derived from the secret.
//!
//! When the new device has sent its keys, both devices show a 6-digit code
//! derived from the secret and those keys, and the offering device asks its
//! user whether to add the device. Keys go out only after that.

use std::sync::Arc;
use std::time::Duration;

use futures_util::{SinkExt as _, StreamExt as _};
use inkstead_sync_proto::Message as _;
use inkstead_sync_proto::v1::{self as pb, DeviceAction, PairFrame, pair_frame};
use tokio_tungstenite::tungstenite::Message as WsMessage;

use super::config::Shared;
use super::crypto::{
    BoxKey, SignKey, confirm_code, crockford_decode, crockford_groups, decrypt, encrypt,
    pair_channel_key, pair_from_code, person_meta_key, random, seal,
};
use super::engine::{Engine, seal_meta};
use super::http::Api;
use super::{PairingOffer, PairingRequest, SyncState};
use crate::error::{Error, Result};
use crate::util::{b64_decode, b64_encode, now_ms};

/// How long an offer stays valid.
pub(crate) const OFFER_TIME: Duration = Duration::from_secs(300);

type Ws =
    tokio_tungstenite::WebSocketStream<tokio_tungstenite::MaybeTlsStream<tokio::net::TcpStream>>;

/// A new device waiting for the offering device's user.
pub(crate) struct Pending {
    pub request: PairingRequest,
    answer: Option<tokio::sync::oneshot::Sender<bool>>,
}

impl Pending {
    /// A request from another way of pairing (LAN, cloud folder).
    pub(crate) fn new(request: PairingRequest, answer: tokio::sync::oneshot::Sender<bool>) -> Self {
        Pending {
            request,
            answer: Some(answer),
        }
    }

    /// False when it was answered already.
    pub(crate) fn answer(&mut self, accept: bool) -> bool {
        self.answer.take().is_some_and(|tx| tx.send(accept).is_ok())
    }
}

/// Clears the waiting device when the offer ends, however it ends.
struct ClearPending<'a>(&'a Engine);

impl Drop for ClearPending<'_> {
    fn drop(&mut self) {
        let had = self
            .0
            .pairing
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .take()
            .is_some();
        if had {
            self.0.notify_status_change();
        }
    }
}

/// Waits until the other end of the pairing channel goes away.
async fn closed(ws: &mut Ws) {
    loop {
        match ws.next().await {
            Some(Ok(WsMessage::Close(_))) | Some(Err(_)) | None => return,
            Some(Ok(_)) => {}
        }
    }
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
        out.push(if bytes[i] == b'+' { b' ' } else { bytes[i] });
        i += 1;
    }
    String::from_utf8_lossy(&out).into_owned()
}

/// What a joining device reads from an offer.
pub(crate) struct ParsedOffer {
    pub server_url: String,
    pub pair_id: [u8; 16],
    pub secret: [u8; 32],
}

/// Reads a QR payload or a typed code (with the server URL the person
/// typed).
pub(crate) fn parse_offer(offer: &str, server_url: Option<&str>) -> Result<ParsedOffer> {
    let offer = offer.trim();
    if let Some(query) = offer.strip_prefix("inkstead://pair?") {
        let mut server = None;
        let mut pair_id = None;
        let mut secret = None;
        for part in query.split('&') {
            let (k, v) = part.split_once('=').unwrap_or((part, ""));
            match k {
                "s" => server = Some(percent_decode(v)),
                "p" => {
                    pair_id = b64_decode(v).and_then(|b| <[u8; 16]>::try_from(b.as_slice()).ok())
                }
                "k" => secret = b64_decode(v).and_then(|b| <[u8; 32]>::try_from(b.as_slice()).ok()),
                _ => {}
            }
        }
        let (Some(pair_id), Some(secret)) = (pair_id, secret) else {
            return Err(Error::InvalidArgument(
                "this QR code is not an Inkstead pairing code".into(),
            ));
        };
        let server_url = server
            .filter(|s| !s.is_empty())
            .or_else(|| server_url.map(str::to_owned))
            .ok_or_else(|| Error::InvalidArgument("the pairing code names no server".into()))?;
        return Ok(ParsedOffer {
            server_url,
            pair_id,
            secret,
        });
    }
    let code = crockford_decode(offer, 20)
        .ok_or_else(|| Error::InvalidArgument("this is not a valid pairing code".into()))?;
    let server_url = server_url
        .filter(|s| !s.trim().is_empty())
        .ok_or_else(|| Error::InvalidArgument("enter the server address too".into()))?
        .to_owned();
    let (pair_id, secret) = pair_from_code(&code);
    Ok(ParsedOffer {
        server_url,
        pair_id,
        secret,
    })
}

fn frame_bytes(key: &[u8; 32], frame: pair_frame::M) -> Result<Vec<u8>> {
    let plain = PairFrame { m: Some(frame) }.encode_to_vec();
    encrypt(key, &plain, &[])
}

fn open_frame(key: &[u8; 32], bytes: &[u8]) -> Option<pair_frame::M> {
    let plain = decrypt(key, bytes, &[]).ok()?;
    PairFrame::decode(plain.as_slice()).ok()?.m
}

/// Makes an offer and waits in the background for the new device.
pub(crate) fn offer(engine: &Arc<Engine>) -> Result<PairingOffer> {
    let cfg = engine.config();
    let code: [u8; 20] = random();
    let (pair_id, secret) = pair_from_code(&code);
    let fingerprint_hash = blake3::hash(&cfg.device().public);
    let fingerprint = &fingerprint_hash.as_bytes()[..8];
    let qr_payload = format!(
        "inkstead://pair?v=1&s={}&p={}&k={}&f={}",
        percent_encode(&engine.api.base),
        b64_encode(&pair_id),
        b64_encode(&secret),
        b64_encode(fingerprint)
    );
    let expires_ms = now_ms() + OFFER_TIME.as_millis() as i64;
    let task_engine = Arc::clone(engine);
    super::runtime().spawn(async move {
        let result =
            tokio::time::timeout(OFFER_TIME, run_offer(&task_engine, pair_id, secret)).await;
        let message = match result {
            Ok(Ok(())) => None,
            Ok(Err(e)) => Some(format!("Adding a device failed: {e}")),
            Err(_) => None,
        };
        if let Some(message) = message {
            let state = task_engine.status().state;
            task_engine.set_state_message(state, Some(message));
        }
    });
    Ok(PairingOffer {
        qr_payload,
        code: crockford_groups(&code),
        expires_ms,
    })
}

async fn run_offer(engine: &Arc<Engine>, pair_id: [u8; 16], secret: [u8; 32]) -> Result<()> {
    let cfg = engine.config();
    let token = engine.api.device_token(&cfg.device()).await?;
    let url = engine.api.ws_url(&format!(
        "/v1/pair/{}?role=offer&token={}",
        b64_encode(&pair_id),
        percent_encode(&token)
    ));
    let (mut ws, _) = tokio_tungstenite::connect_async(url)
        .await
        .map_err(|e| Error::Sync(format!("cannot open the pairing channel: {e}")))?;
    let key = pair_channel_key(&secret);
    let (request, request_frame) = loop {
        match ws.next().await {
            Some(Ok(WsMessage::Binary(bytes))) => {
                if let Some(pair_frame::M::Request(r)) = open_frame(&key, &bytes) {
                    break (r, bytes);
                }
            }
            Some(Ok(WsMessage::Close(_))) | None => {
                return Err(Error::Sync("the pairing channel closed".into()));
            }
            Some(Ok(_)) => {}
            Some(Err(e)) => return Err(Error::Sync(format!("the pairing channel broke: {e}"))),
        }
    };
    if request.device_pk.len() != 32 || request.box_pk.len() != 32 {
        let reject = frame_bytes(
            &key,
            pair_frame::M::Reject(pb::PairReject {
                reason: "invalid keys".into(),
            }),
        )?;
        let _ = ws.send(WsMessage::Binary(reject.into())).await;
        return Err(Error::Sync("the new device sent invalid keys".into()));
    }
    // The user compares the codes and adds the device, or not.
    let (tx, rx) = tokio::sync::oneshot::channel();
    *engine.pairing.lock().unwrap_or_else(|e| e.into_inner()) = Some(Pending {
        request: PairingRequest {
            device_name: request.name.clone(),
            platform: request.platform.clone(),
            confirm_code: confirm_code(&secret, &request_frame),
        },
        answer: Some(tx),
    });
    let _clear = ClearPending(engine);
    engine.notify_status_change();
    let accepted = tokio::select! {
        answer = rx => answer.unwrap_or(false),
        _ = closed(&mut ws) => return Err(Error::Sync("the new device left".into())),
    };
    if !accepted {
        let reject = frame_bytes(
            &key,
            pair_frame::M::Reject(pb::PairReject {
                reason: "it was not added".into(),
            }),
        )?;
        let _ = ws.send(WsMessage::Binary(reject.into())).await;
        let _ = tokio::time::timeout(Duration::from_secs(5), ws.close(None)).await;
        return Ok(());
    }
    // Add the device to the person's list, then give it the keys.
    let identity = cfg.shared.identity();
    let list = engine.refresh_devices().await?;
    let meta = seal_meta(
        &person_meta_key(&cfg.shared.identity_seed()),
        &request.name,
        &request.platform,
    )?;
    engine
        .api
        .append_device_entry(
            &token,
            &identity,
            &list,
            DeviceAction::Add,
            &request.device_pk,
            &request.box_pk,
            meta,
        )
        .await?;
    let mut keys = Vec::new();
    for epoch in cfg.shared.keys.keys() {
        let Some(k) = cfg.shared.key(*epoch) else {
            continue;
        };
        let sealed = seal(&k, &request.box_pk)?;
        engine
            .api
            .put_keybox(
                &token,
                &cfg.shared.space_id,
                &request.device_pk,
                *epoch,
                &sealed,
            )
            .await?;
        keys.push(pb::SealedKey {
            space_id: cfg.shared.space_id.clone(),
            epoch: *epoch,
            sealed,
        });
    }
    let mut extra = cfg.shared.clone();
    extra.keys.clear();
    let extra = serde_json::to_vec(&extra).map_err(|e| Error::Sync(e.to_string()))?;
    let accept = frame_bytes(
        &key,
        pair_frame::M::Accept(pb::PairAccept {
            person_id: cfg.shared.person_id(),
            server_url: engine.api.base.clone(),
            keys,
            extra,
        }),
    )?;
    ws.send(WsMessage::Binary(accept.into()))
        .await
        .map_err(|e| Error::Sync(format!("the pairing channel broke: {e}")))?;
    let _ = tokio::time::timeout(Duration::from_secs(5), ws.close(None)).await;
    let _ = engine.refresh_devices().await;
    engine.set_state_message(SyncState::Online, None);
    Ok(())
}

/// A new device that sent its keys and waits for the other device's user.
pub(crate) struct Joining {
    api: Api,
    ws: Ws,
    key: [u8; 32],
    pub confirm_code: String,
}

/// The new device's side, first half: sends its keys. The code it returns
/// is the one the other device shows.
pub(crate) async fn start_join(
    offer: &ParsedOffer,
    device: &SignKey,
    boxes: &BoxKey,
    name: &str,
    platform: &str,
) -> Result<Joining> {
    let api = Api::new(&offer.server_url)?;
    let url = api.ws_url(&format!(
        "/v1/pair/{}?role=join",
        b64_encode(&offer.pair_id)
    ));
    // The offering device may still be opening the slot.
    let mut tries = 0;
    let mut ws = loop {
        match tokio_tungstenite::connect_async(url.clone()).await {
            Ok((ws, _)) => break ws,
            Err(e) => {
                tries += 1;
                if tries > 20 {
                    return Err(Error::Sync(format!(
                        "This code is no longer valid. Show a new code on your other device. ({e})"
                    )));
                }
                tokio::time::sleep(Duration::from_millis(500)).await;
            }
        }
    };
    let key = pair_channel_key(&offer.secret);
    let request = frame_bytes(
        &key,
        pair_frame::M::Request(pb::PairRequest {
            device_pk: device.public.to_vec(),
            box_pk: boxes.public.to_vec(),
            name: name.to_owned(),
            platform: platform.to_owned(),
        }),
    )?;
    let code = confirm_code(&offer.secret, &request);
    ws.send(WsMessage::Binary(request.into()))
        .await
        .map_err(|e| Error::Sync(format!("the pairing channel broke: {e}")))?;
    Ok(Joining {
        api,
        ws,
        key,
        confirm_code: code,
    })
}

/// The second half: waits until the other device's user added this one,
/// and takes the library keys.
pub(crate) async fn finish_join(joining: Joining, boxes: &BoxKey) -> Result<Shared> {
    let Joining {
        api,
        mut ws,
        key,
        confirm_code: _,
    } = joining;
    let accept = tokio::time::timeout(OFFER_TIME, async {
        loop {
            match ws.next().await {
                Some(Ok(WsMessage::Binary(bytes))) => match open_frame(&key, &bytes) {
                    Some(pair_frame::M::Accept(a)) => return Ok(a),
                    Some(pair_frame::M::Reject(_)) => {
                        return Err(Error::Sync("The other device did not add this one.".into()));
                    }
                    _ => {}
                },
                Some(Ok(WsMessage::Close(_))) | None => {
                    return Err(Error::Sync(
                        "This code is no longer valid. Show a new code on your other device."
                            .into(),
                    ));
                }
                Some(Ok(_)) => {}
                Some(Err(e)) => return Err(Error::Sync(format!("the pairing channel broke: {e}"))),
            }
        }
    })
    .await
    .map_err(|_| Error::Sync("The other device did not answer in time.".into()))??;
    let _ = ws.close(None).await;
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
    // Keep the address this device just reached the server with. The other
    // device's own address may not work from here (localhost on an emulator's
    // host, a name only its network knows).
    shared.server_url = api.base.clone();
    Ok(shared)
}
