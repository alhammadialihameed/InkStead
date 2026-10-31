// SPDX-License-Identifier: GPL-3.0-or-later

//! Backups to WebDAV and Nextcloud (SYN-19) and restoring them (SYN-22),
//! against an in-test WebDAV server that answers like Nextcloud: the
//! files folder under `/remote.php/dav/files/<user>/`, basic
//! authentication with an app password, and chunked upload v2.

use std::collections::{BTreeMap, HashMap};
use std::fs;
use std::sync::{Arc, Mutex};

use axum::Router;
use axum::body::Bytes;
use axum::extract::{Path, State};
use axum::http::{HeaderMap, Method, StatusCode};
use axum::response::{IntoResponse, Response};
use axum::routing::any;
use inkstead_core::{BackupSchedule, Library, OpenOptions};

const USER: &str = "ali";
const PASSWORD: &str = "app-pass-1";

#[derive(Default)]
struct Dav {
    /// Path (decoded, no leading `/`, folders end in `/`) to content.
    items: Mutex<BTreeMap<String, Vec<u8>>>,
    /// Requests per method.
    calls: Mutex<HashMap<String, u32>>,
}

type S = State<Arc<Dav>>;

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

fn authorized(headers: &HeaderMap) -> bool {
    // "ali:app-pass-1" in base64.
    headers.get("authorization").and_then(|v| v.to_str().ok()) == Some("Basic YWxpOmFwcC1wYXNzLTE=")
}

fn multistatus(entries: &[(String, Option<usize>)]) -> Response {
    let mut body = String::from("<?xml version=\"1.0\"?><d:multistatus xmlns:d=\"DAV:\">");
    for (href, size) in entries {
        body.push_str(&format!(
            "<d:response><d:href>{href}</d:href><d:propstat><d:prop>"
        ));
        match size {
            None => body.push_str("<d:resourcetype><d:collection/></d:resourcetype>"),
            Some(n) => body.push_str(&format!(
                "<d:resourcetype/><d:getcontentlength>{n}</d:getcontentlength>"
            )),
        }
        body.push_str("</d:prop><d:status>HTTP/1.1 200 OK</d:status></d:propstat></d:response>");
    }
    body.push_str("</d:multistatus>");
    (StatusCode::from_u16(207).unwrap(), body).into_response()
}

fn encode_path(p: &str) -> String {
    p.split('/')
        .map(|s| s.replace(' ', "%20"))
        .collect::<Vec<_>>()
        .join("/")
}

async fn handle(
    State(dav): S,
    method: Method,
    headers: HeaderMap,
    Path(raw): Path<String>,
    body: Bytes,
) -> Response {
    *dav.calls
        .lock()
        .unwrap()
        .entry(method.as_str().to_owned())
        .or_default() += 1;
    if !authorized(&headers) {
        return (StatusCode::UNAUTHORIZED, "").into_response();
    }
    let path = decode(&raw);
    let files = format!("remote.php/dav/files/{USER}/");
    let uploads = format!("remote.php/dav/uploads/{USER}/");
    let is_ours = path.starts_with(&files) || path.starts_with(&uploads);
    if !is_ours {
        // Only Nextcloud's own paths are WebDAV here.
        return (StatusCode::NOT_FOUND, "").into_response();
    }
    let dest = || {
        let d = headers["destination"].to_str().unwrap();
        let at = d.find("/remote.php/").unwrap();
        decode(&d[at + 1..])
    };
    let mut items = dav.items.lock().unwrap();
    match method.as_str() {
        "PROPFIND" => {
            let folder = format!("{}/", path.trim_end_matches('/'));
            if folder != files && !items.contains_key(&folder) {
                return (StatusCode::NOT_FOUND, "").into_response();
            }
            let mut out = vec![(format!("/{}", encode_path(&folder)), None)];
            if headers.get("depth").and_then(|d| d.to_str().ok()) == Some("1") {
                for (k, v) in items.iter() {
                    let Some(rest) = k.strip_prefix(&folder) else {
                        continue;
                    };
                    let rest = rest.trim_end_matches('/');
                    if rest.is_empty() || rest.contains('/') {
                        continue;
                    }
                    let size = if k.ends_with('/') {
                        None
                    } else {
                        Some(v.len())
                    };
                    out.push((format!("/{}", encode_path(k)), size));
                }
            }
            multistatus(&out)
        }
        "MKCOL" => {
            let folder = format!("{}/", path.trim_end_matches('/'));
            if items.contains_key(&folder) {
                return (StatusCode::METHOD_NOT_ALLOWED, "").into_response();
            }
            if folder.starts_with(&uploads) {
                // Chunked upload v2 names its destination from the start.
                assert!(dest().starts_with(&files));
            }
            items.insert(folder, Vec::new());
            StatusCode::CREATED.into_response()
        }
        "PUT" => {
            if path.starts_with(&uploads) {
                assert!(headers.contains_key("oc-total-length"));
                assert!(dest().starts_with(&files));
            }
            let parent = format!("{}/", path.rsplit_once('/').unwrap().0);
            if parent != files && !items.contains_key(&parent) {
                return (StatusCode::CONFLICT, "").into_response();
            }
            items.insert(path, body.to_vec());
            StatusCode::CREATED.into_response()
        }
        "MOVE" => {
            // Only the end of a chunked upload.
            let folder = path.strip_suffix("/.file").unwrap().to_owned() + "/";
            let total: usize = headers["oc-total-length"]
                .to_str()
                .unwrap()
                .parse()
                .unwrap();
            let mut joined = Vec::new();
            let chunks: Vec<String> = items
                .keys()
                .filter(|k| k.starts_with(&folder) && *k != &folder)
                .cloned()
                .collect();
            for k in &chunks {
                joined.extend(items.remove(k).unwrap());
            }
            items.remove(&folder);
            assert_eq!(joined.len(), total);
            items.insert(dest(), joined);
            StatusCode::CREATED.into_response()
        }
        "GET" => match items.get(&path) {
            Some(b) if !path.ends_with('/') => (StatusCode::OK, b.clone()).into_response(),
            _ => (StatusCode::NOT_FOUND, "").into_response(),
        },
        "DELETE" => {
            let keys: Vec<String> = items
                .keys()
                .filter(|k| **k == path || k.starts_with(&format!("{path}/")))
                .cloned()
                .collect();
            if keys.is_empty() {
                return (StatusCode::NOT_FOUND, "").into_response();
            }
            for k in keys {
                items.remove(&k);
            }
            StatusCode::NO_CONTENT.into_response()
        }
        _ => (StatusCode::METHOD_NOT_ALLOWED, "").into_response(),
    }
}

fn start_dav() -> (Arc<Dav>, String) {
    let dav = Arc::new(Dav::default());
    let app = Router::new()
        .route("/{*path}", any(handle))
        .layer(axum::extract::DefaultBodyLimit::disable())
        .with_state(Arc::clone(&dav));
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
    (dav, format!("http://127.0.0.1:{port}"))
}

fn library() -> (Library, tempfile::TempDir, tempfile::TempDir) {
    let root = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let lib = Library::open_with(
        root.path(),
        OpenOptions {
            device_id: None,
            app_data_dir: Some(data.path().to_owned()),
            ..Default::default()
        },
    )
    .unwrap();
    (lib, root, data)
}

fn backups(dav: &Dav) -> Vec<String> {
    let prefix = format!("remote.php/dav/files/{USER}/Inkstead/");
    dav.items
        .lock()
        .unwrap()
        .keys()
        .filter_map(|k| k.strip_prefix(&prefix).map(str::to_owned))
        .filter(|k| !k.is_empty())
        .collect()
}

#[test]
fn back_up_to_nextcloud_and_restore() {
    let (dav, base) = start_dav();
    let (lib, _root, data) = library();
    lib.create_folder("", "Biology").unwrap();
    lib.create_note("Biology", "Cells").unwrap();
    let note = lib.open_note("Biology/Cells.md").unwrap();
    note.replace(8, 0, "Mitochondria\n").unwrap();
    note.save().unwrap();
    let pdf =
        std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/fixtures/documents/text.pdf");
    lib.import_file(pdf.to_str().unwrap(), "").unwrap();
    // Something that does not compress, so the zip needs several chunks.
    let src = tempfile::tempdir().unwrap();
    let mut x = 0x2545_f491_4f6c_dd1du64;
    let image: Vec<u8> = (0..70_000)
        .map(|_| {
            x ^= x << 13;
            x ^= x >> 7;
            x ^= x << 17;
            (x >> 24) as u8
        })
        .collect();
    fs::write(src.path().join("Diagram.png"), &image).unwrap();
    lib.import_file(src.path().join("Diagram.png").to_str().unwrap(), "")
        .unwrap();

    // Nothing set up yet.
    assert!(lib.backup_settings().url.is_empty());
    assert!(!lib.backup_due());
    assert!(lib.back_up_now(PASSWORD).is_err());

    // A wrong app password is refused and nothing is kept.
    let err = lib.connect_webdav(&base, USER, "wrong").unwrap_err();
    assert!(err.to_string().contains("app password"), "{err}");
    assert!(lib.backup_settings().url.is_empty());

    // The bare address finds the Nextcloud files folder.
    let found = inkstead_core::webdav_check(&base, USER, PASSWORD).unwrap();
    assert_eq!(found, format!("{base}/remote.php/dav/files/{USER}/"));
    let settings = lib.connect_webdav(&base, USER, PASSWORD).unwrap();
    assert_eq!(settings.url, found);
    assert_eq!(settings.schedule, BackupSchedule::Daily);
    assert_eq!(settings.last_backup_ms, 0);
    assert!(lib.backup_due());
    // The password is not written anywhere by the core.
    let json = fs::read_to_string(
        data.path()
            .join("libraries")
            .join(lib.id())
            .join("backup.json"),
    )
    .unwrap();
    assert!(!json.contains(PASSWORD) && json.contains(USER), "{json}");

    // Back up, in chunks of 16 KiB.
    inkstead_core::set_webdav_chunk_for_test(16 * 1024);
    let entry = lib.back_up_now(PASSWORD).unwrap();
    inkstead_core::set_webdav_chunk_for_test(0);
    assert!(entry.name.starts_with("Inkstead-") && entry.name.ends_with(".zip"));
    assert!(entry.size > 16 * 1024, "{}", entry.size);
    assert!(dav.calls.lock().unwrap().get("MOVE").copied().unwrap_or(0) == 1);
    assert_eq!(backups(&dav), vec![entry.name.clone()]);
    let s = lib.backup_settings();
    assert!(s.last_backup_ms > 0 && s.last_error.is_empty());
    assert!(!lib.backup_due());
    let listed = lib.list_backups(PASSWORD).unwrap();
    assert_eq!(listed.len(), 1);
    assert_eq!(listed[0].name, entry.name);
    assert_eq!(listed[0].size, entry.size);

    // Old backups of this library are pruned, other libraries' stay.
    {
        let mut items = dav.items.lock().unwrap();
        let folder = format!("remote.php/dav/files/{USER}/Inkstead/");
        for day in 1..=40 {
            let name = format!(
                "{}Inkstead-{}-2025-01-{:02}T0300.zip",
                folder,
                entry.library,
                day % 28 + 1
            );
            items.insert(
                name.replace("-01-", &format!("-{:02}-", day / 28 + 1)),
                vec![1],
            );
        }
        items.insert(
            format!("{folder}Inkstead-Other-2020-01-01T0000.zip"),
            vec![1],
        );
        items.insert(format!("{folder}notes.txt"), vec![1]);
    }
    lib.back_up_now(PASSWORD).unwrap();
    let left = backups(&dav);
    assert!(left.len() < 30, "{left:?}");
    assert!(left.contains(&"Inkstead-Other-2020-01-01T0000.zip".to_owned()));
    assert!(left.contains(&"notes.txt".to_owned()));

    // A failed backup is kept as the last error; the next waits an hour.
    lib.set_backup_schedule(BackupSchedule::Off).unwrap();
    assert!(!lib.backup_due());
    let err = lib.back_up_now("wrong").unwrap_err();
    assert!(err.to_string().contains("app password"), "{err}");
    let s = lib.backup_settings();
    assert!(s.last_error.contains("app password"), "{}", s.last_error);
    assert_eq!(s.schedule, BackupSchedule::Off);

    // Restore the first backup as a new library, on "another device".
    let all = inkstead_core::list_webdav_backups(&s.url, USER, PASSWORD).unwrap();
    assert!(all.len() >= 2);
    let target = tempfile::tempdir().unwrap();
    let dir = target.path().join("Restored");
    let name = inkstead_core::restore_webdav_backup(
        &s.url,
        USER,
        PASSWORD,
        &entry.name,
        dir.to_str().unwrap(),
    )
    .unwrap();
    assert_eq!(name, lib.name());
    let data2 = tempfile::tempdir().unwrap();
    let back = Library::open_with(
        &dir,
        OpenOptions {
            device_id: None,
            app_data_dir: Some(data2.path().to_owned()),
            ..Default::default()
        },
    )
    .unwrap();
    assert_ne!(back.id(), lib.id());
    assert_eq!(
        fs::read_to_string(dir.join("Biology/Cells.md")).unwrap(),
        "# Cells\nMitochondria\n"
    );
    assert_eq!(
        fs::read(dir.join("text.pdf")).unwrap(),
        fs::read(&pdf).unwrap()
    );
    assert_eq!(fs::read(dir.join("Diagram.png")).unwrap(), image);
    // The history came along: the note opens from its log.
    let again = back.open_note("Biology/Cells.md").unwrap();
    assert_eq!(again.text(), "# Cells\nMitochondria\n");
    // Not into a folder with files in it; nothing is left half-done.
    let err = inkstead_core::restore_webdav_backup(
        &s.url,
        USER,
        PASSWORD,
        &entry.name,
        dir.to_str().unwrap(),
    )
    .unwrap_err();
    assert!(err.to_string().contains("not empty"), "{err}");
    let missing = target.path().join("Missing");
    assert!(
        inkstead_core::restore_webdav_backup(
            &s.url,
            USER,
            PASSWORD,
            "Inkstead-x-2020-01-01T0000.zip",
            missing.to_str().unwrap(),
        )
        .is_err()
    );
    assert_eq!(fs::read_dir(&missing).unwrap().count(), 0);

    // Forgetting the server keeps the backups.
    lib.disconnect_webdav().unwrap();
    assert!(lib.backup_settings().url.is_empty());
    assert!(!backups(&dav).is_empty());
}

#[test]
fn plain_webdav_address() {
    let (dav, base) = start_dav();
    let (lib, _root, _data) = library();
    lib.create_note("", "Hello").unwrap();
    // A full WebDAV address is used as it is; uploads go in one request.
    let url = format!("{base}/remote.php/dav/files/{USER}/Backups/");
    dav.items
        .lock()
        .unwrap()
        .insert(format!("remote.php/dav/files/{USER}/Backups/"), Vec::new());
    let s = lib.connect_webdav(&url, USER, PASSWORD).unwrap();
    assert_eq!(s.url, url);
    let entry = lib.back_up_now(PASSWORD).unwrap();
    assert!(dav.calls.lock().unwrap().get("MOVE").is_none());
    let key = format!(
        "remote.php/dav/files/{USER}/Backups/Inkstead/{}",
        entry.name
    );
    assert!(dav.items.lock().unwrap().contains_key(&key));
    // An address with nothing behind it.
    let err = lib
        .connect_webdav(&format!("{base}/nothing/here"), USER, PASSWORD)
        .unwrap_err();
    assert!(err.to_string().contains("No WebDAV folder"), "{err}");
}
