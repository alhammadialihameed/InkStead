// SPDX-License-Identifier: GPL-3.0-or-later

//! Training the FSRS parameters on the device (LRN-04 step 6): once a
//! preset has 1,000 ratings, and again monthly or every 1,000 new ratings.
//! The apps run it as a background job while charging. New parameters are
//! kept only when they predict the history better than the old ones.

use std::collections::HashMap;

use fsrs::{ComputeParametersInput, FSRS, FSRSItem, FSRSReview, compute_parameters};

use super::history::{Preset, ReviewEvent};
use super::schedule::{DAY, Days};
use super::session::{forget_states, preset_for};
use crate::error::{Error, Result};
use crate::library::Library;

/// Ratings a preset needs before it is trained.
pub const MIN_REVIEWS: u32 = 1000;

/// What a training run did.
#[derive(Clone, Debug, PartialEq)]
pub struct TrainReport {
    pub preset: String,
    pub reviews: u32,
    /// Prediction error (RMSE over bins, in percent) with the old and the
    /// new parameters.
    pub error_before: f32,
    pub error_after: f32,
    /// True when the new parameters were saved.
    pub applied: bool,
}

/// The training items of a history: for every card, one item per rating
/// after the first, holding the ratings up to it with the whole days
/// between them.
pub(crate) fn items(events: &[&ReviewEvent], days: Days) -> Vec<FSRSItem> {
    let mut by_card: HashMap<&str, Vec<&ReviewEvent>> = HashMap::new();
    for e in events {
        if e.kind.is_rating() {
            by_card.entry(e.card.as_str()).or_default().push(e);
        }
    }
    let mut cards: Vec<_> = by_card.into_iter().collect();
    cards.sort_by(|a, b| a.0.cmp(b.0));
    let mut out = Vec::new();
    for (_, mut evs) in cards {
        evs.sort_by(|a, b| a.sort_key().cmp(&b.sort_key()));
        let mut reviews: Vec<FSRSReview> = Vec::new();
        let mut prev: Option<i64> = None;
        for e in evs {
            let day = days.day(e.t);
            let delta_t = prev.map_or(0, |p| (day - p).max(0) as u32);
            prev = Some(day);
            reviews.push(FSRSReview {
                rating: u32::from(e.rating.clamp(1, 4)),
                delta_t,
            });
            if reviews.len() > 1 {
                let item = FSRSItem {
                    reviews: reviews.clone(),
                };
                if item.long_term_review_cnt() > 0 {
                    out.push(item);
                }
            }
        }
    }
    out
}

fn rmse(w: &[f32], items: &[FSRSItem]) -> Option<f32> {
    let fsrs = FSRS::new(w).ok()?;
    fsrs.evaluate(items.to_vec(), |_| true)
        .ok()
        .map(|m| m.rmse_bins * 100.0)
}

impl Library {
    /// Ratings a preset's decks have in the history.
    pub fn study_preset_reviews(&self, preset: &str) -> Result<u32> {
        let doc = self.study_doc()?;
        let presets = doc.presets();
        Ok(doc
            .events()
            .iter()
            .filter(|e| e.kind.is_rating() && preset_for(&presets, &e.deck).0 == preset)
            .count() as u32)
    }

    /// True when a preset should be trained now: automatic training is on,
    /// it has enough ratings, and it was never trained, or 1,000 ratings or
    /// a month ago.
    pub fn study_training_due(&self, preset: &str, now_ms: i64) -> Result<bool> {
        let presets = self.study_presets()?;
        let Some(p) = presets.get(preset) else {
            return Ok(false);
        };
        if !p.auto_train {
            return Ok(false);
        }
        let n = self.study_preset_reviews(preset)?;
        if n < MIN_REVIEWS {
            return Ok(false);
        }
        Ok(p.trained_at == 0
            || n.saturating_sub(p.trained_at_reviews) >= MIN_REVIEWS
            || now_ms - p.trained_at >= 30 * DAY)
    }

    /// Trains a preset's parameters on its history. Slow (seconds): run it
    /// in the background.
    pub fn study_train(&self, preset: &str, now_ms: i64) -> Result<TrainReport> {
        let doc = self.study_doc()?;
        let presets = doc.presets();
        let Some(current) = presets.get(preset).cloned() else {
            return Err(Error::NotFound(format!("preset {preset}")));
        };
        let events = doc.events();
        let mine: Vec<&ReviewEvent> = events
            .iter()
            .filter(|e| e.kind.is_rating() && preset_for(&presets, &e.deck).0 == preset)
            .collect();
        let reviews = mine.len() as u32;
        let train_set = items(&mine, self.study_days());
        if train_set.is_empty() {
            return Err(Error::InvalidArgument("not enough reviews to train".into()));
        }
        let old_w: Vec<f32> = if current.w.len() == 21 {
            current.w.clone()
        } else {
            fsrs::DEFAULT_PARAMETERS.to_vec()
        };
        let before = rmse(&old_w, &train_set).unwrap_or(f32::MAX);
        let new_w = compute_parameters(ComputeParametersInput {
            train_set: train_set.clone(),
            num_relearning_steps: Some(current.relearning_steps.len()),
            ..ComputeParametersInput::default()
        })
        .map_err(|e| Error::InvalidArgument(format!("training failed: {e}")))?;
        let after = rmse(&new_w, &train_set).unwrap_or(f32::MAX);
        let applied = new_w.len() == 21 && after < before;
        let next = Preset {
            w: if applied { new_w } else { current.w.clone() },
            trained_at: now_ms,
            trained_at_reviews: reviews,
            error_before: before.is_finite().then_some(before),
            error_after: (if applied { after } else { before })
                .is_finite()
                .then_some(if applied { after } else { before }),
            ..current
        };
        doc.set_preset(self.log(), preset, &next)?;
        super::history::write_presets_file(self.root(), &doc.presets());
        forget_states(self.id());
        self.notify_study();
        Ok(TrainReport {
            preset: preset.to_owned(),
            reviews,
            error_before: before,
            error_after: after,
            applied,
        })
    }

    /// Puts a preset's parameters back to the defaults.
    pub fn study_reset_parameters(&self, preset: &str) -> Result<()> {
        let presets = self.study_presets()?;
        let Some(current) = presets.get(preset).cloned() else {
            return Err(Error::NotFound(format!("preset {preset}")));
        };
        self.set_study_preset(
            preset,
            &Preset {
                w: Vec::new(),
                error_before: None,
                error_after: None,
                ..current
            },
        )
    }
}
