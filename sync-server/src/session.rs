// SPDX-License-Identifier: AGPL-3.0-or-later

//! Sync logic shared by the WebSocket and the long polling transport:
//! checking envelopes, storing pushes and snapshots, reading catch-ups.

use inkstead_sync_proto::signing::envelope_signing_bytes;
use inkstead_sync_proto::v1::{
    self as pb, Ack, Entries, Envelope, ErrorCode, Kind, ServerMsg, server_msg,
};

use crate::hub::ConnId;
use crate::metrics::Metrics;
use crate::state::{AppState, ENTRIES_BATCH_BYTES, MAX_MESSAGE_BYTES, RATE_PUSH};
use crate::store::{AppendError, NewMessage, SnapshotError, StoreError};
use crate::util::{b64, now_ms, verify};

pub fn msg(m: server_msg::M) -> ServerMsg {
    ServerMsg { m: Some(m) }
}

pub fn error(
    code: ErrorCode,
    message: impl Into<String>,
    space_id: &[u8],
    client_msg_id: u64,
) -> ServerMsg {
    msg(server_msg::M::Err(pb::Error {
        code: code as i32,
        message: message.into(),
        space_id: space_id.to_vec(),
        client_msg_id,
        retry_after_ms: 0,
    }))
}

/// Checks an envelope sent by `device`.
pub fn check_envelope(
    env: &Envelope,
    device: &[u8],
    kinds: &[Kind],
) -> Result<(), (ErrorCode, &'static str)> {
    use ErrorCode::*;
    if env.seq != 0 {
        return Err((BadMessage, "seq must be 0"));
    }
    if env.space_id.len() != 16
        || env.doc_tag.len() != 16
        || env.nonce.len() != 24
        || env.signature.len() != 64
    {
        return Err((BadMessage, "wrong field size"));
    }
    if env.sender_device != device {
        return Err((BadMessage, "sender_device is not the authenticated device"));
    }
    if env.client_msg_id == 0 {
        return Err((BadMessage, "client_msg_id starts at 1"));
    }
    if !kinds.iter().any(|k| *k as i32 == env.kind) {
        return Err((BadMessage, "kind not allowed here"));
    }
    if env.ciphertext.len() > MAX_MESSAGE_BYTES as usize {
        return Err((TooLarge, "message too large; split it"));
    }
    if !verify(
        &env.sender_device,
        &envelope_signing_bytes(env),
        &env.signature,
    ) {
        return Err((BadSignature, "bad envelope signature"));
    }
    Ok(())
}

pub const PUSH_KINDS: &[Kind] = &[Kind::Update, Kind::Checkpoint, Kind::Membership];

/// Checks, stores and answers pushed envelopes. Returns the replies (acks
/// and errors) in order.
pub async fn push(
    state: &AppState,
    device: &[u8],
    person: &[u8],
    envs: Vec<Envelope>,
    origin: Option<ConnId>,
) -> Vec<ServerMsg> {
    let mut replies = Vec::new();
    let mut accepted = Vec::new();
    let now = now_ms();
    let rate_key = format!("push:{}", b64(device));
    for env in envs {
        if let Err((code, text)) = check_envelope(&env, device, PUSH_KINDS) {
            Metrics::inc(&state.metrics.messages_rejected_total);
            replies.push(error(code, text, &env.space_id, env.client_msg_id));
            continue;
        }
        if let Err(wait) = state.limiter.check(&rate_key, RATE_PUSH) {
            let mut reply = error(
                ErrorCode::RateLimited,
                "too many messages",
                &env.space_id,
                env.client_msg_id,
            );
            if let Some(server_msg::M::Err(e)) = &mut reply.m {
                e.retry_after_ms = wait.as_millis().min(u32::MAX as u128) as u32;
            }
            replies.push(reply);
            continue;
        }
        accepted.push(NewMessage {
            env,
            person_id: person.to_vec(),
            created_at: now,
        });
    }
    if accepted.is_empty() {
        return replies;
    }
    let keys: Vec<(Vec<u8>, u64)> = accepted
        .iter()
        .map(|m| (m.env.space_id.clone(), m.env.client_msg_id))
        .collect();
    let results = state.committer.submit(accepted, origin).await;
    let limit = state.cfg.max_space_bytes;
    let mut quota_noted: Vec<Vec<u8>> = Vec::new();
    for ((space_id, client_msg_id), result) in keys.into_iter().zip(results) {
        match result {
            Ok(appended) => {
                replies.push(msg(server_msg::M::Ack(Ack {
                    space_id: space_id.clone(),
                    client_msg_id,
                    seq: appended.seq,
                })));
                if limit > 0
                    && appended.bytes_used * 10 >= limit * 8
                    && !quota_noted.contains(&space_id)
                {
                    replies.push(msg(server_msg::M::Quota(pb::Quota {
                        space_id: space_id.clone(),
                        bytes_used: appended.bytes_used,
                        bytes_limit: limit,
                    })));
                    quota_noted.push(space_id);
                }
            }
            Err(err) => {
                let (code, text) = match err {
                    AppendError::NotFound => (ErrorCode::NotFound, "unknown space"),
                    AppendError::Forbidden => {
                        (ErrorCode::Forbidden, "no write permission in this space")
                    }
                    AppendError::StaleEpoch => {
                        (ErrorCode::StaleEpoch, "use the space's current key epoch")
                    }
                    AppendError::Quota => (ErrorCode::Quota, "the space is full"),
                    AppendError::Unavailable => {
                        (ErrorCode::Unavailable, "storage failed; retry later")
                    }
                };
                replies.push(error(code, text, &space_id, client_msg_id));
            }
        }
    }
    replies
}

/// Stores a snapshot and returns the reply.
pub async fn snapshot(
    state: &AppState,
    device: &[u8],
    person: &[u8],
    put: pb::SnapshotPut,
) -> ServerMsg {
    let Some(env) = put.env else {
        return error(
            ErrorCode::BadMessage,
            "SnapshotPut without envelope",
            &[],
            0,
        );
    };
    if let Err((code, text)) = check_envelope(&env, device, &[Kind::Snapshot]) {
        return error(code, text, &env.space_id, env.client_msg_id);
    }
    let (space_id, client_msg_id) = (env.space_id.clone(), env.client_msg_id);
    match state
        .store
        .put_snapshot(person, put.upto_seq, env, now_ms())
        .await
    {
        Ok(()) => {
            Metrics::inc(&state.metrics.snapshots_stored_total);
            msg(server_msg::M::Ack(Ack {
                space_id,
                client_msg_id,
                seq: put.upto_seq,
            }))
        }
        Err(err) => {
            let (code, text) = match err {
                SnapshotError::NotFound => (ErrorCode::NotFound, "unknown space"),
                SnapshotError::Forbidden => {
                    (ErrorCode::Forbidden, "no write permission in this space")
                }
                SnapshotError::Stale => (
                    ErrorCode::SnapshotStale,
                    "a newer snapshot exists or upto_seq is past the head",
                ),
                SnapshotError::Unavailable => {
                    (ErrorCode::Unavailable, "storage failed; retry later")
                }
            };
            error(code, text, &space_id, client_msg_id)
        }
    }
}

/// Reads a catch-up for one space in `Entries` batches: first the
/// snapshots of documents compacted past `since`, then the log.
pub struct CatchUpReader {
    space_id: Vec<u8>,
    /// The device has everything up to here once the last batch returned
    /// by [`CatchUpReader::next`] is applied.
    pub through: u64,
    snapshots_done: bool,
    /// Everything up to the head has been returned.
    pub complete: bool,
}

impl CatchUpReader {
    pub fn new(space_id: Vec<u8>, since: u64) -> CatchUpReader {
        CatchUpReader {
            space_id,
            through: since,
            snapshots_done: false,
            complete: false,
        }
    }

    pub async fn next(&mut self, state: &AppState) -> Result<Option<Entries>, StoreError> {
        if self.complete {
            return Ok(None);
        }
        if !self.snapshots_done {
            self.snapshots_done = true;
            let snapshots = state
                .store
                .snapshots_since(&self.space_id, self.through)
                .await?;
            if !snapshots.is_empty() {
                return Ok(Some(Entries {
                    space_id: self.space_id.clone(),
                    entries: snapshots,
                    through_seq: self.through,
                }));
            }
        }
        loop {
            let page = state
                .store
                .read_log(&self.space_id, self.through, ENTRIES_BATCH_BYTES)
                .await?;
            let last = page.entries.last().map(|e| e.seq).unwrap_or(self.through);
            let through = if page.more {
                last
            } else {
                last.max(page.head_seq)
            };
            if !page.more {
                self.complete = true;
            }
            let advanced = through > self.through;
            self.through = through;
            if !page.entries.is_empty() || advanced {
                return Ok(Some(Entries {
                    space_id: self.space_id.clone(),
                    entries: page.entries,
                    through_seq: through,
                }));
            }
            if self.complete {
                return Ok(None);
            }
        }
    }
}
