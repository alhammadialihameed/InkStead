// SPDX-License-Identifier: AGPL-3.0-or-later

//! `GET /v1/pair/{pairId}`: a rendezvous that relays encrypted frames
//! between the device showing a pairing code and the new device (SYN-06).
//! The server never reads the frames. A slot lives 5 minutes, takes one
//! joiner, and its id can't be used again.

use std::collections::HashMap;
use std::net::SocketAddr;
use std::sync::Mutex;
use std::time::Duration;

use axum::body::Bytes;
use axum::extract::ws::{CloseFrame, Message, WebSocket, WebSocketUpgrade};
use axum::extract::{ConnectInfo, Path, Query, State};
use axum::http::HeaderMap;
use axum::response::{IntoResponse, Response};
use futures_util::{SinkExt as _, StreamExt as _};
use serde::Deserialize;
use tokio::sync::mpsc;
use tokio::time::Instant;

use crate::api::{AppRef, client_ip, decode};
use crate::metrics::Metrics;
use crate::state::{ApiError, AppState, RATE_PAIR, TokenKind};

const SLOT_LIFETIME: Duration = Duration::from_secs(5 * 60);
const MAX_FRAME: usize = 64 * 1024;
const MAX_FRAMES: u32 = 64;

#[derive(Debug)]
enum PairOut {
    Frame(Bytes),
    Event(&'static str),
    Close,
}

struct Slot {
    expires: Instant,
    to_offer: mpsc::Sender<PairOut>,
    to_join: Option<mpsc::Sender<PairOut>>,
}

#[derive(Default)]
pub struct PairRegistry {
    slots: Mutex<HashMap<Vec<u8>, Slot>>,
    /// Ids that were used, with the time they may be forgotten.
    burned: Mutex<HashMap<Vec<u8>, Instant>>,
}

#[derive(Clone, Copy, PartialEq, Eq)]
enum Side {
    Offer,
    Join,
}

impl PairRegistry {
    fn is_burned(&self, id: &[u8]) -> bool {
        self.burned.lock().expect("pair lock").contains_key(id)
    }

    fn burn(&self, id: &[u8]) {
        self.slots.lock().expect("pair lock").remove(id);
        self.burned
            .lock()
            .expect("pair lock")
            .insert(id.to_vec(), Instant::now() + SLOT_LIFETIME * 2);
    }

    fn peer(&self, id: &[u8], side: Side) -> Option<mpsc::Sender<PairOut>> {
        let slots = self.slots.lock().expect("pair lock");
        let slot = slots.get(id)?;
        match side {
            Side::Offer => slot.to_join.clone(),
            Side::Join => Some(slot.to_offer.clone()),
        }
    }

    pub fn cleanup(&self) {
        let now = Instant::now();
        self.burned
            .lock()
            .expect("pair lock")
            .retain(|_, until| *until > now);
    }
}

#[derive(Deserialize)]
pub struct PairQuery {
    role: Option<String>,
    token: Option<String>,
}

pub async fn handler(
    State(state): State<AppRef>,
    ConnectInfo(addr): ConnectInfo<SocketAddr>,
    headers: HeaderMap,
    Path(pair_id): Path<String>,
    Query(query): Query<PairQuery>,
    ws: WebSocketUpgrade,
) -> Result<Response, ApiError> {
    let id = decode(&pair_id, 16, "pair id")?;
    let side = match query.role.as_deref() {
        Some("offer") => Side::Offer,
        Some("join") => Side::Join,
        _ => return Err(ApiError::bad_request("role must be offer or join")),
    };
    match side {
        Side::Offer => {
            let token = match &query.token {
                Some(t) => state
                    .auth
                    .lookup(t)
                    .ok_or_else(|| ApiError::unauthorized("unknown or expired token"))?,
                None => state.authenticate(&headers)?,
            };
            if token.kind != TokenKind::Device {
                return Err(ApiError::forbidden("this needs a device token"));
            }
            state.rate(
                &format!("pair:{}", client_ip(&state, Some(addr), &headers)),
                RATE_PAIR,
            )?;
            if state.pairs.is_burned(&id)
                || state
                    .pairs
                    .slots
                    .lock()
                    .expect("pair lock")
                    .contains_key(&id)
            {
                return Err(ApiError::conflict("this pairing id is in use or was used"));
            }
        }
        Side::Join => {
            state.rate(
                &format!("pair:{}", client_ip(&state, Some(addr), &headers)),
                RATE_PAIR,
            )?;
            let slots = state.pairs.slots.lock().expect("pair lock");
            match slots.get(&id) {
                Some(slot) if slot.to_join.is_none() && slot.expires > Instant::now() => {}
                _ => return Err(ApiError::not_found("this code is no longer valid")),
            }
        }
    }
    Ok(ws
        .max_frame_size(MAX_FRAME)
        .max_message_size(MAX_FRAME)
        .on_upgrade(move |socket| run(state, socket, id, side))
        .into_response())
}

async fn close(socket: &mut WebSocket, code: u16, reason: &'static str) {
    let _ = socket
        .send(Message::Close(Some(CloseFrame {
            code,
            reason: reason.into(),
        })))
        .await;
}

fn event(name: &'static str) -> Message {
    Message::Text(format!("{{\"event\":\"{name}\"}}").into())
}

async fn run(state: AppRef, mut socket: WebSocket, id: Vec<u8>, side: Side) {
    let (tx, mut rx) = mpsc::channel::<PairOut>(MAX_FRAMES as usize + 8);
    let registered: Result<Instant, (u16, &'static str)> = {
        let mut slots = state.pairs.slots.lock().expect("pair lock");
        match side {
            Side::Offer => {
                if slots.contains_key(&id) || state.pairs.is_burned(&id) {
                    Err((4409, "pairing id in use"))
                } else {
                    let expires = Instant::now() + SLOT_LIFETIME;
                    slots.insert(
                        id.clone(),
                        Slot {
                            expires,
                            to_offer: tx,
                            to_join: None,
                        },
                    );
                    Metrics::inc(&state.metrics.pair_slots_total);
                    Ok(expires)
                }
            }
            Side::Join => match slots.get_mut(&id) {
                Some(slot) if slot.to_join.is_none() => {
                    slot.to_join = Some(tx);
                    let _ = slot.to_offer.try_send(PairOut::Event("peer_joined"));
                    Ok(slot.expires)
                }
                _ => Err((4404, "this code is no longer valid")),
            },
        }
    };
    let expires = match registered {
        Ok(expires) => expires,
        Err((code, reason)) => {
            close(&mut socket, code, reason).await;
            return;
        }
    };
    if side == Side::Join {
        let _ = socket.send(event("peer_joined")).await;
    }
    relay(&state, &mut socket, &mut rx, &id, side, expires).await;
    // Either side leaving ends the slot for good.
    if let Some(peer) = state.pairs.peer(&id, side) {
        let _ = peer.try_send(PairOut::Event("peer_left"));
        let _ = peer.try_send(PairOut::Close);
    }
    state.pairs.burn(&id);
    let _ = socket.close().await;
}

async fn relay(
    state: &AppState,
    socket: &mut WebSocket,
    rx: &mut mpsc::Receiver<PairOut>,
    id: &[u8],
    side: Side,
    expires: Instant,
) {
    let mut sent = 0u32;
    loop {
        tokio::select! {
            _ = tokio::time::sleep_until(expires) => {
                let _ = socket.send(event("expired")).await;
                close(socket, 4410, "pairing code expired").await;
                return;
            }
            out = rx.recv() => match out {
                Some(PairOut::Frame(bytes)) => {
                    if socket.send(Message::Binary(bytes)).await.is_err() {
                        return;
                    }
                }
                Some(PairOut::Event(name)) => {
                    if socket.send(event(name)).await.is_err() {
                        return;
                    }
                }
                Some(PairOut::Close) | None => {
                    close(socket, 1000, "").await;
                    return;
                }
            },
            frame = socket.next() => match frame {
                Some(Ok(Message::Binary(bytes))) => {
                    sent += 1;
                    if sent > MAX_FRAMES || bytes.len() > MAX_FRAME {
                        close(socket, 1009, "too many or too large frames").await;
                        return;
                    }
                    // Frames sent before the peer is there are dropped; the
                    // joiner speaks first, after peer_joined.
                    if let Some(peer) = state.pairs.peer(id, side) {
                        let _ = peer.try_send(PairOut::Frame(bytes));
                    }
                }
                Some(Ok(Message::Ping(_) | Message::Pong(_))) => {}
                Some(Ok(Message::Text(_))) => {
                    close(socket, 4000, "text frames are not used").await;
                    return;
                }
                _ => return,
            },
        }
    }
}
