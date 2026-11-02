// SPDX-License-Identifier: AGPL-3.0-or-later

//! Persons and their signed device lists (SYN-06, SYN-08).

use axum::Json;
use axum::extract::{Path, State};
use axum::http::{HeaderMap, StatusCode};
use inkstead_sync_proto::Message as _;
use inkstead_sync_proto::signing::device_entry_signing_bytes;
use inkstead_sync_proto::v1::{DeviceAction, DeviceListEntry, Revoked, ServerMsg, server_msg};
use serde::Deserialize;
use serde_json::{Value, json};

use super::auth::check_signed_challenge;
use super::{AppRef, decode, decode_any};
use crate::config::Registration;
use crate::hub::Outbound;
use crate::state::{ApiError, AppState, TokenKind};
use crate::store::{Created, DeviceEntryWrite, NewPerson, SignedRecord};
use crate::util::{b64, chain_hash, now_ms, secret_hash, verify};

#[derive(Deserialize, Clone)]
pub struct RecordJson {
    pub entry: String,
    pub sig: String,
}

impl RecordJson {
    pub fn decode(&self) -> Result<SignedRecord, ApiError> {
        Ok(SignedRecord {
            entry: decode_any(&self.entry, "entry")?,
            sig: decode(&self.sig, 64, "sig")?,
        })
    }
}

pub fn record_json(r: &SignedRecord) -> Value {
    json!({"entry": b64(&r.entry), "sig": b64(&r.sig)})
}

#[derive(Deserialize)]
pub struct CreatePerson {
    identity_pk: String,
    invite: Option<String>,
    /// An open space invite id (collaboration).
    space_invite: Option<String>,
    device_entry: RecordJson,
    challenge: String,
    time_ms: i64,
    server_url: String,
    device_sig: String,
}

/// Checks one device list entry against the previous one and the identity key.
fn check_entry(
    identity: &[u8],
    record: &SignedRecord,
    idx: u64,
    prev: Option<&[u8]>,
) -> Result<DeviceListEntry, ApiError> {
    let entry = DeviceListEntry::decode(record.entry.as_slice())
        .map_err(|_| ApiError::bad_request("entry is not a DeviceListEntry"))?;
    if entry.idx != idx {
        return Err(ApiError::conflict(format!(
            "expected device list entry {idx}, got {}",
            entry.idx
        )));
    }
    let expected_prev = prev.map(|p| chain_hash(p).to_vec()).unwrap_or_default();
    if entry.prev_hash != expected_prev {
        return Err(ApiError::conflict(
            "prev_hash does not match the newest entry",
        ));
    }
    if entry.device_pk.len() != 32 {
        return Err(ApiError::bad_request("device_pk must be 32 bytes"));
    }
    match DeviceAction::try_from(entry.action) {
        Ok(DeviceAction::Add) if entry.box_pk.len() == 32 => {}
        Ok(DeviceAction::Remove) => {}
        _ => {
            return Err(ApiError::bad_request(
                "action must be ADD (with a 32-byte box_pk) or REMOVE",
            ));
        }
    }
    if !verify(
        identity,
        &device_entry_signing_bytes(&record.entry),
        &record.sig,
    ) {
        return Err(ApiError::bad_request(
            "bad identity signature on device list entry",
        ));
    }
    Ok(entry)
}

pub async fn create(
    State(state): State<AppRef>,
    Json(req): Json<CreatePerson>,
) -> Result<(StatusCode, Json<Value>), ApiError> {
    let identity = decode(&req.identity_pk, 32, "identity_pk")?;
    let record = req.device_entry.decode()?;
    let entry = check_entry(&identity, &record, 0, None)?;
    if entry.action != DeviceAction::Add as i32 {
        return Err(ApiError::bad_request("entry 0 must add the first device"));
    }
    let device_pk = check_signed_challenge(
        &state,
        &b64(&entry.device_pk),
        &req.challenge,
        req.time_ms,
        &req.server_url,
        &req.device_sig,
    )?;
    let require_invite = match state.cfg.registration {
        Registration::Open => false,
        Registration::Invite => true,
        Registration::Closed => {
            return Err(ApiError::forbidden("registration is closed on this server"));
        }
    };
    let created = state
        .store
        .create_person(
            NewPerson {
                person_id: identity.clone(),
                entry0: record,
                device_pk: device_pk.clone(),
                box_pk: entry.box_pk,
                invite_hash: req.invite.as_deref().map(secret_hash),
                space_invite: match req.space_invite.as_deref() {
                    Some(id) => Some(decode(id, 16, "space_invite")?),
                    None => None,
                },
                require_invite,
                max_persons: state.cfg.max_persons,
            },
            now_ms(),
        )
        .await?;
    let (token, expires_ms) = state
        .auth
        .issue(TokenKind::Device, device_pk, identity.clone());
    let status = if created == Created::New {
        StatusCode::CREATED
    } else {
        StatusCode::OK
    };
    Ok((
        status,
        Json(json!({"person_id": b64(&identity), "token": token, "expires_ms": expires_ms})),
    ))
}

async fn devices_json(state: &AppState, person: &[u8]) -> Result<Value, ApiError> {
    let entries = state.store.device_entries(person).await?;
    let devices = state.store.devices_of(person).await?;
    Ok(json!({
        "entries": entries.iter().map(record_json).collect::<Vec<_>>(),
        "devices": devices.iter().map(|d| json!({
            "device_pk": b64(&d.device_pk),
            "box_pk": b64(&d.box_pk),
            "added_idx": d.added_idx,
            "last_seen_ms": d.last_seen,
            "revoked_at_ms": d.revoked_at,
            "online": state.hub.is_online(&d.device_pk),
        })).collect::<Vec<_>>(),
    }))
}

fn person_from_path(state: &AppState, headers: &HeaderMap, pid: &str) -> Result<Vec<u8>, ApiError> {
    let token = state.authenticate(headers)?;
    let person = decode(pid, 32, "person id")?;
    if token.person != person {
        return Err(ApiError::forbidden("not your person"));
    }
    Ok(person)
}

pub async fn get_devices(
    State(state): State<AppRef>,
    headers: HeaderMap,
    Path(pid): Path<String>,
) -> Result<Json<Value>, ApiError> {
    let person = person_from_path(&state, &headers, &pid)?;
    Ok(Json(devices_json(&state, &person).await?))
}

#[derive(Deserialize)]
pub struct PutDevices {
    entries: Vec<RecordJson>,
}

pub async fn put_devices(
    State(state): State<AppRef>,
    headers: HeaderMap,
    Path(pid): Path<String>,
    Json(req): Json<PutDevices>,
) -> Result<Json<Value>, ApiError> {
    let person = person_from_path(&state, &headers, &pid)?;
    if req.entries.is_empty() || req.entries.len() > 64 {
        return Err(ApiError::bad_request("send 1 to 64 entries"));
    }
    let existing = state.store.device_entries(&person).await?;
    let mut prev = existing.last().map(|r| r.entry.clone());
    let mut idx = existing.len() as u64;
    let mut writes = Vec::new();
    for json in &req.entries {
        let record = json.decode()?;
        let entry = check_entry(&person, &record, idx, prev.as_deref())?;
        prev = Some(record.entry.clone());
        writes.push(DeviceEntryWrite {
            idx,
            add: entry.action == DeviceAction::Add as i32,
            device_pk: entry.device_pk,
            box_pk: entry.box_pk,
            record,
        });
        idx += 1;
    }
    let now = now_ms();
    let revoked = state
        .store
        .append_device_entries(&person, writes, now)
        .await?;
    for device in &revoked {
        revoke_connections(&state, device, now);
    }
    notify_devices_changed(&state, &person, idx - 1);
    Ok(Json(devices_json(&state, &person).await?))
}

/// Ends everything a revoked device has open (SYN-08).
pub fn revoke_connections(state: &AppState, device: &[u8], at_ms: i64) {
    state.auth.revoke_key(device);
    for conn in state.hub.device_conns(device) {
        conn.send(Outbound::Msg(ServerMsg {
            m: Some(server_msg::M::Revoked(Revoked {
                revoked_at_ms: at_ms,
            })),
        }));
        conn.send(Outbound::Close {
            code: 4003,
            reason: "device revoked",
        });
    }
}

pub fn notify_devices_changed(state: &AppState, person: &[u8], head_idx: u64) {
    let msg = ServerMsg {
        m: Some(server_msg::M::Devices(
            inkstead_sync_proto::v1::DevicesChanged {
                person_id: person.to_vec(),
                head_idx,
            },
        )),
    };
    for conn in state.hub.person_conns(person) {
        conn.send(Outbound::Msg(msg.clone()));
    }
}
