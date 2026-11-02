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
    assert_clean(&store.email(&id, &Endpoint::Inkstead).unwrap().body, &m);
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
        Some(BUILT_IN_EMAIL)
    );
    let custom = Endpoint::parse(Some("https://k@crash.example.org/3"));
    assert_eq!(Endpoint::parse(Some(&custom.to_value())), custom);
    let mail = Endpoint::Email("me@example.org".into());
    assert_eq!(Endpoint::parse(Some(&mail.to_value())), mail);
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

/// A local crash server that counts envelopes.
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
                b.lock()
                    .unwrap()
                    .push(format!("{auth}\n{}", String::from_utf8_lossy(&body)));
                "{}"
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
    let mail = store.email(&id, &Endpoint::Email(String::new())).unwrap();
    assert_eq!(mail.to, BUILT_IN_EMAIL);
    assert!(mail.body.contains("SIGABRT"));
    assert!(
        mail.mailto_url()
            .starts_with(&format!("mailto:{BUILT_IN_EMAIL}?subject=Inkstead%20crash"))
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
}
