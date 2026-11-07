// SPDX-License-Identifier: GPL-3.0-or-later

//! The study document (LRN-04, LRN-05): the review history and the FSRS
//! presets of a library, synced like every other document and mirrored to
//! readable files in `.inkstead/study/`.
//!
//! Document `study`:
//!
//! - `meta` (map): `schema`.
//! - `reviews` (array): one map per event, in the order they were added:
//!   `card`, `deck`, `t` (Unix ms), `rating` (0 to 4), `kind`, `elapsed`
//!   (days since the card's previous review), `ms` (time spent, at most
//!   60 000), `dev` (device id), and for ratings `due` (Unix ms) and `n`
//!   (the card's ratings before this one, to tell whether `due` was worked
//!   out from the same history), for `bury` `until` (Unix ms).
//! - `presets` (map): preset name to its JSON (see [`Preset`]).
//! - `quizResults` (array, LRN-08): one map per finished quiz: `quiz` (the
//!   quiz file or `deck:<deck>`), `t` (Unix ms), `score`, `of`, `wrong`
//!   (the questions answered wrong), `dev`.
//! - `timer` (map, LRN-09): the running study timer, one per library: see
//!   [`super::timer`].
//! - `sessions` (array, LRN-09): one map per finished timer block:
//!   `subject`, `start` (Unix ms), `min`, `kind` (`focus` or `stopwatch`),
//!   `dev`.
//!
//! Files: `reviews-<year>.jsonl` (one line per event, the only study file
//! that cannot be rebuilt, so it is in every backup) and `fsrs.json`.

use std::collections::BTreeMap;
use std::fs;
use std::io::Write;
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex};

use serde::{Deserialize, Serialize};
use serde_json::Value;
use yrs::{Any, Array, ArrayRef, Map, MapRef, Out, Transact};

use crate::crdt::log::CrdtLog;
use crate::crdt::{DocState, SCHEMA, origin};
use crate::doc::get_str;
use crate::error::Result;
use crate::util::{any_to_json, json_to_any};

/// Document id of the study state.
pub const STUDY_DOC: &str = "study";

/// Folder of the study files, below the library root.
pub const STUDY_DIR: &str = ".inkstead/study";

/// What an event in the history records.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash, PartialOrd, Ord, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum EventKind {
    /// A rating of a new or learning card.
    Learn,
    /// A rating of a card in review.
    Review,
    /// A rating of a forgotten card in its relearning steps.
    Relearn,
    /// A due date set by hand (`due`).
    Manual,
    Suspend,
    Unsuspend,
    /// Hidden until `until`.
    Bury,
    /// Back to new.
    Reset,
    /// Marked with the star; the schedule is not touched.
    Star,
    Unstar,
}

impl EventKind {
    pub fn as_str(self) -> &'static str {
        match self {
            EventKind::Learn => "learn",
            EventKind::Review => "review",
            EventKind::Relearn => "relearn",
            EventKind::Manual => "manual",
            EventKind::Suspend => "suspend",
            EventKind::Unsuspend => "unsuspend",
            EventKind::Bury => "bury",
            EventKind::Reset => "reset",
            EventKind::Star => "star",
            EventKind::Unstar => "unstar",
        }
    }

    pub fn parse(s: &str) -> Option<EventKind> {
        Some(match s {
            "learn" => EventKind::Learn,
            "review" => EventKind::Review,
            "relearn" => EventKind::Relearn,
            "manual" => EventKind::Manual,
            "suspend" => EventKind::Suspend,
            "unsuspend" => EventKind::Unsuspend,
            "bury" => EventKind::Bury,
            "reset" => EventKind::Reset,
            "star" => EventKind::Star,
            "unstar" => EventKind::Unstar,
            _ => return None,
        })
    }

    /// True for the three kinds that carry a rating.
    pub fn is_rating(self) -> bool {
        matches!(
            self,
            EventKind::Learn | EventKind::Review | EventKind::Relearn
        )
    }
}

/// One event of the review history.
#[derive(Clone, Debug, PartialEq)]
pub struct ReviewEvent {
    pub card: String,
    pub deck: String,
    /// Unix ms.
    pub t: i64,
    /// 1 Again, 2 Hard, 3 Good, 4 Easy; 0 for events without a rating.
    pub rating: u8,
    pub kind: EventKind,
    /// Days since the card's previous rating.
    pub elapsed: f64,
    /// Time spent on the card, at most 60 000.
    pub ms: u32,
    pub dev: String,
    /// The due time worked out when the rating was given (Unix ms).
    pub due: Option<i64>,
    /// The card's ratings before this one when it was given.
    pub n: Option<u32>,
    /// For `bury`: hidden until (Unix ms).
    pub until: Option<i64>,
}

/// Most time counted for one card (LRN-05).
pub const MAX_MS: u32 = 60_000;

impl ReviewEvent {
    fn to_json(&self) -> Value {
        let mut m = serde_json::Map::new();
        m.insert("card".into(), Value::from(self.card.clone()));
        m.insert("deck".into(), Value::from(self.deck.clone()));
        m.insert("t".into(), Value::from(self.t));
        if self.kind.is_rating() {
            m.insert("rating".into(), Value::from(self.rating));
        }
        m.insert("kind".into(), Value::from(self.kind.as_str()));
        if self.kind.is_rating() {
            m.insert(
                "elapsed".into(),
                Value::from((self.elapsed * 100.0).round() / 100.0),
            );
            m.insert("ms".into(), Value::from(self.ms));
        }
        m.insert("dev".into(), Value::from(self.dev.clone()));
        if let Some(d) = self.due {
            m.insert("due".into(), Value::from(d));
        }
        if let Some(n) = self.n {
            m.insert("n".into(), Value::from(n));
        }
        if let Some(u) = self.until {
            m.insert("until".into(), Value::from(u));
        }
        Value::Object(m)
    }

    fn from_json(v: &Value) -> Option<ReviewEvent> {
        let o = v.as_object()?;
        let s = |k: &str| o.get(k).and_then(Value::as_str).map(str::to_owned);
        let i = |k: &str| o.get(k).and_then(Value::as_f64).map(|f| f as i64);
        // `t` is Unix ms in the document, RFC 3339 in the files.
        let t = match o.get("t")? {
            Value::String(s) => parse_time(s)?,
            other => other.as_f64()? as i64,
        };
        let kind = EventKind::parse(&s("kind")?)?;
        let rating = i("rating").unwrap_or(0).clamp(0, 4) as u8;
        if kind.is_rating() && rating == 0 {
            return None;
        }
        let time = |k: &str| match o.get(k) {
            Some(Value::String(s)) => parse_time(s),
            Some(other) => other.as_f64().map(|f| f as i64),
            None => None,
        };
        Some(ReviewEvent {
            card: s("card")?,
            deck: s("deck").unwrap_or_default(),
            t,
            rating,
            kind,
            elapsed: o.get("elapsed").and_then(Value::as_f64).unwrap_or(0.0),
            ms: (i("ms").unwrap_or(0).clamp(0, i64::from(MAX_MS))) as u32,
            dev: s("dev").unwrap_or_default(),
            due: time("due"),
            n: i("n").map(|n| n.max(0) as u32),
            until: time("until"),
        })
    }

    /// The line in `reviews-<year>.jsonl`, with times in RFC 3339.
    pub fn to_line(&self) -> String {
        let mut v = self.to_json();
        if let Some(o) = v.as_object_mut() {
            o.insert("t".into(), Value::from(rfc3339_ms(self.t)));
            for k in ["due", "until"] {
                if let Some(ms) = o.get(k).and_then(Value::as_i64) {
                    o.insert(k.into(), Value::from(rfc3339_ms(ms)));
                }
            }
        }
        v.to_string()
    }

    /// Reads a line of `reviews-<year>.jsonl`.
    pub fn from_line(line: &str) -> Option<ReviewEvent> {
        ReviewEvent::from_json(&serde_json::from_str(line).ok()?)
    }

    /// The order every device replays events in.
    pub fn sort_key(&self) -> (i64, &str, &str, EventKind) {
        (self.t, self.dev.as_str(), self.card.as_str(), self.kind)
    }
}

/// RFC 3339 UTC with milliseconds when there are any.
fn rfc3339_ms(ms: i64) -> String {
    let base = crate::util::rfc3339_utc(ms);
    let frac = ms.rem_euclid(1000);
    if frac == 0 {
        base
    } else {
        format!("{}.{frac:03}Z", base.trim_end_matches('Z'))
    }
}

fn parse_time(s: &str) -> Option<i64> {
    chrono::DateTime::parse_from_rfc3339(s)
        .ok()
        .map(|d| d.timestamp_millis())
}

/// The FSRS settings of one preset (LRN-04).
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct Preset {
    /// The 21 FSRS-6 parameters; empty for the defaults.
    pub w: Vec<f32>,
    /// Target retention, 0.70 to 0.97.
    pub retention: f32,
    /// Decks this preset applies to (and their subdecks).
    pub decks: Vec<String>,
    pub new_per_day: u32,
    pub reviews_per_day: u32,
    /// Learning steps in minutes.
    pub learning_steps: Vec<u32>,
    pub relearning_steps: Vec<u32>,
    pub max_interval: u32,
    /// `reviews-first`, `mixed` or `new-first`.
    pub order: String,
    /// 4 or 2 buttons.
    pub buttons: u8,
    pub auto_train: bool,
    /// Ratings counted when the parameters were last trained.
    pub trained_at_reviews: u32,
    /// When they were last trained (Unix ms).
    pub trained_at: i64,
    /// Prediction error (RMSE over bins) before and after training.
    pub error_before: Option<f32>,
    pub error_after: Option<f32>,
}

impl Default for Preset {
    fn default() -> Self {
        Preset {
            w: Vec::new(),
            retention: 0.9,
            decks: Vec::new(),
            new_per_day: 20,
            reviews_per_day: 200,
            learning_steps: vec![1, 10],
            relearning_steps: vec![10],
            max_interval: 36_500,
            order: "reviews-first".into(),
            buttons: 4,
            auto_train: true,
            trained_at_reviews: 0,
            trained_at: 0,
            error_before: None,
            error_after: None,
        }
    }
}

impl Preset {
    /// The preset with its values brought into range.
    pub fn clamped(mut self) -> Preset {
        self.retention = self.retention.clamp(0.70, 0.97);
        self.max_interval = self.max_interval.clamp(1, 36_500);
        self.learning_steps.retain(|m| *m > 0);
        self.relearning_steps.retain(|m| *m > 0);
        if self.buttons != 2 {
            self.buttons = 4;
        }
        if !matches!(self.order.as_str(), "reviews-first" | "mixed" | "new-first") {
            self.order = "reviews-first".into();
        }
        if self.w.len() != 21 || self.w.iter().any(|v| !v.is_finite()) {
            self.w.clear();
        }
        self
    }
}

/// The name of the preset every deck without one of its own uses.
pub const DEFAULT_PRESET: &str = "Default";

pub(crate) struct StudyDoc {
    state: DocState,
    meta: MapRef,
    reviews: ArrayRef,
    presets: MapRef,
    quiz_results: ArrayRef,
    pub(crate) timer: MapRef,
    sessions: ArrayRef,
}

impl StudyDoc {
    pub fn load(log: &CrdtLog) -> Result<StudyDoc> {
        let mut roots = None;
        let state = DocState::load(log, STUDY_DOC.to_owned(), |doc| {
            roots = Some((
                doc.get_or_insert_map("meta"),
                doc.get_or_insert_array("reviews"),
                doc.get_or_insert_map("presets"),
                doc.get_or_insert_array("quizResults"),
                doc.get_or_insert_map("timer"),
                doc.get_or_insert_array("sessions"),
            ));
        })?;
        let Some((meta, reviews, presets, quiz_results, timer, sessions)) = roots else {
            unreachable!("roots are created by DocState::load");
        };
        Ok(StudyDoc {
            state,
            meta,
            reviews,
            presets,
            quiz_results,
            timer,
            sessions,
        })
    }

    pub fn is_new(&self) -> bool {
        self.state.is_new()
    }

    /// Every event, in replay order.
    pub fn events(&self) -> Vec<ReviewEvent> {
        let txn = self.state.doc.transact();
        let mut out: Vec<ReviewEvent> = self
            .reviews
            .iter(&txn)
            .filter_map(|v| match v {
                Out::Any(a) => ReviewEvent::from_json(&any_to_json(&a)),
                _ => None,
            })
            .collect();
        out.sort_by(|a, b| a.sort_key().cmp(&b.sort_key()));
        // The same event twice (restored from the files on two devices)
        // counts once.
        out.dedup_by(|a, b| a.sort_key() == b.sort_key() && a.rating == b.rating);
        out
    }

    /// Adds events and writes them to the log.
    pub fn push(&self, log: &CrdtLog, events: &[ReviewEvent]) -> Result<()> {
        if events.is_empty() {
            return Ok(());
        }
        {
            let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
            self.meta.insert(&mut txn, "schema", Any::from(SCHEMA));
            for e in events {
                self.reviews.push_back(&mut txn, json_to_any(&e.to_json()));
            }
        }
        self.state.flush(log)
    }

    /// Takes out the last event this device added that matches `pred`
    /// (undo). Returns it.
    pub fn remove_last(
        &self,
        log: &CrdtLog,
        pred: impl Fn(&ReviewEvent) -> bool,
    ) -> Result<Option<ReviewEvent>> {
        let found = {
            let txn = self.state.doc.transact();
            let all: Vec<(u32, ReviewEvent)> = self
                .reviews
                .iter(&txn)
                .enumerate()
                .filter_map(|(i, v)| match v {
                    Out::Any(a) => ReviewEvent::from_json(&any_to_json(&a)).map(|e| (i as u32, e)),
                    _ => None,
                })
                .collect();
            all.into_iter().rev().find(|(_, e)| pred(e))
        };
        let Some((index, event)) = found else {
            return Ok(None);
        };
        {
            let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
            self.reviews.remove(&mut txn, index);
        }
        self.state.flush(log)?;
        Ok(Some(event))
    }

    pub fn presets(&self) -> BTreeMap<String, Preset> {
        let txn = self.state.doc.transact();
        let mut out: BTreeMap<String, Preset> = self
            .presets
            .keys(&txn)
            .filter_map(|k| {
                let json = get_str(&self.presets, &txn, k)?;
                let p: Preset = serde_json::from_str(&json).ok()?;
                Some((k.to_owned(), p.clamped()))
            })
            .collect();
        out.entry(DEFAULT_PRESET.to_owned()).or_default();
        out
    }

    pub fn set_preset(&self, log: &CrdtLog, name: &str, preset: &Preset) -> Result<()> {
        let json = serde_json::to_string(preset).unwrap_or_default();
        {
            let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
            self.meta.insert(&mut txn, "schema", Any::from(SCHEMA));
            self.presets
                .insert(&mut txn, name, crate::doc::any_string(&json));
        }
        self.state.flush(log)
    }

    pub fn remove_preset(&self, log: &CrdtLog, name: &str) -> Result<()> {
        {
            let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
            self.presets.remove(&mut txn, name);
        }
        self.state.flush(log)
    }

    /// Every finished quiz, oldest first.
    pub fn quiz_results(&self) -> Vec<Value> {
        let txn = self.state.doc.transact();
        let mut out: Vec<Value> = self
            .quiz_results
            .iter(&txn)
            .filter_map(|v| match v {
                Out::Any(a) => Some(any_to_json(&a)),
                _ => None,
            })
            .collect();
        out.sort_by_key(|v| v.get("t").and_then(Value::as_i64).unwrap_or(0));
        out
    }

    pub fn push_quiz_result(&self, log: &CrdtLog, result: &Value) -> Result<()> {
        {
            let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
            self.meta.insert(&mut txn, "schema", Any::from(SCHEMA));
            self.quiz_results.push_back(&mut txn, json_to_any(result));
        }
        self.state.flush(log)
    }

    /// The timer as JSON (`{}` when none ever ran).
    pub fn timer(&self) -> Value {
        let txn = self.state.doc.transact();
        let mut m = serde_json::Map::new();
        for (k, v) in self.timer.iter(&txn) {
            if let Out::Any(a) = v {
                m.insert(k.to_owned(), any_to_json(&a));
            }
        }
        Value::Object(m)
    }

    /// Replaces the timer's fields.
    pub fn set_timer(&self, log: &CrdtLog, value: &Value) -> Result<()> {
        {
            let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
            self.meta.insert(&mut txn, "schema", Any::from(SCHEMA));
            let keys: Vec<String> = self.timer.keys(&txn).map(str::to_owned).collect();
            for k in keys {
                if value.get(&k).is_none() {
                    self.timer.remove(&mut txn, &k);
                }
            }
            if let Some(o) = value.as_object() {
                for (k, v) in o {
                    self.timer.insert(&mut txn, k.as_str(), json_to_any(v));
                }
            }
        }
        self.state.flush(log)
    }

    /// Every finished timer block, oldest first.
    pub fn sessions(&self) -> Vec<Value> {
        let txn = self.state.doc.transact();
        let mut out: Vec<Value> = self
            .sessions
            .iter(&txn)
            .filter_map(|v| match v {
                Out::Any(a) => Some(any_to_json(&a)),
                _ => None,
            })
            .collect();
        out.sort_by_key(|v| v.get("start").and_then(Value::as_i64).unwrap_or(0));
        out
    }

    pub fn push_session(&self, log: &CrdtLog, session: &Value) -> Result<()> {
        {
            let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
            self.meta.insert(&mut txn, "schema", Any::from(SCHEMA));
            self.sessions.push_back(&mut txn, json_to_any(session));
        }
        self.state.flush(log)
    }

    pub fn apply_logged(&self, update: &[u8]) -> Result<()> {
        self.state.apply_logged(update)
    }
}

/// Lazily loaded study document, shared by a library.
#[derive(Default)]
pub(crate) struct StudySlot(Mutex<Option<Arc<StudyDoc>>>);

impl StudySlot {
    pub fn get(&self, log: &CrdtLog, root: &Path) -> Result<Arc<StudyDoc>> {
        let mut slot = self.0.lock().unwrap_or_else(|e| e.into_inner());
        if let Some(s) = slot.as_ref() {
            return Ok(Arc::clone(s));
        }
        let doc = Arc::new(StudyDoc::load(log)?);
        if doc.is_new() {
            // Only the files are left (a library copied without its log):
            // their history comes back into the document.
            let events = read_files(root);
            if !events.is_empty() {
                doc.push(log, &events)?;
            }
        }
        *slot = Some(Arc::clone(&doc));
        Ok(doc)
    }
}

fn year_of(ms: i64) -> i32 {
    use chrono::Datelike;
    chrono::DateTime::from_timestamp_millis(ms).map_or(1970, |d| d.year())
}

/// `reviews-<year>.jsonl` of the year of `t`.
pub(crate) fn year_file(root: &Path, t: i64) -> PathBuf {
    root.join(STUDY_DIR)
        .join(format!("reviews-{}.jsonl", year_of(t)))
}

/// Adds lines for new events to their year files.
pub(crate) fn append_files(root: &Path, events: &[ReviewEvent]) {
    for e in events {
        let path = year_file(root, e.t);
        if let Some(dir) = path.parent() {
            let _ = fs::create_dir_all(dir);
        }
        if let Ok(mut f) = fs::OpenOptions::new().create(true).append(true).open(&path) {
            let _ = writeln!(f, "{}", e.to_line());
        }
    }
}

/// Adds one line to a file in `.inkstead/study/`.
pub(crate) fn append_line(root: &Path, name: &str, line: &str) {
    let dir = root.join(STUDY_DIR);
    let _ = fs::create_dir_all(&dir);
    if let Ok(mut f) = fs::OpenOptions::new()
        .create(true)
        .append(true)
        .open(dir.join(name))
    {
        let _ = writeln!(f, "{line}");
    }
}

/// Writes every year file again from `events` (after an undo or events
/// from another device).
pub(crate) fn write_files(root: &Path, events: &[ReviewEvent]) {
    let mut years: BTreeMap<i32, String> = BTreeMap::new();
    for e in events {
        let s = years.entry(year_of(e.t)).or_default();
        s.push_str(&e.to_line());
        s.push('\n');
    }
    let dir = root.join(STUDY_DIR);
    // Years left without events lose their file.
    if let Ok(entries) = fs::read_dir(&dir) {
        for entry in entries.flatten() {
            let name = entry.file_name().to_string_lossy().into_owned();
            if let Some(y) = name
                .strip_prefix("reviews-")
                .and_then(|r| r.strip_suffix(".jsonl"))
                .and_then(|y| y.parse::<i32>().ok())
                && !years.contains_key(&y)
            {
                let _ = fs::remove_file(entry.path());
            }
        }
    }
    if years.is_empty() {
        return;
    }
    let _ = fs::create_dir_all(&dir);
    for (y, text) in years {
        let _ =
            crate::util::write_if_changed(&dir.join(format!("reviews-{y}.jsonl")), text.as_bytes());
    }
}

/// Every event in the year files.
pub(crate) fn read_files(root: &Path) -> Vec<ReviewEvent> {
    let mut out = Vec::new();
    let Ok(entries) = fs::read_dir(root.join(STUDY_DIR)) else {
        return out;
    };
    let mut paths: Vec<PathBuf> = entries
        .flatten()
        .map(|e| e.path())
        .filter(|p| {
            p.file_name()
                .and_then(|n| n.to_str())
                .is_some_and(|n| n.starts_with("reviews-") && n.ends_with(".jsonl"))
        })
        .collect();
    paths.sort();
    for p in paths {
        if let Ok(text) = fs::read_to_string(&p) {
            out.extend(text.lines().filter_map(ReviewEvent::from_line));
        }
    }
    out.sort_by(|a, b| a.sort_key().cmp(&b.sort_key()));
    out
}

/// Writes `fsrs.json`: `{"presets":{"Default":{"w":[…],"retention":0.9,…}}}`.
pub(crate) fn write_presets_file(root: &Path, presets: &BTreeMap<String, Preset>) {
    let value = serde_json::json!({ "presets": presets });
    let dir = root.join(STUDY_DIR);
    if fs::create_dir_all(&dir).is_ok() {
        let _ = crate::util::write_if_changed(
            &dir.join("fsrs.json"),
            crate::util::to_pretty_json(&value).as_bytes(),
        );
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn events_round_trip_through_lines() {
        let e = ReviewEvent {
            card: "c_01JBC4".into(),
            deck: "biology/cell".into(),
            t: 1_761_383_643_000,
            rating: 3,
            kind: EventKind::Review,
            elapsed: 4.0234,
            ms: 5400,
            dev: "d_7Q".into(),
            due: Some(1_761_900_000_000),
            n: Some(2),
            until: None,
        };
        let line = e.to_line();
        assert!(line.starts_with(r#"{"card":"c_01JBC4","deck":"biology/cell","t":"2025-10-25T09:14:03Z","rating":3,"kind":"review","elapsed":4.02,"ms":5400"#));
        let back = ReviewEvent::from_line(&line).unwrap();
        assert_eq!(back.t, e.t);
        assert_eq!(back.due, e.due);
        assert_eq!(back.n, Some(2));
        assert!((back.elapsed - 4.02).abs() < 1e-9);
        assert!(ReviewEvent::from_line(r#"{"card":"c","t":0,"kind":"review"}"#).is_none());
    }

    #[test]
    fn presets_are_clamped() {
        let p = Preset {
            retention: 0.5,
            buttons: 3,
            w: vec![1.0; 5],
            order: "odd".into(),
            ..Preset::default()
        }
        .clamped();
        assert_eq!(p.retention, 0.70);
        assert_eq!(p.buttons, 4);
        assert!(p.w.is_empty());
        assert_eq!(p.order, "reviews-first");
    }
}
