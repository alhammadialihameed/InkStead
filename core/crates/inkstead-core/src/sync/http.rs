// SPDX-License-Identifier: GPL-3.0-or-later

//! The HTTP API of an inkstead-sync server (docs/sync-protocol.md 4).

use std::net::IpAddr;
use std::sync::Mutex;
use std::time::Duration;

use inkstead_sync_proto::Message as _;
use inkstead_sync_proto::signing::{auth_signing_bytes, device_entry_signing_bytes};
use inkstead_sync_proto::v1::{DeviceAction, DeviceListEntry};
use reqwest::{Method, StatusCode};
use serde_json::{Value, json};

use super::crypto::{SignKey, verify};
use crate::error::{Error, Result};
use crate::util::{b64_decode, b64_encode, now_ms};

/// Checks a server URL and returns it without a trailing `/`. Plain
/// `http://` is accepted only for this computer and the local network.
pub(crate) fn normalize_server_url(url: &str) -> Result<String> {
    let trimmed = url.trim().trim_end_matches('/');
    let parsed = reqwest::Url::parse(trimmed)
        .map_err(|_| Error::InvalidArgument(format!("{url:?} is not a server address")))?;
    let host = parsed
        .host_str()
        .ok_or_else(|| Error::InvalidArgument(format!("{url:?} has no host")))?
        .trim_matches(['[', ']'])
        .to_owned();
    match parsed.scheme() {
        "https" => {}
        "http" => {
            let local = match host.parse::<IpAddr>() {
                Ok(IpAddr::V4(ip)) => ip.is_loopback() || ip.is_private() || ip.is_link_local(),
                Ok(IpAddr::V6(ip)) => ip.is_loopback() || (ip.segments()[0] & 0xfe00) == 0xfc00,
                Err(_) => host == "localhost" || host.ends_with(".local"),
            };
            if !local {
                return Err(Error::InvalidArgument(
                    "the server address must start with https://".into(),
                ));
            }
        }
        _ => {
            return Err(Error::InvalidArgument(format!(
                "{url:?} is not an http or https address"
            )));
        }
    }
    Ok(trimmed.to_owned())
}

/// The invite token in a server URL (`https://host/...?invite=` or an
/// `inkstead://server?u=...&t=...` link), and the server URL without it.
pub(crate) fn split_invite(url: &str) -> (String, Option<String>) {
    let url = url.trim();
    if let Ok(parsed) = reqwest::Url::parse(url) {
        if parsed.scheme() == "inkstead" {
            let mut server = None;
            let mut token = None;
            for (k, v) in parsed.query_pairs() {
                match k.as_ref() {
                    "u" => server = Some(v.into_owned()),
                    "t" => token = Some(v.into_owned()),
                    _ => {}
                }
            }
            return (server.unwrap_or_default(), token);
        }
        if let Some((_, token)) = parsed.query_pairs().find(|(k, _)| k == "invite") {
            // `https://host/<any page>?invite=<token>`: the server is the origin.
            return (
                parsed.origin().ascii_serialization(),
                Some(token.into_owned()),
            );
        }
    }
    (url.to_owned(), None)
}

/// A request body and its extra headers.
pub(crate) type BytesBody = (Vec<u8>, Vec<(&'static str, String)>);
/// One device in the person's signed list.
#[derive(Clone, Debug)]
pub(crate) struct ListedDevice {
    pub device_pk: Vec<u8>,
    pub box_pk: Vec<u8>,
    pub sealed_meta: Vec<u8>,
    pub added_ms: i64,
    pub last_seen_ms: i64,
    pub revoked: bool,
}

/// The person's device list, checked against the identity key.
#[derive(Clone, Debug, Default)]
pub(crate) struct DeviceList {
    pub devices: Vec<ListedDevice>,
    /// Index and hash of the newest entry, for the next one.
    pub next_idx: u64,
    pub head_hash: Vec<u8>,
}

impl DeviceList {
    pub fn active(&self) -> impl Iterator<Item = &ListedDevice> {
        self.devices.iter().filter(|d| !d.revoked)
    }

    pub fn is_active(&self, device_pk: &[u8]) -> bool {
        self.active().any(|d| d.device_pk == device_pk)
    }
}

pub(crate) struct Api {
    pub base: String,
    client: reqwest::Client,
    token: Mutex<Option<(String, i64)>>,
}

fn sync_err(message: impl Into<String>) -> Error {
    Error::Sync(message.into())
}

fn field(value: &Value, key: &str) -> Result<Vec<u8>> {
    value
        .get(key)
        .and_then(Value::as_str)
        .and_then(b64_decode)
        .ok_or_else(|| sync_err(format!("the server sent no {key}")))
}

impl Api {
    pub fn new(server_url: &str) -> Result<Self> {
        let base = normalize_server_url(server_url)?;
        let client = reqwest::Client::builder()
            .connect_timeout(Duration::from_secs(10))
            .timeout(Duration::from_secs(120))
            .user_agent(concat!("inkstead-core/", env!("CARGO_PKG_VERSION")))
            .build()
            .map_err(|e| sync_err(format!("cannot start HTTP: {e}")))?;
        Ok(Api {
            base,
            client,
            token: Mutex::new(None),
        })
    }

    /// The WebSocket URL for a path.
    pub fn ws_url(&self, path: &str) -> String {
        let rest = self
            .base
            .strip_prefix("https://")
            .map(|r| format!("wss://{r}"))
            .or_else(|| {
                self.base
                    .strip_prefix("http://")
                    .map(|r| format!("ws://{r}"))
            })
            .unwrap_or_else(|| self.base.clone());
        format!("{rest}{path}")
    }

    pub fn set_token(&self, token: String, expires_ms: i64) {
        *self.token.lock().unwrap_or_else(|e| e.into_inner()) = Some((token, expires_ms));
    }

    fn cached_token(&self) -> Option<String> {
        let slot = self.token.lock().unwrap_or_else(|e| e.into_inner());
        slot.as_ref()
            .filter(|(_, exp)| *exp > now_ms() + 60_000)
            .map(|(t, _)| t.clone())
    }

    async fn send(
        &self,
        method: Method,
        path: &str,
        token: Option<&str>,
        body: Option<Body>,
    ) -> Result<(StatusCode, reqwest::header::HeaderMap, Vec<u8>)> {
        let mut req = self.client.request(method, format!("{}{path}", self.base));
        if let Some(token) = token {
            req = req.bearer_auth(token);
        }
        match body {
            Some(Body::Json(v)) => {
                req = req
                    .header("content-type", "application/json")
                    .body(v.to_string());
            }
            Some(Body::Bytes(b, headers)) => {
                req = req.header("content-type", "application/octet-stream");
                for (k, v) in headers {
                    req = req.header(k, v);
                }
                req = req.body(b);
            }
            None => {}
        }
        let resp = req
            .send()
            .await
            .map_err(|e| sync_err(format!("cannot reach the server: {}", short_error(&e))))?;
        let status = resp.status();
        let headers = resp.headers().clone();
        let bytes = resp
            .bytes()
            .await
            .map_err(|e| sync_err(format!("the connection broke: {}", short_error(&e))))?
            .to_vec();
        if !status.is_success() {
            let message = serde_json::from_slice::<Value>(&bytes)
                .ok()
                .and_then(|v| v["error"]["message"].as_str().map(str::to_owned))
                .unwrap_or_else(|| format!("the server answered {status}"));
            return Err(Error::Sync(message));
        }
        Ok((status, headers, bytes))
    }

    pub async fn json(
        &self,
        method: Method,
        path: &str,
        token: Option<&str>,
        body: Option<Value>,
    ) -> Result<Value> {
        let (_, _, bytes) = self.send(method, path, token, body.map(Body::Json)).await?;
        if bytes.is_empty() {
            return Ok(Value::Null);
        }
        serde_json::from_slice(&bytes).map_err(|_| sync_err("the server sent an unreadable answer"))
    }

    pub async fn bytes(
        &self,
        method: Method,
        path: &str,
        token: Option<&str>,
        body: Option<BytesBody>,
    ) -> Result<(StatusCode, Vec<u8>)> {
        let (status, _, bytes) = self
            .send(method, path, token, body.map(|(b, h)| Body::Bytes(b, h)))
            .await?;
        Ok((status, bytes))
    }

    /// True when the server has the complete blob at `path` (`HEAD`).
    pub async fn blob_complete(&self, path: &str, token: &str) -> bool {
        match self.send(Method::HEAD, path, Some(token), None).await {
            Ok((_, headers, _)) => {
                headers.get("upload-complete").and_then(|v| v.to_str().ok()) == Some("?1")
            }
            Err(_) => false,
        }
    }

    /// Sends `DELETE` and treats `404 Not Found` as already gone.
    pub async fn delete_if_present(&self, path: &str, token: &str) -> Result<()> {
        let resp = self
            .client
            .request(Method::DELETE, format!("{}{path}", self.base))
            .bearer_auth(token)
            .send()
            .await
            .map_err(|e| sync_err(format!("cannot reach the server: {}", short_error(&e))))?;
        let status = resp.status();
        if status.is_success() || status == StatusCode::NOT_FOUND {
            return Ok(());
        }
        let bytes = resp
            .bytes()
            .await
            .map_err(|e| sync_err(format!("the connection broke: {}", short_error(&e))))?;
        let message = serde_json::from_slice::<Value>(&bytes)
            .ok()
            .and_then(|v| v["error"]["message"].as_str().map(str::to_owned))
            .unwrap_or_else(|| format!("the server answered {status}"));
        Err(Error::Sync(message))
    }

    /// A fresh challenge for `public_key`.
    pub async fn challenge(&self, public_key: &[u8]) -> Result<Vec<u8>> {
        let v = self
            .json(
                Method::POST,
                "/v1/auth/challenge",
                None,
                Some(json!({ "public_key": b64_encode(public_key) })),
            )
            .await?;
        field(&v, "challenge")
    }

    /// The authentication signature over a challenge.
    pub fn auth_signature(&self, key: &SignKey, challenge: &[u8], time_ms: i64) -> Vec<u8> {
        key.sign(&auth_signing_bytes(
            challenge,
            &key.public,
            time_ms,
            &self.base,
        ))
    }

    /// A bearer token for `key` (a device key or an identity key).
    pub async fn login(&self, key: &SignKey) -> Result<(String, i64)> {
        let challenge = self.challenge(&key.public).await?;
        let time_ms = now_ms();
        let v = self
            .json(
                Method::POST,
                "/v1/auth/token",
                None,
                Some(json!({
                    "public_key": b64_encode(&key.public),
                    "challenge": b64_encode(&challenge),
                    "time_ms": time_ms,
                    "server_url": self.base,
                    "signature": b64_encode(&self.auth_signature(key, &challenge, time_ms)),
                })),
            )
            .await?;
        let token = v["token"]
            .as_str()
            .ok_or_else(|| sync_err("the server sent no token"))?
            .to_owned();
        let expires = v["expires_ms"].as_i64().unwrap_or(now_ms() + 3_000_000);
        Ok((token, expires))
    }

    /// The device's token, fetched when it is missing or about to expire.
    pub async fn device_token(&self, device: &SignKey) -> Result<String> {
        if let Some(token) = self.cached_token() {
            return Ok(token);
        }
        let (token, expires) = self.login(device).await?;
        self.set_token(token.clone(), expires);
        Ok(token)
    }

    /// Reads and checks the person's device list.
    pub async fn device_list(&self, token: &str, person_id: &[u8]) -> Result<DeviceList> {
        let v = self
            .json(
                Method::GET,
                &format!("/v1/persons/{}/devices", b64_encode(person_id)),
                Some(token),
                None,
            )
            .await?;
        parse_device_list(person_id, &v)
    }

    /// Appends one entry to the person's device list.
    #[allow(clippy::too_many_arguments)]
    pub async fn append_device_entry(
        &self,
        token: &str,
        identity: &SignKey,
        list: &DeviceList,
        action: DeviceAction,
        device_pk: &[u8],
        box_pk: &[u8],
        sealed_meta: Vec<u8>,
    ) -> Result<()> {
        let entry = DeviceListEntry {
            idx: list.next_idx,
            prev_hash: list.head_hash.clone(),
            action: action as i32,
            device_pk: device_pk.to_vec(),
            box_pk: box_pk.to_vec(),
            at_ms: now_ms(),
            sealed_meta,
        };
        let bytes = entry.encode_to_vec();
        let sig = identity.sign(&device_entry_signing_bytes(&bytes));
        self.json(
            Method::PUT,
            &format!("/v1/persons/{}/devices", b64_encode(&identity.public)),
            Some(token),
            Some(json!({ "entries": [{ "entry": b64_encode(&bytes), "sig": b64_encode(&sig) }] })),
        )
        .await?;
        Ok(())
    }

    /// The sealed library keys for a device, oldest epoch first.
    pub async fn keyboxes(
        &self,
        token: &str,
        space_id: &[u8],
        device_pk: &[u8],
    ) -> Result<Vec<(u32, Vec<u8>)>> {
        let v = self
            .json(
                Method::GET,
                &format!(
                    "/v1/spaces/{}/keyboxes/{}",
                    b64_encode(space_id),
                    b64_encode(device_pk)
                ),
                Some(token),
                None,
            )
            .await?;
        Ok(v["keyboxes"]
            .as_array()
            .into_iter()
            .flatten()
            .filter_map(|k| {
                let epoch = u32::try_from(k["epoch"].as_u64()?).ok()?;
                Some((epoch, k["sealed"].as_str().and_then(b64_decode)?))
            })
            .collect())
    }

    pub async fn put_keybox(
        &self,
        token: &str,
        space_id: &[u8],
        device_pk: &[u8],
        epoch: u32,
        sealed: &[u8],
    ) -> Result<()> {
        self.json(
            Method::PUT,
            &format!(
                "/v1/spaces/{}/keyboxes/{}",
                b64_encode(space_id),
                b64_encode(device_pk)
            ),
            Some(token),
            Some(json!({ "epoch": epoch, "sealed": b64_encode(sealed) })),
        )
        .await?;
        Ok(())
    }
}

/// Checks a device list as the server sends it (`entries` and `devices`)
/// against the person's identity key.
pub(crate) fn parse_device_list(person_id: &[u8], v: &Value) -> Result<DeviceList> {
    let mut list = DeviceList::default();
    let mut prev: Vec<u8> = Vec::new();
    let mut entries: Vec<DeviceListEntry> = Vec::new();
    for (i, item) in v["entries"].as_array().into_iter().flatten().enumerate() {
        let bytes = field(item, "entry")?;
        let sig = field(item, "sig")?;
        if !verify(person_id, &device_entry_signing_bytes(&bytes), &sig) {
            return Err(sync_err("the device list has a bad signature"));
        }
        let entry = DeviceListEntry::decode(bytes.as_slice())
            .map_err(|_| sync_err("the device list can't be read"))?;
        if entry.idx != i as u64 || entry.prev_hash != prev {
            return Err(sync_err("the device list is not a valid chain"));
        }
        prev = blake3::hash(&bytes).as_bytes().to_vec();
        entries.push(entry);
    }
    list.next_idx = entries.len() as u64;
    list.head_hash = prev;
    let seen: std::collections::HashMap<Vec<u8>, i64> = v["devices"]
        .as_array()
        .into_iter()
        .flatten()
        .filter_map(|d| {
            let pk = d["device_pk"].as_str().and_then(b64_decode)?;
            Some((pk, d["last_seen_ms"].as_i64().unwrap_or(0)))
        })
        .collect();
    for entry in entries {
        match DeviceAction::try_from(entry.action) {
            Ok(DeviceAction::Add) => {
                list.devices.retain(|d| d.device_pk != entry.device_pk);
                list.devices.push(ListedDevice {
                    added_ms: entry.at_ms,
                    last_seen_ms: seen.get(&entry.device_pk).copied().unwrap_or(0),
                    device_pk: entry.device_pk,
                    box_pk: entry.box_pk,
                    sealed_meta: entry.sealed_meta,
                    revoked: false,
                });
            }
            Ok(DeviceAction::Remove) => {
                for d in &mut list.devices {
                    if d.device_pk == entry.device_pk {
                        d.revoked = true;
                    }
                }
            }
            _ => {}
        }
    }
    Ok(list)
}

enum Body {
    Json(Value),
    Bytes(Vec<u8>, Vec<(&'static str, String)>),
}

fn short_error(e: &reqwest::Error) -> String {
    if e.is_timeout() {
        "timed out".into()
    } else if e.is_connect() {
        "no connection".into()
    } else {
        let text = e.to_string();
        text.chars().take(200).collect()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn server_urls() {
        assert_eq!(
            normalize_server_url("https://sync.example.com/").unwrap(),
            "https://sync.example.com"
        );
        assert!(normalize_server_url("http://127.0.0.1:8080").is_ok());
        assert!(normalize_server_url("http://192.168.1.20:8080").is_ok());
        assert!(normalize_server_url("http://10.0.2.2:8080").is_ok());
        assert!(normalize_server_url("http://nas.local").is_ok());
        assert!(normalize_server_url("http://sync.example.com").is_err());
        assert!(normalize_server_url("ftp://x").is_err());
        let (url, token) = split_invite("inkstead://server?u=https%3A%2F%2Fsync.example.com&t=abc");
        assert_eq!(url, "https://sync.example.com");
        assert_eq!(token.as_deref(), Some("abc"));
        let (url, token) = split_invite("https://sync.example.com/join?invite=xyz");
        assert_eq!(url, "https://sync.example.com");
        let (url, _) = split_invite("http://127.0.0.1:8080/?invite=q");
        assert_eq!(url, "http://127.0.0.1:8080");
        assert_eq!(token.as_deref(), Some("xyz"));
    }
}
