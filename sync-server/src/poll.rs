// SPDX-License-Identifier: AGPL-3.0-or-later

//! `POST /v1/sync/poll`: long polling for networks that block WebSockets.

use std::time::Duration;

use axum::body::Bytes;
use axum::extract::State;
use axum::http::{HeaderMap, header};
use axum::response::IntoResponse;
use futures_util::FutureExt as _;
use inkstead_sync_proto::Message as _;
use inkstead_sync_proto::v1::{
    self as pb, ErrorCode, PollRequest, PollResponse, ServerMsg, client_msg, server_msg,
};

use crate::api::AppRef;
use crate::session::{self, CatchUpReader, error, msg};
use crate::state::{ApiError, AppState, RATE_AWARENESS};
use crate::util::{b64, now_ms};

const MAX_WAIT: Duration = Duration::from_millis(25_000);
/// Roughly how many bytes of entries one response carries.
const RESPONSE_BUDGET: usize = 2 * 1024 * 1024;

pub async fn handler(
    State(state): State<AppRef>,
    headers: HeaderMap,
    body: Bytes,
) -> Result<impl IntoResponse, ApiError> {
    let token = state.authenticate_device(&headers)?;
    let request = PollRequest::decode(body.as_ref())
        .map_err(|_| ApiError::bad_request("body is not a PollRequest"))?;
    let (device, person) = (token.public_key, token.person);
    let mut out: Vec<ServerMsg> = Vec::new();
    let mut subs: Vec<(Vec<u8>, u64, i32)> = Vec::new();
    for client in request.msgs {
        match client.m {
            Some(client_msg::M::Push(push)) => {
                if let Some(env) = push.env {
                    out.extend(session::push(&state, &device, &person, vec![env], None).await);
                }
            }
            Some(client_msg::M::Bundle(bundle)) => {
                out.extend(session::push(&state, &device, &person, bundle.envs, None).await);
            }
            Some(client_msg::M::Snap(put)) => {
                out.push(session::snapshot(&state, &device, &person, put).await)
            }
            Some(client_msg::M::Aw(aw)) => {
                let key = format!("aw:{}:{}", b64(&device), b64(&aw.space_id));
                let member = matches!(
                    state.store.member_role(&aw.space_id, &person).await,
                    Ok(Some(_))
                );
                if member && state.limiter.check(&key, RATE_AWARENESS).is_ok() {
                    let fwd = msg(server_msg::M::Aw(pb::Awareness {
                        space_id: aw.space_id.clone(),
                        sender_device: device.clone(),
                        data: aw.data,
                    }));
                    state.hub.forward_awareness(&aw.space_id, fwd, 0);
                }
            }
            Some(client_msg::M::Ping(ping)) => out.push(msg(server_msg::M::Pong(pb::Pong {
                time_ms: ping.time_ms,
                server_time_ms: now_ms(),
            }))),
            Some(client_msg::M::Sub(sub)) => match state.role(&sub.space_id, &person).await {
                Ok(role) => subs.push((sub.space_id, sub.since_seq, role)),
                Err(e) => {
                    let code = if e.status == axum::http::StatusCode::NOT_FOUND {
                        ErrorCode::NotFound
                    } else {
                        ErrorCode::Forbidden
                    };
                    out.push(error(code, e.message, &sub.space_id, 0));
                }
            },
            Some(client_msg::M::Unsub(_)) => {}
            Some(client_msg::M::Hello(_) | client_msg::M::Auth(_)) | None => {
                out.push(error(
                    ErrorCode::BadMessage,
                    "not used with polling",
                    &[],
                    0,
                ));
            }
        }
    }
    if !subs.is_empty() {
        // Watch before reading, so nothing stored in between is missed.
        let mut watches: Vec<_> = subs
            .iter()
            .map(|(s, since, _)| state.hub.watch_head(s, *since))
            .collect();
        let before = out.len();
        let found = read_subs(&state, &subs, &mut out).await;
        let wait = Duration::from_millis(u64::from(request.wait_ms)).min(MAX_WAIT);
        if !found && before == 0 && !wait.is_zero() {
            let changed =
                futures_util::future::select_all(watches.iter_mut().map(|w| w.changed().boxed()));
            if tokio::time::timeout(wait, changed).await.is_ok() {
                out.truncate(before);
                read_subs(&state, &subs, &mut out).await;
            }
        }
    }
    let body = PollResponse { msgs: out }.encode_to_vec();
    Ok(([(header::CONTENT_TYPE, "application/x-protobuf")], body))
}

/// Reads entries for each subscription. Returns whether anything new was found.
async fn read_subs(
    state: &AppState,
    subs: &[(Vec<u8>, u64, i32)],
    out: &mut Vec<ServerMsg>,
) -> bool {
    let mut found = false;
    let mut spent = 0usize;
    for (space, since, role) in subs {
        let mut reader = CatchUpReader::new(space.clone(), *since);
        while spent < RESPONSE_BUDGET {
            match reader.next(state).await {
                Ok(Some(batch)) => {
                    spent += batch
                        .entries
                        .iter()
                        .map(|e| e.ciphertext.len() + 160)
                        .sum::<usize>();
                    found |= !batch.entries.is_empty() || batch.through_seq > *since;
                    out.push(msg(server_msg::M::Entries(batch)));
                }
                Ok(None) => break,
                Err(_) => {
                    out.push(error(ErrorCode::Unavailable, "storage failed", space, 0));
                    break;
                }
            }
        }
        let key_epoch = state
            .store
            .space(space)
            .await
            .ok()
            .flatten()
            .map(|s| s.key_epoch)
            .unwrap_or(0);
        out.push(msg(server_msg::M::Space(pb::SpaceInfo {
            space_id: space.clone(),
            head_seq: reader.through,
            key_epoch,
            live: reader.complete,
            role: *role,
        })));
    }
    found
}
