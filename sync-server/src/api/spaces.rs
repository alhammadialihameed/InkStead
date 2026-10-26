// SPDX-License-Identifier: AGPL-3.0-or-later

//! Spaces, membership and keyboxes (SYN-07, SYN-13, SYN-25).

use std::collections::HashMap;

use axum::Json;
use axum::extract::{Path, State};
use axum::http::{HeaderMap, StatusCode};
use inkstead_sync_proto::Message as _;
use inkstead_sync_proto::signing::membership_entry_signing_bytes;
use inkstead_sync_proto::v1::{
    self as pb, MemberAction, MembershipEntry, Role, ServerMsg, server_msg,
};
use serde::Deserialize;
use serde_json::{Value, json};

use super::persons::{RecordJson, record_json};
use super::{AppRef, decode};
use crate::hub::Outbound;
use crate::state::{ApiError, AppState, TokenKind};
use crate::store::{Created, MemberWrite, SignedRecord};
use crate::util::{b64, chain_hash, now_ms, verify};

fn role_name(role: i32) -> &'static str {
    match Role::try_from(role) {
        Ok(Role::Owner) => "owner",
        Ok(Role::Admin) => "admin",
        Ok(Role::Editor) => "editor",
        Ok(Role::Reader) => "reader",
        _ => "none",
    }
}

#[derive(Deserialize)]
pub struct CreateSpace {
    space_id: String,
    kind: String,
    membership: RecordJson,
}

fn decode_member_entry(record: &SignedRecord) -> Result<MembershipEntry, ApiError> {
    let entry = MembershipEntry::decode(record.entry.as_slice())
        .map_err(|_| ApiError::bad_request("entry is not a MembershipEntry"))?;
    if entry.person_id.len() != 32 || entry.signer.len() != 32 {
        return Err(ApiError::bad_request(
            "person_id and signer must be 32 bytes",
        ));
    }
    if !verify(
        &entry.signer,
        &membership_entry_signing_bytes(&record.entry),
        &record.sig,
    ) {
        return Err(ApiError::bad_request("bad signature on membership entry"));
    }
    Ok(entry)
}

pub async fn create(
    State(state): State<AppRef>,
    headers: HeaderMap,
    Json(req): Json<CreateSpace>,
) -> Result<(StatusCode, Json<Value>), ApiError> {
    let token = state.authenticate_device(&headers)?;
    let space_id = decode(&req.space_id, 16, "space_id")?;
    if !matches!(req.kind.as_str(), "library" | "profile" | "note") {
        return Err(ApiError::bad_request(
            "kind must be library, profile or note",
        ));
    }
    let record = req.membership.decode()?;
    let entry = decode_member_entry(&record)?;
    if entry.idx != 0
        || !entry.prev_hash.is_empty()
        || entry.action != MemberAction::Add as i32
        || entry.role != Role::Owner as i32
        || entry.person_id != token.person
        || entry.signer != token.person
    {
        return Err(ApiError::bad_request(
            "entry 0 must add the caller's person as owner, signed by it",
        ));
    }
    let created = state
        .store
        .create_space(
            space_id.clone(),
            req.kind.clone(),
            token.person.clone(),
            record,
            now_ms(),
        )
        .await?;
    let status = if created == Created::New {
        StatusCode::CREATED
    } else {
        StatusCode::OK
    };
    let space = state
        .store
        .space(&space_id)
        .await?
        .ok_or_else(|| ApiError::internal("space vanished"))?;
    Ok((
        status,
        Json(
            json!({"space_id": b64(&space_id), "kind": space.kind, "head_seq": space.head_seq,
                    "key_epoch": space.key_epoch, "role": "owner"}),
        ),
    ))
}

pub async fn get(
    State(state): State<AppRef>,
    headers: HeaderMap,
    Path(sid): Path<String>,
) -> Result<Json<Value>, ApiError> {
    let token = state.authenticate_device(&headers)?;
    let space_id = decode(&sid, 16, "space id")?;
    let role = state.role(&space_id, &token.person).await?;
    let space = state
        .store
        .space(&space_id)
        .await?
        .ok_or_else(|| ApiError::not_found("unknown space"))?;
    Ok(Json(json!({
        "space_id": b64(&space_id),
        "kind": space.kind,
        "head_seq": space.head_seq,
        "key_epoch": space.key_epoch,
        "bytes_used": space.bytes_used,
        "bytes_limit": state.cfg.max_space_bytes,
        "role": role_name(role),
    })))
}

pub async fn delete(
    State(state): State<AppRef>,
    headers: HeaderMap,
    Path(sid): Path<String>,
) -> Result<StatusCode, ApiError> {
    let token = state.authenticate_device(&headers)?;
    let space_id = decode(&sid, 16, "space id")?;
    if state.role(&space_id, &token.person).await? != Role::Owner as i32 {
        return Err(ApiError::forbidden("only the owner can delete a space"));
    }
    state.store.delete_space(&space_id).await?;
    crate::blobs::remove_space_dir(&state.blob_dir, &space_id).await;
    let msg = error_msg(pb::ErrorCode::NotFound, "the space was deleted", &space_id);
    for conn in state.hub.subscribers(&space_id) {
        state.hub.unsubscribe(conn.id, &space_id);
        conn.send(Outbound::Unsubscribed(space_id.clone()));
        conn.send(Outbound::Msg(msg.clone()));
    }
    Ok(StatusCode::NO_CONTENT)
}

fn error_msg(code: pb::ErrorCode, message: &str, space_id: &[u8]) -> ServerMsg {
    ServerMsg {
        m: Some(server_msg::M::Err(pb::Error {
            code: code as i32,
            message: message.into(),
            space_id: space_id.to_vec(),
            ..Default::default()
        })),
    }
}

pub async fn get_membership(
    State(state): State<AppRef>,
    headers: HeaderMap,
    Path(sid): Path<String>,
) -> Result<Json<Value>, ApiError> {
    let token = state.authenticate(&headers)?;
    let space_id = decode(&sid, 16, "space id")?;
    state.role(&space_id, &token.person).await?;
    let entries = state.store.membership(&space_id).await?;
    Ok(Json(
        json!({"entries": entries.iter().map(record_json).collect::<Vec<_>>()}),
    ))
}

pub async fn post_membership(
    State(state): State<AppRef>,
    headers: HeaderMap,
    Path(sid): Path<String>,
    Json(req): Json<RecordJson>,
) -> Result<(StatusCode, Json<Value>), ApiError> {
    let token = state.authenticate_device(&headers)?;
    let space_id = decode(&sid, 16, "space id")?;
    let signer_role = state.role(&space_id, &token.person).await?;
    let record = req.decode()?;
    let entry = decode_member_entry(&record)?;
    let existing = state.store.membership(&space_id).await?;
    let last = existing
        .last()
        .ok_or_else(|| ApiError::not_found("unknown space"))?;
    if entry.idx != existing.len() as u64 || entry.prev_hash != chain_hash(&last.entry) {
        return Err(ApiError::conflict("membership changed in the meantime"));
    }
    if entry.signer != token.person {
        return Err(ApiError::forbidden(
            "the entry must be signed by your person",
        ));
    }
    if signer_role != Role::Owner as i32 && signer_role != Role::Admin as i32 {
        return Err(ApiError::forbidden(
            "only owners and admins change membership",
        ));
    }
    let action = MemberAction::try_from(entry.action)
        .map_err(|_| ApiError::bad_request("unknown action"))?;
    let new_role = Role::try_from(entry.role).unwrap_or(Role::Unspecified);
    if matches!(action, MemberAction::Add | MemberAction::SetRole) && new_role == Role::Unspecified
    {
        return Err(ApiError::bad_request("ADD and SET_ROLE need a role"));
    }
    if action == MemberAction::Unspecified {
        return Err(ApiError::bad_request("unknown action"));
    }
    let target_role = state.store.member_role(&space_id, &entry.person_id).await?;
    let touches_owner = target_role == Some(Role::Owner as i32) || new_role == Role::Owner;
    if signer_role == Role::Admin as i32 && touches_owner {
        return Err(ApiError::forbidden("admins can't change owners"));
    }
    if target_role == Some(Role::Owner as i32)
        && (action == MemberAction::Remove || new_role != Role::Owner)
    {
        let owners = count_owners(&state, &space_id, &existing).await?;
        if owners <= 1 {
            return Err(ApiError::conflict("name another owner first"));
        }
    }
    let target = entry.person_id.clone();
    state
        .store
        .append_membership(
            &space_id,
            MemberWrite {
                idx: entry.idx,
                record,
                action: entry.action,
                person_id: target.clone(),
                role: entry.role,
            },
        )
        .await?;
    // Tell the affected person's connections.
    for conn in state.hub.subscribers(&space_id) {
        if conn.person != target {
            continue;
        }
        if action == MemberAction::Remove {
            state.hub.unsubscribe(conn.id, &space_id);
            conn.send(Outbound::Unsubscribed(space_id.clone()));
            conn.send(Outbound::Msg(error_msg(
                pb::ErrorCode::Forbidden,
                "removed from the space",
                &space_id,
            )));
        }
    }
    if action != MemberAction::Remove {
        send_space_info(&state, &space_id).await;
    }
    let entries = state.store.membership(&space_id).await?;
    Ok((
        StatusCode::CREATED,
        Json(json!({"entries": entries.iter().map(record_json).collect::<Vec<_>>()})),
    ))
}

async fn count_owners(
    state: &AppState,
    space_id: &[u8],
    entries: &[SignedRecord],
) -> Result<usize, ApiError> {
    let mut people: Vec<Vec<u8>> = Vec::new();
    for record in entries {
        if let Ok(e) = MembershipEntry::decode(record.entry.as_slice())
            && !people.contains(&e.person_id)
        {
            people.push(e.person_id);
        }
    }
    let mut owners = 0;
    for person in people {
        if state.store.member_role(space_id, &person).await? == Some(Role::Owner as i32) {
            owners += 1;
        }
    }
    Ok(owners)
}

/// Sends the current `SpaceInfo` to every subscriber of the space.
pub async fn send_space_info(state: &AppState, space_id: &[u8]) {
    let Ok(Some(space)) = state.store.space(space_id).await else {
        return;
    };
    let mut roles: HashMap<Vec<u8>, i32> = HashMap::new();
    for conn in state.hub.subscribers(space_id) {
        if !roles.contains_key(&conn.person) {
            let role = state
                .store
                .member_role(space_id, &conn.person)
                .await
                .ok()
                .flatten()
                .unwrap_or(0);
            roles.insert(conn.person.clone(), role);
        }
        conn.send(Outbound::Msg(ServerMsg {
            m: Some(server_msg::M::Space(pb::SpaceInfo {
                space_id: space_id.to_vec(),
                head_seq: space.head_seq,
                key_epoch: space.key_epoch,
                live: true,
                role: roles[&conn.person],
            })),
        }));
    }
}

pub async fn list_keyboxes(
    State(state): State<AppRef>,
    headers: HeaderMap,
    Path(sid): Path<String>,
) -> Result<Json<Value>, ApiError> {
    let token = state.authenticate_device(&headers)?;
    let space_id = decode(&sid, 16, "space id")?;
    state.role(&space_id, &token.person).await?;
    let space = state
        .store
        .space(&space_id)
        .await?
        .ok_or_else(|| ApiError::not_found("unknown space"))?;
    let list = state.store.keybox_list(&space_id).await?;
    Ok(Json(json!({
        "key_epoch": space.key_epoch,
        "keyboxes": list.iter().map(|(d, e)| json!({"device": b64(d), "epoch": e})).collect::<Vec<_>>(),
    })))
}

pub async fn get_keyboxes(
    State(state): State<AppRef>,
    headers: HeaderMap,
    Path((sid, device)): Path<(String, String)>,
) -> Result<Json<Value>, ApiError> {
    let token = state.authenticate(&headers)?;
    let space_id = decode(&sid, 16, "space id")?;
    let device_pk = decode(&device, 32, "device")?;
    match token.kind {
        TokenKind::Device => {
            state.role(&space_id, &token.person).await?;
        }
        TokenKind::Identity => {
            let row = state.store.device(&device_pk).await?;
            if row.is_none_or(|d| d.person_id != token.person) {
                return Err(ApiError::forbidden("not a device of your person"));
            }
        }
    }
    let boxes = state.store.keyboxes_for(&space_id, &device_pk).await?;
    Ok(Json(json!({
        "keyboxes": boxes.iter().map(|(e, s)| json!({"epoch": e, "sealed": b64(s)})).collect::<Vec<_>>(),
    })))
}

#[derive(Deserialize)]
pub struct PutKeybox {
    epoch: u32,
    sealed: String,
}

#[derive(Deserialize)]
pub struct BatchItem {
    device: String,
    sealed: String,
}

#[derive(Deserialize)]
pub struct PutKeyboxes {
    epoch: u32,
    keyboxes: Vec<BatchItem>,
}

const MAX_SEALED: usize = 1024;

async fn store_keyboxes(
    state: &AppState,
    headers: &HeaderMap,
    sid: &str,
    epoch: u32,
    items: Vec<(String, String)>,
) -> Result<StatusCode, ApiError> {
    let token = state.authenticate_device(headers)?;
    let space_id = decode(sid, 16, "space id")?;
    state.require_writer(&space_id, &token.person).await?;
    if epoch == 0 {
        return Err(ApiError::bad_request("epochs start at 1"));
    }
    if items.is_empty() || items.len() > 10_000 {
        return Err(ApiError::bad_request("send 1 to 10000 keyboxes"));
    }
    let mut boxes = Vec::with_capacity(items.len());
    for (device, sealed) in items {
        let device_pk = decode(&device, 32, "device")?;
        let sealed = super::decode_any(&sealed, "sealed")?;
        if sealed.is_empty() || sealed.len() > MAX_SEALED {
            return Err(ApiError::bad_request("a sealed key is 1 to 1024 bytes"));
        }
        let row = state
            .store
            .device(&device_pk)
            .await?
            .filter(|d| d.revoked_at.is_none())
            .ok_or_else(|| ApiError::bad_request("keybox for an unknown or revoked device"))?;
        if state
            .store
            .member_role(&space_id, &row.person_id)
            .await?
            .is_none()
        {
            return Err(ApiError::bad_request("keybox for a device of a non-member"));
        }
        boxes.push((device_pk, sealed));
    }
    let before = state
        .store
        .space(&space_id)
        .await?
        .map(|s| s.key_epoch)
        .unwrap_or(0);
    let after = state
        .store
        .put_keyboxes(&space_id, epoch, boxes, now_ms())
        .await?;
    if after != before {
        send_space_info(state, &space_id).await;
    }
    Ok(StatusCode::NO_CONTENT)
}

pub async fn put_keybox(
    State(state): State<AppRef>,
    headers: HeaderMap,
    Path((sid, device)): Path<(String, String)>,
    Json(req): Json<PutKeybox>,
) -> Result<StatusCode, ApiError> {
    store_keyboxes(
        &state,
        &headers,
        &sid,
        req.epoch,
        vec![(device, req.sealed)],
    )
    .await
}

pub async fn put_keyboxes_batch(
    State(state): State<AppRef>,
    headers: HeaderMap,
    Path(sid): Path<String>,
    Json(req): Json<PutKeyboxes>,
) -> Result<StatusCode, ApiError> {
    let items = req
        .keyboxes
        .into_iter()
        .map(|b| (b.device, b.sealed))
        .collect();
    store_keyboxes(&state, &headers, &sid, req.epoch, items).await
}
