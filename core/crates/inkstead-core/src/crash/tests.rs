// SPDX-License-Identifier: GPL-3.0-or-later

use std::sync::Arc;
use std::sync::atomic::{AtomicUsize, Ordering};

use super::*;
use crate::library::Library;

fn context() -> CrashContext {
    CrashContext {
        app_version: "1.0.0".into(),
        channel: "dev".into(),
        os_name: "iPadOS".into(),
        os_version: "18.2".into(),
        device_model: "iPad14,1".into(),
        memory_mb: 8192,
    }
}

fn store() -> (tempfile::TempDir, CrashStore) {
    let dir = tempfile::tempdir().unwrap();
    let store = CrashStore::open(&dir.path().join("crash-reports")).unwrap();
    (dir, store)
}

/// The test markers: what must never show up in a report.
struct Markers {
    _dir: tempfile::TempDir,
    root: String,
    note_path: String,
    device: String,
    words: Vec<&'static str>,
}

/// A test library with marked names and content.
fn marked_library() -> Markers {
    let dir = tempfile::tempdir().unwrap();
    let root = dir.path().join("Kimberly Quokka Library");
    let lib = Library::open(&root).unwrap();
    let item = lib.create_note("", "Zebrafinch Diary").unwrap();
    let note = lib.open_note(&item.path).unwrap();
    note.set_text("# Zebrafinch Diary\n\nMARKERCONTENT sentence about the quokka.\n");
    note.save().unwrap();
    Markers {
        root: root.to_string_lossy().into_owned(),
        note_path: root.join(&item.path).to_string_lossy().into_owned(),
        device: lib.device_id().to_string(),
        words: vec![
            "Kimberly",
            "Quokka",
            "quokka",
            "Zebrafinch",
            "MARKERCONTENT",
        ],
        _dir: dir,
    }
}

fn assert_clean(text: &str, m: &Markers) {
    for w in &m.words {
        assert!(!text.contains(w), "{w:?} leaked into:\n{text}");
    }
    assert!(!text.contains(&m.root), "the library path leaked:\n{text}");
    assert!(!text.contains(&m.device), "the device id leaked:\n{text}");
    let body = m.device.split_once('-').map_or("", |(_, b)| b);
    assert!(!text.contains(body), "the device id leaked:\n{text}");
    assert!(!text.contains("example.org"), "an address leaked:\n{text}");
}

#[test]
fn a_report_has_no_content_no_file_names_and_no_identifiers() {
    let m = marked_library();
    let (_dir, store) = store();
    let err = crate::Error::NotFound(format!("{} in {}", "MARKERCONTENT quokka", m.note_path));
    let message = format!(
        "open {} failed: {err:?}; device {}; user kim@example.org; server https://sync.example.org/Quokka",
        m.note_path, m.device
    );
    let frames = vec![
        format!(
            "0: inkstead_core::library::Library::open_note at {}:12",
            m.note_path
        ),
        "1: inkstead_core::doc::note::Note::save at /Users/ali/src/core/src/doc/note.rs:380:9"
            .to_owned(),
        format!("2: Inkstead 0x0000000104a8c000 + 1234 ({})", m.root),
    ];
    let id = store
        .record(
            "swift-exception",
            "NSInvalidArgumentException",
            &message,
            &frames,
            &context(),
            1_700_000_000_000,
            false,
            false,
        )
        .unwrap();

    let view = store.view(&id).unwrap();
    assert_clean(&view, &m);
    let r = store.report(&id).unwrap();
    assert_clean(&String::from_utf8(send::envelope(&r)).unwrap(), &m);
    assert_clean(
        &store
            .email(&id, &Endpoint::Email("crashes@example.test".into()))
            .unwrap()
            .body,
        &m,
    );
    let file = std::fs::read_to_string(store.dir().join(format!("{id}.json"))).unwrap();
    assert_clean(&file, &m);
    // The code frame keeps its place; the address stays for symbolication.
    assert!(view.contains("note.rs:380:9"), "{view}");
    assert!(view.contains("0x0000000104a8c000"), "{view}");
    for field in [
        "iPadOS",
        "18.2",
        "iPad14,1",
        "1.0.0",
        "NSInvalidArgumentException",
    ] {
        assert!(view.contains(field), "{field} missing:\n{view}");
    }
    for absent in ["\"user\"", "server_name", "ip_address"] {
        assert!(!view.contains(absent), "{absent} in:\n{view}");
    }
}

#[test]
fn a_core_panic_writes_a_clean_report_with_the_log() {
    let m = marked_library();
    let dir = tempfile::tempdir().unwrap();
    let store = install(&dir.path().join("crash-reports"), context(), 1_000).unwrap();
    log_event("library.opened", None);
    log_event("sync.failed Zebrafinch", Some("SYNC-003"));
    log_event("note.saved", Some("not a code"));
    let path = m.note_path.clone();
    let _ = std::panic::catch_unwind(move || {
        let e = std::io::Error::other("MARKERCONTENT");
        panic!("crash-test-panic {path}: {:?}", e);
    });
    let found = store
        .reports()
        .into_iter()
        .find(|r| r.title.contains("crash-test-panic"))
        .expect("the hook wrote a report");
    assert_eq!(found.kind, "rust-panic");
    assert!(found.early);
    let view = store.view(&found.id).unwrap();
    assert_clean(&view, &m);
    assert!(view.contains("library.opened"), "{view}");
    assert!(view.contains("SYNC-003"), "{view}");
    assert!(view.contains("\"error_codes\": \"SYNC-003\""), "{view}");
    assert!(
        view.contains("tests.rs:"),
        "the panic location is kept:\n{view}"
    );
    // The binaries go along for the server, out of the frames.
    #[cfg(target_vendor = "apple")]
    {
        let r = store.report(&found.id).unwrap();
        assert!(!r.images.is_empty(), "no images");
        assert!(r.frames.iter().all(|f| !f.starts_with("image ")));
        check_envelope(&String::from_utf8(send::envelope(&r)).unwrap()).unwrap();
    }
    // The log survives into the next run for a crash found on launch.
    install(&dir.path().join("crash-reports"), context(), 2_000).unwrap();
    assert!(store.previous_log().iter().any(|l| l.ends_with("SYNC-003")));
}

#[test]
fn two_early_crashes_in_a_row_start_safe_mode() {
    let (_dir, store) = store();
    let first = store.launch_begin(0);
    assert!(!first.safe_mode);
    // It crashed before settling.
    let second = store.launch_begin(5_000);
    assert_eq!(second.early_crashes, 1);
    assert!(!second.safe_mode);
    assert!(store.is_early(9_000));
    assert!(!store.is_early(16_000));
    let third = store.launch_begin(9_000);
    assert_eq!(third.early_crashes, 2);
    assert!(third.safe_mode);
    // Safe mode lived 10 seconds: the next launch is normal again.
    store.launch_settled();
    let fourth = store.launch_begin(60_000);
    assert!(!fourth.safe_mode);
    assert_eq!(fourth.early_crashes, 0);
}

#[test]
fn settings_default_to_ask_and_the_inkstead_server() {
    assert_eq!(CrashSetting::parse(None), CrashSetting::Ask);
    assert_eq!(CrashSetting::parse(Some("garbage")), CrashSetting::Ask);
    assert_eq!(CrashSetting::parse(Some("always")), CrashSetting::Always);
    assert_eq!(
        CrashSetting::parse(Some(CrashSetting::Never.as_str())),
        CrashSetting::Never
    );
    assert_eq!(Endpoint::parse(None), Endpoint::Inkstead);
    assert_eq!(
        Endpoint::parse(Some("email")).email().as_deref(),
        if BUILT_IN_EMAIL.trim().is_empty() {
            None
        } else {
            Some(BUILT_IN_EMAIL.trim())
        }
    );
    assert_eq!(
        Endpoint::parse(Some("mailto:")),
        Endpoint::Email(String::new())
    );
    let custom = Endpoint::parse(Some("https://k@crash.example.org/3"));
    assert_eq!(Endpoint::parse(Some(&custom.to_value())), custom);
    let mail = Endpoint::Email("me@example.org".into());
    assert_eq!(Endpoint::parse(Some(&mail.to_value())), mail);
    assert_eq!(mail.email().as_deref(), Some("me@example.org"));
    assert_eq!(SETTING_KEY, "privacy.crashReports");
    assert_eq!(ENDPOINT_KEY, "privacy.crashReports.endpoint");
}

#[test]
fn dsns_parse_into_the_envelope_address() {
    let d = Dsn::parse("https://abc123@crash.inkstead.app/7").unwrap();
    assert_eq!(
        d.envelope_url(),
        "https://crash.inkstead.app/api/7/envelope/"
    );
    assert!(d.auth_header().contains("sentry_key=abc123"));
    let d = Dsn::parse("http://k:secret@localhost:8000/sub/12").unwrap();
    assert_eq!(
        d.envelope_url(),
        "http://localhost:8000/sub/api/12/envelope/"
    );
    assert!(Dsn::parse("https://crash.inkstead.app/7").is_err());
    assert!(Dsn::parse("ftp://k@x/1").is_err());
}

#[test]
fn the_queue_keeps_five_and_the_prompt_shows_once() {
    let (_dir, store) = store();
    assert_eq!(
        store.launch_action(CrashSetting::Ask),
        LaunchAction::Nothing
    );
    for i in 0..7 {
        store
            .record(
                "kotlin-exception",
                "java.lang.IllegalStateException",
                "boom",
                &[],
                &context(),
                i,
                true,
                false,
            )
            .unwrap();
    }
    let reports = store.reports();
    assert_eq!(reports.len(), MAX_REPORTS);
    assert_eq!(
        reports.last().unwrap().created_ms,
        2,
        "the oldest went first"
    );
    assert_eq!(store.launch_action(CrashSetting::Ask), LaunchAction::Ask);
    assert_eq!(
        store.launch_action(CrashSetting::Never),
        LaunchAction::Nothing
    );
    assert_eq!(
        store.launch_action(CrashSetting::Always),
        LaunchAction::Send
    );
    store.mark_offered().unwrap();
    assert_eq!(
        store.launch_action(CrashSetting::Ask),
        LaunchAction::Nothing
    );
    assert_eq!(
        store.launch_action(CrashSetting::Always),
        LaunchAction::Send
    );
    store.delete(&reports[0].id).unwrap();
    assert_eq!(store.reports().len(), 4);
    assert!(store.view("../../etc/passwd").is_err());
    store.delete_all().unwrap();
    assert!(store.reports().is_empty());
}

#[test]
fn big_reports_stay_under_five_megabytes() {
    let (_dir, store) = store();
    let frames: Vec<String> = (0..MAX_FRAMES_TEST)
        .map(|i| format!("{i}: {}", "f".repeat(280)))
        .collect();
    for i in 0..5 {
        store
            .record(
                "signal",
                "SIGSEGV",
                "x",
                &frames,
                &context(),
                i,
                false,
                false,
            )
            .unwrap();
    }
    let total: u64 = std::fs::read_dir(store.dir())
        .unwrap()
        .map(|e| e.unwrap().metadata().unwrap().len())
        .sum();
    assert!(total < MAX_BYTES, "{total}");
}

const MAX_FRAMES_TEST: usize = 500;

/// Checks an envelope the way the mock server reads it: the header with
/// the event id, an item header whose length is the event's, and an event
/// whose `debug_meta` images and frames have the fields a server needs to
/// symbolicate. Returns the event. (A shape check only: this proves
/// nothing about a real GlitchTip turning frames back.)
fn check_envelope(body: &str) -> Result<serde_json::Value, String> {
    use serde_json::Value;
    let mut parts = body.splitn(3, '\n');
    let header: Value = serde_json::from_str(parts.next().ok_or("no header")?)
        .map_err(|e| format!("header: {e}"))?;
    let item: Value = serde_json::from_str(parts.next().ok_or("no item header")?)
        .map_err(|e| format!("item header: {e}"))?;
    let rest = parts.next().ok_or("no event")?;
    let length = item["length"].as_u64().ok_or("item without length")? as usize;
    if item["type"] != "event" || rest.len() < length {
        return Err(format!("bad item header {item}"));
    }
    let event: Value = serde_json::from_str(&rest[..length]).map_err(|e| format!("event: {e}"))?;
    if !rest[length..].trim().is_empty() {
        return Err("bytes after the event".into());
    }
    let id = event["event_id"].as_str().ok_or("no event_id")?;
    if header["event_id"] != id || id.len() != 32 || !id.bytes().all(|b| b.is_ascii_hexdigit()) {
        return Err(format!("event ids {header} / {id}"));
    }
    let is_hex = |v: &Value| {
        v.as_str()
            .and_then(|s| s.strip_prefix("0x"))
            .is_some_and(|h| !h.is_empty() && h.bytes().all(|b| b.is_ascii_hexdigit()))
    };
    let is_uuid = |v: &Value| {
        v.as_str().is_some_and(|s| {
            s.len() == 36
                && s.split('-').map(str::len).eq([8, 4, 4, 4, 12])
                && s.bytes().all(|b| b == b'-' || b.is_ascii_hexdigit())
        })
    };
    let empty = Vec::new();
    let images = event["debug_meta"]["images"].as_array().unwrap_or(&empty);
    for image in images {
        let ok = match image["type"].as_str() {
            Some("macho") | Some("elf") => {
                is_uuid(&image["debug_id"])
                    && is_hex(&image["image_addr"])
                    && image["image_size"].is_u64()
                    && image["code_file"]
                        .as_str()
                        .is_some_and(|f| !f.contains('/'))
                    && (image["type"] == "macho" || image["code_id"].is_string())
            }
            Some("proguard") => is_uuid(&image["uuid"]),
            Some("sourcemap") => is_uuid(&image["debug_id"]) && image["code_file"].is_string(),
            _ => false,
        };
        if !ok {
            return Err(format!("bad image {image}"));
        }
    }
    for exception in event["exception"]["values"]
        .as_array()
        .ok_or("no exception")?
    {
        let frames = exception["stacktrace"]["frames"]
            .as_array()
            .unwrap_or(&empty);
        for f in frames {
            if let Some(mode) = f.get("addr_mode") {
                let i: usize = mode
                    .as_str()
                    .and_then(|m| m.strip_prefix("rel:"))
                    .and_then(|i| i.parse().ok())
                    .ok_or(format!("bad addr_mode {f}"))?;
                if i >= images.len() {
                    return Err(format!("addr_mode past the images {f}"));
                }
            }
            if f.get("instruction_addr").is_some_and(|a| !is_hex(a)) {
                return Err(format!("bad instruction_addr {f}"));
            }
            if f.get("function").is_none()
                && f.get("instruction_addr").is_none()
                && f.get("filename").is_none()
            {
                return Err(format!("an empty frame {f}"));
            }
        }
    }
    Ok(event)
}

/// A local crash server that counts envelopes and turns away bad ones.
fn server() -> (String, Arc<AtomicUsize>, Arc<Mutex<Vec<String>>>) {
    use axum::Router;
    use axum::body::Bytes;
    use axum::http::HeaderMap;
    use axum::routing::post;

    let hits = Arc::new(AtomicUsize::new(0));
    let bodies = Arc::new(Mutex::new(Vec::new()));
    let (h, b) = (hits.clone(), bodies.clone());
    let app = Router::new().route(
        "/api/4/envelope/",
        post(move |headers: HeaderMap, body: Bytes| {
            let (h, b) = (h.clone(), b.clone());
            async move {
                h.fetch_add(1, Ordering::SeqCst);
                let auth = headers
                    .get("x-sentry-auth")
                    .and_then(|v| v.to_str().ok())
                    .unwrap_or("")
                    .to_owned();
                let text = String::from_utf8_lossy(&body).into_owned();
                b.lock().unwrap().push(format!("{auth}\n{text}"));
                // Like a server, it turns away an envelope it can't read.
                match check_envelope(&text) {
                    Ok(_) => (axum::http::StatusCode::OK, "{}".to_owned()),
                    Err(e) => (axum::http::StatusCode::BAD_REQUEST, e),
                }
            }
        }),
    );
    let listener = std::net::TcpListener::bind("127.0.0.1:0").unwrap();
    listener.set_nonblocking(true).unwrap();
    let port = listener.local_addr().unwrap().port();
    std::thread::spawn(move || {
        tokio::runtime::Builder::new_current_thread()
            .enable_all()
            .build()
            .unwrap()
            .block_on(async move {
                let listener = tokio::net::TcpListener::from_std(listener).unwrap();
                axum::serve(listener, app).await.unwrap();
            });
    });
    (format!("http://key1@127.0.0.1:{port}/4"), hits, bodies)
}

#[test]
fn default_settings_never_send_without_a_tap() {
    let m = marked_library();
    let (_dir, store) = store();
    let (dsn, hits, bodies) = server();
    let endpoint = Endpoint::Custom(dsn);
    store
        .record(
            "arkts-error",
            "TypeError",
            &format!("at {}", m.note_path),
            &[],
            &context(),
            5,
            true,
            true,
        )
        .unwrap();
    // A launch with the default setting only asks; nothing goes out.
    let setting = CrashSetting::parse(None);
    assert_eq!(store.launch_action(setting), LaunchAction::Ask);
    store.mark_offered().unwrap();
    assert_eq!(store.launch_action(setting), LaunchAction::Nothing);
    std::thread::sleep(std::time::Duration::from_millis(100));
    assert_eq!(hits.load(Ordering::SeqCst), 0);
    // The tap on Send.
    let id = store.reports()[0].id.clone();
    store.send(&id, &endpoint).unwrap();
    assert_eq!(hits.load(Ordering::SeqCst), 1);
    assert!(store.reports().is_empty(), "a sent report is gone");
    let body = bodies.lock().unwrap()[0].clone();
    assert!(body.contains("sentry_key=key1"), "{body}");
    assert!(body.contains("\"type\":\"event\""), "{body}");
    assert_clean(&body, &m);
}

#[test]
fn a_failed_send_keeps_the_report_and_email_has_it() {
    let (_dir, store) = store();
    let id = store
        .record("signal", "SIGABRT", "", &[], &context(), 9, true, false)
        .unwrap();
    // Nowhere to send to in a development build.
    if BUILT_IN_DSN.is_empty() {
        assert!(store.send(&id, &Endpoint::Inkstead).is_err());
    }
    assert!(
        store
            .send(&id, &Endpoint::Custom("http://k@127.0.0.1:9/1".into()))
            .is_err()
    );
    assert_eq!(store.reports().len(), 1);
    if BUILT_IN_EMAIL.trim().is_empty() {
        assert!(store.email(&id, &Endpoint::Email(String::new())).is_err());
        assert!(store.email(&id, &Endpoint::Inkstead).is_err());
    } else {
        let built_in = store.email(&id, &Endpoint::Email(String::new())).unwrap();
        assert_eq!(built_in.to, BUILT_IN_EMAIL.trim());
    }
    let mail = store
        .email(&id, &Endpoint::Email("me@example.org".into()))
        .unwrap();
    assert_eq!(mail.to, "me@example.org");
    assert!(mail.body.contains("SIGABRT"));
    assert!(
        mail.mailto_url()
            .starts_with("mailto:me@example.org?subject=Inkstead%20crash")
    );
}

#[test]
fn unconfigured_email_never_targets_a_third_party() {
    let (_dir, store) = store();
    let id = store
        .record("signal", "SIGABRT", "", &[], &context(), 10, true, false)
        .unwrap();

    // Without INKSTEAD_CRASH_EMAIL, no hardcoded recipient exists.
    if option_env!("INKSTEAD_CRASH_EMAIL").is_none() {
        assert!(BUILT_IN_EMAIL.is_empty());
        assert!(Endpoint::parse(Some("email")).email().is_none());
        assert!(Endpoint::parse(Some("mailto:")).email().is_none());
        assert!(Endpoint::parse(Some("mailto:   ")).email().is_none());
        assert!(Endpoint::Email("   ".into()).email().is_none());
        for endpoint in [
            Endpoint::Inkstead,
            Endpoint::Email(String::new()),
            Endpoint::Email("   ".into()),
            Endpoint::Custom("https://k@crash.example.org/3".into()),
        ] {
            assert!(
                matches!(
                    store.email(&id, &endpoint),
                    Err(crate::Error::InvalidArgument(_))
                ),
                "expected error for {endpoint:?}"
            );
        }
        assert_eq!(store.reports().len(), 1);
    }

    // Explicit recipient works even without INKSTEAD_CRASH_EMAIL.
    let explicit = store
        .email(&id, &Endpoint::Email("  me@example.org  ".into()))
        .unwrap();
    assert_eq!(explicit.to, "me@example.org");
    assert!(
        explicit
            .mailto_url()
            .starts_with("mailto:me@example.org?subject=Inkstead%20crash")
    );

    // Resolution rules for both unset and build-configured INKSTEAD_CRASH_EMAIL.
    assert_eq!(
        email_for_built_in(&Endpoint::Email(String::new()), ""),
        None
    );
    assert_eq!(
        email_for_built_in(&Endpoint::Email("  ".into()), "  "),
        None
    );
    assert_eq!(email_for_built_in(&Endpoint::Inkstead, ""), None);
    assert_eq!(
        email_for_built_in(&Endpoint::Email(String::new()), "reports@example.test").as_deref(),
        Some("reports@example.test")
    );
    assert_eq!(
        email_for_built_in(&Endpoint::Inkstead, "  reports@example.test  ").as_deref(),
        Some("reports@example.test")
    );
    assert_eq!(
        email_for_built_in(
            &Endpoint::Email("me@example.org".into()),
            "reports@example.test"
        )
        .as_deref(),
        Some("me@example.org")
    );
}

#[test]
fn a_widget_crash_says_which_process_it_came_from() {
    let (_dir, store) = store();
    let widget = store
        .record(
            "widgets:signal",
            "SIGTRAP",
            "",
            &[],
            &context(),
            9,
            true,
            false,
        )
        .unwrap();
    let event = send::event(&store.report(&widget).unwrap());
    assert_eq!(event["tags"]["process"], "widgets");
    assert_eq!(event["platform"], "cocoa");
    assert_eq!(
        event["exception"]["values"][0]["mechanism"]["type"],
        "widgets:signal"
    );
    let app = store
        .record(
            "app-freeze",
            "APP_FREEZE",
            "",
            &[],
            &context(),
            10,
            true,
            false,
        )
        .unwrap();
    let event = send::event(&store.report(&app).unwrap());
    assert_eq!(event["tags"]["process"], "app");
    assert_eq!(event["level"], "error");
    // Android 10's watchdog: a freeze in Kotlin code.
    let anr = store
        .record("anr", "ANR", "", &[], &context(), 11, true, false)
        .unwrap();
    let event = send::event(&store.report(&anr).unwrap());
    assert_eq!(event["platform"], "java");
    assert_eq!(event["level"], "error");
}

#[test]
fn image_lines_become_debug_meta_and_frames_get_addresses() {
    let (_dir, store) = store();
    let (dsn, hits, bodies) = server();
    let endpoint = Endpoint::Custom(dsn);
    let uuid = "6A0C2B8E-1F3D-3C55-9A7B-0123456789AB";
    let build_id = "b5381a457906d279073822a5ceb24c4bfef94ddb";
    // An iPad signal: absolute addresses and the app's image.
    let ipad = store
        .record(
            "signal",
            "SIGSEGV",
            "",
            &[
                "0   Inkstead   0x0000000104a8c4d8 $s8Inkstead4mainyyF + 120".to_owned(),
                format!("image type=macho debug_id={uuid} addr=0x104a28000 size=0x2c4000 arch=arm64 file=Inkstead"),
            ],
            &context(),
            1,
            true,
            false,
        )
        .unwrap();
    let event = send::event(&store.report(&ipad).unwrap());
    let image = &event["debug_meta"]["images"][0];
    assert_eq!(image["type"], "macho");
    assert_eq!(image["debug_id"], "6a0c2b8e-1f3d-3c55-9a7b-0123456789ab");
    assert_eq!(image["image_addr"], "0x104a28000");
    let frame = &event["exception"]["values"][0]["stacktrace"]["frames"][0];
    assert_eq!(frame["instruction_addr"], "0x104a8c4d8");
    assert_eq!(frame["package"], "Inkstead");

    // Android 10: frames relative to a library, which an image places.
    let android = store
        .record(
            "signal",
            "SIGABRT",
            "",
            &[
                "#00 pc 0x1a2b libinkstead_ffi.so (inkstead_open+16)".to_owned(),
                "#01 pc 0x99 libunknown.so".to_owned(),
                format!("image type=elf code_id={build_id} addr=0x7a1c000000 size=0x1d000 file=libinkstead_ffi.so"),
            ],
            &context(),
            2,
            true,
            false,
        )
        .unwrap();
    let event = send::event(&store.report(&android).unwrap());
    let image = &event["debug_meta"]["images"][0];
    assert_eq!(image["debug_id"], "451a38b5-0679-79d2-0738-22a5ceb24c4b");
    assert_eq!(image["code_id"], build_id);
    let frames = event["exception"]["values"][0]["stacktrace"]["frames"]
        .as_array()
        .unwrap();
    // Oldest first: the library nobody named stays as text.
    assert_eq!(frames[0]["function"], "#01 pc 0x99 libunknown.so");
    assert_eq!(frames[1]["instruction_addr"], "0x7a1c001a2b");
    assert_eq!(frames[1]["function"], "inkstead_open");

    // HarmonyOS: a build id without a load address: relative to the image.
    let ohos = store
        .record(
            "app-crash",
            "SIGSEGV",
            "",
            &[
                "#0 pc 00000000000a1b2 libinkstead_ohos.so".to_owned(),
                format!("image type=elf code_id={build_id} file=libinkstead_ohos.so"),
                "image type=sourcemap release=1.0.0+12 file=entry".to_owned(),
            ],
            &context(),
            3,
            true,
            false,
        )
        .unwrap();
    let event = send::event(&store.report(&ohos).unwrap());
    let frame = &event["exception"]["values"][0]["stacktrace"]["frames"][0];
    assert_eq!(frame["instruction_addr"], "0xa1b2");
    assert_eq!(frame["addr_mode"], "rel:0");
    assert_eq!(event["debug_meta"]["images"][1]["type"], "sourcemap");
    assert_eq!(
        event["debug_meta"]["images"][1]["debug_id"],
        images::sourcemap_debug_id("1.0.0+12")
    );

    // A Kotlin exception through R8: class, method and line, and the mapping.
    let kotlin = store
        .record(
            "kotlin-exception",
            "java.lang.IllegalStateException",
            "",
            &[
                "a.b.c(SourceFile:12)".to_owned(),
                "at org.inkstead.app.MainActivity.onCreate(MainActivity.kt:40)".to_owned(),
                format!("image type=proguard uuid={uuid}"),
            ],
            &context(),
            4,
            true,
            false,
        )
        .unwrap();
    let event = send::event(&store.report(&kotlin).unwrap());
    assert_eq!(
        event["debug_meta"]["images"][0],
        serde_json::json!({ "type": "proguard", "uuid": "6a0c2b8e-1f3d-3c55-9a7b-0123456789ab" })
    );
    let frames = event["exception"]["values"][0]["stacktrace"]["frames"]
        .as_array()
        .unwrap();
    assert_eq!(frames[1]["module"], "a.b");
    assert_eq!(frames[1]["function"], "c");
    assert_eq!(frames[1]["lineno"], 12);
    assert_eq!(frames[0]["module"], "org.inkstead.app.MainActivity");

    // An ArkTS error: file, line and column.
    let arkts = store
        .record(
            "arkts-error",
            "TypeError",
            "",
            &["at build (entry/src/main/ets/pages/Index.ets:12:5)".to_owned()],
            &context(),
            5,
            false,
            false,
        )
        .unwrap();
    let frame = send::event(&store.report(&arkts).unwrap())["exception"]["values"][0]["stacktrace"]
        ["frames"][0]
        .clone();
    assert_eq!(frame["function"], "build");
    assert_eq!(frame["lineno"], 12);
    assert_eq!(frame["colno"], 5);

    // The mock server reads every one of them.
    assert_eq!(store.send_all(&endpoint).unwrap(), 5);
    assert_eq!(hits.load(Ordering::SeqCst), 5);
    for body in bodies.lock().unwrap().iter() {
        let envelope = body.split_once('\n').unwrap().1;
        check_envelope(envelope).unwrap();
    }
}

#[test]
fn lines_that_only_look_like_images_carry_nothing_in() {
    let (_dir, store) = store();
    let id = store
        .record(
            "signal",
            "SIGSEGV",
            "",
            &[
                "image type=elf code_id=abcd file=/data/user/0/Kimberly/Diary.md".to_owned(),
                "image type=macho debug_id=6a0c2b8e1f3d3c559a7b0123456789ab file=Zebrafinch Diary"
                    .to_owned(),
                "image type=proguard uuid=MARKERCONTENT".to_owned(),
                "image type=sourcemap release=Quokka's notes file=entry".to_owned(),
                "#00 pc 0x10 libinkstead_ffi.so".to_owned(),
            ],
            &context(),
            1,
            true,
            false,
        )
        .unwrap();
    let r = store.report(&id).unwrap();
    assert!(r.images.is_empty(), "{:?}", r.images);
    assert_eq!(r.frames, vec!["#00 pc 0x10 libinkstead_ffi.so"]);
    let view = store.view(&id).unwrap();
    for w in ["Kimberly", "Zebrafinch", "MARKERCONTENT", "Quokka"] {
        assert!(!view.contains(w), "{w} in {view}");
    }
}

#[test]
fn image_lines_round_trip_and_ids_match_the_symbol_scripts() {
    let image = DebugImage {
        kind: "elf".into(),
        debug_id: "451a38b5-0679-79d2-0738-22a5ceb24c4b".into(),
        code_id: "b5381a457906d279073822a5ceb24c4bfef94ddb".into(),
        code_file: "libinkstead_ffi.so".into(),
        image_addr: 0x7a_1c00_0000,
        image_size: 0x1d000,
        arch: "arm64".into(),
    };
    assert_eq!(DebugImage::parse(&image.to_line()), Some(image.clone()));
    let proguard =
        DebugImage::parse("image type=proguard uuid=6a0c2b8e1f3d3c559a7b0123456789ab").unwrap();
    assert_eq!(DebugImage::parse(&proguard.to_line()), Some(proguard));
    // The same values tools/symbols/debug_id.py prints (its --self-test).
    assert_eq!(
        images::debug_id_from_build_id(&[
            0xb5, 0x38, 0x1a, 0x45, 0x79, 0x06, 0xd2, 0x79, 0x07, 0x38, 0x22, 0xa5, 0xce, 0xb2,
            0x4c, 0x4b, 0xfe
        ]),
        Some("451a38b5-0679-79d2-0738-22a5ceb24c4b".into())
    );
    assert_eq!(
        images::debug_id_from_build_id(&[1, 2, 3, 4]),
        Some("04030201-0000-0000-0000-000000000000".into())
    );
    assert_eq!(
        images::sourcemap_debug_id("1.0.0+12"),
        SOURCEMAP_ID_1_0_0_12
    );
}

/// `python3 tools/symbols/debug_id.py sourcemap 1.0.0+12`.
const SOURCEMAP_ID_1_0_0_12: &str = "fc1a7642-d1f2-8e94-8ee2-378c41720f57";

#[test]
fn mach_o_and_elf_notes_give_their_ids() {
    // A Mach-O header with __PAGEZERO, __TEXT and LC_UUID.
    let mut m = Vec::new();
    for v in [0xfeed_facfu32, 0x0100_000c, 0, 2, 3, 0, 0, 0] {
        m.extend(v.to_le_bytes());
    }
    let segment = |name: &[u8], size: u64| {
        let mut c = Vec::new();
        c.extend(0x19u32.to_le_bytes());
        c.extend(72u32.to_le_bytes());
        let mut n = [0u8; 16];
        n[..name.len()].copy_from_slice(name);
        c.extend(n);
        c.extend(0u64.to_le_bytes());
        c.extend(size.to_le_bytes());
        c.extend([0u8; 32]);
        c
    };
    m.extend(segment(b"__PAGEZERO", 0x1_0000_0000));
    m.extend(segment(b"__TEXT", 0x4000));
    m.extend(0x1bu32.to_le_bytes());
    m.extend(24u32.to_le_bytes());
    m.extend((0u8..16).collect::<Vec<_>>());
    let sizeofcmds = (m.len() - 32) as u32;
    m[20..24].copy_from_slice(&sizeofcmds.to_le_bytes());
    assert_eq!(
        images::macho_uuid_and_size(&m),
        Some(("00010203-0405-0607-0809-0a0b0c0d0e0f".into(), 0x4000))
    );

    // An ELF note section: an ABI tag, then the GNU build id.
    let note = |kind: u32, name: &[u8], desc: &[u8]| {
        let mut n = Vec::new();
        n.extend((name.len() as u32).to_ne_bytes());
        n.extend((desc.len() as u32).to_ne_bytes());
        n.extend(kind.to_ne_bytes());
        n.extend(name);
        n.resize(n.len().next_multiple_of(4), 0);
        n.extend(desc);
        n.resize(n.len().next_multiple_of(4), 0);
        n
    };
    let mut notes = note(1, b"Android\0", &[29, 0, 0, 0]);
    notes.extend(note(3, b"GNU\0", &[0xb5, 0x38, 0x1a, 0x45, 0x01]));
    assert_eq!(
        images::elf_build_id(&notes),
        Some(vec![0xb5, 0x38, 0x1a, 0x45, 0x01])
    );
    assert_eq!(images::elf_build_id(&notes[..20]), None);
}

#[cfg(target_vendor = "apple")]
#[test]
fn this_process_lists_its_own_binary() {
    let loaded = images::loaded();
    let main = loaded.first().expect("the test binary");
    assert_eq!(main.kind, "macho");
    assert!(main.image_addr > 0 && main.image_size > 0);
    assert!(!main.code_file.contains('/'));
    // No system library: only what the app ships.
    assert!(loaded.iter().all(|i| !i.code_file.starts_with("libSystem")));
}
