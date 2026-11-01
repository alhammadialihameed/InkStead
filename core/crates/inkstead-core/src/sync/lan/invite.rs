// SPDX-License-Identifier: GPL-3.0-or-later

//! Joining another person's library over the LAN, without a server
//! (`docs/collaboration.md` 3.3).
//!
//! The invite link has `s=lan` and the inviting device's addresses. The
//! person who joins connects to one of them, sends `J` and the invite id,
//! and runs `Noise_NNpsk0_25519_ChaChaPoly_BLAKE2s` with a key from the
//! invite secret as the PSK and `inkstead-lan-join-v1 ‖ invite id` as the
//! prologue: only someone with the link gets through. Inside, the join
//! request as JSON; the inviting device says it waits, its user compares
//! the 6 digits and says yes or no, and the answer carries the library's
//! keys sealed for the new device and the members.

use std::collections::VecDeque;
use std::sync::Arc;
use std::time::Duration;

use serde_json::{Value, json};
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::TcpStream;

use super::lan_err;
use super::wire::{self, Channel, PAIR_PATTERN, spawn_reader};
use crate::error::{Error, Result};
use crate::sync::collab;
use crate::sync::engine::Engine;

/// The byte that starts a join connection.
pub(crate) const KIND_JOIN: u8 = b'J';
/// How long a request may wait for its yes.
const REQUEST_TIME: Duration = Duration::from_secs(600);

fn prologue(invite_id: &[u8]) -> Vec<u8> {
    let mut p = b"inkstead-lan-join-v1".to_vec();
    p.extend_from_slice(invite_id);
    p
}

/// The PSK of a join connection.
pub(crate) fn channel_key(secret: &[u8; 32]) -> [u8; 32] {
    blake3::derive_key("inkstead invite lan v1", secret)
}

fn builder<'a>(psk: &'a [u8; 32], prologue: &'a [u8]) -> Result<snow::Builder<'a>> {
    snow::Builder::new(PAIR_PATTERN.parse().map_err(lan_err)?)
        .psk(0, psk)
        .map_err(lan_err)?
        .prologue(prologue)
        .map_err(lan_err)
}

/// The inviting side: answers a join connection for an open invite of
/// this library and waits for the user's yes or no.
/// `stop` ends the wait when LAN sync stops (the app went to the
/// background): the other person hears the connection is gone.
pub(crate) async fn respond(
    engine: &Arc<Engine>,
    mut stream: TcpStream,
    mut stop: tokio::sync::watch::Receiver<bool>,
) -> Result<()> {
    let mut invite_id = [0u8; 16];
    tokio::time::timeout(Duration::from_secs(10), stream.read_exact(&mut invite_id))
        .await
        .map_err(|_| lan_err("no invite"))?
        .map_err(lan_err)?;
    let invite = collab::open_lan_invite(engine, &invite_id)
        .ok_or_else(|| lan_err("no such invite is open"))?;
    let psk = channel_key(&invite.secret);
    let p = prologue(&invite_id);
    let hs = builder(&psk, &p)?.build_responder().map_err(lan_err)?;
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
    let request: Value =
        serde_json::from_slice(&first).map_err(|_| lan_err("unreadable request"))?;
    let (waiting, answer) = match collab::lan_request(engine, &invite_id, &invite, &request) {
        Ok(w) => w,
        Err(e) => {
            let _ = chan
                .send(json!({"v": 1, "accept": false}).to_string().as_bytes())
                .await;
            return Err(e);
        }
    };
    let hello =
        json!({"v": 1, "wait": true, "role": invite.role.as_str(), "name": waiting.library_name});
    if let Err(e) = chan.send(hello.to_string().as_bytes()).await {
        collab::drop_lan_request(engine, &waiting.request_id);
        return Err(e);
    }
    // The answer, unless the other person leaves or time runs out.
    let decided = tokio::select! {
        a = answer => a.ok(),
        _ = frames.recv() => None,
        _ = tokio::time::sleep(REQUEST_TIME) => None,
        _ = stop.changed() => None,
    };
    let Some((accept, reply)) = decided else {
        collab::drop_lan_request(engine, &waiting.request_id);
        return Ok(());
    };
    let result = async {
        let body = if accept {
            collab::accept_lan(engine, &waiting)?
        } else {
            json!({"v": 1, "accept": false})
        };
        chan.send(body.to_string().as_bytes()).await
    }
    .await;
    collab::drop_lan_request(engine, &waiting.request_id);
    let failed = result.as_ref().err().map(|e| Error::Sync(e.to_string()));
    let _ = reply.send(result);
    if let Some(e) = failed {
        return Err(e);
    }
    // Give the answer time to leave before the socket closes.
    tokio::time::sleep(Duration::from_millis(200)).await;
    Ok(())
}

/// The joining side: a request sent, waiting for the answer.
pub(crate) struct LanInviteJoin {
    chan: Channel,
    frames: tokio::sync::mpsc::Receiver<Vec<u8>>,
    pending: VecDeque<Vec<u8>>,
    /// The address that answered, tried first after joining.
    pub address: String,
}

/// Tries each address of the link, sends the request and returns the
/// inviting device's first reply (`{"wait": true, "role", "name"}`).
pub(crate) async fn start(
    addresses: &[String],
    invite_id: &[u8; 16],
    secret: &[u8; 32],
    request: &Value,
) -> Result<(LanInviteJoin, Value)> {
    if addresses.is_empty() {
        return Err(Error::InvalidArgument(
            "This invite names no device to connect to; ask for a new one.".into(),
        ));
    }
    let psk = channel_key(secret);
    let p = prologue(invite_id);
    let mut last_error = Error::Sync(
        "No device answered for this invite. Is the person who invited you on this network, with Inkstead open? The invite may also have expired or been used."
            .into(),
    );
    for address in addresses {
        let connect = tokio::time::timeout(Duration::from_secs(3), TcpStream::connect(address));
        let Ok(Ok(mut stream)) = connect.await else {
            continue;
        };
        let _ = stream.set_nodelay(true);
        let mut opening = vec![KIND_JOIN];
        opening.extend_from_slice(invite_id);
        if stream.write_all(&opening).await.is_err() {
            continue;
        }
        let hs = builder(&psk, &p)?.build_initiator().map_err(lan_err)?;
        let Ok(Ok(hs)) =
            tokio::time::timeout(Duration::from_secs(10), wire::handshake(&mut stream, hs)).await
        else {
            continue;
        };
        let (reader, writer) = stream.into_split();
        let mut join = LanInviteJoin {
            chan: Channel::new(hs.into_transport_mode().map_err(lan_err)?, writer),
            frames: spawn_reader(reader),
            pending: VecDeque::new(),
            address: address.clone(),
        };
        join.chan.send(request.to_string().as_bytes()).await?;
        match tokio::time::timeout(Duration::from_secs(15), join.next()).await {
            Ok(Ok(first)) if first["wait"].as_bool() == Some(true) => return Ok((join, first)),
            Ok(Ok(_)) => {
                return Err(Error::Sync(
                    "The other device did not take this request; ask for a new invite.".into(),
                ));
            }
            Ok(Err(e)) => last_error = e,
            Err(_) => {}
        }
    }
    Err(last_error)
}

impl LanInviteJoin {
    /// The next message from the inviting device. Safe to cancel: nothing
    /// is lost when a timeout ends the wait.
    pub(crate) async fn next(&mut self) -> Result<Value> {
        let m = wire::next_message(&mut self.chan, &mut self.frames, &mut self.pending)
            .await
            .map_err(|_| {
                Error::Sync(
                    "The connection to the inviting device was lost; open the invite again.".into(),
                )
            })?;
        serde_json::from_slice(&m).map_err(|_| lan_err("unreadable answer"))
    }
}
