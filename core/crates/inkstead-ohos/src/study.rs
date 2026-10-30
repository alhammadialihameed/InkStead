// SPDX-License-Identifier: GPL-3.0-or-later

//! Study (M7): flashcards in Markdown, spaced repetition with FSRS, study
//! sessions and statistics, the same API as the UniFFI bindings. Small
//! numbers are plain numbers; a missing retention is -1.

// The free functions are called only from ArkTS.
#![cfg_attr(test, allow(dead_code))]

use core::study as s;
use inkstead_core as core;

use napi_derive_ohos::napi;
use napi_ohos::Result;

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
}
