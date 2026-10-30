// SPDX-License-Identifier: GPL-3.0-or-later

//! Finding speech in 16 kHz mono audio (AUD-08 step 2) and cutting it
//! into pieces of at most 30 seconds at the pauses, so only speech goes to
//! the model and a long recording is transcribed piece by piece.
//!
//! This is an energy detector with an adaptive noise floor, cheap enough
//! to run over hours of audio before the model starts. The model engine
//! may run its own detector (Silero in whisper.cpp) on each piece as well.

/// Samples per second of the audio the speech engines read.
pub const RATE: u32 = 16_000;
/// Length of one analysis frame.
const FRAME_MS: u64 = 30;
/// Longest piece handed to the model at once (Whisper's window).
pub const MAX_PIECE_MS: u64 = 30_000;

/// A stretch of speech, in milliseconds from the start.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Region {
    pub from_ms: u64,
    pub to_ms: u64,
}

/// Tuning of the detector.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct VadSettings {
    /// A frame is speech when it is this much above the noise floor.
    pub above_floor_db: f32,
    /// ... and above this absolute level (dBFS).
    pub min_db: f32,
    /// The floor never counts as higher than this, so a recording that is
    /// speech from start to end is still found.
    pub max_floor_db: f32,
    /// Speech shorter than this is dropped (clicks, bumps).
    pub min_speech_ms: u64,
    /// Pauses shorter than this do not end a stretch.
    pub hangover_ms: u64,
    /// Added before and after each stretch, so word starts are not cut.
    pub pad_ms: u64,
}

impl Default for VadSettings {
    fn default() -> Self {
        VadSettings {
            above_floor_db: 10.0,
            min_db: -55.0,
            max_floor_db: -45.0,
            min_speech_ms: 200,
            hangover_ms: 400,
            pad_ms: 200,
        }
    }
}

/// Streams samples in and collects speech regions. Levels are kept per
/// 30 ms frame (about 1 MB for two hours); the noise floor at a frame is
/// the quietest tenth of the ten seconds around it (capped, see
/// [`VadSettings::max_floor_db`]), so speech at the very start and steady
/// background noise are both handled.
pub struct Vad {
    settings: VadSettings,
    frame: usize,
    buf: Vec<i16>,
    levels: Vec<f32>,
}

/// Frames on each side of a frame for its noise floor (5 seconds).
const FLOOR_SPAN: usize = 166;
/// The floor is recomputed every this many frames.
const FLOOR_STEP: usize = 33;

impl Vad {
    pub fn new(settings: VadSettings) -> Self {
        let frame = (RATE as u64 * FRAME_MS / 1000) as usize;
        Vad {
            settings,
            frame,
            buf: Vec::with_capacity(frame),
            levels: Vec::new(),
        }
    }

    pub fn push(&mut self, samples: &[i16]) {
        let mut rest = samples;
        while !rest.is_empty() {
            let need = self.frame - self.buf.len();
            let take = need.min(rest.len());
            self.buf.extend_from_slice(&rest[..take]);
            rest = &rest[take..];
            if self.buf.len() == self.frame {
                self.levels.push(level_db(&self.buf));
                self.buf.clear();
            }
        }
    }

    /// The noise floor per frame.
    fn floors(&self) -> Vec<f32> {
        let n = self.levels.len();
        let mut out = vec![0.0f32; n];
        let mut i = 0;
        while i < n {
            let a = i.saturating_sub(FLOOR_SPAN);
            let b = (i + FLOOR_SPAN + 1).min(n);
            let mut window: Vec<f32> = self.levels[a..b].to_vec();
            window.sort_by(f32::total_cmp);
            let floor = window[(window.len() - 1) / 10];
            for f in out.iter_mut().skip(i).take(FLOOR_STEP) {
                *f = floor;
            }
            i += FLOOR_STEP;
        }
        out
    }

    /// The speech regions, padded and joined where the padding meets, and
    /// never past the end of the audio.
    pub fn finish(mut self) -> Vec<Region> {
        if !self.buf.is_empty() {
            self.levels.push(level_db(&self.buf));
            self.buf.clear();
        }
        let s = self.settings;
        let floors = self.floors();
        let hang = s.hangover_ms / FRAME_MS;
        let mut raw: Vec<Region> = Vec::new();
        let mut open: Option<(u64, u64)> = None;
        let close = |open: &mut Option<(u64, u64)>, raw: &mut Vec<Region>| {
            if let Some((first, last)) = open.take() {
                let from = first * FRAME_MS;
                let to = (last + 1) * FRAME_MS;
                if to - from >= s.min_speech_ms {
                    raw.push(Region {
                        from_ms: from,
                        to_ms: to,
                    });
                }
            }
        };
        for (i, (&db, &floor)) in self.levels.iter().zip(&floors).enumerate() {
            let i = i as u64;
            let speech = db > s.min_db && db > floor.min(s.max_floor_db) + s.above_floor_db;
            match (&mut open, speech) {
                (Some((_, last)), true) => *last = i,
                (None, true) => open = Some((i, i)),
                (Some((_, last)), false) if i - *last > hang => close(&mut open, &mut raw),
                _ => {}
            }
        }
        close(&mut open, &mut raw);
        let end = self.levels.len() as u64 * FRAME_MS;
        let pad = s.pad_ms;
        let mut out: Vec<Region> = Vec::new();
        for r in raw {
            let r = Region {
                from_ms: r.from_ms.saturating_sub(pad),
                to_ms: (r.to_ms + pad).min(end),
            };
            match out.last_mut() {
                Some(last) if r.from_ms <= last.to_ms => last.to_ms = last.to_ms.max(r.to_ms),
                _ => out.push(r),
            }
        }
        out
    }
}

/// RMS level of a frame in dBFS.
fn level_db(frame: &[i16]) -> f32 {
    if frame.is_empty() {
        return -120.0;
    }
    let sum: f64 = frame
        .iter()
        .map(|&s| {
            let v = f64::from(s) / 32768.0;
            v * v
        })
        .sum();
    let mean = sum / frame.len() as f64;
    (10.0 * (mean + 1e-12).log10()) as f32
}

/// Speech regions of a whole buffer.
pub fn speech_regions(samples: &[i16], settings: VadSettings) -> Vec<Region> {
    let mut vad = Vad::new(settings);
    vad.push(samples);
    vad.finish()
}

/// Groups regions into pieces of at most `max_ms` (Whisper reads 30
/// seconds at a time). A piece ends at a pause between regions; a region
/// longer than `max_ms` is cut into equal parts.
pub fn pieces(regions: &[Region], max_ms: u64) -> Vec<Region> {
    let max_ms = max_ms.max(1000);
    let mut out: Vec<Region> = Vec::new();
    for r in regions {
        let len = r.to_ms.saturating_sub(r.from_ms);
        if len > max_ms {
            let parts = len.div_ceil(max_ms);
            let step = len.div_ceil(parts);
            let mut from = r.from_ms;
            while from < r.to_ms {
                let to = (from + step).min(r.to_ms);
                out.push(Region {
                    from_ms: from,
                    to_ms: to,
                });
                from = to;
            }
            continue;
        }
        match out.last_mut() {
            Some(last)
                if r.to_ms - last.from_ms <= max_ms && last.to_ms - last.from_ms < max_ms =>
            {
                last.to_ms = r.to_ms;
            }
            _ => out.push(*r),
        }
    }
    out
}

/// Pieces that still need work when everything before `done_ms` is done.
pub fn remaining(pieces: &[Region], done_ms: u64) -> Vec<Region> {
    pieces
        .iter()
        .filter(|p| p.to_ms > done_ms)
        .map(|p| Region {
            from_ms: p.from_ms.max(done_ms.min(p.to_ms)),
            to_ms: p.to_ms,
        })
        .filter(|p| p.to_ms > p.from_ms)
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    /// `secs` of a tone (speech) or near silence.
    fn audio(parts: &[(f64, bool)]) -> Vec<i16> {
        let mut out = Vec::new();
        let mut seed: u32 = 1;
        for &(secs, loud) in parts {
            let n = (secs * f64::from(RATE)) as usize;
            for i in 0..n {
                seed = seed.wrapping_mul(1_103_515_245).wrapping_add(12_345);
                let noise = ((seed >> 16) as i16 as f64 / 32768.0) * 30.0;
                let v = if loud {
                    (i as f64 * 2.0 * std::f64::consts::PI * 220.0 / f64::from(RATE)).sin() * 8000.0
                } else {
                    0.0
                };
                out.push((v + noise) as i16);
            }
        }
        out
    }

    #[test]
    fn finds_speech_between_pauses() {
        let a = audio(&[
            (1.0, false),
            (2.0, true),
            (1.5, false),
            (1.0, true),
            (2.0, false),
        ]);
        let r = speech_regions(&a, VadSettings::default());
        assert_eq!(r.len(), 2, "{r:?}");
        assert!(r[0].from_ms <= 1000 && r[0].from_ms >= 700, "{r:?}");
        assert!(r[0].to_ms >= 3000 && r[0].to_ms <= 3700, "{r:?}");
        assert!(r[1].from_ms >= 4200 && r[1].from_ms <= 4500, "{r:?}");
        // Silence only.
        assert!(speech_regions(&audio(&[(3.0, false)]), VadSettings::default()).is_empty());
        // Short pauses do not split.
        let b = audio(&[(1.0, true), (0.2, false), (1.0, true)]);
        assert_eq!(speech_regions(&b, VadSettings::default()).len(), 1);
    }

    #[test]
    fn streaming_matches_one_buffer() {
        let a = audio(&[(0.5, false), (1.2, true), (1.0, false), (0.7, true)]);
        let mut vad = Vad::new(VadSettings::default());
        for chunk in a.chunks(777) {
            vad.push(chunk);
        }
        assert_eq!(vad.finish(), speech_regions(&a, VadSettings::default()));
    }

    #[test]
    fn pieces_stay_under_the_window() {
        let r = |a: u64, b: u64| Region {
            from_ms: a,
            to_ms: b,
        };
        let p = pieces(
            &[r(0, 10_000), r(12_000, 25_000), r(26_000, 40_000)],
            30_000,
        );
        assert_eq!(p, vec![r(0, 25_000), r(26_000, 40_000)]);
        let long = pieces(&[r(0, 70_000)], 30_000);
        assert_eq!(long.len(), 3);
        assert!(long.iter().all(|x| x.to_ms - x.from_ms <= 30_000));
        assert_eq!(long.last().unwrap().to_ms, 70_000);
        assert_eq!(
            remaining(&p, 20_000),
            vec![r(20_000, 25_000), r(26_000, 40_000)]
        );
        assert_eq!(remaining(&p, 40_000), vec![]);
    }
}
