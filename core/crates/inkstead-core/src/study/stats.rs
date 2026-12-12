// SPDX-License-Identifier: GPL-3.0-or-later

//! Study statistics (LRN-05 step 9), all worked out from the review
//! history: study days, reviews per day, retention per month, a 30-day
//! forecast, stability and difficulty, and time per card.

use std::collections::{BTreeMap, HashMap, HashSet};

use super::history::EventKind;
use super::schedule::{DAY, Phase};
use super::session::{in_deck, preset_for, streaks};
use crate::error::Result;
use crate::library::Library;

/// Upper edges of the stability buckets, in days (the last is open).
pub const STABILITY_EDGES: [f32; 8] = [1.0, 3.0, 7.0, 14.0, 30.0, 90.0, 180.0, 365.0];

#[derive(Clone, Debug, PartialEq)]
pub struct StudyStats {
    /// Ratings per day for the last 365 days, the last entry today.
    pub heatmap: Vec<u32>,
    /// The calendar date of the first heatmap entry (`YYYY-MM-DD`).
    pub heatmap_start: String,
    /// For the last `days` days, the last entry today: ratings other than
    /// Again, and Again.
    pub right_per_day: Vec<u32>,
    pub again_per_day: Vec<u32>,
    /// Months (`YYYY-MM`, oldest first, up to 12) with the share of
    /// reviews not rated Again, in percent (`None` without reviews).
    pub months: Vec<String>,
    pub retention: Vec<Option<f32>>,
    /// Retention over the last `days` days and the target.
    pub retention_period: Option<f32>,
    /// Number of review ratings behind retention_period, excluding learning steps.
    pub reviews_period: u32,
    pub target_retention: f32,
    /// Cards due on each of the next 30 days (today first, overdue
    /// included).
    pub forecast: Vec<u32>,
    /// Cards in review per stability bucket ([`STABILITY_EDGES`]).
    pub stability: Vec<u32>,
    /// Cards in review per difficulty, 1 to 10.
    pub difficulty: Vec<u32>,
    pub ratings_period: u32,
    /// Average ratings per day over the period.
    pub ratings_per_day: f32,
    pub ms_per_card: u32,
    /// Average minutes a day over the period (days without study count).
    pub minutes_per_day: f32,
    pub streak: u32,
    pub best_streak: u32,
    pub total_cards: u32,
    pub new_cards: u32,
    pub learning_cards: u32,
    /// In review with an interval under 21 days, and from 21 days.
    pub young_cards: u32,
    pub mature_cards: u32,
    pub suspended_cards: u32,
}

impl Library {
    /// Statistics for `deck` (empty for all) over the last `days` days.
    pub fn study_stats(&self, deck: &str, days: u32, now_ms: i64) -> Result<StudyStats> {
        let st = self.study_states(now_ms)?;
        let deck = (!deck.trim().is_empty()).then_some(deck.trim());
        let d = self.study_days();
        let today = d.day(now_ms);
        let period = i64::from(days.clamp(1, 3650));
        let events: Vec<_> = st
            .events
            .iter()
            .filter(|e| e.kind.is_rating() && in_deck(&e.deck, deck))
            .collect();

        let mut heatmap = vec![0u32; 365];
        let mut right = vec![0u32; period as usize];
        let mut again = vec![0u32; period as usize];
        let mut months: BTreeMap<String, (u32, u32)> = BTreeMap::new();
        let mut ms_total = 0u64;
        let mut n_period = 0u32;
        let (mut r_ok, mut r_all) = (0u32, 0u32);
        let mut study_days: HashSet<i64> = HashSet::new();
        for e in &events {
            let day = d.day(e.t);
            study_days.insert(day);
            let back = today - day;
            if (0..365).contains(&back) {
                heatmap[(364 - back) as usize] += 1;
            }
            if (0..period).contains(&back) {
                let i = (period - 1 - back) as usize;
                if e.rating == 1 {
                    again[i] += 1;
                } else {
                    right[i] += 1;
                }
                ms_total += u64::from(e.ms);
                n_period += 1;
                if e.kind == EventKind::Review {
                    r_all += 1;
                    if e.rating > 1 {
                        r_ok += 1;
                    }
                }
            }
            if e.kind == EventKind::Review {
                let m = d.date(day).format("%Y-%m").to_string();
                let entry = months.entry(m).or_default();
                entry.1 += 1;
                if e.rating > 1 {
                    entry.0 += 1;
                }
            }
        }
        // The last 12 months, with gaps for months without reviews.
        let this_month = d.date(today);
        let mut month_keys = Vec::new();
        let mut y = chrono::Datelike::year(&this_month);
        let mut m = chrono::Datelike::month(&this_month) as i32;
        for _ in 0..12 {
            month_keys.push(format!("{y:04}-{m:02}"));
            m -= 1;
            if m == 0 {
                m = 12;
                y -= 1;
            }
        }
        month_keys.reverse();
        let first_used = month_keys
            .iter()
            .position(|k| months.contains_key(k))
            .unwrap_or(month_keys.len());
        let month_keys: Vec<String> = month_keys[first_used..].to_vec();
        let retention: Vec<Option<f32>> = month_keys
            .iter()
            .map(|k| {
                months
                    .get(k)
                    .filter(|(_, all)| *all > 0)
                    .map(|(ok, all)| *ok as f32 * 100.0 / *all as f32)
            })
            .collect();

        let mut forecast = vec![0u32; 30];
        let mut stability = vec![0u32; STABILITY_EDGES.len() + 1];
        let mut difficulty = vec![0u32; 10];
        let (mut total, mut new, mut lrn, mut young, mut mature, mut suspended) =
            (0, 0, 0, 0, 0, 0);
        let mut by_preset: HashMap<&str, f32> = HashMap::new();
        let names = super::session::DeckPresets::new(&st);
        for c in st.cards.iter().filter(|c| in_deck(&c.card.deck, deck)) {
            total += 1;
            let name = names.name(&c.card.deck);
            by_preset.insert(name, st.presets.get(name).map_or(0.9, |p| p.retention));
            let Some(s) = st.states.get(&c.card.id) else {
                continue;
            };
            if s.suspended {
                suspended += 1;
                continue;
            }
            match s.phase {
                Phase::New => new += 1,
                Phase::Learning | Phase::Relearning => {
                    lrn += 1;
                    let ahead = (d.day(s.due) - today).max(0);
                    if ahead < 30 {
                        forecast[ahead as usize] += 1;
                    }
                }
                Phase::Review => {
                    let ahead = (d.day(s.due) - today).max(0);
                    if ahead < 30 {
                        forecast[ahead as usize] += 1;
                    }
                    let interval = s.last.map_or(0, |l| (s.due - l) / DAY);
                    if interval >= 21 {
                        mature += 1;
                    } else {
                        young += 1;
                    }
                    if let Some(mem) = s.memory {
                        let b = STABILITY_EDGES
                            .iter()
                            .position(|e| mem.stability < *e)
                            .unwrap_or(STABILITY_EDGES.len());
                        stability[b] += 1;
                        let di = (mem.difficulty.round() as i64).clamp(1, 10) as usize - 1;
                        difficulty[di] += 1;
                    }
                }
            }
        }
        let target = match deck {
            Some(dk) => preset_for(&st.presets, dk).1.retention,
            None => by_preset
                .values()
                .copied()
                .fold(None, |acc: Option<f32>, r| {
                    Some(acc.map_or(r, |a| a.max(r)))
                })
                .unwrap_or(0.9),
        };
        let (streak, best) = streaks(&study_days, today);
        Ok(StudyStats {
            heatmap,
            heatmap_start: d.date(today - 364).format("%Y-%m-%d").to_string(),
            right_per_day: right,
            again_per_day: again,
            months: month_keys,
            retention,
            retention_period: (r_all > 0).then(|| r_ok as f32 * 100.0 / r_all as f32),
            target_retention: target * 100.0,
            forecast,
            stability,
            difficulty,
            reviews_period: r_all,
            ratings_period: n_period,
            ratings_per_day: n_period as f32 / period as f32,
            ms_per_card: if n_period == 0 {
                0
            } else {
                (ms_total / u64::from(n_period)) as u32
            },
            minutes_per_day: ms_total as f32 / 60_000.0 / period as f32,
            streak,
            best_streak: best,
            total_cards: total,
            new_cards: new,
            learning_cards: lrn,
            young_cards: young,
            mature_cards: mature,
            suspended_cards: suspended,
        })
    }
}
