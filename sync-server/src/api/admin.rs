// SPDX-License-Identifier: AGPL-3.0-or-later

//! `/v1/admin/*`, with the admin token only.

use axum::extract::{Path, State};
use axum::http::{HeaderMap, StatusCode, header};
use axum::routing::{get, post};
use axum::{Json, Router};
use serde::Deserialize;
use serde_json::{Value, json};

use super::{AppRef, decode};
use crate::state::{ApiError, AppState};
use crate::util::now_ms;

pub fn router() -> Router<AppRef> {
    Router::new()
        .route("/invites", post(invite))
        .route("/usage", get(usage))
        .route("/devices/{device}/block", post(block))
}

fn check(state: &AppState, headers: &HeaderMap) -> Result<(), ApiError> {
    let Some(expected) = &state.admin_token else {
        return Err(ApiError::not_found("the admin API is off"));
    };
    let given = headers
        .get(header::AUTHORIZATION)
        .and_then(|v| v.to_str().ok())
        .and_then(|v| v.strip_prefix("Bearer "))
        .unwrap_or("");
    // Compare hashes so the comparison time does not depend on the token.
    if blake3::hash(given.as_bytes()) != blake3::hash(expected.as_bytes()) {
        return Err(ApiError::unauthorized("wrong admin token"));
    }
    Ok(())
}

#[derive(Deserialize)]
pub struct InviteRequest {
    name: String,
    valid_hours: Option<u32>,
}

async fn invite(
    State(state): State<AppRef>,
    headers: HeaderMap,
    Json(req): Json<InviteRequest>,
) -> Result<Json<Value>, ApiError> {
    check(&state, &headers)?;
    let invite = crate::admin::create_invite(
        state.store.as_ref(),
        &state.public_url,
        &req.name,
        req.valid_hours.unwrap_or(24),
    )
    .await?;
    Ok(Json(
        json!({"token": invite.token, "link": invite.link, "expires_ms": invite.expires_ms}),
    ))
}

async fn usage(State(state): State<AppRef>, headers: HeaderMap) -> Result<Json<Value>, ApiError> {
    check(&state, &headers)?;
    let usage = state.store.usage().await?;
    Ok(Json(
        serde_json::to_value(usage).map_err(|e| ApiError::internal(e.to_string()))?,
    ))
}

async fn block(
    State(state): State<AppRef>,
    headers: HeaderMap,
    Path(device): Path<String>,
) -> Result<StatusCode, ApiError> {
    check(&state, &headers)?;
    let device = decode(&device, 32, "device")?;
    let now = now_ms();
    let person = state.store.block_device(&device, now).await?;
    super::persons::revoke_connections(&state, &device, now);
    let head = state
        .store
        .device_entries(&person)
        .await?
        .len()
        .saturating_sub(1) as u64;
    super::persons::notify_devices_changed(&state, &person, head);
    Ok(StatusCode::NO_CONTENT)
}
