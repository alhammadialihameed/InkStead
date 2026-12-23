// SPDX-License-Identifier: GPL-3.0-or-later

//! Folder sync over WebDAV and Nextcloud, Nextcloud Login Flow v2 and
//! backups to a folder (SYN-19), against an in-test server. It answers
//! like Nextcloud under `/remote.php/dav/files/ali/` (folder ETags change
//! with anything below them) and like a plain WebDAV server under `/dav/`
//! (no folder ETags, files known by size and time only).

use std::collections::BTreeMap;
use std::fs;
use std::sync::atomic::{AtomicU32, AtomicU64, Ordering};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

use axum::Router;
use axum::body::Bytes;
use axum::extract::{Path, State};
use axum::http::{HeaderMap, Method, StatusCode};
use axum::response::{IntoResponse, Response};
use axum::routing::{any, post};
use inkstead_core::{BackupSchedule, CloudProvider, Library, OpenOptions, SyncState, Transport};

const USER: &str = "ali";
const PASSWORD: &str = "app-pass-1";
const NC: &str = "remote.php/dav/files/ali/";
const PLAIN: &str = "dav/";

struct Item {
    bytes: Vec<u8>,
    folder: bool,
    version: u64,
}

#[derive(Default)]
struct Server {
    items: Mutex<BTreeMap<String, Item>>,
    clock: AtomicU64,
    propfinds: AtomicU32,
    polls: AtomicU32,
    /// Answers 503 to everything while set.
    down: Mutex<bool>,
}

type S = State<Arc<Server>>;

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
        out.push(b[i]);
        i += 1;
    }
    String::from_utf8_lossy(&out).into_owned()
}

fn encode(p: &str) -> String {
    p.split('/')
        .map(|s| s.replace(' ', "%20"))
        .collect::<Vec<_>>()
        .join("/")
}

fn authorized(headers: &HeaderMap) -> bool {
    // "ali:app-pass-1" and "ali:from-login-flow" in base64.
    let ok = [
        "Basic YWxpOmFwcC1wYXNzLTE=",
        "Basic YWxpOmZyb20tbG9naW4tZmxvdw==",
    ];
    headers
        .get("authorization")
        .and_then(|v| v.to_str().ok())
        .is_some_and(|v| ok.contains(&v))
}

impl Server {
    fn tick(&self) -> u64 {
        self.clock.fetch_add(1, Ordering::SeqCst) + 1
    }

    /// The newest version of a folder and everything in it.
    fn folder_version(items: &BTreeMap<String, Item>, folder: &str) -> u64 {
        items
            .range(folder.to_owned()..)
            .take_while(|(k, _)| k.starts_with(folder))
            .map(|(_, v)| v.version)
            .max()
            .unwrap_or(0)
    }

    fn files(&self, under: &str) -> Vec<String> {
        self.items
            .lock()
            .unwrap()
            .iter()
            .filter(|(k, v)| !v.folder && k.starts_with(under))
            .map(|(k, _)| k[under.len()..].to_owned())
            .collect()
    }
}

async fn handle(
    State(srv): S,
    method: Method,
    headers: HeaderMap,
    Path(raw): Path<String>,
    body: Bytes,
) -> Response {
    if *srv.down.lock().unwrap() {
        return StatusCode::SERVICE_UNAVAILABLE.into_response();
    }
    if !authorized(&headers) {
        return StatusCode::UNAUTHORIZED.into_response();
    }
    let path = decode(&raw);
    let base = if path.starts_with(NC) {
        NC
    } else if path.starts_with(PLAIN) {
        PLAIN
    } else {
        return StatusCode::NOT_FOUND.into_response();
    };
    let nextcloud = base == NC;
    let mut items = srv.items.lock().unwrap();
    let is_root = |p: &str| p.trim_end_matches('/') == base.trim_end_matches('/');
    match method.as_str() {
        "PROPFIND" => {
            srv.propfinds.fetch_add(1, Ordering::SeqCst);
            let folder = format!("{}/", path.trim_end_matches('/'));
            if !is_root(&folder) && !items.get(&folder).is_some_and(|i| i.folder) {
                return StatusCode::NOT_FOUND.into_response();
            }
            let mut body = String::from("<?xml version=\"1.0\"?><d:multistatus xmlns:d=\"DAV:\">");
            let mut entry = |href: &str, item: Option<&Item>, version: u64| {
                body.push_str(&format!(
                    "<d:response><d:href>/{}</d:href><d:propstat><d:prop>",
                    encode(href)
                ));
                match item {
                    Some(i) if !i.folder => {
                        body.push_str(&format!(
                            "<d:resourcetype/><d:getcontentlength>{}</d:getcontentlength>",
                            i.bytes.len()
                        ));
                        if nextcloud {
                            body.push_str(&format!("<d:getetag>\"f{}\"</d:getetag>", i.version));
                        }
                        body.push_str(&format!(
                            "<d:getlastmodified>t{}</d:getlastmodified>",
                            i.version
                        ));
                    }
                    _ => {
                        body.push_str("<d:resourcetype><d:collection/></d:resourcetype>");
                        if nextcloud {
                            body.push_str(&format!("<d:getetag>\"d{version}\"</d:getetag>"));
                        }
                    }
                }
                body.push_str(
                    "</d:prop><d:status>HTTP/1.1 200 OK</d:status></d:propstat></d:response>",
                );
            };
            entry(&folder, None, Server::folder_version(&items, &folder));
            if headers.get("depth").and_then(|d| d.to_str().ok()) == Some("1") {
                for (k, v) in items.iter() {
                    let Some(rest) = k.strip_prefix(&folder) else {
                        continue;
                    };
                    let rest = rest.trim_end_matches('/');
                    if rest.is_empty() || rest.contains('/') {
                        continue;
                    }
                    let version = if v.folder {
                        Server::folder_version(&items, k)
                    } else {
                        v.version
                    };
                    entry(k, Some(v), version);
                }
            }
            body.push_str("</d:multistatus>");
            (StatusCode::from_u16(207).unwrap(), body).into_response()
        }
        "MKCOL" => {
            let folder = format!("{}/", path.trim_end_matches('/'));
            if is_root(&folder) || items.contains_key(&folder) {
                return StatusCode::METHOD_NOT_ALLOWED.into_response();
            }
            let parent = format!(
                "{}/",
                folder.trim_end_matches('/').rsplit_once('/').unwrap().0
            );
            if !is_root(&parent) && !items.contains_key(&parent) {
                return StatusCode::CONFLICT.into_response();
            }
            let version = srv.tick();
            items.insert(
                folder,
                Item {
                    bytes: Vec::new(),
                    folder: true,
                    version,
                },
            );
            StatusCode::CREATED.into_response()
        }
        "PUT" => {
            let parent = format!("{}/", path.rsplit_once('/').unwrap().0);
            if !is_root(&parent) && !items.contains_key(&parent) {
                return StatusCode::CONFLICT.into_response();
            }
            let version = srv.tick();
            items.insert(
                path,
                Item {
                    bytes: body.to_vec(),
                    folder: false,
                    version,
                },
            );
            StatusCode::CREATED.into_response()
        }
        "GET" => match items.get(&path) {
            Some(i) if !i.folder => (StatusCode::OK, i.bytes.clone()).into_response(),
            _ => StatusCode::NOT_FOUND.into_response(),
        },
        "DELETE" => {
            let keys: Vec<String> = items
                .keys()
                .filter(|k| **k == path || k.starts_with(&format!("{path}/")))
                .cloned()
                .collect();
            if keys.is_empty() {
                return StatusCode::NOT_FOUND.into_response();
            }
            for k in keys {
                items.remove(&k);
            }
            // The folder above changed too.
            let version = srv.tick();
            if let Some((parent, _)) = path.rsplit_once('/')
                && let Some(p) = items.get_mut(&format!("{parent}/"))
            {
                p.version = version;
            }
            StatusCode::NO_CONTENT.into_response()
        }
        _ => StatusCode::METHOD_NOT_ALLOWED.into_response(),
    }
}

fn json_ok(v: serde_json::Value) -> Response {
    (
        StatusCode::OK,
        [("content-type", "application/json")],
        v.to_string(),
    )
        .into_response()
}

async fn login_start(State(_): S, headers: HeaderMap) -> Response {
    assert_eq!(
        headers.get("user-agent").and_then(|v| v.to_str().ok()),
        Some("Inkstead")
    );
    let host = headers["host"].to_str().unwrap().to_owned();
    json_ok(serde_json::json!({
        "poll": {"token": "tok-1", "endpoint": format!("http://{host}/login/v2/poll")},
        "login": format!("http://{host}/login/v2/flow/abc"),
    }))
}

async fn login_poll(State(srv): S, headers: HeaderMap, body: Bytes) -> Response {
    assert_eq!(String::from_utf8_lossy(&body), "token=tok-1");
    // Twice "not yet", then the app password.
    if srv.polls.fetch_add(1, Ordering::SeqCst) < 2 {
        return StatusCode::NOT_FOUND.into_response();
    }
    let host = headers["host"].to_str().unwrap().to_owned();
    json_ok(serde_json::json!({
        "server": format!("http://{host}"),
        "loginName": USER,
        "appPassword": "from-login-flow",
    }))
}

fn start() -> (Arc<Server>, String) {
    let srv = Arc::new(Server::default());
    let app = Router::new()
        .route("/index.php/login/v2", post(login_start))
        .route("/login/v2/poll", post(login_poll))
        .route("/{*path}", any(handle))
        .with_state(Arc::clone(&srv));
    let listener = std::net::TcpListener::bind("127.0.0.1:0").unwrap();
    listener.set_nonblocking(true).unwrap();
    let port = listener.local_addr().unwrap().port();
    std::thread::spawn(move || {
        let rt = tokio::runtime::Builder::new_current_thread()
            .enable_all()
            .build()
            .unwrap();
        rt.block_on(async move {
            let listener = tokio::net::TcpListener::from_std(listener).unwrap();
            axum::serve(listener, app).await.unwrap();
        });
    });
    (srv, format!("http://127.0.0.1:{port}"))
}

struct Device {
    lib: Arc<Library>,
    _root: tempfile::TempDir,
    data: tempfile::TempDir,
}

impl Device {
    fn new() -> Device {
        let root = tempfile::tempdir().unwrap();
        let data = tempfile::tempdir().unwrap();
        let lib = Library::open_shared(
            root.path(),
            OpenOptions {
                app_data_dir: Some(data.path().to_owned()),
                ..Default::default()
            },
        )
        .unwrap();
        lib.set_lan_enabled(false).unwrap();
        Device {
            lib,
            _root: root,
            data,
        }
    }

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

/// Two devices through one WebDAV folder: join, edits both ways, a
/// server that goes away for a while, and turning it off.
fn two_devices(srv: &Server, url: &str, under: &str) {
    inkstead_core::set_webdav_poll_for_test(200);
    let a = Device::new();
    a.lib.create_folder("", "Biology").unwrap();
    a.lib.create_note("Biology", "Cells").unwrap();
    // A wrong password is refused before anything is kept.
    let err = a
        .lib
        .enable_webdav_sync(url, USER, "wrong", "Study iPad", "ipados")
        .unwrap_err();
    assert!(err.to_string().contains("refused"), "{err}");
    assert!(!a.cloud_json().contains("webdav"));
    a.lib
        .enable_webdav_sync(url, USER, PASSWORD, "Study iPad", "ipados")
        .unwrap();
    wait_until("the first upload", 15_000, || {
        a.lib.sync_status().transports.contains(&Transport::WebDav)
    });
    let files = srv.files(&format!("{under}Inkstead Sync/"));
    assert!(files.iter().any(|f| f.ends_with("/keys.bin")), "{files:?}");
    assert!(files.iter().any(|f| f.contains("/log/")), "{files:?}");
    let (address, user) = a.lib.webdav_sync_account().unwrap();
    assert!(address.ends_with(under), "{address}");
    assert_eq!(user, USER);
    assert!(a.cloud_json().contains("\"webdav\""));
    assert!(a.lib.configured_transports().contains(&Transport::WebDav));

    let root = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let pending = inkstead_core::start_join_from_webdav(
        url,
        USER,
        PASSWORD,
        root.path().to_str().unwrap(),
        data.path().to_str().unwrap(),
        "MatePad",
        "harmonyos",
    )
    .unwrap();
    wait_until("the request on A", 20_000, || {
        a.lib.pairing_request().is_some()
    });
    let request = a.lib.pairing_request().unwrap();
    assert_eq!(request.confirm_code, pending.confirm_code());
    assert_eq!(request.device_name, "MatePad");
    a.lib.answer_pairing(&request.id, true).unwrap();
    let b = Device {
        lib: pending.finish().unwrap(),
        _root: root,
        data,
    };
    b.lib.set_lan_enabled(false).unwrap();
    wait_until("the note on B", 20_000, || {
        b.read("Biology/Cells.md").as_deref() == Some("# Cells\n")
    });
    assert!(b.cloud_json().contains("\"webdav\""));

    let note = a.lib.open_note("Biology/Cells.md").unwrap();
    note.replace(8, 0, "Mitochondria\n").unwrap();
    note.save().unwrap();
    wait_until("A's edit on B", 20_000, || {
        b.read("Biology/Cells.md").as_deref() == Some("# Cells\nMitochondria\n")
    });
    b.lib.create_note("Biology", "Ribosomes").unwrap();
    wait_until("B's note on A", 20_000, || {
        a.read("Biology/Ribosomes.md").is_some()
    });

    // The server goes away: edits wait on the device and go up after.
    *srv.down.lock().unwrap() = true;
    wait_until("A sees the server gone", 20_000, || {
        a.lib.sync_status().state != SyncState::Online || a.lib.sync_status().message.is_some()
    });
    a.lib.create_note("Biology", "Nucleus").unwrap();
    *srv.down.lock().unwrap() = false;
    wait_until("A's offline note on B", 30_000, || {
        b.read("Biology/Nucleus.md").is_some()
    });

    b.lib.disable_cloud_sync(CloudProvider::WebDav).unwrap();
    assert!(!b.cloud_json().contains("webdav"));
    assert!(b.lib.webdav_sync_account().is_none());
}

#[test]
fn nextcloud_folder_sync_two_devices() {
    let (srv, base) = start();
    // The server's plain address is enough: the files folder is found.
    two_devices(&srv, &base, NC);
    // On Nextcloud an unchanged folder is not listed again: a quiet check
    // is one listing.
    inkstead_core::set_webdav_poll_for_test(200);
    let a = Device::new();
    a.lib
        .enable_webdav_sync(&base, USER, PASSWORD, "iPad", "ipados")
        .unwrap();
    wait_until("the upload", 15_000, || {
        a.lib.sync_status().transports.contains(&Transport::WebDav)
    });
    std::thread::sleep(Duration::from_millis(500));
    let before = srv.propfinds.load(Ordering::SeqCst);
    std::thread::sleep(Duration::from_secs(1));
    let quiet = srv.propfinds.load(Ordering::SeqCst) - before;
    assert!(quiet > 0);
    // Several checks at 200 ms, each a single listing of the root.
    let folders = srv
        .items
        .lock()
        .unwrap()
        .iter()
        .filter(|(k, v)| v.folder && k.starts_with(&format!("{NC}Inkstead Sync/")))
        .count() as u32;
    assert!(folders > 3, "{folders}");
    assert!(quiet <= 8, "{quiet} listings in a quiet second");
}

#[test]
fn plain_webdav_folder_sync_two_devices() {
    let (srv, base) = start();
    two_devices(&srv, &format!("{base}/{PLAIN}"), PLAIN);
}

#[test]
fn nextcloud_login_flow_v2() {
    let (srv, base) = start();
    // Any address of the server will do.
    let login =
        inkstead_core::nextcloud_login_start(&format!("{base}/remote.php/dav/files/x/")).unwrap();
    assert!(login.login_url.ends_with("/login/v2/flow/abc"));
    assert_eq!(login.poll_token, "tok-1");
    assert!(
        inkstead_core::nextcloud_login_poll(&login.poll_endpoint, &login.poll_token)
            .unwrap()
            .is_none()
    );
    assert!(
        inkstead_core::nextcloud_login_poll(&login.poll_endpoint, &login.poll_token)
            .unwrap()
            .is_none()
    );
    let creds = inkstead_core::nextcloud_login_poll(&login.poll_endpoint, &login.poll_token)
        .unwrap()
        .unwrap();
    assert_eq!(creds.login_name, USER);
    assert_eq!(creds.app_password, "from-login-flow");
    assert_eq!(creds.webdav_url, format!("{base}/{NC}"));
    assert_eq!(srv.polls.load(Ordering::SeqCst), 3);
    // The app password works for backups.
    let a = Device::new();
    let s = a
        .lib
        .connect_webdav(&creds.webdav_url, &creds.login_name, &creds.app_password)
        .unwrap();
    assert_eq!(s.url, creds.webdav_url);
    // Not a Nextcloud: a clear error.
    let err = inkstead_core::nextcloud_login_start("http://127.0.0.1:9").unwrap_err();
    assert!(err.to_string().contains("could not be reached"), "{err}");
}

fn backup_files(dir: &std::path::Path) -> Vec<String> {
    let mut v: Vec<String> = fs::read_dir(dir)
        .unwrap()
        .flatten()
        .map(|e| e.file_name().to_string_lossy().into_owned())
        .collect();
    v.sort();
    v
}

#[test]
fn backups_to_a_folder() {
    let a = Device::new();
    a.lib.create_folder("", "Biology").unwrap();
    a.lib.create_note("Biology", "Cells").unwrap();
    let place = tempfile::tempdir().unwrap();
    let folder = place.path().join("iCloud Drive/Backups");
    let folder_s = folder.to_str().unwrap();

    // Nothing set up: nothing due.
    assert!(!a.lib.backup_due());
    let s = a
        .lib
        .set_backup_folder(folder_s, "iCloud Drive", true)
        .unwrap();
    assert_eq!(s.folder, folder_s);
    assert_eq!(s.folder_label, "iCloud Drive");
    assert!(s.folder_direct && s.url.is_empty());
    assert!(folder.is_dir());
    assert_eq!(s.schedule, BackupSchedule::Daily);
    assert!(a.lib.backup_due());

    let made = a.lib.back_up_now("").unwrap();
    assert!(!made.encrypted);
    assert_eq!(backup_files(&folder), vec![made.name.clone()]);
    let s = a.lib.backup_settings();
    assert!(s.last_backup_ms > 0 && s.last_error.is_empty());
    assert!(!a.lib.backup_due());
    assert_eq!(a.lib.list_backups("").unwrap().len(), 1);
    assert_eq!(
        inkstead_core::list_folder_backups(folder_s).unwrap()[0].name,
        made.name
    );

    // Restored as a new library.
    let target = place.path().join("restored");
    let name =
        inkstead_core::restore_folder_backup(folder_s, &made.name, "", target.to_str().unwrap())
            .unwrap();
    assert_eq!(name, a.lib.name());
    assert!(target.join("Biology/Cells.md").is_file());

    // Old backups of this library and other files all stay.
    for d in 1..=40 {
        let old = format!(
            "Inkstead-{}-2025-{:02}-{:02}T0300.zip",
            made.library,
            1 + d % 12,
            1 + d % 28
        );
        fs::write(folder.join(old), b"zip").unwrap();
    }
    fs::write(folder.join("Inkstead-Other-2025-01-01T0300.zip"), b"zip").unwrap();
    fs::write(folder.join("notes.txt"), b"mine").unwrap();
    a.lib.set_backup_schedule(BackupSchedule::Weekly).unwrap();
    std::thread::sleep(Duration::from_millis(1100));
    // A second backup in the same minute is refused; nothing is replaced.
    match a.lib.back_up_now("") {
        Ok(second) => assert!(backup_files(&folder).contains(&second.name)),
        Err(e) => assert!(e.to_string().contains("already there"), "{e}"),
    }
    let left = backup_files(&folder);
    assert!(left.contains(&made.name));
    assert!(left.contains(&"notes.txt".to_owned()));
    assert!(left.contains(&"Inkstead-Other-2025-01-01T0300.zip".to_owned()));
    let mine = left
        .iter()
        .filter(|n| n.starts_with(&format!("Inkstead-{}-", made.library)))
        .count();
    assert!(mine >= 41, "{left:?}");
    assert!(!left.iter().any(|n| n.ends_with(".part")));
    assert_eq!(a.lib.backup_settings().schedule, BackupSchedule::Weekly);

    // A folder that can't be written is refused when it is chosen.
    let file = place.path().join("a-file");
    fs::write(&file, b"x").unwrap();
    let err = a
        .lib
        .set_backup_folder(file.join("sub").to_str().unwrap(), "X", true)
        .unwrap_err();
    assert!(err.to_string().contains("can't write"), "{err}");
    // The folder chosen before stays.
    assert_eq!(a.lib.backup_settings().folder, folder_s);
    // A folder inside the library is refused: the next backup would hold it.
    let inside = a.lib.root().join("Backups");
    let err = a
        .lib
        .set_backup_folder(inside.to_str().unwrap(), "X", true)
        .unwrap_err();
    assert!(err.to_string().contains("outside the library"), "{err}");
    assert_eq!(a.lib.backup_settings().folder, folder_s);

    // A WebDAV server replaces the folder.
    let (_srv, base) = start();
    let s = a.lib.connect_webdav(&base, USER, PASSWORD).unwrap();
    assert!(s.folder.is_empty() && !s.url.is_empty());
    assert_eq!(s.schedule, BackupSchedule::Weekly);
}

/// Android: the app copies the backup into a document tree itself.
#[test]
fn backups_the_app_copies() {
    let a = Device::new();
    a.lib.create_note("", "Cells").unwrap();
    a.lib
        .set_backup_folder("content://tree/primary%3ABackups", "Backups", false)
        .unwrap();
    // The core can't write there.
    assert!(a.lib.back_up_now("").is_err());
    let staging = tempfile::tempdir().unwrap();
    let out = staging.path().join("out");
    let made = a.lib.make_backup_in(out.to_str().unwrap()).unwrap();
    assert_eq!(made.files.last(), Some(&made.entry.name));
    assert!(out.join(&made.entry.name).is_file());
    // Nothing kept until the copy is done.
    assert_eq!(a.lib.backup_settings().last_backup_ms, 0);

    // The tree already holds old backups.
    let mut present: Vec<String> = (1..=30)
        .map(|d| format!("Inkstead-{}-2025-03-{d:02}T0300.zip", made.entry.library))
        .collect();
    present.push(made.entry.name.clone());
    present.push("Inkstead-Other-2025-03-01T0300.zip".into());
    let delete = a.lib.finish_backup(&made.entry.name, "", &present).unwrap();
    // Nothing is to be deleted: old backups stay.
    assert!(delete.is_empty(), "{delete:?}");
    let s = a.lib.backup_settings();
    assert!(s.last_backup_ms > 0 && s.last_error.is_empty());
    assert!(!a.lib.backup_due());

    // A failed copy is kept for the Backup page and nothing is deleted.
    let out = staging.path().join("out2");
    let made = a.lib.make_backup_in(out.to_str().unwrap()).unwrap();
    let delete = a
        .lib
        .finish_backup(&made.entry.name, "The folder is gone.", &present)
        .unwrap();
    assert!(delete.is_empty());
    assert_eq!(a.lib.backup_settings().last_error, "The folder is gone.");
}

/// HarmonyOS runs background work in its own process: the backup is made
/// from the folder without opening the library, and a lock file keeps two
/// processes from backing up at once.
#[test]
fn background_backup_without_opening() {
    let a = Device::new();
    a.lib.create_note("", "Cells").unwrap();
    let place = tempfile::tempdir().unwrap();
    let folder = place.path().join("Backups");
    let root = a.lib.root().to_str().unwrap().to_owned();
    let data = a.data.path().to_str().unwrap().to_owned();

    // Nothing set up: nothing to do.
    assert_eq!(
        inkstead_core::back_up_closed_library(&root, &data, "").unwrap(),
        None
    );
    a.lib
        .set_backup_folder(folder.to_str().unwrap(), "Backups", true)
        .unwrap();

    // Another process holds the lock.
    let lock = a
        .data
        .path()
        .join("libraries")
        .join(a.lib.id())
        .join("backup.lock");
    fs::write(&lock, b"").unwrap();
    let err = inkstead_core::back_up_closed_library(&root, &data, "").unwrap_err();
    assert!(err.to_string().contains("running already"), "{err}");
    assert!(
        a.lib
            .back_up_now("")
            .unwrap_err()
            .to_string()
            .contains("running already")
    );
    fs::remove_file(&lock).unwrap();

    let made = inkstead_core::back_up_closed_library(&root, &data, "")
        .unwrap()
        .unwrap();
    assert!(folder.join(&made.name).is_file());
    assert!(!lock.exists());
    // The app sees the result, and nothing is due now.
    assert!(a.lib.backup_settings().last_backup_ms > 0);
    assert!(!a.lib.backup_due());
    assert_eq!(
        inkstead_core::back_up_closed_library(&root, &data, "").unwrap(),
        None
    );

    // Encrypted: the background needs the recipient the app keeps.
    a.lib
        .set_up_encryption("correct horse battery staple", true)
        .unwrap();
    a.lib.set_backup_encryption(true).unwrap();
    a.lib.set_backup_schedule(BackupSchedule::Daily).unwrap();
    let s = fs::read_to_string(lock.with_file_name("backup.json")).unwrap();
    assert!(s.contains("\"recipient\""), "{s}");
}

/// Notes of another app in a folder on the server: browsing to it, finding the files below it and bringing them
/// to the device with their folders. Nothing on the server changes.
#[test]
fn note_files_come_from_a_webdav_folder() {
    for base in [NC, PLAIN] {
        let (srv, host) = start();
        let put = |path: &str, folder: bool, bytes: &[u8]| {
            let version = srv.tick();
            srv.items.lock().unwrap().insert(
                format!("{base}{path}"),
                Item {
                    bytes: bytes.to_vec(),
                    folder,
                    version,
                },
            );
        };
        put("Goodnotes/", true, b"");
        put("Goodnotes/Loose.goodnotes", false, b"loose");
        put("Goodnotes/backup.log", false, b"log");
        put("Goodnotes/Year 2/", true, b"");
        put("Goodnotes/Year 2/Biology/", true, b"");
        put("Goodnotes/Year 2/Biology/Cells.GOODNOTES", false, b"cells!");
        put("Other/", true, b"");
        put("Other/Elsewhere.goodnotes", false, b"no");
        let before = srv.files(base);
        let url = format!("{host}/{base}");
        let types = vec!["goodnotes".to_owned()];

        let top = inkstead_core::import::webdav_folder(&url, USER, PASSWORD, "").unwrap();
        let names: Vec<_> = top.iter().map(|e| (e.name.as_str(), e.is_folder)).collect();
        assert_eq!(names, [("Goodnotes", true), ("Other", true)]);
        // Folders first, then files, each by name.
        let inside =
            inkstead_core::import::webdav_folder(&url, USER, PASSWORD, "Goodnotes").unwrap();
        let names: Vec<_> = inside
            .iter()
            .map(|e| (e.name.as_str(), e.is_folder, e.size))
            .collect();
        assert_eq!(
            names,
            [
                ("Year 2", true, 0),
                ("backup.log", false, 3),
                ("Loose.goodnotes", false, 5)
            ]
        );

        let found =
            inkstead_core::import::find_webdav_files(&url, USER, PASSWORD, "Goodnotes", &types)
                .unwrap();
        let paths: Vec<_> = found.iter().map(|f| (f.path.as_str(), f.size)).collect();
        assert_eq!(
            paths,
            [
                ("Loose.goodnotes", 5),
                ("Year 2/Biology/Cells.GOODNOTES", 6)
            ]
        );

        let to = tempfile::tempdir().unwrap();
        let dir = to.path().to_str().unwrap();
        for file in &found {
            inkstead_core::import::download_webdav_file(
                &url,
                USER,
                PASSWORD,
                "Goodnotes",
                &file.path,
                dir,
            )
            .unwrap();
        }
        assert_eq!(
            fs::read(to.path().join("Loose.goodnotes")).unwrap(),
            b"loose"
        );
        assert_eq!(
            fs::read(to.path().join("Year 2/Biology/Cells.GOODNOTES")).unwrap(),
            b"cells!"
        );
        assert_eq!(srv.files(base), before);

        // A folder or file that has gone, and a wrong password, say so and leave nothing behind.
        assert!(inkstead_core::import::webdav_folder(&url, USER, PASSWORD, "Gone").is_err());
        assert!(
            inkstead_core::import::find_webdav_files(&url, USER, PASSWORD, "Gone", &types).is_err()
        );
        let refused = inkstead_core::import::webdav_folder(&url, USER, "wrong", "").unwrap_err();
        assert!(refused.to_string().contains("app password"), "{refused}");
        // Below the top a refusal is about the folder.
        let refused =
            inkstead_core::import::webdav_folder(&url, USER, "wrong", "Goodnotes").unwrap_err();
        assert!(
            refused.to_string().contains("does not let this account"),
            "{refused}"
        );
        let empty = tempfile::tempdir().unwrap();
        let dir = empty.path().to_str().unwrap();
        for path in [
            "Gone.goodnotes",
            "../Other/Elsewhere.goodnotes",
            "/etc/x",
            "",
        ] {
            assert!(
                inkstead_core::import::download_webdav_file(
                    &url,
                    USER,
                    PASSWORD,
                    "Goodnotes",
                    path,
                    dir
                )
                .is_err(),
                "{path}"
            );
        }
        assert_eq!(fs::read_dir(empty.path()).unwrap().count(), 0);
    }
}
