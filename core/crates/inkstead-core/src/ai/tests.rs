// SPDX-License-Identifier: GPL-3.0-or-later

use std::collections::{HashSet, VecDeque};
use std::io::{BufRead, BufReader, Read, Write};
use std::net::{TcpListener, TcpStream};
use std::sync::{Arc, Mutex};

use serde_json::{Value, json};

use super::adapter::{ADAPTERS_KEY, anthropic, parse_adapter};
use super::ask::Conversation;
use super::chunk::{chunks, estimate_tokens, passages};
use super::config::{AiSettings, ConsentMode, EngineConfig, EngineKind, Feature, SummaryFormat};
use super::exclude::ExcludeRules;
use super::index::Scope;
use super::model::{AiError, Cancel, ChatReply, ChatRequest, Finish, LanguageModel, ModelInfo};
use super::plan::{Decision, Notice, PartStyle, SummaryTarget, clean_refs, parts_of};
use super::sources::{Anchor, ItemRef, SourceKind, gather, markdown_segments, standard_sources};
use super::summary::{insert_offset, summary_markdown};
use super::{Assistant, config};
use crate::library::Library;
use crate::tree::ItemKind;

const KEY: &str = "sk-test-SECRET-4f8a1c9e2b7d";

// A small HTTP/1.1 server that answers each request with what `reply`
// returns, one request per connection.

#[derive(Clone, Debug)]
struct Seen {
    path: String,
    headers: Vec<(String, String)>,
    body: String,
}

impl Seen {
    fn header(&self, name: &str) -> Option<&str> {
        self.headers
            .iter()
            .find(|(k, _)| k.eq_ignore_ascii_case(name))
            .map(|(_, v)| v.as_str())
    }

    fn json(&self) -> Value {
        serde_json::from_str(&self.body).unwrap()
    }
}

enum Reply {
    /// `data:` events, then the stream closes.
    Events(Vec<String>),
    /// Status and a JSON body.
    Json(u16, String),
    /// A chunked stream that breaks off after these events.
    Broken(Vec<String>),
}

type Responder = Arc<dyn Fn(&Seen) -> Reply + Send + Sync>;

struct Fake {
    seen: Arc<Mutex<Vec<Seen>>>,
    base: String,
}

impl Fake {
    fn start(reply: Responder) -> Fake {
        let listener = TcpListener::bind("127.0.0.1:0").unwrap();
        let port = listener.local_addr().unwrap().port();
        let seen: Arc<Mutex<Vec<Seen>>> = Arc::default();
        let log = Arc::clone(&seen);
        std::thread::spawn(move || {
            for stream in listener.incoming() {
                let Ok(stream) = stream else { continue };
                let log = Arc::clone(&log);
                let reply = Arc::clone(&reply);
                std::thread::spawn(move || serve(stream, &log, &reply));
            }
        });
        Fake {
            seen,
            base: format!("http://127.0.0.1:{port}/v1"),
        }
    }

    fn requests(&self) -> Vec<Seen> {
        self.seen.lock().unwrap().clone()
    }
}

fn serve(stream: TcpStream, log: &Mutex<Vec<Seen>>, reply: &Responder) {
    let mut reader = BufReader::new(stream.try_clone().unwrap());
    let mut first = String::new();
    if reader.read_line(&mut first).is_err() || first.is_empty() {
        return;
    }
    let path = first.split_whitespace().nth(1).unwrap_or("").to_owned();
    let mut headers = Vec::new();
    loop {
        let mut line = String::new();
        reader.read_line(&mut line).unwrap();
        let line = line.trim_end();
        if line.is_empty() {
            break;
        }
        if let Some((k, v)) = line.split_once(':') {
            headers.push((k.trim().to_owned(), v.trim().to_owned()));
        }
    }
    let len: usize = headers
        .iter()
        .find(|(k, _)| k.eq_ignore_ascii_case("content-length"))
        .and_then(|(_, v)| v.parse().ok())
        .unwrap_or(0);
    let mut body = vec![0; len];
    reader.read_exact(&mut body).unwrap();
    let seen = Seen {
        path,
        headers,
        body: String::from_utf8_lossy(&body).into_owned(),
    };
    log.lock().unwrap().push(seen.clone());
    let mut out = stream;
    match reply(&seen) {
        Reply::Events(events) => {
            let mut text = String::from(
                "HTTP/1.1 200 OK\r\ncontent-type: text/event-stream\r\nconnection: close\r\n\r\n",
            );
            for e in events {
                text.push_str(&format!("data: {e}\n\n"));
            }
            let _ = out.write_all(text.as_bytes());
        }
        Reply::Json(status, body) => {
            let text = format!(
                "HTTP/1.1 {status} X\r\ncontent-type: application/json\r\ncontent-length: {}\r\nconnection: close\r\n\r\n{body}",
                body.len()
            );
            let _ = out.write_all(text.as_bytes());
        }
        Reply::Broken(events) => {
            let _ = out.write_all(
                b"HTTP/1.1 200 OK\r\ncontent-type: text/event-stream\r\ntransfer-encoding: chunked\r\n\r\n",
            );
            for e in events {
                let data = format!("data: {e}\n\n");
                let _ = out.write_all(format!("{:x}\r\n{data}\r\n", data.len()).as_bytes());
            }
            let _ = out.write_all(b"40\r\ndata: {\"choices\"");
            let _ = out.flush();
        }
    }
    let _ = out.shutdown(std::net::Shutdown::Both);
}

/// OpenAI-style events for `pieces`, with usage at the end.
fn openai_events(pieces: &[&str]) -> Vec<String> {
    let mut out: Vec<String> = pieces
        .iter()
        .map(|p| json!({"choices": [{"delta": {"content": p}}]}).to_string())
        .collect();
    out.push(
        json!({"choices": [], "usage": {"prompt_tokens": 321, "completion_tokens": 12}})
            .to_string(),
    );
    out.push("[DONE]".into());
    out
}

// A model on this device, for the local paths.

struct FakeModel {
    replies: Mutex<VecDeque<String>>,
    seen: Mutex<Vec<ChatRequest>>,
    context: u32,
}

impl FakeModel {
    fn new(replies: &[&str], context: u32) -> Arc<FakeModel> {
        Arc::new(FakeModel {
            replies: Mutex::new(replies.iter().map(|s| (*s).to_owned()).collect()),
            seen: Mutex::default(),
            context,
        })
    }
}

impl LanguageModel for FakeModel {
    fn info(&self) -> ModelInfo {
        ModelInfo {
            engine: "local".into(),
            name: "Test model".into(),
            base_url: String::new(),
            model: "test-3b-q4".into(),
            external: false,
            context_tokens: self.context,
        }
    }

    fn chat(
        &self,
        request: &ChatRequest,
        on_text: &mut dyn FnMut(&str),
        _cancel: &Cancel,
    ) -> Result<ChatReply, AiError> {
        self.seen.lock().unwrap().push(request.clone());
        let text = self
            .replies
            .lock()
            .unwrap()
            .pop_front()
            .unwrap_or_else(|| "- A point [1]".into());
        let chars: Vec<char> = text.chars().collect();
        for piece in chars.chunks(3) {
            on_text(&piece.iter().collect::<String>());
        }
        Ok(ChatReply {
            text,
            tokens_in: None,
            tokens_out: None,
            finish: Finish::Done,
            status: None,
        })
    }

    fn embed(&self, texts: &[String], _cancel: &Cancel) -> Result<Vec<Vec<f32>>, AiError> {
        // Letter counts: enough to tell the test notes apart.
        Ok(texts
            .iter()
            .map(|t| {
                let mut v = vec![0f32; 26];
                for c in crate::text::fold(t).chars() {
                    if c.is_ascii_lowercase() {
                        v[(c as u8 - b'a') as usize] += 1.0;
                    }
                }
                v
            })
            .collect())
    }
}

fn library() -> (tempfile::TempDir, Arc<Library>) {
    let dir = tempfile::tempdir().unwrap();
    let lib = Arc::new(Library::open(dir.path()).unwrap());
    (dir, lib)
}

fn write_note(lib: &Library, title: &str, text: &str) -> String {
    let item = lib.create_note("", title).unwrap();
    let note = lib.open_note(&item.path).unwrap();
    note.set_text(text);
    note.save().unwrap();
    item.path
}

fn biology() -> String {
    let mut text = String::from("# Biology\n\n## Cells\n\n");
    for i in 0..12 {
        text.push_str(&format!(
            "The cell nucleus holds the genetic material and controls growth, step {i}. "
        ));
    }
    text.push_str("\n\n## Energy\n\nMitochondria make energy for the cell through respiration.\n");
    text
}

fn external(lib: &Arc<Library>, base: &str, adapter: &str) -> Assistant {
    let ai = Assistant::new(Arc::clone(lib));
    ai.set_engine_config(
        None,
        Some(&EngineConfig {
            engine: EngineKind::OpenaiCompatible,
            name: "My connection".into(),
            base_url: base.into(),
            model: "test-model".into(),
            adapter: adapter.into(),
            pictures: false,
        }),
    )
    .unwrap();
    ai
}

fn files_containing(root: &std::path::Path, needle: &str) -> Vec<String> {
    let mut out = Vec::new();
    let mut stack = vec![root.to_path_buf()];
    while let Some(dir) = stack.pop() {
        for e in std::fs::read_dir(&dir).unwrap().flatten() {
            let p = e.path();
            if p.is_dir() {
                stack.push(p);
            } else if std::fs::read(&p)
                .map(|b| String::from_utf8_lossy(&b).contains(needle))
                .unwrap_or(false)
            {
                out.push(p.display().to_string());
            }
        }
    }
    out
}

#[test]
fn estimates_passages_and_chunks() {
    assert_eq!(estimate_tokens("abcd"), 1);
    assert_eq!(estimate_tokens("abcde"), 2);
    assert!(estimate_tokens("الخلية الحية") > estimate_tokens("cell living"));
    assert_eq!(estimate_tokens("细胞核"), 3);

    let segs = markdown_segments(&biology());
    let list = passages("Biology.md", &segs, 60);
    assert!(list.len() > 3);
    assert!(list.iter().all(|p| p.tokens <= 70));
    // Passages under one heading keep it.
    assert!(
        list.iter()
            .any(|p| matches!(&p.anchor, Anchor::Line { heading: Some(h), .. } if h == "Energy"))
    );
    let ids: HashSet<&str> = list.iter().map(|p| p.id.as_str()).collect();
    assert_eq!(ids.len(), list.len());

    let ranges = chunks(&list, 120, 70);
    assert!(ranges.len() >= 2);
    assert_eq!(ranges[0].start, 0);
    assert_eq!(ranges.last().unwrap().end, list.len());
    // Overlap: each chunk starts before the previous one ends.
    for w in ranges.windows(2) {
        assert!(w[1].start < w[0].end && w[1].start > w[0].start);
    }
}

#[test]
fn markdown_segments_leave_out_front_matter_and_comments() {
    let text = "---\ntags: [biology]\n---\n# Title\n<!-- inkstead:ai engine=local model=x date=2026-10-25 -->\nFirst line\nsecond line\n\n```\n# not a heading\n```\n";
    let segs = markdown_segments(text);
    assert_eq!(segs.len(), 3);
    assert_eq!(segs[0].text, "# Title");
    assert_eq!(segs[1].text, "First line\nsecond line");
    assert_eq!(
        segs[1].anchor,
        Anchor::Line {
            line: 5,
            heading: Some("Title".into())
        }
    );
    assert!(segs[2].text.contains("# not a heading"));
    assert!(!segs.iter().any(|s| s.text.contains("tags")));
}

#[test]
fn source_numbers_are_checked() {
    let valid: HashSet<u32> = [1, 2, 3].into_iter().collect();
    let (text, dropped) = clean_refs(
        "Cells have a nucleus [1, 9]. Energy [7]. Both [2][3].",
        &valid,
    );
    assert_eq!(text, "Cells have a nucleus [1]. Energy. Both [2][3].");
    assert_eq!(dropped, 2);
    let (ar, _) = clean_refs("الخلية [٢]", &valid);
    assert_eq!(ar, "الخلية [2]");
    // Brackets that are not numbers stay.
    let (plain, d) = clean_refs("a [note] and [x1]", &valid);
    assert_eq!((plain.as_str(), d), ("a [note] and [x1]", 0));

    let parts = parts_of(
        "## Cells\n- Nucleus **holds** DNA [1][2]\n- [ ] Ask Sara by Friday [3]\nPlain text.",
    );
    assert_eq!(parts.len(), 4);
    assert_eq!(parts[0].style, PartStyle::Heading);
    assert_eq!(parts[1].text, "Nucleus holds DNA");
    assert_eq!(parts[1].refs, vec![1, 2]);
    assert_eq!(parts[2].style, PartStyle::Task);
    assert_eq!(parts[3].style, PartStyle::Paragraph);
}

#[test]
fn settings_engines_and_adapters() {
    let (_dir, lib) = library();
    let ai = Assistant::new(Arc::clone(&lib));
    assert_eq!(ai.settings(), AiSettings::default());
    assert_eq!(ai.settings().consent, ConsentMode::Request);
    assert_eq!(ai.settings().ask_chunks, 8);
    assert!((ai.settings().temperature - 0.3).abs() < 1e-6);
    assert_eq!(ai.engine_config(None).engine, EngineKind::Off);

    let cfg = EngineConfig {
        engine: EngineKind::OpenaiCompatible,
        name: " My connection ".into(),
        base_url: "https://api.example.com/v1/".into(),
        model: "m".into(),
        adapter: String::new(),
        pictures: false,
    };
    ai.set_engine_config(None, Some(&cfg)).unwrap();
    let stored = ai.engine_config(Some(Feature::Ask));
    assert_eq!(stored.base_url, "https://api.example.com/v1");
    assert_eq!(stored.name, "My connection");
    // As it syncs: no key, the spec's field names.
    let raw = lib.setting(config::ENGINE_KEY).unwrap().unwrap();
    assert_eq!(
        serde_json::from_str::<Value>(&raw).unwrap(),
        json!({"engine": "openai-compatible", "name": "My connection", "baseUrl": "https://api.example.com/v1", "model": "m"})
    );
    assert_eq!(stored.key_id(), ai.engine_config(None).key_id());
    assert!(stored.key_id().starts_with("ai-key-"));

    // A feature with its own engine, and back.
    let local = EngineConfig {
        engine: EngineKind::Local,
        ..EngineConfig::default()
    };
    ai.set_engine_config(Some(Feature::Summarize), Some(&local))
        .unwrap();
    assert!(ai.has_own_engine(Feature::Summarize));
    assert_eq!(
        ai.engine_config(Some(Feature::Summarize)).engine,
        EngineKind::Local
    );
    ai.set_engine_config(Some(Feature::Summarize), None)
        .unwrap();
    assert_eq!(
        ai.engine_config(Some(Feature::Summarize)).engine,
        EngineKind::OpenaiCompatible
    );
    // Plain http only on the local network.
    let mut bad = cfg.clone();
    bad.base_url = "http://api.example.com/v1".into();
    assert!(ai.set_engine_config(None, Some(&bad)).is_err());
    bad.base_url = "http://192.168.1.20:8080/v1".into();
    bad.engine = EngineKind::OwnServer;
    ai.set_engine_config(None, Some(&bad)).unwrap();

    // Settings are cleaned.
    let s = AiSettings {
        ask_chunks: 5,
        context_tokens: 100,
        summary_language: "fr".into(),
        consent: ConsentMode::Session,
        ..AiSettings::default()
    };
    ai.set_settings(&s).unwrap();
    let back = ai.settings();
    assert_eq!(
        (
            back.ask_chunks,
            back.context_tokens,
            back.summary_language.as_str(),
            back.consent
        ),
        (8, 2048, "source", ConsentMode::Session)
    );

    // Custom adapters sync through the settings and are mirrored.
    let mut spec = anthropic();
    spec.name = "my-provider".into();
    let json = serde_json::to_string(&spec).unwrap();
    ai.set_custom_adapter(&json).unwrap();
    assert!(ai.adapters().iter().any(|a| a.name == "my-provider"));
    assert!(
        lib.setting(ADAPTERS_KEY)
            .unwrap()
            .unwrap()
            .contains("my-provider")
    );
    let file = lib.root().join(".inkstead/ai/adapters/my-provider.json");
    assert!(file.is_file());
    ai.remove_custom_adapter("my-provider").unwrap();
    assert!(!ai.adapters().iter().any(|a| a.name == "my-provider"));
    assert!(!file.exists());
    let mut leaky = anthropic();
    leaky.name = "leaky".into();
    leaky.chat.headers.insert(
        "x-api-key".into(),
        "sk-ant-abcdefghijklmnopqrstuvwxyz".into(),
    );
    assert!(parse_adapter(&serde_json::to_string(&leaky).unwrap()).is_err());

    // Model classes by memory.
    const GB: u64 = 1 << 30;
    assert_eq!(config::default_class(3 * GB), None);
    assert_eq!(
        config::default_class(4 * GB),
        Some(config::ModelClass::Small)
    );
    assert_eq!(
        config::default_class(6 * GB - GB / 2),
        Some(config::ModelClass::Standard)
    );
    assert_eq!(config::classes_for(16 * GB).len(), 3);
    assert_eq!(config::default_engine(8 * GB, false), EngineKind::Off);
    assert_eq!(config::default_engine(8 * GB, true), EngineKind::Local);
}

#[test]
fn local_engine_is_not_available_without_a_runtime() {
    let (_dir, lib) = library();
    let ai = Assistant::new(Arc::clone(&lib));
    ai.set_engine_config(
        None,
        Some(&EngineConfig {
            engine: EngineKind::Local,
            ..EngineConfig::default()
        }),
    )
    .unwrap();
    let path = write_note(&lib, "Biology", &biology());
    let target = SummaryTarget::Item { path, pages: None };
    match ai.prepare_summary(&target, None, None) {
        Err(AiError::NotAvailable(m)) => assert!(m.contains("own server or API key")),
        other => panic!("{other:?}"),
    }
    ai.set_local_model(Some(FakeModel::new(&["- Cells [1]"], 8192)));
    assert!(ai.local_available());
    let plan = ai.prepare_summary(&target, None, None).unwrap();
    assert!(!plan.needs_consent);
}

#[test]
fn external_summary_streams_asks_consent_and_logs() {
    let fake = Fake::start(Arc::new(|_seen: &Seen| {
        Reply::Events(openai_events(&[
            "- The nucleus ",
            "holds DNA [2][42]\n",
            "- Energy [3]",
        ]))
    }));
    let (dir, lib) = library();
    let ai = external(&lib, &fake.base, "");
    let path = write_note(&lib, "Biology", &biology());
    let target = SummaryTarget::Item {
        path: path.clone(),
        pages: None,
    };

    // No key on this device yet.
    assert!(matches!(
        ai.prepare_summary(&target, None, None),
        Err(AiError::NotAvailable(_))
    ));

    let plan = ai
        .prepare_summary(&target, Some(SummaryFormat::KeyPoints), Some(KEY.into()))
        .unwrap();
    assert!(plan.needs_consent);
    assert!(plan.engine.external);
    assert_eq!(plan.engine.name, "My connection");
    assert!(plan.tokens_to_send() > 100);
    assert!(plan.preview().contains("[1] (Biology"));
    assert_eq!(plan.source_paths(), vec![path.clone()]);

    // "Cancel" sends nothing.
    let r = ai.run(
        &plan,
        Decision::Cancel,
        &mut |_| {},
        &mut |_, _| {},
        &Cancel::new(),
    );
    assert!(matches!(r, Err(AiError::NoConsent)));
    assert!(fake.requests().is_empty());

    let mut streamed = String::new();
    let out = ai
        .run(
            &plan,
            Decision::Send,
            &mut |s| streamed.push_str(s),
            &mut |_, _| {},
            &Cancel::new(),
        )
        .unwrap();
    assert_eq!(streamed, "- The nucleus holds DNA [2][42]\n- Energy [3]");
    assert_eq!(out.finish, Finish::Done);
    assert_eq!(out.dropped_refs, 1);
    assert_eq!(out.parts.len(), 2);
    assert_eq!(out.parts[0].refs, vec![2]);
    assert_eq!(out.sources.len(), 2);
    assert_eq!((out.tokens_in, out.tokens_out), (321, 12));

    let reqs = fake.requests();
    assert_eq!(reqs.len(), 1);
    assert_eq!(reqs[0].path, "/v1/chat/completions");
    assert_eq!(
        reqs[0].header("authorization"),
        Some(format!("Bearer {KEY}").as_str())
    );
    let body = reqs[0].json();
    assert_eq!(body["model"], "test-model");
    assert_eq!(body["stream"], true);
    assert_eq!(body["messages"][0]["role"], "system");
    assert!(
        body["messages"][1]["content"]
            .as_str()
            .unwrap()
            .contains("nucleus")
    );
    assert!((body["temperature"].as_f64().unwrap() - 0.3).abs() < 1e-9);

    // The log has the request, without the text.
    let log = ai.log_entries();
    assert_eq!(log.len(), 1);
    assert_eq!(log[0].feature, "summarize");
    assert_eq!(log[0].conn, "My connection");
    assert_eq!(log[0].url, fake.base);
    assert_eq!(log[0].sources, vec![path.clone()]);
    assert_eq!((log[0].tokens_in, log[0].tokens_out), (Some(321), Some(12)));
    assert_eq!(log[0].status, json!(200));
    assert!(log[0].content.is_none());
    let line = std::fs::read_to_string(ai.log_path()).unwrap();
    assert!(line.starts_with("{\"t\":\""));
    assert!(line.contains("\"fn\":\"summarize\""));
    assert!(ai.log_path().ends_with(format!(
        ".inkstead/ai/log-{}.jsonl",
        lib.device_id().as_str()
    )));

    // Consent per request: the next plan asks again.
    let again = ai.prepare_summary(&target, None, Some(KEY.into())).unwrap();
    assert!(again.needs_consent);

    // "Insert" writes a callout with links and provenance.
    let md = summary_markdown(&out, "Summary", "2026-10-25", true);
    assert!(md.starts_with("<!-- inkstead:ai engine=openai-compatible model=test-model date=2026-10-25 -->\n> [!summary] Summary\n"));
    assert!(md.contains("> - The nucleus holds DNA [[Biology#Cells|2]]"));
    ai.insert_summary(&path, &md).unwrap();
    let text = std::fs::read_to_string(lib.root().join(&path)).unwrap();
    assert!(text.starts_with("# Biology\n\n<!-- inkstead:ai "));
    assert!(text.contains("## Cells"));
    let new = ai.summary_note(&path, "Summary of Biology", &md).unwrap();
    assert!(
        std::fs::read_to_string(lib.root().join(&new))
            .unwrap()
            .contains("[[Biology]]")
    );

    // The key is nowhere in the library.
    assert!(files_containing(dir.path(), KEY).is_empty());
    ai.clear_log().unwrap();
    assert!(ai.log_entries().is_empty());
}

#[test]
fn consent_per_session_ends_in_the_background() {
    let fake = Fake::start(Arc::new(|_: &Seen| {
        Reply::Events(openai_events(&["- Cells [1]"]))
    }));
    let (_dir, lib) = library();
    let ai = external(&lib, &fake.base, "");
    ai.set_settings(&AiSettings {
        consent: ConsentMode::Session,
        ..AiSettings::default()
    })
    .unwrap();
    let path = write_note(&lib, "Biology", &biology());
    let target = SummaryTarget::Item { path, pages: None };
    let plan = ai.prepare_summary(&target, None, Some(KEY.into())).unwrap();
    assert!(plan.needs_consent);
    ai.run(
        &plan,
        Decision::Send,
        &mut |_| {},
        &mut |_, _| {},
        &Cancel::new(),
    )
    .unwrap();
    let next = ai.prepare_summary(&target, None, Some(KEY.into())).unwrap();
    assert!(!next.needs_consent);
    ai.app_backgrounded();
    let after = ai.prepare_summary(&target, None, Some(KEY.into())).unwrap();
    assert!(after.needs_consent);
}

/// SYN-23 with AUD-17: an encrypted note is read decrypted while the notes
/// are unlocked, yet it never reaches an external engine, never sits in the
/// AI index outside the encryption, and what AI makes from it is encrypted.
#[test]
fn encrypted_notes_stay_encrypted_and_on_the_device() {
    let fake = Fake::start(Arc::new(|_: &Seen| {
        Reply::Events(openai_events(&["Zebrafish regrow fins [1]"]))
    }));
    let (dir, lib) = library();
    let ai = external(&lib, &fake.base, "");
    let secret = write_note(
        &lib,
        "Secret",
        "# Secret\n\nThe quokka knows where zebrafish hide their fins.\n",
    );
    write_note(
        &lib,
        "Fish",
        "# Fish\n\nZebrafish regrow their fins after an injury.\n",
    );
    lib.set_up_encryption("correct horse battery", false)
        .unwrap();
    let secret = lib.encrypt_item(&secret).unwrap().path;
    assert!(secret.ends_with(".md.age"), "{secret}");

    // Never to an external engine, however it's asked for.
    let target = SummaryTarget::Item {
        path: secret.clone(),
        pages: None,
    };
    assert!(matches!(
        ai.prepare_summary(&target, None, Some(KEY.into())),
        Err(AiError::Blocked(_))
    ));
    let plan = ai
        .prepare_ask(
            &Conversation::default(),
            "Where do zebrafish hide their fins?",
            &Scope::Library,
            Some(KEY.into()),
        )
        .unwrap();
    assert!(
        plan.items.iter().all(|i| i.path == "Fish.md"),
        "{:?}",
        plan.items
    );
    if !plan.items.is_empty() {
        ai.run(
            &plan,
            Decision::Send,
            &mut |_| {},
            &mut |_, _| {},
            &Cancel::new(),
        )
        .unwrap();
    }
    for r in fake.requests() {
        assert!(!r.body.contains("quokka"), "the encrypted note was sent");
    }

    // Not in the AI index, and not usable from it on the device either.
    ai.update_index(&Cancel::new()).unwrap();
    let local = Assistant::new(Arc::clone(&lib));
    local
        .set_engine_config(
            None,
            Some(&EngineConfig {
                engine: EngineKind::Local,
                ..EngineConfig::default()
            }),
        )
        .unwrap();
    local.set_local_model(Some(FakeModel::new(&[], 8192)));
    let plan = local
        .prepare_ask(&Conversation::default(), "quokka", &Scope::Library, None)
        .unwrap();
    assert!(plan.items.is_empty(), "{:?}", plan.items);

    // A quiz made from it on the device is encrypted from the start.
    let draft = local
        .save_quiz_draft(&secret, "## Who knows?\n> Answer: the quokka\n")
        .unwrap();
    assert_eq!(draft, "Quizzes/Secret (draft).md.age");
    let summary = local
        .summary_note(&secret, "Summary of Secret", "- The quokka knows.")
        .unwrap();
    assert!(summary.ends_with(".md.age"), "{summary}");

    // Nowhere on disk in the clear: not in the library, its index or its logs.
    assert!(
        files_containing(dir.path(), "quokka").is_empty(),
        "{:?}",
        files_containing(dir.path(), "quokka")
    );
}

#[test]
fn private_notes_never_reach_an_external_engine() {
    let fake = Fake::start(Arc::new(|_: &Seen| {
        Reply::Events(openai_events(&["Zebrafish regrow fins [1]"]))
    }));
    let (_dir, lib) = library();
    let ai = external(&lib, &fake.base, "");
    write_note(
        &lib,
        "Diary",
        "---\ntags: [private]\n---\n# Diary\n\nZebrafish quokka secret about zebrafish fins.\n",
    );
    let tagged = write_note(
        &lib,
        "Health",
        "# Health\n\n#private/health zebrafish appointment\n",
    );
    write_note(
        &lib,
        "Fish",
        "# Fish\n\nZebrafish regrow their fins after an injury.\n",
    );
    let target = SummaryTarget::Item {
        path: tagged,
        pages: None,
    };
    assert!(matches!(
        ai.prepare_summary(&target, None, Some(KEY.into())),
        Err(AiError::Blocked(_))
    ));

    let plan = ai
        .prepare_ask(
            &Conversation::default(),
            "What do zebrafish regrow?",
            &Scope::Library,
            Some(KEY.into()),
        )
        .unwrap();
    assert!(!plan.items.is_empty());
    assert!(plan.items.iter().all(|i| i.path == "Fish.md"));
    assert!(plan.notices.contains(&Notice::Excluded(2)));
    assert!(plan.notices.contains(&Notice::KeywordsOnly));
    let out = ai
        .run(
            &plan,
            Decision::Send,
            &mut |_| {},
            &mut |_, _| {},
            &Cancel::new(),
        )
        .unwrap();
    assert_eq!(out.sources[0].path, "Fish.md");
    for r in fake.requests() {
        assert!(!r.body.contains("quokka"));
        assert!(!r.body.contains("appointment"));
    }

    // A folder rule works the same way; locally private notes stay usable.
    ai.set_exclude_rules(&ExcludeRules {
        tags: vec!["private".into()],
        folders: vec!["Fish.md".into()],
    })
    .unwrap();
    let none = ai
        .prepare_ask(
            &Conversation::default(),
            "zebrafish",
            &Scope::Library,
            Some(KEY.into()),
        )
        .unwrap();
    assert!(none.items.is_empty());
    assert!(!none.needs_consent);
    let local = Assistant::new(Arc::clone(&lib));
    local
        .set_engine_config(
            None,
            Some(&EngineConfig {
                engine: EngineKind::Local,
                ..EngineConfig::default()
            }),
        )
        .unwrap();
    local.set_local_model(Some(FakeModel::new(&[], 8192)));
    let plan = local
        .prepare_ask(&Conversation::default(), "quokka", &Scope::Library, None)
        .unwrap();
    assert!(plan.items.iter().any(|i| i.path == "Diary.md"));
}

#[test]
fn anthropic_adapter_and_errors() {
    let fake = Fake::start(Arc::new(|seen: &Seen| {
        if seen.body.contains("fail") {
            return Reply::Json(401, json!({"type": "error", "error": {"type": "authentication_error", "message": "invalid x-api-key"}}).to_string());
        }
        Reply::Events(vec![
            json!({"type": "message_start", "message": {"usage": {"input_tokens": 50, "output_tokens": 1}}}).to_string(),
            json!({"type": "content_block_delta", "delta": {"type": "text_delta", "text": "Mitochondria "}}).to_string(),
            json!({"type": "content_block_delta", "delta": {"type": "text_delta", "text": "make energy [1]"}}).to_string(),
            json!({"type": "message_delta", "usage": {"output_tokens": 7}}).to_string(),
            json!({"type": "message_stop"}).to_string(),
        ])
    }));
    let (_dir, lib) = library();
    let ai = external(&lib, &fake.base, "anthropic");
    let path = write_note(
        &lib,
        "Energy",
        "# Energy\n\nMitochondria make energy for the cell.\n",
    );
    let plan = ai
        .prepare_ask(
            &Conversation::default(),
            "What makes energy?",
            &Scope::Item(path.clone()),
            Some(KEY.into()),
        )
        .unwrap();
    assert_eq!(plan.engine.engine, "anthropic");
    let out = ai
        .run(
            &plan,
            Decision::Send,
            &mut |_| {},
            &mut |_, _| {},
            &Cancel::new(),
        )
        .unwrap();
    assert_eq!(out.text, "Mitochondria make energy [1]");
    assert_eq!((out.tokens_in, out.tokens_out), (50, 7));
    let req = &fake.requests()[0];
    assert_eq!(req.path, "/v1/messages");
    assert_eq!(req.header("x-api-key"), Some(KEY));
    assert_eq!(req.header("anthropic-version"), Some("2023-06-01"));
    assert!(req.header("authorization").is_none());
    let body = req.json();
    assert!(
        body["system"]
            .as_str()
            .unwrap()
            .contains("answer questions")
    );
    assert_eq!(body["messages"][0]["role"], "user");
    assert_eq!(body["max_tokens"], 800);

    // An error answer: the status and the error field.
    let plan = ai
        .prepare_ask(
            &Conversation::default(),
            "fail please",
            &Scope::Item(path),
            Some(KEY.into()),
        )
        .unwrap();
    match ai.run(
        &plan,
        Decision::Send,
        &mut |_| {},
        &mut |_, _| {},
        &Cancel::new(),
    ) {
        Err(AiError::Http { status, message }) => {
            assert_eq!(status, 401);
            assert_eq!(message, "invalid x-api-key");
        }
        other => panic!("{other:?}"),
    }
    assert_eq!(ai.log_entries()[0].status, json!(401));
}

#[test]
fn a_dropped_connection_is_logged_incomplete() {
    let fake = Fake::start(Arc::new(|_: &Seen| {
        Reply::Broken(vec![
            json!({"choices": [{"delta": {"content": "Partial answer"}}]}).to_string(),
        ])
    }));
    let (_dir, lib) = library();
    let ai = external(&lib, &fake.base, "");
    let path = write_note(&lib, "Energy", "# Energy\n\nMitochondria make energy.\n");
    let plan = ai
        .prepare_ask(
            &Conversation::default(),
            "energy?",
            &Scope::Item(path),
            Some(KEY.into()),
        )
        .unwrap();
    let out = ai
        .run(
            &plan,
            Decision::Send,
            &mut |_| {},
            &mut |_, _| {},
            &Cancel::new(),
        )
        .unwrap();
    assert_eq!(out.finish, Finish::Interrupted);
    assert_eq!(out.text, "Partial answer");
    assert_eq!(ai.log_entries()[0].status, json!("incomplete"));
    assert_eq!(fake.requests().len(), 1);
}

#[test]
fn test_connection_and_the_managed_setting() {
    let fake = Fake::start(Arc::new(|_: &Seen| {
        Reply::Json(200, json!({"choices": [{"message": {"content": " OK "}}], "usage": {"prompt_tokens": 9, "completion_tokens": 1}}).to_string())
    }));
    let (_dir, lib) = library();
    let ai = external(&lib, &fake.base, "");
    let cfg = ai.engine_config(None);
    assert_eq!(ai.test_connection(&cfg, Some(KEY.into())).unwrap(), "OK");
    assert_eq!(
        fake.requests()[0].json()["messages"][0]["content"],
        "Reply with OK"
    );
    assert_eq!(ai.log_entries()[0].feature, "test");

    ai.set_external_allowed(false);
    assert!(matches!(
        ai.test_connection(&cfg, Some(KEY.into())),
        Err(AiError::Blocked(_))
    ));
    assert_eq!(fake.requests().len(), 1);
}

#[test]
fn a_refused_token_field_or_temperature_is_sent_again_without_it() {
    // As newer OpenAI models answer: max_tokens and a set temperature are
    // refused with a 400.
    let fake = Fake::start(Arc::new(|seen: &Seen| {
        let body = seen.json();
        if body.get("max_tokens").is_some() {
            return Reply::Json(400, json!({"error": {"message": "Unsupported parameter: 'max_tokens' is not supported with this model. Use 'max_completion_tokens' instead.", "type": "invalid_request_error", "param": "max_tokens", "code": "unsupported_parameter"}}).to_string());
        }
        if body.get("temperature").is_some() {
            return Reply::Json(400, json!({"error": {"message": "Unsupported value: 'temperature' does not support 0.3 with this model. Only the default (1) value is supported.", "type": "invalid_request_error", "param": "temperature", "code": "unsupported_value"}}).to_string());
        }
        Reply::Json(
            200,
            json!({"choices": [{"message": {"content": "OK"}}]}).to_string(),
        )
    }));
    let (_dir, lib) = library();
    let ai = external(&lib, &fake.base, "");
    let cfg = ai.engine_config(None);
    assert_eq!(ai.test_connection(&cfg, Some(KEY.into())).unwrap(), "OK");
    let sent = fake.requests();
    assert_eq!(sent.len(), 3);
    let last = sent[2].json();
    assert!(last.get("max_tokens").is_none());
    assert!(last.get("temperature").is_none());
    assert!(last["max_completion_tokens"].as_u64().is_some());

    // Another 400 is not sent again.
    let other = Fake::start(Arc::new(|_: &Seen| {
        Reply::Json(
            400,
            json!({"error": {"message": "The model `nope` does not exist"}}).to_string(),
        )
    }));
    let ai = external(&lib, &other.base, "");
    let cfg = ai.engine_config(None);
    assert!(matches!(
        ai.test_connection(&cfg, Some(KEY.into())),
        Err(AiError::Http { status: 400, .. })
    ));
    assert_eq!(other.requests().len(), 1);
}

#[test]
fn questions_cite_sources_or_say_not_found() {
    let (_dir, lib) = library();
    let ai = Assistant::new(Arc::clone(&lib));
    ai.set_engine_config(
        None,
        Some(&EngineConfig {
            engine: EngineKind::Local,
            ..EngineConfig::default()
        }),
    )
    .unwrap();
    let model = FakeModel::new(
        &[
            "[none]",
            "The nucleus [2] holds DNA [5].",
            "No numbers here.",
        ],
        8192,
    );
    ai.set_local_model(Some(model.clone()));
    let path = write_note(&lib, "Biology", &biology());
    let scope = Scope::Item(path.clone());
    let mut chat = Conversation::default();

    let plan = ai
        .prepare_ask(&chat, "What is a quasar?", &scope, None)
        .unwrap();
    assert!(!plan.needs_consent);
    let mut shown = String::new();
    let out = ai
        .run(
            &plan,
            Decision::Send,
            &mut |s| shown.push_str(s),
            &mut |_, _| {},
            &Cancel::new(),
        )
        .unwrap();
    assert!(out.not_found);
    assert!(shown.is_empty());
    chat.push("What is a quasar?", out);

    let plan = ai
        .prepare_ask(&chat, "And the nucleus?", &scope, None)
        .unwrap();
    // A small note goes whole.
    assert!(plan.items.len() >= 2);
    let out = ai
        .run(
            &plan,
            Decision::Send,
            &mut |_| {},
            &mut |_, _| {},
            &Cancel::new(),
        )
        .unwrap();
    assert!(!out.not_found);
    assert_eq!(out.warning, None);
    assert_eq!(out.text, "The nucleus [2] holds DNA.");
    // The follow-up carries the conversation.
    let seen = model.seen.lock().unwrap().clone();
    assert_eq!(seen[1].messages[1].content, "What is a quasar?");
    assert_eq!(seen[1].messages[2].content, "[none]");
    chat.push("And the nucleus?", out);

    let plan = ai
        .prepare_ask(&chat, "Anything else about cells and growth?", &scope, None)
        .unwrap();
    let out = ai
        .run(
            &plan,
            Decision::Send,
            &mut |_| {},
            &mut |_, _| {},
            &Cancel::new(),
        )
        .unwrap();
    assert_eq!(out.warning, Some(super::plan::Warning::NoSource));
    chat.push("Anything else?", out);

    // Local requests are not logged.
    assert!(ai.log_entries().is_empty());

    let saved = ai.save_chat(&chat, "Cells", "Not in your notes.").unwrap();
    assert!(saved.starts_with("AI chats/"));
    let text = std::fs::read_to_string(lib.root().join(&saved)).unwrap();
    assert!(text.contains("## What is a quasar?\n\nNot in your notes."));
    assert!(text.contains("2. [[Biology#Cells|Biology › Cells]]"));
}

#[test]
fn long_text_is_summarized_in_parts() {
    let (_dir, lib) = library();
    let ai = Assistant::new(Arc::clone(&lib));
    ai.set_engine_config(
        None,
        Some(&EngineConfig {
            engine: EngineKind::Local,
            ..EngineConfig::default()
        }),
    )
    .unwrap();
    ai.set_settings(&AiSettings {
        context_tokens: 2048,
        ..AiSettings::default()
    })
    .unwrap();
    let model = FakeModel::new(&[], 2048);
    ai.set_local_model(Some(model.clone()));
    let mut text = String::from("# Long\n\n");
    for i in 0..400 {
        text.push_str(&format!(
            "Paragraph {i} explains another detail of the cell cycle in plain words.\n\n"
        ));
    }
    let path = write_note(&lib, "Long", &text);
    let plan = ai
        .prepare_summary(&SummaryTarget::Item { path, pages: None }, None, None)
        .unwrap();
    assert!(plan.notices.iter().any(|n| matches!(n, Notice::InParts(_))));
    let mut phases = Vec::new();
    let mut streamed = String::new();
    let out = ai
        .run(
            &plan,
            Decision::Send,
            &mut |s| streamed.push_str(s),
            &mut |d, t| phases.push((d, t)),
            &Cancel::new(),
        )
        .unwrap();
    let requests = model.seen.lock().unwrap().len();
    assert!(requests >= 4, "{requests} requests");
    assert!(phases.len() >= 3);
    assert_eq!(phases.last().map(|p| p.0), phases.last().map(|p| p.1));
    // Only the final pass streams.
    assert_eq!(streamed, "- A point [1]");
    assert_eq!(out.parts[0].refs, vec![1]);
    for r in model.seen.lock().unwrap().iter() {
        let sent: u32 = r.messages.iter().map(|m| estimate_tokens(&m.content)).sum();
        assert!(sent + r.max_tokens <= 2048, "{sent} + {}", r.max_tokens);
    }
}

#[test]
fn handwriting_and_ocr_are_sources() {
    let (_dir, lib) = library();
    let item = lib.create_notebook_in("", "Lab").unwrap();
    let id = crate::ids::NotebookId::parse(item.notebook_id.as_deref().unwrap()).unwrap();
    let book = lib.open_notebook_shared(&id).unwrap();
    let (dir, page) = {
        let b = super::lock(&book);
        (b.dir(), b.pages()[0].id.clone())
    };
    let words = json!([
        {"text": "Osmosis", "conf": 0.9, "bbox": [10.0, 10.0, 60.0, 30.0], "line": 0},
        {"text": "moves", "conf": 0.9, "bbox": [70.0, 10.0, 110.0, 30.0], "line": 0},
        {"text": "water", "conf": 0.8, "bbox": [10.0, 40.0, 50.0, 60.0], "line": 1}
    ]);
    std::fs::write(
        crate::recognize::files::text_path(&dir, &page),
        json!({"format": "inkstead-text/1", "engine": "apple-vision", "engineVersion": "3", "lang": ["en"], "inkHash": "x", "words": words}).to_string(),
    )
    .unwrap();
    let sources = standard_sources();
    let segs = gather(
        &lib,
        &sources,
        &ItemRef {
            path: item.path.clone(),
            kind: ItemKind::Notebook,
        },
    )
    .unwrap();
    assert_eq!(segs.len(), 2);
    assert_eq!(segs[0].text, "Osmosis moves");
    assert_eq!(segs[0].kind, SourceKind::Handwriting);
    match &segs[0].anchor {
        Anchor::Page {
            page_id,
            index,
            bbox,
        } => {
            assert_eq!(page_id, page.as_str());
            assert_eq!(*index, 0);
            assert_eq!(*bbox, Some([10.0, 10.0, 110.0, 30.0]));
        }
        other => panic!("{other:?}"),
    }
    assert_eq!(
        segs[0].anchor.link(&item.path),
        format!("{}#{}", item.path, page.as_str())
    );

    std::fs::write(lib.root().join("scan.png"), b"not really a png").unwrap();
    std::fs::write(
        lib.root().join("scan.png.ocr.json"),
        json!({"format": "inkstead-ocr/1", "engine": "apple-vision", "engineVersion": "3", "lang": ["en"], "pages": [
            {"page": 0, "unit": "px", "width": 100.0, "height": 100.0, "imageHash": "y",
             "words": [{"text": "Photosynthesis", "conf": 0.99, "bbox": [1.0, 2.0, 50.0, 9.0], "line": 0}]}
        ]}).to_string(),
    )
    .unwrap();
    let segs = gather(
        &lib,
        &sources,
        &ItemRef {
            path: "scan.png".into(),
            kind: ItemKind::File,
        },
    )
    .unwrap();
    assert_eq!(segs.len(), 1);
    assert_eq!(segs[0].kind, SourceKind::Ocr);
    assert_eq!(segs[0].anchor.link("scan.png"), "scan.png#page=1");

    // The handwriting is what "Summarize" sends for the notebook.
    let ai = Assistant::new(Arc::clone(&lib));
    ai.set_engine_config(
        None,
        Some(&EngineConfig {
            engine: EngineKind::Local,
            ..EngineConfig::default()
        }),
    )
    .unwrap();
    ai.set_local_model(Some(FakeModel::new(&[], 8192)));
    let plan = ai
        .prepare_summary(
            &SummaryTarget::Item {
                path: item.path.clone(),
                pages: Some((0, 0)),
            },
            None,
            None,
        )
        .unwrap();
    assert!(plan.preview().contains("Osmosis moves"));
    assert!(plan.notices.contains(&Notice::ShortText));
    assert!(matches!(
        ai.prepare_summary(
            &SummaryTarget::Item {
                path: item.path,
                pages: Some((3, 4))
            },
            None,
            None
        ),
        Err(AiError::NoText(_))
    ));
}

#[test]
fn the_index_finds_passages_by_keywords_and_vectors() {
    let (_dir, lib) = library();
    write_note(&lib, "Biology", &biology());
    write_note(
        &lib,
        "Physics",
        "# Physics\n\nQuarks combine into protons and neutrons.\n",
    );
    let ai = Assistant::new(Arc::clone(&lib));
    ai.set_engine_config(
        None,
        Some(&EngineConfig {
            engine: EngineKind::Local,
            ..EngineConfig::default()
        }),
    )
    .unwrap();
    let model = FakeModel::new(&[], 8192);
    ai.set_local_model(Some(model.clone()));
    ai.set_embedder(Some(model));
    let report = ai.update_index(&Cancel::new()).unwrap();
    assert_eq!(report.updated, 2);
    assert!(report.chunks >= 3);
    assert_eq!(report.vectors, report.chunks);
    // Nothing changed: nothing is read again.
    assert_eq!(ai.update_index(&Cancel::new()).unwrap().updated, 0);

    let plan = ai
        .prepare_ask(
            &Conversation::default(),
            "How do quarks form protons?",
            &Scope::Library,
            None,
        )
        .unwrap();
    assert!(!plan.notices.contains(&Notice::KeywordsOnly));
    assert_eq!(plan.items[0].path, "Physics.md");
    let folder = ai
        .prepare_ask(
            &Conversation::default(),
            "quarks",
            &Scope::Folder(String::new()),
            None,
        )
        .unwrap();
    assert_eq!(folder.items[0].path, "Physics.md");

    // A removed note leaves the index.
    lib.trash_item("Physics.md").unwrap();
    let report = ai.update_index(&Cancel::new()).unwrap();
    assert_eq!(report.removed, 1);
    let plan = ai
        .prepare_ask(
            &Conversation::default(),
            "quarks protons",
            &Scope::Library,
            None,
        )
        .unwrap();
    assert!(plan.items.iter().all(|i| i.path != "Physics.md"));
    // An external embedder is refused.
    struct Remote;
    impl LanguageModel for Remote {
        fn info(&self) -> ModelInfo {
            ModelInfo {
                engine: "x".into(),
                name: "x".into(),
                base_url: "https://x".into(),
                model: "x".into(),
                external: true,
                context_tokens: 1,
            }
        }
        fn chat(
            &self,
            _: &ChatRequest,
            _: &mut dyn FnMut(&str),
            _: &Cancel,
        ) -> Result<ChatReply, AiError> {
            Err(AiError::NotAvailable("no".into()))
        }
    }
    ai.set_embedder(Some(Arc::new(Remote)));
    assert!(ai.embedder.read().unwrap().is_none());
}

#[test]
fn insert_offset_skips_front_matter_and_title() {
    assert_eq!(insert_offset("# T\nbody"), 4);
    assert_eq!(insert_offset("---\na: 1\n---\n# T\nx"), 17);
    assert_eq!(insert_offset("plain"), 0);
}

#[test]
fn quiz_questions_become_a_draft() {
    let (_dir, lib) = library();
    let ai = Assistant::new(Arc::clone(&lib));
    ai.set_engine_config(
        None,
        Some(&EngineConfig {
            engine: EngineKind::Local,
            ..EngineConfig::default()
        }),
    )
    .unwrap();
    let model = FakeModel::new(
        &[
            "Here are your questions.\n\n## Which organelle makes ATP? [1]\n- [ ] Ribosome\n- [x] Mitochondrion [1]\n- [ ] Golgi apparatus\n- [ ] Nucleus\n\n## What does the nucleus hold?\n> Answer: DNA | the DNA\n\n## A heading without an answer\n",
        ],
        8192,
    );
    ai.set_local_model(Some(model.clone()));
    let path = write_note(&lib, "Biology", &biology());
    let plan = ai.prepare_quiz(&path, 5, None).unwrap();
    assert_eq!(plan.feature, Feature::Quiz);
    let out = ai
        .run(
            &plan,
            Decision::Send,
            &mut |_| {},
            &mut |_, _| {},
            &Cancel::new(),
        )
        .unwrap();
    let seen = model.seen.lock().unwrap();
    assert!(seen[0].messages[0].content.contains("Write 5 questions"));
    drop(seen);
    let draft = ai.save_quiz_draft(&path, &out.text).unwrap();
    assert_eq!(draft, "Quizzes/Biology (draft).md");
    let text = std::fs::read_to_string(lib.root().join(&draft)).unwrap();
    assert!(text.starts_with("---\ntags: [quiz]\ndraft: true\nsource: \"[[Biology.md]]\"\n---\n## Which organelle makes ATP?\n- [ ] Ribosome\n- [x] Mitochondrion\n"), "{text}");
    assert!(text.contains("## What does the nucleus hold?\n> Answer: DNA | the DNA\n"));
    assert!(!text.contains("without an answer"));
    assert!(ai.save_quiz_draft(&path, "No questions here.").is_err());
}

#[test]
fn missing_log_is_empty() {
    let (_dir, lib) = library();
    let ai = Assistant::new(lib);
    assert!(ai.try_log_entries().unwrap().is_empty());
}

#[test]
fn log_reads_newest_first() {
    let (_dir, lib) = library();
    let ai = Assistant::new(lib);
    ai.log_download("first", 1, 200).unwrap();
    ai.log_download("second", 2, 200).unwrap();
    let entries = ai.try_log_entries().unwrap();
    assert_eq!(entries.len(), 2);
    assert_eq!(entries[0].url, "second");
    assert_eq!(entries[1].url, "first");
    assert_eq!(entries, ai.log_entries());
}

#[test]
fn unreadable_log_reports_a_library_error() {
    let (_dir, lib) = library();
    let ai = Assistant::new(lib);
    std::fs::create_dir_all(ai.log_path()).unwrap();
    assert!(matches!(ai.try_log_entries(), Err(AiError::Library(_))));
    assert!(ai.log_entries().is_empty());
}

#[test]
fn invalid_utf8_log_reports_an_error_without_content() {
    let (_dir, lib) = library();
    let ai = Assistant::new(lib);
    ai.log_download("first", 1, 200).unwrap();
    std::fs::write(ai.log_path(), b"private text\xff").unwrap();
    let err = ai.try_log_entries().unwrap_err();
    assert!(matches!(err, AiError::Library(_)));
    assert!(!err.to_string().contains("private text"));
    assert!(ai.log_entries().is_empty());
}

#[test]
fn log_skips_damaged_lines_and_a_torn_tail() {
    let (_dir, lib) = library();
    let ai = Assistant::new(lib);
    ai.log_download("first", 1, 200).unwrap();
    let line = std::fs::read_to_string(ai.log_path()).unwrap();
    std::fs::write(ai.log_path(), format!("{line}bad json\n{line}{{")).unwrap();
    assert_eq!(ai.try_log_entries().unwrap().len(), 2);
}

#[test]
fn log_read_filters_expired_entries() {
    let (_dir, lib) = library();
    let ai = Assistant::new(lib);
    ai.log_download("recent", 1, 200).unwrap();
    let mut old = super::log::LogEntry::now("", "old", "download");
    old.t = "2000-01-01T00:00:00Z".into();
    ai.append_log(&old).unwrap();
    let entries = ai.try_log_entries().unwrap();
    assert_eq!(entries.len(), 1);
    assert_eq!(entries[0].url, "recent");
}
