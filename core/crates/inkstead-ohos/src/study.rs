// SPDX-License-Identifier: GPL-3.0-or-later

//! Study (M7): flashcards in Markdown, spaced repetition with FSRS, study
//! sessions and statistics, the same API as the UniFFI bindings. Small
//! numbers are plain numbers; a missing retention is -1.

// The free functions are called only from ArkTS.
#![cfg_attr(test, allow(dead_code))]

use core::study as s;
use core::study::ink as si;
use core::study::occlusion as so;
use core::study::quiz as sq;
use core::study::timer as st;
use inkstead_core as core;
use napi_derive_ohos::napi;
use napi_ohos::Result;
use napi_ohos::bindgen_prelude::Buffer;

use crate::ink::{InkPoint, StrokeStyle, core_points};
use crate::{InkLibrary, to_js_error};

/// A card to review: one side of a card block.
#[napi(object)]
pub struct StudyCard {
    /// `c_…`; `c_….r` for the other way round, `c_….g<n>` for cloze gap
    /// group `n`.
    pub id: String,
    pub block: String,
    pub path: String,
    /// First line of the card in its note (from 0).
    pub line: u32,
    pub deck: String,
    /// `inline`, `inline-both`, `multi`, `multi-both`, `cloze`.
    pub form: String,
    pub side: u32,
    /// Front and back as Markdown. A cloze front shows `[...]` (or the
    /// hint) for its gaps; the back marks them `==…==`.
    pub front: String,
    pub back: String,
    pub image: Option<String>,
    pub masks: Vec<OcclusionMask>,
    pub mode: String,
    pub asked: u32,
    pub source: Option<String>,
}

#[napi(object)]
pub struct OcclusionMask {
    pub id: u32,
    pub shape: String,
    pub x: f64,
    pub y: f64,
    pub width: f64,
    pub height: f64,
    pub d: String,
    pub label: Option<String>,
}

impl From<s::OcclusionMask> for OcclusionMask {
    fn from(m: s::OcclusionMask) -> Self {
        OcclusionMask {
            id: m.id,
            shape: m.shape,
            x: m.rect[0],
            y: m.rect[1],
            width: m.rect[2],
            height: m.rect[3],
            d: m.d,
            label: m.label,
        }
    }
}

impl From<OcclusionMask> for s::OcclusionMask {
    fn from(m: OcclusionMask) -> Self {
        s::OcclusionMask {
            id: m.id,
            shape: m.shape,
            rect: [m.x, m.y, m.width, m.height],
            d: m.d,
            label: m.label,
        }
    }
}

/// Part of a page picked with the lasso. A picture of it (with a PDF or an
/// image) is passed beside the call.
#[napi(object)]
pub struct InkSelection {
    pub notebook: String,
    pub page: String,
    pub strokes: Vec<String>,
    /// `[x0, y0, x1, y1]`, pt.
    pub bbox: Vec<f64>,
}

fn bbox4(v: &[f64]) -> [f64; 4] {
    let g = |i: usize| v.get(i).copied().unwrap_or(0.0);
    [g(0), g(1), g(2), g(3)]
}

impl InkSelection {
    fn to_core(&self, png: Option<Buffer>) -> si::InkSelection {
        si::InkSelection {
            notebook: self.notebook.clone(),
            page: self.page.clone(),
            strokes: self.strokes.clone(),
            bbox: bbox4(&self.bbox),
            png: png.map(|b| b.to_vec()),
        }
    }
}

impl From<si::InkSelection> for InkSelection {
    fn from(x: si::InkSelection) -> Self {
        InkSelection {
            notebook: x.notebook,
            page: x.page,
            strokes: x.strokes,
            bbox: x.bbox.to_vec(),
        }
    }
}

#[napi(object)]
pub struct WrittenStroke {
    pub style: StrokeStyle,
    pub points: Vec<InkPoint>,
}

/// One side of a new card: `kind` is `selection` (with `selection` and,
/// for recognized text, `text`), `text` or `written` (with `strokes`).
#[napi(object)]
pub struct InkSide {
    pub kind: String,
    pub selection: Option<InkSelection>,
    pub text: Option<String>,
    pub strokes: Option<Vec<WrittenStroke>>,
}

impl InkSide {
    fn to_core(&self, png: Option<Buffer>) -> Result<si::InkSide> {
        Ok(match self.kind.as_str() {
            "selection" => si::InkSide::Selection {
                selection: self
                    .selection
                    .as_ref()
                    .ok_or_else(|| napi_ohos::Error::from_reason("selection missing"))?
                    .to_core(png),
                text: self.text.clone(),
            },
            "written" => si::InkSide::Written(
                self.strokes
                    .as_deref()
                    .unwrap_or_default()
                    .iter()
                    .map(|w| Ok((w.style.to_core()?, core_points(&w.points))))
                    .collect::<Result<_>>()?,
            ),
            _ => si::InkSide::Text(self.text.clone().unwrap_or_default()),
        })
    }
}

#[napi(object)]
pub struct NewInkCard {
    pub question: InkSide,
    pub answer: InkSide,
    pub deck_file: String,
    pub both_ways: bool,
    pub include_background: bool,
}

#[napi(object)]
pub struct MadeCard {
    pub deck_file: String,
    pub block: String,
    pub line: u32,
}

impl From<si::MadeCard> for MadeCard {
    fn from(m: si::MadeCard) -> Self {
        MadeCard {
            deck_file: m.deck_file,
            block: m.block,
            line: m.line,
        }
    }
}

#[napi(object)]
pub struct PageCardMark {
    pub deck_file: String,
    pub block: String,
    pub side: String,
    pub bbox: Vec<f64>,
}

#[napi(object)]
pub struct CornellBlock {
    pub question: InkSelection,
    pub answer: InkSelection,
}

/// A new occlusion card: the picture is `selection`, `path` (an image in
/// the library) or a PNG passed beside the call.
#[napi(object)]
pub struct NewOcclusionCard {
    pub selection: Option<InkSelection>,
    pub path: Option<String>,
    pub masks: Vec<OcclusionMask>,
    pub mode: String,
    pub deck_file: String,
    pub notebook: Option<String>,
}

#[napi]
pub fn occlusion_freeform_path(points: Vec<InkPoint>, width: f64, height: f64) -> String {
    so::freeform_path(&crate::ink::path_points(&points), width, height)
}

/// One question of a quiz (LRN-08).
#[napi(object)]
pub struct QuizQuestion {
    pub id: String,
    /// `choice`, `true-false`, `type`, `write` or `match`.
    pub kind: String,
    pub prompt: String,
    pub options: Vec<String>,
    /// Choice: the right options. True or false: `[0]` true, `[1]` false.
    pub correct: Vec<u32>,
    pub statement: Option<String>,
    pub accepted: Vec<String>,
    pub left: Vec<String>,
    pub right: Vec<String>,
    /// Match: `right[pair_of[i]]` belongs to `left[i]`.
    pub pair_of: Vec<u32>,
    pub cards: Vec<String>,
    pub image_answer: bool,
}

#[napi(object)]
pub struct Quiz {
    /// The quiz file, or `deck:<deck>`.
    pub source: String,
    pub title: String,
    pub questions: Vec<QuizQuestion>,
    /// Seconds, 0 for none.
    pub time_limit: u32,
}

#[napi(object)]
pub struct QuizOptions {
    pub count: u32,
    pub kinds: Vec<String>,
    pub hard_only: bool,
    pub shuffle: bool,
    pub time_limit: u32,
    pub seed: f64,
}

#[napi(object)]
pub struct QuizAnswer {
    pub question: String,
    pub cards: Vec<String>,
    pub right: bool,
}

#[napi(object)]
pub struct QuizResult {
    pub quiz: String,
    pub t_ms: i64,
    pub score: u32,
    pub of: u32,
    pub wrong: Vec<String>,
}

fn quiz_out(q: sq::Quiz) -> Quiz {
    Quiz {
        source: q.source,
        title: q.title,
        questions: q
            .questions
            .into_iter()
            .map(|x| QuizQuestion {
                id: x.id,
                kind: x.kind,
                prompt: x.prompt,
                options: x.options,
                correct: x.correct,
                statement: x.statement,
                accepted: x.accepted,
                left: x.left,
                right: x.right,
                pair_of: x.pair_of,
                cards: x.cards,
                image_answer: x.image_answer,
            })
            .collect(),
        time_limit: q.time_limit,
    }
}

fn quiz_in(q: Quiz) -> sq::Quiz {
    sq::Quiz {
        source: q.source,
        title: q.title,
        questions: q
            .questions
            .into_iter()
            .map(|x| sq::QuizQuestion {
                id: x.id,
                kind: x.kind,
                prompt: x.prompt,
                options: x.options,
                correct: x.correct,
                statement: x.statement,
                accepted: x.accepted,
                left: x.left,
                right: x.right,
                pair_of: x.pair_of,
                cards: x.cards,
                image_answer: x.image_answer,
            })
            .collect(),
        time_limit: q.time_limit,
    }
}

fn options_in(o: QuizOptions) -> sq::QuizOptions {
    sq::QuizOptions {
        count: o.count,
        kinds: o.kinds,
        hard_only: o.hard_only,
        shuffle: o.shuffle,
        time_limit: o.time_limit,
        seed: o.seed.max(0.0) as u64,
    }
}

fn result_out(r: sq::QuizResult) -> QuizResult {
    QuizResult {
        quiz: r.quiz,
        t_ms: r.t,
        score: r.score,
        of: r.of,
        wrong: r.wrong,
    }
}

/// The default quiz settings: 10 questions of multiple choice, type and
/// mix and match, shuffled.
#[napi]
pub fn default_quiz_options() -> QuizOptions {
    let o = sq::QuizOptions::default();
    QuizOptions {
        count: o.count,
        kinds: o.kinds,
        hard_only: o.hard_only,
        shuffle: o.shuffle,
        time_limit: o.time_limit,
        seed: o.seed as f64,
    }
}

/// Compares a typed or recognized answer: `right`, `almost` (one letter
/// off: "count it?") or `wrong`.
#[napi]
pub fn check_quiz_answer(given: String, accepted: Vec<String>) -> String {
    sq::check_answer(&given, &accepted).as_str().to_owned()
}

/// The study timer now (LRN-09).
#[napi(object)]
pub struct TimerState {
    /// `focus`, `short-break`, `long-break`, `stopwatch`, or empty.
    pub phase: String,
    pub running: bool,
    pub paused: bool,
    pub ends_at_ms: i64,
    pub remaining_ms: i64,
    pub elapsed_ms: i64,
    pub duration_ms: i64,
    pub subject: String,
    pub block: u32,
    pub long_every: u32,
    /// The phase to start next, when a phase ended without auto-continue.
    pub next: String,
    pub device: String,
}

fn timer_out(s: st::TimerState) -> TimerState {
    TimerState {
        phase: s.phase,
        running: s.running,
        paused: s.paused,
        ends_at_ms: s.ends_at,
        remaining_ms: s.remaining_ms,
        elapsed_ms: s.elapsed_ms,
        duration_ms: s.duration_ms,
        subject: s.subject,
        block: s.block,
        long_every: s.long_every,
        next: s.next,
        device: s.device,
    }
}

#[napi(object)]
pub struct TimerTick {
    pub state: TimerState,
    /// The phase that just ended, for the end signal.
    pub ended: Option<String>,
}

#[napi(object)]
pub struct TimerSettings {
    pub focus_min: u32,
    pub short_min: u32,
    pub long_min: u32,
    pub long_every: u32,
    pub auto_continue: bool,
    pub daily_line: bool,
}

#[napi(object)]
pub struct StudySession {
    pub subject: String,
    pub start_ms: i64,
    pub minutes: u32,
    /// `focus` or `stopwatch`.
    pub kind: String,
}

fn session_out(s: st::StudySession) -> StudySession {
    StudySession {
        subject: s.subject,
        start_ms: s.start,
        minutes: s.minutes,
        kind: s.kind,
    }
}

#[napi(object)]
pub struct SubjectTime {
    pub subject: String,
    pub minutes: u32,
    pub blocks: u32,
}

#[napi(object)]
pub struct TimerStats {
    pub minutes_per_day: Vec<u32>,
    pub subjects: Vec<SubjectTime>,
    pub minutes: u32,
    pub blocks: u32,
}

/// Focus mode on this device, still there after a crash.
#[napi(object)]
pub struct FocusRecord {
    pub since_ms: i64,
    /// Android's Do Not Disturb filter before focus mode.
    pub dnd_before: Option<i32>,
}

impl From<s::StudyCard> for StudyCard {
    fn from(c: s::StudyCard) -> Self {
        StudyCard {
            id: c.id,
            block: c.block,
            path: c.path,
            line: c.line,
            deck: c.deck,
            form: c.form.as_str().to_owned(),
            side: c.side,
            front: c.front,
            back: c.back,
            image: c.image,
            masks: c.masks.into_iter().map(Into::into).collect(),
            mode: c.mode,
            asked: c.asked,
            source: c.source,
        }
    }
}

/// A card block in a note, for the editor's margin icon.
#[napi(object)]
pub struct CardMark {
    pub id: String,
    pub line: u32,
    pub end_line: u32,
    pub form: String,
    pub deck: String,
    /// Cards it gives; 0 without an answer.
    pub sides: u32,
    /// `no-answer`, `duplicate`, or `None`.
    pub warning: Option<String>,
}

fn warning(w: Option<s::CardWarning>) -> Option<String> {
    w.map(|w| {
        match w {
            s::CardWarning::NoAnswer => "no-answer",
            s::CardWarning::Duplicate => "duplicate",
        }
        .to_owned()
    })
}

/// The settings that change what is a card (LRN-03).
#[napi(object)]
pub struct CardSyntax {
    /// Without `#`.
    pub deck_tag: String,
    pub inline: String,
    pub inline_both: String,
    pub multi: String,
    pub multi_both: String,
    pub cloze_highlight: bool,
    pub cloze_braces: bool,
    pub cloze_bold: bool,
    pub folder_decks: bool,
}

#[napi(object)]
pub struct DeckCount {
    pub deck: String,
    pub name: String,
    pub depth: u32,
    pub new: u32,
    pub learning: u32,
    pub due: u32,
    pub total: u32,
    pub preset: String,
}

#[napi(object)]
pub struct StudyOverview {
    pub decks: Vec<DeckCount>,
    pub streak: u32,
    pub best_streak: u32,
    pub studied_today: u32,
    pub daily_goal: u32,
    pub next_due_ms: Option<i64>,
}

#[napi(object)]
pub struct StudyQueue {
    pub cards: Vec<StudyCard>,
    pub new: u32,
    pub learning: u32,
    pub due: u32,
    pub next_due_ms: Option<i64>,
}

#[napi(object)]
pub struct RatingPreview {
    /// 1 Again, 2 Hard, 3 Good, 4 Easy.
    pub rating: u32,
    pub due_ms: i64,
    /// From now.
    pub interval_ms: i64,
}

/// Where a card stands.
#[napi(object)]
pub struct CardStateInfo {
    /// `new`, `learning`, `review` or `relearning`.
    pub phase: String,
    pub step: u32,
    pub stability: Option<f64>,
    pub difficulty: Option<f64>,
    pub due_ms: i64,
    pub last_ms: Option<i64>,
    pub ratings: u32,
    pub lapses: u32,
    pub suspended: bool,
    /// Marked with the star in review.
    pub starred: bool,
    pub buried_until_ms: Option<i64>,
}

impl From<s::CardState> for CardStateInfo {
    fn from(c: s::CardState) -> Self {
        CardStateInfo {
            phase: c.phase.as_str().to_owned(),
            step: c.step,
            stability: c.memory.map(|m| f64::from(m.stability)),
            difficulty: c.memory.map(|m| f64::from(m.difficulty)),
            due_ms: c.due,
            last_ms: c.last,
            ratings: c.ratings,
            lapses: c.lapses,
            suspended: c.suspended,
            starred: c.starred,
            buried_until_ms: c.buried_until,
        }
    }
}

#[napi(object)]
pub struct StudySummary {
    pub cards: u32,
    pub ratings: u32,
    pub ms: f64,
    pub right_percent: u32,
    /// Again, Hard, Good, Easy.
    pub by_rating: Vec<u32>,
}

#[napi(object)]
pub struct StudyStats {
    pub heatmap: Vec<u32>,
    pub heatmap_start: String,
    pub right_per_day: Vec<u32>,
    pub again_per_day: Vec<u32>,
    pub months: Vec<String>,
    pub retention: Vec<f64>,
    pub retention_period: Option<f64>,
    pub target_retention: f64,
    pub forecast: Vec<u32>,
    /// Upper edges in days: 1, 3, 7, 14, 30, 90, 180, 365, then more.
    pub stability: Vec<u32>,
    pub difficulty: Vec<u32>,
    pub ratings_period: u32,
    pub ratings_per_day: f64,
    pub ms_per_card: u32,
    pub minutes_per_day: f64,
    pub streak: u32,
    pub best_streak: u32,
    pub total_cards: u32,
    pub new_cards: u32,
    pub learning_cards: u32,
    pub young_cards: u32,
    pub mature_cards: u32,
    pub suspended_cards: u32,
}

/// The FSRS settings of a preset (LRN-04).
#[napi(object)]
pub struct StudyPreset {
    pub name: String,
    /// 21 parameters, or empty for the defaults.
    pub w: Vec<f64>,
    pub retention: f64,
    pub decks: Vec<String>,
    pub new_per_day: u32,
    pub reviews_per_day: u32,
    /// Minutes.
    pub learning_steps: Vec<u32>,
    pub relearning_steps: Vec<u32>,
    pub max_interval: u32,
    /// `reviews-first`, `mixed` or `new-first`.
    pub order: String,
    /// 4 or 2.
    pub buttons: u32,
    pub auto_train: bool,
    pub trained_at_ms: i64,
    pub error_before: Option<f64>,
    pub error_after: Option<f64>,
}

impl StudyPreset {
    fn from_core(name: String, p: s::Preset) -> Self {
        StudyPreset {
            name,
            w: p.w.into_iter().map(f64::from).collect(),
            retention: f64::from(p.retention),
            decks: p.decks,
            new_per_day: p.new_per_day,
            reviews_per_day: p.reviews_per_day,
            learning_steps: p.learning_steps,
            relearning_steps: p.relearning_steps,
            max_interval: p.max_interval,
            order: p.order,
            buttons: u32::from(p.buttons),
            auto_train: p.auto_train,
            trained_at_ms: p.trained_at,
            error_before: p.error_before.map(f64::from),
            error_after: p.error_after.map(f64::from),
        }
    }

    /// The core preset, keeping what only training sets.
    fn to_core(&self, old: Option<&s::Preset>) -> s::Preset {
        let old = old.cloned().unwrap_or_default();
        s::Preset {
            w: self.w.iter().map(|v| *v as f32).collect(),
            retention: self.retention as f32,
            decks: self.decks.clone(),
            new_per_day: self.new_per_day,
            reviews_per_day: self.reviews_per_day,
            learning_steps: self.learning_steps.clone(),
            relearning_steps: self.relearning_steps.clone(),
            max_interval: self.max_interval,
            order: self.order.clone(),
            buttons: self.buttons.min(4) as u8,
            auto_train: self.auto_train,
            ..old
        }
    }
}

#[napi(object)]
pub struct TrainReport {
    pub preset: String,
    pub reviews: u32,
    /// Prediction error in percent, before and after.
    pub error_before: f64,
    pub error_after: f64,
    pub applied: bool,
}

#[napi]
impl InkLibrary {
    #[napi]
    pub fn card_marks(&self, path: String) -> Result<Vec<CardMark>> {
        self.with(|lib| {
            lib.card_marks(&path)
                .map(|l| {
                    l.into_iter()
                        .map(|m| CardMark {
                            id: m.id,
                            line: m.line,
                            end_line: m.end_line,
                            form: m.form.as_str().to_owned(),
                            deck: m.deck,
                            sides: m.sides,
                            warning: warning(m.warning),
                        })
                        .collect()
                })
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn card_yaml_error(&self, path: String) -> Result<bool> {
        self.with(|lib| lib.card_yaml_error(&path).map_err(to_js_error))
    }

    #[napi]
    pub fn card_syntax(&self) -> CardSyntax {
        let c = self.with(|lib| lib.card_syntax());
        CardSyntax {
            deck_tag: c.deck_tag,
            inline: c.inline,
            inline_both: c.inline_both,
            multi: c.multi,
            multi_both: c.multi_both,
            cloze_highlight: c.cloze_highlight,
            cloze_braces: c.cloze_braces,
            cloze_bold: c.cloze_bold,
            folder_decks: c.folder_decks,
        }
    }

    #[napi]
    pub fn writes_sr_comments(&self) -> bool {
        self.with(|lib| lib.writes_sr_comments())
    }

    #[napi]
    pub fn study_overview(&self, now_ms: i64) -> Result<StudyOverview> {
        self.with(|lib| {
            let o = lib.study_overview(now_ms).map_err(to_js_error)?;
            Ok(StudyOverview {
                decks: o
                    .decks
                    .into_iter()
                    .map(|d| DeckCount {
                        deck: d.deck,
                        name: d.name,
                        depth: d.depth,
                        new: d.new,
                        learning: d.learning,
                        due: d.due,
                        total: d.total,
                        preset: d.preset,
                    })
                    .collect(),
                streak: o.streak,
                best_streak: o.best_streak,
                studied_today: o.studied_today,
                daily_goal: o.daily_goal,
                next_due_ms: o.next_due,
            })
        })
    }

    #[napi]
    pub fn study_queue(&self, deck: String, extra_new: u32, now_ms: i64) -> Result<StudyQueue> {
        self.with(|lib| {
            let q = lib
                .study_queue(&deck, extra_new, now_ms)
                .map_err(to_js_error)?;
            Ok(StudyQueue {
                cards: q.cards.into_iter().map(Into::into).collect(),
                new: q.new,
                learning: q.learning,
                due: q.due,
                next_due_ms: q.next_due,
            })
        })
    }

    #[napi]
    pub fn study_practice(&self, deck: String, count: u32, now_ms: i64) -> Result<Vec<StudyCard>> {
        self.with(|lib| {
            lib.study_practice(&deck, count, now_ms)
                .map(|l| l.into_iter().map(Into::into).collect())
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn study_preview(&self, card: String, now_ms: i64) -> Result<Vec<RatingPreview>> {
        self.with(|lib| {
            lib.study_preview(&card, now_ms)
                .map(|l| {
                    l.into_iter()
                        .map(|p| RatingPreview {
                            rating: u32::from(p.rating),
                            due_ms: p.due,
                            interval_ms: p.interval,
                        })
                        .collect()
                })
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn study_card_state(&self, card: String, now_ms: i64) -> Result<CardStateInfo> {
        self.with(|lib| {
            lib.study_card_state(&card, now_ms)
                .map(Into::into)
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn study_rate(
        &self,
        card: String,
        rating: u32,
        ms: u32,
        now_ms: i64,
    ) -> Result<CardStateInfo> {
        self.with(|lib| {
            lib.study_rate(&card, rating.min(255) as u8, ms, now_ms)
                .map(Into::into)
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn study_undo(&self, now_ms: i64) -> Result<Option<String>> {
        self.with(|lib| lib.study_undo(now_ms).map_err(to_js_error))
    }

    #[napi]
    pub fn study_suspend(&self, card: String, suspend: bool, now_ms: i64) -> Result<()> {
        self.with(|lib| {
            lib.study_suspend(&card, suspend, now_ms)
                .map_err(to_js_error)
        })
    }

    /// Marks a card with the star (or takes it off).
    #[napi]
    pub fn study_star(&self, card: String, starred: bool, now_ms: i64) -> Result<()> {
        self.with(|lib| lib.study_star(&card, starred, now_ms).map_err(to_js_error))
    }

    #[napi]
    pub fn study_bury(&self, card: String, now_ms: i64) -> Result<()> {
        self.with(|lib| lib.study_bury(&card, now_ms).map_err(to_js_error))
    }

    #[napi]
    pub fn study_reset(&self, card: String, now_ms: i64) -> Result<()> {
        self.with(|lib| lib.study_reset(&card, now_ms).map_err(to_js_error))
    }

    #[napi]
    pub fn study_spread_backlog(&self, deck: String, days: u32, now_ms: i64) -> Result<u32> {
        self.with(|lib| {
            lib.study_spread_backlog(&deck, days, now_ms)
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn study_summary(&self, deck: String, since_ms: i64) -> Result<StudySummary> {
        self.with(|lib| {
            let x = lib.study_summary(&deck, since_ms).map_err(to_js_error)?;
            Ok(StudySummary {
                cards: x.cards,
                ratings: x.ratings,
                ms: x.ms as f64,
                right_percent: x.right_percent,
                by_rating: x.by_rating.to_vec(),
            })
        })
    }

    #[napi]
    pub fn study_stats(&self, deck: String, days: u32, now_ms: i64) -> Result<StudyStats> {
        self.with(|lib| {
            let x = lib.study_stats(&deck, days, now_ms).map_err(to_js_error)?;
            Ok(StudyStats {
                heatmap: x.heatmap,
                heatmap_start: x.heatmap_start,
                right_per_day: x.right_per_day,
                again_per_day: x.again_per_day,
                months: x.months,
                retention: x
                    .retention
                    .into_iter()
                    .map(|r| r.map_or(-1.0, f64::from))
                    .collect(),
                retention_period: x.retention_period.map(f64::from),
                target_retention: f64::from(x.target_retention),
                forecast: x.forecast,
                stability: x.stability,
                difficulty: x.difficulty,
                ratings_period: x.ratings_period,
                ratings_per_day: f64::from(x.ratings_per_day),
                ms_per_card: x.ms_per_card,
                minutes_per_day: f64::from(x.minutes_per_day),
                streak: x.streak,
                best_streak: x.best_streak,
                total_cards: x.total_cards,
                new_cards: x.new_cards,
                learning_cards: x.learning_cards,
                young_cards: x.young_cards,
                mature_cards: x.mature_cards,
                suspended_cards: x.suspended_cards,
            })
        })
    }

    #[napi]
    pub fn study_presets(&self) -> Result<Vec<StudyPreset>> {
        self.with(|lib| {
            lib.study_presets()
                .map(|m| {
                    m.into_iter()
                        .map(|(n, p)| StudyPreset::from_core(n, p))
                        .collect()
                })
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn set_study_preset(&self, preset: StudyPreset) -> Result<()> {
        self.with(|lib| {
            let old = lib.study_presets().map_err(to_js_error)?;
            lib.set_study_preset(&preset.name, &preset.to_core(old.get(&preset.name)))
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn remove_study_preset(&self, name: String) -> Result<()> {
        self.with(|lib| lib.remove_study_preset(&name).map_err(to_js_error))
    }

    #[napi]
    pub fn study_training_due(&self, preset: String, now_ms: i64) -> Result<bool> {
        self.with(|lib| lib.study_training_due(&preset, now_ms).map_err(to_js_error))
    }

    #[napi]
    pub fn study_train(&self, preset: String, now_ms: i64) -> Result<TrainReport> {
        self.with(|lib| {
            let r = lib.study_train(&preset, now_ms).map_err(to_js_error)?;
            Ok(TrainReport {
                preset: r.preset,
                reviews: r.reviews,
                error_before: f64::from(r.error_before),
                error_after: f64::from(r.error_after),
                applied: r.applied,
            })
        })
    }

    #[napi]
    pub fn study_reset_parameters(&self, preset: String) -> Result<()> {
        self.with(|lib| lib.study_reset_parameters(&preset).map_err(to_js_error))
    }

    /// Makes a card from handwriting. `question_png` and `answer_png` are
    /// pictures of selections that hold a PDF or an image.
    #[napi]
    pub fn make_ink_card(
        &self,
        card: NewInkCard,
        question_png: Option<Buffer>,
        answer_png: Option<Buffer>,
    ) -> Result<MadeCard> {
        let c = si::NewInkCard {
            question: card.question.to_core(question_png)?,
            answer: card.answer.to_core(answer_png)?,
            deck_file: card.deck_file,
            both_ways: card.both_ways,
            include_background: card.include_background,
        };
        self.with(|lib| lib.make_ink_card(&c).map(Into::into).map_err(to_js_error))
    }

    /// Takes a card that was just made out of its deck file again (Undo on
    /// the "Added to …" toast). False when it is gone already.
    #[napi]
    pub fn remove_card(&self, deck_file: String, block: String) -> Result<bool> {
        self.with(|lib| lib.remove_card(&deck_file, &block).map_err(to_js_error))
    }

    #[napi]
    pub fn default_deck_file(&self, notebook: String) -> Result<String> {
        self.with(|lib| lib.default_deck_file(&notebook).map_err(to_js_error))
    }

    #[napi]
    pub fn update_ink_card(&self, deck_file: String, block: String) -> Result<()> {
        self.with(|lib| lib.update_ink_card(&deck_file, &block).map_err(to_js_error))
    }

    #[napi]
    pub fn page_card_marks(&self, notebook: String, page: String) -> Result<Vec<PageCardMark>> {
        self.with(|lib| {
            lib.page_card_marks(&notebook, &page)
                .map(|l| {
                    l.into_iter()
                        .map(|m| PageCardMark {
                            deck_file: m.deck_file,
                            block: m.block,
                            side: m.side,
                            bbox: m.bbox.to_vec(),
                        })
                        .collect()
                })
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn cornell_cards(
        &self,
        notebook: String,
        page: String,
        cue: f64,
        summary: f64,
    ) -> Result<Vec<CornellBlock>> {
        self.with(|lib| {
            lib.cornell_cards(&notebook, &page, cue, summary)
                .map(|l| {
                    l.into_iter()
                        .map(|b| CornellBlock {
                            question: b.question.into(),
                            answer: b.answer.into(),
                        })
                        .collect()
                })
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn make_occlusion_card(
        &self,
        card: NewOcclusionCard,
        png: Option<Buffer>,
    ) -> Result<MadeCard> {
        let image = if let Some(p) = png {
            so::OcclusionImage::Png(p.to_vec())
        } else if let Some(sel) = &card.selection {
            so::OcclusionImage::Selection(sel.to_core(None))
        } else if let Some(path) = &card.path {
            so::OcclusionImage::Existing(path.clone())
        } else {
            return Err(napi_ohos::Error::from_reason(
                "an occlusion card needs a picture",
            ));
        };
        let c = so::NewOcclusionCard {
            image,
            masks: card.masks.into_iter().map(Into::into).collect(),
            mode: card.mode,
            deck_file: card.deck_file,
            notebook: card.notebook,
        };
        self.with(|lib| {
            lib.make_occlusion_card(&c)
                .map(Into::into)
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn set_occlusion_masks(
        &self,
        deck_file: String,
        block: String,
        masks: Vec<OcclusionMask>,
        mode: String,
    ) -> Result<()> {
        let masks: Vec<s::OcclusionMask> = masks.into_iter().map(Into::into).collect();
        self.with(|lib| {
            lib.set_occlusion_masks(&deck_file, &block, &masks, &mode)
                .map_err(to_js_error)
        })
    }

    /// `area` is `[x0, y0, x1, y1]`, or empty for the whole page.
    #[napi]
    pub fn page_tape_masks(
        &self,
        notebook: String,
        page: String,
        area: Vec<f64>,
    ) -> Result<Vec<OcclusionMask>> {
        let area = (area.len() == 4).then(|| bbox4(&area));
        self.with(|lib| {
            lib.page_tape_masks(&notebook, &page, area)
                .map(|l| l.into_iter().map(Into::into).collect())
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn occlusion_from_tape(
        &self,
        notebook: String,
        page: String,
        deck_file: String,
        png: Option<Buffer>,
    ) -> Result<MadeCard> {
        self.with(|lib| {
            lib.occlusion_from_tape(&notebook, &page, &deck_file, png.map(|b| b.to_vec()))
                .map(Into::into)
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn quiz_from_deck(&self, deck: String, options: QuizOptions, now_ms: i64) -> Result<Quiz> {
        let o = options_in(options);
        self.with(|lib| {
            lib.quiz_from_deck(&deck, &o, now_ms)
                .map(quiz_out)
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn quiz_from_file(&self, path: String, options: QuizOptions) -> Result<Quiz> {
        let o = options_in(options);
        self.with(|lib| {
            lib.quiz_from_file(&path, &o)
                .map(quiz_out)
                .map_err(to_js_error)
        })
    }

    /// Records a finished quiz; with `counts_as_review` the cards asked are
    /// rated Good or Again.
    #[napi]
    pub fn quiz_finish(
        &self,
        quiz: String,
        answers: Vec<QuizAnswer>,
        counts_as_review: bool,
        now_ms: i64,
    ) -> Result<QuizResult> {
        let answers: Vec<sq::QuizAnswer> = answers
            .into_iter()
            .map(|a| sq::QuizAnswer {
                question: a.question,
                cards: a.cards,
                right: a.right,
            })
            .collect();
        self.with(|lib| {
            lib.quiz_finish(&quiz, &answers, counts_as_review, now_ms)
                .map(result_out)
                .map_err(to_js_error)
        })
    }

    /// Finished quizzes of a quiz file or deck (`""` for all).
    #[napi]
    pub fn quiz_results(&self, quiz: String) -> Result<Vec<QuizResult>> {
        self.with(|lib| {
            lib.quiz_results(&quiz)
                .map(|l| l.into_iter().map(result_out).collect())
                .map_err(to_js_error)
        })
    }

    /// "Export as HTML": one file that runs offline in any browser.
    #[napi]
    pub fn quiz_html(&self, quiz: Quiz, lang: String) -> Result<String> {
        let q = quiz_in(quiz);
        self.with(|lib| lib.quiz_html(&q, &lang).map_err(to_js_error))
    }

    #[napi]
    pub fn timer_settings(&self) -> TimerSettings {
        let s = self.with(|lib| lib.timer_settings());
        TimerSettings {
            focus_min: s.focus_min,
            short_min: s.short_min,
            long_min: s.long_min,
            long_every: s.long_every,
            auto_continue: s.auto_continue,
            daily_line: s.daily_line,
        }
    }

    /// The library's study timer now.
    #[napi]
    pub fn timer(&self, now_ms: i64) -> Result<TimerState> {
        self.with(|lib| lib.timer(now_ms).map(timer_out).map_err(to_js_error))
    }

    /// Starts `focus`, `short-break`, `long-break` or `stopwatch`.
    #[napi]
    pub fn timer_start(&self, phase: String, subject: String, now_ms: i64) -> Result<TimerState> {
        self.with(|lib| {
            lib.timer_start(&phase, &subject, now_ms)
                .map(timer_out)
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn timer_pause(&self, now_ms: i64) -> Result<TimerState> {
        self.with(|lib| lib.timer_pause(now_ms).map(timer_out).map_err(to_js_error))
    }

    #[napi]
    pub fn timer_resume(&self, now_ms: i64) -> Result<TimerState> {
        self.with(|lib| lib.timer_resume(now_ms).map(timer_out).map_err(to_js_error))
    }

    /// Stops the timer; returns the session when it counted (a minute or more).
    #[napi]
    pub fn timer_stop(&self, now_ms: i64) -> Result<Option<StudySession>> {
        self.with(|lib| {
            lib.timer_stop(now_ms)
                .map(|s| s.map(session_out))
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn timer_skip(&self, now_ms: i64) -> Result<TimerState> {
        self.with(|lib| lib.timer_skip(now_ms).map(timer_out).map_err(to_js_error))
    }

    /// Call when a phase should have ended: records it and moves on.
    #[napi]
    pub fn timer_tick(&self, now_ms: i64) -> Result<TimerTick> {
        self.with(|lib| {
            let (state, ended) = lib.timer_tick(now_ms).map_err(to_js_error)?;
            Ok(TimerTick {
                state: timer_out(state),
                ended,
            })
        })
    }

    #[napi]
    pub fn study_sessions(&self) -> Result<Vec<StudySession>> {
        self.with(|lib| {
            lib.study_sessions()
                .map(|l| l.into_iter().map(session_out).collect())
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn timer_stats(&self, days: u32, now_ms: i64) -> Result<TimerStats> {
        self.with(|lib| {
            let s = lib.timer_stats(days, now_ms).map_err(to_js_error)?;
            Ok(TimerStats {
                minutes_per_day: s.minutes_per_day,
                subjects: s
                    .subjects
                    .into_iter()
                    .map(|(subject, minutes, blocks)| SubjectTime {
                        subject,
                        minutes,
                        blocks,
                    })
                    .collect(),
                minutes: s.minutes,
                blocks: s.blocks,
            })
        })
    }

    /// Focus mode starts on this device (`dnd_before`: Android's filter).
    #[napi]
    pub fn focus_begin(&self, dnd_before: Option<i32>, now_ms: i64) -> Result<()> {
        self.with(|lib| lib.focus_begin(dnd_before, now_ms).map_err(to_js_error))
    }

    /// Focus mode ends; returns the record to restore Do Not Disturb.
    #[napi]
    pub fn focus_end(&self) -> Result<Option<FocusRecord>> {
        self.with(|lib| {
            Ok(lib.focus_end().map_err(to_js_error)?.map(|r| FocusRecord {
                since_ms: r.since,
                dnd_before: r.dnd_before,
            }))
        })
    }

    /// Focus mode as recorded on this device, e.g. after a crash.
    #[napi]
    pub fn focus_status(&self) -> Option<FocusRecord> {
        self.with(|lib| lib.focus_status()).map(|r| FocusRecord {
            since_ms: r.since,
            dnd_before: r.dnd_before,
        })
    }
}
