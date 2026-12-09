// SPDX-License-Identifier: GPL-3.0-or-later

//! Libraries syncing through a cloud folder (SYN-29), against an in-test
//! fake of the Google Drive, Dropbox and OneDrive (Microsoft Graph) HTTP
//! APIs: OAuth with PKCE, the
//! files the core reads and writes, and the change feeds.

use std::collections::{BTreeMap, HashMap, HashSet};
use std::fs;
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

use axum::Router;
use axum::body::Bytes;
use axum::extract::{Path, Query, State};
use axum::http::{HeaderMap, Method, StatusCode};
use axum::response::{IntoResponse, Response};
use axum::routing::{any, get, post};
use inkstead_core::{CloudProvider, Library, OpenOptions, Transport};
use serde_json::{Value, json};

#[path = "common/pdfium.rs"]
mod pdfium;

// The fake provider.

#[derive(Default)]
struct Files {
    /// id to (name, bytes).
    files: BTreeMap<String, (String, Vec<u8>)>,
    /// Every change: (file id, name, removed).
    log: Vec<(String, String, bool)>,
    next_id: u64,
}

#[derive(Default)]
struct Fake {
    files: Mutex<Files>,
    tokens: Mutex<HashSet<String>>,
    issued: Mutex<u64>,
    refreshes: Mutex<u64>,
    verifiers: Mutex<u64>,
    /// Downloads per file name.
    gets: Mutex<HashMap<String, u32>>,
    /// The fake's own address, for the links it hands out.
    base: Mutex<String>,
}

type S = State<Arc<Fake>>;

impl Fake {
    fn authorized(&self, headers: &HeaderMap) -> bool {
        headers
            .get("authorization")
            .and_then(|v| v.to_str().ok())
            .and_then(|v| v.strip_prefix("Bearer "))
            .is_some_and(|t| self.tokens.lock().unwrap().contains(t))
    }

    /// Every access token stops working (they expired early).
    fn expire_tokens(&self) {
        self.tokens.lock().unwrap().clear();
    }

    fn put(&self, name: &str, bytes: Vec<u8>) -> String {
        let mut f = self.files.lock().unwrap();
        let existing = f
            .files
            .iter()
            .find(|(_, (n, _))| n == name)
            .map(|(id, _)| id.clone());
        let id = existing.unwrap_or_else(|| {
            f.next_id += 1;
            format!("f{}", f.next_id)
        });
        f.files.insert(id.clone(), (name.to_owned(), bytes));
        f.log.push((id.clone(), name.to_owned(), false));
        id
    }

    fn remove(&self, id: &str) -> bool {
        let mut f = self.files.lock().unwrap();
        match f.files.remove(id) {
            Some((name, _)) => {
                f.log.push((id.to_owned(), name, true));
                true
            }
            None => false,
        }
    }

    fn id_of(&self, name: &str) -> Option<String> {
        self.files
            .lock()
            .unwrap()
            .files
            .iter()
            .find(|(_, (n, _))| n == name)
            .map(|(id, _)| id.clone())
    }

    fn names(&self) -> Vec<String> {
        self.files
            .lock()
            .unwrap()
            .files
            .values()
            .map(|(n, _)| n.clone())
            .collect()
    }
}

fn unauthorized() -> Response {
    (StatusCode::UNAUTHORIZED, "{\"error\":\"invalid_token\"}").into_response()
}

fn json_ok(v: Value) -> Response {
    (StatusCode::OK, v.to_string()).into_response()
}

fn form(body: &[u8]) -> HashMap<String, String> {
    String::from_utf8_lossy(body)
        .split('&')
        .filter_map(|kv| kv.split_once('='))
        .map(|(k, v)| (decode(k), decode(v)))
        .collect()
}

fn decode(s: &str) -> String {
    let b = s.as_bytes();
    let mut out = Vec::new();
    let mut i = 0;
    while i < b.len() {
        if b[i] == b'%'
            && i + 2 < b.len()
            && let Ok(v) = u8::from_str_radix(&s[i + 1..i + 3], 16)
        {
            out.push(v);
            i += 3;
            continue;
        }
        out.push(if b[i] == b'+' { b' ' } else { b[i] });
        i += 1;
    }
    String::from_utf8_lossy(&out).into_owned()
}

async fn token(State(fake): S, body: Bytes) -> Response {
    let f = form(&body);
    match f.get("grant_type").map(String::as_str) {
        Some("authorization_code") => {
            // PKCE: the verifier must come with the code.
            if f.get("code_verifier").is_none_or(|v| v.len() < 43) {
                return (StatusCode::BAD_REQUEST, "{\"error\":\"invalid_grant\"}").into_response();
            }
            *fake.verifiers.lock().unwrap() += 1;
        }
        Some("refresh_token") => {
            if f.get("refresh_token").map(String::as_str) != Some("refresh-1") {
                return (StatusCode::BAD_REQUEST, "{\"error\":\"invalid_grant\"}").into_response();
            }
            *fake.refreshes.lock().unwrap() += 1;
        }
        _ => return (StatusCode::BAD_REQUEST, "{}").into_response(),
    }
    let n = {
        let mut i = fake.issued.lock().unwrap();
        *i += 1;
        *i
    };
    let access = format!("access-{n}");
    fake.tokens.lock().unwrap().insert(access.clone());
    let mut v = json!({ "access_token": access, "expires_in": 3600, "token_type": "bearer" });
    if f.get("grant_type").map(String::as_str) == Some("authorization_code") {
        v["refresh_token"] = json!("refresh-1");
    }
    json_ok(v)
}

// Google Drive.

async fn drive_start_token(State(fake): S, headers: HeaderMap) -> Response {
    if !fake.authorized(&headers) {
        return unauthorized();
    }
    let n = fake.files.lock().unwrap().log.len();
    json_ok(json!({ "startPageToken": n.to_string() }))
}

async fn drive_list(
    State(fake): S,
    headers: HeaderMap,
    Query(q): Query<HashMap<String, String>>,
) -> Response {
    if !fake.authorized(&headers) {
        return unauthorized();
    }
    assert_eq!(q.get("spaces").map(String::as_str), Some("appDataFolder"));
    let files = fake.files.lock().unwrap();
    let mut out: Vec<Value> = Vec::new();
    if let Some(query) = q.get("q") {
        let name = query
            .strip_prefix("name = '")
            .and_then(|r| r.strip_suffix('\''))
            .unwrap()
            .replace("\\'", "'")
            .replace("\\\\", "\\");
        for (id, (n, _)) in &files.files {
            if *n == name {
                out.push(json!({ "id": id, "name": n }));
            }
        }
        return json_ok(json!({ "files": out }));
    }
    // Two per page, to cover paging.
    let start: usize = q.get("pageToken").and_then(|p| p.parse().ok()).unwrap_or(0);
    let all: Vec<(&String, &(String, Vec<u8>))> = files.files.iter().collect();
    for (id, (n, _)) in all.iter().skip(start).take(2) {
        out.push(json!({ "id": id, "name": n }));
    }
    let mut v = json!({ "files": out });
    if start + 2 < all.len() {
        v["nextPageToken"] = json!((start + 2).to_string());
    }
    json_ok(v)
}

async fn drive_changes(
    State(fake): S,
    headers: HeaderMap,
    Query(q): Query<HashMap<String, String>>,
) -> Response {
    if !fake.authorized(&headers) {
        return unauthorized();
    }
    let from: usize = q["pageToken"].parse().unwrap();
    let files = fake.files.lock().unwrap();
    let changes: Vec<Value> = files
        .log
        .iter()
        .skip(from)
        .map(|(id, name, removed)| {
            json!({ "fileId": id, "removed": removed, "file": { "id": id, "name": name, "trashed": false } })
        })
        .collect();
    json_ok(json!({ "changes": changes, "newStartPageToken": files.log.len().to_string() }))
}

async fn drive_get(
    State(fake): S,
    headers: HeaderMap,
    Path(id): Path<String>,
    Query(q): Query<HashMap<String, String>>,
) -> Response {
    if !fake.authorized(&headers) {
        return unauthorized();
    }
    assert_eq!(q.get("alt").map(String::as_str), Some("media"));
    match fake.files.lock().unwrap().files.get(&id) {
        Some((_, bytes)) => (StatusCode::OK, bytes.clone()).into_response(),
        None => (StatusCode::NOT_FOUND, "{}").into_response(),
    }
}

async fn drive_delete(State(fake): S, headers: HeaderMap, Path(id): Path<String>) -> Response {
    if !fake.authorized(&headers) {
        return unauthorized();
    }
    if fake.remove(&id) {
        StatusCode::NO_CONTENT.into_response()
    } else {
        (StatusCode::NOT_FOUND, "{}").into_response()
    }
}

async fn drive_create(State(fake): S, headers: HeaderMap, body: Bytes) -> Response {
    if !fake.authorized(&headers) {
        return unauthorized();
    }
    let ct = headers["content-type"].to_str().unwrap().to_owned();
    let boundary = ct.split("boundary=").nth(1).unwrap();
    let sep = format!("--{boundary}");
    let parts: Vec<&[u8]> = split(&body, sep.as_bytes());
    // parts[0] is empty, [1] the metadata, [2] the content, [3] "--\r\n".
    let body_of = |p: &[u8]| -> Vec<u8> {
        let at = find(p, b"\r\n\r\n").unwrap() + 4;
        let mut b = p[at..].to_vec();
        if b.ends_with(b"\r\n") {
            b.truncate(b.len() - 2);
        }
        b
    };
    let meta: Value = serde_json::from_slice(&body_of(parts[1])).unwrap();
    assert_eq!(meta["parents"], json!(["appDataFolder"]));
    let id = fake.put(meta["name"].as_str().unwrap(), body_of(parts[2]));
    json_ok(json!({ "id": id }))
}

async fn drive_update(
    State(fake): S,
    headers: HeaderMap,
    Path(id): Path<String>,
    body: Bytes,
) -> Response {
    if !fake.authorized(&headers) {
        return unauthorized();
    }
    let name = fake
        .files
        .lock()
        .unwrap()
        .files
        .get(&id)
        .map(|f| f.0.clone());
    match name {
        Some(name) => {
            fake.put(&name, body.to_vec());
            json_ok(json!({ "id": id }))
        }
        None => (StatusCode::NOT_FOUND, "{}").into_response(),
    }
}

fn find(hay: &[u8], needle: &[u8]) -> Option<usize> {
    hay.windows(needle.len()).position(|w| w == needle)
}

fn split<'a>(mut hay: &'a [u8], sep: &[u8]) -> Vec<&'a [u8]> {
    let mut out = Vec::new();
    while let Some(i) = find(hay, sep) {
        out.push(&hay[..i]);
        hay = &hay[i + sep.len()..];
    }
    out.push(hay);
    out
}

// Dropbox.

fn dropbox_entries(fake: &Fake, from: usize) -> Value {
    let files = fake.files.lock().unwrap();
    let mut seen = HashSet::new();
    let entries: Vec<Value> = files
        .log
        .iter()
        .skip(from)
        .rev()
        .filter(|(_, name, _)| seen.insert(name.clone()))
        .map(|(_, name, removed)| {
            if *removed {
                json!({ ".tag": "deleted", "path_display": format!("/{name}") })
            } else {
                json!({ ".tag": "file", "path_display": format!("/{name}") })
            }
        })
        .collect();
    json!({ "entries": entries, "cursor": files.log.len().to_string(), "has_more": false })
}

async fn dropbox_list(State(fake): S, headers: HeaderMap, body: Bytes) -> Response {
    if !fake.authorized(&headers) {
        return unauthorized();
    }
    let arg: Value = serde_json::from_slice(&body).unwrap();
    assert_eq!(arg["recursive"], json!(true));
    let files = fake.files.lock().unwrap();
    let entries: Vec<Value> = files
        .files
        .values()
        .map(|(n, _)| json!({ ".tag": "file", "path_display": format!("/{n}") }))
        .collect();
    json_ok(json!({ "entries": entries, "cursor": files.log.len().to_string(), "has_more": false }))
}

async fn dropbox_continue(State(fake): S, headers: HeaderMap, body: Bytes) -> Response {
    if !fake.authorized(&headers) {
        return unauthorized();
    }
    let arg: Value = serde_json::from_slice(&body).unwrap();
    let from: usize = arg["cursor"].as_str().unwrap().parse().unwrap();
    json_ok(dropbox_entries(&fake, from))
}

async fn dropbox_longpoll(State(fake): S, headers: HeaderMap, body: Bytes) -> Response {
    // No token: the long poll is not authenticated.
    assert!(headers.get("authorization").is_none());
    let arg: Value = serde_json::from_slice(&body).unwrap();
    let from: usize = arg["cursor"].as_str().unwrap().parse().unwrap();
    for _ in 0..20 {
        if fake.files.lock().unwrap().log.len() > from {
            return json_ok(json!({ "changes": true }));
        }
        tokio::time::sleep(Duration::from_millis(50)).await;
    }
    json_ok(json!({ "changes": false }))
}

fn api_arg(headers: &HeaderMap) -> Value {
    serde_json::from_str(headers["dropbox-api-arg"].to_str().unwrap()).unwrap()
}

async fn dropbox_download(State(fake): S, headers: HeaderMap) -> Response {
    if !fake.authorized(&headers) {
        return unauthorized();
    }
    let path = api_arg(&headers)["path"].as_str().unwrap().to_owned();
    let name = path.trim_start_matches('/');
    *fake
        .gets
        .lock()
        .unwrap()
        .entry(name.to_owned())
        .or_default() += 1;
    match fake
        .id_of(name)
        .and_then(|id| fake.files.lock().unwrap().files.get(&id).cloned())
    {
        Some((_, bytes)) => (StatusCode::OK, bytes).into_response(),
        None => (
            StatusCode::CONFLICT,
            "{\"error_summary\":\"path/not_found/\"}",
        )
            .into_response(),
    }
}

async fn dropbox_upload(State(fake): S, headers: HeaderMap, body: Bytes) -> Response {
    if !fake.authorized(&headers) {
        return unauthorized();
    }
    let arg = api_arg(&headers);
    assert_eq!(arg["mode"], json!("overwrite"));
    let path = arg["path"].as_str().unwrap();
    fake.put(path.trim_start_matches('/'), body.to_vec());
    json_ok(json!({ "path_display": path }))
}

async fn dropbox_delete(State(fake): S, headers: HeaderMap, body: Bytes) -> Response {
    if !fake.authorized(&headers) {
        return unauthorized();
    }
    let arg: Value = serde_json::from_slice(&body).unwrap();
    let name = arg["path"].as_str().unwrap().trim_start_matches('/');
    match fake.id_of(name) {
        Some(id) => {
            fake.remove(&id);
            json_ok(json!({}))
        }
        None => (
            StatusCode::CONFLICT,
            "{\"error_summary\":\"path_lookup/not_found/\"}",
        )
            .into_response(),
    }
}

// OneDrive (Microsoft Graph). Folders have the id `d:<path>`, files the
// fake's own ids.

const APPROOT: &str = "approot-id";

fn folder_id(path: &str) -> String {
    if path.is_empty() {
        APPROOT.to_owned()
    } else {
        format!("d:{path}")
    }
}

/// The delta items for one file: the file first and then its folders, so
/// the core has to cope with parents that come later.
fn graph_items(id: &str, name: &str, removed: bool, out: &mut Vec<Value>) {
    if removed {
        out.push(json!({ "id": id, "deleted": { "state": "deleted" } }));
        return;
    }
    let (dir, file) = name.rsplit_once('/').unwrap_or(("", name));
    out.push(json!({
        "id": id, "name": file, "file": {}, "parentReference": { "id": folder_id(dir) }
    }));
    let mut at = dir;
    while !at.is_empty() {
        let (parent, own) = at.rsplit_once('/').unwrap_or(("", at));
        out.push(json!({
            "id": folder_id(at), "name": own, "folder": {}, "parentReference": { "id": folder_id(parent) }
        }));
        at = parent;
    }
}

async fn graph(
    State(fake): S,
    method: Method,
    headers: HeaderMap,
    Path(rest): Path<String>,
    Query(q): Query<HashMap<String, String>>,
    body: Bytes,
) -> Response {
    if !fake.authorized(&headers) {
        return unauthorized();
    }
    let base = fake.base.lock().unwrap().clone();
    if rest == "approot" {
        return json_ok(json!({ "id": APPROOT, "name": "Inkstead" }));
    }
    if rest == "approot/delta" {
        // Everything on the first call, in pages of three items; the log
        // from `token` on after that.
        let from: Option<usize> = q.get("token").and_then(|t| t.parse().ok());
        let skip: usize = q.get("skip").and_then(|t| t.parse().ok()).unwrap_or(0);
        let (items, end) = {
            let files = fake.files.lock().unwrap();
            let mut items = Vec::new();
            match from {
                None => {
                    for (id, (name, _)) in &files.files {
                        graph_items(id, name, false, &mut items);
                    }
                }
                Some(from) => {
                    for (id, name, removed) in files.log.iter().skip(from) {
                        graph_items(id, name, *removed, &mut items);
                    }
                }
            }
            (items, files.log.len())
        };
        let page: Vec<Value> = items.iter().skip(skip).take(3).cloned().collect();
        let mut v = json!({ "value": page });
        if skip + 3 < items.len() {
            let token = from.map(|f| format!("&token={f}")).unwrap_or_default();
            v["@odata.nextLink"] = json!(format!(
                "{base}/me/drive/special/approot/delta?skip={}{token}",
                skip + 3
            ));
        } else {
            v["@odata.deltaLink"] =
                json!(format!("{base}/me/drive/special/approot/delta?token={end}"));
        }
        return json_ok(v);
    }
    let Some(item) = rest.strip_prefix("approot:/") else {
        return (StatusCode::NOT_FOUND, "{}").into_response();
    };
    if let Some(name) = item.strip_suffix(":/content") {
        if method == Method::PUT {
            let id = fake.put(name, body.to_vec());
            return (StatusCode::CREATED, json!({ "id": id }).to_string()).into_response();
        }
        *fake
            .gets
            .lock()
            .unwrap()
            .entry(name.to_owned())
            .or_default() += 1;
        // Graph sends the download elsewhere.
        return match fake.id_of(name) {
            Some(id) => (
                StatusCode::FOUND,
                [("location", format!("{base}/graph-download/{id}"))],
            )
                .into_response(),
            None => (
                StatusCode::NOT_FOUND,
                "{\"error\":{\"code\":\"itemNotFound\"}}",
            )
                .into_response(),
        };
    }
    let name = item.strip_suffix(':').unwrap_or(item);
    assert_eq!(method, Method::DELETE);
    match fake.id_of(name) {
        Some(id) => {
            fake.remove(&id);
            StatusCode::NO_CONTENT.into_response()
        }
        None => (StatusCode::NOT_FOUND, "{}").into_response(),
    }
}

/// The pre-signed download URL: no token needed.
async fn graph_download(State(fake): S, Path(id): Path<String>) -> Response {
    match fake.files.lock().unwrap().files.get(&id) {
        Some((_, bytes)) => (StatusCode::OK, bytes.clone()).into_response(),
        None => (StatusCode::NOT_FOUND, "{}").into_response(),
    }
}

/// Starts the fake on a free port; returns its state and base URL.
fn start_fake() -> (Arc<Fake>, String) {
    let fake = Arc::new(Fake::default());
    let app = Router::new()
        .route("/oauth2/token", post(token))
        .route("/drive/v3/changes/startPageToken", get(drive_start_token))
        .route("/drive/v3/changes", get(drive_changes))
        .route("/drive/v3/files", get(drive_list))
        .route("/drive/v3/files/{id}", get(drive_get).delete(drive_delete))
        .route("/upload/drive/v3/files", post(drive_create))
        .route(
            "/upload/drive/v3/files/{id}",
            axum::routing::patch(drive_update),
        )
        .route("/2/files/list_folder", post(dropbox_list))
        .route("/2/files/list_folder/continue", post(dropbox_continue))
        .route("/2/files/list_folder/longpoll", post(dropbox_longpoll))
        .route("/2/files/download", post(dropbox_download))
        .route("/2/files/upload", post(dropbox_upload))
        .route("/2/files/delete_v2", post(dropbox_delete))
        .route("/me/drive/special/{*rest}", any(graph))
        .route("/graph-download/{id}", get(graph_download))
        .layer(axum::extract::DefaultBodyLimit::disable())
        .with_state(Arc::clone(&fake));
    let listener = std::net::TcpListener::bind("127.0.0.1:0").unwrap();
    listener.set_nonblocking(true).unwrap();
    let port = listener.local_addr().unwrap().port();
    *fake.base.lock().unwrap() = format!("http://127.0.0.1:{port}");
    std::thread::spawn(move || {
        let rt = tokio::runtime::Builder::new_multi_thread()
            .worker_threads(2)
            .enable_all()
            .build()
            .unwrap();
        rt.block_on(async move {
            let listener = tokio::net::TcpListener::from_std(listener).unwrap();
            axum::serve(listener, app).await.unwrap();
        });
    });
    (fake, format!("http://127.0.0.1:{port}"))
}

// Devices.

struct Device {
    lib: Arc<Library>,
    _root: tempfile::TempDir,
    data: tempfile::TempDir,
}

impl Device {
    fn read(&self, rel: &str) -> Option<String> {
        fs::read_to_string(self.lib.root().join(rel)).ok()
    }

    fn cloud_json(&self) -> String {
        let path = self
            .data
            .path()
            .join("libraries")
            .join(self.lib.id())
            .join("cloud.json");
        fs::read_to_string(path).unwrap_or_default()
    }
}

const REDIRECT: &str = "org.inkstead.app:/oauth";

/// What the browser does: the provider sends the code back with the state.
fn sign_in(url: &str, state: &str) -> String {
    assert!(url.contains("code_challenge_method=S256"), "{url}");
    format!("{REDIRECT}?code=the-code&state={state}")
}

fn first_device(provider: CloudProvider) -> Device {
    pdfium::use_test_library();
    let root = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let lib = Library::open_shared(
        root.path(),
        OpenOptions {
            device_id: None,
            app_data_dir: Some(data.path().to_owned()),
            ..Default::default()
        },
    )
    .unwrap();
    // The cloud folder alone.
    lib.set_lan_enabled(false).unwrap();
    lib.create_folder("", "Biology").unwrap();
    lib.create_note("Biology", "Cells").unwrap();
    let req = lib
        .cloud_auth_start(provider, "client-1", REDIRECT)
        .unwrap();
    let status = lib
        .cloud_auth_finish(&sign_in(&req.url, &req.state), "Study iPad", "ipados")
        .unwrap();
    assert_ne!(status.state, inkstead_core::SyncState::Off);
    assert!(status.server.is_none());
    let device = Device {
        lib,
        _root: root,
        data,
    };
    let transport = match provider {
        CloudProvider::GoogleDrive => Transport::GoogleDrive,
        CloudProvider::Dropbox => Transport::Dropbox,
        CloudProvider::OneDrive => Transport::OneDrive,
        CloudProvider::ICloud => Transport::ICloud,
        CloudProvider::WebDav => Transport::WebDav,
    };
    wait_until("the first upload", 15_000, || {
        device.lib.sync_status().transports.contains(&transport)
    });
    device
}

fn join(from: &Device, provider: CloudProvider, name: &str) -> Device {
    let root = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let req = inkstead_core::cloud_auth_start_for_join(provider, "client-1", REDIRECT).unwrap();
    let pending = inkstead_core::start_join_from_cloud(
        provider,
        "client-1",
        &sign_in(&req.url, &req.state),
        root.path().to_str().unwrap(),
        data.path().to_str().unwrap(),
        name,
        "android",
    )
    .unwrap();
    let code = pending.confirm_code();
    assert_eq!(code.len(), 6);
    wait_until("the request on the other device", 20_000, || {
        from.lib.pairing_request().is_some()
    });
    let request = from.lib.pairing_request().unwrap();
    assert_eq!(request.confirm_code, code);
    assert_eq!(request.device_name, name);
    assert_eq!(request.platform, "android");
    from.lib.answer_pairing(&request.id, true).unwrap();
    let lib = pending.finish().unwrap();
    wait_until("the request cleared", 5_000, || {
        from.lib.pairing_request().is_none()
    });
    Device {
        lib,
        _root: root,
        data,
    }
}

fn wait_until(what: &str, timeout_ms: u64, mut f: impl FnMut() -> bool) -> Duration {
    let start = Instant::now();
    while !f() {
        assert!(
            start.elapsed() < Duration::from_millis(timeout_ms),
            "timed out waiting for: {what}"
        );
        std::thread::sleep(Duration::from_millis(20));
    }
    start.elapsed()
}

fn two_devices_sync(provider: CloudProvider, fake: &Fake) {
    let a = first_device(provider);
    assert!(
        fake.names().iter().any(|n| n.ends_with("/keys.bin")),
        "{:?}",
        fake.names()
    );
    assert!(fake.names().iter().any(|n| n.contains("/log/")));
    let b = join(&a, provider, "Galaxy Tab");
    assert_eq!(*fake.verifiers.lock().unwrap(), 2);
    wait_until("the note on B", 20_000, || {
        b.read("Biology/Cells.md").as_deref() == Some("# Cells\n")
    });
    wait_until("both devices listed", 20_000, || {
        a.lib.devices().len() == 2 && b.lib.devices().len() == 2
    });
    // The join request is gone from the folder.
    wait_until("the request removed", 10_000, || {
        !fake.names().iter().any(|n| n.contains("/pair/"))
    });

    // Edits both ways.
    let note = a.lib.open_note("Biology/Cells.md").unwrap();
    note.replace(8, 0, "Mitochondria\n").unwrap();
    note.save().unwrap();
    let took = wait_until("the edit on B", 20_000, || {
        b.read("Biology/Cells.md").as_deref() == Some("# Cells\nMitochondria\n")
    });
    eprintln!("{provider:?}: edit from A reached B in {took:?}");
    b.lib.create_note("Biology", "Ribosomes").unwrap();
    wait_until("B's note on A", 20_000, || {
        a.read("Biology/Ribosomes.md").is_some()
    });

    // Files travel through the folder too (SYN-18): a PDF with a
    // highlight from A, an image from B.
    let pdf =
        std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/fixtures/documents/text.pdf");
    a.lib.import_file(pdf.to_str().unwrap(), "").unwrap();
    let doc = pdfium::open_pdf(&a.lib, "text.pdf");
    let pdf_ok = doc.is_some();
    if let Some(doc) = doc {
        use inkstead_core::docann::AnnKind;
        use inkstead_core::document::DocRect;
        doc.set_page_size(0, 595.28, 841.89);
        doc.add_highlight(
            AnnKind::Highlight,
            Some(0),
            &[DocRect {
                x: 72.0,
                y: 100.0,
                width: 100.0,
                height: 12.0,
            }],
            None,
            "The cell".into(),
            "yellow",
            "From A".into(),
        )
        .unwrap();
        doc.close().unwrap();
    }
    let want = fs::read(&pdf).unwrap();
    wait_until("the PDF on B", 30_000, || {
        fs::read(b.lib.root().join("text.pdf")).ok().as_deref() == Some(want.as_slice())
    });
    wait_until("its annotations on B", 10_000, || {
        !pdf_ok || b.read("text.pdf.md").is_some_and(|m| m.contains("From A"))
    });
    assert!(
        fake.names()
            .iter()
            .any(|n| n.contains("/blobs/") && n.ends_with("/done.json")),
        "{:?}",
        fake.names()
    );
    let src = tempfile::tempdir().unwrap();
    let image: Vec<u8> = (0..70_000u32).map(|i| (i * 7 % 251) as u8).collect();
    fs::write(src.path().join("Diagram.png"), &image).unwrap();
    b.lib
        .import_file(src.path().join("Diagram.png").to_str().unwrap(), "")
        .unwrap();
    wait_until("the image on A", 30_000, || {
        fs::read(a.lib.root().join("Diagram.png")).ok().as_deref() == Some(image.as_slice())
    });
    // Each blob is in the folder once (B did not upload the PDF again).
    let dones = fake
        .names()
        .into_iter()
        .filter(|n| n.ends_with("/done.json"))
        .count();
    assert_eq!(dones, 2, "{:?}", fake.names());
    assert_eq!(b.lib.blob_stats_for_test().2, 1);
    assert_eq!(a.lib.blob_stats_for_test().2, 1);
    // A picture in a notebook travels through the folder too.
    let summary = a.lib.create_notebook("Lab").unwrap();
    let book = a
        .lib
        .open_notebook(&inkstead_core::NotebookId::parse(&summary.id).unwrap())
        .unwrap();
    let photo: Vec<u8> = (0..40_000u32).map(|i| (i * 17 % 251) as u8).collect();
    let asset = book.add_asset(&photo, "png").unwrap();
    a.lib.sync_now();
    wait_until("the notebook picture on B", 30_000, || {
        fs::read(b.lib.root().join("Lab.ink").join(&asset))
            .ok()
            .as_deref()
            == Some(photo.as_slice())
    });
    // And a recording.
    let src = tempfile::tempdir().unwrap();
    let file = src.path().join("memo.aac");
    fs::write(&file, include_bytes!("fixtures/tone.aac")).unwrap();
    let id = inkstead_core::NotebookId::parse(&summary.id).unwrap();
    let r = a.lib.import_recording(&id, &file, "").unwrap();
    a.lib.sync_now();
    let rel = format!("Lab.ink/audio/{}", r.file);
    wait_until("the recording on B", 30_000, || {
        fs::read(b.lib.root().join(&rel)).ok().as_deref()
            == Some(include_bytes!("fixtures/tone.aac").as_slice())
    });
    if provider != CloudProvider::GoogleDrive {
        big_file_resumes(&a, &b, fake);
    }

    // The access tokens stop working: each device refreshes and goes on.
    let refreshes = *fake.refreshes.lock().unwrap();
    fake.expire_tokens();
    a.lib.create_note("Biology", "After refresh").unwrap();
    wait_until("the note after the refresh", 20_000, || {
        b.read("Biology/After refresh.md").is_some()
    });
    assert!(*fake.refreshes.lock().unwrap() > refreshes);
    // The new token is kept for the next start (A signed in first and
    // got access-1).
    wait_until("the new token saved", 10_000, || {
        let saved = a.cloud_json();
        saved.contains("\"access-") && !saved.contains("\"access-1\"")
    });

    // Turning the provider off on B keeps the files there.
    b.lib.disable_cloud_sync(provider).unwrap();
    assert!(b.cloud_json().is_empty() || !b.cloud_json().contains("client-1"));
    assert!(fake.names().iter().any(|n| n.ends_with("/keys.bin")));
}

/// A big file goes in parts over several rounds; B goes offline halfway
/// and, back online, goes on from where it stopped: no part is downloaded
/// twice.
fn big_file_resumes(a: &Device, b: &Device, fake: &Fake) {
    Library::set_blob_parts_for_test(64 * 1024, 0);
    let src = tempfile::tempdir().unwrap();
    let big: Vec<u8> = (0..3_000_000u32)
        .map(|i| (i.wrapping_mul(2_654_435_761) >> 13) as u8)
        .collect();
    fs::write(src.path().join("Scan.pdf"), &big).unwrap();
    a.lib
        .import_file(src.path().join("Scan.pdf").to_str().unwrap(), "")
        .unwrap();
    wait_until("part of the file on B", 30_000, || {
        b.lib.blob_partial_bytes_for_test() > 0
    });
    b.lib.set_online(false);
    std::thread::sleep(Duration::from_millis(500));
    assert!(b.read("Scan.pdf").is_none() || b.lib.blob_partial_bytes_for_test() == 0);
    b.lib.set_online(true);
    wait_until("the whole file on B", 60_000, || {
        fs::read(b.lib.root().join("Scan.pdf")).ok().as_deref() == Some(big.as_slice())
    });
    Library::set_blob_parts_for_test(0, 0);
    let gets = fake.gets.lock().unwrap();
    let parts: Vec<(&String, &u32)> = gets
        .iter()
        .filter(|(n, _)| n.ends_with(".bin") && n.contains("/blobs/"))
        .collect();
    assert!(parts.len() > 40, "{}", parts.len());
    assert!(parts.iter().all(|(_, n)| **n == 1), "{parts:?}");
}

#[test]
fn google_drive_two_devices_and_token_refresh() {
    let (fake, base) = start_fake();
    inkstead_core::set_cloud_endpoints_for_test(CloudProvider::GoogleDrive, &base);
    two_devices_sync(CloudProvider::GoogleDrive, &fake);
}

#[test]
fn dropbox_two_devices_and_token_refresh() {
    let (fake, base) = start_fake();
    inkstead_core::set_cloud_endpoints_for_test(CloudProvider::Dropbox, &base);
    two_devices_sync(CloudProvider::Dropbox, &fake);
}

#[test]
fn onedrive_two_devices_and_token_refresh() {
    let (fake, base) = start_fake();
    inkstead_core::set_cloud_endpoints_for_test(CloudProvider::OneDrive, &base);
    two_devices_sync(CloudProvider::OneDrive, &fake);
}

#[test]
fn sign_in_needs_a_client_id() {
    let req = inkstead_core::cloud_auth_start_for_join(CloudProvider::Dropbox, "", REDIRECT);
    let err = req.unwrap_err().to_string();
    assert!(err.contains("not configured"), "{err}");
}

/// iCloud (M8): the mailbox is a folder that iCloud syncs; here both
/// devices use the same folder, as iCloud would make it look.
#[test]
fn icloud_folder_two_devices() {
    pdfium::use_test_library();
    let container = tempfile::tempdir().unwrap();
    let folder = container.path().join("Sync");
    let folder = folder.to_str().unwrap();
    let root = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let a = Library::open_shared(
        root.path(),
        OpenOptions {
            app_data_dir: Some(data.path().to_owned()),
            ..Default::default()
        },
    )
    .unwrap();
    a.set_lan_enabled(false).unwrap();
    a.create_note("", "Cells").unwrap();
    // No sign-in for a folder provider.
    assert!(
        a.cloud_auth_start(CloudProvider::ICloud, "x", REDIRECT)
            .is_err()
    );
    assert!(
        a.enable_folder_sync(CloudProvider::GoogleDrive, folder, "iPad", "ipados")
            .is_err()
    );
    a.enable_folder_sync(CloudProvider::ICloud, folder, "Study iPad", "ipados")
        .unwrap();
    // Again on the next launch: nothing changes.
    a.enable_folder_sync(CloudProvider::ICloud, folder, "Study iPad", "ipados")
        .unwrap();
    wait_until("the first upload", 15_000, || {
        a.sync_status().transports.contains(&Transport::ICloud)
    });
    let a = Device {
        lib: a,
        _root: root,
        data,
    };
    assert!(a.cloud_json().contains("\"icloud\""));

    // A file iCloud has not downloaded yet is left alone.
    fs::write(container.path().join("Sync/.later.bin.icloud"), b"stand-in").unwrap();

    let root = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let pending = inkstead_core::start_join_from_folder(
        CloudProvider::ICloud,
        folder,
        root.path().to_str().unwrap(),
        data.path().to_str().unwrap(),
        "iPhone",
        "ios",
    )
    .unwrap();
    wait_until("the request on A", 20_000, || {
        a.lib.pairing_request().is_some()
    });
    assert_eq!(
        a.lib.pairing_request().unwrap().confirm_code,
        pending.confirm_code()
    );
    let request = a.lib.pairing_request().unwrap();
    a.lib.answer_pairing(&request.id, true).unwrap();
    let b = Device {
        lib: pending.finish().unwrap(),
        _root: root,
        data,
    };
    wait_until("the note on B", 20_000, || {
        b.read("Cells.md").as_deref() == Some("# Cells\n")
    });
    let note = b.lib.open_note("Cells.md").unwrap();
    note.replace(8, 0, "Nucleus\n").unwrap();
    note.save().unwrap();
    wait_until("B's edit on A", 20_000, || {
        a.read("Cells.md").as_deref() == Some("# Cells\nNucleus\n")
    });
    assert!(b.cloud_json().contains("Sync"));
    b.lib.disable_cloud_sync(CloudProvider::ICloud).unwrap();
    assert!(!b.cloud_json().contains("icloud"));
}
