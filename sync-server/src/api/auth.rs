// SPDX-License-Identifier: AGPL-3.0-or-later

//! `POST /v1/auth/challenge` and `POST /v1/auth/token`.

use std::net::SocketAddr;

use axum::Json;
use axum::extract::{ConnectInfo, State};
use axum::http::HeaderMap;
use inkstead_sync_proto::signing::auth_signing_bytes;
use serde::Deserialize;
use serde_json::{Value, json};

use super::{AppRef, client_ip, decode};
use crate::metrics::Metrics;
use crate::state::{ApiError, AppState, RATE_AUTH, TokenKind};
use crate::util::{b64, now_ms, verify};

#[derive(Deserialize)]
pub struct ChallengeRequest {
    public_key: String,
}

pub async fn challenge(
    State(state): State<AppRef>,
    ConnectInfo(addr): ConnectInfo<SocketAddr>,
    headers: HeaderMap,
    Json(req): Json<ChallengeRequest>,
) -> Result<Json<Value>, ApiError> {
    state.rate(
        &format!("auth:{}", client_ip(&state, Some(addr), &headers)),
        RATE_AUTH,
    )?;
    let pk = decode(&req.public_key, 32, "public_key")?;
    let (challenge, expires_ms) = state.auth.new_challenge(pk);
    Ok(Json(
        json!({"challenge": b64(&challenge), "expires_ms": expires_ms, "server_time_ms": now_ms()}),
    ))
}

#[derive(Deserialize)]
pub struct TokenRequest {
    public_key: String,
    challenge: String,
    time_ms: i64,
    server_url: String,
    signature: String,
}

/// Checks a signed challenge (consuming it) and returns the public key.
pub fn check_signed_challenge(
    state: &AppState,
    public_key: &str,
    challenge: &str,
    time_ms: i64,
    server_url: &str,
    signature: &str,
) -> Result<Vec<u8>, ApiError> {
    let pk = decode(public_key, 32, "public_key")?;
    let challenge = decode(challenge, 32, "challenge")?;
    let sig = decode(signature, 64, "signature")?;
    if !state.auth.take_challenge(&challenge, &pk) {
        Metrics::inc(&state.metrics.auth_failures_total);
        return Err(ApiError::unauthorized("unknown, used or expired challenge"));
    }
    if !verify(
        &pk,
        &auth_signing_bytes(&challenge, &pk, time_ms, server_url),
        &sig,
    ) {
        Metrics::inc(&state.metrics.auth_failures_total);
        return Err(ApiError::unauthorized("bad signature"));
    }
    Ok(pk)
}

pub async fn token(
    State(state): State<AppRef>,
    ConnectInfo(addr): ConnectInfo<SocketAddr>,
    headers: HeaderMap,
    Json(req): Json<TokenRequest>,
) -> Result<Json<Value>, ApiError> {
    state.rate(
        &format!("auth:{}", client_ip(&state, Some(addr), &headers)),
        RATE_AUTH,
    )?;
    let pk = check_signed_challenge(
        &state,
        &req.public_key,
        &req.challenge,
        req.time_ms,
        &req.server_url,
        &req.signature,
    )?;
    let (kind, person) = if let Some(device) = state.store.device(&pk).await? {
        if device.revoked_at.is_some() {
            Metrics::inc(&state.metrics.auth_failures_total);
            return Err(ApiError::unauthorized("this device has been revoked"));
        }
        state.store.touch_device(&pk, now_ms()).await?;
        (TokenKind::Device, device.person_id)
    } else if state.store.person_exists(&pk).await? {
        (TokenKind::Identity, pk.clone())
    } else {
        Metrics::inc(&state.metrics.auth_failures_total);
        return Err(ApiError::unauthorized("unknown key"));
    };
    let (token, expires_ms) = state.auth.issue(kind, pk, person.clone());
    let kind = match kind {
        TokenKind::Device => "device",
        TokenKind::Identity => "identity",
    };
    Ok(Json(
        json!({"token": token, "expires_ms": expires_ms, "person_id": b64(&person), "kind": kind}),
    ))
}
