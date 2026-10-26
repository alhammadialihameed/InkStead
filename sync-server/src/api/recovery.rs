// SPDX-License-Identifier: AGPL-3.0-or-later

//! Recovery bundles (SYN-08): `PUT`, `GET`, `DELETE /v1/recovery/{rid}`.

use std::net::SocketAddr;

use axum::body::Bytes;
use axum::extract::{ConnectInfo, Path, State};
use axum::http::{HeaderMap, StatusCode, header};
use axum::response::IntoResponse;

use super::{AppRef, client_ip, decode};
use crate::state::{ApiError, RATE_RECOVERY};
use crate::util::now_ms;

pub const MAX_BUNDLE: usize = 1024 * 1024;

pub async fn get(
    State(state): State<AppRef>,
    ConnectInfo(addr): ConnectInfo<SocketAddr>,
    headers: HeaderMap,
    Path(rid): Path<String>,
) -> Result<impl IntoResponse, ApiError> {
    state.rate(
        &format!("recovery-ip:{}", client_ip(&state, Some(addr), &headers)),
        RATE_RECOVERY,
    )?;
    let rid = decode(&rid, 32, "recovery id")?;
    state.rate(
        &format!("recovery-id:{}", crate::util::b64(&rid)),
        RATE_RECOVERY,
    )?;
    let bundle = state
        .store
        .recovery_get(&rid)
        .await?
        .ok_or_else(|| ApiError::not_found("no recovery bundle"))?;
    Ok(([(header::CONTENT_TYPE, "application/octet-stream")], bundle))
}

pub async fn put(
    State(state): State<AppRef>,
    headers: HeaderMap,
    Path(rid): Path<String>,
    body: Bytes,
) -> Result<StatusCode, ApiError> {
    let token = state.authenticate(&headers)?;
    let rid = decode(&rid, 32, "recovery id")?;
    if body.is_empty() || body.len() > MAX_BUNDLE {
        return Err(ApiError::too_large(
            "a recovery bundle is 1 to 1048576 bytes",
        ));
    }
    state
        .store
        .recovery_put(&rid, &token.person, body.to_vec(), now_ms())
        .await?;
    Ok(StatusCode::NO_CONTENT)
}

pub async fn delete(
    State(state): State<AppRef>,
    headers: HeaderMap,
    Path(rid): Path<String>,
) -> Result<StatusCode, ApiError> {
    let token = state.authenticate(&headers)?;
    let rid = decode(&rid, 32, "recovery id")?;
    state.store.recovery_delete(&rid, &token.person).await?;
    Ok(StatusCode::NO_CONTENT)
}
