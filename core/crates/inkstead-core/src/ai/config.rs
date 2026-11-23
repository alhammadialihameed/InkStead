// SPDX-License-Identifier: GPL-3.0-or-later

//! The engine choice and the AI settings (AUD-15 to AUD-17, AUD-20).
//!
//! Both live in the synced settings document (SYN-10) as JSON, never with
//! the key: `ai.engine` is the engine every feature uses, `ai.engine.<fn>`
//! a feature's own engine, `ai.settings` the rest. The key stays in each
//! device's secure storage and is passed in for every request.

use serde::{Deserialize, Serialize};

use super::{AiError, Assistant};
use crate::templates::setting_json;

pub const ENGINE_KEY: &str = "ai.engine";
pub const SETTINGS_KEY: &str = "ai.settings";

/// Which kind of engine.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "kebab-case")]
pub enum EngineKind {
    /// A GGUF model run by llama.cpp on this device.
    Local,
    /// The model the operating system provides.
    System,
    /// Any provider through the OpenAI-compatible adapter or a custom
    /// adapter, with the user's own key.
    OpenaiCompatible,
    /// An OpenAI-compatible server on the user's own network, without a
    /// key.
    OwnServer,
    /// All AI features hidden.
    #[default]
    Off,
}

impl EngineKind {
    pub fn as_str(self) -> &'static str {
        match self {
            EngineKind::Local => "local",
            EngineKind::System => "system",
            EngineKind::OpenaiCompatible => "openai-compatible",
            EngineKind::OwnServer => "own-server",
            EngineKind::Off => "off",
        }
    }

    pub fn parse(s: &str) -> Option<Self> {
        Some(match s {
            "local" => EngineKind::Local,
            "system" => EngineKind::System,
            "openai-compatible" => EngineKind::OpenaiCompatible,
            "own-server" => EngineKind::OwnServer,
            "off" => EngineKind::Off,
            _ => return None,
        })
    }

    /// Text leaves the device.
    pub fn is_external(self) -> bool {
        matches!(self, EngineKind::OpenaiCompatible | EngineKind::OwnServer)
    }
}

/// The engine settings as they sync:
/// `{"engine":"openai-compatible","name":"My connection","baseUrl":"https://…/v1","model":"…"}`.
#[derive(Clone, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct EngineConfig {
    pub engine: EngineKind,
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub name: String,
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub base_url: String,
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub model: String,
    /// The adapter for an external engine: empty for OpenAI-compatible,
    /// `anthropic`, or the name of a custom adapter.
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub adapter: String,
    /// The person says this model reads pictures; only the built-in
    /// OpenAI-compatible and Anthropic formats can send them (AUD-24).
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub pictures: bool,
}

impl EngineConfig {
    pub fn off() -> Self {
        EngineConfig::default()
    }

    /// The name of the item in secure storage that holds this
    /// connection's key on each device: the same on every device, so the
    /// apps can say "enter the key on this device too".
    pub fn key_id(&self) -> String {
        let seed = format!("{}\n{}", self.base_url.trim_end_matches('/'), self.name);
        let hash = blake3::hash(seed.as_bytes());
        format!("ai-key-{}", &crate::util::hex(hash.as_bytes())[..16])
    }

    /// Checks the fields an external engine needs.
    pub fn validate(&self) -> Result<(), AiError> {
        if !self.engine.is_external() {
            return Ok(());
        }
        if self.base_url.trim().is_empty() {
            return Err(AiError::Invalid("enter the base URL".into()));
        }
        if self.model.trim().is_empty() {
            return Err(AiError::Invalid("enter the model name".into()));
        }
        super::http::normalize_base_url(&self.base_url)?;
        Ok(())
    }
}

/// The features that use an engine.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum Feature {
    Summarize,
    Ask,
    Quiz,
    Transcribe,
    /// "Test connection".
    Test,
    /// Note views (AUD-23), on this device only.
    NoteViews,
    /// Cards from a whole note (LRN-16).
    Cards,
    /// Ask about a selection (AUD-24).
    AskSelection,
    /// Ask during a recording (AUD-25).
    AskRecording,
    /// "Listen as a conversation" (AUD-26).
    Listen,
}

impl Feature {
    /// As written to the log (`fn`).
    pub fn as_str(self) -> &'static str {
        match self {
            Feature::Summarize => "summarize",
            Feature::Ask => "ask",
            Feature::Quiz => "quiz",
            Feature::Transcribe => "transcribe",
            Feature::Test => "test",
            Feature::NoteViews => "note-views",
            Feature::Cards => "cards",
            Feature::AskSelection => "ask-selection",
            Feature::AskRecording => "ask-recording",
            Feature::Listen => "listen",
        }
    }

    pub fn parse(s: &str) -> Option<Self> {
        Some(match s {
            "summarize" => Feature::Summarize,
            "ask" => Feature::Ask,
            "quiz" => Feature::Quiz,
            "transcribe" => Feature::Transcribe,
            "test" => Feature::Test,
            "note-views" => Feature::NoteViews,
            "cards" => Feature::Cards,
            "ask-selection" => Feature::AskSelection,
            "ask-recording" => Feature::AskRecording,
            "listen" => Feature::Listen,
            _ => return None,
        })
    }
}

/// When consent for an external engine is asked (AUD-15). There is no
/// "never ask".
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "kebab-case")]
pub enum ConsentMode {
    #[default]
    Request,
    /// Until the app goes to the background.
    Session,
    /// Once per note, until the app closes.
    Note,
}

/// Summary formats (AUD-16).
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "kebab-case")]
pub enum SummaryFormat {
    /// 3 to 5 sentences.
    Short,
    #[default]
    KeyPoints,
    /// Per heading.
    Detailed,
    /// Tasks with name and date when mentioned.
    ActionItems,
}

impl SummaryFormat {
    pub fn as_str(self) -> &'static str {
        match self {
            SummaryFormat::Short => "short",
            SummaryFormat::KeyPoints => "key-points",
            SummaryFormat::Detailed => "detailed",
            SummaryFormat::ActionItems => "action-items",
        }
    }

    pub fn parse(s: &str) -> Option<Self> {
        Some(match s {
            "short" => SummaryFormat::Short,
            "key-points" => SummaryFormat::KeyPoints,
            "detailed" => SummaryFormat::Detailed,
            "action-items" => SummaryFormat::ActionItems,
            _ => return None,
        })
    }
}

/// Where "Ask" starts (AUD-17).
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "kebab-case")]
pub enum AskScope {
    #[default]
    Note,
    Folder,
    Library,
}

impl AskScope {
    pub fn as_str(self) -> &'static str {
        match self {
            AskScope::Note => "note",
            AskScope::Folder => "folder",
            AskScope::Library => "library",
        }
    }

    pub fn parse(s: &str) -> Option<Self> {
        Some(match s {
            "note" => AskScope::Note,
            "folder" => AskScope::Folder,
            "library" => AskScope::Library,
            _ => return None,
        })
    }
}

impl ConsentMode {
    pub fn as_str(self) -> &'static str {
        match self {
            ConsentMode::Request => "request",
            ConsentMode::Session => "session",
            ConsentMode::Note => "note",
        }
    }

    pub fn parse(s: &str) -> Option<Self> {
        Some(match s {
            "request" => ConsentMode::Request,
            "session" => ConsentMode::Session,
            "note" => ConsentMode::Note,
            _ => return None,
        })
    }
}

fn yes() -> bool {
    true
}

fn temperature() -> f32 {
    0.3
}

fn context() -> u32 {
    8192
}

fn eight() -> u32 {
    8
}

fn ninety() -> u32 {
    90
}

fn same() -> String {
    "source".into()
}

/// `ai.settings`, with the defaults of the spec.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct AiSettings {
    #[serde(default)]
    pub consent: ConsentMode,
    #[serde(default = "temperature")]
    pub temperature: f32,
    /// Local context length, 2,048 to 32,768.
    #[serde(default = "context")]
    pub context_tokens: u32,
    #[serde(default)]
    pub summary_format: SummaryFormat,
    /// `source` (same as the source), or `nl`, `en`, `ar`.
    #[serde(default = "same")]
    pub summary_language: String,
    #[serde(default = "yes")]
    pub show_source_refs: bool,
    #[serde(default)]
    pub ask_scope: AskScope,
    /// 4, 8 or 16.
    #[serde(default = "eight")]
    pub ask_chunks: u32,
    #[serde(default)]
    pub save_chats: bool,
    /// Keep the text that was sent in the log.
    #[serde(default)]
    pub log_content: bool,
    #[serde(default = "ninety")]
    pub log_days: u32,
    /// Local use of `#private` notes too (on by default).
    #[serde(default = "yes")]
    pub private_local: bool,
}

impl Default for AiSettings {
    fn default() -> Self {
        serde_json::from_str("{}").unwrap_or_else(|_| unreachable!())
    }
}

impl AiSettings {
    /// Clamps values a hand-edited setting may have put out of range.
    pub fn clean(mut self) -> Self {
        self.temperature = if self.temperature.is_finite() {
            self.temperature.clamp(0.0, 2.0)
        } else {
            0.3
        };
        self.context_tokens = self.context_tokens.clamp(2048, 32_768);
        self.ask_chunks = match self.ask_chunks {
            0..=4 => 4,
            5..=8 => 8,
            _ => 16,
        };
        if !matches!(
            self.summary_language.as_str(),
            "source" | "nl" | "en" | "ar"
        ) {
            self.summary_language = "source".into();
        }
        self.log_days = self.log_days.clamp(1, 3650);
        self
    }
}

/// The size classes of local models (AUD-15).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ModelClass {
    Small,
    Standard,
    Large,
}

impl ModelClass {
    pub fn parse(s: &str) -> Option<Self> {
        match s {
            "small" => Some(ModelClass::Small),
            "standard" => Some(ModelClass::Standard),
            "large" => Some(ModelClass::Large),
            _ => None,
        }
    }

    pub fn as_str(self) -> &'static str {
        match self {
            ModelClass::Small => "small",
            ModelClass::Standard => "standard",
            ModelClass::Large => "large",
        }
    }

    /// The device memory a class is offered from.
    pub fn min_ram_bytes(self) -> u64 {
        const GB: u64 = 1 << 30;
        match self {
            ModelClass::Small => 4 * GB,
            ModelClass::Standard => 6 * GB,
            ModelClass::Large => 12 * GB,
        }
    }
}

/// The classes a device with `ram_bytes` of memory can run, smallest
/// first. A device that reports a little under its nominal size (a 6 GB
/// tablet shows 5.6 GB) still counts.
pub fn classes_for(ram_bytes: u64) -> Vec<ModelClass> {
    let ram = ram_bytes + ram_bytes / 10;
    [ModelClass::Small, ModelClass::Standard, ModelClass::Large]
        .into_iter()
        .filter(|c| ram >= c.min_ram_bytes())
        .collect()
}

/// The class the catalog default comes from: Standard from 6 GB, Small
/// from 4 GB (Q-AUD-5), none below.
pub fn default_class(ram_bytes: u64) -> Option<ModelClass> {
    let classes = classes_for(ram_bytes);
    classes
        .iter()
        .copied()
        .find(|c| *c == ModelClass::Standard)
        .or_else(|| classes.first().copied())
}

/// The engine of a device that has not chosen one: "Local model" when a
/// model fits and a local runtime is there, otherwise "Off".
pub fn default_engine(ram_bytes: u64, local_available: bool) -> EngineKind {
    if local_available && default_class(ram_bytes).is_some() {
        EngineKind::Local
    } else {
        EngineKind::Off
    }
}

impl Assistant {
    /// The AI settings, with defaults for what is not set.
    pub fn settings(&self) -> AiSettings {
        setting_json(&self.lib, SETTINGS_KEY)
            .and_then(|v| serde_json::from_value::<AiSettings>(v).ok())
            .unwrap_or_default()
            .clean()
    }

    pub fn set_settings(&self, settings: &AiSettings) -> Result<(), AiError> {
        let value = serde_json::to_string(&settings.clone().clean())
            .map_err(|e| AiError::Invalid(e.to_string()))?;
        Ok(self.lib.set_setting(SETTINGS_KEY, &value)?)
    }

    /// The engine `feature` uses: its own when one is set, else the shared
    /// one, else "Off". `None` gives the shared one.
    pub fn engine_config(&self, feature: Option<Feature>) -> EngineConfig {
        let read = |key: &str| {
            setting_json(&self.lib, key)
                .and_then(|v| serde_json::from_value::<EngineConfig>(v).ok())
        };
        feature
            .and_then(|f| read(&format!("{ENGINE_KEY}.{}", f.as_str())))
            .or_else(|| read(ENGINE_KEY))
            .unwrap_or_default()
    }

    /// Whether `feature` has an engine of its own.
    pub fn has_own_engine(&self, feature: Feature) -> bool {
        setting_json(&self.lib, &format!("{ENGINE_KEY}.{}", feature.as_str()))
            .is_some_and(|v| !v.is_null())
    }

    /// Sets the shared engine (`feature` `None`) or a feature's own one.
    /// `None` as `config` makes the feature use the shared engine again.
    pub fn set_engine_config(
        &self,
        feature: Option<Feature>,
        config: Option<&EngineConfig>,
    ) -> Result<(), AiError> {
        let key = match feature {
            Some(f) => format!("{ENGINE_KEY}.{}", f.as_str()),
            None => ENGINE_KEY.to_owned(),
        };
        let value = match config {
            Some(c) => {
                c.validate()?;
                let mut c = c.clone();
                c.base_url = c.base_url.trim().trim_end_matches('/').to_owned();
                c.model = c.model.trim().to_owned();
                c.name = c.name.trim().to_owned();
                serde_json::to_string(&c).map_err(|e| AiError::Invalid(e.to_string()))?
            }
            None if feature.is_some() => "null".to_owned(),
            None => serde_json::to_string(&EngineConfig::off())
                .map_err(|e| AiError::Invalid(e.to_string()))?,
        };
        Ok(self.lib.set_setting(&key, &value)?)
    }
}
