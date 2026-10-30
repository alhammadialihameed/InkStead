// SPDX-License-Identifier: GPL-3.0-or-later

//! The study timer (LRN-09) and focus mode's state (LRN-10).
//!
//! One timer runs per library, in the synced `study` document (map
//! `timer`), so a timer started on one device shows on the others. It is
//! kept as times in UTC, not as a countdown: `endsAt` for a block or a
//! break, `startedAt` for the stopwatch, `pausedAt` while paused. A device
//! that restarts during a block works out the remaining time from them. A
//! copy is written to `.inkstead/state/timer.json` for other tools:
//! `{"phase":"focus","endsAt":"2026-10-25T09:40:00Z","subject":"Courses/Biology.ink","block":2}`.
//!
//! The apps show the countdown with a monotonic clock and call
//! [`Library::timer_tick`] when a block should have ended (from the
//! notification, or when they come to the front). Finished focus blocks of
//! at least a minute go into the `sessions` array and
//! `.inkstead/study/sessions.jsonl`.

use std::collections::{BTreeMap, HashSet};

use serde_json::{Value, json};

use super::history;
use super::schedule::MINUTE;
use crate::error::{Error, Result};
use crate::library::{INKSTEAD_DIR, Library};
use crate::templates::{setting_bool, setting_json};

pub const FOCUS: &str = "focus";
pub const SHORT_BREAK: &str = "short-break";
pub const LONG_BREAK: &str = "long-break";
pub const STOPWATCH: &str = "stopwatch";

/// Setting keys (synced).
pub mod keys {
    /// Minutes, 5 to 120.
    pub const FOCUS_MIN: &str = "study.timer.focus";
    pub const SHORT_MIN: &str = "study.timer.shortBreak";
    pub const LONG_MIN: &str = "study.timer.longBreak";
    /// Focus blocks before a long break.
    pub const LONG_EVERY: &str = "study.timer.longEvery";
    pub const AUTO_CONTINUE: &str = "study.timer.autoContinue";
    /// Write "25 min Biology" in the daily note after a block.
    pub const DAILY_LINE: &str = "study.timer.dailyNote";
    // Read by the apps only.
    /// End sound: `on`/`off` and which of the four.
    pub const SOUND: &str = "study.timer.sound";
    /// Start focus mode with the timer (LRN-10).
    pub const FOCUS_WITH_TIMER: &str = "study.focus.withTimer";
    pub const HIDE_STATUS_BAR: &str = "study.focus.hideStatusBar";
    pub const STAY_IN_NOTE: &str = "study.focus.stayInNote";
    /// Android: Do Not Disturb during focus, screen pinning.
    pub const DND: &str = "study.focus.doNotDisturb";
    pub const PINNING: &str = "study.focus.pinning";
}

/// The timer's settings.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct TimerSettings {
    pub focus_min: u32,
    pub short_min: u32,
    pub long_min: u32,
    pub long_every: u32,
    pub auto_continue: bool,
    pub daily_line: bool,
}

/// What the timer is doing now.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct TimerState {
    /// `focus`, `short-break`, `long-break`, `stopwatch`, or empty when
    /// no timer runs.
    pub phase: String,
    pub running: bool,
    pub paused: bool,
    /// The phase's end (Unix ms); 0 for the stopwatch.
    pub ends_at: i64,
    pub remaining_ms: i64,
    /// Time in this phase so far, pauses left out.
    pub elapsed_ms: i64,
    pub duration_ms: i64,
    /// The open notebook or folder, or a tag.
    pub subject: String,
    /// The focus block in the cycle (from 1).
    pub block: u32,
    pub long_every: u32,
    /// When no timer runs after a phase ended without auto-continue: the
    /// phase to start next.
    pub next: String,
    /// The device that started it.
    pub device: String,
}

/// A finished focus block or stopwatch session.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct StudySession {
    pub subject: String,
    /// Unix ms.
    pub start: i64,
    pub minutes: u32,
    pub kind: String,
}

/// Time spent studying (LRN-09 step 8).
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct TimerStats {
    /// Minutes for each of the last `days` days, the last entry today.
    pub minutes_per_day: Vec<u32>,
    /// Subjects with their minutes and blocks, most first.
    pub subjects: Vec<(String, u32, u32)>,
    pub minutes: u32,
    pub blocks: u32,
}

/// Focus mode on this device (LRN-10): when it started, and the Do Not
/// Disturb state Android had before, to put back after a crash.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct FocusRecord {
    pub since: i64,
    pub dnd_before: Option<i32>,
}

fn num(v: &Value, k: &str) -> i64 {
    v.get(k).and_then(Value::as_f64).map_or(0, |f| f as i64)
}

fn text(v: &Value, k: &str) -> String {
    v.get(k)
        .and_then(Value::as_str)
        .unwrap_or_default()
        .to_owned()
}

impl Library {
    pub fn timer_settings(&self) -> TimerSettings {
        let n = |k: &str, d: u32, lo: u32, hi: u32| {
            setting_json(self, k)
                .and_then(|v| v.as_u64())
                .map_or(d, |v| (v as u32).clamp(lo, hi))
        };
        TimerSettings {
            focus_min: n(keys::FOCUS_MIN, 25, 5, 120),
            short_min: n(keys::SHORT_MIN, 5, 1, 60),
            long_min: n(keys::LONG_MIN, 15, 1, 120),
            long_every: n(keys::LONG_EVERY, 4, 1, 12),
            auto_continue: setting_bool(self, keys::AUTO_CONTINUE, false),
            daily_line: setting_bool(self, keys::DAILY_LINE, false),
        }
    }

    fn phase_ms(&self, phase: &str, s: &TimerSettings) -> i64 {
        i64::from(match phase {
            SHORT_BREAK => s.short_min,
            LONG_BREAK => s.long_min,
            _ => s.focus_min,
        }) * MINUTE
    }

    /// The timer now.
    pub fn timer(&self, now_ms: i64) -> Result<TimerState> {
        let t = self.study_doc()?.timer();
        Ok(state_of(&t, now_ms, self.timer_settings().long_every))
    }

    fn save_timer(&self, value: &Value) -> Result<()> {
        self.study_doc()?.set_timer(self.log(), value)?;
        self.write_timer_mirror(value);
        self.notify_study();
        Ok(())
    }

    /// `.inkstead/state/timer.json`, a read-only copy for other tools.
    pub(crate) fn write_timer_mirror(&self, t: &Value) {
        let dir = self.root().join(INKSTEAD_DIR).join("state");
        let path = dir.join("timer.json");
        if text(t, "phase").is_empty() {
            let _ = std::fs::remove_file(path);
            return;
        }
        let mut out = json!({
            "phase": text(t, "phase"),
            "subject": text(t, "subject"),
            "block": num(t, "block"),
        });
        let ends = num(t, "endsAt");
        if ends > 0 {
            out["endsAt"] = Value::from(crate::util::rfc3339_utc(ends));
        }
        let started = num(t, "startedAt");
        if started > 0 {
            out["startedAt"] = Value::from(crate::util::rfc3339_utc(started));
        }
        if num(t, "pausedAt") > 0 {
            out["paused"] = Value::from(true);
        }
        if std::fs::create_dir_all(&dir).is_ok() {
            let _ =
                crate::util::write_if_changed(&path, crate::util::to_pretty_json(&out).as_bytes());
        }
    }

    /// Starts a focus block, a break (`short-break`, `long-break`) or the
    /// stopwatch for `subject`. A running timer is replaced; a focus block
    /// started while a break was next keeps counting the cycle.
    pub fn timer_start(&self, phase: &str, subject: &str, now_ms: i64) -> Result<TimerState> {
        if ![FOCUS, SHORT_BREAK, LONG_BREAK, STOPWATCH].contains(&phase) {
            return Err(Error::InvalidArgument(format!("timer phase {phase:?}")));
        }
        let s = self.timer_settings();
        let old = self.study_doc()?.timer();
        let waiting = text(&old, "next");
        let mut block = num(&old, "block").max(1) as u32;
        if phase == FOCUS && waiting.is_empty() && text(&old, "phase").is_empty() {
            block = 1;
        }
        let subject = if subject.is_empty() {
            text(&old, "subject")
        } else {
            subject.to_owned()
        };
        let duration = if phase == STOPWATCH {
            0
        } else {
            self.phase_ms(phase, &s)
        };
        let value = json!({
            "phase": phase,
            "startedAt": now_ms,
            "endsAt": if duration > 0 { now_ms + duration } else { 0 },
            "durationMs": duration,
            "subject": subject,
            "block": block,
            "dev": self.device_id().as_str(),
        });
        self.save_timer(&value)?;
        Ok(state_of(&value, now_ms, s.long_every))
    }

    pub fn timer_pause(&self, now_ms: i64) -> Result<TimerState> {
        let mut t = self.study_doc()?.timer();
        if text(&t, "phase").is_empty() || num(&t, "pausedAt") > 0 {
            return self.timer(now_ms);
        }
        t["pausedAt"] = Value::from(now_ms);
        self.save_timer(&t)?;
        Ok(state_of(&t, now_ms, self.timer_settings().long_every))
    }

    pub fn timer_resume(&self, now_ms: i64) -> Result<TimerState> {
        let mut t = self.study_doc()?.timer();
        let paused = num(&t, "pausedAt");
        if paused == 0 {
            return self.timer(now_ms);
        }
        let shift = (now_ms - paused).max(0);
        if let Some(o) = t.as_object_mut() {
            o.remove("pausedAt");
        }
        t["startedAt"] = Value::from(num(&t, "startedAt") + shift);
        if num(&t, "endsAt") > 0 {
            t["endsAt"] = Value::from(num(&t, "endsAt") + shift);
        }
        self.save_timer(&t)?;
        Ok(state_of(&t, now_ms, self.timer_settings().long_every))
    }

    /// Stops the timer. A focus block or stopwatch of at least a minute
    /// counts in the statistics; returns it.
    pub fn timer_stop(&self, now_ms: i64) -> Result<Option<StudySession>> {
        let t = self.study_doc()?.timer();
        let st = state_of(&t, now_ms, 1);
        let session = if st.phase == FOCUS || st.phase == STOPWATCH {
            self.record_session(&t, st.elapsed_ms, now_ms)?
        } else {
            None
        };
        self.save_timer(&json!({ "subject": text(&t, "subject") }))?;
        Ok(session)
    }

    /// Ends the current phase now and starts the next one.
    pub fn timer_skip(&self, now_ms: i64) -> Result<TimerState> {
        let t = self.study_doc()?.timer();
        let st = state_of(&t, now_ms, 1);
        if st.phase.is_empty() {
            return self.timer(now_ms);
        }
        if st.phase == FOCUS {
            self.record_session(&t, st.elapsed_ms, now_ms)?;
        }
        let s = self.timer_settings();
        let (next, block) = next_phase(&st.phase, st.block, s.long_every);
        self.start_phase(&t, &next, block, now_ms, &s)
    }

    fn start_phase(
        &self,
        old: &Value,
        phase: &str,
        block: u32,
        at: i64,
        s: &TimerSettings,
    ) -> Result<TimerState> {
        let duration = self.phase_ms(phase, s);
        let value = json!({
            "phase": phase,
            "startedAt": at,
            "endsAt": at + duration,
            "durationMs": duration,
            "subject": text(old, "subject"),
            "block": block,
            "dev": text(old, "dev"),
        });
        self.save_timer(&value)?;
        Ok(state_of(&value, at, s.long_every))
    }

    /// Settles a phase that ended: a finished focus block is recorded,
    /// and the next phase starts (with auto-continue, from the moment the
    /// last one ended) or waits to be started. Returns the state and the
    /// phase that just ended, if one did, for the signal.
    pub fn timer_tick(&self, now_ms: i64) -> Result<(TimerState, Option<String>)> {
        let s = self.timer_settings();
        let mut t = self.study_doc()?.timer();
        let mut ended: Option<String> = None;
        // A device that was off may have missed several phases.
        for _ in 0..12 {
            let st = state_of(&t, now_ms, s.long_every);
            if !st.running || st.ends_at == 0 || now_ms < st.ends_at {
                break;
            }
            if st.phase == FOCUS {
                self.record_session(&t, st.duration_ms, st.ends_at)?;
            }
            ended = Some(st.phase.clone());
            let (next, block) = next_phase(&st.phase, st.block, s.long_every);
            if s.auto_continue {
                self.start_phase(&t, &next, block, st.ends_at, &s)?;
                t = self.study_doc()?.timer();
            } else {
                let value = json!({
                    "subject": text(&t, "subject"),
                    "block": block,
                    "next": next,
                    "dev": text(&t, "dev"),
                });
                self.save_timer(&value)?;
                t = value;
                break;
            }
        }
        Ok((state_of(&t, now_ms, s.long_every), ended))
    }

    /// Records a session once (another device may record the same block).
    fn record_session(
        &self,
        t: &Value,
        elapsed_ms: i64,
        now_ms: i64,
    ) -> Result<Option<StudySession>> {
        if elapsed_ms < MINUTE {
            return Ok(None);
        }
        let start = num(t, "startedAt");
        let kind = if text(t, "phase") == STOPWATCH {
            STOPWATCH
        } else {
            FOCUS
        };
        let doc = self.study_doc()?;
        if doc
            .sessions()
            .iter()
            .any(|v| num(v, "start") == start && text(v, "kind") == kind)
        {
            return Ok(None);
        }
        let minutes = (elapsed_ms / MINUTE) as u32;
        let subject = text(t, "subject");
        let value = json!({
            "subject": subject,
            "start": start,
            "min": minutes,
            "kind": kind,
            "dev": self.device_id().as_str(),
        });
        doc.push_session(self.log(), &value)?;
        let mut line = value.clone();
        line["start"] = Value::from(crate::util::rfc3339_utc(start));
        history::append_line(self.root(), "sessions.jsonl", &line.to_string());
        if self.timer_settings().daily_line {
            let _ =
                self.add_daily_line(&format!("{minutes} min {}", subject_name(&subject)), now_ms);
        }
        Ok(Some(StudySession {
            subject,
            start,
            minutes,
            kind: kind.to_owned(),
        }))
    }

    fn add_daily_line(&self, line: &str, now_ms: i64) -> Result<()> {
        let date = crate::templates::local_time(now_ms)
            .format("%Y-%m-%d")
            .to_string();
        let note = self.daily_note(&date)?;
        self.edit_text(&note.path, |text| {
            let mut t = text.trim_end_matches('\n').to_owned();
            if !t.is_empty() {
                t.push('\n');
            }
            t.push_str("- ");
            t.push_str(line);
            t.push('\n');
            Some(t)
        })?;
        Ok(())
    }

    /// Every finished session, oldest first, each block once.
    pub fn study_sessions(&self) -> Result<Vec<StudySession>> {
        let mut seen: HashSet<(i64, String)> = HashSet::new();
        Ok(self
            .study_doc()?
            .sessions()
            .into_iter()
            .filter(|v| seen.insert((num(v, "start"), text(v, "kind"))))
            .map(|v| StudySession {
                subject: text(&v, "subject"),
                start: num(&v, "start"),
                minutes: num(&v, "min").max(0) as u32,
                kind: text(&v, "kind"),
            })
            .collect())
    }

    /// Time per day and per subject over the last `days` days.
    pub fn timer_stats(&self, days: u32, now_ms: i64) -> Result<TimerStats> {
        let d = self.study_days();
        let today = d.day(now_ms);
        let period = i64::from(days.clamp(1, 3650));
        let mut per_day = vec![0u32; period as usize];
        let mut subjects: BTreeMap<String, (u32, u32)> = BTreeMap::new();
        let (mut minutes, mut blocks) = (0, 0);
        for s in self.study_sessions()? {
            let back = today - d.day(s.start);
            if !(0..period).contains(&back) {
                continue;
            }
            per_day[(period - 1 - back) as usize] += s.minutes;
            let e = subjects.entry(s.subject.clone()).or_default();
            e.0 += s.minutes;
            if s.kind == FOCUS {
                e.1 += 1;
                blocks += 1;
            }
            minutes += s.minutes;
        }
        let mut subjects: Vec<(String, u32, u32)> =
            subjects.into_iter().map(|(k, (m, b))| (k, m, b)).collect();
        subjects.sort_by(|a, b| b.1.cmp(&a.1).then_with(|| a.0.cmp(&b.0)));
        Ok(TimerStats {
            minutes_per_day: per_day,
            subjects,
            minutes,
            blocks,
        })
    }

    fn focus_file(&self) -> std::path::PathBuf {
        self.root()
            .join(INKSTEAD_DIR)
            .join("state")
            .join(format!("focus-{}.json", self.device_id().as_str()))
    }

    /// Focus mode starts on this device. `dnd_before` is Android's Do Not
    /// Disturb state before Inkstead changed it (kept per device, not
    /// synced).
    pub fn focus_begin(&self, dnd_before: Option<i32>, now_ms: i64) -> Result<()> {
        let path = self.focus_file();
        if let Some(dir) = path.parent() {
            std::fs::create_dir_all(dir).map_err(|e| Error::Io {
                path: dir.to_owned(),
                source: e,
            })?;
        }
        let value = json!({ "since": now_ms, "dndBefore": dnd_before });
        crate::util::write_atomic(&path, crate::util::to_pretty_json(&value).as_bytes())
    }

    /// Focus mode ends: returns what was recorded, so the app can put Do
    /// Not Disturb back.
    pub fn focus_end(&self) -> Result<Option<FocusRecord>> {
        let rec = self.focus_status();
        let _ = std::fs::remove_file(self.focus_file());
        Ok(rec)
    }

    /// Focus mode as recorded on this device: still there after a crash,
    /// so the next launch can restore Do Not Disturb.
    pub fn focus_status(&self) -> Option<FocusRecord> {
        let v: Value = serde_json::from_slice(&std::fs::read(self.focus_file()).ok()?).ok()?;
        Some(FocusRecord {
            since: num(&v, "since"),
            dnd_before: v.get("dndBefore").and_then(Value::as_i64).map(|n| n as i32),
        })
    }
}

/// The phase after `phase`, and the focus block it belongs to.
fn next_phase(phase: &str, block: u32, long_every: u32) -> (String, u32) {
    match phase {
        FOCUS => {
            if block >= long_every.max(1) {
                (LONG_BREAK.into(), block)
            } else {
                (SHORT_BREAK.into(), block)
            }
        }
        LONG_BREAK => (FOCUS.into(), 1),
        _ => (FOCUS.into(), block + 1),
    }
}

/// The timer's state at `now` from its stored times.
fn state_of(t: &Value, now: i64, long_every: u32) -> TimerState {
    let phase = text(t, "phase");
    let paused_at = num(t, "pausedAt");
    let at = if paused_at > 0 { paused_at } else { now };
    let started = num(t, "startedAt");
    let ends = num(t, "endsAt");
    TimerState {
        running: !phase.is_empty(),
        paused: paused_at > 0,
        ends_at: ends,
        remaining_ms: if ends > 0 { (ends - at).max(0) } else { 0 },
        elapsed_ms: if started > 0 {
            let e = (at - started).max(0);
            if ends > 0 { e.min(ends - started) } else { e }
        } else {
            0
        },
        duration_ms: num(t, "durationMs"),
        subject: text(t, "subject"),
        block: num(t, "block").max(0) as u32,
        long_every,
        next: text(t, "next"),
        device: text(t, "dev"),
        phase,
    }
}

/// "Biology" for `Courses/Biology.ink`, a tag as written.
fn subject_name(subject: &str) -> String {
    let name = crate::paths::name(subject);
    for ext in [".ink", ".md", ".pdf", ".epub"] {
        if let Some(n) = name.strip_suffix(ext) {
            return n.to_owned();
        }
    }
    name.to_owned()
}
