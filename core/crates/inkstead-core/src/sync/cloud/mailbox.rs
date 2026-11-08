// SPDX-License-Identifier: GPL-3.0-or-later

//! The provider as a dumb mailbox (SYN-29): put, get, delete and list
//! files in the app's own folder, and learn cheaply what changed.
//!
//! - Google Drive v3, `appDataFolder` (scope `drive.appdata`). Drive has
//!   no paths, so a file's name is its whole path (`<space>/log/...`).
//!   Changes come from `changes.list` with a page token.
//! - Dropbox v2, app folder. Paths are real; changes come from
//!   `list_folder/continue`, and `list_folder/longpoll` waits for them.
//! - OneDrive through Microsoft Graph, the app folder (`special/approot`,
//!   scope `Files.ReadWrite.AppFolder`). Paths are real; changes come from
//!   `delta`, which names items by id, so the folder tree is kept to turn
//!   ids into paths.
//! - iCloud (M8): a folder in the app's iCloud container. The core reads
//!   and writes it like any folder and iCloud moves the files; changes are
//!   found by listing it. Files iCloud has not downloaded yet show as
//!   `.name.icloud` and are left out until they arrive.

use std::collections::HashMap;
use std::fs;
use std::path::{Component, Path, PathBuf};
use std::sync::{Arc, Mutex};
use std::time::Duration;

use reqwest::{Method, RequestBuilder, StatusCode};
use serde_json::{Value, json};

use super::Fail;
use super::davbox::DavBox;
use super::oauth::{self, Endpoints, Tokens, http};
use crate::sync::transport::CloudProvider;
use crate::util::now_ms;

type R<T> = std::result::Result<T, Fail>;

/// The signed-in account: tokens, refreshed when needed.
pub(crate) struct Account {
    pub provider: CloudProvider,
    pub endpoints: Endpoints,
    pub client_id: String,
    tokens: Mutex<Tokens>,
    refresh_lock: tokio::sync::Mutex<()>,
    on_refresh: Box<dyn Fn(&Tokens) + Send + Sync>,
}

impl Account {
    pub(crate) fn new(
        provider: CloudProvider,
        endpoints: Endpoints,
        client_id: String,
        tokens: Tokens,
        on_refresh: Box<dyn Fn(&Tokens) + Send + Sync>,
    ) -> Self {
        Account {
            provider,
            endpoints,
            client_id,
            tokens: Mutex::new(tokens),
            refresh_lock: tokio::sync::Mutex::new(()),
            on_refresh,
        }
    }

    pub(crate) fn tokens(&self) -> Tokens {
        self.tokens
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .clone()
    }

    async fn refresh(&self, stale: &str) -> R<()> {
        let _guard = self.refresh_lock.lock().await;
        let current = self.tokens();
        if current.access_token != stale {
            return Ok(());
        }
        if current.refresh_token.is_empty() {
            return Err(Fail::Auth("no refresh token".into()));
        }
        let fresh =
            oauth::refresh(&self.endpoints, &self.client_id, &current.refresh_token).await?;
        *self.tokens.lock().unwrap_or_else(|e| e.into_inner()) = fresh.clone();
        (self.on_refresh)(&fresh);
        Ok(())
    }

    async fn token(&self) -> R<String> {
        let t = self.tokens();
        if t.expires_ms < now_ms() + 60_000 {
            self.refresh(&t.access_token).await?;
        }
        Ok(self.tokens().access_token)
    }

    /// Sends a request with the access token; on 401 refreshes once and
    /// tries again.
    async fn call(&self, build: impl Fn(&str) -> RequestBuilder) -> R<(StatusCode, Vec<u8>)> {
        let mut retried = false;
        loop {
            let token = self.token().await?;
            let resp = build(&token)
                .send()
                .await
                .map_err(|e| Fail::Net(short(&e.to_string())))?;
            let status = resp.status();
            let body = resp
                .bytes()
                .await
                .map_err(|e| Fail::Net(short(&e.to_string())))?
                .to_vec();
            if status == StatusCode::UNAUTHORIZED {
                if retried {
                    return Err(Fail::Auth("the provider refused the token".into()));
                }
                retried = true;
                self.refresh(&token).await?;
                continue;
            }
            if status == StatusCode::TOO_MANY_REQUESTS || status.is_server_error() {
                return Err(Fail::Busy(status.to_string()));
            }
            if status == StatusCode::FORBIDDEN
                && String::from_utf8_lossy(&body).contains("ateLimit")
            {
                return Err(Fail::Busy(status.to_string()));
            }
            if status == StatusCode::INSUFFICIENT_STORAGE
                || String::from_utf8_lossy(&body).contains("insufficient_space")
                || String::from_utf8_lossy(&body).contains("storageQuotaExceeded")
            {
                return Err(Fail::Full);
            }
            return Ok((status, body));
        }
    }
}

fn short(text: &str) -> String {
    text.chars().take(160).collect()
}

fn ok(status: StatusCode, body: &[u8], what: &str) -> R<()> {
    if status.is_success() {
        Ok(())
    } else {
        Err(Fail::Other(format!(
            "{what} answered {status}: {}",
            short(&String::from_utf8_lossy(body))
        )))
    }
}

fn parse(body: &[u8]) -> R<Value> {
    serde_json::from_slice(body).map_err(|_| Fail::Other("unreadable answer".into()))
}

pub(crate) enum Mailbox {
    Drive(Drive),
    Dropbox(Dropbox),
    OneDrive(OneDrive),
    Folder(Folder),
    WebDav(DavBox),
}

pub(crate) struct Drive {
    account: Arc<Account>,
    ids: Mutex<HashMap<String, String>>,
    page_token: Mutex<Option<String>>,
}

pub(crate) struct Dropbox {
    account: Arc<Account>,
    cursor: Mutex<Option<String>>,
}

pub(crate) struct OneDrive {
    account: Arc<Account>,
    tree: Mutex<ItemTree>,
    /// The `@odata.deltaLink` of the last listing.
    delta: Mutex<Option<String>>,
}

/// The items of the app folder as `delta` reported them.
#[derive(Default)]
struct ItemTree {
    /// The app folder's own id.
    root: String,
    /// Item id to (name, parent id).
    items: HashMap<String, (String, String)>,
}

impl ItemTree {
    /// The path below the app folder, or `None` while a parent is unknown.
    fn path(&self, id: &str) -> Option<String> {
        let mut names = Vec::new();
        let mut at = id;
        for _ in 0..64 {
            if at == self.root {
                names.reverse();
                return Some(names.join("/"));
            }
            let (name, parent) = self.items.get(at)?;
            names.push(name.as_str());
            at = parent;
        }
        None
    }
}

impl Mailbox {
    pub(crate) fn new(account: Arc<Account>) -> Self {
        match account.provider {
            CloudProvider::GoogleDrive => Mailbox::Drive(Drive {
                account,
                ids: Mutex::new(HashMap::new()),
                page_token: Mutex::new(None),
            }),
            CloudProvider::Dropbox => Mailbox::Dropbox(Dropbox {
                account,
                cursor: Mutex::new(None),
            }),
            CloudProvider::OneDrive => Mailbox::OneDrive(OneDrive {
                account,
                tree: Mutex::new(ItemTree::default()),
                delta: Mutex::new(None),
            }),
            // Folder providers are made with `Mailbox::folder`, WebDAV
            // with `Mailbox::webdav`.
            CloudProvider::ICloud | CloudProvider::WebDav => Mailbox::folder(PathBuf::new()),
        }
    }

    /// A mailbox in a folder on the device (iCloud).
    pub(crate) fn folder(root: PathBuf) -> Self {
        Mailbox::Folder(Folder {
            root,
            seen: Mutex::new(HashMap::new()),
        })
    }

    /// A mailbox in the `Inkstead Sync` folder of a WebDAV server.
    pub(crate) fn webdav(dav: crate::backup::webdav::Dav) -> Self {
        Mailbox::WebDav(DavBox::new(dav))
    }

    /// How often to look for changes when nothing wakes the link; `None`
    /// for the usual pace.
    pub(crate) fn poll(&self) -> Option<Duration> {
        match self {
            Mailbox::WebDav(d) => Some(d.poll()),
            _ => None,
        }
    }

    /// Every file path, and from now on [`Mailbox::changes`] reports what
    /// changed after this listing.
    pub(crate) async fn list_all(&self) -> R<Vec<String>> {
        match self {
            Mailbox::Drive(d) => d.list_all().await,
            Mailbox::Dropbox(d) => d.list_all().await,
            Mailbox::OneDrive(d) => d.list_all().await,
            Mailbox::Folder(d) => d.list_all(),
            Mailbox::WebDav(d) => d.list_all().await,
        }
    }

    /// Paths added or changed since the last listing.
    pub(crate) async fn changes(&self) -> R<Vec<String>> {
        match self {
            Mailbox::Drive(d) => d.changes().await,
            Mailbox::Dropbox(d) => d.changes().await,
            Mailbox::OneDrive(d) => d.changes().await,
            Mailbox::Folder(d) => d.changes(),
            Mailbox::WebDav(d) => d.changes().await,
        }
    }

    /// Waits until something may have changed (Dropbox long poll), at most
    /// `max`. Drive and OneDrive have no long poll: they just wait.
    pub(crate) async fn wait(&self, max: Duration) -> R<()> {
        match self {
            Mailbox::Drive(_) | Mailbox::OneDrive(_) | Mailbox::Folder(_) | Mailbox::WebDav(_) => {
                tokio::time::sleep(max).await;
                Ok(())
            }
            Mailbox::Dropbox(d) => d.wait(max).await,
        }
    }

    pub(crate) async fn get(&self, path: &str) -> R<Option<Vec<u8>>> {
        match self {
            Mailbox::Drive(d) => d.get(path).await,
            Mailbox::Dropbox(d) => d.get(path).await,
            Mailbox::OneDrive(d) => d.get(path).await,
            Mailbox::Folder(d) => d.get(path),
            Mailbox::WebDav(d) => d.get(path).await,
        }
    }

    /// Creates or replaces a file.
    pub(crate) async fn put(&self, path: &str, bytes: Vec<u8>) -> R<()> {
        match self {
            Mailbox::Drive(d) => d.put(path, bytes).await,
            Mailbox::Dropbox(d) => d.put(path, bytes).await,
            Mailbox::OneDrive(d) => d.put(path, bytes).await,
            Mailbox::Folder(d) => d.put(path, &bytes),
            Mailbox::WebDav(d) => d.put(path, bytes).await,
        }
    }

    pub(crate) async fn delete(&self, path: &str) -> R<()> {
        match self {
            Mailbox::Drive(d) => d.delete(path).await,
            Mailbox::Dropbox(d) => d.delete(path).await,
            Mailbox::OneDrive(d) => d.delete(path).await,
            Mailbox::Folder(d) => d.delete(path),
            Mailbox::WebDav(d) => d.delete(path).await,
        }
    }

    pub(crate) fn is_dropbox(&self) -> bool {
        matches!(self, Mailbox::Dropbox(_))
    }
}

impl Drive {
    fn api(&self) -> &str {
        &self.account.endpoints.api
    }

    async fn list_all(&self) -> R<Vec<String>> {
        let (status, body) = self
            .account
            .call(|t| {
                http()
                    .get(format!("{}/drive/v3/changes/startPageToken", self.api()))
                    .bearer_auth(t)
            })
            .await?;
        ok(status, &body, "Drive")?;
        let start = parse(&body)?["startPageToken"]
            .as_str()
            .unwrap_or_default()
            .to_owned();
        let mut out = Vec::new();
        let mut ids = HashMap::new();
        let mut page: Option<String> = None;
        loop {
            let page_now = page.clone();
            let (status, body) = self
                .account
                .call(|t| {
                    let mut q = vec![
                        ("spaces", "appDataFolder".to_owned()),
                        ("pageSize", "1000".to_owned()),
                        ("fields", "nextPageToken,files(id,name)".to_owned()),
                    ];
                    if let Some(p) = &page_now {
                        q.push(("pageToken", p.clone()));
                    }
                    http()
                        .get(format!("{}/drive/v3/files", self.api()))
                        .query(&q)
                        .bearer_auth(t)
                })
                .await?;
            ok(status, &body, "Drive")?;
            let v = parse(&body)?;
            for f in v["files"].as_array().into_iter().flatten() {
                if let (Some(id), Some(name)) = (f["id"].as_str(), f["name"].as_str()) {
                    ids.insert(name.to_owned(), id.to_owned());
                    out.push(name.to_owned());
                }
            }
            match v["nextPageToken"].as_str() {
                Some(p) => page = Some(p.to_owned()),
                None => break,
            }
        }
        *self.ids.lock().unwrap_or_else(|e| e.into_inner()) = ids;
        *self.page_token.lock().unwrap_or_else(|e| e.into_inner()) = Some(start);
        Ok(out)
    }

    async fn changes(&self) -> R<Vec<String>> {
        let Some(mut token) = self
            .page_token
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .clone()
        else {
            return self.list_all().await;
        };
        let mut out = Vec::new();
        loop {
            let token_now = token.clone();
            let (status, body) = self
                .account
                .call(|t| {
                    http()
                        .get(format!("{}/drive/v3/changes", self.api()))
                        .query(&[
                            ("pageToken", token_now.as_str()),
                            ("spaces", "appDataFolder"),
                            ("pageSize", "1000"),
                            (
                                "fields",
                                "nextPageToken,newStartPageToken,changes(fileId,removed,file(id,name,trashed))",
                            ),
                        ])
                        .bearer_auth(t)
                })
                .await?;
            ok(status, &body, "Drive")?;
            let v = parse(&body)?;
            for c in v["changes"].as_array().into_iter().flatten() {
                let removed = c["removed"].as_bool().unwrap_or(false)
                    || c["file"]["trashed"].as_bool().unwrap_or(false);
                let id = c["fileId"].as_str().unwrap_or_default().to_owned();
                let mut ids = self.ids.lock().unwrap_or_else(|e| e.into_inner());
                if removed {
                    ids.retain(|_, v| *v != id);
                } else if let Some(name) = c["file"]["name"].as_str() {
                    ids.insert(name.to_owned(), id);
                    out.push(name.to_owned());
                }
            }
            if let Some(next) = v["nextPageToken"].as_str() {
                token = next.to_owned();
                continue;
            }
            if let Some(new_start) = v["newStartPageToken"].as_str() {
                token = new_start.to_owned();
            }
            break;
        }
        *self.page_token.lock().unwrap_or_else(|e| e.into_inner()) = Some(token);
        Ok(out)
    }

    fn id_of(&self, path: &str) -> Option<String> {
        self.ids
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .get(path)
            .cloned()
    }

    async fn find(&self, path: &str) -> R<Option<String>> {
        if let Some(id) = self.id_of(path) {
            return Ok(Some(id));
        }
        let q = format!(
            "name = '{}'",
            path.replace('\\', "\\\\").replace('\'', "\\'")
        );
        let (status, body) = self
            .account
            .call(|t| {
                http()
                    .get(format!("{}/drive/v3/files", self.api()))
                    .query(&[
                        ("spaces", "appDataFolder"),
                        ("q", q.as_str()),
                        ("fields", "files(id,name)"),
                    ])
                    .bearer_auth(t)
            })
            .await?;
        ok(status, &body, "Drive")?;
        let id = parse(&body)?["files"]
            .as_array()
            .and_then(|a| a.first())
            .and_then(|f| f["id"].as_str())
            .map(str::to_owned);
        if let Some(id) = &id {
            self.ids
                .lock()
                .unwrap_or_else(|e| e.into_inner())
                .insert(path.to_owned(), id.clone());
        }
        Ok(id)
    }

    async fn get(&self, path: &str) -> R<Option<Vec<u8>>> {
        let Some(id) = self.find(path).await? else {
            return Ok(None);
        };
        let (status, body) = self
            .account
            .call(|t| {
                http()
                    .get(format!("{}/drive/v3/files/{id}", self.api()))
                    .query(&[("alt", "media")])
                    .bearer_auth(t)
            })
            .await?;
        if status == StatusCode::NOT_FOUND {
            self.ids
                .lock()
                .unwrap_or_else(|e| e.into_inner())
                .remove(path);
            return Ok(None);
        }
        ok(status, &body, "Drive")?;
        Ok(Some(body))
    }

    async fn put(&self, path: &str, bytes: Vec<u8>) -> R<()> {
        let content = &self.account.endpoints.content;
        if let Some(id) = self.id_of(path) {
            let (status, body) = self
                .account
                .call(|t| {
                    http()
                        .request(
                            Method::PATCH,
                            format!("{content}/upload/drive/v3/files/{id}"),
                        )
                        .query(&[("uploadType", "media")])
                        .header("content-type", "application/octet-stream")
                        .body(bytes.clone())
                        .bearer_auth(t)
                })
                .await?;
            if status != StatusCode::NOT_FOUND {
                return ok(status, &body, "Drive");
            }
            self.ids
                .lock()
                .unwrap_or_else(|e| e.into_inner())
                .remove(path);
        }
        let boundary = format!(
            "inkstead{}",
            crate::util::hex(&crate::sync::crypto::random::<8>())
        );
        let meta = json!({ "name": path, "parents": ["appDataFolder"] }).to_string();
        let mut multipart = Vec::with_capacity(bytes.len() + 512);
        multipart.extend_from_slice(
            format!(
                "--{boundary}\r\ncontent-type: application/json; charset=UTF-8\r\n\r\n{meta}\r\n--{boundary}\r\ncontent-type: application/octet-stream\r\n\r\n"
            )
            .as_bytes(),
        );
        multipart.extend_from_slice(&bytes);
        multipart.extend_from_slice(format!("\r\n--{boundary}--\r\n").as_bytes());
        let (status, body) = self
            .account
            .call(|t| {
                http()
                    .post(format!("{content}/upload/drive/v3/files"))
                    .query(&[("uploadType", "multipart"), ("fields", "id")])
                    .header(
                        "content-type",
                        format!("multipart/related; boundary={boundary}"),
                    )
                    .body(multipart.clone())
                    .bearer_auth(t)
            })
            .await?;
        ok(status, &body, "Drive")?;
        if let Some(id) = parse(&body)?["id"].as_str() {
            self.ids
                .lock()
                .unwrap_or_else(|e| e.into_inner())
                .insert(path.to_owned(), id.to_owned());
        }
        Ok(())
    }

    async fn delete(&self, path: &str) -> R<()> {
        let Some(id) = self.find(path).await? else {
            return Ok(());
        };
        let (status, body) = self
            .account
            .call(|t| {
                http()
                    .delete(format!("{}/drive/v3/files/{id}", self.api()))
                    .bearer_auth(t)
            })
            .await?;
        self.ids
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .remove(path);
        if status == StatusCode::NOT_FOUND {
            return Ok(());
        }
        ok(status, &body, "Drive")
    }
}

/// `Dropbox-API-Arg` must be ASCII; JSON escapes anything else.
fn api_arg(v: &Value) -> String {
    let mut out = String::new();
    for c in v.to_string().chars() {
        if c.is_ascii() {
            out.push(c);
        } else {
            let mut buf = [0u16; 2];
            for u in c.encode_utf16(&mut buf) {
                out.push_str(&format!("\\u{u:04x}"));
            }
        }
    }
    out
}

fn dropbox_path(path: &str) -> String {
    format!("/{}", path.trim_start_matches('/'))
}

impl Dropbox {
    fn entries(v: &Value, out: &mut Vec<String>) {
        for e in v["entries"].as_array().into_iter().flatten() {
            if e[".tag"].as_str() == Some("file")
                && let Some(p) = e["path_display"].as_str().or(e["path_lower"].as_str())
            {
                out.push(p.trim_start_matches('/').to_owned());
            }
        }
    }

    async fn rpc(&self, path: &str, arg: Value) -> R<(StatusCode, Vec<u8>)> {
        let api = &self.account.endpoints.api;
        let body = arg.to_string();
        self.account
            .call(|t| {
                http()
                    .post(format!("{api}{path}"))
                    .header("content-type", "application/json")
                    .body(body.clone())
                    .bearer_auth(t)
            })
            .await
    }

    async fn drain(&self, mut v: Value, out: &mut Vec<String>) -> R<()> {
        loop {
            Self::entries(&v, out);
            let cursor = v["cursor"].as_str().unwrap_or_default().to_owned();
            *self.cursor.lock().unwrap_or_else(|e| e.into_inner()) = Some(cursor.clone());
            if !v["has_more"].as_bool().unwrap_or(false) {
                return Ok(());
            }
            let (status, body) = self
                .rpc("/2/files/list_folder/continue", json!({ "cursor": cursor }))
                .await?;
            ok(status, &body, "Dropbox")?;
            v = parse(&body)?;
        }
    }

    async fn list_all(&self) -> R<Vec<String>> {
        let (status, body) = self
            .rpc(
                "/2/files/list_folder",
                json!({ "path": "", "recursive": true, "include_deleted": false }),
            )
            .await?;
        ok(status, &body, "Dropbox")?;
        let mut out = Vec::new();
        self.drain(parse(&body)?, &mut out).await?;
        Ok(out)
    }

    async fn changes(&self) -> R<Vec<String>> {
        let Some(cursor) = self
            .cursor
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .clone()
        else {
            return self.list_all().await;
        };
        let (status, body) = self
            .rpc("/2/files/list_folder/continue", json!({ "cursor": cursor }))
            .await?;
        if status == StatusCode::CONFLICT {
            // The cursor was reset: start over.
            return self.list_all().await;
        }
        ok(status, &body, "Dropbox")?;
        let mut out = Vec::new();
        self.drain(parse(&body)?, &mut out).await?;
        Ok(out)
    }

    async fn wait(&self, max: Duration) -> R<()> {
        let Some(cursor) = self
            .cursor
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .clone()
        else {
            return Ok(());
        };
        let timeout = max.as_secs().clamp(30, 480);
        let notify = &self.account.endpoints.notify;
        let call = http()
            .post(format!("{notify}/2/files/list_folder/longpoll"))
            .header("content-type", "application/json")
            .body(json!({ "cursor": cursor, "timeout": timeout }).to_string())
            .timeout(Duration::from_secs(timeout + 90))
            .send();
        let resp = match tokio::time::timeout(max, call).await {
            Err(_) => return Ok(()),
            Ok(r) => r.map_err(|e| Fail::Net(short(&e.to_string())))?,
        };
        let body = resp.bytes().await.map_err(|e| Fail::Net(e.to_string()))?;
        if let Ok(v) = serde_json::from_slice::<Value>(&body)
            && let Some(backoff) = v["backoff"].as_u64()
        {
            tokio::time::sleep(Duration::from_secs(backoff.min(300))).await;
        }
        Ok(())
    }

    async fn get(&self, path: &str) -> R<Option<Vec<u8>>> {
        let content = &self.account.endpoints.content;
        let arg = api_arg(&json!({ "path": dropbox_path(path) }));
        let (status, body) = self
            .account
            .call(|t| {
                http()
                    .post(format!("{content}/2/files/download"))
                    .header("Dropbox-API-Arg", arg.clone())
                    .bearer_auth(t)
            })
            .await?;
        if status == StatusCode::CONFLICT || status == StatusCode::NOT_FOUND {
            return Ok(None);
        }
        ok(status, &body, "Dropbox")?;
        Ok(Some(body))
    }

    async fn put(&self, path: &str, bytes: Vec<u8>) -> R<()> {
        let content = &self.account.endpoints.content;
        let arg =
            api_arg(&json!({ "path": dropbox_path(path), "mode": "overwrite", "mute": true }));
        let (status, body) = self
            .account
            .call(|t| {
                http()
                    .post(format!("{content}/2/files/upload"))
                    .header("Dropbox-API-Arg", arg.clone())
                    .header("content-type", "application/octet-stream")
                    .body(bytes.clone())
                    .bearer_auth(t)
            })
            .await?;
        ok(status, &body, "Dropbox")
    }

    async fn delete(&self, path: &str) -> R<()> {
        let (status, body) = self
            .rpc("/2/files/delete_v2", json!({ "path": dropbox_path(path) }))
            .await?;
        if status == StatusCode::CONFLICT {
            return Ok(());
        }
        ok(status, &body, "Dropbox")
    }
}

/// A path below the app folder for a Graph URL: each segment
/// percent-encoded, the slashes kept.
fn graph_path(path: &str) -> String {
    path.trim_start_matches('/')
        .split('/')
        .map(|seg| {
            let mut out = String::new();
            for b in seg.bytes() {
                if b.is_ascii_alphanumeric() || b"-._~".contains(&b) {
                    out.push(b as char);
                } else {
                    out.push_str(&format!("%{b:02X}"));
                }
            }
            out
        })
        .collect::<Vec<_>>()
        .join("/")
}

impl OneDrive {
    fn api(&self) -> &str {
        &self.account.endpoints.api
    }

    fn item_url(&self, path: &str) -> String {
        format!(
            "{}/me/drive/special/approot:/{}:",
            self.api(),
            graph_path(path)
        )
    }

    /// Reads `delta` pages from `url` until the delta link; returns the
    /// files that are there now and the paths they had.
    async fn drain(&self, mut url: String) -> R<Vec<String>> {
        let mut files: Vec<String> = Vec::new();
        loop {
            let now = url.clone();
            let (status, body) = self
                .account
                .call(|t| http().get(&now).bearer_auth(t))
                .await?;
            if status == StatusCode::GONE {
                // The delta link expired: start over.
                *self.delta.lock().unwrap_or_else(|e| e.into_inner()) = None;
                return Box::pin(self.list_all()).await;
            }
            ok(status, &body, "OneDrive")?;
            let v = parse(&body)?;
            {
                let mut tree = self.tree.lock().unwrap_or_else(|e| e.into_inner());
                for item in v["value"].as_array().into_iter().flatten() {
                    let Some(id) = item["id"].as_str() else {
                        continue;
                    };
                    if id == tree.root {
                        continue;
                    }
                    if item.get("deleted").is_some_and(|d| !d.is_null()) {
                        tree.items.remove(id);
                        continue;
                    }
                    let (Some(name), Some(parent)) = (
                        item["name"].as_str(),
                        item["parentReference"]["id"].as_str(),
                    ) else {
                        continue;
                    };
                    tree.items
                        .insert(id.to_owned(), (name.to_owned(), parent.to_owned()));
                    if item.get("file").is_some_and(|f| !f.is_null()) {
                        files.push(id.to_owned());
                    }
                }
            }
            if let Some(next) = v["@odata.nextLink"].as_str() {
                url = next.to_owned();
                continue;
            }
            if let Some(link) = v["@odata.deltaLink"].as_str() {
                *self.delta.lock().unwrap_or_else(|e| e.into_inner()) = Some(link.to_owned());
            }
            // Paths only now: a parent may come on a later page than its
            // children.
            let tree = self.tree.lock().unwrap_or_else(|e| e.into_inner());
            return Ok(files.iter().filter_map(|id| tree.path(id)).collect());
        }
    }

    async fn list_all(&self) -> R<Vec<String>> {
        let (status, body) = self
            .account
            .call(|t| {
                http()
                    .get(format!("{}/me/drive/special/approot", self.api()))
                    .query(&[("$select", "id")])
                    .bearer_auth(t)
            })
            .await?;
        ok(status, &body, "OneDrive")?;
        let root = parse(&body)?["id"]
            .as_str()
            .ok_or_else(|| Fail::Other("OneDrive did not name its app folder".into()))?
            .to_owned();
        *self.tree.lock().unwrap_or_else(|e| e.into_inner()) = ItemTree {
            root,
            items: HashMap::new(),
        };
        self.drain(format!("{}/me/drive/special/approot/delta", self.api()))
            .await
    }

    async fn changes(&self) -> R<Vec<String>> {
        let link = self.delta.lock().unwrap_or_else(|e| e.into_inner()).clone();
        match link {
            Some(link) => self.drain(link).await,
            None => self.list_all().await,
        }
    }

    async fn get(&self, path: &str) -> R<Option<Vec<u8>>> {
        // Graph answers with a redirect to a pre-signed download URL.
        let url = format!("{}/content", self.item_url(path));
        let (status, body) = self
            .account
            .call(|t| http().get(&url).bearer_auth(t))
            .await?;
        if status == StatusCode::NOT_FOUND {
            return Ok(None);
        }
        ok(status, &body, "OneDrive")?;
        Ok(Some(body))
    }

    /// A simple upload; Graph takes up to 250 MB this way, far more than a
    /// log batch or a blob part.
    async fn put(&self, path: &str, bytes: Vec<u8>) -> R<()> {
        let url = format!("{}/content", self.item_url(path));
        let (status, body) = self
            .account
            .call(|t| {
                http()
                    .put(&url)
                    .header("content-type", "application/octet-stream")
                    .body(bytes.clone())
                    .bearer_auth(t)
            })
            .await?;
        ok(status, &body, "OneDrive")
    }

    async fn delete(&self, path: &str) -> R<()> {
        let url = self.item_url(path);
        let url = url.trim_end_matches(':').to_owned();
        let (status, body) = self
            .account
            .call(|t| http().delete(&url).bearer_auth(t))
            .await?;
        if status == StatusCode::NOT_FOUND {
            return Ok(());
        }
        ok(status, &body, "OneDrive")
    }
}

/// The account's file name for a log batch.
pub(crate) fn log_path(space: &str, device: &str, seq: u64) -> String {
    format!("{space}/log/{device}/{seq:020}.bin")
}

/// Reads `<space>/log/<device>/<seq>.bin`.
pub(crate) fn parse_log_path(path: &str) -> Option<(String, String, u64)> {
    let mut parts = path.split('/');
    let space = parts.next()?;
    if parts.next()? != "log" {
        return None;
    }
    let device = parts.next()?;
    let seq = parts.next()?.strip_suffix(".bin")?.parse().ok()?;
    if parts.next().is_some() {
        return None;
    }
    Some((space.to_owned(), device.to_owned(), seq))
}

/// A mailbox that is a folder on the device, which iCloud (or another
/// program) syncs.
pub(crate) struct Folder {
    root: PathBuf,
    /// Size and modification time of each file at the last listing.
    seen: Mutex<HashMap<String, (u64, i64)>>,
}

impl Folder {
    /// The file for a mailbox path; paths that would leave the folder are
    /// refused.
    fn file(&self, path: &str) -> R<PathBuf> {
        let rel = Path::new(path);
        if path.is_empty() || !rel.components().all(|c| matches!(c, Component::Normal(_))) {
            return Err(Fail::Other(format!("bad path {path}")));
        }
        Ok(self.root.join(rel))
    }

    /// Every file that is on the device, by its path, with size and time.
    fn walk(&self) -> R<HashMap<String, (u64, i64)>> {
        if self.root.as_os_str().is_empty() {
            return Err(Fail::Other("no folder".into()));
        }
        // A missing container (signed out of iCloud) is like no network.
        fs::create_dir_all(&self.root)
            .map_err(|e| Fail::Net(short(&format!("{}: {e}", self.root.display()))))?;
        let mut out = HashMap::new();
        let mut stack = vec![(self.root.clone(), String::new())];
        while let Some((dir, rel)) = stack.pop() {
            let entries = fs::read_dir(&dir).map_err(|e| Fail::Net(short(&e.to_string())))?;
            for entry in entries.flatten() {
                let Some(name) = entry.file_name().to_str().map(str::to_owned) else {
                    continue;
                };
                // Stand-ins for files not downloaded yet, temporary files.
                if name.starts_with('.') {
                    continue;
                }
                let path = if rel.is_empty() {
                    name
                } else {
                    format!("{rel}/{name}")
                };
                let Ok(meta) = entry.metadata() else { continue };
                if meta.is_dir() {
                    stack.push((entry.path(), path));
                } else if meta.is_file() {
                    out.insert(path, (meta.len(), crate::util::mtime_ms(&meta)));
                }
            }
        }
        Ok(out)
    }

    fn list_all(&self) -> R<Vec<String>> {
        let files = self.walk()?;
        let paths = files.keys().cloned().collect();
        *self.seen.lock().unwrap_or_else(|e| e.into_inner()) = files;
        Ok(paths)
    }

    fn changes(&self) -> R<Vec<String>> {
        let files = self.walk()?;
        let mut seen = self.seen.lock().unwrap_or_else(|e| e.into_inner());
        let changed = files
            .iter()
            .filter(|(p, fp)| seen.get(*p) != Some(fp))
            .map(|(p, _)| p.clone())
            .collect();
        *seen = files;
        Ok(changed)
    }

    fn get(&self, path: &str) -> R<Option<Vec<u8>>> {
        match fs::read(self.file(path)?) {
            Ok(bytes) => Ok(Some(bytes)),
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(None),
            Err(e) => Err(Fail::Net(short(&e.to_string()))),
        }
    }

    fn put(&self, path: &str, bytes: &[u8]) -> R<()> {
        let file = self.file(path)?;
        if let Some(dir) = file.parent() {
            fs::create_dir_all(dir).map_err(|e| fail_io(&e))?;
        }
        crate::util::write_atomic(&file, bytes).map_err(|e| Fail::Other(short(&e.to_string())))
    }

    fn delete(&self, path: &str) -> R<()> {
        match fs::remove_file(self.file(path)?) {
            Ok(()) => Ok(()),
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(()),
            Err(e) => Err(fail_io(&e)),
        }
    }
}

fn fail_io(e: &std::io::Error) -> Fail {
    if e.raw_os_error() == Some(28) {
        // ENOSPC: the device (and so the container) is full.
        Fail::Full
    } else {
        Fail::Other(short(&e.to_string()))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn paths() {
        let p = log_path("ab", "cd", 7);
        assert_eq!(p, "ab/log/cd/00000000000000000007.bin");
        assert_eq!(parse_log_path(&p), Some(("ab".into(), "cd".into(), 7)));
        assert_eq!(parse_log_path("ab/keys.bin"), None);
        assert_eq!(api_arg(&json!({"path": "/é"})), "{\"path\":\"/\\u00e9\"}");
        assert_eq!(graph_path("/ab/log/c d.bin"), "ab/log/c%20d.bin");
    }

    #[test]
    fn onedrive_paths_from_ids() {
        let mut tree = ItemTree {
            root: "r".into(),
            ..Default::default()
        };
        tree.items
            .insert("f".into(), ("00001.bin".into(), "d".into()));
        assert_eq!(tree.path("f"), None);
        tree.items.insert("d".into(), ("log".into(), "s".into()));
        tree.items.insert("s".into(), ("ab".into(), "r".into()));
        assert_eq!(tree.path("f").as_deref(), Some("ab/log/00001.bin"));
    }
}
