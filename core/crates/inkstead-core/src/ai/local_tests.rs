// SPDX-License-Identifier: GPL-3.0-or-later

//! Local models: the catalog, the choice of model, and questions with and
//! without an embedding or answer model.

use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex};

use super::Assistant;
use super::ask::Conversation;
use super::config::{EngineConfig, EngineKind, ModelClass};
use super::index::Scope;
use super::local::{LocalKind, catalog, choose, local_runtime};
use super::model::{AiError, Cancel, ChatReply, ChatRequest, Finish, LanguageModel, ModelInfo};
use super::plan::{Decision, Notice};
use crate::library::{Library, OpenOptions};
use crate::speech::models::{Installed, Manifest, ManifestModel, file_sha256, install_into};

const GB: u64 = 1 << 30;

fn entry(id: &str, kind: &str, class: &str) -> ManifestModel {
    ManifestModel {
        id: id.into(),
        version: "1".into(),
        file: format!("{id}.gguf"),
        size: 3,
        sha256: "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad".into(),
        license: "Apache-2.0".into(),
        languages: vec!["*".into()],
        min_ram_mb: 0,
        urls: vec![format!("https://example.org/{id}.gguf")],
        kind: kind.into(),
        class: class.into(),
        context_tokens: 0,
        query_prefix: String::new(),
        passage_prefix: String::new(),
    }
}

fn manifest() -> Manifest {
    let mut embed = entry("e5-small", "embed", "");
    embed.query_prefix = "query: ".into();
    embed.passage_prefix = "passage: ".into();
    Manifest {
        format: "inkstead-model-manifest/1".into(),
        version: 3,
        published: String::new(),
        models: vec![
            entry("small-q5_1", "", ""),
            entry("tiny-1b", "llm", "small"),
            entry("mid-3b", "llm", "standard"),
            entry("big-8b", "llm", "large"),
            embed,
        ],
    }
}

fn installed(version: &str) -> Installed {
    Installed {
        version: version.into(),
        file: "x.gguf".into(),
        sha256: String::new(),
        size: 3,
        installed_ms: 1,
        last_used_ms: 0,
    }
}

#[test]
fn the_catalog_offers_what_the_device_can_run() {
    let m = manifest();
    let list = catalog(Some(&m), &[], 8 * GB);
    // Speech models stay in the speech list.
    assert_eq!(list.len(), 4);
    assert!(list.iter().all(|x| x.id != "small-q5_1"));
    let by = |id: &str| list.iter().find(|x| x.id == id).unwrap();
    assert_eq!(by("mid-3b").class, Some(ModelClass::Standard));
    assert!(by("mid-3b").recommended);
    assert!(!by("tiny-1b").recommended);
    assert!(by("tiny-1b").fits);
    assert!(!by("big-8b").fits);
    assert_eq!(by("e5-small").kind, LocalKind::Embed);
    assert!(by("e5-small").recommended);

    // 4 GB: only Small, which becomes the default.
    let small = catalog(Some(&m), &[], 4 * GB);
    let rec: Vec<&str> = small
        .iter()
        .filter(|x| x.recommended)
        .map(|x| x.id.as_str())
        .collect();
    assert_eq!(rec, ["tiny-1b", "e5-small"]);

    // 2 GB: no answer model fits; the embedding model still does.
    let tiny = catalog(Some(&m), &[], 2 * GB);
    assert!(
        tiny.iter()
            .filter(|x| x.kind == LocalKind::Chat)
            .all(|x| !x.fits && !x.recommended)
    );
    assert!(
        tiny.iter()
            .any(|x| x.kind == LocalKind::Embed && x.recommended)
    );

    // Installed models: a newer version in the list is offered, never
    // installed by itself; a model that left the list stays usable.
    let have = vec![
        (
            LocalKind::Chat,
            vec![
                ("mid-3b".to_owned(), installed("0")),
                ("old-2b".to_owned(), installed("1")),
            ],
        ),
        (LocalKind::Embed, Vec::new()),
    ];
    let list = catalog(Some(&m), &have, 8 * GB);
    let mid = list.iter().find(|x| x.id == "mid-3b").unwrap();
    assert_eq!(mid.newer_version.as_deref(), Some("1"));
    let old = list.iter().find(|x| x.id == "old-2b").unwrap();
    assert!(old.manifest.is_none() && old.installed.is_some() && !old.recommended);
    // Without a manifest only the installed models are there.
    assert_eq!(catalog(None, &have, 8 * GB).len(), 2);
}

#[test]
fn the_picked_model_wins_over_the_default() {
    let m = manifest();
    let have = vec![
        (
            LocalKind::Chat,
            vec![
                ("tiny-1b".to_owned(), installed("1")),
                ("mid-3b".to_owned(), installed("1")),
            ],
        ),
        (
            LocalKind::Embed,
            vec![("e5-small".to_owned(), installed("1"))],
        ),
    ];
    let list = catalog(Some(&m), &have, 8 * GB);
    assert_eq!(choose(&list, LocalKind::Chat, None).unwrap().id, "mid-3b");
    assert_eq!(
        choose(&list, LocalKind::Chat, Some("tiny-1b")).unwrap().id,
        "tiny-1b"
    );
    // A picked model that is not installed: the default.
    assert_eq!(
        choose(&list, LocalKind::Chat, Some("big-8b")).unwrap().id,
        "mid-3b"
    );
    assert_eq!(
        choose(&list, LocalKind::Embed, None).unwrap().id,
        "e5-small"
    );
    // Nothing installed: nothing to load.
    let none = catalog(Some(&m), &[], 8 * GB);
    assert!(choose(&none, LocalKind::Chat, None).is_none());
}

fn library_with_app_data() -> (tempfile::TempDir, Arc<Library>) {
    let dir = tempfile::tempdir().unwrap();
    std::fs::create_dir_all(dir.path().join("lib")).unwrap();
    let lib = Library::open_with(
        dir.path().join("lib"),
        OpenOptions {
            app_data_dir: Some(dir.path().join("app")),
            ..OpenOptions::default()
        },
    )
    .unwrap();
    (dir, Arc::new(lib))
}

/// Puts a (fake) model file in place as a download would.
fn install(lib: &Library, kind: LocalKind, id: &str) {
    let dir = lib.local_models_dir(kind).unwrap();
    let part = dir.join(format!("{id}.part"));
    std::fs::write(&part, format!("not a real model: {id}")).unwrap();
    let mut m = entry(id, kind.as_str(), "small");
    m.size = std::fs::metadata(&part).unwrap().len();
    m.sha256 = file_sha256(&part).unwrap();
    install_into(&dir, &m, &part).unwrap();
}

#[test]
fn installed_models_are_found_loaded_and_deleted() {
    let (dir, lib) = library_with_app_data();
    assert!(lib.local_models(8 * GB).is_empty());
    install(&lib, LocalKind::Chat, "tiny-1b");
    install(&lib, LocalKind::Chat, "mid-3b");
    install(&lib, LocalKind::Embed, "e5-small");
    assert!(dir.path().join("app/models/llm/tiny-1b.gguf").is_file());
    assert!(dir.path().join("app/models/embed/e5-small.gguf").is_file());
    let list = lib.local_models(8 * GB);
    assert_eq!(list.len(), 3);
    assert!(list.iter().all(|m| m.installed.is_some()));
    assert!(lib.local_model_file(LocalKind::Embed, "e5-small").is_some());
    assert!(lib.local_model_file(LocalKind::Chat, "e5-small").is_none());

    let ai = Assistant::new(Arc::clone(&lib));
    ai.set_engine_config(
        None,
        Some(&EngineConfig {
            engine: EngineKind::Local,
            model: "tiny-1b".into(),
            ..EngineConfig::default()
        }),
    )
    .unwrap();
    let status = ai.load_local_models(8 * GB);
    assert_eq!(status.runtime, local_runtime());
    if local_runtime() {
        // The files are not models: llama.cpp refuses them, and says so.
        assert!(status.error.is_some());
        assert!(status.chat.is_none());
    } else {
        // Without llama.cpp nothing loads, but the choice is reported.
        assert_eq!(status.chat.as_deref(), Some("tiny-1b"));
        assert_eq!(status.embed.as_deref(), Some("e5-small"));
        assert!(status.error.is_none());
    }
    assert!(!ai.local_available());
    assert!(ai.embedder.read().unwrap().is_none());

    // A model the app provides is not dropped by loading or unloading.
    let own = Fixed::new("own-model", &[]);
    ai.set_local_model(Some(own));
    ai.load_local_models(8 * GB);
    ai.unload_local_models();
    assert!(ai.local_available());

    lib.delete_local_model("tiny-1b").unwrap();
    assert!(!dir.path().join("app/models/llm/tiny-1b.gguf").exists());
    assert_eq!(lib.local_models(8 * GB).len(), 2);
    assert!(lib.delete_local_model("tiny-1b").is_err());
}

/// An answer model with set replies, and an embedding model that knows
/// which words mean the same: enough to find a passage that shares no
/// word with the question.
struct Fixed {
    model: String,
    replies: Mutex<Vec<String>>,
    queries: AtomicBool,
}

impl Fixed {
    fn new(model: &str, replies: &[&str]) -> Arc<Self> {
        Arc::new(Fixed {
            model: model.into(),
            replies: Mutex::new(replies.iter().rev().map(|s| (*s).to_owned()).collect()),
            queries: AtomicBool::new(false),
        })
    }
}

/// Words that mean the same, by topic; "auto", "voiture" and the Arabic
/// word are cars too.
const TOPICS: [&[&str]; 2] = [
    &[
        "car",
        "automobile",
        "vehicle",
        "petrol",
        "fuel",
        "engine",
        "auto",
        "voiture",
        "سيارة",
    ],
    &["apple", "pear", "fruit", "orchard", "tree"],
];

fn concept(text: &str) -> Vec<f32> {
    let folded = crate::text::fold(text);
    let mut v = vec![0f32; TOPICS.len()];
    for w in folded.split(|c: char| !c.is_alphanumeric()) {
        let w = w.trim_end_matches('s');
        for (i, words) in TOPICS.iter().enumerate() {
            if words.iter().any(|x| crate::text::fold(x) == w) {
                v[i] += 1.0;
            }
        }
    }
    v
}

impl LanguageModel for Fixed {
    fn info(&self) -> ModelInfo {
        ModelInfo {
            engine: "local".into(),
            name: self.model.clone(),
            base_url: String::new(),
            model: self.model.clone(),
            external: false,
            context_tokens: 4096,
        }
    }

    fn chat(
        &self,
        _request: &ChatRequest,
        on_text: &mut dyn FnMut(&str),
        _cancel: &Cancel,
    ) -> Result<ChatReply, AiError> {
        let text = self.replies.lock().unwrap().pop().unwrap_or_default();
        on_text(&text);
        Ok(ChatReply {
            text,
            tokens_in: None,
            tokens_out: None,
            finish: Finish::Done,
            status: None,
        })
    }

    fn embed(&self, texts: &[String], _cancel: &Cancel) -> Result<Vec<Vec<f32>>, AiError> {
        Ok(texts.iter().map(|t| concept(t)).collect())
    }

    fn embed_query(&self, texts: &[String], cancel: &Cancel) -> Result<Vec<Vec<f32>>, AiError> {
        self.queries.store(true, Ordering::SeqCst);
        self.embed(texts, cancel)
    }
}

fn write_note(lib: &Library, title: &str, text: &str) -> String {
    let item = lib.create_note("", title).unwrap();
    let note = lib.open_note(&item.path).unwrap();
    note.set_text(text);
    note.save().unwrap();
    item.path
}

fn local_engine(lib: &Arc<Library>) -> Assistant {
    let ai = Assistant::new(Arc::clone(lib));
    ai.set_engine_config(
        None,
        Some(&EngineConfig {
            engine: EngineKind::Local,
            ..EngineConfig::default()
        }),
    )
    .unwrap();
    ai
}

#[test]
fn questions_need_an_answer_model_and_fall_back_to_keywords() {
    let (_dir, lib) = library_with_app_data();
    write_note(
        &lib,
        "Garage",
        "# Garage\n\nThe car needs petrol every week.\n",
    );
    write_note(&lib, "Orchard", "# Orchard\n\nPears ripen in September.\n");
    let ai = local_engine(&lib);
    // No model at all: "Local model" says it is not available, and the
    // index still builds (it needs no model).
    let err = ai
        .prepare_ask(
            &Conversation::default(),
            "When do pears ripen?",
            &Scope::Library,
            None,
        )
        .unwrap_err();
    assert!(
        matches!(&err, AiError::NotAvailable(m) if m.contains("Not available on this device")),
        "{err:?}"
    );
    let report = ai.update_index(&Cancel::new()).unwrap();
    assert_eq!(report.updated, 2);
    assert_eq!(report.vectors, 0);

    // An answer model but no embedding model: keywords only, and said so.
    let answers = Fixed::new("answers", &["They ripen in September [1]."]);
    ai.set_local_model(Some(answers));
    let plan = ai
        .prepare_ask(
            &Conversation::default(),
            "When do pears ripen?",
            &Scope::Library,
            None,
        )
        .unwrap();
    assert!(plan.notices.contains(&Notice::KeywordsOnly));
    assert_eq!(plan.items[0].path, "Orchard.md");
    assert!(!plan.needs_consent);
    let out = ai
        .run(
            &plan,
            Decision::Send,
            &mut |_| {},
            &mut |_, _| {},
            &Cancel::new(),
        )
        .unwrap();
    assert_eq!(out.sources.len(), 1);
    assert_eq!(out.sources[0].path, "Orchard.md");

    // A question that shares no word with the notes finds nothing by
    // keywords.
    let plan = ai
        .prepare_ask(
            &Conversation::default(),
            "automobile fuel",
            &Scope::Library,
            None,
        )
        .unwrap();
    assert!(plan.items.is_empty());

    // An embedding model without vectors yet: still keywords only.
    let embedder = Fixed::new("concepts-v1", &[]);
    ai.set_embedder(Some(embedder.clone()));
    let plan = ai
        .prepare_ask(
            &Conversation::default(),
            "automobile fuel",
            &Scope::Library,
            None,
        )
        .unwrap();
    assert!(plan.notices.contains(&Notice::KeywordsOnly));
    assert!(!embedder.queries.load(Ordering::SeqCst));
}

#[test]
fn vectors_find_passages_without_the_same_words() {
    let (_dir, lib) = library_with_app_data();
    write_note(
        &lib,
        "Garage",
        "# Garage\n\nThe car needs petrol every week.\n",
    );
    write_note(&lib, "Orchard", "# Orchard\n\nPears ripen in September.\n");
    write_note(&lib, "Recipes", "# Recipes\n\nBake bread at 220 degrees.\n");
    let ai = local_engine(&lib);
    ai.set_local_model(Some(Fixed::new("answers", &[])));
    let embedder = Fixed::new("concepts-v1", &[]);
    ai.set_embedder(Some(embedder.clone()));
    let report = ai.update_index(&Cancel::new()).unwrap();
    assert_eq!(report.updated, 3);
    assert_eq!(report.vectors, report.chunks);

    for question in ["automobile fuel", "Which vehicle?", "voiture", "سيارة"] {
        let plan = ai
            .prepare_ask(&Conversation::default(), question, &Scope::Library, None)
            .unwrap();
        assert!(!plan.notices.contains(&Notice::KeywordsOnly), "{question}");
        assert_eq!(plan.items[0].path, "Garage.md", "{question}");
    }
    // Questions are embedded as questions.
    assert!(embedder.queries.load(Ordering::SeqCst));
    // The scope still holds.
    let plan = ai
        .prepare_ask(
            &Conversation::default(),
            "fruit",
            &Scope::Item("Recipes.md".into()),
            None,
        )
        .unwrap();
    assert!(plan.items.iter().all(|i| i.path == "Recipes.md"));

    // Another embedding model: its vectors are not there yet, so keywords
    // only until the index is updated.
    ai.set_embedder(Some(Fixed::new("concepts-v2", &[])));
    let plan = ai
        .prepare_ask(
            &Conversation::default(),
            "automobile fuel",
            &Scope::Library,
            None,
        )
        .unwrap();
    assert!(plan.notices.contains(&Notice::KeywordsOnly));
    assert!(plan.items.is_empty());
    let report = ai.update_index(&Cancel::new()).unwrap();
    assert_eq!(report.updated, 0);
    assert_eq!(report.vectors, report.chunks);
    let plan = ai
        .prepare_ask(
            &Conversation::default(),
            "automobile fuel",
            &Scope::Library,
            None,
        )
        .unwrap();
    assert_eq!(plan.items[0].path, "Garage.md");
}

/// With real GGUF files: `INKSTEAD_TEST_LLM` (an answer model) and
/// `INKSTEAD_TEST_EMBED` (an embedding model). Run with
/// `cargo test -p inkstead-core --features llama -- --ignored llama_runs`.
#[cfg(feature = "llama")]
#[test]
#[ignore = "needs GGUF models"]
fn llama_runs_real_models() {
    use super::llama::Llama;

    let llm = std::env::var("INKSTEAD_TEST_LLM").expect("INKSTEAD_TEST_LLM");
    let embed = std::env::var("INKSTEAD_TEST_EMBED").expect("INKSTEAD_TEST_EMBED");

    let chat = Llama::open_chat(std::path::Path::new(&llm), "test-llm", 2048).unwrap();
    assert!(!chat.info().external);
    let request = ChatRequest {
        messages: vec![
            super::model::ChatMessage::system("You answer briefly."),
            super::model::ChatMessage::user("Once upon a time"),
        ],
        temperature: 0.0,
        max_tokens: 24,
    };
    let mut streamed = String::new();
    let reply = chat
        .chat(&request, &mut |t| streamed.push_str(t), &Cancel::new())
        .unwrap();
    assert_eq!(reply.finish, Finish::Done);
    assert_eq!(reply.text, streamed);
    assert!(reply.tokens_out.unwrap() > 0);
    assert!(reply.tokens_in.unwrap() > 0);
    // "Stop" ends the answer after the first piece.
    let cancel = Cancel::new();
    let mut pieces = 0;
    let stopped = chat
        .chat(
            &request,
            &mut |_| {
                pieces += 1;
                cancel.cancel();
            },
            &cancel,
        )
        .unwrap();
    assert_eq!(stopped.finish, Finish::Stopped);
    assert_eq!(pieces, 1);
    assert!(chat.embed(&["x".into()], &Cancel::new()).is_err());

    let vectors = Llama::open_embed(
        std::path::Path::new(&embed),
        "test-embed",
        "test-embed@1",
        "",
        "",
    )
    .unwrap();
    let v = vectors
        .embed(
            &[
                "The cat sat on the mat.".into(),
                "A kitten was sitting on the rug.".into(),
                "Quarterly tax returns are due in April.".into(),
            ],
            &Cancel::new(),
        )
        .unwrap();
    let dot = |a: &[f32], b: &[f32]| a.iter().zip(b).map(|(x, y)| x * y).sum::<f32>();
    assert!(v.iter().all(|x| x.len() == v[0].len() && !x.is_empty()));
    assert!((dot(&v[0], &v[0]) - 1.0).abs() < 1e-3);
    assert!(dot(&v[0], &v[1]) > dot(&v[0], &v[2]));
    assert!(vectors.chat(&request, &mut |_| {}, &Cancel::new()).is_err());
}

/// The whole way with real GGUF files (see [`llama_runs_real_models`]):
/// installed models load, the index gets vectors and a question runs.
#[cfg(feature = "llama")]
#[test]
#[ignore = "needs GGUF models"]
fn llama_answers_questions_end_to_end() {
    let (_dir, lib) = library_with_app_data();
    for (kind, id, var) in [
        (LocalKind::Chat, "test-llm", "INKSTEAD_TEST_LLM"),
        (LocalKind::Embed, "test-embed", "INKSTEAD_TEST_EMBED"),
    ] {
        let src = std::env::var(var).expect(var);
        let dir = lib.local_models_dir(kind).unwrap();
        let part = dir.join(format!("{id}.part"));
        std::fs::copy(src, &part).unwrap();
        let mut m = entry(id, kind.as_str(), "small");
        m.size = std::fs::metadata(&part).unwrap().len();
        m.sha256 = file_sha256(&part).unwrap();
        install_into(&dir, &m, &part).unwrap();
    }
    write_note(
        &lib,
        "Garage",
        "# Garage\n\nThe car needs petrol every week.\n",
    );
    write_note(&lib, "Orchard", "# Orchard\n\nPears ripen in September.\n");
    let ai = local_engine(&lib);
    let status = ai.load_local_models(8 * GB);
    assert!(status.runtime);
    assert_eq!(status.error, None);
    assert_eq!(status.chat.as_deref(), Some("test-llm"));
    assert_eq!(status.embed.as_deref(), Some("test-embed"));
    assert!(ai.local_available());
    // Loading again keeps the loaded models.
    assert_eq!(ai.load_local_models(8 * GB), status);
    let report = ai.update_index(&Cancel::new()).unwrap();
    assert!(report.vectors > 0 && report.vectors == report.chunks);
    let plan = ai
        .prepare_ask(
            &Conversation::default(),
            "When do the pears ripen?",
            &Scope::Library,
            None,
        )
        .unwrap();
    assert!(!plan.notices.contains(&Notice::KeywordsOnly));
    assert_eq!(plan.engine.engine, "local");
    assert!(!plan.needs_consent);
    let mut streamed = String::new();
    ai.run(
        &plan,
        Decision::Send,
        &mut |t| streamed.push_str(t),
        &mut |_, _| {},
        &Cancel::new(),
    )
    .unwrap();
    assert!(!streamed.is_empty());
    ai.unload_local_models();
    assert!(!ai.local_available());
}

/// whisper.cpp and llama.cpp on one ggml (whisper.cpp built with
/// `WHISPER_GGML=llama`): a transcript and an answer in one process. With
/// `INKSTEAD_TEST_WHISPER` (a ggml Whisper model), `INKSTEAD_TEST_WAV` (16
/// kHz mono 16-bit, such as whisper.cpp's samples/jfk.wav) and
/// `INKSTEAD_TEST_LLM`. Run with `cargo test -p inkstead-core --features
/// whisper,llama -- --ignored one_ggml`.
#[cfg(all(feature = "llama", feature = "whisper"))]
#[test]
#[ignore = "needs a Whisper and a GGUF model"]
fn whisper_and_llama_run_on_one_ggml() {
    use crate::speech::engine::{SpeechEngine, SpeechRequest};
    use crate::speech::whisper::Whisper;

    let model = std::path::PathBuf::from(std::env::var("INKSTEAD_TEST_WHISPER").unwrap());
    let wav = std::fs::read(std::env::var("INKSTEAD_TEST_WAV").unwrap()).unwrap();
    let data = wav.windows(4).position(|w| w == b"data").unwrap() + 8;
    let samples: Vec<f32> = wav[data..]
        .chunks_exact(2)
        .map(|b| f32::from(i16::from_le_bytes([b[0], b[1]])) / 32768.0)
        .collect();
    let whisper = Whisper::open(&model).unwrap();
    let request = SpeechRequest {
        lang: Some("en"),
        prompt: "",
        translate: false,
        threads: 4,
        model_path: &model,
    };
    let text: String = whisper
        .transcribe(&samples, &request)
        .unwrap()
        .iter()
        .flat_map(|s| s.pieces.iter().map(|p| p.text.as_str()))
        .collect();
    assert!(text.to_lowercase().contains("country"), "{text}");

    let llm = std::env::var("INKSTEAD_TEST_LLM").unwrap();
    let chat = super::llama::Llama::open_chat(std::path::Path::new(&llm), "test-llm", 512).unwrap();
    let request = ChatRequest {
        messages: vec![super::model::ChatMessage::user("Once upon a time")],
        temperature: 0.0,
        max_tokens: 8,
    };
    let reply = chat.chat(&request, &mut |_| {}, &Cancel::new()).unwrap();
    assert!(reply.tokens_out.unwrap() > 0);
}
