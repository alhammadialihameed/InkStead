// SPDX-License-Identifier: AGPL-3.0-or-later

//! HTTP routes (SYN-13).

mod admin;
mod auth;
mod blobs;
mod invites;
mod persons;
mod recovery;
mod spaces;

use std::net::SocketAddr;
use std::sync::Arc;

use axum::extract::{ConnectInfo, DefaultBodyLimit, Request, State};
use axum::http::{HeaderMap, StatusCode, header};
use axum::middleware::{self, Next};
use axum::response::{IntoResponse, Response};
use axum::routing::{get, post, put};
use axum::{Json, Router};
use serde_json::json;

use crate::state::{self, ApiError, AppState, RATE_HTTP};

pub type AppRef = Arc<AppState>;

pub fn router(state: AppRef) -> Router {
    let v1 = Router::new()
        .route("/info", get(info))
        .route("/healthz", get(healthz))
        .route("/metrics", get(metrics))
        .route("/auth/challenge", post(auth::challenge))
        .route("/auth/token", post(auth::token))
        .route("/persons", post(persons::create))
        .route(
            "/persons/{pid}/devices",
            get(persons::get_devices).put(persons::put_devices),
        )
        .route("/spaces", post(spaces::create))
        .route("/spaces/{sid}", get(spaces::get).delete(spaces::delete))
        .route(
            "/spaces/{sid}/membership",
            get(spaces::get_membership).post(spaces::post_membership),
        )
        .route(
            "/spaces/{sid}/keyboxes",
            get(spaces::list_keyboxes).put(spaces::put_keyboxes_batch),
        )
        .route(
            "/spaces/{sid}/keyboxes/{device}",
            get(spaces::get_keyboxes).put(spaces::put_keybox),
        )
        .route(
            "/spaces/{sid}/invites",
            get(invites::list).post(invites::create),
        )
        .route(
            "/spaces/{sid}/invites/{iid}",
            axum::routing::delete(invites::revoke),
        )
        .route("/spaces/{sid}/requests", get(invites::requests))
        .route("/spaces/{sid}/requests/{rid}", post(invites::answer))
        .route("/spaces/{sid}/members", get(invites::members))
        .route("/invites/{iid}", get(invites::info))
        .route("/invites/{iid}/requests", post(invites::request))
        .route("/invites/{iid}/requests/{rid}", get(invites::request_state))
        .route("/spaces/{sid}/blobs/live", post(blobs::live))
        .route(
            "/spaces/{sid}/blobs/{bid}",
            put(blobs::put)
                .patch(blobs::patch)
                .head(blobs::head)
                .get(blobs::get)
                .layer(DefaultBodyLimit::disable()),
        )
        .route(
            "/recovery/{rid}",
            get(recovery::get)
                .put(recovery::put)
                .delete(recovery::delete)
                .layer(DefaultBodyLimit::max(recovery::MAX_BUNDLE + 1)),
        )
        .route("/pair/{pair_id}", get(crate::pair::handler))
        .route("/sync", get(crate::ws::handler))
        .route(
            "/sync/poll",
            post(crate::poll::handler)
                .layer(DefaultBodyLimit::max(state::MAX_FRAME_BYTES as usize)),
        )
        .route("/push/register", post(not_implemented))
        .nest("/admin", admin::router());
    Router::new()
        .nest("/v1", v1)
        .route("/healthz", get(healthz))
        .route("/metrics", get(metrics))
        .layer(middleware::from_fn_with_state(state.clone(), rate_limit_ip))
        .layer(DefaultBodyLimit::max(2 * 1024 * 1024))
        .with_state(state)
}

/// The client's address, honoring `X-Forwarded-For` when configured.
pub fn client_ip(state: &AppState, addr: Option<SocketAddr>, headers: &HeaderMap) -> String {
    if state.cfg.trust_forwarded_for
        && let Some(forwarded) = headers.get("x-forwarded-for").and_then(|v| v.to_str().ok())
        && let Some(first) = forwarded.split(',').next()
    {
        return first.trim().to_string();
    }
    addr.map(|a| a.ip().to_string())
        .unwrap_or_else(|| "unknown".into())
}

async fn rate_limit_ip(State(state): State<AppRef>, request: Request, next: Next) -> Response {
    let addr = request
        .extensions()
        .get::<ConnectInfo<SocketAddr>>()
        .map(|c| c.0);
    let ip = client_ip(&state, addr, request.headers());
    if let Err(err) = state.rate(&format!("http:{ip}"), RATE_HTTP) {
        return err.into_response();
    }
    next.run(request).await
}

async fn info(State(state): State<AppRef>) -> Json<serde_json::Value> {
    Json(json!({
        "server": "inkstead-sync",
        "version": env!("CARGO_PKG_VERSION"),
        "protocol_versions": [inkstead_sync_proto::PROTOCOL_VERSION],
        "public_url": state.public_url,
        "registration": state.cfg.registration.as_str(),
        "features": {"hosted": false, "poll": true, "push": false, "lan_relay": false,
                     "collaboration": true},
        "limits": {
            "max_message_bytes": state::MAX_MESSAGE_BYTES,
            "max_bundle_bytes": state::MAX_BUNDLE_BYTES,
            "max_frame_bytes": state::MAX_FRAME_BYTES,
            "max_blob_bytes": state.cfg.max_blob_bytes,
            "max_space_bytes": state.cfg.max_space_bytes,
            "awareness_per_second": state::AWARENESS_PER_SECOND,
        },
    }))
}

async fn healthz(State(state): State<AppRef>) -> (StatusCode, &'static str) {
    if state.store.healthy().await {
        (StatusCode::OK, "ok")
    } else {
        (StatusCode::SERVICE_UNAVAILABLE, "database unavailable")
    }
}

async fn metrics(State(state): State<AppRef>) -> impl IntoResponse {
    (
        [(header::CONTENT_TYPE, "text/plain; version=0.0.4")],
        state.metrics.render(),
    )
}

async fn not_implemented() -> ApiError {
    ApiError::new(
        StatusCode::NOT_IMPLEMENTED,
        "not_implemented",
        "push is not available on this server",
    )
}

/// Decodes a base64url path or JSON value of a fixed length.
pub fn decode(text: &str, len: usize, what: &str) -> Result<Vec<u8>, ApiError> {
    crate::util::unb64_len(text, len)
        .ok_or_else(|| ApiError::bad_request(format!("{what}: expected {len} bytes in base64url")))
}

/// Decodes base64url of any length.
pub fn decode_any(text: &str, what: &str) -> Result<Vec<u8>, ApiError> {
    crate::util::unb64(text)
        .ok_or_else(|| ApiError::bad_request(format!("{what}: invalid base64url")))
}
