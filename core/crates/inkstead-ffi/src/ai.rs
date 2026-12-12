// SPDX-License-Identifier: GPL-3.0-or-later

//! Summaries, questions, consent and the AI log (AUD-15 to AUD-17,
//! AUD-20). The app keeps one `AiAssistant` per open library. Requests
//! run in two steps: `prepare_summary` or `prepare_ask` gives an `AiPlan`
//! the consent sheet is built from; `run` sends it. The API key comes
//! from the platform's secure storage for every call and is never kept.

use std::sync::{Arc, Mutex};

use crate::ink::{Rect, lock};
use crate::{InkLibrary, core};
use core::ai::{self, ask, config, exclude, index, plan};

/// Errors of the AI features. Show `detail`.
#[derive(Debug, thiserror::Error, uniffi::Error)]
pub enum AiError {
    /// The engine cannot run here: AI is off, no local model, no key, a
    /// managed setting.
    #[error("{detail}")]
    NotAvailable { detail: String },
    /// The engine answered with an error: the HTTP status and the error
    /// field of the response.
    #[error("HTTP {status}: {detail}")]
    Http { status: u16, detail: String },
    /// The engine could not be reached, or the connection dropped.
    #[error("{detail}")]
    Network { detail: String },
    /// A private note, an excluded folder or a managed setting keeps the
    /// text on the device.
    #[error("{detail}")]
    Blocked { detail: String },
    /// The plan needed consent and got "Cancel".
    #[error("{detail}")]
    NoConsent { detail: String },
    /// "No text found to summarize."
    #[error("{detail}")]
    NoText { detail: String },
    #[error("{detail}")]
    BadResponse { detail: String },
    #[error("{detail}")]
    Invalid { detail: String },
    /// Reading or writing the library failed.
    #[error("{detail}")]
    Library { detail: String },
}

impl From<ai::AiError> for AiError {
    fn from(e: ai::AiError) -> Self {
        let detail = e.to_string();
        match e {
            ai::AiError::NotAvailable(_) => AiError::NotAvailable { detail },
            ai::AiError::Http { status, message } => AiError::Http {
                status,
                detail: message,
            },
            ai::AiError::Network(_) => AiError::Network { detail },
            ai::AiError::Blocked(_) => AiError::Blocked { detail },
            ai::AiError::NoConsent => AiError::NoConsent { detail },
            ai::AiError::NoText(_) => AiError::NoText { detail },
            ai::AiError::BadResponse(_) => AiError::BadResponse { detail },
            ai::AiError::Invalid(_) => AiError::Invalid { detail },
            ai::AiError::Library(_) => AiError::Library { detail },
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum AiEngineKind {
    /// A GGUF model on this device: run by llama.cpp in the core (see
    /// `AiAssistant::load_local_models`), or by the app.
    Local,
    /// The operating system's model.
    System,
    /// Own API key: OpenAI-compatible or a custom adapter.
    OpenaiCompatible,
    /// An OpenAI-compatible server on your own network, no key.
    OwnServer,
    Off,
}

impl From<config::EngineKind> for AiEngineKind {
    fn from(k: config::EngineKind) -> Self {
        match k {
            config::EngineKind::Local => AiEngineKind::Local,
            config::EngineKind::System => AiEngineKind::System,
            config::EngineKind::OpenaiCompatible => AiEngineKind::OpenaiCompatible,
            config::EngineKind::OwnServer => AiEngineKind::OwnServer,
            config::EngineKind::Off => AiEngineKind::Off,
        }
    }
}

impl From<AiEngineKind> for config::EngineKind {
    fn from(k: AiEngineKind) -> Self {
        match k {
            AiEngineKind::Local => config::EngineKind::Local,
            AiEngineKind::System => config::EngineKind::System,
            AiEngineKind::OpenaiCompatible => config::EngineKind::OpenaiCompatible,
            AiEngineKind::OwnServer => config::EngineKind::OwnServer,
            AiEngineKind::Off => config::EngineKind::Off,
        }
    }
}

/// The engine settings as they sync, without the key.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct AiEngineConfig {
    pub engine: AiEngineKind,
    /// The connection name.
    pub name: String,
    pub base_url: String,
    pub model: String,
    /// Empty for OpenAI-compatible, `anthropic`, or a custom adapter.
    pub adapter: String,
    /// The person says the model reads pictures (AUD-24); only the
    /// OpenAI-compatible and Anthropic formats send them.
    #[uniffi(default = false)]
    pub pictures: bool,
}

impl From<config::EngineConfig> for AiEngineConfig {
    fn from(c: config::EngineConfig) -> Self {
        AiEngineConfig {
            engine: c.engine.into(),
            name: c.name,
            base_url: c.base_url,
            model: c.model,
            adapter: c.adapter,
            pictures: c.pictures,
        }
    }
}

impl From<AiEngineConfig> for config::EngineConfig {
    fn from(c: AiEngineConfig) -> Self {
        config::EngineConfig {
            engine: c.engine.into(),
            name: c.name,
            base_url: c.base_url,
            model: c.model,
            adapter: c.adapter,
            pictures: c.pictures,
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum AiFeature {
    Summarize,
    Ask,
    Quiz,
    Transcribe,
}

impl From<AiFeature> for config::Feature {
    fn from(f: AiFeature) -> Self {
        match f {
            AiFeature::Summarize => config::Feature::Summarize,
            AiFeature::Ask => config::Feature::Ask,
            AiFeature::Quiz => config::Feature::Quiz,
            AiFeature::Transcribe => config::Feature::Transcribe,
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum AiConsentMode {
    /// Ask on every request (default).
    Request,
    /// Until the app goes to the background.
    Session,
    /// Once per note.
    Note,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum AiSummaryFormat {
    Short,
    KeyPoints,
    Detailed,
    ActionItems,
}

impl From<AiSummaryFormat> for config::SummaryFormat {
    fn from(f: AiSummaryFormat) -> Self {
        match f {
            AiSummaryFormat::Short => config::SummaryFormat::Short,
            AiSummaryFormat::KeyPoints => config::SummaryFormat::KeyPoints,
            AiSummaryFormat::Detailed => config::SummaryFormat::Detailed,
            AiSummaryFormat::ActionItems => config::SummaryFormat::ActionItems,
        }
    }
}

impl From<config::SummaryFormat> for AiSummaryFormat {
    fn from(f: config::SummaryFormat) -> Self {
        match f {
            config::SummaryFormat::Short => AiSummaryFormat::Short,
            config::SummaryFormat::KeyPoints => AiSummaryFormat::KeyPoints,
            config::SummaryFormat::Detailed => AiSummaryFormat::Detailed,
            config::SummaryFormat::ActionItems => AiSummaryFormat::ActionItems,
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum AiScope {
    Note,
    Folder,
    Library,
}

/// `ai.settings`, synced.
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct AiSettings {
    pub consent: AiConsentMode,
    pub temperature: f32,
    /// Local context length, 2,048 to 32,768.
    pub context_tokens: u32,
    pub summary_format: AiSummaryFormat,
    /// `source`, `nl`, `en` or `ar`.
    pub summary_language: String,
    pub show_source_refs: bool,
    pub ask_scope: AiScope,
    /// 4, 8 or 16.
    pub ask_chunks: u32,
    pub save_chats: bool,
    /// "Store content in log".
    pub log_content: bool,
    pub log_days: u32,
    /// Let a local engine use `#private` notes.
    pub private_local: bool,
}

impl From<config::AiSettings> for AiSettings {
    fn from(s: config::AiSettings) -> Self {
        AiSettings {
            consent: match s.consent {
                config::ConsentMode::Request => AiConsentMode::Request,
                config::ConsentMode::Session => AiConsentMode::Session,
                config::ConsentMode::Note => AiConsentMode::Note,
            },
            temperature: s.temperature,
            context_tokens: s.context_tokens,
            summary_format: s.summary_format.into(),
            summary_language: s.summary_language,
            show_source_refs: s.show_source_refs,
            ask_scope: match s.ask_scope {
                config::AskScope::Note => AiScope::Note,
                config::AskScope::Folder => AiScope::Folder,
                config::AskScope::Library => AiScope::Library,
            },
            ask_chunks: s.ask_chunks,
            save_chats: s.save_chats,
            log_content: s.log_content,
            log_days: s.log_days,
            private_local: s.private_local,
        }
    }
}

impl From<AiSettings> for config::AiSettings {
    fn from(s: AiSettings) -> Self {
        config::AiSettings {
            consent: match s.consent {
                AiConsentMode::Request => config::ConsentMode::Request,
                AiConsentMode::Session => config::ConsentMode::Session,
                AiConsentMode::Note => config::ConsentMode::Note,
            },
            temperature: s.temperature,
            context_tokens: s.context_tokens,
            summary_format: s.summary_format.into(),
            summary_language: s.summary_language,
            show_source_refs: s.show_source_refs,
            ask_scope: match s.ask_scope {
                AiScope::Note => config::AskScope::Note,
                AiScope::Folder => config::AskScope::Folder,
                AiScope::Library => config::AskScope::Library,
            },
            ask_chunks: s.ask_chunks,
            save_chats: s.save_chats,
            log_content: s.log_content,
            log_days: s.log_days,
            private_local: s.private_local,
        }
    }
}

/// `ai.exclude`: tags without `#` and folder paths.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct AiExcludeRules {
    pub tags: Vec<String>,
    pub folders: Vec<String>,
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct AiAdapterInfo {
    /// `openai-compatible`, `anthropic` or a custom name.
    pub name: String,
    pub label: String,
    pub custom: bool,
    pub embeddings: bool,
}

fn adapter_info(a: &ai::AdapterSpec) -> AiAdapterInfo {
    AiAdapterInfo {
        name: a.name.clone(),
        label: if a.label.is_empty() {
            a.name.clone()
        } else {
            a.label.clone()
        },
        custom: a.name != ai::adapter::OPENAI && a.name != ai::adapter::ANTHROPIC,
        embeddings: a.embeddings.is_some(),
    }
}

/// What an engine is, for the consent sheet.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct AiEngineInfo {
    pub engine: String,
    /// The connection name.
    pub name: String,
    /// Empty for engines on this device.
    pub base_url: String,
    pub model: String,
    /// Text leaves the device: show the cloud icon.
    pub external: bool,
    pub context_tokens: u32,
}

impl From<ai::ModelInfo> for AiEngineInfo {
    fn from(i: ai::ModelInfo) -> Self {
        AiEngineInfo {
            engine: i.engine,
            name: i.name,
            base_url: i.base_url,
            model: i.model,
            external: i.external,
            context_tokens: i.context_tokens,
        }
    }
}

impl From<AiEngineInfo> for ai::ModelInfo {
    fn from(i: AiEngineInfo) -> Self {
        ai::ModelInfo {
            engine: i.engine,
            name: i.name,
            base_url: i.base_url,
            model: i.model,
            external: i.external,
            context_tokens: i.context_tokens,
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum AiSourceKind {
    Note,
    Handwriting,
    Pdf,
    Ocr,
    Transcript,
    Selection,
}

impl From<ai::SourceKind> for AiSourceKind {
    fn from(k: ai::SourceKind) -> Self {
        match k {
            ai::SourceKind::Note => AiSourceKind::Note,
            ai::SourceKind::Handwriting => AiSourceKind::Handwriting,
            ai::SourceKind::PdfText => AiSourceKind::Pdf,
            ai::SourceKind::Ocr => AiSourceKind::Ocr,
            ai::SourceKind::Transcript => AiSourceKind::Transcript,
            ai::SourceKind::Selection => AiSourceKind::Selection,
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum AiAnchorKind {
    /// A line of a note: `line`, `heading`.
    Line,
    /// A handwritten page: `page_id`, `page`, `rect` in pt.
    Page,
    /// A PDF or picture page: `page`, `rect`.
    DocPage,
    /// A recording: `recording`, `at_ms`.
    Time,
    Selection,
}

/// Where a passage is. Only the fields of its `kind` are set.
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct AiAnchor {
    pub kind: AiAnchorKind,
    /// From 0.
    pub line: u32,
    pub heading: Option<String>,
    pub page_id: Option<String>,
    /// From 0.
    pub page: u32,
    pub rect: Option<Rect>,
    /// Item path of the `.m4a`.
    pub recording: Option<String>,
    pub at_ms: i64,
    /// The Markdown link target that opens the spot, such as
    /// `Biology#Cells` or `Chapter3.pdf#page=4`.
    pub link: String,
}

fn rect_of(b: Option<[f64; 4]>) -> Option<Rect> {
    b.map(|b| Rect {
        x: b[0] as f32,
        y: b[1] as f32,
        width: (b[2] - b[0]) as f32,
        height: (b[3] - b[1]) as f32,
    })
}

fn anchor_of(a: &ai::Anchor, path: &str) -> AiAnchor {
    let mut out = AiAnchor {
        kind: AiAnchorKind::Selection,
        line: 0,
        heading: None,
        page_id: None,
        page: 0,
        rect: None,
        recording: None,
        at_ms: 0,
        link: a.link(path),
    };
    match a {
        ai::Anchor::Line { line, heading } => {
            out.kind = AiAnchorKind::Line;
            out.line = *line;
            out.heading = heading.clone();
        }
        ai::Anchor::Page {
            page_id,
            index,
            bbox,
        } => {
            out.kind = AiAnchorKind::Page;
            out.page_id = Some(page_id.clone());
            out.page = *index;
            out.rect = rect_of(*bbox);
        }
        ai::Anchor::DocPage { page, bbox } => {
            out.kind = AiAnchorKind::DocPage;
            out.page = *page;
            out.rect = rect_of(*bbox);
        }
        ai::Anchor::Time { recording, ms } => {
            out.kind = AiAnchorKind::Time;
            out.recording = Some(recording.clone());
            out.at_ms = *ms;
        }
        ai::Anchor::Selection => {}
    }
    out
}

/// A passage of a plan, or a source of an answer.
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct AiPassage {
    pub id: String,
    /// The number the answer cites, from 1.
    pub n: u32,
    pub path: String,
    pub kind: AiSourceKind,
    pub anchor: AiAnchor,
    /// English, for logs; build a translated one from `anchor`.
    pub label: String,
    pub text: String,
    pub tokens: u32,
    pub included: bool,
}

fn passage_of(p: &plan::PlanItem) -> AiPassage {
    AiPassage {
        id: p.id.clone(),
        n: p.n,
        path: p.path.clone(),
        kind: p.kind.into(),
        anchor: anchor_of(&p.anchor, &p.path),
        label: p.label.clone(),
        text: p.text.clone(),
        tokens: p.tokens,
        included: p.included,
    }
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum AiNotice {
    /// Under 100 words: a summary adds little.
    ShortText,
    /// Search by meaning is not ready: keywords only.
    KeywordsOnly,
    /// Passages of this many items stay on the device.
    Excluded { count: u32 },
    /// Summarized in this many parts.
    InParts { parts: u32 },
    /// The engine reads text only, not the picture of the selection.
    TextOnly,
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct AiExcludedItem {
    pub path: String,
    /// The tag (without `#`) or the folder.
    pub tag: Option<String>,
    pub folder: Option<String>,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum AiPartStyle {
    Paragraph,
    Heading,
    Bullet,
    Task,
}

/// One line of an answer: show `refs` as small numbers after it.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct AiPart {
    pub text: String,
    pub style: AiPartStyle,
    pub refs: Vec<u32>,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum AiFinish {
    Done,
    /// "Stop".
    Stopped,
    /// Cut off: show "Interrupted".
    Interrupted,
}

#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct AiOutcome {
    /// The answer with valid source numbers, for copying.
    pub text: String,
    pub parts: Vec<AiPart>,
    /// The cited passages, by `n`.
    pub sources: Vec<AiPassage>,
    /// Source numbers the model made up, removed.
    pub dropped_refs: u32,
    /// "Not in your notes" (questions) or "No action items" (summaries).
    pub not_found: bool,
    /// The answer cites no source: show a warning.
    pub no_source: bool,
    pub finish: AiFinish,
    pub tokens_in: u32,
    pub tokens_out: u32,
    pub engine: AiEngineInfo,
}

fn outcome_of(o: &plan::Outcome) -> AiOutcome {
    AiOutcome {
        text: o.text.clone(),
        parts: o
            .parts
            .iter()
            .map(|p| AiPart {
                text: p.text.clone(),
                style: match p.style {
                    plan::PartStyle::Paragraph => AiPartStyle::Paragraph,
                    plan::PartStyle::Heading => AiPartStyle::Heading,
                    plan::PartStyle::Bullet => AiPartStyle::Bullet,
                    plan::PartStyle::Task => AiPartStyle::Task,
                },
                refs: p.refs.clone(),
            })
            .collect(),
        sources: o.sources.iter().map(passage_of).collect(),
        dropped_refs: o.dropped_refs,
        not_found: o.not_found,
        no_source: o.warning == Some(plan::Warning::NoSource),
        finish: match o.finish {
            ai::Finish::Done => AiFinish::Done,
            ai::Finish::Stopped => AiFinish::Stopped,
            ai::Finish::Interrupted => AiFinish::Interrupted,
        },
        tokens_in: o.tokens_in,
        tokens_out: o.tokens_out,
        engine: o.engine.clone().into(),
    }
}

/// One line of the AI log.
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct AiLogEntry {
    /// UTC, `2026-10-25T10:12:03Z`.
    pub time: String,
    /// Unix milliseconds, 0 when unreadable.
    pub time_ms: i64,
    pub connection: String,
    pub url: String,
    /// `summarize`, `ask`, `quiz`, `transcribe`, `test`, `download`.
    pub feature: String,
    pub tokens_in: Option<u32>,
    pub tokens_out: Option<u32>,
    pub audio_seconds: Option<u32>,
    pub bytes: Option<u64>,
    pub sources: Vec<String>,
    /// `200`, `401`, `incomplete`, `stopped`.
    pub status: String,
    pub model: Option<String>,
    pub content: Option<String>,
}

fn log_of(e: ai::log::LogEntry) -> AiLogEntry {
    let time_ms = e.time_ms().unwrap_or(0);
    let status = e.status_text();
    AiLogEntry {
        time_ms,
        time: e.t,
        connection: e.conn,
        url: e.url,
        feature: e.feature,
        tokens_in: e.tokens_in,
        tokens_out: e.tokens_out,
        audio_seconds: e.audio_sec,
        bytes: e.bytes,
        sources: e.sources,
        status,
        model: e.model,
        content: e.content,
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Record)]
pub struct AiIndexReport {
    pub updated: u32,
    pub removed: u32,
    pub chunks: u32,
    pub vectors: u32,
}

/// A local model for answers or vectors (AUD-15), from the signed model
/// list.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct AiLocalModel {
    pub id: String,
    /// `llm` (answers) or `embed` (vectors for search by meaning).
    pub kind: String,
    /// For answer models: `small`, `standard` or `large`; else empty.
    pub class: String,
    /// The version in the model list, else the installed one.
    pub version: String,
    /// Download size in bytes.
    pub size: u64,
    pub license: String,
    pub languages: Vec<String>,
    pub min_ram_mb: u64,
    pub installed: bool,
    /// In the model list, so it can be downloaded.
    pub downloadable: bool,
    /// The device has the memory for it.
    pub fits: bool,
    /// The catalog default for this device.
    pub recommended: bool,
    /// A newer version in the list than the one installed.
    pub newer_version: Option<String>,
}

impl From<ai::LocalModel> for AiLocalModel {
    fn from(m: ai::LocalModel) -> Self {
        let man = m.manifest.as_ref();
        AiLocalModel {
            kind: m.kind.as_str().to_owned(),
            class: m.class.map(|c| c.as_str().to_owned()).unwrap_or_default(),
            version: man
                .map(|x| x.version.clone())
                .or_else(|| m.installed.as_ref().map(|i| i.version.clone()))
                .unwrap_or_default(),
            size: man
                .map(|x| x.size)
                .or_else(|| m.installed.as_ref().map(|i| i.size))
                .unwrap_or(0),
            license: man.map(|x| x.license.clone()).unwrap_or_default(),
            languages: man.map(|x| x.languages.clone()).unwrap_or_default(),
            min_ram_mb: man.map_or(0, |x| x.min_ram_mb),
            installed: m.installed.is_some(),
            downloadable: man.is_some(),
            fits: m.fits,
            recommended: m.recommended,
            newer_version: m.newer_version,
            id: m.id,
        }
    }
}

/// What `AiAssistant::load_local_models` did.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct AiLocalStatus {
    /// The core has llama.cpp built in.
    pub runtime: bool,
    /// The answer model in use (or that would be, without the runtime).
    pub chat: Option<String>,
    /// The embedding model in use (or that would be).
    pub embed: Option<String>,
    /// Why a model did not load (for example too little memory).
    pub error: Option<String>,
}

impl From<ai::LocalStatus> for AiLocalStatus {
    fn from(s: ai::LocalStatus) -> Self {
        AiLocalStatus {
            runtime: s.runtime,
            chat: s.chat,
            embed: s.embed,
            error: s.error,
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum AiDecision {
    Send,
    Cancel,
}

/// A message for a platform engine.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct AiMessage {
    /// `system`, `user` or `assistant`.
    pub role: String,
    pub content: String,
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct AiAdapterReply {
    pub text: String,
    /// Set when the engine failed.
    pub error: Option<String>,
}

/// A model the platform runs: the system model (Foundation Models, ML Kit
/// GenAI) or a local runtime the app links. Called off the main thread.
#[uniffi::export(callback_interface)]
pub trait LanguageModelAdapter: Send + Sync {
    fn info(&self) -> AiEngineInfo;
    fn chat(&self, messages: Vec<AiMessage>, temperature: f32, max_tokens: u32) -> AiAdapterReply;
    /// Vectors for search by meaning; empty when the engine has none.
    fn embed(&self, texts: Vec<String>) -> Vec<Vec<f32>>;
}

struct PlatformModel(Box<dyn LanguageModelAdapter>);

impl ai::LanguageModel for PlatformModel {
    fn info(&self) -> ai::ModelInfo {
        self.0.info().into()
    }

    fn chat(
        &self,
        request: &ai::ChatRequest,
        on_text: &mut dyn FnMut(&str),
        cancel: &ai::Cancel,
    ) -> Result<ai::ChatReply, ai::AiError> {
        if cancel.is_cancelled() {
            return Ok(ai::ChatReply {
                text: String::new(),
                tokens_in: None,
                tokens_out: None,
                finish: ai::Finish::Stopped,
                status: None,
            });
        }
        let messages = request
            .messages
            .iter()
            .map(|m| AiMessage {
                role: m.role.as_str().to_owned(),
                content: m.content.clone(),
            })
            .collect();
        let reply = self
            .0
            .chat(messages, request.temperature, request.max_tokens);
        if let Some(e) = reply.error {
            return Err(ai::AiError::NotAvailable(e));
        }
        on_text(&reply.text);
        Ok(ai::ChatReply {
            text: reply.text,
            tokens_in: None,
            tokens_out: None,
            finish: ai::Finish::Done,
            status: None,
        })
    }

    fn embed(&self, texts: &[String], _cancel: &ai::Cancel) -> Result<Vec<Vec<f32>>, ai::AiError> {
        let out = self.0.embed(texts.to_vec());
        if out.len() != texts.len() {
            return Err(ai::AiError::NotAvailable(
                "this engine has no embedding model".into(),
            ));
        }
        Ok(out)
    }
}

fn platform(adapter: Option<Box<dyn LanguageModelAdapter>>) -> Option<Arc<dyn ai::LanguageModel>> {
    adapter.map(|a| Arc::new(PlatformModel(a)) as Arc<dyn ai::LanguageModel>)
}

/// Receives an answer as it streams in. Called on the thread that called
/// `run`.
#[uniffi::export(callback_interface)]
pub trait AiStreamObserver: Send + Sync {
    fn on_text(&self, text: String);
    /// A summary in parts: `done` of `total` parts.
    fn on_phase(&self, done: u32, total: u32);
}

/// The "Stop" button.
#[derive(uniffi::Object)]
pub struct AiCancel {
    inner: ai::Cancel,
}

#[uniffi::export]
impl AiCancel {
    #[uniffi::constructor]
    pub fn new() -> Arc<Self> {
        Arc::new(AiCancel {
            inner: ai::Cancel::new(),
        })
    }

    pub fn cancel(&self) {
        self.inner.cancel();
    }

    pub fn is_cancelled(&self) -> bool {
        self.inner.is_cancelled()
    }
}

/// A chat with earlier questions; "New chat" makes a new one or calls
/// `clear`.
#[derive(uniffi::Object)]
pub struct AiChat {
    inner: Mutex<ask::Conversation>,
}

#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct AiTurn {
    pub question: String,
    pub outcome: AiOutcome,
}

#[uniffi::export]
impl AiChat {
    #[uniffi::constructor]
    pub fn new() -> Arc<Self> {
        Arc::new(AiChat {
            inner: Mutex::default(),
        })
    }

    pub fn clear(&self) {
        lock(&self.inner).clear();
    }

    pub fn turns(&self) -> Vec<AiTurn> {
        lock(&self.inner)
            .turns
            .iter()
            .map(|t| AiTurn {
                question: t.question.clone(),
                outcome: outcome_of(&t.outcome),
            })
            .collect()
    }
}

/// A prepared request: what the consent sheet shows.
#[derive(uniffi::Object)]
pub struct AiPlan {
    inner: Mutex<plan::Plan>,
    chat: Option<Arc<AiChat>>,
    outcome: Mutex<Option<plan::Outcome>>,
}

#[uniffi::export]
impl AiPlan {
    pub fn engine(&self) -> AiEngineInfo {
        lock(&self.inner).engine.clone().into()
    }

    /// Show the consent sheet before `run`.
    pub fn needs_consent(&self) -> bool {
        lock(&self.inner).needs_consent
    }

    pub fn passages(&self) -> Vec<AiPassage> {
        lock(&self.inner).items.iter().map(passage_of).collect()
    }

    /// Unchecks or checks a passage on the consent sheet.
    pub fn set_included(&self, id: String, included: bool) {
        lock(&self.inner).set_included(&id, included);
    }

    pub fn excluded(&self) -> Vec<AiExcludedItem> {
        lock(&self.inner)
            .excluded
            .iter()
            .map(|(path, why)| AiExcludedItem {
                path: path.clone(),
                tag: match why {
                    exclude::Exclusion::Tag(t) => Some(t.clone()),
                    // An encrypted item has neither: it stays on the device by itself.
                    exclude::Exclusion::Folder(_) | exclude::Exclusion::Encrypted => None,
                },
                folder: match why {
                    exclude::Exclusion::Folder(f) => Some(f.clone()),
                    exclude::Exclusion::Tag(_) | exclude::Exclusion::Encrypted => None,
                },
            })
            .collect()
    }

    pub fn notices(&self) -> Vec<AiNotice> {
        lock(&self.inner)
            .notices
            .iter()
            .map(|n| match n {
                plan::Notice::ShortText => AiNotice::ShortText,
                plan::Notice::KeywordsOnly => AiNotice::KeywordsOnly,
                plan::Notice::Excluded(count) => AiNotice::Excluded { count: *count },
                plan::Notice::InParts(parts) => AiNotice::InParts { parts: *parts },
                plan::Notice::TextOnly => AiNotice::TextOnly,
            })
            .collect()
    }

    /// The text that will be sent, expandable on the consent sheet.
    pub fn preview(&self) -> String {
        lock(&self.inner).preview()
    }

    /// For the cost estimate.
    pub fn tokens_to_send(&self) -> u32 {
        lock(&self.inner).tokens_to_send()
    }

    pub fn source_paths(&self) -> Vec<String> {
        lock(&self.inner).source_paths()
    }

    /// The last answer of `run`, as Markdown for "Insert": a
    /// `> [!summary]` callout with a provenance comment.
    pub fn summary_markdown(&self, title: String, links: bool) -> Option<String> {
        lock(&self.outcome)
            .as_ref()
            .map(|o| ai::summary::summary_markdown(o, &title, &ai::summary::today(), links))
    }
}

/// The AI features of one library on this device.
#[derive(uniffi::Object)]
pub struct AiAssistant {
    inner: ai::Assistant,
}

#[uniffi::export]
impl InkLibrary {
    /// The AI features for this library. Keep one per open library.
    pub fn ai_assistant(&self) -> Arc<AiAssistant> {
        Arc::new(AiAssistant {
            inner: ai::Assistant::new(Arc::clone(&self.inner)),
        })
    }
}

fn scope_of(scope: AiScope, path: String) -> index::Scope {
    match scope {
        AiScope::Note => index::Scope::Item(path),
        AiScope::Folder => index::Scope::Folder(path),
        AiScope::Library => index::Scope::Library,
    }
}

impl AiAssistant {
    fn plan(&self, p: plan::Plan, chat: Option<Arc<AiChat>>) -> Arc<AiPlan> {
        Arc::new(AiPlan {
            inner: Mutex::new(p),
            chat,
            outcome: Mutex::new(None),
        })
    }
}

#[uniffi::export]
impl AiAssistant {
    pub fn settings(&self) -> AiSettings {
        self.inner.settings().into()
    }

    pub fn set_settings(&self, settings: AiSettings) -> Result<(), AiError> {
        Ok(self.inner.set_settings(&settings.into())?)
    }

    /// The engine of `feature` (its own, else the shared one), or the
    /// shared one for `None`.
    pub fn engine_config(&self, feature: Option<AiFeature>) -> AiEngineConfig {
        self.inner.engine_config(feature.map(Into::into)).into()
    }

    pub fn has_own_engine(&self, feature: AiFeature) -> bool {
        self.inner.has_own_engine(feature.into())
    }

    /// Sets the shared engine (`feature` `None`) or a feature's own one;
    /// `config` `None` makes the feature use the shared one again.
    pub fn set_engine_config(
        &self,
        feature: Option<AiFeature>,
        config: Option<AiEngineConfig>,
    ) -> Result<(), AiError> {
        let cfg: Option<config::EngineConfig> = config.map(Into::into);
        Ok(self
            .inner
            .set_engine_config(feature.map(Into::into), cfg.as_ref())?)
    }

    pub fn adapters(&self) -> Vec<AiAdapterInfo> {
        self.inner.adapters().iter().map(adapter_info).collect()
    }

    /// Adds a custom adapter from its JSON (see docs/formats/ai-format.md).
    pub fn set_custom_adapter(&self, json: String) -> Result<AiAdapterInfo, AiError> {
        Ok(adapter_info(&self.inner.set_custom_adapter(&json)?))
    }

    pub fn remove_custom_adapter(&self, name: String) -> Result<(), AiError> {
        Ok(self.inner.remove_custom_adapter(&name)?)
    }

    pub fn exclude_rules(&self) -> AiExcludeRules {
        let r = self.inner.exclude_rules();
        AiExcludeRules {
            tags: r.tags,
            folders: r.folders,
        }
    }

    pub fn set_exclude_rules(&self, rules: AiExcludeRules) -> Result<(), AiError> {
        Ok(self.inner.set_exclude_rules(&exclude::ExcludeRules {
            tags: rules.tags,
            folders: rules.folders,
        })?)
    }

    /// The managed setting (schools, companies): `false` refuses external
    /// engines; hide "Own API key" and "Own server".
    pub fn set_external_allowed(&self, allowed: bool) {
        self.inner.set_external_allowed(allowed);
    }

    pub fn external_allowed(&self) -> bool {
        self.inner.external_allowed()
    }

    pub fn set_system_model(&self, adapter: Option<Box<dyn LanguageModelAdapter>>) {
        self.inner.set_system_model(platform(adapter));
    }

    pub fn set_local_model(&self, adapter: Option<Box<dyn LanguageModelAdapter>>) {
        self.inner.set_local_model(platform(adapter));
    }

    /// A local embedding model; an external one is ignored.
    pub fn set_embedder(&self, adapter: Option<Box<dyn LanguageModelAdapter>>) {
        self.inner.set_embedder(platform(adapter));
    }

    pub fn local_available(&self) -> bool {
        self.inner.local_available()
    }

    /// The local models in the model list and those installed, for a
    /// device with `ram_bytes` of memory (0 when unknown).
    pub fn local_models(&self, ram_bytes: u64) -> Vec<AiLocalModel> {
        self.inner
            .library()
            .local_models(ram_bytes)
            .into_iter()
            .map(Into::into)
            .collect()
    }

    /// Fetches the signed model list (the same one as the speech models),
    /// or from `base_url` when a managed setting names one. Returns its
    /// version. Blocking.
    pub fn refresh_model_list(&self, base_url: Option<String>) -> Result<u64, AiError> {
        Ok(self
            .inner
            .library()
            .refresh_speech_manifest(base_url.as_deref())
            .map_err(ai::AiError::from)?)
    }

    /// Downloads, checks and installs a local model; returns the list
    /// afterwards. Blocking: run it off the main thread and poll
    /// `local_model_download`. Call `load_local_models` after it.
    pub fn download_local_model(
        &self,
        id: String,
        ram_bytes: u64,
        base_url: Option<String>,
    ) -> Result<Vec<AiLocalModel>, AiError> {
        self.inner
            .library()
            .download_local_model(&id, ram_bytes, base_url.as_deref())
            .map_err(ai::AiError::from)?;
        Ok(self.local_models(ram_bytes))
    }

    /// How the download of a local model stands in this app run.
    pub fn local_model_download(&self, id: String) -> Option<crate::speech::ModelDownload> {
        self.inner
            .library()
            .local_model_download(&id)
            .map(Into::into)
    }

    /// Pauses a download; the next one goes on from where it stopped.
    pub fn stop_local_model_download(&self, id: String) {
        self.inner.library().stop_local_model_download(&id);
    }

    /// Deletes a local model. Call `load_local_models` after it.
    pub fn delete_local_model(&self, id: String) -> Result<(), AiError> {
        Ok(self
            .inner
            .library()
            .delete_local_model(&id)
            .map_err(ai::AiError::from)?)
    }

    /// Loads the installed local models: the picked (else the default)
    /// answer model as "Local model" and an embedding model for search
    /// by meaning. Call at start and after a download, a deletion or a
    /// change of model or context length. Blocking: call it off the main
    /// thread. Without llama.cpp in the core it loads nothing.
    pub fn load_local_models(&self, ram_bytes: u64) -> AiLocalStatus {
        self.inner.load_local_models(ram_bytes).into()
    }

    /// Frees the local models, for example on a memory warning.
    pub fn unload_local_models(&self) {
        self.inner.unload_local_models();
    }

    pub fn system_available(&self) -> bool {
        self.inner.system_available()
    }

    /// Call when the app goes to the background: consent "per session"
    /// ends.
    pub fn app_backgrounded(&self) {
        self.inner.app_backgrounded();
    }

    /// "Test connection": sends "Reply with OK" and returns the answer.
    /// Blocking: call it off the main thread.
    pub fn test_connection(
        &self,
        config: AiEngineConfig,
        key: Option<String>,
    ) -> Result<String, AiError> {
        Ok(self.inner.test_connection(&config.into(), key)?)
    }

    /// "Summarize" a note, notebook, PDF or picture; `page_from` and
    /// `page_to` (from 0, both included) limit it to a chapter.
    pub fn prepare_summary(
        &self,
        path: String,
        page_from: Option<u32>,
        page_to: Option<u32>,
        format: Option<AiSummaryFormat>,
        key: Option<String>,
    ) -> Result<Arc<AiPlan>, AiError> {
        let pages = match (page_from, page_to) {
            (Some(a), Some(b)) => Some((a.min(b), a.max(b))),
            (Some(a), None) => Some((a, u32::MAX)),
            (None, Some(b)) => Some((0, b)),
            (None, None) => None,
        };
        let target = plan::SummaryTarget::Item { path, pages };
        let p = self
            .inner
            .prepare_summary(&target, format.map(Into::into), key)?;
        Ok(self.plan(p, None))
    }

    /// "Summarize" on a selection: `text` from the item at `path`.
    pub fn prepare_summary_of_selection(
        &self,
        path: String,
        text: String,
        format: Option<AiSummaryFormat>,
        key: Option<String>,
    ) -> Result<Arc<AiPlan>, AiError> {
        let target = plan::SummaryTarget::Selection { path, text };
        let p = self
            .inner
            .prepare_summary(&target, format.map(Into::into), key)?;
        Ok(self.plan(p, None))
    }

    /// "Ask": finds the passages for `question` in the note, folder
    /// (`path`) or library. Blocking (it updates the index of the scope):
    /// call it off the main thread.
    pub fn prepare_ask(
        &self,
        chat: Arc<AiChat>,
        question: String,
        scope: AiScope,
        path: String,
        key: Option<String>,
    ) -> Result<Arc<AiPlan>, AiError> {
        let conversation = lock(&chat.inner).clone();
        let p = self
            .inner
            .prepare_ask(&conversation, &question, &scope_of(scope, path), key)?;
        Ok(self.plan(p, Some(chat)))
    }

    /// Sends the plan. With `needs_consent`, only `Send` sends anything.
    /// A question's answer is added to its chat. Blocking: call it off the
    /// main thread; `observer` hears the text as it streams in.
    pub fn run(
        &self,
        plan: Arc<AiPlan>,
        decision: AiDecision,
        observer: Option<Box<dyn AiStreamObserver>>,
        cancel: Arc<AiCancel>,
    ) -> Result<AiOutcome, AiError> {
        let decision = match decision {
            AiDecision::Send => ai::Decision::Send,
            AiDecision::Cancel => ai::Decision::Cancel,
        };
        let outcome = {
            let p = lock(&plan.inner);
            let mut on_text = |s: &str| {
                if let Some(o) = &observer {
                    o.on_text(s.to_owned());
                }
            };
            let mut on_phase = |d: u32, t: u32| {
                if let Some(o) = &observer {
                    o.on_phase(d, t);
                }
            };
            let out = self
                .inner
                .run(&p, decision, &mut on_text, &mut on_phase, &cancel.inner)?;
            if let (Some(chat), Some(question)) = (&plan.chat, p.question()) {
                lock(&chat.inner).push(question, out.clone());
            }
            out
        };
        let result = outcome_of(&outcome);
        *lock(&plan.outcome) = Some(outcome);
        Ok(result)
    }

    /// Quiz questions from a note (LRN-08), to save with
    /// [`Self::save_quiz_draft`] after running the plan.
    pub fn prepare_quiz(
        &self,
        path: String,
        count: u32,
        key: Option<String>,
    ) -> Result<Arc<AiPlan>, AiError> {
        let p = self.inner.prepare_quiz(&path, count, key)?;
        Ok(self.plan(p, None))
    }

    /// Saves the questions of `plan`'s last answer as a draft quiz file;
    /// returns its path.
    pub fn save_quiz_draft(&self, plan: Arc<AiPlan>, source: String) -> Result<String, AiError> {
        let text = lock(&plan.outcome)
            .as_ref()
            .map(|o| o.text.clone())
            .ok_or_else(|| AiError::Invalid {
                detail: "nothing to save yet".into(),
            })?;
        Ok(self.inner.save_quiz_draft(&source, &text)?)
    }

    /// "Insert": the last answer of `plan` at the top of the note at
    /// `note_path`, in a callout.
    pub fn insert_summary(
        &self,
        plan: Arc<AiPlan>,
        note_path: String,
        title: String,
    ) -> Result<(), AiError> {
        let links = self.inner.settings().show_source_refs;
        let md = plan
            .summary_markdown(title, links)
            .ok_or_else(|| AiError::Invalid {
                detail: "nothing to insert yet".into(),
            })?;
        Ok(self.inner.insert_summary(&note_path, &md)?)
    }

    /// "Insert as new note" next to `source_path`; returns its path.
    pub fn summary_note(
        &self,
        plan: Arc<AiPlan>,
        source_path: String,
        title: String,
    ) -> Result<String, AiError> {
        let links = self.inner.settings().show_source_refs;
        let md = plan
            .summary_markdown(title.clone(), links)
            .ok_or_else(|| AiError::Invalid {
                detail: "nothing to insert yet".into(),
            })?;
        Ok(self.inner.summary_note(&source_path, &title, &md)?)
    }

    /// Saves a chat in `AI chats/`; `not_found` is the sentence for
    /// answers that are not in the notes. Returns the note's path.
    pub fn save_chat(
        &self,
        chat: Arc<AiChat>,
        title: String,
        not_found: String,
    ) -> Result<String, AiError> {
        let conversation = lock(&chat.inner).clone();
        Ok(self.inner.save_chat(&conversation, &title, &not_found)?)
    }

    /// The AI log of this device, newest first.
    pub fn log_entries(&self) -> Vec<AiLogEntry> {
        self.inner.log_entries().into_iter().map(log_of).collect()
    }

    /// Like log_entries, but reports errors reading the log.
    pub fn try_log_entries(&self) -> Result<Vec<AiLogEntry>, AiError> {
        Ok(self
            .inner
            .try_log_entries()?
            .into_iter()
            .map(log_of)
            .collect())
    }

    pub fn clear_log(&self) -> Result<(), AiError> {
        Ok(self.inner.clear_log()?)
    }

    /// Logs a model download (AUD-20 step 5).
    pub fn log_download(&self, url: String, bytes: u64, status: u16) -> Result<(), AiError> {
        Ok(self.inner.log_download(&url, bytes, status)?)
    }

    /// Updates the question index (and its vectors with a local embedding
    /// model). Blocking: run it in the background.
    pub fn update_index(&self, cancel: Arc<AiCancel>) -> Result<AiIndexReport, AiError> {
        let r = self.inner.update_index(&cancel.inner)?;
        Ok(AiIndexReport {
            updated: r.updated,
            removed: r.removed,
            chunks: r.chunks,
            vectors: r.vectors,
        })
    }
}

/// Where the key of `config` lives in secure storage: the same name on
/// every device.
#[uniffi::export]
pub fn ai_key_id(config: AiEngineConfig) -> String {
    config::EngineConfig::from(config).key_id()
}

/// The engine of a device that has not chosen one (AUD-15).
#[uniffi::export]
pub fn ai_default_engine(ram_bytes: u64, local_available: bool) -> AiEngineKind {
    config::default_engine(ram_bytes, local_available).into()
}

/// The local model classes a device can run: `small`, `standard`,
/// `large`.
#[uniffi::export]
pub fn ai_model_classes(ram_bytes: u64) -> Vec<String> {
    config::classes_for(ram_bytes)
        .into_iter()
        .map(|c| c.as_str().to_owned())
        .collect()
}

/// Whether this core has llama.cpp built in, so "Local model" can run
/// downloaded models.
#[uniffi::export]
pub fn ai_local_runtime() -> bool {
    ai::local_runtime()
}

/// An estimate of the tokens `text` takes.
#[uniffi::export]
pub fn ai_estimate_tokens(text: String) -> u32 {
    ai::chunk::estimate_tokens(&text)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn settings_and_engines_round_trip() {
        let dir = tempfile::tempdir().unwrap();
        let lib = crate::open_library(dir.path().to_string_lossy().into_owned()).unwrap();
        let ai = lib.ai_assistant();
        let s = ai.settings();
        assert_eq!(s.consent, AiConsentMode::Request);
        assert_eq!(s.summary_format, AiSummaryFormat::KeyPoints);
        ai.set_settings(AiSettings {
            consent: AiConsentMode::Note,
            ..s
        })
        .unwrap();
        assert_eq!(ai.settings().consent, AiConsentMode::Note);
        assert_eq!(ai.engine_config(None).engine, AiEngineKind::Off);
        let cfg = AiEngineConfig {
            engine: AiEngineKind::OwnServer,
            name: "Laptop".into(),
            base_url: "http://192.168.1.5:8080/v1".into(),
            model: "qwen".into(),
            adapter: String::new(),
            pictures: true,
        };
        ai.set_engine_config(None, Some(cfg.clone())).unwrap();
        assert_eq!(ai.engine_config(Some(AiFeature::Ask)), cfg);
        assert!(ai_key_id(cfg).starts_with("ai-key-"));
        assert_eq!(ai.adapters().len(), 2);
        assert!(matches!(
            ai.prepare_summary("Missing.md".into(), None, None, None, None),
            Err(AiError::NotAvailable { .. } | AiError::Library { .. })
        ));
        assert_eq!(ai_default_engine(8 << 30, false), AiEngineKind::Off);
        assert_eq!(ai_model_classes(8 << 30), vec!["small", "standard"]);
        assert!(ai.log_entries().is_empty());
        // No model list in a build without the key, nothing installed.
        assert!(ai.local_models(8 << 30).is_empty());
        let status = ai.load_local_models(8 << 30);
        assert_eq!(status.runtime, ai_local_runtime());
        assert_eq!(status.chat, None);
        assert!(!ai.local_available());
        assert!(ai.delete_local_model("none".into()).is_err());
        assert!(ai.local_model_download("none".into()).is_none());
        let chat = AiChat::new();
        assert!(chat.turns().is_empty());
        let cancel = AiCancel::new();
        cancel.cancel();
        assert!(cancel.is_cancelled());
    }
}

// AUD-22: the AI features switch and one switch per feature, all in the
// synced settings. Off by default; recognition is not behind it.

/// A feature behind the AI switch, in the order Settings lists them.
#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum AiSwitch {
    Summaries,
    Ask,
    NoteViews,
    AskSelection,
    AskRecording,
    /// "Listen as a conversation"; reading aloud works with AI off.
    Listen,
    GenerateCards,
    /// iPad and iPhone only.
    WritingTools,
}

impl From<AiSwitch> for ai::AiSwitch {
    fn from(s: AiSwitch) -> Self {
        match s {
            AiSwitch::Summaries => ai::AiSwitch::Summaries,
            AiSwitch::Ask => ai::AiSwitch::Ask,
            AiSwitch::NoteViews => ai::AiSwitch::NoteViews,
            AiSwitch::AskSelection => ai::AiSwitch::AskSelection,
            AiSwitch::AskRecording => ai::AiSwitch::AskRecording,
            AiSwitch::Listen => ai::AiSwitch::Listen,
            AiSwitch::GenerateCards => ai::AiSwitch::GenerateCards,
            AiSwitch::WritingTools => ai::AiSwitch::WritingTools,
        }
    }
}

impl From<ai::AiSwitch> for AiSwitch {
    fn from(s: ai::AiSwitch) -> Self {
        match s {
            ai::AiSwitch::Summaries => AiSwitch::Summaries,
            ai::AiSwitch::Ask => AiSwitch::Ask,
            ai::AiSwitch::NoteViews => AiSwitch::NoteViews,
            ai::AiSwitch::AskSelection => AiSwitch::AskSelection,
            ai::AiSwitch::AskRecording => AiSwitch::AskRecording,
            ai::AiSwitch::Listen => AiSwitch::Listen,
            ai::AiSwitch::GenerateCards => AiSwitch::GenerateCards,
            ai::AiSwitch::WritingTools => AiSwitch::WritingTools,
        }
    }
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct AiSwitchValue {
    pub feature: AiSwitch,
    pub on: bool,
}

/// What to show or hide. Off means gone: hide every entry point of a
/// feature for which `shows` is false.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct AiState {
    pub enabled: bool,
    /// A managed setting turned AI off: hide the switch too.
    pub managed_off: bool,
    /// Each feature's own switch; shown only when `enabled`.
    pub features: Vec<AiSwitchValue>,
    /// "Waiting for a model" under the switches.
    pub waiting_for_model: bool,
    /// The quiet "Turn on AI features" card.
    pub show_card: bool,
}

impl From<ai::AiState> for AiState {
    fn from(s: ai::AiState) -> Self {
        AiState {
            enabled: s.enabled,
            managed_off: s.managed_off,
            features: s
                .features
                .into_iter()
                .map(|(f, on)| AiSwitchValue {
                    feature: f.into(),
                    on,
                })
                .collect(),
            waiting_for_model: s.waiting_for_model,
            show_card: s.show_card,
        }
    }
}

#[uniffi::export]
impl AiAssistant {
    pub fn ai_state(&self) -> AiState {
        self.inner.ai_state().into()
    }

    /// Turning it off stops what this device is generating.
    pub fn set_ai_enabled(&self, on: bool) -> Result<(), AiError> {
        Ok(self.inner.set_ai_enabled(on)?)
    }

    /// The master switch and the feature's own.
    pub fn feature_on(&self, feature: AiSwitch) -> bool {
        self.inner.feature_on(feature.into())
    }

    pub fn set_feature_switch(&self, feature: AiSwitch, on: bool) -> Result<(), AiError> {
        Ok(self.inner.set_feature_switch(feature.into(), on)?)
    }

    /// The managed setting: AI off on this device, switch hidden.
    pub fn set_managed_off(&self, off: bool) {
        self.inner.set_managed_off(off);
    }

    pub fn close_ai_card(&self) -> Result<(), AiError> {
        Ok(self.inner.close_ai_card()?)
    }

    /// "Off" until AI features are on, then "Local model" when one fits.
    pub fn default_engine(&self, ram_bytes: u64) -> AiEngineKind {
        self.inner.default_engine(ram_bytes).into()
    }

    /// For "Also remove the downloaded models (2.1 GB)".
    pub fn downloaded_models_bytes(&self) -> u64 {
        self.inner.downloaded_models_bytes()
    }

    pub fn remove_downloaded_models(&self) -> Result<u32, AiError> {
        Ok(self.inner.remove_downloaded_models()?)
    }
}

// AUD-23: note views, Markdown files in `<Note>.views/` next to the note,
// made on this device only (local or system model).

/// A view to make: a built-in one by its `view` name (`overview`,
/// `key-points`, `action-items`, `cornell`, `outline`, `timeline`,
/// `glossary`, `questions`, `mind-map`, `compare`, `pros-cons`,
/// `study-guide`), or an own view with its instruction.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct AiViewSpec {
    /// The built-in name, or `custom`.
    pub view: String,
    /// The file and tab name.
    pub name: String,
    /// Empty for built-in views.
    pub instruction: String,
}

impl From<ai::ViewSpec> for AiViewSpec {
    fn from(s: ai::ViewSpec) -> Self {
        AiViewSpec {
            view: s.id().to_owned(),
            name: s.name(),
            instruction: match &s {
                ai::ViewSpec::BuiltIn(_) => String::new(),
                ai::ViewSpec::Custom { instruction, .. } => instruction.clone(),
            },
        }
    }
}

impl AiViewSpec {
    fn to_core(&self) -> Result<ai::ViewSpec, AiError> {
        if self.view == "custom" {
            return Ok(ai::ViewSpec::Custom {
                name: self.name.clone(),
                instruction: self.instruction.clone(),
            });
        }
        ai::ViewKind::parse(&self.view)
            .map(ai::ViewSpec::BuiltIn)
            .ok_or_else(|| AiError::Invalid {
                detail: format!("there is no view called {:?}", self.view),
            })
    }
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct AiSavedView {
    pub name: String,
    pub path: String,
    pub view: String,
    pub made: String,
    pub from: String,
    pub engine: String,
    /// "Out of date · Update".
    pub out_of_date: bool,
    /// A notebook's page versions when the view was made, in page order;
    /// empty for other notes and older views.
    pub page_versions: Vec<AiPageVersion>,
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct AiPageVersion {
    pub page_id: String,
    pub version: String,
}

/// "Page 3 changed".
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct AiViewChange {
    pub page_id: String,
    /// From 1: where the page is now, or where it was when removed.
    pub page_number: u32,
    /// `added`, `changed` or `removed`.
    pub kind: String,
}

/// Where "Copy to notes" put a view on a notebook page.
#[derive(Clone, Debug, uniffi::Record)]
pub struct AiViewCopy {
    pub page_id: String,
    /// It went on a new page (no room on the page asked for, or none given).
    pub new_page: bool,
    /// What to redraw when the page is open.
    pub change: crate::ink::PageChange,
}

impl From<ai::SavedView> for AiSavedView {
    fn from(v: ai::SavedView) -> Self {
        AiSavedView {
            name: v.name,
            path: v.path,
            view: v.view,
            made: v.made,
            from: v.from,
            engine: v.engine,
            out_of_date: v.out_of_date,
            page_versions: v
                .page_versions
                .into_iter()
                .map(|p| AiPageVersion {
                    page_id: p.page_id,
                    version: p.version,
                })
                .collect(),
        }
    }
}

/// A source of a note's views (flow 14, S5).
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct AiNoteSource {
    /// `note`, `pdf`, `page:<page id>`, `recording:<audio path>`,
    /// `picture:<picture path>` or `web:<file name>`.
    pub id: String,
    /// `note`, `page`, `pdf`, `recording`, `picture` or `web`.
    pub kind: String,
    pub title: String,
    /// The note, the notebook, the recording's or picture's file, or the
    /// web source's file.
    pub path: String,
    pub page_id: Option<String>,
    pub url: Option<String>,
    pub added_ms: i64,
}

impl From<ai::NoteSource> for AiNoteSource {
    fn from(s: ai::NoteSource) -> Self {
        AiNoteSource {
            id: s.id,
            kind: s.kind.as_str().to_owned(),
            title: s.title,
            path: s.path,
            page_id: s.page_id,
            url: s.url,
            added_ms: s.added_ms,
        }
    }
}

/// One number of a view's legend.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct AiViewSource {
    pub n: u32,
    pub title: String,
    pub path: String,
    pub page_id: Option<String>,
}

/// The numbers one line of a view cites; `line` counts from 0 after the
/// view's properties (the `# Name` heading is line 0).
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct AiViewLine {
    pub line: u32,
    pub refs: Vec<u32>,
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct AiViewSources {
    pub legend: Vec<AiViewSource>,
    pub lines: Vec<AiViewLine>,
}

impl From<ai::ViewSources> for AiViewSources {
    fn from(s: ai::ViewSources) -> Self {
        AiViewSources {
            legend: s
                .legend
                .into_iter()
                .map(|v| AiViewSource {
                    n: v.n,
                    title: v.title,
                    path: v.path,
                    page_id: v.page_id,
                })
                .collect(),
            lines: s
                .lines
                .into_iter()
                .map(|l| AiViewLine {
                    line: l.line,
                    refs: l.refs,
                })
                .collect(),
        }
    }
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct AiViewsSettings {
    /// "Keep views up to date", on by default.
    pub keep_up_to_date: bool,
    /// Default views for new notes, by `view` name; none by default.
    pub defaults: Vec<String>,
}

#[uniffi::export]
impl AiAssistant {
    /// The built-in views, then the person's own: what "Add view" lists.
    pub fn view_specs(&self) -> Vec<AiViewSpec> {
        self.inner
            .view_specs()
            .into_iter()
            .map(Into::into)
            .collect()
    }

    /// "New view": saves an own view as a template (synced).
    pub fn save_custom_view(
        &self,
        name: String,
        instruction: String,
    ) -> Result<AiViewSpec, AiError> {
        Ok(self.inner.save_custom_view(&name, &instruction)?.into())
    }

    pub fn remove_custom_view(&self, name: String) -> Result<(), AiError> {
        Ok(self.inner.remove_custom_view(&name)?)
    }

    /// Step one of a view; run it with [`Self::run`], then [`Self::save_view`].
    pub fn prepare_view(&self, path: String, spec: AiViewSpec) -> Result<Arc<AiPlan>, AiError> {
        let p = self.inner.prepare_view(&path, &spec.to_core()?)?;
        Ok(self.plan(p, None))
    }

    /// Writes the last answer of `plan` into `<Note>.views/<name>.md`;
    /// returns its path. The note itself is never changed.
    pub fn save_view(&self, plan: Arc<AiPlan>) -> Result<String, AiError> {
        let outcome = lock(&plan.outcome)
            .clone()
            .ok_or_else(|| AiError::Invalid {
                detail: "nothing to save yet".into(),
            })?;
        let p = lock(&plan.inner);
        Ok(self.inner.save_view(&p, &outcome)?)
    }

    /// The views saved next to the note, and which are out of date.
    pub fn views_of(&self, path: String) -> Result<Vec<AiSavedView>, AiError> {
        Ok(self
            .inner
            .views_of(&path)?
            .into_iter()
            .map(Into::into)
            .collect())
    }

    pub fn note_version(&self, path: String) -> Result<String, AiError> {
        Ok(self.inner.note_version(&path)?)
    }

    /// The sources of the note's views: the note, or a notebook's pages,
    /// or the file, then the web pages added to the views.
    pub fn note_sources(&self, path: String) -> Result<Vec<AiNoteSource>, AiError> {
        Ok(self
            .inner
            .note_sources(&path)?
            .into_iter()
            .map(Into::into)
            .collect())
    }

    /// "Add a web page" to the note's views: fetches the page once and keeps
    /// its readable text. Fails with `no-readable-part` for a page that is
    /// mostly script and with `network: …` when it could not be fetched.
    ///
    /// NEVER call it on the main thread: it blocks for up to 30 seconds.
    /// Call it from a background task (Swift `Task.detached`, Kotlin
    /// `Dispatchers.IO`), as for `saveWebNote`.
    ///
    /// Consent: only on the person's own request, when they typed or pasted
    /// the address under "Add a web page" in the note's sources and tapped
    /// Add (DOC-16 step 1). Never on the app's own initiative.
    pub fn add_web_source(&self, path: String, url: String) -> Result<AiNoteSource, AiError> {
        Ok(self
            .inner
            .add_web_source(&path, &url, &core::document::webnote::HttpFetcher)?
            .into())
    }

    /// Takes a web source off the note's views (to the trash).
    pub fn remove_source(&self, path: String, id: String) -> Result<(), AiError> {
        Ok(self.inner.remove_source(&path, &id)?)
    }

    /// The legend of a view and the numbers each of its lines cites. The legend is numbered
    /// 1, 2, 3… in the order the view first cites its sources, with no gaps; the numbers in
    /// the view's text are the same. Older views keep the numbers their links have.
    pub fn view_sources(&self, view_path: String) -> Result<AiViewSources, AiError> {
        Ok(self.inner.view_sources(&view_path)?.into())
    }

    /// "Copy to notes": the view, or `part` of it, as a callout. A Markdown
    /// note gets it at the end (one undo step) and this returns nothing; a
    /// notebook gets a text box on `page_id`, or on a new last page, and
    /// this returns where it went and what to redraw.
    pub fn copy_view_to_note(
        &self,
        view_path: String,
        target_path: String,
        page_id: Option<String>,
        part: Option<String>,
    ) -> Result<Option<AiViewCopy>, AiError> {
        // The page is saved here: one save at a time, as with InkPage.save.
        let _in_order = lock(&crate::ink::PAGE_SAVES);
        Ok(self
            .inner
            .copy_view_to_note(
                &view_path,
                &target_path,
                page_id.as_deref(),
                part.as_deref(),
            )?
            .map(|c| AiViewCopy {
                page_id: c.page_id,
                new_page: c.new_page,
                change: c.change.into(),
            }))
    }

    /// "Page 3 changed": the notebook pages added, changed or removed since
    /// the view was made; empty for other views and older ones.
    pub fn view_changes(&self, view_path: String) -> Result<Vec<AiViewChange>, AiError> {
        Ok(self
            .inner
            .view_changes(&view_path)?
            .into_iter()
            .map(|c| AiViewChange {
                page_id: c.page_id,
                page_number: c.page_number,
                kind: c.kind.as_str().to_owned(),
            })
            .collect())
    }

    pub fn views_settings(&self) -> AiViewsSettings {
        let s = self.inner.views_settings();
        AiViewsSettings {
            keep_up_to_date: s.keep_up_to_date,
            defaults: s.defaults,
        }
    }

    pub fn set_views_settings(&self, settings: AiViewsSettings) -> Result<(), AiError> {
        Ok(self.inner.set_views_settings(&ai::ViewsSettings {
            keep_up_to_date: settings.keep_up_to_date,
            defaults: settings.defaults,
        })?)
    }

    /// The deterministic test model for CI, as the local engine. It reads
    /// nothing from the network and needs no download.
    pub fn use_test_model(&self) -> Result<(), AiError> {
        Ok(self.inner.use_test_model()?)
    }
}

/// Whether open views should update by themselves now.
#[uniffi::export]
pub fn ai_views_should_update(keep: bool, words: u64, quiet_ms: u64, charging: bool) -> bool {
    ai::views::should_update(keep, words as usize, quiet_ms, charging)
}

/// "Copy to notes": the view, or a part of it, as a callout.
#[uniffi::export]
pub fn ai_view_callout(view_name: String, text: String) -> String {
    ai::views::view_callout(&view_name, &text)
}

/// The action items of a view, for "Make a task".
#[uniffi::export]
pub fn ai_view_action_items(view_text: String) -> Vec<String> {
    ai::views::action_items(&view_text)
}

// LRN-16: cards from a whole note, always a draft first.

/// A card in the draft list.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct AiCardDraft {
    pub cloze: bool,
    /// The question, or the cloze sentence with `{{gap}}`.
    pub question: String,
    pub answer: String,
    /// The link back: `Biology/Cells#Nucleus`.
    pub source: String,
    pub source_label: String,
    /// "Already in deck": unticked.
    pub already_in_deck: bool,
    /// Ticked in the draft list.
    pub keep: bool,
}

impl From<ai::CardDraft> for AiCardDraft {
    fn from(c: ai::CardDraft) -> Self {
        AiCardDraft {
            cloze: c.cloze,
            question: c.question,
            answer: c.answer,
            source: c.source,
            source_label: c.source_label,
            already_in_deck: c.already_in_deck,
            keep: c.keep,
        }
    }
}

impl From<AiCardDraft> for ai::CardDraft {
    fn from(c: AiCardDraft) -> Self {
        ai::CardDraft {
            cloze: c.cloze,
            question: c.question,
            answer: c.answer,
            source: c.source,
            source_label: c.source_label,
            already_in_deck: c.already_in_deck,
            keep: c.keep,
        }
    }
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct AiCardDrafts {
    pub cards: Vec<AiCardDraft>,
    /// Cards dropped because their answer is not in the note.
    pub dropped: u32,
}

/// `types`: `both`, `questions` or `cloze`.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct AiCardsSettings {
    pub per_thousand_words: u32,
    pub types: String,
}

#[uniffi::export]
impl AiAssistant {
    /// "Make cards from this note": step one. Run it, then `card_drafts`.
    pub fn prepare_cards(&self, path: String, key: Option<String>) -> Result<Arc<AiPlan>, AiError> {
        let p = self.inner.prepare_cards(&path, key)?;
        Ok(self.plan(p, None))
    }

    /// The draft list from the plan's last answer; `deck_file` marks
    /// cards already in that deck.
    pub fn card_drafts(
        &self,
        plan: Arc<AiPlan>,
        deck_file: Option<String>,
    ) -> Result<AiCardDrafts, AiError> {
        let outcome = lock(&plan.outcome)
            .clone()
            .ok_or_else(|| AiError::Invalid {
                detail: "nothing to read yet".into(),
            })?;
        let p = lock(&plan.inner);
        let d = self.inner.card_drafts(&p, &outcome, deck_file.as_deref())?;
        Ok(AiCardDrafts {
            cards: d.cards.into_iter().map(Into::into).collect(),
            dropped: d.dropped,
        })
    }

    /// "Keep": writes the ticked cards into the deck file; returns how
    /// many were added.
    pub fn keep_cards(
        &self,
        deck_file: String,
        deck_name: String,
        cards: Vec<AiCardDraft>,
    ) -> Result<u32, AiError> {
        let cards: Vec<ai::CardDraft> = cards.into_iter().map(Into::into).collect();
        Ok(self.inner.keep_cards(&deck_file, &deck_name, &cards)?)
    }

    /// True when ticked cards come from an encrypted note or a locked
    /// notebook and the deck is not encrypted: `keep_cards` refuses them,
    /// and the draft list offers "Keep in this deck anyway".
    pub fn cards_leave_encryption(&self, deck_file: String, cards: Vec<AiCardDraft>) -> bool {
        let cards: Vec<ai::CardDraft> = cards.into_iter().map(Into::into).collect();
        self.inner.cards_leave_encryption(&deck_file, &cards)
    }

    /// "Keep in this deck anyway", after the person chose it.
    pub fn keep_cards_from_private(
        &self,
        deck_file: String,
        deck_name: String,
        cards: Vec<AiCardDraft>,
    ) -> Result<u32, AiError> {
        let cards: Vec<ai::CardDraft> = cards.into_iter().map(Into::into).collect();
        Ok(self
            .inner
            .keep_cards_from_private(&deck_file, &deck_name, &cards)?)
    }

    pub fn cards_settings(&self) -> AiCardsSettings {
        let s = self.inner.cards_settings();
        AiCardsSettings {
            per_thousand_words: s.per_thousand_words,
            types: s.types.as_str().to_owned(),
        }
    }

    pub fn set_cards_settings(&self, settings: AiCardsSettings) -> Result<(), AiError> {
        let types = ai::CardTypes::parse(&settings.types).ok_or_else(|| AiError::Invalid {
            detail: "types is both, questions or cloze".into(),
        })?;
        Ok(self.inner.set_cards_settings(&ai::CardsSettings {
            per_thousand_words: settings.per_thousand_words,
            types,
        })?)
    }
}

// AUD-24 and AUD-25: asking about a selection and during a recording.

/// A line of the live transcript.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct AiTranscriptLine {
    pub start_ms: u64,
    pub end_ms: u64,
    pub text: String,
}

/// A question asked during a recording, kept in its `.vtt`.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct AiRecordingQuestion {
    pub question: String,
    pub answer: String,
    pub at_ms: Option<u64>,
}

#[uniffi::export]
impl AiAssistant {
    /// "Ask" on a selection (AUD-24): its recognized text and maths, and
    /// its picture (PNG or JPEG), which goes along only to an engine that
    /// reads pictures. The answer joins
    /// `chat`, so "Continue in Ask" carries on there.
    pub fn prepare_ask_selection(
        &self,
        chat: Arc<AiChat>,
        path: String,
        text: String,
        picture: Option<Vec<u8>>,
        question: String,
        key: Option<String>,
    ) -> Result<Arc<AiPlan>, AiError> {
        let conversation = lock(&chat.inner).clone();
        let p = self.inner.prepare_ask_selection(
            &conversation,
            &path,
            &text,
            picture,
            &question,
            key,
        )?;
        Ok(self.plan(p, Some(chat)))
    }

    /// "Ask" during a recording (AUD-25): from the transcript so far and
    /// the note.
    pub fn prepare_ask_recording(
        &self,
        chat: Arc<AiChat>,
        note_path: String,
        recording: String,
        lines: Vec<AiTranscriptLine>,
        question: String,
        key: Option<String>,
    ) -> Result<Arc<AiPlan>, AiError> {
        let conversation = lock(&chat.inner).clone();
        let lines: Vec<ai::live::TranscriptLine> = lines
            .into_iter()
            .map(|l| ai::live::TranscriptLine {
                start_ms: l.start_ms,
                end_ms: l.end_ms,
                text: l.text,
            })
            .collect();
        let p = self.inner.prepare_ask_recording(
            &conversation,
            &note_path,
            &recording,
            &lines,
            &question,
            key,
        )?;
        Ok(self.plan(p, Some(chat)))
    }

    /// "Ask" during a recording from the live transcript the core keeps
    /// while recording; fails with `NotAvailable` when it is off.
    pub fn prepare_ask_live(
        &self,
        chat: Arc<AiChat>,
        note_path: String,
        recording: String,
        question: String,
        key: Option<String>,
    ) -> Result<Arc<AiPlan>, AiError> {
        let conversation = lock(&chat.inner).clone();
        let p =
            self.inner
                .prepare_ask_live(&conversation, &note_path, &recording, &question, key)?;
        Ok(self.plan(p, Some(chat)))
    }

    /// The moment the plan's last answer refers to, to play from there.
    pub fn answer_time(&self, plan: Arc<AiPlan>) -> Option<u64> {
        lock(&plan.outcome).as_ref().and_then(ai::live::answer_time)
    }

    /// Keeps the recording's questions in its transcript file.
    pub fn save_recording_questions(
        &self,
        transcript_path: String,
        questions: Vec<AiRecordingQuestion>,
    ) -> Result<(), AiError> {
        let qs: Vec<ai::live::RecordingQuestion> = questions
            .into_iter()
            .map(|q| ai::live::RecordingQuestion {
                question: q.question,
                answer: q.answer,
                at_ms: q.at_ms,
            })
            .collect();
        Ok(self.inner.save_recording_questions(&transcript_path, &qs)?)
    }

    pub fn recording_questions(&self, transcript_path: String) -> Vec<AiRecordingQuestion> {
        self.inner
            .recording_questions(&transcript_path)
            .into_iter()
            .map(|q| AiRecordingQuestion {
                question: q.question,
                answer: q.answer,
                at_ms: q.at_ms,
            })
            .collect()
    }
}

// AUD-26: listen to a note. Reading aloud is not an AI feature; only
// "Listen as a conversation" needs the switch.

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct AiUtterance {
    pub text: String,
    /// `ar`, `nl`, `en`, or empty for the note's language.
    pub lang: String,
    /// 0 or 1: the voice in a conversation.
    pub speaker: u8,
    pub heading: bool,
}

impl From<ai::listen::Utterance> for AiUtterance {
    fn from(u: ai::listen::Utterance) -> Self {
        AiUtterance {
            text: u.text,
            lang: u.lang,
            speaker: u.speaker,
            heading: u.heading,
        }
    }
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct AiVoice {
    pub id: String,
    pub lang: String,
    pub quality: u32,
}

fn voices_of(v: Vec<AiVoice>) -> Vec<ai::listen::Voice> {
    v.into_iter()
        .map(|v| ai::listen::Voice {
            id: v.id,
            lang: v.lang,
            quality: v.quality,
        })
        .collect()
}

#[uniffi::export]
impl AiAssistant {
    /// What "Listen" reads for a note, notebook or PDF.
    pub fn listen_script(&self, path: String) -> Result<Vec<AiUtterance>, AiError> {
        Ok(self
            .inner
            .listen_script(&path)?
            .into_iter()
            .map(Into::into)
            .collect())
    }

    /// "Listen as a conversation": step one; run it, then
    /// `conversation_script`.
    pub fn prepare_listen_conversation(
        &self,
        path: String,
        key: Option<String>,
    ) -> Result<Arc<AiPlan>, AiError> {
        Ok(self.plan(self.inner.prepare_listen_conversation(&path, key)?, None))
    }

    pub fn conversation_script(&self, plan: Arc<AiPlan>, note_lang: String) -> Vec<AiUtterance> {
        lock(&plan.outcome)
            .as_ref()
            .map(|o| self.inner.conversation_script(o, &note_lang))
            .unwrap_or_default()
            .into_iter()
            .map(Into::into)
            .collect()
    }
}

/// The script of a Markdown text (a view, a summary).
#[uniffi::export]
pub fn ai_listen_script_of(markdown: String, note_lang: String) -> Vec<AiUtterance> {
    ai::listen::script(&markdown, &note_lang)
        .into_iter()
        .map(Into::into)
        .collect()
}

/// The voice for `lang`: the chosen one, else the best of this device;
/// `None` when none is installed (say so, link to the voice settings).
#[uniffi::export]
pub fn ai_pick_voice(
    lang: String,
    voices: Vec<AiVoice>,
    chosen: Option<String>,
    region: String,
) -> Option<String> {
    ai::listen::pick_voice(&lang, &voices_of(voices), chosen.as_deref(), &region)
}

/// Two voices for a conversation (the same one twice when there is one).
#[uniffi::export]
pub fn ai_conversation_voices(lang: String, voices: Vec<AiVoice>, region: String) -> Vec<String> {
    ai::listen::conversation_voices(&lang, &voices_of(voices), &region)
        .map(|(a, b)| vec![a, b])
        .unwrap_or_default()
}

/// LaTeX read as words, for `en`, `nl` or `ar`.
#[uniffi::export]
pub fn ai_latex_words(latex: String, lang: String) -> String {
    ai::listen::latex_words(&latex, &lang)
}

/// Voice and speed per language (device data, never synced).
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct ListenSettings {
    /// Language (`nl`) to voice id.
    pub voices: std::collections::HashMap<String, String>,
    /// Language to speed, 0.5 to 2.0.
    pub speeds: std::collections::HashMap<String, f32>,
}

#[uniffi::export]
impl InkLibrary {
    pub fn listen_settings(&self) -> ListenSettings {
        let s = self.inner.listen_settings();
        ListenSettings {
            voices: s.voices.into_iter().collect(),
            speeds: s.speeds.into_iter().collect(),
        }
    }

    pub fn set_listen_settings(&self, settings: ListenSettings) -> Result<(), AiError> {
        self.inner
            .set_listen_settings(&ai::listen::ListenSettings {
                voices: settings.voices.into_iter().collect(),
                speeds: settings.speeds.into_iter().collect(),
            })
            .map_err(|e| AiError::Library {
                detail: e.to_string(),
            })
    }
}

// AUD-23 step 4: "Keep views up to date".

#[uniffi::export]
impl AiAssistant {
    /// Updates the note's out-of-date views when "Keep views up to date"
    /// is on, the note has been quiet for `quiet_ms` (a minute) and, for a
    /// note over 20,000 words, the device is charging. Blocking: call it in
    /// the background. Returns how many views were updated.
    pub fn update_stale_views(
        &self,
        path: String,
        quiet_ms: u64,
        charging: bool,
        cancel: Arc<AiCancel>,
    ) -> Result<u32, AiError> {
        Ok(self
            .inner
            .update_stale_views(&path, quiet_ms, charging, &cancel.inner)?)
    }
}
