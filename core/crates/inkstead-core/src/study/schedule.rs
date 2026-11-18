// SPDX-License-Identifier: GPL-3.0-or-later

//! Scheduling with FSRS-6 (LRN-04), through the crate `fsrs`.
//!
//! A card's state is worked out from its events in the review history,
//! replayed in time order, so every device with the same history gets the
//! same state. New and forgotten cards go through short learning steps
//! (minutes); cards in review come back after an interval in days, with a
//! small spread ("fuzz", from a seed per card and rating) so cards learned
//! together do not keep coming back together. When a rating is given the
//! core also picks, within the fuzz range, the day with the fewest cards
//! due; that day is stored with the rating, and replay uses it as long as
//! the card's history before the rating is the same.
//!
//! A study day starts at 04:00 local time.

use fsrs::{DEFAULT_PARAMETERS, FSRS, MemoryState};

use super::history::{EventKind, Preset, ReviewEvent};
use super::sr::SrSchedule;

pub const MINUTE: i64 = 60_000;
pub const HOUR: i64 = 60 * MINUTE;
pub const DAY: i64 = 24 * HOUR;

/// Ratings.
pub const AGAIN: u8 = 1;
pub const HARD: u8 = 2;
pub const GOOD: u8 = 3;
pub const EASY: u8 = 4;

/// Where a card is in its life.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum Phase {
    New,
    Learning,
    Review,
    Relearning,
}

impl Phase {
    pub fn as_str(self) -> &'static str {
        match self {
            Phase::New => "new",
            Phase::Learning => "learning",
            Phase::Review => "review",
            Phase::Relearning => "relearning",
        }
    }
}

/// The state of one card after its history.
#[derive(Clone, Debug, PartialEq)]
pub struct CardState {
    pub phase: Phase,
    /// Learning or relearning step (from 0).
    pub step: u32,
    pub memory: Option<MemoryState>,
    /// Last rating (Unix ms).
    pub last: Option<i64>,
    /// First rating (Unix ms): the day the card was introduced.
    pub first: Option<i64>,
    /// Due (Unix ms); 0 for new cards.
    pub due: i64,
    /// Ratings given.
    pub ratings: u32,
    /// Times forgotten after learning.
    pub lapses: u32,
    pub suspended: bool,
    /// Marked with the star in review (kept through a reset).
    pub starred: bool,
    /// Hidden until (Unix ms).
    pub buried_until: Option<i64>,
    /// True when the schedule came from an SM-2 comment, not the history.
    pub imported: bool,
}

impl Default for CardState {
    fn default() -> Self {
        CardState {
            phase: Phase::New,
            step: 0,
            memory: None,
            last: None,
            first: None,
            due: 0,
            ratings: 0,
            lapses: 0,
            suspended: false,
            starred: false,
            buried_until: None,
            imported: false,
        }
    }
}

/// The local time zone and the hour a study day starts.
#[derive(Clone, Copy, Debug)]
pub struct Days {
    /// Offset from UTC in ms for the times scheduled (the device's).
    pub offset_ms: i64,
    /// Hour a study day starts (4).
    pub start_hour: i64,
}

impl Days {
    /// The device's zone now.
    pub fn local(start_hour: u32) -> Days {
        let offset = crate::templates::local_time(0).offset().local_minus_utc() as i64 * 1000;
        Days {
            offset_ms: offset,
            start_hour: i64::from(start_hour.min(23)),
        }
    }

    pub fn utc(start_hour: u32) -> Days {
        Days {
            offset_ms: 0,
            start_hour: i64::from(start_hour.min(23)),
        }
    }

    /// The study day of a time (days since 1970-01-01, local, starting at
    /// the start hour).
    pub fn day(&self, ms: i64) -> i64 {
        (ms + self.offset_ms - self.start_hour * HOUR).div_euclid(DAY)
    }

    /// When study day `day` starts (Unix ms).
    pub fn start(&self, day: i64) -> i64 {
        day * DAY + self.start_hour * HOUR - self.offset_ms
    }

    /// The calendar date of a study day.
    pub fn date(&self, day: i64) -> chrono::NaiveDate {
        chrono::DateTime::from_timestamp_millis(day * DAY)
            .map(|d| d.date_naive())
            .unwrap_or_default()
    }

    /// The study day of a calendar date.
    pub fn of_date(&self, date: chrono::NaiveDate) -> i64 {
        date.and_hms_opt(12, 0, 0)
            .map(|d| d.and_utc().timestamp_millis().div_euclid(DAY))
            .unwrap_or(0)
    }
}

/// The scheduler of one preset.
pub struct Scheduler {
    fsrs: FSRS,
    w: [f32; 21],
    pub preset: Preset,
    pub days: Days,
}

impl Scheduler {
    pub fn new(preset: &Preset, days: Days) -> Scheduler {
        let mut w = DEFAULT_PARAMETERS;
        if preset.w.len() == 21 {
            w.copy_from_slice(&preset.w);
        }
        let fsrs = FSRS::new(&w).unwrap_or_default();
        Scheduler {
            fsrs,
            w,
            preset: preset.clone(),
            days,
        }
    }

    pub fn decay(&self) -> f32 {
        self.w[20]
    }

    /// Chance of recall now, 0 to 1 (1 for cards not yet reviewed).
    pub fn retrievability(&self, s: &CardState, now: i64) -> f32 {
        match (s.memory, s.last) {
            (Some(m), Some(last)) if m.stability > 0.0 => {
                let days = ((now - last).max(0) as f32) / DAY as f32;
                fsrs::current_retrievability(m, days, self.decay())
            }
            _ => 1.0,
        }
    }

    fn step_ms(&self, relearn: bool, step: u32) -> Option<i64> {
        let steps = if relearn {
            &self.preset.relearning_steps
        } else {
            &self.preset.learning_steps
        };
        steps.get(step as usize).map(|m| i64::from(*m) * MINUTE)
    }

    fn steps_len(&self, relearn: bool) -> u32 {
        if relearn {
            self.preset.relearning_steps.len() as u32
        } else {
            self.preset.learning_steps.len() as u32
        }
    }

    /// The memory state after `rating`, `elapsed` whole study days after
    /// the previous rating.
    fn next_memory(&self, prev: Option<MemoryState>, rating: u8, elapsed: u32) -> MemoryState {
        let next = self
            .fsrs
            .next_states(prev, self.preset.retention, elapsed)
            .ok();
        let pick = next.map(|n| match rating {
            AGAIN => n.again.memory,
            HARD => n.hard.memory,
            EASY => n.easy.memory,
            _ => n.good.memory,
        });
        pick.or(prev).unwrap_or(MemoryState {
            stability: 1.0,
            difficulty: 5.0,
        })
    }

    /// Whole-day interval for a memory state, 1 to the maximum.
    fn interval(&self, memory: MemoryState) -> u32 {
        let days = self
            .fsrs
            .next_interval(Some(memory.stability), self.preset.retention, 3);
        (days.round().max(1.0) as u32).min(self.preset.max_interval.max(1))
    }

    /// The new state and whether the due time is a review interval (so it
    /// may be fuzzed), for `rating` at `now`.
    fn rate_raw(&self, s: &CardState, rating: u8, now: i64) -> (CardState, Option<u32>) {
        let rating = rating.clamp(AGAIN, EASY);
        let mut n = s.clone();
        let elapsed = s
            .last
            .map_or(0, |l| (self.days.day(now) - self.days.day(l)).max(0) as u32);
        n.memory = Some(self.next_memory(s.memory, rating, elapsed));
        n.last = Some(now);
        n.first = s.first.or(Some(now));
        n.ratings = s.ratings + 1;
        n.imported = false;
        n.buried_until = None;
        let graduate = |n: &mut CardState, rating: u8| -> Option<u32> {
            n.phase = Phase::Review;
            n.step = 0;
            let memory = n.memory.unwrap_or(MemoryState {
                stability: 1.0,
                difficulty: 5.0,
            });
            let mut days = self.interval(memory);
            if rating == EASY {
                // Easy is always more than Good would have been.
                let good = self.next_memory(s.memory, GOOD, elapsed);
                days = days.max(self.interval(good) + 1);
            }
            Some(days.min(self.preset.max_interval))
        };
        match s.phase {
            Phase::New | Phase::Learning | Phase::Relearning => {
                let relearn = s.phase == Phase::Relearning;
                let len = self.steps_len(relearn);
                let step = if s.phase == Phase::New { 0 } else { s.step };
                if len == 0 || rating == EASY {
                    let days = graduate(&mut n, rating);
                    return (n, days);
                }
                n.phase = if relearn {
                    Phase::Relearning
                } else {
                    Phase::Learning
                };
                match rating {
                    AGAIN => {
                        n.step = 0;
                        n.due = now + self.step_ms(relearn, 0).unwrap_or(MINUTE);
                    }
                    HARD => {
                        n.step = step;
                        let this = self.step_ms(relearn, step).unwrap_or(MINUTE);
                        let delay = if step == 0 {
                            match self.step_ms(relearn, 1) {
                                Some(next) => (this + next) / 2,
                                None => (this * 3 / 2).min(this + DAY),
                            }
                        } else {
                            this
                        };
                        n.due = now + delay;
                    }
                    _ => {
                        if step + 1 < len {
                            n.step = step + 1;
                            n.due = now + self.step_ms(relearn, step + 1).unwrap_or(MINUTE);
                        } else {
                            let days = graduate(&mut n, GOOD);
                            return (n, days);
                        }
                    }
                }
                (n, None)
            }
            Phase::Review => {
                if rating == AGAIN {
                    n.lapses = s.lapses + 1;
                    if self.steps_len(true) > 0 {
                        n.phase = Phase::Relearning;
                        n.step = 0;
                        n.due = now + self.step_ms(true, 0).unwrap_or(10 * MINUTE);
                        return (n, None);
                    }
                    let days = self.interval(n.memory.unwrap_or(MemoryState {
                        stability: 1.0,
                        difficulty: 5.0,
                    }));
                    return (n, Some(days));
                }
                let interval_for = |r: u8| self.interval(self.next_memory(s.memory, r, elapsed));
                let hard = interval_for(HARD);
                let good = interval_for(GOOD).max(hard + 1);
                let days = match rating {
                    HARD => hard.min(good),
                    GOOD => good,
                    _ => interval_for(EASY).max(good + 1),
                };
                (n, Some(days.min(self.preset.max_interval)))
            }
        }
    }

    /// The fuzz range around an interval (days), as Anki does it: none
    /// under 2.5 days, then 15%, 10% and 5% of the parts above 2.5, 7 and
    /// 20 days, plus one.
    pub fn fuzz_range(&self, days: u32) -> (u32, u32) {
        let d = f64::from(days);
        if d < 2.5 {
            return (days, days);
        }
        let mut delta = 1.0;
        for (start, end, factor) in [(2.5, 7.0, 0.15), (7.0, 20.0, 0.1), (20.0, f64::MAX, 0.05)] {
            delta += factor * (d.min(end) - start).max(0.0);
        }
        let max = f64::from(self.preset.max_interval);
        let lo = (d - delta).round().clamp(2.0, max) as u32;
        let hi = (d + delta).round().clamp(f64::from(lo), max) as u32;
        (lo, hi)
    }

    /// The fuzzed interval of a card's `n`-th rating.
    pub fn fuzzed(&self, card: &str, n: u32, days: u32) -> u32 {
        let (lo, hi) = self.fuzz_range(days);
        if lo == hi {
            return lo;
        }
        let mut h = blake3::Hasher::new();
        h.update(card.as_bytes());
        h.update(&n.to_le_bytes());
        let b = h.finalize();
        let x = u64::from_le_bytes(b.as_bytes()[..8].try_into().unwrap_or([0; 8]));
        let span = u64::from(hi - lo + 1);
        lo + (x % span) as u32
    }

    /// The state after a rating given now, with load balancing: `load(day)`
    /// tells how many cards are due on a study day.
    pub fn rate(
        &self,
        card: &str,
        s: &CardState,
        rating: u8,
        now: i64,
        load: &dyn Fn(i64) -> u32,
    ) -> CardState {
        let (mut n, days) = self.rate_raw(s, rating, now);
        if let Some(days) = days {
            let fuzzed = self.fuzzed(card, s.ratings, days);
            let (lo, hi) = self.fuzz_range(days);
            let today = self.days.day(now);
            let best = (lo..=hi)
                .min_by_key(|d| (load(today + i64::from(*d)), d.abs_diff(fuzzed)))
                .unwrap_or(fuzzed);
            n.due = self.days.start(today + i64::from(best));
        }
        n
    }

    /// The next due time for each rating (Again, Hard, Good, Easy) without
    /// load balancing, for the labels on the buttons.
    pub fn preview(&self, card: &str, s: &CardState, now: i64) -> [i64; 4] {
        let mut out = [0; 4];
        for (i, r) in [AGAIN, HARD, GOOD, EASY].into_iter().enumerate() {
            let (n, days) = self.rate_raw(s, r, now);
            out[i] = match days {
                Some(d) => self
                    .days
                    .start(self.days.day(now) + i64::from(self.fuzzed(card, s.ratings, d))),
                None => n.due,
            };
        }
        out
    }

    /// A card's state from its events (sorted, rating events only of this
    /// card), with an SM-2 schedule to start from when it has no ratings.
    pub fn replay(
        &self,
        card: &str,
        events: &[&ReviewEvent],
        sm2: Option<&SrSchedule>,
        now: i64,
    ) -> CardState {
        let mut s = CardState::default();
        if let Some(sr) = sm2
            && !events.iter().any(|e| e.kind.is_rating())
            && let Some(imported) = self.import_sm2(sr)
        {
            s = imported;
        }
        for e in events {
            // A clock far ahead: the event counts as happening now.
            let t = if e.t > now + HOUR { now } else { e.t };
            match e.kind {
                EventKind::Learn | EventKind::Review | EventKind::Relearn => {
                    let (mut n, days) = self.rate_raw(&s, e.rating, t);
                    if let Some(days) = days {
                        n.due = match (e.due, e.n) {
                            (Some(due), Some(k)) if k == s.ratings => due,
                            _ => self.days.start(
                                self.days.day(t) + i64::from(self.fuzzed(card, s.ratings, days)),
                            ),
                        };
                    }
                    s = n;
                }
                EventKind::Manual => {
                    if let Some(due) = e.due {
                        if s.phase == Phase::New {
                            s.phase = Phase::Review;
                            s.memory = Some(self.next_memory(None, GOOD, 0));
                            s.last = Some(t);
                            s.first = s.first.or(Some(t));
                        }
                        s.due = due;
                    }
                }
                EventKind::Suspend => s.suspended = true,
                EventKind::Unsuspend => s.suspended = false,
                EventKind::Bury => s.buried_until = e.until,
                EventKind::Star => s.starred = true,
                EventKind::Unstar => s.starred = false,
                EventKind::Reset => {
                    let keep_first = s.first;
                    let keep_star = s.starred;
                    s = CardState {
                        first: keep_first,
                        starred: keep_star,
                        ..CardState::default()
                    };
                }
            }
        }
        s
    }

    /// The state of a card reviewed with SM-2 elsewhere (LRN-04 step 7):
    /// stability from the interval, difficulty from the ease.
    pub fn import_sm2(&self, sr: &SrSchedule) -> Option<CardState> {
        let date = chrono::NaiveDate::parse_from_str(&sr.due, "%Y-%m-%d").ok()?;
        let interval = sr.interval.max(1);
        let memory = self
            .fsrs
            .memory_state_from_sm2(sr.ease as f32 / 100.0, interval as f32, 0.9)
            .ok()?;
        let due_day = self.days.of_date(date);
        Some(CardState {
            phase: Phase::Review,
            memory: Some(memory),
            last: Some(self.days.start(due_day - i64::from(interval))),
            due: self.days.start(due_day),
            imported: true,
            ..CardState::default()
        })
    }

    /// The SM-2 comment block for a card in review (LRN-04 step 8); `None`
    /// for cards still new or in learning steps.
    pub fn sm2_block(&self, s: &CardState) -> Option<SrSchedule> {
        if s.phase == Phase::New {
            return None;
        }
        let memory = s.memory?;
        let due_day = self.days.day(s.due);
        let last_day = s.last.map_or(due_day, |l| self.days.day(l));
        Some(SrSchedule {
            due: self.days.date(due_day).format("%Y-%m-%d").to_string(),
            interval: (due_day - last_day).max(1) as u32,
            ease: super::sr::ease_from_difficulty(f64::from(memory.difficulty)),
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const T0: i64 = 1_761_984_000_000; // 2025-11-01 08:00 UTC

    fn event(card: &str, t: i64, rating: u8, kind: EventKind) -> ReviewEvent {
        ReviewEvent {
            card: card.into(),
            deck: "d".into(),
            t,
            rating,
            kind,
            elapsed: 0.0,
            ms: 1000,
            dev: "d_1".into(),
            due: None,
            n: None,
            until: None,
        }
    }

    fn sched() -> Scheduler {
        Scheduler::new(&Preset::default(), Days::utc(4))
    }

    #[test]
    fn first_ratings_match_fsrs_defaults() {
        // The official FSRS-6 defaults: initial stability per rating.
        let s = sched();
        let n = s.fsrs.next_states(None, 0.9, 0).unwrap();
        assert!((n.again.memory.stability - 0.212).abs() < 1e-4);
        assert!((n.good.memory.stability - 2.3065).abs() < 1e-4);
        assert!((n.easy.memory.stability - 8.2956).abs() < 1e-4);
        assert!((n.good.memory.difficulty - 2.118104).abs() < 1e-4);
    }

    #[test]
    fn learning_steps_then_review() {
        let s = sched();
        let new = CardState::default();
        let none = |_: i64| 0;
        // Again: 1 minute.
        let a = s.rate("c", &new, AGAIN, T0, &none);
        assert_eq!(a.phase, Phase::Learning);
        assert_eq!(a.due, T0 + MINUTE);
        // Hard on the first step: halfway between 1 and 10 minutes.
        let h = s.rate("c", &new, HARD, T0, &none);
        assert_eq!(h.due, T0 + 5 * MINUTE + 30_000);
        // Good: the next step, 10 minutes.
        let g = s.rate("c", &new, GOOD, T0, &none);
        assert_eq!(
            (g.phase, g.step, g.due),
            (Phase::Learning, 1, T0 + 10 * MINUTE)
        );
        // Good again: graduates to review, due at the start of a later day.
        let r = s.rate("c", &g, GOOD, T0 + 10 * MINUTE, &none);
        assert_eq!(r.phase, Phase::Review);
        assert!(r.due > T0 + DAY / 2);
        assert_eq!((r.due - 4 * HOUR).rem_euclid(DAY), 0);
        // Forgetting a card in review: one relearning step of 10 minutes.
        let later = r.due + HOUR;
        let f = s.rate("c", &r, AGAIN, later, &none);
        assert_eq!(
            (f.phase, f.lapses, f.due),
            (Phase::Relearning, 1, later + 10 * MINUTE)
        );
        // Easy on a new card graduates at once, later than Good would.
        let e = s.rate("c", &new, EASY, T0, &none);
        assert_eq!(e.phase, Phase::Review);
    }

    #[test]
    fn review_intervals_keep_their_order() {
        let s = sched();
        let none = |_: i64| 0;
        let mut st = s.rate("c", &CardState::default(), EASY, T0, &none);
        let now = st.due;
        let p = s.preview("c", &st, now);
        assert!(p[0] < p[1] && p[1] < p[2] && p[2] < p[3], "{p:?}");
        st = s.rate("c", &st, GOOD, now, &none);
        assert!(st.due > now + 3 * DAY);
    }

    #[test]
    fn replay_is_deterministic_and_uses_stored_days() {
        let s = sched();
        let mut evs = [
            event("c1", T0, GOOD, EventKind::Learn),
            event("c1", T0 + 10 * MINUTE, GOOD, EventKind::Learn),
        ];
        let a = s.replay("c1", &evs.iter().collect::<Vec<_>>(), None, T0 + DAY);
        let b = s.replay("c1", &evs.iter().collect::<Vec<_>>(), None, T0 + DAY);
        assert_eq!(a, b);
        assert_eq!(a.phase, Phase::Review);
        // A stored due day wins while the history before it is the same.
        let stored = s.days.start(s.days.day(T0) + 9);
        evs[1].due = Some(stored);
        evs[1].n = Some(1);
        let c = s.replay("c1", &evs.iter().collect::<Vec<_>>(), None, T0 + DAY);
        assert_eq!(c.due, stored);
        evs[1].n = Some(5);
        let d = s.replay("c1", &evs.iter().collect::<Vec<_>>(), None, T0 + DAY);
        assert_eq!(d.due, a.due);
    }

    #[test]
    fn suspend_bury_reset() {
        let s = sched();
        let mut evs = vec![
            event("c", T0, GOOD, EventKind::Learn),
            event("c", T0 + 1, 0, EventKind::Suspend),
        ];
        let st = s.replay("c", &evs.iter().collect::<Vec<_>>(), None, T0);
        assert!(st.suspended);
        evs.push(event("c", T0 + 2, 0, EventKind::Unsuspend));
        let mut bury = event("c", T0 + 3, 0, EventKind::Bury);
        bury.until = Some(T0 + DAY);
        evs.push(bury);
        let st = s.replay("c", &evs.iter().collect::<Vec<_>>(), None, T0);
        assert!(!st.suspended);
        assert_eq!(st.buried_until, Some(T0 + DAY));
        evs.push(event("c", T0 + 4, 0, EventKind::Reset));
        let st = s.replay("c", &evs.iter().collect::<Vec<_>>(), None, T0);
        assert_eq!(st.phase, Phase::New);
    }

    #[test]
    fn the_star_stays_through_a_reset_and_leaves_the_schedule_alone() {
        let s = sched();
        let mut evs = vec![event("c", T0, GOOD, EventKind::Learn)];
        let plain = s.replay("c", &evs.iter().collect::<Vec<_>>(), None, T0);
        evs.push(event("c", T0 + 1, 0, EventKind::Star));
        let st = s.replay("c", &evs.iter().collect::<Vec<_>>(), None, T0);
        assert!(st.starred);
        assert_eq!(st.due, plain.due);
        assert_eq!(st.ratings, plain.ratings);
        evs.push(event("c", T0 + 2, 0, EventKind::Reset));
        let st = s.replay("c", &evs.iter().collect::<Vec<_>>(), None, T0);
        assert!(st.starred && st.phase == Phase::New);
        evs.push(event("c", T0 + 3, 0, EventKind::Unstar));
        assert!(
            !s.replay("c", &evs.iter().collect::<Vec<_>>(), None, T0)
                .starred
        );
        assert_eq!(EventKind::parse("star"), Some(EventKind::Star));
        assert_eq!(EventKind::Unstar.as_str(), "unstar");
    }

    #[test]
    fn imports_sm2_and_writes_it_back() {
        let s = sched();
        let sr = SrSchedule {
            due: "2025-11-10".into(),
            interval: 12,
            ease: 250,
        };
        let st = s.replay("c", &[], Some(&sr), T0);
        assert_eq!(st.phase, Phase::Review);
        assert!(st.imported);
        assert_eq!(s.days.date(s.days.day(st.due)).to_string(), "2025-11-10");
        let back = s.sm2_block(&st).unwrap();
        assert_eq!(back.due, "2025-11-10");
        assert_eq!(back.interval, 12);
        assert!((130..=350).contains(&back.ease));
    }

    #[test]
    fn fuzz_stays_in_range_and_load_balances() {
        let s = sched();
        assert_eq!(s.fuzz_range(1), (1, 1));
        assert_eq!(s.fuzz_range(10), (8, 12));
        let (lo, hi) = s.fuzz_range(100);
        assert!(lo < 100 && hi > 100);
        for n in 0..50 {
            let f = s.fuzzed("card", n, 30);
            let (lo, hi) = s.fuzz_range(30);
            assert!((lo..=hi).contains(&f));
        }
        // The emptiest day in the range is picked.
        let mut st = s.rate("c", &CardState::default(), EASY, T0, &|_| 0);
        let now = st.due;
        let today = s.days.day(now);
        let busy = |d: i64| if d == today + 9 { 0 } else { 100 };
        st = s.rate("c", &st, EASY, now, &busy);
        let (lo, hi) = (today + 1, today + 400);
        assert!((lo..hi).contains(&s.days.day(st.due)));
    }

    #[test]
    fn day_starts_at_four() {
        let d = Days::utc(4);
        let three = 1_762_052_400_000; // 2025-11-02 03:00 UTC
        assert_eq!(d.day(three), d.day(three - 20 * HOUR));
        assert_eq!(d.day(three + 2 * HOUR), d.day(three) + 1);
        assert_eq!(d.start(d.day(three + 2 * HOUR)), three + HOUR);
    }
}
