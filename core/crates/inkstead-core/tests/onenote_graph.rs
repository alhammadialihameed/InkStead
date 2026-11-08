// SPDX-License-Identifier: GPL-3.0-or-later

//! OneNote through a Microsoft account (ORG-19 step 3), against an in-test
//! fake of Microsoft's sign-in and Graph's OneNote API: PKCE, paging,
//! throttling, page HTML with pictures and To Do tags, and InkML.

use std::collections::HashMap;
use std::fs;
use std::sync::{Arc, Mutex};

use axum::Router;
use axum::body::Bytes;
use axum::extract::{Path, Query, State};
use axum::http::{HeaderMap, StatusCode};
use axum::response::{IntoResponse, Response};
use axum::routing::{get, post};
use inkstead_core::Library;
use inkstead_core::exchange::{onenote_sign_in_finish, onenote_sign_in_start};
use inkstead_core::import::ImportOptions;
use serde_json::{Value, json};

#[derive(Default)]
struct Fake {
    base: Mutex<String>,
    /// Content requests per page, to throttle the first one.
    hits: Mutex<HashMap<String, u32>>,
    /// The PKCE verifier sent with the code.
    verifier: Mutex<String>,
    /// Requests that came without the token.
    unauthorized: Mutex<u32>,
    /// Page content takes this long, ms.
    slow: Mutex<u64>,
}

type S = State<Arc<Fake>>;

fn authorized(fake: &Fake, headers: &HeaderMap) -> bool {
    let ok = headers
        .get("authorization")
        .and_then(|v| v.to_str().ok())
        .is_some_and(|v| v == "Bearer access-1");
    if !ok {
        *fake.unauthorized.lock().unwrap() += 1;
    }
    ok
}

async fn token(State(fake): S, body: Bytes) -> Response {
    let form: HashMap<String, String> = url_pairs(&String::from_utf8_lossy(&body));
    assert_eq!(form.get("client_id").map(String::as_str), Some("client-1"));
    assert!(form["scope"].contains("Notes.Read"));
    if form["grant_type"] == "authorization_code" {
        assert_eq!(form["code"], "the-code");
        *fake.verifier.lock().unwrap() = form["code_verifier"].clone();
    }
    Json(json!({
        "access_token": "access-1",
        "refresh_token": "refresh-1",
        "expires_in": 3600,
    }))
    .into_response()
}

struct Json(Value);

impl IntoResponse for Json {
    fn into_response(self) -> Response {
        (
            StatusCode::OK,
            [("content-type", "application/json")],
            self.0.to_string(),
        )
            .into_response()
    }
}

fn url_pairs(text: &str) -> HashMap<String, String> {
    url::form_urlencoded_parse(text)
}

mod url {
    use std::collections::HashMap;

    /// `a=1&b=x%20y` as a map (the test has no url crate).
    pub fn form_urlencoded_parse(text: &str) -> HashMap<String, String> {
        text.split('&')
            .filter_map(|p| p.split_once('='))
            .map(|(k, v)| (decode(k), decode(v)))
            .collect()
    }

    fn decode(s: &str) -> String {
        let b = s.as_bytes();
        let mut out = Vec::new();
        let mut i = 0;
        while i < b.len() {
            match b[i] {
                b'+' => out.push(b' '),
                b'%' if i + 2 < b.len() => {
                    let h = u8::from_str_radix(&s[i + 1..i + 3], 16).unwrap_or(b'?');
                    out.push(h);
                    i += 2;
                }
                c => out.push(c),
            }
            i += 1;
        }
        String::from_utf8_lossy(&out).into_owned()
    }
}

async fn notebooks(State(fake): S, headers: HeaderMap) -> Response {
    if !authorized(&fake, &headers) {
        return StatusCode::UNAUTHORIZED.into_response();
    }
    Json(json!({"value": [
        {"id": "nb-1", "displayName": "School"},
        {"id": "nb-2", "displayName": "Private"},
    ]}))
    .into_response()
}

async fn section_groups(State(fake): S, headers: HeaderMap) -> Response {
    if !authorized(&fake, &headers) {
        return StatusCode::UNAUTHORIZED.into_response();
    }
    Json(json!({"value": [
        {"id": "g-1", "displayName": "Year 2", "parentNotebook": {"id": "nb-1"}, "parentSectionGroup": null},
    ]}))
    .into_response()
}

async fn sections(State(fake): S, headers: HeaderMap) -> Response {
    if !authorized(&fake, &headers) {
        return StatusCode::UNAUTHORIZED.into_response();
    }
    Json(json!({"value": [
        {"id": "s-1", "displayName": "Biology", "parentNotebook": {"id": "nb-1"}, "parentSectionGroup": null},
        {"id": "s-2", "displayName": "Chemistry", "parentNotebook": {"id": "nb-1"}, "parentSectionGroup": {"id": "g-1"}},
        {"id": "s-3", "displayName": "Diary", "parentNotebook": {"id": "nb-2"}, "parentSectionGroup": null},
    ]}))
    .into_response()
}

async fn pages(
    State(fake): S,
    headers: HeaderMap,
    Path(section): Path<String>,
    Query(q): Query<HashMap<String, String>>,
) -> Response {
    if !authorized(&fake, &headers) {
        return StatusCode::UNAUTHORIZED.into_response();
    }
    let base = fake.base.lock().unwrap().clone();
    match (section.as_str(), q.get("skip").map(String::as_str)) {
        // Two pages of results: the second through nextLink.
        ("s-1", None) => Json(json!({
            "value": [{"id": "p-2", "title": "Photosynthesis", "order": 1,
                       "createdDateTime": "2024-03-01T08:00:00Z",
                       "lastModifiedDateTime": "2024-03-02T09:30:00Z"}],
            "@odata.nextLink": format!("{base}/v1.0/me/onenote/sections/s-1/pages?skip=1"),
        }))
        .into_response(),
        ("s-1", Some(_)) => Json(json!({"value": [
            {"id": "p-1", "title": "Cell", "order": 0,
             "createdDateTime": "2024-02-01T08:00:00Z",
             "lastModifiedDateTime": "2024-02-02T09:30:00Z"},
            {"id": "p-3", "title": "Sketch", "order": 2},
        ]}))
        .into_response(),
        ("s-2", _) => {
            Json(json!({"value": [{"id": "p-4", "title": "Atoms", "order": 0}]})).into_response()
        }
        _ => Json(json!({"value": []})).into_response(),
    }
}

const INKML: &str = r##"<inkml:ink xmlns:inkml="http://www.w3.org/2003/InkML">
<inkml:definitions>
 <inkml:context xml:id="ctx0"><inkml:inkSource xml:id="s"><inkml:traceFormat>
  <inkml:channel name="X" type="integer" units="himetric"/>
  <inkml:channel name="Y" type="integer" units="himetric"/>
  <inkml:channel name="F" type="integer" max="32767" units="dev"/>
 </inkml:traceFormat></inkml:inkSource></inkml:context>
 <inkml:brush xml:id="br0"><inkml:brushProperty name="width" value="100" units="himetric"/>
  <inkml:brushProperty name="color" value="#0000FF"/></inkml:brush>
</inkml:definitions>
<inkml:traceGroup>
 <inkml:trace contextRef="#ctx0" brushRef="#br0">5000 9000 16000, 6000 9500 20000, 7000 9000 24000</inkml:trace>
</inkml:traceGroup>
</inkml:ink>"##;

async fn content(State(fake): S, headers: HeaderMap, Path(page): Path<String>) -> Response {
    if !authorized(&fake, &headers) {
        return StatusCode::UNAUTHORIZED.into_response();
    }
    let base = fake.base.lock().unwrap().clone();
    let slow = *fake.slow.lock().unwrap();
    if slow > 0 {
        tokio::time::sleep(std::time::Duration::from_millis(slow)).await;
    }
    let n = {
        let mut hits = fake.hits.lock().unwrap();
        let n = hits.entry(page.clone()).or_default();
        *n += 1;
        *n
    };
    // The first request for the first page is throttled.
    if page == "p-1" && n == 1 {
        return (StatusCode::TOO_MANY_REQUESTS, [("retry-after", "0")], "{}").into_response();
    }
    let html = |body: &str, title: &str| {
        format!(
            "<html><head><title>{title}</title></head><body data-absolute-enabled=\"true\">\
             <div style=\"position:absolute;left:48px;top:115px\">{body}</div></body></html>"
        )
    };
    match page.as_str() {
        "p-1" => {
            let body = html(
                &format!(
                    "<h1>Cell</h1><p data-tag=\"to-do\">Draw it</p>\
                     <p>See <img src=\"{base}/v1.0/me/onenote/resources/r-1/$value\" data-src-type=\"image/png\" />\
                     and <img src=\"https://evil.example/steal.png\" /></p>\
                     <object data-attachment=\"talk.m4a\" type=\"audio/mp4\" data=\"{base}/v1.0/me/onenote/resources/r-2/$value\"/>"
                ),
                "Cell",
            );
            let multipart = format!(
                "--part\r\nContent-Type: text/html\r\n\r\n{body}\r\n\
                 --part\r\nContent-Type: application/inkml+xml\r\n\r\n{INKML}\r\n--part--\r\n"
            );
            (
                StatusCode::OK,
                [("content-type", "multipart/related; boundary=part")],
                multipart,
            )
                .into_response()
        }
        "p-3" => {
            // Nothing but handwriting.
            let multipart = format!(
                "--part\r\nContent-Type: text/html\r\n\r\n{}\r\n\
                 --part\r\nContent-Type: application/inkml+xml\r\n\r\n{INKML}\r\n--part--\r\n",
                html("", "Sketch")
            );
            (
                StatusCode::OK,
                [("content-type", "multipart/related; boundary=part")],
                multipart,
            )
                .into_response()
        }
        other => (
            StatusCode::OK,
            [("content-type", "text/html")],
            html(
                &format!("<p>Text of {other}</p><table><tr><td>a</td><td>b</td></tr></table>"),
                other,
            ),
        )
            .into_response(),
    }
}

async fn resource(
    State(fake): S,
    headers: HeaderMap,
    Path((id, _)): Path<(String, String)>,
) -> Response {
    if !authorized(&fake, &headers) {
        return StatusCode::UNAUTHORIZED.into_response();
    }
    match id.as_str() {
        "r-1" => (
            StatusCode::OK,
            [("content-type", "image/png")],
            b"\x89PNG\r\n\x1a\nfake".to_vec(),
        )
            .into_response(),
        _ => (
            StatusCode::OK,
            [("content-type", "audio/mp4")],
            b"audio".to_vec(),
        )
            .into_response(),
    }
}

fn start_fake() -> (Arc<Fake>, String) {
    let fake = Arc::new(Fake::default());
    let app = Router::new()
        .route("/oauth2/token", post(token))
        .route("/v1.0/me/onenote/notebooks", get(notebooks))
        .route("/v1.0/me/onenote/sectionGroups", get(section_groups))
        .route("/v1.0/me/onenote/sections", get(sections))
        .route("/v1.0/me/onenote/sections/{id}/pages", get(pages))
        .route("/v1.0/me/onenote/pages/{id}/content", get(content))
        .route("/v1.0/me/onenote/resources/{id}/{rest}", get(resource))
        .with_state(Arc::clone(&fake));
    let listener = std::net::TcpListener::bind("127.0.0.1:0").unwrap();
    listener.set_nonblocking(true).unwrap();
    let port = listener.local_addr().unwrap().port();
    let base = format!("http://127.0.0.1:{port}");
    *fake.base.lock().unwrap() = base.clone();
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
    (fake, base)
}

/// The endpoints are one setting for the whole process: one test at a time.
static SERIAL: Mutex<()> = Mutex::new(());

#[test]
fn signs_in_lists_and_imports_notebooks() {
    let _serial = SERIAL.lock().unwrap_or_else(|e| e.into_inner());
    let (fake, base) = start_fake();
    inkstead_core::set_onenote_endpoints_for_test(&base);
    let req = onenote_sign_in_start("client-1", "org.inkstead.app:/onenote").unwrap();
    assert!(req.url.starts_with(&format!("{base}/oauth2/authorize?")));
    let account = onenote_sign_in_finish(&format!(
        "org.inkstead.app:/onenote?code=the-code&state={}",
        req.state
    ))
    .unwrap();
    assert!(!fake.verifier.lock().unwrap().is_empty());

    let books = account.notebooks().unwrap();
    assert_eq!(books.len(), 2);
    assert_eq!(books[0].name, "School");
    let names: Vec<(&str, Vec<String>)> = books[0]
        .sections
        .iter()
        .map(|s| (s.name.as_str(), s.groups.clone()))
        .collect();
    assert_eq!(
        names,
        vec![
            ("Biology", vec![]),
            ("Chemistry", vec!["Year 2".to_owned()])
        ]
    );

    let tmp = tempfile::tempdir().unwrap();
    let lib = Library::open(tmp.path().join("lib")).unwrap();
    let options = ImportOptions {
        recordings: false,
        ..ImportOptions::default()
    };
    let report = account
        .import(&lib, &["nb-1".to_owned()], "", &options)
        .unwrap();
    assert_eq!(report.folder, "School");
    let progress = account.progress();
    assert_eq!((progress.pages_done, progress.pages), (4, 4));
    assert_eq!((progress.sections_done, progress.sections), (2, 2));

    let root = lib.root().to_owned();
    let cell = fs::read_to_string(root.join("School/Biology/Cell.md")).unwrap();
    assert!(
        cell.starts_with("---\ncreated: \"2024-02-01T08:00:00Z\""),
        "{cell}"
    );
    assert!(cell.contains("[[Cell.ink]]"), "{cell}");
    assert!(cell.contains("# Cell"), "{cell}");
    assert!(cell.contains("- [ ] Draw it"), "{cell}");
    assert!(cell.contains("![[attachments/Cell/image.png]]"), "{cell}");
    assert!(
        !cell.contains("talk.m4a"),
        "recordings were left out: {cell}"
    );
    assert!(
        fs::read(root.join("School/Biology/attachments/Cell/image.png"))
            .unwrap()
            .starts_with(b"\x89PNG")
    );
    // The handwriting is a notebook next to the note; a page with only
    // handwriting is only a notebook.
    assert!(root.join("School/Biology/Cell.ink").is_dir());
    assert!(root.join("School/Biology/Sketch.ink").is_dir());
    assert!(!root.join("School/Biology/Sketch.md").exists());
    // Pages in OneNote's order, the second list page through nextLink.
    assert!(root.join("School/Biology/Photosynthesis.md").is_file());
    let atoms = fs::read_to_string(root.join("School/Year 2/Chemistry/Atoms.md")).unwrap();
    assert!(atoms.contains("Text of p-4"), "{atoms}");
    // The token never went to another host, and every Graph request had it.
    assert_eq!(*fake.unauthorized.lock().unwrap(), 0);
    assert!(
        report
            .issues
            .iter()
            .any(|i| format!("{:?}", i.kind) == "MissingAttachment"),
        "the outside picture was not fetched: {:?}",
        report.issues
    );

    // Without folders and without ink.
    let flat = account
        .import(
            &lib,
            &["s-1".to_owned()],
            "",
            &ImportOptions {
                keep_folders: false,
                keep_ink: false,
                recordings: true,
            },
        )
        .unwrap();
    assert_eq!(flat.folder, "School (2)");
    let cell = fs::read_to_string(root.join("School (2)/Cell.md")).unwrap();
    assert!(cell.contains("Handwriting.svg"), "{cell}");
    assert!(cell.contains("talk.m4a"), "{cell}");
    assert!(!root.join("School (2)/Cell.ink").exists());
    assert!(root.join("School (2)/Sketch.md").is_file());

    account.sign_out();
    assert!(account.notebooks().is_err());
}

#[test]
fn a_cancelled_import_leaves_nothing() {
    let _serial = SERIAL.lock().unwrap_or_else(|e| e.into_inner());
    let (fake, base) = start_fake();
    *fake.slow.lock().unwrap() = 300;
    inkstead_core::set_onenote_endpoints_for_test(&base);
    let req = onenote_sign_in_start("client-1", "org.inkstead.app:/onenote").unwrap();
    let account = onenote_sign_in_finish(&format!(
        "org.inkstead.app:/onenote?code=the-code&state={}",
        req.state
    ))
    .unwrap();
    let tmp = tempfile::tempdir().unwrap();
    let lib = Library::open(tmp.path().join("lib")).unwrap();
    // A cancel before the start is forgotten when an import starts.
    account.cancel();
    let result = std::thread::scope(|s| {
        let h = s.spawn(|| {
            account.import(
                &lib,
                &["nb-2".to_owned(), "nb-1".to_owned()],
                "",
                &ImportOptions::default(),
            )
        });
        while account.progress().pages == 0 && !h.is_finished() {
            std::thread::yield_now();
        }
        account.cancel();
        h.join().unwrap()
    });
    let e = result.unwrap_err();
    assert!(e.to_string().contains("stopped"), "{e}");
    assert!(!lib.root().join("School").exists());
    assert!(!lib.root().join("OneNote").exists());
}
