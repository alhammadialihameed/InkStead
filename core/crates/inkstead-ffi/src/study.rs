// SPDX-License-Identifier: GPL-3.0-or-later

//! Study (M7): flashcards in Markdown, spaced repetition with FSRS, study
//! sessions and statistics. Times are Unix ms; the apps pass `now_ms` so
//! tests and the study day stay in their hands.

use core::study as s;
use core::study::ink as si;
use core::study::occlusion as so;
use core::study::quiz as sq;
use core::study::timer as st;
use inkstead_core as core;

use crate::ink::{InkPoint, StrokeStyle, core_points};
use crate::{InkLibrary, InksteadError};

/// A card to review: one side of a card block.
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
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
    /// Occlusion cards: the image (item path), its shapes, the mode and the
    /// id of the shapes asked.
    pub image: Option<String>,
    pub masks: Vec<OcclusionMask>,
    pub mode: String,
    pub asked: u32,
    /// A card made from handwriting: the link to its page.
    pub source: Option<String>,
}

/// A shape of an occlusion card, relative to the image (0 to 1).
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct OcclusionMask {
    /// Shapes with the same id are one card.
    pub id: u32,
    /// `rect` or `path`.
    pub shape: String,
    pub x: f64,
    pub y: f64,
    pub width: f64,
    pub height: f64,
    /// For `path`: `M0.4 0.7 L0.52 0.71 L0.5 0.8 Z`.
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

/// Part of a page picked with the lasso.
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct InkSelection {
    pub notebook: String,
    pub page: String,
    pub strokes: Vec<String>,
    /// `[x0, y0, x1, y1]`, pt.
    pub bbox: Vec<f64>,
    /// The app's picture when the selection holds a PDF or a picture.
    pub png: Option<Vec<u8>>,
}

fn bbox4(v: &[f64]) -> [f64; 4] {
    let g = |i: usize| v.get(i).copied().unwrap_or(0.0);
    [g(0), g(1), g(2), g(3)]
}

impl From<InkSelection> for si::InkSelection {
    fn from(x: InkSelection) -> Self {
        si::InkSelection {
            notebook: x.notebook,
            page: x.page,
            strokes: x.strokes,
            bbox: bbox4(&x.bbox),
            png: x.png,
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
            png: x.png,
        }
    }
}

/// A stroke written in the card panel.
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct WrittenStroke {
    pub style: StrokeStyle,
    pub points: Vec<InkPoint>,
}

/// One side of a new card from handwriting.
#[derive(Clone, Debug, PartialEq, uniffi::Enum)]
pub enum InkSide {
    /// Lassoed; with `text`, the recognized text goes on the card.
    Selection {
        selection: InkSelection,
        text: Option<String>,
    },
    Text {
        text: String,
    },
    Written {
        strokes: Vec<WrittenStroke>,
    },
}

impl InkSide {
    fn into_core(self) -> Result<si::InkSide, InksteadError> {
        Ok(match self {
            InkSide::Selection { selection, text } => si::InkSide::Selection {
                selection: selection.into(),
                text,
            },
            InkSide::Text { text } => si::InkSide::Text(text),
            InkSide::Written { strokes } => si::InkSide::Written(
                strokes
                    .into_iter()
                    .map(|w| Ok((w.style.to_core()?, core_points(w.points))))
                    .collect::<Result<_, InksteadError>>()?,
            ),
        })
    }
}

#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct NewInkCard {
    pub question: InkSide,
    pub answer: InkSide,
    /// Empty for the notebook's deck file.
    pub deck_file: String,
    pub both_ways: bool,
    pub include_background: bool,
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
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

/// A card made from strokes on a page, for its icon there.
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct PageCardMark {
    pub deck_file: String,
    pub block: String,
    /// `question` or `answer`.
    pub side: String,
    pub bbox: Vec<f64>,
}

#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct CornellBlock {
    pub question: InkSelection,
    pub answer: InkSelection,
}

/// The picture of an occlusion card.
#[derive(Clone, Debug, PartialEq, uniffi::Enum)]
pub enum OcclusionImage {
    Png {
        png: Vec<u8>,
    },
    Selection {
        selection: InkSelection,
    },
    /// An image in the library, by item path.
    Existing {
        path: String,
    },
}

#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct NewOcclusionCard {
    pub image: OcclusionImage,
    pub masks: Vec<OcclusionMask>,
    /// `hide-all-guess-one` or `hide-one-guess-one`.
    pub mode: String,
    pub deck_file: String,
    pub notebook: Option<String>,
}

/// A freeform shape: the outline (image coordinates) as a closed path
/// relative to an image of `width` × `height`.
#[uniffi::export]
pub fn occlusion_freeform_path(points: Vec<InkPoint>, width: f64, height: f64) -> String {
    so::freeform_path(&crate::ink::path_points(points), width, height)
}

/// One question of a quiz (LRN-08).
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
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

#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct Quiz {
    /// The quiz file, or `deck:<deck>`.
    pub source: String,
    pub title: String,
    pub questions: Vec<QuizQuestion>,
    /// Seconds, 0 for none.
    pub time_limit: u32,
}

#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct QuizOptions {
    pub count: u32,
    pub kinds: Vec<String>,
    pub hard_only: bool,
    pub shuffle: bool,
    pub time_limit: u32,
    pub seed: u64,
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct QuizAnswer {
    pub question: String,
    pub cards: Vec<String>,
    pub right: bool,
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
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
        seed: o.seed,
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
#[uniffi::export]
pub fn default_quiz_options() -> QuizOptions {
    let o = sq::QuizOptions::default();
    QuizOptions {
        count: o.count,
        kinds: o.kinds,
        hard_only: o.hard_only,
        shuffle: o.shuffle,
        time_limit: o.time_limit,
        seed: o.seed,
    }
}

/// Compares a typed or recognized answer: `right`, `almost` (one letter
/// off: "count it?") or `wrong`.
#[uniffi::export]
pub fn check_quiz_answer(given: String, accepted: Vec<String>) -> String {
    sq::check_answer(&given, &accepted).as_str().to_owned()
}

/// The study timer now (LRN-09).
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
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

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct TimerTick {
    pub state: TimerState,
    /// The phase that just ended, for the end signal.
    pub ended: Option<String>,
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct TimerSettings {
    pub focus_min: u32,
    pub short_min: u32,
    pub long_min: u32,
    pub long_every: u32,
    pub auto_continue: bool,
    pub daily_line: bool,
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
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

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct SubjectTime {
    pub subject: String,
    pub minutes: u32,
    pub blocks: u32,
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct TimerStats {
    pub minutes_per_day: Vec<u32>,
    pub subjects: Vec<SubjectTime>,
    pub minutes: u32,
    pub blocks: u32,
}

/// Focus mode on this device, still there after a crash.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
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
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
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
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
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

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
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

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct StudyOverview {
    pub decks: Vec<DeckCount>,
    pub streak: u32,
    pub best_streak: u32,
    pub studied_today: u32,
    pub daily_goal: u32,
    pub next_due_ms: Option<i64>,
}

#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct StudyQueue {
    pub cards: Vec<StudyCard>,
    pub new: u32,
    pub learning: u32,
    pub due: u32,
    pub next_due_ms: Option<i64>,
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct RatingPreview {
    /// 1 Again, 2 Hard, 3 Good, 4 Easy.
    pub rating: u8,
    pub due_ms: i64,
    /// From now.
    pub interval_ms: i64,
}

/// Where a card stands.
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct CardStateInfo {
    /// `new`, `learning`, `review` or `relearning`.
    pub phase: String,
    pub step: u32,
    pub stability: Option<f32>,
    pub difficulty: Option<f32>,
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
            stability: c.memory.map(|m| m.stability),
            difficulty: c.memory.map(|m| m.difficulty),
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

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct StudySummary {
    pub cards: u32,
    pub ratings: u32,
    pub ms: u64,
    pub right_percent: u32,
    /// Again, Hard, Good, Easy.
    pub by_rating: Vec<u32>,
}

#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct StudyStats {
    pub heatmap: Vec<u32>,
    pub heatmap_start: String,
    pub right_per_day: Vec<u32>,
    pub again_per_day: Vec<u32>,
    pub months: Vec<String>,
    pub retention: Vec<Option<f32>>,
    pub retention_period: Option<f32>,
    /// Number of review ratings behind retention_period, excluding learning steps.
    pub reviews_period: u32,
    pub target_retention: f32,
    pub forecast: Vec<u32>,
    /// Upper edges in days: 1, 3, 7, 14, 30, 90, 180, 365, then more.
    pub stability: Vec<u32>,
    pub difficulty: Vec<u32>,
    pub ratings_period: u32,
    pub ratings_per_day: f32,
    pub ms_per_card: u32,
    pub minutes_per_day: f32,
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
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct StudyPreset {
    pub name: String,
    /// 21 parameters, or empty for the defaults.
    pub w: Vec<f32>,
    pub retention: f32,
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
    pub buttons: u8,
    pub auto_train: bool,
    pub trained_at_ms: i64,
    pub error_before: Option<f32>,
    pub error_after: Option<f32>,
}

impl StudyPreset {
    fn from_core(name: String, p: s::Preset) -> Self {
        StudyPreset {
            name,
            w: p.w,
            retention: p.retention,
            decks: p.decks,
            new_per_day: p.new_per_day,
            reviews_per_day: p.reviews_per_day,
            learning_steps: p.learning_steps,
            relearning_steps: p.relearning_steps,
            max_interval: p.max_interval,
            order: p.order,
            buttons: p.buttons,
            auto_train: p.auto_train,
            trained_at_ms: p.trained_at,
            error_before: p.error_before,
            error_after: p.error_after,
        }
    }

    /// The core preset, keeping what only training sets.
    fn to_core(&self, old: Option<&s::Preset>) -> s::Preset {
        let old = old.cloned().unwrap_or_default();
        s::Preset {
            w: self.w.clone(),
            retention: self.retention,
            decks: self.decks.clone(),
            new_per_day: self.new_per_day,
            reviews_per_day: self.reviews_per_day,
            learning_steps: self.learning_steps.clone(),
            relearning_steps: self.relearning_steps.clone(),
            max_interval: self.max_interval,
            order: self.order.clone(),
            buttons: self.buttons,
            auto_train: self.auto_train,
            ..old
        }
    }
}

#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct TrainReport {
    pub preset: String,
    pub reviews: u32,
    /// Prediction error in percent, before and after.
    pub error_before: f32,
    pub error_after: f32,
    pub applied: bool,
}

#[uniffi::export]
impl InkLibrary {
    /// The card blocks of a note, for the editor's margin.
    pub fn card_marks(&self, path: String) -> Result<Vec<CardMark>, InksteadError> {
        self.with(|lib| {
            Ok(lib
                .card_marks(&path)?
                .into_iter()
                .map(|m| CardMark {
                    id: m.id,
                    line: m.line,
                    end_line: m.end_line,
                    form: m.form.as_str().to_owned(),
                    deck: m.deck,
                    sides: m.sides,
                    warning: warning(m.warning),
                })
                .collect())
        })
    }

    /// True when the note's front matter is broken (its deck tag unread).
    pub fn card_yaml_error(&self, path: String) -> Result<bool, InksteadError> {
        self.with(|lib| Ok(lib.card_yaml_error(&path)?))
    }

    pub fn card_syntax(&self) -> CardSyntax {
        let c = self.inner.card_syntax();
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

    /// True when ratings write `<!--SR:…-->` comments into notes (a vault
    /// with the Obsidian Spaced Repetition plugin).
    pub fn writes_sr_comments(&self) -> bool {
        self.inner.writes_sr_comments()
    }

    pub fn study_overview(&self, now_ms: i64) -> Result<StudyOverview, InksteadError> {
        self.with(|lib| {
            let o = lib.study_overview(now_ms)?;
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

    /// The cards to review now in `deck` and its subdecks (`""` for all).
    pub fn study_queue(
        &self,
        deck: String,
        extra_new: u32,
        now_ms: i64,
    ) -> Result<StudyQueue, InksteadError> {
        self.with(|lib| {
            let q = lib.study_queue(&deck, extra_new, now_ms)?;
            Ok(StudyQueue {
                cards: q.cards.into_iter().map(Into::into).collect(),
                new: q.new,
                learning: q.learning,
                due: q.due,
                next_due_ms: q.next_due,
            })
        })
    }

    /// "Practice more": cards most at risk first; do not rate them.
    pub fn study_practice(
        &self,
        deck: String,
        count: u32,
        now_ms: i64,
    ) -> Result<Vec<StudyCard>, InksteadError> {
        self.with(|lib| {
            Ok(lib
                .study_practice(&deck, count, now_ms)?
                .into_iter()
                .map(Into::into)
                .collect())
        })
    }

    pub fn study_preview(
        &self,
        card: String,
        now_ms: i64,
    ) -> Result<Vec<RatingPreview>, InksteadError> {
        self.with(|lib| {
            Ok(lib
                .study_preview(&card, now_ms)?
                .into_iter()
                .map(|p| RatingPreview {
                    rating: p.rating,
                    due_ms: p.due,
                    interval_ms: p.interval,
                })
                .collect())
        })
    }

    pub fn study_card_state(
        &self,
        card: String,
        now_ms: i64,
    ) -> Result<CardStateInfo, InksteadError> {
        self.with(|lib| Ok(lib.study_card_state(&card, now_ms)?.into()))
    }

    /// Records a rating (1 to 4) after `ms` on the card.
    pub fn study_rate(
        &self,
        card: String,
        rating: u8,
        ms: u32,
        now_ms: i64,
    ) -> Result<CardStateInfo, InksteadError> {
        self.with(|lib| Ok(lib.study_rate(&card, rating, ms, now_ms)?.into()))
    }

    /// Takes back this device's last rating; returns the card.
    pub fn study_undo(&self, now_ms: i64) -> Result<Option<String>, InksteadError> {
        self.with(|lib| Ok(lib.study_undo(now_ms)?))
    }

    pub fn study_suspend(
        &self,
        card: String,
        suspend: bool,
        now_ms: i64,
    ) -> Result<(), InksteadError> {
        self.with(|lib| Ok(lib.study_suspend(&card, suspend, now_ms)?))
    }

    /// Marks a card with the star (or takes it off).
    pub fn study_star(
        &self,
        card: String,
        starred: bool,
        now_ms: i64,
    ) -> Result<(), InksteadError> {
        self.with(|lib| Ok(lib.study_star(&card, starred, now_ms)?))
    }

    /// Hides a card until tomorrow's study day.
    pub fn study_bury(&self, card: String, now_ms: i64) -> Result<(), InksteadError> {
        self.with(|lib| Ok(lib.study_bury(&card, now_ms)?))
    }

    pub fn study_reset(&self, card: String, now_ms: i64) -> Result<(), InksteadError> {
        self.with(|lib| Ok(lib.study_reset(&card, now_ms)?))
    }

    /// Spreads the reviews due now over `days` days; returns how many moved.
    pub fn study_spread_backlog(
        &self,
        deck: String,
        days: u32,
        now_ms: i64,
    ) -> Result<u32, InksteadError> {
        self.with(|lib| Ok(lib.study_spread_backlog(&deck, days, now_ms)?))
    }

    /// This device's ratings since `since_ms` (the session's start).
    pub fn study_summary(
        &self,
        deck: String,
        since_ms: i64,
    ) -> Result<StudySummary, InksteadError> {
        self.with(|lib| {
            let x = lib.study_summary(&deck, since_ms)?;
            Ok(StudySummary {
                cards: x.cards,
                ratings: x.ratings,
                ms: x.ms,
                right_percent: x.right_percent,
                by_rating: x.by_rating.to_vec(),
            })
        })
    }

    pub fn study_stats(
        &self,
        deck: String,
        days: u32,
        now_ms: i64,
    ) -> Result<StudyStats, InksteadError> {
        self.with(|lib| {
            let x = lib.study_stats(&deck, days, now_ms)?;
            Ok(StudyStats {
                heatmap: x.heatmap,
                heatmap_start: x.heatmap_start,
                right_per_day: x.right_per_day,
                again_per_day: x.again_per_day,
                months: x.months,
                retention: x.retention,
                retention_period: x.retention_period,
                reviews_period: x.reviews_period,
                target_retention: x.target_retention,
                forecast: x.forecast,
                stability: x.stability,
                difficulty: x.difficulty,
                ratings_period: x.ratings_period,
                ratings_per_day: x.ratings_per_day,
                ms_per_card: x.ms_per_card,
                minutes_per_day: x.minutes_per_day,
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

    pub fn study_presets(&self) -> Result<Vec<StudyPreset>, InksteadError> {
        self.with(|lib| {
            Ok(lib
                .study_presets()?
                .into_iter()
                .map(|(n, p)| StudyPreset::from_core(n, p))
                .collect())
        })
    }

    pub fn set_study_preset(&self, preset: StudyPreset) -> Result<(), InksteadError> {
        self.with(|lib| {
            let old = lib.study_presets()?;
            Ok(lib.set_study_preset(&preset.name, &preset.to_core(old.get(&preset.name)))?)
        })
    }

    pub fn remove_study_preset(&self, name: String) -> Result<(), InksteadError> {
        self.with(|lib| Ok(lib.remove_study_preset(&name)?))
    }

    /// True when the preset should be trained (run [`Self::study_train`]
    /// in a background job while charging).
    pub fn study_training_due(&self, preset: String, now_ms: i64) -> Result<bool, InksteadError> {
        self.with(|lib| Ok(lib.study_training_due(&preset, now_ms)?))
    }

    /// Trains a preset's parameters. Takes seconds.
    pub fn study_train(&self, preset: String, now_ms: i64) -> Result<TrainReport, InksteadError> {
        self.with(|lib| {
            let r = lib.study_train(&preset, now_ms)?;
            Ok(TrainReport {
                preset: r.preset,
                reviews: r.reviews,
                error_before: r.error_before,
                error_after: r.error_after,
                applied: r.applied,
            })
        })
    }

    pub fn study_reset_parameters(&self, preset: String) -> Result<(), InksteadError> {
        self.with(|lib| Ok(lib.study_reset_parameters(&preset)?))
    }

    /// Makes a card from handwriting and adds it to its deck file.
    pub fn make_ink_card(&self, card: NewInkCard) -> Result<MadeCard, InksteadError> {
        let c = si::NewInkCard {
            question: card.question.into_core()?,
            answer: card.answer.into_core()?,
            deck_file: card.deck_file,
            both_ways: card.both_ways,
            include_background: card.include_background,
        };
        self.with(|lib| Ok(lib.make_ink_card(&c)?.into()))
    }

    /// Takes a card that was just made out of its deck file again (Undo on
    /// the "Added to …" toast). False when it is gone already.
    pub fn remove_card(&self, deck_file: String, block: String) -> Result<bool, InksteadError> {
        self.with(|lib| Ok(lib.remove_card(&deck_file, &block)?))
    }

    /// The deck file a notebook's cards go to by default.
    pub fn default_deck_file(&self, notebook: String) -> Result<String, InksteadError> {
        self.with(|lib| Ok(lib.default_deck_file(&notebook)?))
    }

    /// "Update from source": draws a card's images again from its strokes.
    pub fn update_ink_card(&self, deck_file: String, block: String) -> Result<(), InksteadError> {
        self.with(|lib| Ok(lib.update_ink_card(&deck_file, &block)?))
    }

    /// Cards made from strokes on a page, for their icons.
    pub fn page_card_marks(
        &self,
        notebook: String,
        page: String,
    ) -> Result<Vec<PageCardMark>, InksteadError> {
        self.with(|lib| {
            Ok(lib
                .page_card_marks(&notebook, &page)?
                .into_iter()
                .map(|m| PageCardMark {
                    deck_file: m.deck_file,
                    block: m.block,
                    side: m.side,
                    bbox: m.bbox.to_vec(),
                })
                .collect())
        })
    }

    /// The cards a Cornell page gives; `cue` is the cue column's share of
    /// the width, `summary` where the summary starts (share of the height).
    pub fn cornell_cards(
        &self,
        notebook: String,
        page: String,
        cue: f64,
        summary: f64,
    ) -> Result<Vec<CornellBlock>, InksteadError> {
        self.with(|lib| {
            Ok(lib
                .cornell_cards(&notebook, &page, cue, summary)?
                .into_iter()
                .map(|b| CornellBlock {
                    question: b.question.into(),
                    answer: b.answer.into(),
                })
                .collect())
        })
    }

    pub fn make_occlusion_card(&self, card: NewOcclusionCard) -> Result<MadeCard, InksteadError> {
        let c = so::NewOcclusionCard {
            image: match card.image {
                OcclusionImage::Png { png } => so::OcclusionImage::Png(png),
                OcclusionImage::Selection { selection } => {
                    so::OcclusionImage::Selection(selection.into())
                }
                OcclusionImage::Existing { path } => so::OcclusionImage::Existing(path),
            },
            masks: card.masks.into_iter().map(Into::into).collect(),
            mode: card.mode,
            deck_file: card.deck_file,
            notebook: card.notebook,
        };
        self.with(|lib| Ok(lib.make_occlusion_card(&c)?.into()))
    }

    pub fn set_occlusion_masks(
        &self,
        deck_file: String,
        block: String,
        masks: Vec<OcclusionMask>,
        mode: String,
    ) -> Result<(), InksteadError> {
        let masks: Vec<s::OcclusionMask> = masks.into_iter().map(Into::into).collect();
        self.with(|lib| Ok(lib.set_occlusion_masks(&deck_file, &block, &masks, &mode)?))
    }

    /// The tape strips on a page as shapes, relative to `area`
    /// (`[x0, y0, x1, y1]`; empty for the whole page).
    pub fn page_tape_masks(
        &self,
        notebook: String,
        page: String,
        area: Vec<f64>,
    ) -> Result<Vec<OcclusionMask>, InksteadError> {
        let area = (area.len() == 4).then(|| bbox4(&area));
        self.with(|lib| {
            Ok(lib
                .page_tape_masks(&notebook, &page, area)?
                .into_iter()
                .map(Into::into)
                .collect())
        })
    }

    /// "Make occlusion cards from tape" for a whole page.
    pub fn occlusion_from_tape(
        &self,
        notebook: String,
        page: String,
        deck_file: String,
        png: Option<Vec<u8>>,
    ) -> Result<MadeCard, InksteadError> {
        self.with(|lib| {
            Ok(lib
                .occlusion_from_tape(&notebook, &page, &deck_file, png)?
                .into())
        })
    }

    pub fn quiz_from_deck(
        &self,
        deck: String,
        options: QuizOptions,
        now_ms: i64,
    ) -> Result<Quiz, InksteadError> {
        let o = options_in(options);
        self.with(|lib| Ok(quiz_out(lib.quiz_from_deck(&deck, &o, now_ms)?)))
    }

    pub fn quiz_from_file(
        &self,
        path: String,
        options: QuizOptions,
    ) -> Result<Quiz, InksteadError> {
        let o = options_in(options);
        self.with(|lib| Ok(quiz_out(lib.quiz_from_file(&path, &o)?)))
    }

    /// Records a finished quiz; with `counts_as_review` the cards asked are
    /// rated Good or Again.
    pub fn quiz_finish(
        &self,
        quiz: String,
        answers: Vec<QuizAnswer>,
        counts_as_review: bool,
        now_ms: i64,
    ) -> Result<QuizResult, InksteadError> {
        let answers: Vec<sq::QuizAnswer> = answers
            .into_iter()
            .map(|a| sq::QuizAnswer {
                question: a.question,
                cards: a.cards,
                right: a.right,
            })
            .collect();
        self.with(|lib| {
            Ok(result_out(lib.quiz_finish(
                &quiz,
                &answers,
                counts_as_review,
                now_ms,
            )?))
        })
    }

    /// Finished quizzes of a quiz file or deck (`""` for all).
    pub fn quiz_results(&self, quiz: String) -> Result<Vec<QuizResult>, InksteadError> {
        self.with(|lib| {
            Ok(lib
                .quiz_results(&quiz)?
                .into_iter()
                .map(result_out)
                .collect())
        })
    }

    /// "Export as HTML": one file that runs offline in any browser.
    pub fn quiz_html(&self, quiz: Quiz, lang: String) -> Result<String, InksteadError> {
        let q = quiz_in(quiz);
        self.with(|lib| Ok(lib.quiz_html(&q, &lang)?))
    }

    pub fn timer_settings(&self) -> TimerSettings {
        let s = self.inner.timer_settings();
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
    pub fn timer(&self, now_ms: i64) -> Result<TimerState, InksteadError> {
        self.with(|lib| Ok(timer_out(lib.timer(now_ms)?)))
    }

    /// Starts `focus`, `short-break`, `long-break` or `stopwatch`.
    pub fn timer_start(
        &self,
        phase: String,
        subject: String,
        now_ms: i64,
    ) -> Result<TimerState, InksteadError> {
        self.with(|lib| Ok(timer_out(lib.timer_start(&phase, &subject, now_ms)?)))
    }

    pub fn timer_pause(&self, now_ms: i64) -> Result<TimerState, InksteadError> {
        self.with(|lib| Ok(timer_out(lib.timer_pause(now_ms)?)))
    }

    pub fn timer_resume(&self, now_ms: i64) -> Result<TimerState, InksteadError> {
        self.with(|lib| Ok(timer_out(lib.timer_resume(now_ms)?)))
    }

    /// Stops the timer; returns the session when it counted (a minute or more).
    pub fn timer_stop(&self, now_ms: i64) -> Result<Option<StudySession>, InksteadError> {
        self.with(|lib| Ok(lib.timer_stop(now_ms)?.map(session_out)))
    }

    pub fn timer_skip(&self, now_ms: i64) -> Result<TimerState, InksteadError> {
        self.with(|lib| Ok(timer_out(lib.timer_skip(now_ms)?)))
    }

    /// Call when a phase should have ended: records it and moves on.
    pub fn timer_tick(&self, now_ms: i64) -> Result<TimerTick, InksteadError> {
        self.with(|lib| {
            let (state, ended) = lib.timer_tick(now_ms)?;
            Ok(TimerTick {
                state: timer_out(state),
                ended,
            })
        })
    }

    pub fn study_sessions(&self) -> Result<Vec<StudySession>, InksteadError> {
        self.with(|lib| Ok(lib.study_sessions()?.into_iter().map(session_out).collect()))
    }

    pub fn timer_stats(&self, days: u32, now_ms: i64) -> Result<TimerStats, InksteadError> {
        self.with(|lib| {
            let s = lib.timer_stats(days, now_ms)?;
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
    pub fn focus_begin(&self, dnd_before: Option<i32>, now_ms: i64) -> Result<(), InksteadError> {
        self.with(|lib| Ok(lib.focus_begin(dnd_before, now_ms)?))
    }

    /// Focus mode ends; returns the record to restore Do Not Disturb.
    pub fn focus_end(&self) -> Result<Option<FocusRecord>, InksteadError> {
        self.with(|lib| {
            Ok(lib.focus_end()?.map(|r| FocusRecord {
                since_ms: r.since,
                dnd_before: r.dnd_before,
            }))
        })
    }

    /// Focus mode as recorded on this device, e.g. after a crash.
    pub fn focus_status(&self) -> Option<FocusRecord> {
        self.inner.focus_status().map(|r| FocusRecord {
            since_ms: r.since,
            dnd_before: r.dnd_before,
        })
    }
}
