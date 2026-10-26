// SPDX-License-Identifier: AGPL-3.0-or-later

//! `GET /v1/sync`: the live sync WebSocket (SYN-04).
//!
//! Each connection has a reader (this task) and a writer task. The writer
//! owns the socket's sending half and a queue fed by the reader, the hub
//! (live messages) and other connections (revocation). Catch-ups run in the
//! writer, so they are naturally ordered with the live messages that follow.

use std::collections::HashMap;
use std::sync::Arc;
use std::time::Duration;

use axum::extract::ws::{CloseFrame, Message, WebSocket, WebSocketUpgrade};
use axum::extract::{ConnectInfo, State};
use axum::http::HeaderMap;
use axum::response::Response;
use futures_util::stream::{SplitSink, SplitStream};
use futures_util::{SinkExt as _, StreamExt as _};
use inkstead_sync_proto::Message as _;
use inkstead_sync_proto::signing::auth_signing_bytes;
use inkstead_sync_proto::v1::{
    self as pb, ClientMsg, Entries, ErrorCode, ServerMsg, client_msg, server_msg,
};

use crate::api::{AppRef, client_ip};
use crate::hub::{ConnHandle, ConnId, Kill, Outbound};
use crate::metrics::Metrics;
use crate::session::{self, error, msg};
use crate::state::{self, AppState, MAX_FRAME_BYTES, RATE_AWARENESS, TokenKind};
use crate::util::{b64, now_ms, random_bytes, verify};

const HANDSHAKE_TIMEOUT: Duration = Duration::from_secs(10);
const IDLE_TIMEOUT: Duration = Duration::from_secs(90);
const MAX_AWARENESS_BYTES: usize = 256 * 1024;

type Sink = SplitSink<WebSocket, Message>;
type Stream = SplitStream<WebSocket>;

pub async fn handler(
    State(state): State<AppRef>,
    ConnectInfo(addr): ConnectInfo<std::net::SocketAddr>,
    headers: HeaderMap,
    ws: WebSocketUpgrade,
) -> Response {
    let ip = client_ip(&state, Some(addr), &headers);
    ws.max_frame_size(MAX_FRAME_BYTES as usize)
        .max_message_size(MAX_FRAME_BYTES as usize)
        .on_upgrade(move |socket| run(state, socket, ip))
}

fn encode(m: &ServerMsg) -> Message {
    Message::Binary(m.encode_to_vec().into())
}

async fn close(sink: &mut Sink, code: u16, reason: &str) {
    let _ = sink
        .send(Message::Close(Some(CloseFrame {
            code,
            reason: reason.into(),
        })))
        .await;
    let _ = sink.close().await;
}

struct Authed {
    device: Vec<u8>,
    person: Vec<u8>,
}

enum HandshakeError {
    Close(u16, &'static str),
}

async fn next_client_msg(stream: &mut Stream) -> Result<ClientMsg, HandshakeError> {
    loop {
        match stream.next().await {
            Some(Ok(Message::Binary(bytes))) => {
                return ClientMsg::decode(bytes.as_ref())
                    .map_err(|_| HandshakeError::Close(4000, "undecodable frame"));
            }
            Some(Ok(Message::Ping(_) | Message::Pong(_))) => continue,
            Some(Ok(Message::Text(_))) => {
                return Err(HandshakeError::Close(4000, "text frames are not used"));
            }
            _ => return Err(HandshakeError::Close(1000, "closed")),
        }
    }
}

async fn handshake(
    state: &AppState,
    sink: &mut Sink,
    stream: &mut Stream,
) -> Result<Authed, HandshakeError> {
    let hello = match next_client_msg(stream).await?.m {
        Some(client_msg::M::Hello(h)) => h,
        _ => return Err(HandshakeError::Close(4000, "expected Hello")),
    };
    if !hello
        .protocol_versions
        .contains(&inkstead_sync_proto::PROTOCOL_VERSION)
    {
        let _ = sink
            .send(encode(&error(
                ErrorCode::UnsupportedVersion,
                "this server speaks protocol 1",
                &[],
                0,
            )))
            .await;
        return Err(HandshakeError::Close(4000, "unsupported protocol version"));
    }
    let nonce = random_bytes::<32>().to_vec();
    let challenge = msg(server_msg::M::Ch(pb::Challenge {
        nonce: nonce.clone(),
        server_time_ms: now_ms(),
        protocol_version: inkstead_sync_proto::PROTOCOL_VERSION,
    }));
    sink.send(encode(&challenge))
        .await
        .map_err(|_| HandshakeError::Close(1000, "closed"))?;
    let auth = match next_client_msg(stream).await?.m {
        Some(client_msg::M::Auth(a)) => a,
        _ => return Err(HandshakeError::Close(4000, "expected Auth")),
    };
    let fail = |sink_msg: &'static str| HandshakeError::Close(4001, sink_msg);
    let signed = auth_signing_bytes(&nonce, &auth.device_pk, auth.time_ms, &auth.server_url);
    if auth.device_pk.len() != 32 || !verify(&auth.device_pk, &signed, &auth.signature) {
        Metrics::inc(&state.metrics.auth_failures_total);
        let _ = sink
            .send(encode(&error(
                ErrorCode::AuthFailed,
                "bad signature",
                &[],
                0,
            )))
            .await;
        return Err(fail("authentication failed"));
    }
    let device = match state.store.device(&auth.device_pk).await {
        Ok(Some(d)) => d,
        Ok(None) => {
            Metrics::inc(&state.metrics.auth_failures_total);
            let _ = sink
                .send(encode(&error(
                    ErrorCode::AuthFailed,
                    "unknown device",
                    &[],
                    0,
                )))
                .await;
            return Err(fail("unknown device"));
        }
        Err(_) => {
            let _ = sink
                .send(encode(&error(
                    ErrorCode::Unavailable,
                    "storage failed",
                    &[],
                    0,
                )))
                .await;
            return Err(HandshakeError::Close(1011, "storage failed"));
        }
    };
    if let Some(at) = device.revoked_at {
        let _ = sink
            .send(encode(&msg(server_msg::M::Revoked(pb::Revoked {
                revoked_at_ms: at,
            }))))
            .await;
        return Err(HandshakeError::Close(4003, "device revoked"));
    }
    let _ = state.store.touch_device(&device.device_pk, now_ms()).await;
    let (token, token_expires_ms) = state.auth.issue(
        TokenKind::Device,
        device.device_pk.clone(),
        device.person_id.clone(),
    );
    let welcome = msg(server_msg::M::Welcome(pb::Welcome {
        protocol_version: inkstead_sync_proto::PROTOCOL_VERSION,
        server_version: env!("CARGO_PKG_VERSION").into(),
        person_id: device.person_id.clone(),
        server_time_ms: now_ms(),
        token,
        token_expires_ms,
        limits: Some(state::limits()),
    }));
    sink.send(encode(&welcome))
        .await
        .map_err(|_| HandshakeError::Close(1000, "closed"))?;
    Ok(Authed {
        device: device.device_pk,
        person: device.person_id,
    })
}

async fn run(state: AppRef, socket: WebSocket, ip: String) {
    let (mut sink, mut stream) = socket.split();
    let authed =
        match tokio::time::timeout(HANDSHAKE_TIMEOUT, handshake(&state, &mut sink, &mut stream))
            .await
        {
            Ok(Ok(authed)) => authed,
            Ok(Err(HandshakeError::Close(code, reason))) => {
                tracing::debug!(%ip, code, reason, "sync handshake failed");
                close(&mut sink, code, reason).await;
                return;
            }
            Err(_) => {
                close(&mut sink, 4001, "handshake timeout").await;
                return;
            }
        };
    Metrics::inc(&state.metrics.connections_total);
    Metrics::inc(&state.metrics.connections_open);
    let (handle, rx, kill) = state
        .hub
        .register(authed.device.clone(), authed.person.clone());
    let writer = tokio::spawn(write_loop(state.clone(), sink, rx, kill.clone(), handle.id));
    read_loop(&state, &handle, &mut stream, &kill).await;
    kill.kill(1000);
    state.hub.unregister(handle.id);
    let _ = writer.await;
    let _ = state.store.touch_device(&authed.device, now_ms()).await;
    Metrics::dec(&state.metrics.connections_open);
}

async fn read_loop(state: &AppRef, conn: &ConnHandle, stream: &mut Stream, kill: &Kill) {
    loop {
        let frame = tokio::select! {
            _ = kill.wait() => return,
            frame = tokio::time::timeout(IDLE_TIMEOUT, stream.next()) => frame,
        };
        let bytes = match frame {
            Err(_) => {
                conn.send(Outbound::Close {
                    code: 4009,
                    reason: "idle",
                });
                return;
            }
            Ok(Some(Ok(Message::Binary(bytes)))) => bytes,
            Ok(Some(Ok(Message::Ping(_) | Message::Pong(_)))) => continue,
            Ok(Some(Ok(Message::Text(_)))) => {
                conn.send(Outbound::Close {
                    code: 4000,
                    reason: "text frames are not used",
                });
                return;
            }
            Ok(Some(Ok(Message::Close(_))) | Some(Err(_)) | None) => return,
        };
        let Ok(client) = ClientMsg::decode(bytes.as_ref()) else {
            conn.send(Outbound::Close {
                code: 4000,
                reason: "undecodable frame",
            });
            return;
        };
        handle_msg(state, conn, client).await;
    }
}

async fn handle_msg(state: &AppRef, conn: &ConnHandle, client: ClientMsg) {
    match client.m {
        Some(client_msg::M::Sub(sub)) => {
            if sub.space_id.len() != 16 {
                conn.send(Outbound::Msg(error(
                    ErrorCode::BadMessage,
                    "space_id must be 16 bytes",
                    &sub.space_id,
                    0,
                )));
                return;
            }
            let role = match state.store.space(&sub.space_id).await {
                Ok(Some(_)) => match state.store.member_role(&sub.space_id, &conn.person).await {
                    Ok(Some(role)) => role,
                    Ok(None) => {
                        conn.send(Outbound::Msg(error(
                            ErrorCode::Forbidden,
                            "not a member",
                            &sub.space_id,
                            0,
                        )));
                        return;
                    }
                    Err(_) => {
                        conn.send(Outbound::Msg(error(
                            ErrorCode::Unavailable,
                            "storage failed",
                            &sub.space_id,
                            0,
                        )));
                        return;
                    }
                },
                Ok(None) => {
                    conn.send(Outbound::Msg(error(
                        ErrorCode::NotFound,
                        "unknown space",
                        &sub.space_id,
                        0,
                    )));
                    return;
                }
                Err(_) => {
                    conn.send(Outbound::Msg(error(
                        ErrorCode::Unavailable,
                        "storage failed",
                        &sub.space_id,
                        0,
                    )));
                    return;
                }
            };
            // Register first, then queue the catch-up: everything stored
            // after registration also arrives live, and the writer drops
            // what the catch-up already covered.
            state.hub.subscribe(conn.id, &sub.space_id);
            conn.send(Outbound::CatchUp {
                space: sub.space_id,
                since: sub.since_seq,
                role,
            });
        }
        Some(client_msg::M::Unsub(unsub)) => {
            state.hub.unsubscribe(conn.id, &unsub.space_id);
            conn.send(Outbound::Unsubscribed(unsub.space_id));
        }
        Some(client_msg::M::Push(push)) => {
            let Some(env) = push.env else {
                conn.send(Outbound::Msg(error(
                    ErrorCode::BadMessage,
                    "Push without envelope",
                    &[],
                    0,
                )));
                return;
            };
            spawn_push(state, conn, vec![env]);
        }
        Some(client_msg::M::Bundle(bundle)) => {
            if bundle.encoded_len() > state::MAX_BUNDLE_BYTES as usize {
                conn.send(Outbound::Msg(error(
                    ErrorCode::TooLarge,
                    "bundle over 4 MiB",
                    &[],
                    0,
                )));
                return;
            }
            spawn_push(state, conn, bundle.envs);
        }
        Some(client_msg::M::Aw(aw)) => {
            if !state.hub.is_subscribed(conn.id, &aw.space_id)
                || aw.data.len() > MAX_AWARENESS_BYTES
            {
                Metrics::inc(&state.metrics.awareness_dropped_total);
                return;
            }
            let key = format!("aw:{}:{}", b64(&conn.device), b64(&aw.space_id));
            if state.limiter.check(&key, RATE_AWARENESS).is_err() {
                Metrics::inc(&state.metrics.awareness_dropped_total);
                return;
            }
            let out = msg(server_msg::M::Aw(pb::Awareness {
                space_id: aw.space_id.clone(),
                sender_device: conn.device.clone(),
                data: aw.data,
            }));
            state.hub.forward_awareness(&aw.space_id, out, conn.id);
        }
        Some(client_msg::M::Snap(put)) => {
            let state = state.clone();
            let conn = conn.clone();
            tokio::spawn(async move {
                let reply = session::snapshot(&state, &conn.device, &conn.person, put).await;
                conn.send(Outbound::Msg(reply));
            });
        }
        Some(client_msg::M::Ping(ping)) => {
            conn.send(Outbound::Msg(msg(server_msg::M::Pong(pb::Pong {
                time_ms: ping.time_ms,
                server_time_ms: now_ms(),
            }))));
        }
        Some(client_msg::M::Hello(_) | client_msg::M::Auth(_)) => {
            conn.send(Outbound::Msg(error(
                ErrorCode::BadMessage,
                "already authenticated",
                &[],
                0,
            )));
        }
        None => conn.send(Outbound::Msg(error(
            ErrorCode::BadMessage,
            "empty message",
            &[],
            0,
        ))),
    }
}

/// Stores pushes without blocking the reader; replies go through the queue.
fn spawn_push(state: &AppRef, conn: &ConnHandle, envs: Vec<pb::Envelope>) {
    let state = state.clone();
    let conn = conn.clone();
    tokio::spawn(async move {
        let replies = session::push(&state, &conn.device, &conn.person, envs, Some(conn.id)).await;
        for reply in replies {
            conn.send(Outbound::Msg(reply));
        }
    });
}

struct Sub {
    caught_up: bool,
    last_sent: u64,
}

async fn write_loop(
    state: AppRef,
    mut sink: Sink,
    mut rx: tokio::sync::mpsc::Receiver<Outbound>,
    kill: Arc<Kill>,
    conn_id: ConnId,
) {
    let mut subs: HashMap<Vec<u8>, Sub> = HashMap::new();
    loop {
        let out = tokio::select! {
            biased;
            code = kill.wait() => {
                let reason = match code {
                    4003 => "device revoked",
                    4008 => "too far behind; resume from last_seq",
                    1012 => "server restarting",
                    _ => "",
                };
                close(&mut sink, code, reason).await;
                return;
            }
            out = rx.recv() => out,
        };
        let Some(out) = out else {
            close(&mut sink, 1000, "").await;
            return;
        };
        let ok = match out {
            Outbound::Msg(m) => sink.send(encode(&m)).await.is_ok(),
            Outbound::Live { space, env } => match subs.get_mut(&space) {
                Some(sub) if sub.caught_up && env.seq > sub.last_sent => {
                    sub.last_sent = env.seq;
                    let batch = Entries {
                        space_id: space,
                        entries: vec![(*env).clone()],
                        through_seq: env.seq,
                    };
                    sink.send(encode(&msg(server_msg::M::Entries(batch))))
                        .await
                        .is_ok()
                }
                _ => true,
            },
            Outbound::CatchUp { space, since, role } => {
                subs.insert(
                    space.clone(),
                    Sub {
                        caught_up: false,
                        last_sent: since,
                    },
                );
                send_catch_up(&state, &mut sink, &mut subs, conn_id, space, since, role).await
            }
            Outbound::Unsubscribed(space) => {
                subs.remove(&space);
                true
            }
            Outbound::Close { code, reason } => {
                close(&mut sink, code, reason).await;
                kill.kill(code);
                return;
            }
        };
        if !ok {
            kill.kill(1000);
            return;
        }
    }
}

async fn send_catch_up(
    state: &AppState,
    sink: &mut Sink,
    subs: &mut HashMap<Vec<u8>, Sub>,
    conn_id: ConnId,
    space: Vec<u8>,
    since: u64,
    role: i32,
) -> bool {
    let mut reader = session::CatchUpReader::new(space.clone(), since);
    loop {
        match reader.next(state).await {
            Ok(Some(batch)) => {
                if sink
                    .send(encode(&msg(server_msg::M::Entries(batch))))
                    .await
                    .is_err()
                {
                    return false;
                }
            }
            Ok(None) => break,
            Err(err) => {
                tracing::error!("catch-up failed: {err}");
                subs.remove(&space);
                state.hub.unsubscribe(conn_id, &space);
                return sink
                    .send(encode(&error(
                        ErrorCode::Unavailable,
                        "catch-up failed; subscribe again",
                        &space,
                        0,
                    )))
                    .await
                    .is_ok();
            }
        }
    }
    if let Some(sub) = subs.get_mut(&space) {
        sub.caught_up = true;
        sub.last_sent = reader.through;
    }
    let key_epoch = match state.store.space(&space).await {
        Ok(Some(s)) => s.key_epoch,
        _ => 0,
    };
    let info = msg(server_msg::M::Space(pb::SpaceInfo {
        space_id: space,
        head_seq: reader.through,
        key_epoch,
        live: true,
        role,
    }));
    sink.send(encode(&info)).await.is_ok()
}
