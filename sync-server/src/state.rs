// SPDX-License-Identifier: AGPL-3.0-or-later

//! Shared server state, authentication tokens and HTTP errors.

use std::collections::{HashMap, HashSet};
use std::path::PathBuf;
use std::sync::{Arc, Mutex};
use std::time::Duration;

use axum::Json;
use axum::http::{HeaderMap, HeaderValue, StatusCode, header};
use axum::response::{IntoResponse, Response};
use inkstead_sync_proto::v1::Limits;

use crate::committer::Committer;
use crate::config::Config;
use crate::hub::Hub;
use crate::metrics::Metrics;
use crate::pair::PairRegistry;
use crate::ratelimit::{Rate, RateLimiter};
use crate::store::{Store, StoreError};
use crate::util::{b64, now_ms, random_bytes};

pub const MAX_MESSAGE_BYTES: u32 = 4 * 1024 * 1024;
pub const MAX_BUNDLE_BYTES: u32 = 4 * 1024 * 1024;
pub const MAX_FRAME_BYTES: u32 = 5 * 1024 * 1024;
pub const ENTRIES_BATCH_BYTES: usize = 1024 * 1024;
pub const AWARENESS_PER_SECOND: u32 = 60;
pub const TOKEN_LIFETIME_MS: i64 = 60 * 60 * 1000;
pub const CHALLENGE_LIFETIME_MS: i64 = 60 * 1000;

pub const RATE_HTTP: Rate = Rate::new(50.0, 200.0);
pub const RATE_AUTH: Rate = Rate::per_minute(60.0);
pub const RATE_RECOVERY: Rate = Rate::per_hour(10.0);
pub const RATE_PAIR: Rate = Rate::per_hour(30.0);
pub const RATE_INVITE: Rate = Rate::per_minute(30.0);
pub const RATE_PUSH: Rate = Rate::new(500.0, 2000.0);
pub const RATE_AWARENESS: Rate =
    Rate::new(AWARENESS_PER_SECOND as f64, AWARENESS_PER_SECOND as f64);

pub fn limits() -> Limits {
    Limits {
        max_message_bytes: MAX_MESSAGE_BYTES,
        max_bundle_bytes: MAX_BUNDLE_BYTES,
        max_frame_bytes: MAX_FRAME_BYTES,
        awareness_per_second: AWARENESS_PER_SECOND,
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum TokenKind {
    Device,
    Identity,
}

#[derive(Debug, Clone)]
pub struct TokenInfo {
    pub kind: TokenKind,
    pub public_key: Vec<u8>,
    pub person: Vec<u8>,
    pub expires_ms: i64,
}

/// The public key a challenge was issued for, and its expiry.
type Challenge = (Vec<u8>, i64);

#[derive(Default)]
pub struct AuthState {
    /// Challenge bytes to (public key, expiry).
    challenges: Mutex<HashMap<Vec<u8>, Challenge>>,
    tokens: Mutex<HashMap<String, TokenInfo>>,
}

impl AuthState {
    pub fn new_challenge(&self, public_key: Vec<u8>) -> (Vec<u8>, i64) {
        let challenge = random_bytes::<32>().to_vec();
        let expires = now_ms() + CHALLENGE_LIFETIME_MS;
        self.challenges
            .lock()
            .expect("auth lock")
            .insert(challenge.clone(), (public_key, expires));
        (challenge, expires)
    }

    /// Consumes a challenge issued for `public_key`.
    pub fn take_challenge(&self, challenge: &[u8], public_key: &[u8]) -> bool {
        let mut map = self.challenges.lock().expect("auth lock");
        match map.remove(challenge) {
            Some((pk, expires)) => pk == public_key && expires > now_ms(),
            None => false,
        }
    }

    pub fn issue(&self, kind: TokenKind, public_key: Vec<u8>, person: Vec<u8>) -> (String, i64) {
        let token = b64(&random_bytes::<32>());
        let expires_ms = now_ms() + TOKEN_LIFETIME_MS;
        self.tokens.lock().expect("auth lock").insert(
            token.clone(),
            TokenInfo {
                kind,
                public_key,
                person,
                expires_ms,
            },
        );
        (token, expires_ms)
    }

    pub fn lookup(&self, token: &str) -> Option<TokenInfo> {
        let map = self.tokens.lock().expect("auth lock");
        map.get(token).filter(|t| t.expires_ms > now_ms()).cloned()
    }

    /// Drops every token of a key (revocation).
    pub fn revoke_key(&self, public_key: &[u8]) {
        self.tokens
            .lock()
            .expect("auth lock")
            .retain(|_, t| t.public_key != public_key);
    }

    pub fn cleanup(&self) {
        let now = now_ms();
        self.challenges
            .lock()
            .expect("auth lock")
            .retain(|_, (_, e)| *e > now);
        self.tokens
            .lock()
            .expect("auth lock")
            .retain(|_, t| t.expires_ms > now);
    }
}

pub struct AppState {
    pub cfg: Config,
    pub public_url: String,
    pub admin_token: Option<String>,
    pub blob_dir: PathBuf,
    pub store: Arc<dyn Store>,
    pub hub: Arc<Hub>,
    pub committer: Committer,
    pub metrics: Arc<Metrics>,
    pub limiter: RateLimiter,
    pub auth: AuthState,
    pub pairs: PairRegistry,
    /// Blob uploads in progress, to refuse concurrent writes to one blob.
    pub blob_busy: Mutex<HashSet<(Vec<u8>, Vec<u8>)>>,
}

impl AppState {
    /// The token from `Authorization: Bearer`.
    pub fn authenticate(&self, headers: &HeaderMap) -> Result<TokenInfo, ApiError> {
        let token = headers
            .get(header::AUTHORIZATION)
            .and_then(|v| v.to_str().ok())
            .and_then(|v| v.strip_prefix("Bearer "))
            .map(str::trim)
            .ok_or_else(|| ApiError::unauthorized("missing bearer token"))?;
        self.auth
            .lookup(token)
            .ok_or_else(|| ApiError::unauthorized("unknown or expired token"))
    }

    pub fn authenticate_device(&self, headers: &HeaderMap) -> Result<TokenInfo, ApiError> {
        let token = self.authenticate(headers)?;
        if token.kind != TokenKind::Device {
            return Err(ApiError::forbidden("this needs a device token"));
        }
        Ok(token)
    }

    /// Role of `person` in `space`: 404 for an unknown space, 403 for a
    /// non-member.
    pub async fn role(&self, space: &[u8], person: &[u8]) -> Result<i32, ApiError> {
        if self.store.space(space).await?.is_none() {
            return Err(ApiError::not_found("unknown space"));
        }
        self.store
            .member_role(space, person)
            .await?
            .ok_or_else(|| ApiError::forbidden("not a member of this space"))
    }

    pub async fn require_writer(&self, space: &[u8], person: &[u8]) -> Result<i32, ApiError> {
        let role = self.role(space, person).await?;
        if !crate::store::role_can_write(role) {
            return Err(ApiError::forbidden("readers can't write"));
        }
        Ok(role)
    }

    pub fn rate(&self, key: &str, rate: Rate) -> Result<(), ApiError> {
        self.limiter.check(key, rate).map_err(|wait| {
            Metrics::inc(&self.metrics.http_rate_limited_total);
            ApiError::rate_limited(wait)
        })
    }
}

/// An HTTP error with a JSON body (see docs/sync-protocol.md).
#[derive(Debug)]
pub struct ApiError {
    pub status: StatusCode,
    pub code: &'static str,
    pub message: String,
    pub retry_after: Option<Duration>,
}

impl ApiError {
    pub fn new(status: StatusCode, code: &'static str, message: impl Into<String>) -> ApiError {
        ApiError {
            status,
            code,
            message: message.into(),
            retry_after: None,
        }
    }
    pub fn bad_request(m: impl Into<String>) -> ApiError {
        ApiError::new(StatusCode::BAD_REQUEST, "bad_request", m)
    }
    pub fn unauthorized(m: impl Into<String>) -> ApiError {
        ApiError::new(StatusCode::UNAUTHORIZED, "unauthorized", m)
    }
    pub fn forbidden(m: impl Into<String>) -> ApiError {
        ApiError::new(StatusCode::FORBIDDEN, "forbidden", m)
    }
    pub fn not_found(m: impl Into<String>) -> ApiError {
        ApiError::new(StatusCode::NOT_FOUND, "not_found", m)
    }
    pub fn conflict(m: impl Into<String>) -> ApiError {
        ApiError::new(StatusCode::CONFLICT, "conflict", m)
    }
    pub fn too_large(m: impl Into<String>) -> ApiError {
        ApiError::new(StatusCode::PAYLOAD_TOO_LARGE, "too_large", m)
    }
    pub fn quota(m: impl Into<String>) -> ApiError {
        ApiError::new(StatusCode::INSUFFICIENT_STORAGE, "quota", m)
    }
    pub fn unavailable(m: impl Into<String>) -> ApiError {
        ApiError::new(StatusCode::SERVICE_UNAVAILABLE, "unavailable", m)
    }
    pub fn internal(m: impl Into<String>) -> ApiError {
        ApiError::new(StatusCode::INTERNAL_SERVER_ERROR, "internal", m)
    }
    pub fn rate_limited(wait: Duration) -> ApiError {
        ApiError {
            retry_after: Some(wait),
            ..ApiError::new(
                StatusCode::TOO_MANY_REQUESTS,
                "rate_limited",
                "too many requests",
            )
        }
    }
}

impl From<StoreError> for ApiError {
    fn from(err: StoreError) -> Self {
        match err {
            StoreError::Conflict(m) => ApiError::conflict(m),
            StoreError::NotFound => ApiError::not_found("not found"),
            StoreError::Forbidden(m) => ApiError::forbidden(m),
            StoreError::Full(m) => ApiError::quota(m),
            StoreError::Db(m) => {
                tracing::error!("database: {m}");
                ApiError::unavailable("storage is unavailable")
            }
        }
    }
}

impl IntoResponse for ApiError {
    fn into_response(self) -> Response {
        let body = serde_json::json!({"error": {"code": self.code, "message": self.message}});
        let mut response = (self.status, Json(body)).into_response();
        if let Some(wait) = self.retry_after {
            let secs = wait.as_secs().max(1).to_string();
            if let Ok(value) = HeaderValue::from_str(&secs) {
                response.headers_mut().insert(header::RETRY_AFTER, value);
            }
        }
        response
    }
}
