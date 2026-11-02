// SPDX-License-Identifier: AGPL-3.0-or-later

//! Collaboration: space invites, join requests and the member list
//! (SYN-24, SYN-25, `docs/collaboration.md`). Requests and answers are
//! encrypted by the clients with a key from the invite link; the server
//! only keeps and hands them on.

use std::net::SocketAddr;

use axum::Json;
use axum::extract::{ConnectInfo, Path, State};
use axum::http::{HeaderMap, StatusCode};
use inkstead_sync_proto::Message as _;
use inkstead_sync_proto::v1::{MembershipEntry, Role};
use serde::Deserialize;
use serde_json::{Value, json};

use super::persons::record_json;
use super::{AppRef, client_ip, decode};
use crate::state::{ApiError, AppState, RATE_INVITE};
use crate::store::{Created, JoinRequestRow, SpaceInvite};
use crate::util::{b64, now_ms};

/// Sealed join requests and answers, at most.
const MAX_SEALED: usize = 4096;
/// Longest an invite may stay open.
const MAX_VALID_MS: i64 = 90 * 24 * 3_600_000;
const MAX_USES: u32 = 1000;

fn role_from_name(name: &str) -> Option<Role> {
    match name {
        "admin" => Some(Role::Admin),
        "editor" => Some(Role::Editor),
        "reader" => Some(Role::Reader),
        _ => None,
    }
}

pub fn role_name(role: i32) -> &'static str {
    match Role::try_from(role) {
        Ok(Role::Owner) => "owner",
        Ok(Role::Admin) => "admin",
        Ok(Role::Editor) => "editor",
        Ok(Role::Reader) => "reader",
        _ => "none",
    }
}

/// Owners and admins manage invites and requests.
async fn require_admin(state: &AppState, space_id: &[u8], person: &[u8]) -> Result<i32, ApiError> {
    let role = state.role(space_id, person).await?;
    if role != Role::Owner as i32 && role != Role::Admin as i32 {
        return Err(ApiError::forbidden("only owners and admins manage invites"));
    }
    Ok(role)
}

fn invite_json(i: &SpaceInvite) -> Value {
    json!({
        "invite_id": b64(&i.invite_id),
        "role": role_name(i.role),
        "expires_ms": i.expires_at,
        "max_uses": i.max_uses,
        "uses": i.uses,
        "confirm": i.confirm,
    })
}

#[derive(Deserialize)]
pub struct CreateInvite {
    invite_id: String,
    role: String,
    expires_ms: i64,
    max_uses: u32,
    confirm: bool,
}

pub async fn create(
    State(state): State<AppRef>,
    headers: HeaderMap,
    Path(sid): Path<String>,
    Json(req): Json<CreateInvite>,
) -> Result<(StatusCode, Json<Value>), ApiError> {
    let token = state.authenticate_device(&headers)?;
    let space_id = decode(&sid, 16, "space id")?;
    let signer = require_admin(&state, &space_id, &token.person).await?;
    let invite_id = decode(&req.invite_id, 16, "invite_id")?;
    let role = role_from_name(&req.role)
        .ok_or_else(|| ApiError::bad_request("role must be admin, editor or reader"))?;
    if role == Role::Admin && signer != Role::Owner as i32 {
        return Err(ApiError::forbidden("only owners invite admins"));
    }
    let now = now_ms();
    if req.expires_ms <= now || req.expires_ms > now + MAX_VALID_MS {
        return Err(ApiError::bad_request("expires_ms must be within 90 days"));
    }
    if req.max_uses == 0 || req.max_uses > MAX_USES {
        return Err(ApiError::bad_request("max_uses must be 1 to 1000"));
    }
    let invite = SpaceInvite {
        invite_id,
        space_id,
        role: role as i32,
        created_by: token.person.clone(),
        expires_at: req.expires_ms,
        max_uses: req.max_uses,
        uses: 0,
        confirm: req.confirm,
    };
    let created = state.store.create_space_invite(invite.clone(), now).await?;
    let status = if created == Created::New {
        StatusCode::CREATED
    } else {
        StatusCode::OK
    };
    Ok((status, Json(invite_json(&invite))))
}

pub async fn list(
    State(state): State<AppRef>,
    headers: HeaderMap,
    Path(sid): Path<String>,
) -> Result<Json<Value>, ApiError> {
    let token = state.authenticate_device(&headers)?;
    let space_id = decode(&sid, 16, "space id")?;
    require_admin(&state, &space_id, &token.person).await?;
    let invites = state.store.space_invites(&space_id, now_ms()).await?;
    Ok(Json(
        json!({"invites": invites.iter().map(invite_json).collect::<Vec<_>>()}),
    ))
}

pub async fn revoke(
    State(state): State<AppRef>,
    headers: HeaderMap,
    Path((sid, iid)): Path<(String, String)>,
) -> Result<StatusCode, ApiError> {
    let token = state.authenticate_device(&headers)?;
    let space_id = decode(&sid, 16, "space id")?;
    let invite_id = decode(&iid, 16, "invite id")?;
    require_admin(&state, &space_id, &token.person).await?;
    state
        .store
        .revoke_space_invite(&space_id, &invite_id, now_ms())
        .await?;
    Ok(StatusCode::NO_CONTENT)
}

/// What a link's invite is, before joining. No authentication: the
/// invite id comes from the link's secret.
pub async fn info(
    State(state): State<AppRef>,
    ConnectInfo(addr): ConnectInfo<SocketAddr>,
    headers: HeaderMap,
    Path(iid): Path<String>,
) -> Result<Json<Value>, ApiError> {
    state.rate(
        &format!("invite-ip:{}", client_ip(&state, Some(addr), &headers)),
        RATE_INVITE,
    )?;
    let invite_id = decode(&iid, 16, "invite id")?;
    let invite = state
        .store
        .open_space_invite(&invite_id, now_ms())
        .await?
        .ok_or_else(|| ApiError::not_found("the invite is unknown, expired or used up"))?;
    Ok(Json(json!({
        "role": role_name(invite.role),
        "expires_ms": invite.expires_at,
        "confirm": invite.confirm,
    })))
}

#[derive(Deserialize)]
pub struct NewRequest {
    request_id: String,
    sealed: String,
}

pub async fn request(
    State(state): State<AppRef>,
    headers: HeaderMap,
    Path(iid): Path<String>,
    Json(req): Json<NewRequest>,
) -> Result<StatusCode, ApiError> {
    let token = state.authenticate_device(&headers)?;
    let invite_id = decode(&iid, 16, "invite id")?;
    let request_id = decode(&req.request_id, 16, "request_id")?;
    let sealed = super::decode_any(&req.sealed, "sealed")?;
    if sealed.is_empty() || sealed.len() > MAX_SEALED {
        return Err(ApiError::too_large("a join request is 1 to 4096 bytes"));
    }
    let now = now_ms();
    if let Some(existing) = state.store.join_request(&request_id).await? {
        return if existing.invite_id == invite_id && existing.person_id == token.person {
            Ok(StatusCode::OK)
        } else {
            Err(ApiError::conflict("request id in use"))
        };
    }
    let invite = state
        .store
        .open_space_invite(&invite_id, now)
        .await?
        .ok_or_else(|| ApiError::not_found("the invite is unknown, expired or used up"))?;
    if state
        .store
        .member_role(&invite.space_id, &token.person)
        .await?
        .is_some()
    {
        return Err(ApiError::conflict("already a member of this space"));
    }
    let created = state
        .store
        .add_join_request(JoinRequestRow {
            request_id,
            invite_id,
            space_id: invite.space_id,
            person_id: token.person.clone(),
            sealed,
            created_at: now,
            accepted: None,
            answer: None,
        })
        .await?;
    Ok(if created == Created::New {
        StatusCode::CREATED
    } else {
        StatusCode::OK
    })
}

pub async fn request_state(
    State(state): State<AppRef>,
    headers: HeaderMap,
    Path((iid, rid)): Path<(String, String)>,
) -> Result<Json<Value>, ApiError> {
    let token = state.authenticate_device(&headers)?;
    let invite_id = decode(&iid, 16, "invite id")?;
    let request_id = decode(&rid, 16, "request id")?;
    let row = state
        .store
        .join_request(&request_id)
        .await?
        .filter(|r| r.invite_id == invite_id && r.person_id == token.person)
        .ok_or_else(|| ApiError::not_found("unknown request"))?;
    let status = match row.accepted {
        None => "waiting",
        Some(true) => "accepted",
        Some(false) => "rejected",
    };
    Ok(Json(json!({
        "state": status,
        "sealed": row.answer.as_deref().map(b64),
    })))
}

pub async fn requests(
    State(state): State<AppRef>,
    headers: HeaderMap,
    Path(sid): Path<String>,
) -> Result<Json<Value>, ApiError> {
    let token = state.authenticate_device(&headers)?;
    let space_id = decode(&sid, 16, "space id")?;
    require_admin(&state, &space_id, &token.person).await?;
    let now = now_ms();
    let rows = state.store.join_requests(&space_id).await?;
    let mut out = Vec::new();
    for r in rows {
        // Requests of revoked or expired invites are no longer shown.
        let Some(invite) = state
            .store
            .space_invite(&r.invite_id)
            .await?
            .filter(|i| i.expires_at > now)
        else {
            continue;
        };
        out.push(json!({
            "request_id": b64(&r.request_id),
            "invite_id": b64(&r.invite_id),
            "person_id": b64(&r.person_id),
            "role": role_name(invite.role),
            "confirm": invite.confirm,
            "sealed": b64(&r.sealed),
            "created_ms": r.created_at,
        }));
    }
    Ok(Json(json!({"requests": out})))
}

#[derive(Deserialize)]
pub struct Answer {
    accept: bool,
    sealed: String,
}

pub async fn answer(
    State(state): State<AppRef>,
    headers: HeaderMap,
    Path((sid, rid)): Path<(String, String)>,
    Json(req): Json<Answer>,
) -> Result<StatusCode, ApiError> {
    let token = state.authenticate_device(&headers)?;
    let space_id = decode(&sid, 16, "space id")?;
    let request_id = decode(&rid, 16, "request id")?;
    require_admin(&state, &space_id, &token.person).await?;
    let sealed = super::decode_any(&req.sealed, "sealed")?;
    if sealed.len() > MAX_SEALED {
        return Err(ApiError::too_large("an answer is at most 4096 bytes"));
    }
    let row = state
        .store
        .join_request(&request_id)
        .await?
        .filter(|r| r.space_id == space_id)
        .ok_or_else(|| ApiError::not_found("unknown request"))?;
    if req.accept
        && state
            .store
            .member_role(&space_id, &row.person_id)
            .await?
            .is_none()
    {
        return Err(ApiError::conflict("add the person to the membership first"));
    }
    state
        .store
        .answer_join_request(&request_id, req.accept, sealed, now_ms())
        .await?;
    Ok(StatusCode::NO_CONTENT)
}

/// Every member with their role and signed device list, so each client can
/// check who may write (`docs/collaboration.md` 4).
pub async fn members(
    State(state): State<AppRef>,
    headers: HeaderMap,
    Path(sid): Path<String>,
) -> Result<Json<Value>, ApiError> {
    let token = state.authenticate_device(&headers)?;
    let space_id = decode(&sid, 16, "space id")?;
    state.role(&space_id, &token.person).await?;
    let mut people: Vec<Vec<u8>> = Vec::new();
    for record in state.store.membership(&space_id).await? {
        if let Ok(e) = MembershipEntry::decode(record.entry.as_slice())
            && !people.contains(&e.person_id)
        {
            people.push(e.person_id);
        }
    }
    let mut out = Vec::new();
    for person in people {
        let Some(role) = state.store.member_role(&space_id, &person).await? else {
            continue;
        };
        let entries = state.store.device_entries(&person).await?;
        let devices = state.store.devices_of(&person).await?;
        out.push(json!({
            "person_id": b64(&person),
            "role": role_name(role),
            "entries": entries.iter().map(record_json).collect::<Vec<_>>(),
            "devices": devices.iter().map(|d| json!({
                "device_pk": b64(&d.device_pk),
                "box_pk": b64(&d.box_pk),
                "revoked_at_ms": d.revoked_at,
                "online": state.hub.is_online(&d.device_pk),
            })).collect::<Vec<_>>(),
        }));
    }
    Ok(Json(json!({"members": out})))
}
