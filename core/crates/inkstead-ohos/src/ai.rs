// SPDX-License-Identifier: GPL-3.0-or-later

//! Summaries, questions, consent and the AI log (AUD-15 to AUD-17,
//! AUD-20) for ArkTS. The same flow as the UniFFI bindings: prepare a
//! plan, show the consent sheet from it, run it. Requests that wait for
//! an engine return Promises and run on a worker thread; streamed text
//! reaches `onText` on the JS thread.
//!
//! Enum values are strings with the core's names (`openai-compatible`,
//! `key-points`). Failures throw an `Error` whose message is
//! `<kind>|<detail>`, with `kind` one of `notAvailable`, `http`,
//! `network`, `blocked`, `noConsent`, `noText`, `badResponse`, `invalid`,
//! `library`; for `http` the detail starts with the status.

use std::sync::{Arc, Mutex};

use inkstead_core::ai::{self, ask, config, exclude, index, plan};
use napi_derive_ohos::napi;
use napi_ohos::bindgen_prelude::AsyncTask;
use napi_ohos::threadsafe_function::{ThreadsafeFunction, ThreadsafeFunctionCallMode};
use napi_ohos::{Env, Error, Result, Status, Task};

use crate::InkLibrary;
use crate::ink::{Rect, lock};

fn ai_error(e: ai::AiError) -> Error {
    let kind = match &e {
        ai::AiError::NotAvailable(_) => "notAvailable",
        ai::AiError::Http { .. } => "http",
        ai::AiError::Network(_) => "network",
        ai::AiError::Blocked(_) => "blocked",
        ai::AiError::NoConsent => "noConsent",
        ai::AiError::NoText(_) => "noText",
        ai::AiError::BadResponse(_) => "badResponse",
        ai::AiError::Invalid(_) => "invalid",
        ai::AiError::Library(_) => "library",
    };
    Error::from_reason(format!("{kind}|{e}"))
}

fn ai_result<T>(r: std::result::Result<T, ai::AiError>) -> Result<T> {
    r.map_err(ai_error)
}

fn invalid(what: &str) -> Error {
    Error::from_reason(format!("invalid|{what}"))
}

fn feature_of(s: &str) -> Result<config::Feature> {
    config::Feature::parse(s).ok_or_else(|| invalid("unknown feature"))
}

/// The engine settings as they sync: `engine` is `local`, `system`,
/// `openai-compatible`, `own-server` or `off`; `adapter` is empty,
/// `anthropic` or a custom adapter.
#[napi(object)]
pub struct AiEngineConfig {
    pub engine: String,
    pub name: String,
    pub base_url: String,
    pub model: String,
    pub adapter: String,
    /// The model reads pictures (AUD-24); false when missing.
    pub pictures: Option<bool>,
}

impl From<config::EngineConfig> for AiEngineConfig {
    fn from(c: config::EngineConfig) -> Self {
        AiEngineConfig {
            engine: c.engine.as_str().to_owned(),
            name: c.name,
            base_url: c.base_url,
            model: c.model,
            adapter: c.adapter,
            pictures: Some(c.pictures),
        }
    }
}

impl AiEngineConfig {
    fn to_core(&self) -> Result<config::EngineConfig> {
        Ok(config::EngineConfig {
            engine: config::EngineKind::parse(&self.engine)
                .ok_or_else(|| invalid("unknown engine"))?,
            name: self.name.clone(),
            base_url: self.base_url.clone(),
            model: self.model.clone(),
            adapter: self.adapter.clone(),
            pictures: self.pictures.unwrap_or(false),
        })
    }
}

/// `ai.settings`: `consent` is `request`, `session` or `note`;
/// `summaryFormat` `short`, `key-points`, `detailed` or `action-items`;
/// `summaryLanguage` `source`, `nl`, `en` or `ar`; `askScope` `note`,
/// `folder` or `library`.
#[napi(object)]
pub struct AiSettings {
    pub consent: String,
    pub temperature: f64,
    pub context_tokens: u32,
    pub summary_format: String,
    pub summary_language: String,
    pub show_source_refs: bool,
    pub ask_scope: String,
    pub ask_chunks: u32,
    pub save_chats: bool,
    pub log_content: bool,
    pub log_days: u32,
    pub private_local: bool,
}

impl From<config::AiSettings> for AiSettings {
    fn from(s: config::AiSettings) -> Self {
        AiSettings {
            consent: s.consent.as_str().to_owned(),
            temperature: f64::from(s.temperature),
            context_tokens: s.context_tokens,
            summary_format: s.summary_format.as_str().to_owned(),
            summary_language: s.summary_language,
            show_source_refs: s.show_source_refs,
            ask_scope: s.ask_scope.as_str().to_owned(),
            ask_chunks: s.ask_chunks,
            save_chats: s.save_chats,
            log_content: s.log_content,
            log_days: s.log_days,
            private_local: s.private_local,
        }
    }
}

impl AiSettings {
    fn to_core(&self) -> Result<config::AiSettings> {
        Ok(config::AiSettings {
            consent: config::ConsentMode::parse(&self.consent)
                .ok_or_else(|| invalid("consent is request, session or note"))?,
            temperature: self.temperature as f32,
            context_tokens: self.context_tokens,
            summary_format: config::SummaryFormat::parse(&self.summary_format)
                .ok_or_else(|| invalid("unknown summary format"))?,
            summary_language: self.summary_language.clone(),
            show_source_refs: self.show_source_refs,
            ask_scope: config::AskScope::parse(&self.ask_scope)
                .ok_or_else(|| invalid("scope is note, folder or library"))?,
            ask_chunks: self.ask_chunks,
            save_chats: self.save_chats,
            log_content: self.log_content,
            log_days: self.log_days,
            private_local: self.private_local,
        })
    }
}

#[napi(object)]
pub struct AiExcludeRules {
    pub tags: Vec<String>,
    pub folders: Vec<String>,
}

#[napi(object)]
pub struct AiAdapterInfo {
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

/// What an engine is; `external` means text leaves the device.
#[napi(object)]
pub struct AiEngineInfo {
    pub engine: String,
    pub name: String,
    pub base_url: String,
    pub model: String,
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

/// Where a passage is. `kind` is `line` (`line`, `heading`), `page` (a
/// handwritten page: `pageId`, `page`, `rect` in pt), `docPage` (a PDF or
/// picture page: `page`, `rect`), `time` (`recording`, `atMs`) or
/// `selection`. `link` is the Markdown link target that opens the spot.
#[napi(object)]
pub struct AiAnchor {
    pub kind: String,
    pub line: u32,
    pub heading: Option<String>,
    pub page_id: Option<String>,
    pub page: u32,
    pub rect: Option<Rect>,
    pub recording: Option<String>,
    pub at_ms: i64,
    pub link: String,
}

fn rect_of(b: Option<[f64; 4]>) -> Option<Rect> {
    b.map(|b| Rect {
        x: b[0],
        y: b[1],
        width: b[2] - b[0],
        height: b[3] - b[1],
    })
}

fn anchor_of(a: &ai::Anchor, path: &str) -> AiAnchor {
    let mut out = AiAnchor {
        kind: "selection".into(),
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
            out.kind = "line".into();
            out.line = *line;
            out.heading = heading.clone();
        }
        ai::Anchor::Page {
            page_id,
            index,
            bbox,
        } => {
            out.kind = "page".into();
            out.page_id = Some(page_id.clone());
            out.page = *index;
            out.rect = rect_of(*bbox);
        }
        ai::Anchor::DocPage { page, bbox } => {
            out.kind = "docPage".into();
            out.page = *page;
            out.rect = rect_of(*bbox);
        }
        ai::Anchor::Time { recording, ms } => {
            out.kind = "time".into();
            out.recording = Some(recording.clone());
            out.at_ms = *ms;
        }
        ai::Anchor::Selection => {}
    }
    out
}

/// A passage of a plan or a source of an answer. `kind` is `note`,
/// `handwriting`, `pdf`, `ocr`, `transcript` or `selection`; `n` is the
/// number the answer cites.
#[napi(object)]
pub struct AiPassage {
    pub id: String,
    pub n: u32,
    pub path: String,
    pub kind: String,
    pub anchor: AiAnchor,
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
        kind: p.kind.as_str().to_owned(),
        anchor: anchor_of(&p.anchor, &p.path),
        label: p.label.clone(),
        text: p.text.clone(),
        tokens: p.tokens,
        included: p.included,
    }
}

/// `kind`: `shortText`, `keywordsOnly`, `excluded` (`count` items stay on
/// the device) or `inParts` (`count` parts).
#[napi(object)]
pub struct AiNotice {
    pub kind: String,
    pub count: u32,
}

#[napi(object)]
pub struct AiExcludedItem {
    pub path: String,
    pub tag: Option<String>,
    pub folder: Option<String>,
}

/// One line of an answer: `style` is `paragraph`, `heading`, `bullet` or
/// `task`; show `refs` as small numbers after it.
#[napi(object)]
pub struct AiPart {
    pub text: String,
    pub style: String,
    pub refs: Vec<u32>,
}

/// `finish` is `done`, `stopped` or `interrupted`.
#[napi(object)]
pub struct AiOutcome {
    pub text: String,
    pub parts: Vec<AiPart>,
    pub sources: Vec<AiPassage>,
    pub dropped_refs: u32,
    pub not_found: bool,
    pub no_source: bool,
    pub finish: String,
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
                    plan::PartStyle::Paragraph => "paragraph",
                    plan::PartStyle::Heading => "heading",
                    plan::PartStyle::Bullet => "bullet",
                    plan::PartStyle::Task => "task",
                }
                .into(),
                refs: p.refs.clone(),
            })
            .collect(),
        sources: o.sources.iter().map(passage_of).collect(),
        dropped_refs: o.dropped_refs,
        not_found: o.not_found,
        no_source: o.warning == Some(plan::Warning::NoSource),
        finish: match o.finish {
            ai::Finish::Done => "done",
            ai::Finish::Stopped => "stopped",
            ai::Finish::Interrupted => "interrupted",
        }
        .into(),
        tokens_in: o.tokens_in,
        tokens_out: o.tokens_out,
        engine: o.engine.clone().into(),
    }
}

/// One line of the AI log; `status` is `200`, `401`, `incomplete` or
/// `stopped`.
#[napi(object)]
pub struct AiLogEntry {
    pub time: String,
    pub time_ms: i64,
    pub connection: String,
    pub url: String,
    pub feature: String,
    pub tokens_in: Option<u32>,
    pub tokens_out: Option<u32>,
    pub audio_seconds: Option<u32>,
    pub bytes: Option<i64>,
    pub sources: Vec<String>,
    pub status: String,
    pub model: Option<String>,
    pub content: Option<String>,
}

#[napi(object)]
pub struct AiIndexReport {
    pub updated: u32,
    pub removed: u32,
    pub chunks: u32,
    pub vectors: u32,
}

#[napi(object)]
pub struct AiTurn {
    pub question: String,
    pub outcome: AiOutcome,
}

/// `(text) => void`, called on the JS thread.
type TextFn = ThreadsafeFunction<String, (), String, Status, false, true>;

/// The AI features of one library on this device. Keep one per open
/// library.
#[napi]
pub struct AiAssistant {
    inner: Arc<ai::Assistant>,
}

#[napi]
impl InkLibrary {
    #[napi]
    pub fn ai_assistant(&self) -> AiAssistant {
        AiAssistant {
            inner: Arc::new(ai::Assistant::new(Arc::clone(&self.inner))),
        }
    }
}

/// A chat; earlier questions are the context of a follow-up.
#[napi]
pub struct AiChat {
    ai: Arc<ai::Assistant>,
    inner: Arc<Mutex<ask::Conversation>>,
}

/// A prepared request: what the consent sheet shows. `run` sends it.
#[napi]
pub struct AiPlan {
    ai: Arc<ai::Assistant>,
    inner: Arc<Mutex<plan::Plan>>,
    chat: Option<Arc<Mutex<ask::Conversation>>>,
    outcome: Arc<Mutex<Option<plan::Outcome>>>,
    cancel: ai::Cancel,
}

fn wrap_plan(
    ai: &Arc<ai::Assistant>,
    p: plan::Plan,
    chat: Option<Arc<Mutex<ask::Conversation>>>,
) -> AiPlan {
    AiPlan {
        ai: Arc::clone(ai),
        inner: Arc::new(Mutex::new(p)),
        chat,
        outcome: Arc::default(),
        cancel: ai::Cancel::new(),
    }
}

/// Prepares a question on a worker thread.
pub struct AiPrepareTask {
    ai: Arc<ai::Assistant>,
    chat: Arc<Mutex<ask::Conversation>>,
    question: String,
    scope: index::Scope,
    key: Option<String>,
}

impl Task for AiPrepareTask {
    type Output = plan::Plan;
    type JsValue = AiPlan;

    fn compute(&mut self) -> Result<Self::Output> {
        let conversation = lock(&self.chat).clone();
        ai_result(
            self.ai
                .prepare_ask(&conversation, &self.question, &self.scope, self.key.take()),
        )
    }

    fn resolve(&mut self, _env: Env, output: Self::Output) -> Result<Self::JsValue> {
        Ok(wrap_plan(&self.ai, output, Some(Arc::clone(&self.chat))))
    }
}

/// Runs a plan on a worker thread.
pub struct AiRunTask {
    ai: Arc<ai::Assistant>,
    plan: Arc<Mutex<plan::Plan>>,
    chat: Option<Arc<Mutex<ask::Conversation>>>,
    outcome: Arc<Mutex<Option<plan::Outcome>>>,
    decision: ai::Decision,
    on_text: Option<Arc<TextFn>>,
    cancel: ai::Cancel,
}

impl Task for AiRunTask {
    type Output = plan::Outcome;
    type JsValue = AiOutcome;

    fn compute(&mut self) -> Result<Self::Output> {
        let p = lock(&self.plan);
        let on_text_fn = self.on_text.clone();
        let mut on_text = |s: &str| {
            if let Some(f) = &on_text_fn {
                f.call(s.to_owned(), ThreadsafeFunctionCallMode::NonBlocking);
            }
        };
        let out = ai_result(self.ai.run(
            &p,
            self.decision,
            &mut on_text,
            &mut |_, _| {},
            &self.cancel,
        ))?;
        if let (Some(chat), Some(question)) = (&self.chat, p.question()) {
            lock(chat).push(question, out.clone());
        }
        *lock(&self.outcome) = Some(out.clone());
        Ok(out)
    }

    fn resolve(&mut self, _env: Env, output: Self::Output) -> Result<Self::JsValue> {
        Ok(outcome_of(&output))
    }
}

fn big(v: u64) -> i64 {
    i64::try_from(v).unwrap_or(i64::MAX)
}

fn bytes_of(v: i64) -> u64 {
    u64::try_from(v).unwrap_or(0)
}

/// A local model for answers or vectors (AUD-15), from the signed model
/// list. `kind` is `llm` (answers) or `embed` (search by meaning);
/// `class` is `small`, `standard`, `large` or empty.
#[napi(object)]
pub struct AiLocalModel {
    pub id: String,
    pub kind: String,
    pub class: String,
    pub version: String,
    /// Download size in bytes.
    pub size: i64,
    pub license: String,
    pub languages: Vec<String>,
    pub min_ram_mb: i64,
    pub installed: bool,
    /// In the model list, so it can be downloaded.
    pub downloadable: bool,
    pub fits: bool,
    /// The catalog default for this device.
    pub recommended: bool,
    pub newer_version: Option<String>,
}

fn local_model_of(m: ai::LocalModel) -> AiLocalModel {
    let man = m.manifest.as_ref();
    AiLocalModel {
        kind: m.kind.as_str().to_owned(),
        class: m.class.map(|c| c.as_str().to_owned()).unwrap_or_default(),
        version: man
            .map(|x| x.version.clone())
            .or_else(|| m.installed.as_ref().map(|i| i.version.clone()))
            .unwrap_or_default(),
        size: big(man
            .map(|x| x.size)
            .or_else(|| m.installed.as_ref().map(|i| i.size))
            .unwrap_or(0)),
        license: man.map(|x| x.license.clone()).unwrap_or_default(),
        languages: man.map(|x| x.languages.clone()).unwrap_or_default(),
        min_ram_mb: big(man.map_or(0, |x| x.min_ram_mb)),
        installed: m.installed.is_some(),
        downloadable: man.is_some(),
        fits: m.fits,
        recommended: m.recommended,
        newer_version: m.newer_version,
        id: m.id,
    }
}

/// What `loadLocalModels` did: `runtime` is false when the core has no
/// llama.cpp; `chat` and `embed` are the models in use.
#[napi(object)]
pub struct AiLocalStatus {
    pub runtime: bool,
    pub chat: Option<String>,
    pub embed: Option<String>,
    pub error: Option<String>,
}

/// Loads the local models on a worker thread.
pub struct AiLocalTask {
    ai: Arc<ai::Assistant>,
    ram_bytes: u64,
}

impl Task for AiLocalTask {
    type Output = ai::LocalStatus;
    type JsValue = AiLocalStatus;

    fn compute(&mut self) -> Result<Self::Output> {
        Ok(self.ai.load_local_models(self.ram_bytes))
    }

    fn resolve(&mut self, _env: Env, s: Self::Output) -> Result<Self::JsValue> {
        Ok(AiLocalStatus {
            runtime: s.runtime,
            chat: s.chat,
            embed: s.embed,
            error: s.error,
        })
    }
}

/// A blocking call that gives a number (a size, a list version) on a
/// worker thread.
pub struct AiNumberTask(Option<Box<dyn FnOnce() -> std::result::Result<u64, ai::AiError> + Send>>);

impl Task for AiNumberTask {
    type Output = u64;
    type JsValue = i64;

    fn compute(&mut self) -> Result<Self::Output> {
        let run = self.0.take().ok_or_else(|| invalid("already run"))?;
        ai_result(run())
    }

    fn resolve(&mut self, _env: Env, output: Self::Output) -> Result<Self::JsValue> {
        Ok(big(output))
    }
}

/// Runs a blocking call that gives text on a worker thread.
pub struct AiTextTask(Option<Box<dyn FnOnce() -> std::result::Result<String, ai::AiError> + Send>>);

impl Task for AiTextTask {
    type Output = String;
    type JsValue = String;

    fn compute(&mut self) -> Result<Self::Output> {
        let run = self.0.take().ok_or_else(|| invalid("already run"))?;
        ai_result(run())
    }

    fn resolve(&mut self, _env: Env, output: Self::Output) -> Result<Self::JsValue> {
        Ok(output)
    }
}

/// Updates the question index on a worker thread.
pub struct AiIndexTask {
    ai: Arc<ai::Assistant>,
    cancel: ai::Cancel,
}

impl Task for AiIndexTask {
    type Output = ai::index::IndexReport;
    type JsValue = AiIndexReport;

    fn compute(&mut self) -> Result<Self::Output> {
        ai_result(self.ai.update_index(&self.cancel))
    }

    fn resolve(&mut self, _env: Env, r: Self::Output) -> Result<Self::JsValue> {
        Ok(AiIndexReport {
            updated: r.updated,
            removed: r.removed,
            chunks: r.chunks,
            vectors: r.vectors,
        })
    }
}

fn scope_of(scope: &str, path: String) -> Result<index::Scope> {
    Ok(match scope {
        "note" => index::Scope::Item(path),
        "folder" => index::Scope::Folder(path),
        "library" => index::Scope::Library,
        _ => return Err(invalid("scope is note, folder or library")),
    })
}

#[napi]
impl AiAssistant {
    #[napi]
    pub fn settings(&self) -> AiSettings {
        self.inner.settings().into()
    }

    #[napi]
    pub fn set_settings(&self, settings: AiSettings) -> Result<()> {
        ai_result(self.inner.set_settings(&settings.to_core()?))
    }

    /// The engine of `feature` (`summarize`, `ask`, `quiz`, `transcribe`),
    /// or the shared one for `null`.
    #[napi]
    pub fn engine_config(&self, feature: Option<String>) -> Result<AiEngineConfig> {
        let feature = feature.as_deref().map(feature_of).transpose()?;
        Ok(self.inner.engine_config(feature).into())
    }

    #[napi]
    pub fn has_own_engine(&self, feature: String) -> Result<bool> {
        Ok(self.inner.has_own_engine(feature_of(&feature)?))
    }

    /// Sets the shared engine (`feature` `null`) or a feature's own one;
    /// `config` `null` makes the feature use the shared one again.
    #[napi]
    pub fn set_engine_config(
        &self,
        feature: Option<String>,
        config: Option<AiEngineConfig>,
    ) -> Result<()> {
        let feature = feature.as_deref().map(feature_of).transpose()?;
        let cfg = config.map(|c| c.to_core()).transpose()?;
        ai_result(self.inner.set_engine_config(feature, cfg.as_ref()))
    }

    /// Where the key of `config` lives in the Asset Store.
    #[napi]
    pub fn key_id(&self, config: AiEngineConfig) -> Result<String> {
        Ok(config.to_core()?.key_id())
    }

    #[napi]
    pub fn adapters(&self) -> Vec<AiAdapterInfo> {
        self.inner.adapters().iter().map(adapter_info).collect()
    }

    #[napi]
    pub fn set_custom_adapter(&self, json: String) -> Result<AiAdapterInfo> {
        ai_result(self.inner.set_custom_adapter(&json)).map(|a| adapter_info(&a))
    }

    #[napi]
    pub fn remove_custom_adapter(&self, name: String) -> Result<()> {
        ai_result(self.inner.remove_custom_adapter(&name))
    }

    #[napi]
    pub fn exclude_rules(&self) -> AiExcludeRules {
        let r = self.inner.exclude_rules();
        AiExcludeRules {
            tags: r.tags,
            folders: r.folders,
        }
    }

    #[napi]
    pub fn set_exclude_rules(&self, rules: AiExcludeRules) -> Result<()> {
        ai_result(self.inner.set_exclude_rules(&exclude::ExcludeRules {
            tags: rules.tags,
            folders: rules.folders,
        }))
    }

    /// The managed setting: `false` refuses external engines.
    #[napi]
    pub fn set_external_allowed(&self, allowed: bool) {
        self.inner.set_external_allowed(allowed);
    }

    #[napi]
    pub fn external_allowed(&self) -> bool {
        self.inner.external_allowed()
    }

    /// A local model is loaded (see `loadLocalModels`). No system model
    /// on HarmonyOS.
    #[napi]
    pub fn local_available(&self) -> bool {
        self.inner.local_available()
    }

    /// The local models in the model list and those installed, for a
    /// device with `ramBytes` of memory (0 when unknown).
    #[napi]
    pub fn local_models(&self, ram_bytes: i64) -> Vec<AiLocalModel> {
        self.inner
            .library()
            .local_models(bytes_of(ram_bytes))
            .into_iter()
            .map(local_model_of)
            .collect()
    }

    /// Fetches the signed model list (shared with the speech models);
    /// resolves to its version.
    #[napi(ts_return_type = "Promise<number>")]
    pub fn refresh_model_list(&self, base_url: Option<String>) -> AsyncTask<AiNumberTask> {
        let ai = Arc::clone(&self.inner);
        AsyncTask::new(AiNumberTask(Some(Box::new(move || {
            ai.library()
                .refresh_speech_manifest(base_url.as_deref())
                .map_err(ai::AiError::from)
        }))))
    }

    /// Downloads, checks and installs a local model; resolves to its size.
    /// Call `loadLocalModels` after it.
    #[napi(ts_return_type = "Promise<number>")]
    pub fn download_local_model(
        &self,
        id: String,
        ram_bytes: i64,
        base_url: Option<String>,
    ) -> AsyncTask<AiNumberTask> {
        let ai = Arc::clone(&self.inner);
        AsyncTask::new(AiNumberTask(Some(Box::new(move || {
            ai.library()
                .download_local_model(&id, bytes_of(ram_bytes), base_url.as_deref())
                .map(|i| i.size)
                .map_err(ai::AiError::from)
        }))))
    }

    #[napi]
    pub fn local_model_download(&self, id: String) -> Option<crate::ModelDownload> {
        self.inner
            .library()
            .local_model_download(&id)
            .map(crate::speech::model_download)
    }

    #[napi]
    pub fn stop_local_model_download(&self, id: String) {
        self.inner.library().stop_local_model_download(&id);
    }

    #[napi]
    pub fn delete_local_model(&self, id: String) -> Result<()> {
        ai_result(
            self.inner
                .library()
                .delete_local_model(&id)
                .map_err(ai::AiError::from),
        )
    }

    /// Loads the installed local models into llama.cpp: the picked (else
    /// the default) answer model and an embedding model. Call at start
    /// and after a download or deletion.
    #[napi(ts_return_type = "Promise<AiLocalStatus>")]
    pub fn load_local_models(&self, ram_bytes: i64) -> AsyncTask<AiLocalTask> {
        AsyncTask::new(AiLocalTask {
            ai: Arc::clone(&self.inner),
            ram_bytes: bytes_of(ram_bytes),
        })
    }

    /// Frees the local models, for example on a memory warning.
    #[napi]
    pub fn unload_local_models(&self) {
        self.inner.unload_local_models();
    }

    /// Call when the app goes to the background.
    #[napi]
    pub fn app_backgrounded(&self) {
        self.inner.app_backgrounded();
    }

    /// "Test connection": resolves with the answer to "Reply with OK".
    #[napi(ts_return_type = "Promise<string>")]
    pub fn test_connection(
        &self,
        config: AiEngineConfig,
        key: Option<String>,
    ) -> Result<AsyncTask<AiTextTask>> {
        let cfg = config.to_core()?;
        let ai = Arc::clone(&self.inner);
        Ok(AsyncTask::new(AiTextTask(Some(Box::new(move || {
            ai.test_connection(&cfg, key)
        })))))
    }

    /// "Summarize" a note, notebook, PDF or picture; `pageFrom` and
    /// `pageTo` (from 0) limit it to a chapter; `format` `null` uses the
    /// setting.
    #[napi]
    pub fn prepare_summary(
        &self,
        path: String,
        page_from: Option<u32>,
        page_to: Option<u32>,
        format: Option<String>,
        key: Option<String>,
    ) -> Result<AiPlan> {
        let pages = match (page_from, page_to) {
            (Some(a), Some(b)) => Some((a.min(b), a.max(b))),
            (Some(a), None) => Some((a, u32::MAX)),
            (None, Some(b)) => Some((0, b)),
            (None, None) => None,
        };
        let format = format
            .as_deref()
            .map(|f| config::SummaryFormat::parse(f).ok_or_else(|| invalid("unknown format")))
            .transpose()?;
        let target = plan::SummaryTarget::Item { path, pages };
        let p = ai_result(self.inner.prepare_summary(&target, format, key))?;
        Ok(wrap_plan(&self.inner, p, None))
    }

    /// Quiz questions from a note (LRN-08); save them with
    /// `saveQuizDraft` on the plan after running it.
    #[napi]
    pub fn prepare_quiz(&self, path: String, count: u32, key: Option<String>) -> Result<AiPlan> {
        let p = ai_result(self.inner.prepare_quiz(&path, count, key))?;
        Ok(wrap_plan(&self.inner, p, None))
    }

    /// "Summarize" on a selection.
    #[napi]
    pub fn prepare_summary_of_selection(
        &self,
        path: String,
        text: String,
        format: Option<String>,
        key: Option<String>,
    ) -> Result<AiPlan> {
        let format = format
            .as_deref()
            .map(|f| config::SummaryFormat::parse(f).ok_or_else(|| invalid("unknown format")))
            .transpose()?;
        let target = plan::SummaryTarget::Selection { path, text };
        let p = ai_result(self.inner.prepare_summary(&target, format, key))?;
        Ok(wrap_plan(&self.inner, p, None))
    }

    #[napi]
    pub fn new_chat(&self) -> AiChat {
        AiChat {
            ai: Arc::clone(&self.inner),
            inner: Arc::default(),
        }
    }

    /// The AI log of this device, newest first.
    #[napi]
    pub fn log_entries(&self) -> Vec<AiLogEntry> {
        self.inner
            .log_entries()
            .into_iter()
            .map(|e| AiLogEntry {
                time_ms: e.time_ms().unwrap_or(0),
                status: e.status_text(),
                time: e.t,
                connection: e.conn,
                url: e.url,
                feature: e.feature,
                tokens_in: e.tokens_in,
                tokens_out: e.tokens_out,
                audio_seconds: e.audio_sec,
                bytes: e.bytes.map(|b| i64::try_from(b).unwrap_or(i64::MAX)),
                sources: e.sources,
                model: e.model,
                content: e.content,
            })
            .collect()
    }

    #[napi]
    pub fn clear_log(&self) -> Result<()> {
        ai_result(self.inner.clear_log())
    }

    #[napi]
    pub fn log_download(&self, url: String, bytes: i64, status: u32) -> Result<()> {
        ai_result(self.inner.log_download(
            &url,
            u64::try_from(bytes).unwrap_or(0),
            u16::try_from(status).unwrap_or(0),
        ))
    }

    /// Updates the question index in the background.
    #[napi(ts_return_type = "Promise<AiIndexReport>")]
    pub fn update_index(&self) -> AsyncTask<AiIndexTask> {
        AsyncTask::new(AiIndexTask {
            ai: Arc::clone(&self.inner),
            cancel: ai::Cancel::new(),
        })
    }
}

#[napi]
impl AiChat {
    /// "Ask": finds the passages for `question` in the note, folder
    /// (`path`) or library (`scope` `note`, `folder`, `library`).
    #[napi(ts_return_type = "Promise<AiPlan>")]
    pub fn prepare(
        &self,
        question: String,
        scope: String,
        path: String,
        key: Option<String>,
    ) -> Result<AsyncTask<AiPrepareTask>> {
        Ok(AsyncTask::new(AiPrepareTask {
            ai: Arc::clone(&self.ai),
            chat: Arc::clone(&self.inner),
            question,
            scope: scope_of(&scope, path)?,
            key,
        }))
    }

    /// "New chat".
    #[napi]
    pub fn clear(&self) {
        lock(&self.inner).clear();
    }

    #[napi]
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

    /// Saves the chat in `AI chats/`; returns the note's path.
    #[napi]
    pub fn save(&self, title: String, not_found: String) -> Result<String> {
        let conversation = lock(&self.inner).clone();
        ai_result(self.ai.save_chat(&conversation, &title, &not_found))
    }
}

#[napi]
impl AiPlan {
    #[napi]
    pub fn engine(&self) -> AiEngineInfo {
        lock(&self.inner).engine.clone().into()
    }

    /// Show the consent sheet before `run`.
    #[napi(getter)]
    pub fn needs_consent(&self) -> bool {
        lock(&self.inner).needs_consent
    }

    #[napi]
    pub fn passages(&self) -> Vec<AiPassage> {
        lock(&self.inner).items.iter().map(passage_of).collect()
    }

    #[napi]
    pub fn set_included(&self, id: String, included: bool) {
        lock(&self.inner).set_included(&id, included);
    }

    #[napi]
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

    #[napi]
    pub fn notices(&self) -> Vec<AiNotice> {
        lock(&self.inner)
            .notices
            .iter()
            .map(|n| match n {
                plan::Notice::ShortText => AiNotice {
                    kind: "shortText".into(),
                    count: 0,
                },
                plan::Notice::KeywordsOnly => AiNotice {
                    kind: "keywordsOnly".into(),
                    count: 0,
                },
                plan::Notice::Excluded(count) => AiNotice {
                    kind: "excluded".into(),
                    count: *count,
                },
                plan::Notice::InParts(parts) => AiNotice {
                    kind: "inParts".into(),
                    count: *parts,
                },
                plan::Notice::TextOnly => AiNotice {
                    kind: "textOnly".into(),
                    count: 0,
                },
            })
            .collect()
    }

    #[napi]
    pub fn preview(&self) -> String {
        lock(&self.inner).preview()
    }

    #[napi]
    pub fn tokens_to_send(&self) -> u32 {
        lock(&self.inner).tokens_to_send()
    }

    #[napi]
    pub fn source_paths(&self) -> Vec<String> {
        lock(&self.inner).source_paths()
    }

    /// Sends the plan (`decision` `send` or `cancel`). `onText` hears the
    /// answer as it streams in. A question's answer joins its chat.
    #[napi(
        ts_args_type = "decision: string, onText: ((text: string) => void) | null",
        ts_return_type = "Promise<AiOutcome>"
    )]
    pub fn run(&self, decision: String, on_text: Option<TextFn>) -> Result<AsyncTask<AiRunTask>> {
        let decision = match decision.as_str() {
            "send" => ai::Decision::Send,
            "cancel" => ai::Decision::Cancel,
            _ => return Err(invalid("decision is send or cancel")),
        };
        Ok(AsyncTask::new(AiRunTask {
            ai: Arc::clone(&self.ai),
            plan: Arc::clone(&self.inner),
            chat: self.chat.clone(),
            outcome: Arc::clone(&self.outcome),
            decision,
            on_text: on_text.map(Arc::new),
            cancel: self.cancel.clone(),
        }))
    }

    /// "Stop".
    #[napi]
    pub fn stop(&self) {
        self.cancel.cancel();
    }

    /// The last answer as Markdown for "Insert".
    #[napi]
    pub fn summary_markdown(&self, title: String, links: bool) -> Option<String> {
        lock(&self.outcome)
            .as_ref()
            .map(|o| ai::summary::summary_markdown(o, &title, &ai::summary::today(), links))
    }

    /// Saves the questions of the last answer as a draft quiz file (a plan
    /// from `prepareQuiz`); returns its path.
    #[napi]
    pub fn save_quiz_draft(&self, source: String) -> Result<String> {
        let text = lock(&self.outcome)
            .as_ref()
            .map(|o| o.text.clone())
            .ok_or_else(|| invalid("nothing to save yet"))?;
        ai_result(self.ai.save_quiz_draft(&source, &text))
    }

    /// "Insert" at the top of the note at `notePath`.
    #[napi]
    pub fn insert_summary(&self, note_path: String, title: String) -> Result<()> {
        let links = self.ai.settings().show_source_refs;
        let md = self
            .summary_markdown(title, links)
            .ok_or_else(|| invalid("nothing to insert yet"))?;
        ai_result(self.ai.insert_summary(&note_path, &md))
    }

    /// "Insert as new note" next to `sourcePath`; returns its path.
    #[napi]
    pub fn summary_note(&self, source_path: String, title: String) -> Result<String> {
        let links = self.ai.settings().show_source_refs;
        let md = self
            .summary_markdown(title.clone(), links)
            .ok_or_else(|| invalid("nothing to insert yet"))?;
        ai_result(self.ai.summary_note(&source_path, &title, &md))
    }
}

/// An estimate of the tokens `text` takes.
#[napi]
pub fn ai_estimate_tokens(text: String) -> u32 {
    ai::chunk::estimate_tokens(&text)
}

/// Whether this core has llama.cpp built in.
#[napi]
pub fn ai_local_runtime() -> bool {
    ai::local_runtime()
}

/// The engine of a device that has not chosen one (AUD-15).
#[napi]
pub fn ai_default_engine(ram_bytes: i64, local_available: bool) -> String {
    config::default_engine(u64::try_from(ram_bytes).unwrap_or(0), local_available)
        .as_str()
        .to_owned()
}

// AUD-22: the AI features switch and one switch per feature, all in the
// synced settings. Off by default; recognition is not behind it. Switch
// names: `summaries`, `ask`, `noteViews`, `askSelection`, `askRecording`,
// `listen`, `generateCards`, `writingTools`.

fn switch_of(s: &str) -> Result<ai::AiSwitch> {
    ai::AiSwitch::parse(s).ok_or_else(|| invalid("unknown switch"))
}

#[napi(object)]
pub struct AiSwitchValue {
    pub feature: String,
    pub on: bool,
}

/// What to show or hide. Off means gone.
#[napi(object)]
pub struct AiState {
    pub enabled: bool,
    pub managed_off: bool,
    pub features: Vec<AiSwitchValue>,
    pub waiting_for_model: bool,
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
                    feature: f.as_str().to_owned(),
                    on,
                })
                .collect(),
            waiting_for_model: s.waiting_for_model,
            show_card: s.show_card,
        }
    }
}

#[napi]
impl AiAssistant {
    #[napi]
    pub fn ai_state(&self) -> AiState {
        self.inner.ai_state().into()
    }

    /// Turning it off stops what this device is generating.
    #[napi]
    pub fn set_ai_enabled(&self, on: bool) -> Result<()> {
        ai_result(self.inner.set_ai_enabled(on))
    }

    #[napi]
    pub fn feature_on(&self, feature: String) -> Result<bool> {
        Ok(self.inner.feature_on(switch_of(&feature)?))
    }

    #[napi]
    pub fn set_feature_switch(&self, feature: String, on: bool) -> Result<()> {
        ai_result(self.inner.set_feature_switch(switch_of(&feature)?, on))
    }

    #[napi]
    pub fn set_managed_off(&self, off: bool) {
        self.inner.set_managed_off(off);
    }

    #[napi]
    pub fn close_ai_card(&self) -> Result<()> {
        ai_result(self.inner.close_ai_card())
    }

    /// `off` until AI features are on, then `local` when a model fits.
    #[napi]
    pub fn default_engine(&self, ram_bytes: i64) -> String {
        self.inner
            .default_engine(ram_bytes.max(0) as u64)
            .as_str()
            .to_owned()
    }

    #[napi]
    pub fn downloaded_models_bytes(&self) -> i64 {
        self.inner.downloaded_models_bytes() as i64
    }

    #[napi]
    pub fn remove_downloaded_models(&self) -> Result<u32> {
        ai_result(self.inner.remove_downloaded_models())
    }
}

// AUD-23: note views, Markdown files in `<Note>.views/` next to the note,
// made on this device only (local model; HarmonyOS has no system model the
// app can call yet).

/// `view` is a built-in name (`overview`, `key-points`, …) or `custom`.
#[napi(object)]
pub struct AiViewSpec {
    pub view: String,
    pub name: String,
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

fn view_spec_of(s: &AiViewSpec) -> Result<ai::ViewSpec> {
    if s.view == "custom" {
        return Ok(ai::ViewSpec::Custom {
            name: s.name.clone(),
            instruction: s.instruction.clone(),
        });
    }
    ai::ViewKind::parse(&s.view)
        .map(ai::ViewSpec::BuiltIn)
        .ok_or_else(|| invalid("unknown view"))
}

#[napi(object)]
pub struct AiSavedView {
    pub name: String,
    pub path: String,
    pub view: String,
    pub made: String,
    pub from: String,
    pub engine: String,
    pub out_of_date: bool,
    /// A notebook's page versions when the view was made, in page order.
    pub page_versions: Vec<AiPageVersion>,
}

#[napi(object)]
pub struct AiPageVersion {
    pub page_id: String,
    pub version: String,
}

/// "Page 3 changed".
#[napi(object)]
pub struct AiViewChange {
    pub page_id: String,
    pub page_number: u32,
    /// `added`, `changed` or `removed`.
    pub kind: String,
}

/// Where "Copy to notes" put a view on a notebook page.
#[napi(object)]
pub struct AiViewCopy {
    pub page_id: String,
    pub new_page: bool,
    pub change: crate::ink::PageChange,
}

/// A source of a note's views (flow 14, S5).
#[napi(object)]
pub struct AiNoteSource {
    /// `note`, `pdf`, `page:<page id>`, `recording:<audio path>`,
    /// `picture:<picture path>` or `web:<file name>`.
    pub id: String,
    /// `note`, `page`, `pdf`, `recording`, `picture` or `web`.
    pub kind: String,
    pub title: String,
    pub path: String,
    pub page_id: Option<String>,
    pub url: Option<String>,
    pub added_ms: i64,
}

fn note_source(s: ai::NoteSource) -> AiNoteSource {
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

/// One number of a view's legend.
#[napi(object)]
pub struct AiViewSource {
    pub n: u32,
    pub title: String,
    pub path: String,
    pub page_id: Option<String>,
}

/// The numbers one line of a view cites; `line` counts from 0 after the
/// view's properties (the `# Name` heading is line 0).
#[napi(object)]
pub struct AiViewLine {
    pub line: u32,
    pub refs: Vec<u32>,
}

#[napi(object)]
pub struct AiViewSources {
    pub legend: Vec<AiViewSource>,
    pub lines: Vec<AiViewLine>,
}

/// "Add a web page" to a note's views, on a worker thread.
pub struct AiWebSourceTask {
    ai: Arc<ai::Assistant>,
    path: String,
    url: String,
}

impl Task for AiWebSourceTask {
    type Output = ai::NoteSource;
    type JsValue = AiNoteSource;

    fn compute(&mut self) -> Result<Self::Output> {
        ai_result(self.ai.add_web_source(
            &self.path,
            &self.url,
            &inkstead_core::document::webnote::HttpFetcher,
        ))
    }

    fn resolve(&mut self, _env: Env, output: Self::Output) -> Result<Self::JsValue> {
        Ok(note_source(output))
    }
}

#[napi(object)]
pub struct AiViewsSettings {
    pub keep_up_to_date: bool,
    pub defaults: Vec<String>,
}

#[napi]
impl AiAssistant {
    #[napi]
    pub fn view_specs(&self) -> Vec<AiViewSpec> {
        self.inner
            .view_specs()
            .into_iter()
            .map(Into::into)
            .collect()
    }

    #[napi]
    pub fn save_custom_view(&self, name: String, instruction: String) -> Result<AiViewSpec> {
        ai_result(self.inner.save_custom_view(&name, &instruction)).map(Into::into)
    }

    #[napi]
    pub fn remove_custom_view(&self, name: String) -> Result<()> {
        ai_result(self.inner.remove_custom_view(&name))
    }

    /// Step one of a view; `run` it, then `saveView`.
    #[napi]
    pub fn prepare_view(&self, path: String, spec: AiViewSpec) -> Result<AiPlan> {
        let p = ai_result(self.inner.prepare_view(&path, &view_spec_of(&spec)?))?;
        Ok(wrap_plan(&self.inner, p, None))
    }

    /// Writes the last answer of `plan` into `<Note>.views/<name>.md`.
    #[napi]
    pub fn save_view(&self, plan: &AiPlan) -> Result<String> {
        let outcome = lock(&plan.outcome)
            .clone()
            .ok_or_else(|| invalid("nothing to save yet"))?;
        let p = lock(&plan.inner);
        ai_result(self.inner.save_view(&p, &outcome))
    }

    #[napi]
    pub fn views_of(&self, path: String) -> Result<Vec<AiSavedView>> {
        Ok(ai_result(self.inner.views_of(&path))?
            .into_iter()
            .map(|v| AiSavedView {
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
            })
            .collect())
    }

    #[napi]
    pub fn note_version(&self, path: String) -> Result<String> {
        ai_result(self.inner.note_version(&path))
    }

    /// The sources of the note's views: the note, or a notebook's pages,
    /// or the file, then the web pages added to the views.
    #[napi]
    pub fn note_sources(&self, path: String) -> Result<Vec<AiNoteSource>> {
        Ok(ai_result(self.inner.note_sources(&path))?
            .into_iter()
            .map(note_source)
            .collect())
    }

    /// "Add a web page" to the note's views, on a worker thread. Rejects with
    /// `no-readable-part` for a page that is mostly script and with
    /// `network: …` when it could not be fetched.
    ///
    /// Consent: only on the person's own request, when they typed or pasted
    /// the address under "Add a web page" in the note's sources and tapped
    /// Add (DOC-16 step 1). Never on the app's own initiative.
    #[napi(ts_return_type = "Promise<AiNoteSource>")]
    pub fn add_web_source(&self, path: String, url: String) -> AsyncTask<AiWebSourceTask> {
        AsyncTask::new(AiWebSourceTask {
            ai: Arc::clone(&self.inner),
            path,
            url,
        })
    }

    /// Takes a web source off the note's views (to the trash).
    #[napi]
    pub fn remove_source(&self, path: String, id: String) -> Result<()> {
        ai_result(self.inner.remove_source(&path, &id))
    }

    /// "Copy to notes": the view, or `part` of it, as a callout. A Markdown
    /// note gets it at the end (one undo step) and this returns null; a
    /// notebook gets a text box on `pageId`, or on a new last page.
    #[napi]
    pub fn copy_view_to_note(
        &self,
        view_path: String,
        target_path: String,
        page_id: Option<String>,
        part: Option<String>,
    ) -> Result<Option<AiViewCopy>> {
        Ok(ai_result(self.inner.copy_view_to_note(
            &view_path,
            &target_path,
            page_id.as_deref(),
            part.as_deref(),
        ))?
        .map(|c| AiViewCopy {
            page_id: c.page_id,
            new_page: c.new_page,
            change: c.change.into(),
        }))
    }

    /// "Page 3 changed": the notebook pages added, changed or removed since
    /// the view was made; empty for other views and older ones.
    #[napi]
    pub fn view_changes(&self, view_path: String) -> Result<Vec<AiViewChange>> {
        Ok(ai_result(self.inner.view_changes(&view_path))?
            .into_iter()
            .map(|c| AiViewChange {
                page_id: c.page_id,
                page_number: c.page_number,
                kind: c.kind.as_str().to_owned(),
            })
            .collect())
    }

    /// The legend of a view and the numbers each of its lines cites. The legend is numbered
    /// 1, 2, 3… in the order the view first cites its sources, with no gaps; the numbers in
    /// the view's text are the same. Older views keep the numbers their links have.
    #[napi]
    pub fn view_sources(&self, view_path: String) -> Result<AiViewSources> {
        let s = ai_result(self.inner.view_sources(&view_path))?;
        Ok(AiViewSources {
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
        })
    }

    #[napi]
    pub fn views_settings(&self) -> AiViewsSettings {
        let s = self.inner.views_settings();
        AiViewsSettings {
            keep_up_to_date: s.keep_up_to_date,
            defaults: s.defaults,
        }
    }

    #[napi]
    pub fn set_views_settings(&self, settings: AiViewsSettings) -> Result<()> {
        ai_result(self.inner.set_views_settings(&ai::ViewsSettings {
            keep_up_to_date: settings.keep_up_to_date,
            defaults: settings.defaults,
        }))
    }

    /// The deterministic test model for CI, as the local engine.
    #[napi]
    pub fn use_test_model(&self) -> Result<()> {
        ai_result(self.inner.use_test_model())
    }
}

#[napi]
pub fn ai_views_should_update(keep: bool, words: i64, quiet_ms: i64, charging: bool) -> bool {
    ai::views::should_update(
        keep,
        words.max(0) as usize,
        quiet_ms.max(0) as u64,
        charging,
    )
}

#[napi]
pub fn ai_view_callout(view_name: String, text: String) -> String {
    ai::views::view_callout(&view_name, &text)
}

#[napi]
pub fn ai_view_action_items(view_text: String) -> Vec<String> {
    ai::views::action_items(&view_text)
}

// LRN-16: cards from a whole note, always a draft first.

#[napi(object)]
pub struct AiCardDraft {
    pub cloze: bool,
    pub question: String,
    pub answer: String,
    pub source: String,
    pub source_label: String,
    pub already_in_deck: bool,
    pub keep: bool,
}

#[napi(object)]
pub struct AiCardDrafts {
    pub cards: Vec<AiCardDraft>,
    pub dropped: u32,
}

/// `types`: `both`, `questions` or `cloze`.
#[napi(object)]
pub struct AiCardsSettings {
    pub per_thousand_words: u32,
    pub types: String,
}

#[napi]
impl AiAssistant {
    /// "Make cards from this note": step one. `run` it, then `cardDrafts`.
    #[napi]
    pub fn prepare_cards(&self, path: String, key: Option<String>) -> Result<AiPlan> {
        let p = ai_result(self.inner.prepare_cards(&path, key))?;
        Ok(wrap_plan(&self.inner, p, None))
    }

    #[napi]
    pub fn card_drafts(&self, plan: &AiPlan, deck_file: Option<String>) -> Result<AiCardDrafts> {
        let outcome = lock(&plan.outcome)
            .clone()
            .ok_or_else(|| invalid("nothing to read yet"))?;
        let p = lock(&plan.inner);
        let d = ai_result(self.inner.card_drafts(&p, &outcome, deck_file.as_deref()))?;
        Ok(AiCardDrafts {
            cards: d
                .cards
                .into_iter()
                .map(|c| AiCardDraft {
                    cloze: c.cloze,
                    question: c.question,
                    answer: c.answer,
                    source: c.source,
                    source_label: c.source_label,
                    already_in_deck: c.already_in_deck,
                    keep: c.keep,
                })
                .collect(),
            dropped: d.dropped,
        })
    }

    #[napi]
    pub fn keep_cards(
        &self,
        deck_file: String,
        deck_name: String,
        cards: Vec<AiCardDraft>,
    ) -> Result<u32> {
        ai_result(
            self.inner
                .keep_cards(&deck_file, &deck_name, &core_cards(cards)),
        )
    }

    /// True when ticked cards come from an encrypted note or a locked
    /// notebook and the deck is not encrypted.
    #[napi]
    pub fn cards_leave_encryption(&self, deck_file: String, cards: Vec<AiCardDraft>) -> bool {
        self.inner
            .cards_leave_encryption(&deck_file, &core_cards(cards))
    }

    /// "Keep in this deck anyway", after the person chose it.
    #[napi]
    pub fn keep_cards_from_private(
        &self,
        deck_file: String,
        deck_name: String,
        cards: Vec<AiCardDraft>,
    ) -> Result<u32> {
        ai_result(
            self.inner
                .keep_cards_from_private(&deck_file, &deck_name, &core_cards(cards)),
        )
    }

    #[napi]
    pub fn cards_settings(&self) -> AiCardsSettings {
        let s = self.inner.cards_settings();
        AiCardsSettings {
            per_thousand_words: s.per_thousand_words,
            types: s.types.as_str().to_owned(),
        }
    }

    #[napi]
    pub fn set_cards_settings(&self, settings: AiCardsSettings) -> Result<()> {
        let types = ai::CardTypes::parse(&settings.types)
            .ok_or_else(|| invalid("types is both, questions or cloze"))?;
        ai_result(self.inner.set_cards_settings(&ai::CardsSettings {
            per_thousand_words: settings.per_thousand_words,
            types,
        }))
    }
}

// AUD-24 and AUD-25: asking about a selection and during a recording.

#[napi(object)]
pub struct AiTranscriptLine {
    pub start_ms: i64,
    pub end_ms: i64,
    pub text: String,
}

/// A question asked during a recording, kept in its `.vtt`.
#[napi(object)]
pub struct AiRecordingQuestion {
    pub question: String,
    pub answer: String,
    pub at_ms: Option<i64>,
}

#[napi]
impl AiChat {
    /// "Ask" on a selection (AUD-24): its recognized text and maths. The
    /// answer joins this chat, so "Continue in Ask" carries on here.
    #[napi]
    pub fn prepare_selection(
        &self,
        path: String,
        text: String,
        picture: Option<napi_ohos::bindgen_prelude::Buffer>,
        question: String,
        key: Option<String>,
    ) -> Result<AiPlan> {
        let conversation = lock(&self.inner).clone();
        let p = ai_result(self.ai.prepare_ask_selection(
            &conversation,
            &path,
            &text,
            picture.map(|b| b.to_vec()),
            &question,
            key,
        ))?;
        Ok(wrap_plan(&self.ai, p, Some(Arc::clone(&self.inner))))
    }

    /// "Ask" during a recording from the live transcript the core keeps
    /// while recording.
    #[napi]
    pub fn prepare_live(
        &self,
        note_path: String,
        recording: String,
        question: String,
        key: Option<String>,
    ) -> Result<AiPlan> {
        let conversation = lock(&self.inner).clone();
        let p = ai_result(self.ai.prepare_ask_live(
            &conversation,
            &note_path,
            &recording,
            &question,
            key,
        ))?;
        Ok(wrap_plan(&self.ai, p, Some(Arc::clone(&self.inner))))
    }

    /// "Ask" during a recording (AUD-25): the transcript so far and the
    /// note.
    #[napi]
    pub fn prepare_recording(
        &self,
        note_path: String,
        recording: String,
        lines: Vec<AiTranscriptLine>,
        question: String,
        key: Option<String>,
    ) -> Result<AiPlan> {
        let conversation = lock(&self.inner).clone();
        let lines: Vec<ai::live::TranscriptLine> = lines
            .into_iter()
            .map(|l| ai::live::TranscriptLine {
                start_ms: l.start_ms.max(0) as u64,
                end_ms: l.end_ms.max(0) as u64,
                text: l.text,
            })
            .collect();
        let p = ai_result(self.ai.prepare_ask_recording(
            &conversation,
            &note_path,
            &recording,
            &lines,
            &question,
            key,
        ))?;
        Ok(wrap_plan(&self.ai, p, Some(Arc::clone(&self.inner))))
    }
}

#[napi]
impl AiPlan {
    /// The moment the last answer refers to (ms), to play from there.
    #[napi]
    pub fn answer_time(&self) -> Option<i64> {
        lock(&self.outcome)
            .as_ref()
            .and_then(ai::live::answer_time)
            .map(|ms| ms as i64)
    }
}

#[napi]
impl AiAssistant {
    #[napi]
    pub fn save_recording_questions(
        &self,
        transcript_path: String,
        questions: Vec<AiRecordingQuestion>,
    ) -> Result<()> {
        let qs: Vec<ai::live::RecordingQuestion> = questions
            .into_iter()
            .map(|q| ai::live::RecordingQuestion {
                question: q.question,
                answer: q.answer,
                at_ms: q.at_ms.map(|v| v.max(0) as u64),
            })
            .collect();
        ai_result(self.inner.save_recording_questions(&transcript_path, &qs))
    }

    #[napi]
    pub fn recording_questions(&self, transcript_path: String) -> Vec<AiRecordingQuestion> {
        self.inner
            .recording_questions(&transcript_path)
            .into_iter()
            .map(|q| AiRecordingQuestion {
                question: q.question,
                answer: q.answer,
                at_ms: q.at_ms.map(|v| v as i64),
            })
            .collect()
    }
}

// AUD-26: listen to a note. Reading aloud is not an AI feature; only
// "Listen as a conversation" needs the switch.

#[napi(object)]
pub struct AiUtterance {
    pub text: String,
    pub lang: String,
    pub speaker: u32,
    pub heading: bool,
}

fn utterance(u: ai::listen::Utterance) -> AiUtterance {
    AiUtterance {
        text: u.text,
        lang: u.lang,
        speaker: u32::from(u.speaker),
        heading: u.heading,
    }
}

#[napi(object)]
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

#[napi]
impl AiAssistant {
    #[napi]
    pub fn listen_script(&self, path: String) -> Result<Vec<AiUtterance>> {
        Ok(ai_result(self.inner.listen_script(&path))?
            .into_iter()
            .map(utterance)
            .collect())
    }

    #[napi]
    pub fn prepare_listen_conversation(&self, path: String, key: Option<String>) -> Result<AiPlan> {
        let p = ai_result(self.inner.prepare_listen_conversation(&path, key))?;
        Ok(wrap_plan(&self.inner, p, None))
    }

    #[napi]
    pub fn conversation_script(&self, plan: &AiPlan, note_lang: String) -> Vec<AiUtterance> {
        lock(&plan.outcome)
            .as_ref()
            .map(|o| self.inner.conversation_script(o, &note_lang))
            .unwrap_or_default()
            .into_iter()
            .map(utterance)
            .collect()
    }
}

#[napi]
pub fn ai_listen_script_of(markdown: String, note_lang: String) -> Vec<AiUtterance> {
    ai::listen::script(&markdown, &note_lang)
        .into_iter()
        .map(utterance)
        .collect()
}

#[napi]
pub fn ai_pick_voice(
    lang: String,
    voices: Vec<AiVoice>,
    chosen: Option<String>,
    region: String,
) -> Option<String> {
    ai::listen::pick_voice(&lang, &voices_of(voices), chosen.as_deref(), &region)
}

#[napi]
pub fn ai_conversation_voices(lang: String, voices: Vec<AiVoice>, region: String) -> Vec<String> {
    ai::listen::conversation_voices(&lang, &voices_of(voices), &region)
        .map(|(a, b)| vec![a, b])
        .unwrap_or_default()
}

#[napi]
pub fn ai_latex_words(latex: String, lang: String) -> String {
    ai::listen::latex_words(&latex, &lang)
}

/// Voice and speed of one language (device data, never synced).
#[napi(object)]
pub struct ListenLang {
    pub lang: String,
    /// Empty for the system default.
    pub voice: String,
    /// 0.5 to 2.0; 0 for the system default.
    pub speed: f64,
}

#[napi]
impl InkLibrary {
    #[napi]
    pub fn listen_settings(&self) -> Vec<ListenLang> {
        let s = self.inner.listen_settings();
        let mut langs: Vec<String> = s.voices.keys().chain(s.speeds.keys()).cloned().collect();
        langs.sort();
        langs.dedup();
        langs
            .into_iter()
            .map(|l| ListenLang {
                voice: s.voices.get(&l).cloned().unwrap_or_default(),
                speed: s.speeds.get(&l).map_or(0.0, |v| f64::from(*v)),
                lang: l,
            })
            .collect()
    }

    #[napi]
    pub fn set_listen_settings(&self, langs: Vec<ListenLang>) -> Result<()> {
        let mut s = ai::listen::ListenSettings::default();
        for l in langs {
            if !l.voice.is_empty() {
                s.voices.insert(l.lang.clone(), l.voice);
            }
            if l.speed > 0.0 {
                s.speeds.insert(l.lang, l.speed as f32);
            }
        }
        self.inner
            .set_listen_settings(&s)
            .map_err(|e| Error::from_reason(format!("library|{e}")))
    }
}

// AUD-23 step 4: "Keep views up to date", on a worker thread.

pub struct AiStaleViewsTask {
    ai: Arc<ai::Assistant>,
    path: String,
    quiet_ms: u64,
    charging: bool,
}

impl Task for AiStaleViewsTask {
    type Output = u32;
    type JsValue = u32;

    fn compute(&mut self) -> Result<Self::Output> {
        ai_result(self.ai.update_stale_views(
            &self.path,
            self.quiet_ms,
            self.charging,
            &ai::Cancel::new(),
        ))
    }

    fn resolve(&mut self, _env: Env, output: Self::Output) -> Result<Self::JsValue> {
        Ok(output)
    }
}

#[napi]
impl AiAssistant {
    /// Updates the note's out-of-date views when the core's rule allows;
    /// resolves to how many were updated.
    #[napi(ts_return_type = "Promise<number>")]
    pub fn update_stale_views(
        &self,
        path: String,
        quiet_ms: i64,
        charging: bool,
    ) -> AsyncTask<AiStaleViewsTask> {
        AsyncTask::new(AiStaleViewsTask {
            ai: Arc::clone(&self.inner),
            path,
            quiet_ms: quiet_ms.max(0) as u64,
            charging,
        })
    }
}

fn core_cards(cards: Vec<AiCardDraft>) -> Vec<ai::CardDraft> {
    cards
        .into_iter()
        .map(|c| ai::CardDraft {
            cloze: c.cloze,
            question: c.question,
            answer: c.answer,
            source: c.source,
            source_label: c.source_label,
            already_in_deck: c.already_in_deck,
            keep: c.keep,
        })
        .collect()
}
