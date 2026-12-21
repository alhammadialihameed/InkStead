// SPDX-License-Identifier: GPL-3.0-or-later

//! Recorded touch sequences (ADR 0001): what the apps reported to the
//! touch model, saved as JSON so a gesture that went wrong on a device can
//! be played back in the core's tests. The format is described in
//! `docs/perf/touch-recordings.md`; the recordings live in
//! `core/crates/inkstead-core/tests/fixtures/touch/`.

use std::path::{Path, PathBuf};
use std::time::{Duration, Instant};

use serde::{Deserialize, Serialize};

use crate::error::{Error, Result};
use crate::touch::{Hand, HoldToShape, Meaning, Phase, Pointer, Touch, TouchModel, TouchSettings};

/// One reported touch: id, pointer, phase, x, y, contact radius (pt, or
/// null), time (ms), and whether an object was under it.
#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
pub struct RecordedTouch(
    pub u64,
    pub PointerName,
    pub PhaseName,
    pub f64,
    pub f64,
    pub Option<f64>,
    pub f64,
    #[serde(default)] pub bool,
);

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum PointerName {
    Pen,
    Finger,
    Mouse,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum PhaseName {
    Down,
    Move,
    Up,
    Cancel,
}

/// A meaning by name, as in the recordings' expectations.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum MeaningName {
    DrawingStroke,
    Scroll,
    Palm,
    HeldFinger,
    ObjectTap,
    LongPress,
}

/// What a touch model knows about its page next to the settings.
#[derive(Clone, Copy, Debug)]
pub struct RecordedPage {
    pub whiteboard: bool,
    pub writing_hand: Option<Hand>,
}

/// The settings a recording was made with.
#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct RecordedSettings {
    pub finger_drawing: bool,
    pub palm_radius_pt: f64,
    pub undo_tap: bool,
    pub redo_tap: bool,
    pub read_mode: bool,
    pub hold_to_shape: HoldName,
    pub whiteboard: bool,
    /// The writing hand, when the recording was made with one; left out of
    /// the file without one, so older recordings read the same.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub writing_hand: Option<HandName>,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum HandName {
    Left,
    Right,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum HoldName {
    Off,
    Short,
    Long,
}

impl Default for RecordedSettings {
    fn default() -> Self {
        let s = TouchSettings::default();
        RecordedSettings {
            finger_drawing: s.finger_drawing,
            palm_radius_pt: s.palm_radius_pt,
            undo_tap: s.undo_tap,
            redo_tap: s.redo_tap,
            read_mode: s.read_mode,
            hold_to_shape: s.hold_to_shape.into(),
            whiteboard: false,
            writing_hand: None,
        }
    }
}

/// What the meanings of some touches must be. `id` and `pointer` narrow
/// the touches the rule looks at; then `exact` gives every meaning in
/// order, `only` the meanings allowed and `never` the ones forbidden.
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Expectation {
    #[serde(skip_serializing_if = "Option::is_none")]
    pub id: Option<u64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub pointer: Option<PointerName>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub exact: Option<Vec<MeaningName>>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub only: Option<Vec<MeaningName>>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub never: Option<Vec<MeaningName>>,
}

/// A recorded touch sequence with what it should mean.
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Recording {
    /// What the person did, in a sentence.
    pub about: String,
    /// The GitHub issue it belongs to, if any.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub issue: Option<u32>,
    /// Where it was recorded ("iPad Pro 13 (M4), Apple Pencil Pro", "made by
    /// hand").
    pub source: String,
    pub settings: RecordedSettings,
    pub touches: Vec<RecordedTouch>,
    /// What the app decided when it was recorded.
    #[serde(skip_serializing_if = "Vec::is_empty")]
    pub recorded_meanings: Vec<MeaningName>,
    pub expect: Vec<Expectation>,
    /// A known bug: the recording fails until the issue is fixed.
    #[serde(skip_serializing_if = "std::ops::Not::not")]
    pub known_failure: bool,
}

/// The meanings a recording gets, with how long each call took.
pub struct Played {
    pub meanings: Vec<Meaning>,
    pub times: Vec<Duration>,
}

impl Recording {
    pub fn from_json(json: &str) -> Result<Recording> {
        serde_json::from_str(json).map_err(|e| Error::InvalidArgument(e.to_string()))
    }

    pub fn load(path: &Path) -> Result<Recording> {
        let json = std::fs::read_to_string(path)
            .map_err(|e| Error::InvalidArgument(format!("{}: {e}", path.display())))?;
        Recording::from_json(&json)
    }

    pub fn to_json(&self) -> String {
        serde_json::to_string_pretty(self).unwrap_or_default()
    }

    /// Plays the touches through a fresh touch model with the recording's
    /// settings.
    pub fn play(&self) -> Played {
        let mut model = TouchModel::new();
        model.set_settings(self.settings.into());
        model.set_whiteboard(self.settings.whiteboard);
        model.set_writing_hand(self.settings.writing_hand.map(Into::into));
        let mut played = Played {
            meanings: Vec::with_capacity(self.touches.len()),
            times: Vec::with_capacity(self.touches.len()),
        };
        for t in &self.touches {
            let touch = t.to_touch();
            let start = Instant::now();
            let meaning = model.touch(touch);
            played.times.push(start.elapsed());
            played.meanings.push(meaning);
        }
        played
    }

    /// Checks the meanings against the expectations; the first broken one
    /// is described in the error.
    pub fn check(&self, meanings: &[Meaning]) -> std::result::Result<(), String> {
        for (n, rule) in self.expect.iter().enumerate() {
            let got: Vec<MeaningName> = self
                .touches
                .iter()
                .zip(meanings)
                .filter(|(t, _)| rule.id.is_none_or(|id| t.0 == id))
                .filter(|(t, _)| rule.pointer.is_none_or(|p| t.1 == p))
                .map(|(_, &m)| m.into())
                .collect();
            if let Some(exact) = &rule.exact
                && &got != exact
            {
                return Err(format!("rule {n}: expected {exact:?}, got {got:?}"));
            }
            if let Some(only) = &rule.only
                && let Some(bad) = got.iter().find(|m| !only.contains(m))
            {
                return Err(format!(
                    "rule {n}: only {only:?} allowed, got {bad:?} in {got:?}"
                ));
            }
            if let Some(never) = &rule.never
                && let Some(bad) = got.iter().find(|m| never.contains(m))
            {
                return Err(format!("rule {n}: {bad:?} is never allowed, got {got:?}"));
            }
        }
        Ok(())
    }
}

/// One touch played back the way a page plays it (the replay the apps
/// repeat through their own touch models): what it means, and the answers
/// to what the page asks after it. After a finger moves, the page asks
/// whether it is a long press and whether scrolling waits; after a drawing
/// stroke moves, how long until it becomes a shape (hold to shape).
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct ReplayStep {
    pub meaning: MeaningName,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub long_press: Option<bool>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub scroll_blocked: Option<bool>,
    /// Asked: `Some(None)` when nothing can become a shape, else the ms
    /// left (zero: it becomes one now).
    #[serde(
        default,
        skip_serializing_if = "Option::is_none",
        with = "asked_number"
    )]
    pub shape_hold_in: Option<Option<f64>>,
}

/// `Option<Option<f64>>` as absent / `null` / a number.
mod asked_number {
    use serde::{Deserialize, Deserializer, Serializer};

    pub fn serialize<S: Serializer>(v: &Option<Option<f64>>, s: S) -> Result<S::Ok, S::Error> {
        match v {
            Some(Some(n)) => s.serialize_f64(*n),
            _ => s.serialize_none(),
        }
    }

    pub fn deserialize<'de, D: Deserializer<'de>>(d: D) -> Result<Option<Option<f64>>, D::Error> {
        Ok(Some(Option::<f64>::deserialize(d)?))
    }
}

impl Recording {
    /// Plays the recording as a page does (see [`ReplayStep`]).
    pub fn replay(&self) -> Vec<ReplayStep> {
        let mut model = TouchModel::new();
        model.set_settings(self.settings.into());
        model.set_whiteboard(self.settings.whiteboard);
        model.set_writing_hand(self.settings.writing_hand.map(Into::into));
        self.touches
            .iter()
            .map(|t| {
                let meaning = model.touch(t.to_touch());
                let finger_move = t.1 == PointerName::Finger && t.2 == PhaseName::Move;
                let stroke_move = meaning == Meaning::DrawingStroke && t.2 == PhaseName::Move;
                ReplayStep {
                    meaning: meaning.into(),
                    long_press: finger_move.then(|| model.long_press(t.6)),
                    scroll_blocked: finger_move.then(|| model.scroll_blocked(t.6)),
                    shape_hold_in: stroke_move.then(|| {
                        model
                            .shape_hold_in(t.6)
                            .map(|v| (v * 1000.0).round() / 1000.0)
                    }),
                }
            })
            .collect()
    }
}

impl RecordedTouch {
    pub fn to_touch(self) -> Touch {
        Touch {
            id: self.0,
            pointer: self.1.into(),
            phase: self.2.into(),
            at: (self.3, self.4),
            radius: self.5,
            t_ms: self.6,
            on_object: self.7,
        }
    }

    pub fn from_touch(t: &Touch) -> Self {
        RecordedTouch(
            t.id,
            t.pointer.into(),
            t.phase.into(),
            round(t.at.0),
            round(t.at.1),
            t.radius.map(round),
            round(t.t_ms),
            t.on_object,
        )
    }
}

fn round(v: f64) -> f64 {
    (v * 100.0).round() / 100.0
}

/// Saves the touches the model sees, one file per gesture: from the first
/// touch landing until every touch has lifted.
#[derive(Clone, Debug)]
pub struct Recorder {
    dir: PathBuf,
    current: Recording,
    saved: u32,
}

impl Recorder {
    pub fn new(dir: impl Into<PathBuf>) -> Self {
        Recorder {
            dir: dir.into(),
            current: Recording::default(),
            saved: 0,
        }
    }

    /// Notes a touch and what it meant; when `all_lifted`, writes the
    /// gesture to a file and starts the next one. Returns the file written.
    pub fn note(
        &mut self,
        touch: &Touch,
        meaning: Meaning,
        settings: TouchSettings,
        page: RecordedPage,
        all_lifted: bool,
    ) -> Option<PathBuf> {
        if self.current.touches.is_empty() {
            let mut settings: RecordedSettings = settings.into();
            settings.whiteboard = page.whiteboard;
            settings.writing_hand = page.writing_hand.map(Into::into);
            self.current.settings = settings;
            self.current.source = "recorded in the app".into();
        }
        self.current.touches.push(RecordedTouch::from_touch(touch));
        self.current.recorded_meanings.push(meaning.into());
        if !all_lifted {
            return None;
        }
        self.flush()
    }

    /// Writes the gesture so far, if any, and starts the next one.
    pub fn flush(&mut self) -> Option<PathBuf> {
        if self.current.touches.is_empty() {
            return None;
        }
        let recording = std::mem::take(&mut self.current);
        self.saved += 1;
        let stamp = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .map(|d| d.as_millis())
            .unwrap_or(0);
        let path = self
            .dir
            .join(format!("touches-{stamp}-{:03}.json", self.saved));
        std::fs::create_dir_all(&self.dir).ok()?;
        crate::util::write_atomic(&path, recording.to_json().as_bytes()).ok()?;
        Some(if path.is_file() {
            path
        } else {
            crate::vault::files::age_path(&path)
        })
    }
}

impl From<PointerName> for Pointer {
    fn from(p: PointerName) -> Self {
        match p {
            PointerName::Pen => Pointer::Pen,
            PointerName::Finger => Pointer::Finger,
            PointerName::Mouse => Pointer::Mouse,
        }
    }
}

impl From<Pointer> for PointerName {
    fn from(p: Pointer) -> Self {
        match p {
            Pointer::Pen => PointerName::Pen,
            Pointer::Finger => PointerName::Finger,
            Pointer::Mouse => PointerName::Mouse,
        }
    }
}

impl From<PhaseName> for Phase {
    fn from(p: PhaseName) -> Self {
        match p {
            PhaseName::Down => Phase::Down,
            PhaseName::Move => Phase::Move,
            PhaseName::Up => Phase::Up,
            PhaseName::Cancel => Phase::Cancel,
        }
    }
}

impl From<Phase> for PhaseName {
    fn from(p: Phase) -> Self {
        match p {
            Phase::Down => PhaseName::Down,
            Phase::Move => PhaseName::Move,
            Phase::Up => PhaseName::Up,
            Phase::Cancel => PhaseName::Cancel,
        }
    }
}

impl From<Meaning> for MeaningName {
    fn from(m: Meaning) -> Self {
        match m {
            Meaning::DrawingStroke => MeaningName::DrawingStroke,
            Meaning::Scroll => MeaningName::Scroll,
            Meaning::Palm => MeaningName::Palm,
            Meaning::HeldFinger => MeaningName::HeldFinger,
            Meaning::ObjectTap => MeaningName::ObjectTap,
            Meaning::LongPress => MeaningName::LongPress,
        }
    }
}

impl From<HoldToShape> for HoldName {
    fn from(h: HoldToShape) -> Self {
        match h {
            HoldToShape::Off => HoldName::Off,
            HoldToShape::Short => HoldName::Short,
            HoldToShape::Long => HoldName::Long,
        }
    }
}

impl From<HandName> for Hand {
    fn from(h: HandName) -> Self {
        match h {
            HandName::Left => Hand::Left,
            HandName::Right => Hand::Right,
        }
    }
}

impl From<Hand> for HandName {
    fn from(h: Hand) -> Self {
        match h {
            Hand::Left => HandName::Left,
            Hand::Right => HandName::Right,
        }
    }
}

impl From<TouchSettings> for RecordedSettings {
    fn from(s: TouchSettings) -> Self {
        RecordedSettings {
            finger_drawing: s.finger_drawing,
            palm_radius_pt: s.palm_radius_pt,
            undo_tap: s.undo_tap,
            redo_tap: s.redo_tap,
            read_mode: s.read_mode,
            hold_to_shape: s.hold_to_shape.into(),
            whiteboard: false,
            writing_hand: None,
        }
    }
}

impl From<RecordedSettings> for TouchSettings {
    fn from(s: RecordedSettings) -> Self {
        TouchSettings {
            finger_drawing: s.finger_drawing,
            palm_radius_pt: s.palm_radius_pt,
            undo_tap: s.undo_tap,
            redo_tap: s.redo_tap,
            read_mode: s.read_mode,
            hold_to_shape: match s.hold_to_shape {
                HoldName::Off => HoldToShape::Off,
                HoldName::Short => HoldToShape::Short,
                HoldName::Long => HoldToShape::Long,
            },
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn finger(id: u64, phase: Phase, y: f64, t_ms: f64) -> Touch {
        Touch {
            id,
            pointer: Pointer::Finger,
            phase,
            at: (300.0, y),
            radius: Some(12.0),
            t_ms,
            on_object: false,
        }
    }

    #[test]
    fn a_gesture_is_saved_and_plays_back_the_same() {
        let dir = tempfile::tempdir().unwrap();
        let mut model = TouchModel::new();
        model.record_to(Some(dir.path().to_path_buf()));
        model.touch(finger(1, Phase::Down, 500.0, 0.0));
        model.touch(finger(1, Phase::Move, 420.0, 16.0));
        model.touch(finger(1, Phase::Up, 400.0, 32.0));
        let files: Vec<_> = std::fs::read_dir(dir.path()).unwrap().collect();
        assert_eq!(files.len(), 1);
        let recording = Recording::load(&files[0].as_ref().unwrap().path()).unwrap();
        assert_eq!(recording.touches.len(), 3);
        assert_eq!(recording.recorded_meanings, [MeaningName::Scroll; 3]);
        let played = recording.play();
        let names: Vec<MeaningName> = played.meanings.iter().map(|&m| m.into()).collect();
        assert_eq!(names, recording.recorded_meanings);
    }

    #[test]
    fn expectations_name_the_broken_rule() {
        let recording = Recording::from_json(
            r#"{"touches": [[1, "finger", "down", 300, 500, 12, 0],
                            [1, "finger", "up", 300, 400, 12, 40]],
                "expect": [{"pointer": "finger", "never": ["drawing_stroke"]},
                           {"id": 1, "exact": ["scroll", "drawing_stroke"]}]}"#,
        )
        .unwrap();
        let played = recording.play();
        let err = recording.check(&played.meanings).unwrap_err();
        assert!(err.starts_with("rule 1:"), "{err}");
    }
}
