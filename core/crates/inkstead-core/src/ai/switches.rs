// SPDX-License-Identifier: GPL-3.0-or-later

//! Turning AI features on and off (AUD-22, Q-AUD-13).
//!
//! One master switch, `ai.enabled`, and one per feature,
//! `ai.feature.<name>`, all in the synced settings document (SYN-10).
//! AI features are **off** until the person turns them on; once on, each
//! feature is on until its own switch is turned off. Off means gone: the
//! apps hide every entry point of a feature whose switch is off, and the
//! core refuses to run it.
//!
//! Recognition (handwriting, OCR, transcription, maths) is not an AI
//! feature here and is never gated by these switches.
//!
//! Privacy: the switches only decide whether a model runs over the notes
//! at all. Even when on, nothing leaves the device unless the person chose
//! an external engine and approved the plan (AUD-20).

use super::config::{EngineKind, Feature};
use super::{AiError, Assistant, Cancel, lock};
use crate::templates::setting_json;

pub const ENABLED_KEY: &str = "ai.enabled";
pub const FEATURE_PREFIX: &str = "ai.feature.";
/// The quiet "Turn on AI features" card was closed (AUD-22 step 5).
pub const CARD_CLOSED_KEY: &str = "ai.card.closed";

/// The features behind the AI switch, in the order Settings lists them.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum AiSwitch {
    /// Summaries (AUD-16).
    Summaries,
    /// Ask about your notes (AUD-17).
    Ask,
    /// Note views (AUD-23).
    NoteViews,
    /// Ask about a selection (AUD-24).
    AskSelection,
    /// Ask during a recording (AUD-25).
    AskRecording,
    /// Listen to a note, conversation style (AUD-26). Plain reading aloud
    /// is not an AI feature and works with the switch off.
    Listen,
    /// Cards and quiz questions from a note (LRN-16, LRN-08).
    GenerateCards,
    /// Writing Tools in text (iPad and iPhone only, ORG-20).
    WritingTools,
}

impl AiSwitch {
    pub const ALL: [AiSwitch; 8] = [
        AiSwitch::Summaries,
        AiSwitch::Ask,
        AiSwitch::NoteViews,
        AiSwitch::AskSelection,
        AiSwitch::AskRecording,
        AiSwitch::Listen,
        AiSwitch::GenerateCards,
        AiSwitch::WritingTools,
    ];

    /// The name in `ai.feature.<name>`.
    pub fn as_str(self) -> &'static str {
        match self {
            AiSwitch::Summaries => "summaries",
            AiSwitch::Ask => "ask",
            AiSwitch::NoteViews => "noteViews",
            AiSwitch::AskSelection => "askSelection",
            AiSwitch::AskRecording => "askRecording",
            AiSwitch::Listen => "listen",
            AiSwitch::GenerateCards => "generateCards",
            AiSwitch::WritingTools => "writingTools",
        }
    }

    pub fn parse(s: &str) -> Option<Self> {
        AiSwitch::ALL.into_iter().find(|f| f.as_str() == s)
    }

    pub fn key(self) -> String {
        format!("{FEATURE_PREFIX}{}", self.as_str())
    }
}

impl Feature {
    /// The switch a feature's requests need, or `None` for what is not an
    /// AI feature here (transcription, "Test connection").
    pub fn switch(self) -> Option<AiSwitch> {
        match self {
            Feature::Summarize => Some(AiSwitch::Summaries),
            Feature::Ask => Some(AiSwitch::Ask),
            Feature::Quiz | Feature::Cards => Some(AiSwitch::GenerateCards),
            Feature::NoteViews => Some(AiSwitch::NoteViews),
            Feature::AskSelection => Some(AiSwitch::AskSelection),
            Feature::AskRecording => Some(AiSwitch::AskRecording),
            Feature::Listen => Some(AiSwitch::Listen),
            Feature::Transcribe | Feature::Test => None,
        }
    }
}

/// Everything the apps need to show or hide AI entry points.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct AiState {
    /// The master switch, after the managed setting.
    pub enabled: bool,
    /// A managed setting turned AI features off and hides the switch
    /// (AUD-20 step 8).
    pub managed_off: bool,
    /// Each feature's own switch, in [`AiSwitch::ALL`] order. Shown only
    /// when `enabled`; the value is kept while the master switch is off.
    pub features: Vec<(AiSwitch, bool)>,
    /// No engine is ready yet: the switches say "Waiting for a model".
    pub waiting_for_model: bool,
    /// Show the quiet "Turn on AI features" card.
    pub show_card: bool,
}

impl AiState {
    /// Whether `switch`'s entry points are shown.
    pub fn shows(&self, switch: AiSwitch) -> bool {
        self.enabled && self.features.iter().any(|(f, on)| *f == switch && *on)
    }
}

/// Cancels of the requests running on this device, so that turning AI
/// off here stops them (AUD-22 edge case: the answer is kept as
/// "interrupted"). A switch turned off on another device arrives through
/// sync and does not stop a request already running here.
#[derive(Default)]
pub(crate) struct Running {
    next: u64,
    list: Vec<(u64, Cancel)>,
}

/// Removes its cancel from [`Running`] when the request ends.
pub(crate) struct RunGuard<'a> {
    owner: &'a Assistant,
    id: u64,
}

impl Drop for RunGuard<'_> {
    fn drop(&mut self) {
        lock(&self.owner.running)
            .list
            .retain(|(i, _)| *i != self.id);
    }
}

fn bool_setting(a: &Assistant, key: &str) -> Option<bool> {
    match setting_json(&a.lib, key) {
        Some(serde_json::Value::Bool(b)) => Some(b),
        _ => None,
    }
}

impl Assistant {
    /// The master switch. Off by default. A library that chose an engine
    /// before AUD-22 existed (`ai.engine` set to anything but "Off") had
    /// AI features on, so it stays on until the person turns it off.
    pub fn ai_enabled(&self) -> bool {
        if self.managed_off() {
            return false;
        }
        match bool_setting(self, ENABLED_KEY) {
            Some(on) => on,
            None => {
                setting_json(&self.lib, super::config::ENGINE_KEY).is_some()
                    && self.engine_config(None).engine != EngineKind::Off
            }
        }
    }

    /// Turns AI features on or off for every device of the library. Off
    /// stops what is being generated on this device.
    pub fn set_ai_enabled(&self, on: bool) -> Result<(), AiError> {
        if on && self.managed_off() {
            return Err(AiError::Blocked(
                "AI features are turned off on this device".into(),
            ));
        }
        self.lib
            .set_setting(ENABLED_KEY, if on { "true" } else { "false" })?;
        if !on {
            self.stop_running();
        }
        Ok(())
    }

    /// A feature's own switch, without the master switch: on unless it
    /// was turned off.
    pub fn feature_switch(&self, switch: AiSwitch) -> bool {
        bool_setting(self, &switch.key()).unwrap_or(true)
    }

    /// Whether `switch` may run: the master switch and its own.
    pub fn feature_on(&self, switch: AiSwitch) -> bool {
        self.ai_enabled() && self.feature_switch(switch)
    }

    pub fn set_feature_switch(&self, switch: AiSwitch, on: bool) -> Result<(), AiError> {
        self.lib
            .set_setting(&switch.key(), if on { "true" } else { "false" })?;
        Ok(())
    }

    /// The managed setting of schools and companies: AI features off and
    /// the switch hidden. A device setting, never synced.
    pub fn set_managed_off(&self, off: bool) {
        *self.managed_off.write().unwrap_or_else(|e| e.into_inner()) = off;
        if off {
            self.stop_running();
        }
    }

    pub fn managed_off(&self) -> bool {
        *self.managed_off.read().unwrap_or_else(|e| e.into_inner())
    }

    /// Closes the "Turn on AI features" card for good (synced).
    pub fn close_ai_card(&self) -> Result<(), AiError> {
        self.lib.set_setting(CARD_CLOSED_KEY, "true")?;
        Ok(())
    }

    /// Whether the shared engine has a model it can run now. An external
    /// engine counts as ready; its key is checked when it is used.
    pub fn model_ready(&self) -> bool {
        match self.engine_config(None).engine {
            EngineKind::Off => false,
            EngineKind::Local => self.local_available(),
            EngineKind::System => self.system_available(),
            EngineKind::OpenaiCompatible | EngineKind::OwnServer => self.external_allowed(),
        }
    }

    /// The engine of a device that has not chosen one (AUD-15 as changed
    /// by AUD-22): "Off" until AI features are on, then "Local model" when
    /// one fits this device.
    pub fn default_engine(&self, ram_bytes: u64) -> EngineKind {
        if !self.ai_enabled() {
            return EngineKind::Off;
        }
        super::config::default_engine(ram_bytes, self.local_available())
    }

    pub fn ai_state(&self) -> AiState {
        let enabled = self.ai_enabled();
        let managed_off = self.managed_off();
        AiState {
            enabled,
            managed_off,
            features: AiSwitch::ALL
                .into_iter()
                .map(|f| (f, self.feature_switch(f)))
                .collect(),
            waiting_for_model: enabled && !self.model_ready(),
            show_card: !enabled
                && !managed_off
                && !bool_setting(self, CARD_CLOSED_KEY).unwrap_or(false),
        }
    }

    /// Fails unless `feature` may run now. Features outside the switch
    /// (transcription, "Test connection") always pass.
    pub fn check_feature(&self, feature: Feature) -> Result<(), AiError> {
        match feature.switch() {
            Some(switch) => self.check_switch(switch),
            None => Ok(()),
        }
    }

    pub fn check_switch(&self, switch: AiSwitch) -> Result<(), AiError> {
        if self.managed_off() {
            return Err(AiError::Blocked(
                "AI features are turned off on this device".into(),
            ));
        }
        if !self.ai_enabled() {
            return Err(AiError::NotAvailable("AI features are off".into()));
        }
        if !self.feature_switch(switch) {
            return Err(AiError::NotAvailable(format!(
                "{} is turned off",
                switch.as_str()
            )));
        }
        Ok(())
    }

    /// The downloaded local models' size on this device, for "Also remove
    /// the downloaded models (2.1 GB)".
    pub fn downloaded_models_bytes(&self) -> u64 {
        self.lib
            .local_models(0)
            .iter()
            .filter_map(|m| m.installed.as_ref())
            .map(|i| i.size)
            .sum()
    }

    /// Removes every downloaded local model from this device. The models
    /// never sync, so other devices keep theirs.
    pub fn remove_downloaded_models(&self) -> Result<u32, AiError> {
        self.unload_local_models();
        let mut n = 0;
        for m in self.lib.local_models(0) {
            if m.installed.is_some() {
                self.lib.delete_local_model(&m.id)?;
                n += 1;
            }
        }
        Ok(n)
    }

    /// Registers `cancel` as a request running on this device until the
    /// guard drops.
    pub(crate) fn track(&self, cancel: &Cancel) -> RunGuard<'_> {
        let mut running = lock(&self.running);
        running.next += 1;
        let id = running.next;
        running.list.push((id, cancel.clone()));
        RunGuard { owner: self, id }
    }

    fn stop_running(&self) {
        for (_, c) in &lock(&self.running).list {
            c.cancel();
        }
    }
}
