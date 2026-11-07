// SPDX-License-Identifier: GPL-3.0-or-later

//! Study sessions (LRN-05): the deck overview with its counts, the queue of
//! cards to review now, ratings with undo, suspending and burying, and the
//! summary after a session.

use std::collections::{BTreeMap, HashMap, HashSet};
use std::sync::{Arc, Mutex, OnceLock};

use super::history::{DEFAULT_PRESET, EventKind, MAX_MS, Preset, ReviewEvent};
use super::schedule::{CardState, DAY, Phase, Scheduler};
use super::{CardEntry, StudyCard, block_of, keys};
use crate::error::{Error, Result};
use crate::library::Library;
use crate::templates::setting_json;

/// A deck in the overview, with the counts of its subdecks included.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct DeckCount {
    /// `biology/cell`.
    pub deck: String,
    /// The last part: `cell`.
    pub name: String,
    /// Nesting level (0 for top decks).
    pub depth: u32,
    /// New cards left for today (after the daily limit).
    pub new: u32,
    /// Cards in learning steps due today.
    pub learning: u32,
    /// Reviews due today (after the daily limit).
    pub due: u32,
    /// All cards.
    pub total: u32,
    /// The preset that schedules the deck.
    pub preset: String,
}

/// The study screen's top (LRN-05 step 1).
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct StudyOverview {
    pub decks: Vec<DeckCount>,
    /// Consecutive study days up to today (or yesterday, before studying
    /// today).
    pub streak: u32,
    pub best_streak: u32,
    /// Ratings given today.
    pub studied_today: u32,
    /// Cards a day, 0 for no goal.
    pub daily_goal: u32,
    /// When the next card becomes due, when none is due now (Unix ms).
    pub next_due: Option<i64>,
}

/// The cards to review now, in order.
#[derive(Clone, Debug, PartialEq)]
pub struct StudyQueue {
    pub cards: Vec<StudyCard>,
    pub new: u32,
    pub learning: u32,
    pub due: u32,
    /// When the next learning card comes back, when nothing is left now.
    pub next_due: Option<i64>,
}

/// The next due time of a card for one rating.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct RatingPreview {
    pub rating: u8,
    /// Unix ms.
    pub due: i64,
    /// From now, in ms.
    pub interval: i64,
}

/// A session's result (LRN-05 step 6).
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct StudySummary {
    pub cards: u32,
    pub ratings: u32,
    pub ms: u64,
    /// Ratings other than Again, in percent.
    pub right_percent: u32,
    /// Again, Hard, Good, Easy.
    pub by_rating: [u32; 4],
}

/// Card states of a library, kept while its history and cards stay.
pub(crate) struct States {
    pub version: u64,
    pub signature: u64,
    pub cards: Vec<CardEntry>,
    pub states: HashMap<String, CardState>,
    pub presets: BTreeMap<String, Preset>,
    pub events: Vec<ReviewEvent>,
}

fn cache() -> &'static Mutex<HashMap<String, Arc<States>>> {
    static CACHE: OnceLock<Mutex<HashMap<String, Arc<States>>>> = OnceLock::new();
    CACHE.get_or_init(Mutex::default)
}

fn versions() -> &'static Mutex<HashMap<String, u64>> {
    static V: OnceLock<Mutex<HashMap<String, u64>>> = OnceLock::new();
    V.get_or_init(Mutex::default)
}

fn version(lib: &str) -> u64 {
    *versions()
        .lock()
        .unwrap_or_else(|e| e.into_inner())
        .get(lib)
        .unwrap_or(&0)
}

/// The history changed: states are worked out again on the next call.
pub(crate) fn forget_states(lib: &str) {
    *versions()
        .lock()
        .unwrap_or_else(|e| e.into_inner())
        .entry(lib.to_owned())
        .or_default() += 1;
}

fn signature(cards: &[CardEntry]) -> u64 {
    let mut h = blake3::Hasher::new();
    for c in cards {
        h.update(c.card.id.as_bytes());
        h.update(c.card.deck.as_bytes());
        if let Some(s) = &c.sm2 {
            h.update(s.due.as_bytes());
            h.update(&s.interval.to_le_bytes());
            h.update(&s.ease.to_le_bytes());
        }
        for a in &c.aliases {
            h.update(a.as_bytes());
        }
        h.update(b"\0");
    }
    u64::from_le_bytes(h.finalize().as_bytes()[..8].try_into().unwrap_or([0; 8]))
}

/// The preset of a deck: the one listing the deck or its nearest parent.
pub(crate) fn preset_for<'a>(
    presets: &'a BTreeMap<String, Preset>,
    deck: &str,
) -> (&'a str, Preset) {
    let lower = deck.to_lowercase();
    let mut best: Option<(&str, usize)> = None;
    for (name, p) in presets {
        for d in &p.decks {
            let d = d.trim_matches('/').to_lowercase();
            if (lower == d || lower.starts_with(&format!("{d}/")))
                && best.is_none_or(|(_, len)| d.len() > len)
            {
                best = Some((name.as_str(), d.len()));
            }
        }
    }
    match best {
        Some((name, _)) => (name, presets[name].clone()),
        None => match presets.get_key_value(DEFAULT_PRESET) {
            Some((k, p)) => (k.as_str(), p.clone()),
            None => (DEFAULT_PRESET, Preset::default()),
        },
    }
}

pub(crate) fn in_deck(card_deck: &str, deck: Option<&str>) -> bool {
    match deck {
        None | Some("") => true,
        Some(d) => {
            let d = d.trim_matches('/').to_lowercase();
            let c = card_deck.to_lowercase();
            c == d || c.starts_with(&format!("{d}/"))
        }
    }
}

impl Library {
    /// The state of every card, worked out again when the history or the
    /// cards changed.
    pub(crate) fn study_states(&self, now: i64) -> Result<Arc<States>> {
        let cards = self.all_cards()?;
        let sig = signature(&cards);
        let ver = version(self.id());
        if let Some(s) = cache()
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .get(self.id())
            && s.version == ver
            && s.signature == sig
        {
            return Ok(Arc::clone(s));
        }
        let doc = self.study_doc()?;
        let events = doc.events();
        let presets = doc.presets();
        let states = replay_all(&cards, &events, &presets, self.study_days(), now);
        let s = Arc::new(States {
            version: ver,
            signature: sig,
            cards,
            states,
            presets,
            events,
        });
        cache()
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .insert(self.id().to_owned(), Arc::clone(&s));
        Ok(s)
    }

    pub(crate) fn scheduler_for(
        &self,
        presets: &BTreeMap<String, Preset>,
        deck: &str,
    ) -> Scheduler {
        Scheduler::new(&preset_for(presets, deck).1, self.study_days())
    }

    /// The decks with their counts, the streak and today's progress.
    pub fn study_overview(&self, now_ms: i64) -> Result<StudyOverview> {
        let st = self.study_states(now_ms)?;
        let days = self.study_days();
        let today = days.day(now_ms);
        // Every deck and its parents.
        let mut decks: BTreeMap<String, ()> = BTreeMap::new();
        for c in &st.cards {
            let parts: Vec<&str> = c.card.deck.split('/').filter(|p| !p.is_empty()).collect();
            for i in 1..=parts.len() {
                decks.insert(parts[..i].join("/"), ());
            }
        }
        let presets = DeckPresets::new(&st);
        let done = done_today(&st, &presets, now_ms, self);
        let mut by_deck: BTreeMap<&str, Vec<&CardEntry>> = BTreeMap::new();
        for c in &st.cards {
            by_deck.entry(c.card.deck.as_str()).or_default().push(c);
        }
        let mut rows = Vec::new();
        for deck in decks.keys() {
            let cards: Vec<&CardEntry> = by_deck
                .iter()
                .filter(|(d, _)| in_deck(d, Some(deck)))
                .flat_map(|(_, cs)| cs.iter().copied())
                .collect();
            let q = queue_of(&st, &cards, Some(deck), 0, now_ms, self, &presets, &done);
            rows.push(DeckCount {
                deck: deck.clone(),
                name: deck.rsplit('/').next().unwrap_or(deck).to_owned(),
                depth: deck.matches('/').count() as u32,
                new: q.new,
                learning: q.learning,
                due: q.due,
                total: cards.len() as u32,
                preset: presets.name(deck).to_owned(),
            });
        }
        rows.sort_by(|a, b| {
            let ka: Vec<String> = a.deck.split('/').map(crate::text::fold).collect();
            let kb: Vec<String> = b.deck.split('/').map(crate::text::fold).collect();
            ka.cmp(&kb)
        });
        let study_days: HashSet<i64> = st
            .events
            .iter()
            .filter(|e| e.kind.is_rating())
            .map(|e| days.day(e.t))
            .collect();
        let (streak, best) = streaks(&study_days, today);
        let studied_today = st
            .events
            .iter()
            .filter(|e| e.kind.is_rating() && days.day(e.t) == today)
            .count() as u32;
        let goal = setting_json(self, keys::DAILY_GOAL)
            .and_then(|v| v.as_u64())
            .unwrap_or(0) as u32;
        let next_due = st
            .cards
            .iter()
            .filter_map(|c| st.states.get(&c.card.id))
            .filter(|s| !s.suspended && s.phase != Phase::New && s.due > now_ms)
            .map(|s| s.due)
            .min();
        Ok(StudyOverview {
            decks: rows,
            streak,
            best_streak: best,
            studied_today,
            daily_goal: goal,
            next_due,
        })
    }

    /// The cards to review now in `deck` (and its subdecks; empty for all),
    /// with `extra_new` new cards on top of today's limit ("10 more new").
    pub fn study_queue(&self, deck: &str, extra_new: u32, now_ms: i64) -> Result<StudyQueue> {
        let st = self.study_states(now_ms)?;
        let deck = (!deck.trim().is_empty()).then_some(deck.trim());
        Ok(build_queue(&st, deck, extra_new, now_ms, self))
    }

    /// Cards for "Practice more" when nothing is due: the ones most at risk
    /// of being forgotten first. Ratings of these are not recorded.
    pub fn study_practice(&self, deck: &str, count: u32, now_ms: i64) -> Result<Vec<StudyCard>> {
        let st = self.study_states(now_ms)?;
        let deck = (!deck.trim().is_empty()).then_some(deck.trim());
        let mut cards: Vec<(f32, &CardEntry)> = st
            .cards
            .iter()
            .filter(|c| in_deck(&c.card.deck, deck))
            .filter_map(|c| {
                let s = st.states.get(&c.card.id)?;
                (!s.suspended && s.phase != Phase::New).then(|| {
                    let sched = self.scheduler_for(&st.presets, &c.card.deck);
                    (sched.retrievability(s, now_ms), c)
                })
            })
            .collect();
        cards.sort_by(|a, b| a.0.partial_cmp(&b.0).unwrap_or(std::cmp::Ordering::Equal));
        Ok(cards
            .into_iter()
            .take(count as usize)
            .map(|(_, c)| c.card.clone())
            .collect())
    }

    /// The next due time for each rating of a card, for the buttons.
    pub fn study_preview(&self, card: &str, now_ms: i64) -> Result<Vec<RatingPreview>> {
        let st = self.study_states(now_ms)?;
        let entry = find(&st, card)?;
        let state = st.states.get(&entry.card.id).cloned().unwrap_or_default();
        let sched = self.scheduler_for(&st.presets, &entry.card.deck);
        let due = sched.preview(&entry.card.id, &state, now_ms);
        let ratings: &[u8] = if sched.preset.buttons == 2 {
            &[1, 3]
        } else {
            &[1, 2, 3, 4]
        };
        Ok(ratings
            .iter()
            .map(|&r| RatingPreview {
                rating: r,
                due: due[r as usize - 1],
                interval: due[r as usize - 1] - now_ms,
            })
            .collect())
    }

    /// The current state of a card.
    pub fn study_card_state(&self, card: &str, now_ms: i64) -> Result<CardState> {
        let st = self.study_states(now_ms)?;
        let entry = find(&st, card)?;
        Ok(st.states.get(&entry.card.id).cloned().unwrap_or_default())
    }

    /// Records a rating (1 Again to 4 Easy) given after `ms` on the card.
    pub fn study_rate(&self, card: &str, rating: u8, ms: u32, now_ms: i64) -> Result<CardState> {
        if !(1..=4).contains(&rating) {
            return Err(Error::InvalidArgument(format!("rating {rating}")));
        }
        let st = self.study_states(now_ms)?;
        let entry = find(&st, card)?.clone();
        let state = st.states.get(&entry.card.id).cloned().unwrap_or_default();
        let sched = self.scheduler_for(&st.presets, &entry.card.deck);
        let days = self.study_days();
        let mut load: HashMap<i64, u32> = HashMap::new();
        for s in st.states.values() {
            if s.phase == Phase::Review && !s.suspended {
                *load.entry(days.day(s.due)).or_default() += 1;
            }
        }
        let next = sched.rate(&entry.card.id, &state, rating, now_ms, &|d| {
            load.get(&d).copied().unwrap_or(0)
        });
        let kind = match state.phase {
            Phase::New | Phase::Learning => EventKind::Learn,
            Phase::Review => EventKind::Review,
            Phase::Relearning => EventKind::Relearn,
        };
        let event = ReviewEvent {
            card: entry.card.id.clone(),
            deck: entry.card.deck.clone(),
            t: now_ms,
            rating,
            kind,
            elapsed: state
                .last
                .map_or(0.0, |l| (now_ms - l).max(0) as f64 / DAY as f64),
            ms: ms.min(MAX_MS),
            dev: self.device_id().as_str().to_owned(),
            due: Some(next.due),
            n: Some(state.ratings),
            until: None,
        };
        self.add_events(
            &st,
            std::slice::from_ref(&event),
            Some((&entry.card.id, next.clone())),
        )?;
        self.write_sr_for(&entry.card.path, block_of(&entry.card.id), now_ms);
        Ok(next)
    }

    /// Takes back this device's last rating, suspension or burial. Returns
    /// the card, to show it again.
    pub fn study_undo(&self, now_ms: i64) -> Result<Option<String>> {
        let me = self.device_id().as_str().to_owned();
        let doc = self.study_doc()?;
        let removed = doc.remove_last(self.log(), |e| {
            e.dev == me
                && (e.kind.is_rating() || matches!(e.kind, EventKind::Suspend | EventKind::Bury))
        })?;
        let Some(event) = removed else {
            return Ok(None);
        };
        forget_states(self.id());
        super::history::write_files(self.root(), &doc.events());
        if let Ok(st) = self.study_states(now_ms)
            && let Some(entry) = st.cards.iter().find(|c| c.card.id == event.card)
        {
            self.write_sr_for(&entry.card.path.clone(), block_of(&event.card), now_ms);
        }
        self.notify_study();
        Ok(Some(event.card))
    }

    /// Stops scheduling a card (or starts again).
    pub fn study_suspend(&self, card: &str, suspend: bool, now_ms: i64) -> Result<()> {
        let kind = if suspend {
            EventKind::Suspend
        } else {
            EventKind::Unsuspend
        };
        self.card_event(card, kind, None, now_ms)
    }

    /// Marks a card with the star (or takes it off). The schedule is not
    /// touched; it syncs with the review history.
    pub fn study_star(&self, card: &str, starred: bool, now_ms: i64) -> Result<()> {
        let kind = if starred {
            EventKind::Star
        } else {
            EventKind::Unstar
        };
        self.card_event(card, kind, None, now_ms)
    }

    /// Hides a card until the next study day.
    pub fn study_bury(&self, card: &str, now_ms: i64) -> Result<()> {
        let days = self.study_days();
        let until = days.start(days.day(now_ms) + 1);
        self.card_event(card, EventKind::Bury, Some(until), now_ms)
    }

    /// Makes a card new again.
    pub fn study_reset(&self, card: &str, now_ms: i64) -> Result<()> {
        self.card_event(card, EventKind::Reset, None, now_ms)?;
        let st = self.study_states(now_ms)?;
        if let Ok(entry) = find(&st, card) {
            self.write_sr_for(&entry.card.path.clone(), block_of(card), now_ms);
        }
        Ok(())
    }

    /// Spreads the reviews due now over `days` days (a backlog after a
    /// break): the cards most at risk stay today, the rest move along.
    pub fn study_spread_backlog(&self, deck: &str, days: u32, now_ms: i64) -> Result<u32> {
        let st = self.study_states(now_ms)?;
        let deck = (!deck.trim().is_empty()).then_some(deck.trim());
        let d = self.study_days();
        let today = d.day(now_ms);
        let mut due: Vec<(f32, &CardEntry)> = st
            .cards
            .iter()
            .filter(|c| in_deck(&c.card.deck, deck))
            .filter_map(|c| {
                let s = st.states.get(&c.card.id)?;
                (s.phase == Phase::Review && !s.suspended && d.day(s.due) <= today).then(|| {
                    let sched = self.scheduler_for(&st.presets, &c.card.deck);
                    (sched.retrievability(s, now_ms), c)
                })
            })
            .collect();
        due.sort_by(|a, b| a.0.partial_cmp(&b.0).unwrap_or(std::cmp::Ordering::Equal));
        let days = i64::from(days.max(1));
        let per_day = (due.len() as i64 + days - 1) / days.max(1);
        let me = self.device_id().as_str().to_owned();
        let mut events = Vec::new();
        for (i, (_, c)) in due.iter().enumerate() {
            let day = i as i64 / per_day.max(1);
            if day == 0 {
                continue;
            }
            events.push(ReviewEvent {
                card: c.card.id.clone(),
                deck: c.card.deck.clone(),
                t: now_ms,
                rating: 0,
                kind: EventKind::Manual,
                elapsed: 0.0,
                ms: 0,
                dev: me.clone(),
                due: Some(d.start(today + day)),
                n: None,
                until: None,
            });
        }
        let moved = events.len() as u32;
        self.add_events(&st, &events, None)?;
        Ok(moved)
    }

    /// The result of the ratings this device gave since `since_ms`.
    pub fn study_summary(&self, deck: &str, since_ms: i64) -> Result<StudySummary> {
        let doc = self.study_doc()?;
        let me = self.device_id().as_str().to_owned();
        let deck = (!deck.trim().is_empty()).then_some(deck.trim());
        let events: Vec<ReviewEvent> = doc
            .events()
            .into_iter()
            .filter(|e| {
                e.kind.is_rating() && e.t >= since_ms && e.dev == me && in_deck(&e.deck, deck)
            })
            .collect();
        let mut by = [0u32; 4];
        for e in &events {
            by[(e.rating.clamp(1, 4) - 1) as usize] += 1;
        }
        let cards: HashSet<&str> = events.iter().map(|e| e.card.as_str()).collect();
        let n = events.len() as u32;
        Ok(StudySummary {
            cards: cards.len() as u32,
            ratings: n,
            ms: events.iter().map(|e| u64::from(e.ms)).sum(),
            right_percent: ((n - by[0]) * 100 + n / 2).checked_div(n).unwrap_or(0),
            by_rating: by,
        })
    }

    /// The presets (`Default` always among them).
    pub fn study_presets(&self) -> Result<BTreeMap<String, Preset>> {
        Ok(self.study_doc()?.presets())
    }

    /// Saves a preset (it syncs).
    pub fn set_study_preset(&self, name: &str, preset: &Preset) -> Result<()> {
        let name = name.trim();
        if name.is_empty() || name.len() > 64 {
            return Err(Error::InvalidArgument(format!(
                "{name:?} is not a preset name"
            )));
        }
        let doc = self.study_doc()?;
        doc.set_preset(self.log(), name, &preset.clone().clamped())?;
        super::history::write_presets_file(self.root(), &doc.presets());
        forget_states(self.id());
        self.notify_study();
        Ok(())
    }

    /// Removes a preset; its decks go back to `Default`.
    pub fn remove_study_preset(&self, name: &str) -> Result<()> {
        if name == DEFAULT_PRESET {
            return Err(Error::InvalidArgument("the default preset stays".into()));
        }
        let doc = self.study_doc()?;
        doc.remove_preset(self.log(), name)?;
        super::history::write_presets_file(self.root(), &doc.presets());
        forget_states(self.id());
        self.notify_study();
        Ok(())
    }

    fn card_event(
        &self,
        card: &str,
        kind: EventKind,
        until: Option<i64>,
        now_ms: i64,
    ) -> Result<()> {
        let st = self.study_states(now_ms)?;
        let entry = find(&st, card)?;
        let event = ReviewEvent {
            card: entry.card.id.clone(),
            deck: entry.card.deck.clone(),
            t: now_ms,
            rating: 0,
            kind,
            elapsed: 0.0,
            ms: 0,
            dev: self.device_id().as_str().to_owned(),
            due: None,
            n: None,
            until,
        };
        self.add_events(&st, &[event], None)
    }

    /// Adds events to the history and its files. With `updated`, the
    /// cached states take the card's new state instead of being worked out
    /// again.
    fn add_events(
        &self,
        st: &Arc<States>,
        events: &[ReviewEvent],
        updated: Option<(&String, CardState)>,
    ) -> Result<()> {
        if events.is_empty() {
            return Ok(());
        }
        let doc = self.study_doc()?;
        doc.push(self.log(), events)?;
        super::history::append_files(self.root(), events);
        forget_states(self.id());
        if let Some((card, state)) = updated {
            let mut states = st.states.clone();
            states.insert(card.clone(), state);
            let mut all = st.events.clone();
            all.extend(events.iter().cloned());
            all.sort_by(|a, b| a.sort_key().cmp(&b.sort_key()));
            let s = Arc::new(States {
                version: version(self.id()),
                signature: st.signature,
                cards: st.cards.clone(),
                states,
                presets: st.presets.clone(),
                events: all,
            });
            cache()
                .lock()
                .unwrap_or_else(|e| e.into_inner())
                .insert(self.id().to_owned(), s);
        }
        self.notify_study();
        Ok(())
    }

    /// Writes the `<!--SR:…-->` comment of a block, in vaults with the
    /// Obsidian plugin. Sides are written in order up to the first one
    /// still new.
    fn write_sr_for(&self, path: &str, block: &str, now_ms: i64) {
        if !self.writes_sr_comments() {
            return;
        }
        let Ok(cards) = self.file_cards(path) else {
            return;
        };
        let Some((b, a)) = cards
            .parsed
            .blocks
            .iter()
            .zip(&cards.ids)
            .find(|(_, a)| a.id == block)
        else {
            return;
        };
        let Ok(st) = self.study_states(now_ms) else {
            return;
        };
        let sched = self.scheduler_for(&st.presets, &b.deck);
        let mut blocks = Vec::new();
        for side in 0..b.sides() {
            let id = super::side_id(b, &a.id, side);
            let Some(s) = st.states.get(&id).and_then(|s| sched.sm2_block(s)) else {
                break;
            };
            blocks.push(s);
        }
        let comment = super::sr::format_comment(&blocks);
        let range = b.range.clone();
        let existing = b.schedule_range.clone();
        let inline = b.schedule_inline;
        let _ = self.edit_text(path, |text| {
            if blocks.is_empty() {
                // Back to new: the comment goes.
                let r = existing.clone()?;
                let start = if text[..r.start].ends_with('\n') && !inline {
                    r.start - 1
                } else {
                    r.start
                };
                let mut t = text.to_owned();
                t.replace_range(start..r.end, "");
                return Some(t);
            }
            text.get(range.clone())?;
            let (r, new) = super::sr::comment_edit(range.end, existing.as_ref(), &comment);
            let mut t = text.to_owned();
            t.replace_range(r, &new);
            Some(t)
        });
    }
}

fn find<'a>(st: &'a States, card: &str) -> Result<&'a CardEntry> {
    st.cards
        .iter()
        .find(|c| c.card.id == card || c.aliases.iter().any(|a| a == card))
        .ok_or_else(|| Error::NotFound(format!("card {card}")))
}

/// Replays the history of every card.
pub(crate) fn replay_all(
    cards: &[CardEntry],
    events: &[ReviewEvent],
    presets: &BTreeMap<String, Preset>,
    days: super::schedule::Days,
    now: i64,
) -> HashMap<String, CardState> {
    let mut by_card: HashMap<&str, Vec<&ReviewEvent>> = HashMap::new();
    for e in events {
        by_card.entry(e.card.as_str()).or_default().push(e);
    }
    // One scheduler per deck (decks of one preset share its settings).
    let mut schedulers: HashMap<&str, Scheduler> = HashMap::new();
    let mut out = HashMap::with_capacity(cards.len());
    for c in cards {
        let sched = schedulers
            .entry(c.card.deck.as_str())
            .or_insert_with(|| Scheduler::new(&preset_for(presets, &c.card.deck).1, days));
        let mut evs: Vec<&ReviewEvent> =
            by_card.get(c.card.id.as_str()).cloned().unwrap_or_default();
        for a in &c.aliases {
            if let Some(more) = by_card.get(a.as_str()) {
                evs.extend(more.iter().copied());
            }
        }
        if !c.aliases.is_empty() {
            evs.sort_by(|a, b| a.sort_key().cmp(&b.sort_key()));
        }
        let state = sched.replay(&c.card.id, &evs, c.sm2.as_ref(), now);
        out.insert(c.card.id.clone(), state);
    }
    out
}

/// What each preset already did today, worked out once per call.
pub(crate) struct Today<'a> {
    pub new: HashMap<&'a str, u32>,
    pub reviews: HashMap<&'a str, u32>,
    /// Blocks with a side introduced today: their other new sides wait.
    pub blocks: HashSet<&'a str>,
}

/// The preset name of each deck, looked up once per call.
pub(crate) struct DeckPresets<'a> {
    st: &'a States,
    names: std::cell::RefCell<HashMap<String, &'a str>>,
}

impl<'a> DeckPresets<'a> {
    pub fn new(st: &'a States) -> Self {
        DeckPresets {
            st,
            names: Default::default(),
        }
    }

    pub fn name(&self, deck: &str) -> &'a str {
        if let Some(n) = self.names.borrow().get(deck) {
            return n;
        }
        let n = preset_for(&self.st.presets, deck).0;
        self.names.borrow_mut().insert(deck.to_owned(), n);
        n
    }
}

pub(crate) fn done_today<'a>(
    st: &'a States,
    presets: &DeckPresets<'a>,
    now: i64,
    lib: &Library,
) -> Today<'a> {
    let days = lib.study_days();
    let today = days.day(now);
    let mut out = Today {
        new: HashMap::new(),
        reviews: HashMap::new(),
        blocks: HashSet::new(),
    };
    for c in &st.cards {
        let Some(s) = st.states.get(&c.card.id) else {
            continue;
        };
        if s.first.is_some_and(|f| days.day(f) == today) {
            *out.new.entry(presets.name(&c.card.deck)).or_default() += 1;
            out.blocks.insert(c.card.block.as_str());
        }
    }
    for e in &st.events {
        if e.kind == EventKind::Review && days.day(e.t) == today {
            *out.reviews.entry(presets.name(&e.deck)).or_default() += 1;
        }
    }
    out
}

fn build_queue(
    st: &States,
    deck: Option<&str>,
    extra_new: u32,
    now: i64,
    lib: &Library,
) -> StudyQueue {
    let presets = DeckPresets::new(st);
    let done = done_today(st, &presets, now, lib);
    let cards: Vec<&CardEntry> = st
        .cards
        .iter()
        .filter(|c| in_deck(&c.card.deck, deck))
        .collect();
    queue_of(st, &cards, deck, extra_new, now, lib, &presets, &done)
}

#[allow(clippy::too_many_arguments)]
fn queue_of<'a>(
    st: &'a States,
    entries: &[&'a CardEntry],
    deck: Option<&str>,
    extra_new: u32,
    now: i64,
    lib: &Library,
    presets: &DeckPresets<'a>,
    done: &Today<'a>,
) -> StudyQueue {
    let days = lib.study_days();
    let today = days.day(now);
    let end_of_day = days.start(today + 1);
    let mut learning: Vec<(&CardEntry, i64)> = Vec::new();
    let mut later: Vec<i64> = Vec::new();
    let mut reviews: Vec<(&CardEntry, f32)> = Vec::new();
    let mut fresh: Vec<&CardEntry> = Vec::new();
    let mut fresh_blocks: HashSet<&str> = HashSet::new();
    let mut schedulers: HashMap<&str, Scheduler> = HashMap::new();
    for &c in entries {
        let Some(s) = st.states.get(&c.card.id) else {
            continue;
        };
        if s.suspended || s.buried_until.is_some_and(|u| u > now) {
            continue;
        }
        match s.phase {
            Phase::Learning | Phase::Relearning => {
                if s.due <= now {
                    learning.push((c, s.due));
                } else if s.due < end_of_day {
                    later.push(s.due);
                }
            }
            Phase::Review => {
                if days.day(s.due) <= today {
                    let name = presets.name(&c.card.deck);
                    let sched = schedulers
                        .entry(name)
                        .or_insert_with(|| lib.scheduler_for(&st.presets, &c.card.deck));
                    reviews.push((c, sched.retrievability(s, now)));
                }
            }
            Phase::New => {
                // One new side of a block a day; the other comes later.
                if !done.blocks.contains(c.card.block.as_str())
                    && fresh_blocks.insert(c.card.block.as_str())
                {
                    fresh.push(c);
                }
            }
        }
    }
    learning.sort_by_key(|(_, due)| *due);
    reviews.sort_by(|a, b| a.1.partial_cmp(&b.1).unwrap_or(std::cmp::Ordering::Equal));
    // Daily limits per preset.
    let mut left_new: HashMap<&str, u32> = HashMap::new();
    let mut left_rev: HashMap<&str, u32> = HashMap::new();
    for (name, p) in &st.presets {
        let done_new = done.new.get(name.as_str()).copied().unwrap_or(0);
        let done_rev = done.reviews.get(name.as_str()).copied().unwrap_or(0);
        left_new.insert(
            name.as_str(),
            (p.new_per_day + extra_new).saturating_sub(done_new),
        );
        left_rev.insert(name.as_str(), p.reviews_per_day.saturating_sub(done_rev));
    }
    let rev = take_limited(
        presets,
        reviews.into_iter().map(|(c, _)| c).collect(),
        &mut left_rev,
    );
    let new = take_limited(presets, fresh, &mut left_new);
    let lrn: Vec<StudyCard> = learning.iter().map(|(c, _)| c.card.clone()).collect();
    let order = match deck {
        Some(d) => preset_for(&st.presets, d).1.order,
        None => st
            .presets
            .get(DEFAULT_PRESET)
            .map_or_else(|| "reviews-first".to_owned(), |p| p.order.clone()),
    };
    let (n_new, n_lrn, n_rev) = (
        new.len() as u32,
        lrn.len() as u32 + later.len() as u32,
        rev.len() as u32,
    );
    let mut cards = lrn;
    match order.as_str() {
        "new-first" => {
            cards.extend(new);
            cards.extend(rev);
        }
        "mixed" => {
            let (mut a, mut b) = (rev.into_iter(), new.into_iter());
            loop {
                match (a.next(), b.next()) {
                    (None, None) => break,
                    (x, y) => {
                        cards.extend(x);
                        cards.extend(y);
                    }
                }
            }
        }
        _ => {
            cards.extend(rev);
            cards.extend(new);
        }
    }
    let next_due = if cards.is_empty() {
        later.iter().copied().min()
    } else {
        None
    };
    // Nothing else left: a learning card due within 20 minutes comes now.
    if cards.is_empty()
        && let Some(soon) = next_due
        && soon - now <= 20 * super::schedule::MINUTE
        && let Some(c) = entries.iter().find(|c| {
            st.states
                .get(&c.card.id)
                .is_some_and(|s| s.due == soon && !s.suspended)
        })
    {
        cards.push(c.card.clone());
    }
    StudyQueue {
        cards,
        new: n_new,
        learning: n_lrn,
        due: n_rev,
        next_due,
    }
}

/// The cards of `list` while their preset has some of its daily limit
/// left.
fn take_limited<'a>(
    presets: &DeckPresets<'a>,
    list: Vec<&'a CardEntry>,
    left: &mut HashMap<&'a str, u32>,
) -> Vec<StudyCard> {
    let mut out = Vec::new();
    for c in list {
        let name = presets.name(&c.card.deck);
        let n = left.entry(name).or_insert(0);
        if *n > 0 {
            *n -= 1;
            out.push(c.card.clone());
        }
    }
    out
}

/// The current and best streak of study days.
pub(crate) fn streaks(days: &HashSet<i64>, today: i64) -> (u32, u32) {
    let mut sorted: Vec<i64> = days.iter().copied().collect();
    sorted.sort_unstable();
    let mut best = 0u32;
    let mut run = 0u32;
    let mut prev: Option<i64> = None;
    for d in &sorted {
        run = if prev == Some(d - 1) { run + 1 } else { 1 };
        best = best.max(run);
        prev = Some(*d);
    }
    let start = if days.contains(&today) {
        today
    } else if days.contains(&(today - 1)) {
        today - 1
    } else {
        return (0, best);
    };
    let mut current = 0;
    let mut d = start;
    while days.contains(&d) {
        current += 1;
        d -= 1;
    }
    (current, best)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn streak_counts() {
        let days: HashSet<i64> = [1, 2, 3, 7, 8, 9, 10].into_iter().collect();
        assert_eq!(streaks(&days, 10), (4, 4));
        assert_eq!(streaks(&days, 11), (4, 4));
        assert_eq!(streaks(&days, 12), (0, 4));
        assert_eq!(streaks(&HashSet::new(), 5), (0, 0));
    }

    #[test]
    fn deck_presets() {
        let mut presets = BTreeMap::new();
        presets.insert(DEFAULT_PRESET.to_owned(), Preset::default());
        presets.insert(
            "Lang".to_owned(),
            Preset {
                decks: vec!["arabic".into()],
                new_per_day: 50,
                ..Preset::default()
            },
        );
        assert_eq!(preset_for(&presets, "arabic/verbs").0, "Lang");
        assert_eq!(preset_for(&presets, "Arabic").1.new_per_day, 50);
        assert_eq!(preset_for(&presets, "arabicx").0, DEFAULT_PRESET);
        assert!(in_deck("bio/cell", Some("bio")));
        assert!(!in_deck("biology", Some("bio")));
    }
}
