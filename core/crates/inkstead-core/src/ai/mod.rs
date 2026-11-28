// SPDX-License-Identifier: GPL-3.0-or-later

//! Language models for summaries and questions (AUD-15, AUD-16, AUD-17),
//! with the consent and the log of AUD-20.
//!
//! The pieces:
//!
//! - [`model`]: the [`LanguageModel`] trait every engine implements, with
//!   streaming and a cancel flag.
//! - [`http`] and [`adapter`]: engines behind an HTTP API. One generic
//!   client reads an [`AdapterSpec`]: the OpenAI-compatible protocol and
//!   the Anthropic Messages API are built in, and custom adapters are small
//!   JSON files in the same shape.
//! - [`config`]: the engine choice and the AI settings, kept in the synced
//!   settings without the key.
//! - [`sources`]: where the text comes from. Notes, recognized handwriting,
//!   PDF text and OCR are built in; transcripts plug into the same
//!   [`TextSource`] trait.
//! - [`chunk`]: token estimates and passages.
//! - [`summary`] and [`ask`]: prompts, chunking, retrieval and the checks
//!   on source numbers.
//! - [`switches`]: the AI features switch and one switch per feature
//!   (AUD-22), off by default; recognition is not part of it.
//! - [`plan`]: what a request will send, the consent that sending needs,
//!   and running it. Nothing reaches an external engine without a plan the
//!   user approved.
//! - [`log`], the AI log in `.inkstead/ai/log-<device-id>.jsonl`.
//! - [`local`]: the local models from the signed model manifest, their
//!   downloads, and loading them; [`llama`] runs them with llama.cpp when
//!   the core is built with the `llama` feature.
//!
//! [`EngineKind::Local`] runs on the model [`Assistant::load_local_models`]
//! loads, or on a [`LanguageModel`] the app hands to the [`Assistant`];
//! [`EngineKind::System`] only on one from the app. Without one they report
//! that they are not available, and questions find passages by keywords
//! when there is no embedding model.

pub mod adapter;
pub mod ask;
pub mod cards;
pub mod chunk;
pub mod config;
pub mod consent;
pub mod double;
pub mod exclude;
pub mod http;
pub mod index;
pub mod listen;
pub mod live;
#[cfg(feature = "llama")]
pub mod llama;
pub mod local;
pub mod log;
pub mod model;
pub mod note_sources;
pub mod plan;
pub mod sources;
pub mod summary;
pub mod switches;
pub mod view_media;
pub mod view_pages;
pub mod views;

#[cfg(test)]
mod card_tests;
#[cfg(test)]
mod listen_tests;
#[cfg(test)]
mod live_tests;
#[cfg(test)]
mod local_tests;
#[cfg(test)]
mod note_source_tests;
#[cfg(test)]
mod switch_tests;
#[cfg(test)]
mod tests;
#[cfg(test)]
mod view_tests;

use std::sync::{Arc, Mutex, MutexGuard, RwLock};

pub use adapter::AdapterSpec;
pub use cards::{CardDraft, CardDrafts, CardTypes, CardsSettings};
pub use config::{AiSettings, ConsentMode, EngineConfig, EngineKind, Feature};
pub use local::{LocalKind, LocalModel, LocalStatus, local_runtime};
pub use model::{
    AiError, Cancel, ChatMessage, ChatReply, ChatRequest, Finish, LanguageModel, ModelInfo, Role,
};
pub use note_sources::{NoteSource, NoteSourceKind, ViewLine, ViewSource, ViewSources};
pub use plan::{Decision, Outcome, Plan, PlanItem};
pub use sources::{Anchor, Segment, SourceKind, TextSource};
pub use switches::{AiState, AiSwitch};
pub use view_pages::{PageChangeKind, PageVersion, ViewChange, ViewCopy};
pub use views::{SavedView, ViewKind, ViewSpec, ViewsSettings};

use crate::library::Library;

pub(crate) fn lock<T>(m: &Mutex<T>) -> MutexGuard<'_, T> {
    m.lock().unwrap_or_else(|e| e.into_inner())
}

/// An engine the app may or may not have provided.
pub(crate) type ModelSlot = RwLock<Option<Arc<dyn LanguageModel>>>;

/// The AI features of one open library on this device: settings, the
/// consent given in this session, the log, the question index and the
/// engines the app provides. Safe to share between threads.
pub struct Assistant {
    pub(crate) lib: Arc<Library>,
    pub(crate) consent: Mutex<consent::ConsentState>,
    /// A managed setting turns external engines off (AUD-20, schools and
    /// companies).
    pub(crate) external_allowed: RwLock<bool>,
    /// The system model from the app, and the local model: loaded by
    /// [`Assistant::load_local_models`] or provided by the app.
    pub(crate) system_model: ModelSlot,
    pub(crate) local_model: ModelSlot,
    /// A local embedding model for search by meaning (AUD-14, AUD-17).
    pub(crate) embedder: ModelSlot,
    pub(crate) sources: RwLock<Vec<Arc<dyn TextSource>>>,
    pub(crate) index: Mutex<Option<index::ChunkIndex>>,
    pub(crate) loaded_local: Mutex<local::LoadedLocal>,
    /// The managed setting that turns AI features off (AUD-22).
    pub(crate) managed_off: RwLock<bool>,
    /// Requests running on this device, stopped when AI is turned off.
    pub(crate) running: Mutex<switches::Running>,
}

impl Assistant {
    pub fn new(lib: Arc<Library>) -> Self {
        Assistant {
            lib,
            consent: Mutex::default(),
            external_allowed: RwLock::new(true),
            system_model: RwLock::default(),
            local_model: RwLock::default(),
            embedder: RwLock::default(),
            sources: RwLock::new(sources::standard_sources()),
            index: Mutex::new(None),
            loaded_local: Mutex::default(),
            managed_off: RwLock::new(false),
            running: Mutex::default(),
        }
    }

    pub fn library(&self) -> &Arc<Library> {
        &self.lib
    }

    /// The managed setting: `false` hides "Own API key" and "Own server"
    /// and refuses every external request.
    pub fn set_external_allowed(&self, allowed: bool) {
        *self
            .external_allowed
            .write()
            .unwrap_or_else(|e| e.into_inner()) = allowed;
    }

    pub fn external_allowed(&self) -> bool {
        *self
            .external_allowed
            .read()
            .unwrap_or_else(|e| e.into_inner())
    }

    /// The system model (Foundation Models, ML Kit GenAI), or `None`.
    pub fn set_system_model(&self, model: Option<Arc<dyn LanguageModel>>) {
        *self.system_model.write().unwrap_or_else(|e| e.into_inner()) = model;
    }

    /// A local model: the one [`Self::load_local_models`] loads, or one
    /// the app runs itself.
    pub fn set_local_model(&self, model: Option<Arc<dyn LanguageModel>>) {
        *self.local_model.write().unwrap_or_else(|e| e.into_inner()) = model;
    }

    /// The embedding model. Only an engine on this device is used: the
    /// index would otherwise send every note out.
    pub fn set_embedder(&self, model: Option<Arc<dyn LanguageModel>>) {
        let model = model.filter(|m| !m.info().external);
        *self.embedder.write().unwrap_or_else(|e| e.into_inner()) = model;
    }

    /// Adds a source of text, for example transcripts (AUD-08). Sources
    /// are read in the order they were added.
    pub fn add_source(&self, source: Arc<dyn TextSource>) {
        self.sources
            .write()
            .unwrap_or_else(|e| e.into_inner())
            .push(source);
    }

    /// The test double for CI ([`double::TestModel`]) as the local model,
    /// and "Local model" as the shared engine. Never sends anything.
    pub fn use_test_model(&self) -> Result<(), AiError> {
        self.set_local_model(Some(Arc::new(double::TestModel)));
        let config = EngineConfig {
            engine: EngineKind::Local,
            ..EngineConfig::default()
        };
        self.set_engine_config(None, Some(&config))
    }

    /// Whether a local model is there (for the "Local model" default).
    pub fn local_available(&self) -> bool {
        self.local_model
            .read()
            .unwrap_or_else(|e| e.into_inner())
            .is_some()
    }

    pub fn system_available(&self) -> bool {
        self.system_model
            .read()
            .unwrap_or_else(|e| e.into_inner())
            .is_some()
    }

    /// The app went to the background: consent "per session" ends, and a
    /// local answer in progress should be stopped by the app.
    pub fn app_backgrounded(&self) {
        lock(&self.consent).end_session();
    }
}
