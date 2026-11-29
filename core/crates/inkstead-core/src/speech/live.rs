// SPDX-License-Identifier: GPL-3.0-or-later

//! Live transcript while recording a voice note (AUD-07, AUD-08 step 8).
//!
//! The app hands in the microphone audio as it comes ([`Library::push_live_audio`],
//! any sample rate, cheap enough for the audio thread) and calls
//! [`Library::step_live_transcript`] from a worker about once a second.
//! Every 3 seconds of new audio the core transcribes a sliding window of at
//! most 10 seconds that starts where the stable text ends. Words that two
//! passes in a row agree on become stable; the rest is shown as tentative
//! text and may still change. Text that falls out of the window is made
//! stable as it is.
//!
//! The live text is only shown while recording. After the recording stops
//! the usual job transcribes the whole recording once more, so the stored
//! transcript keeps its timeline and word times (AUD-08). On low battery the
//! app sets [`Library::set_live_low_power`] and the core stops transcribing
//! until it is cleared; the audio keeps going to the recording.

use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex};

use super::engine::{SpeechEngine, SpeechRequest, hallucination};
use super::transcript::{Word, words_from_pieces};
use super::vad::{self, RATE, VadSettings};
use crate::error::{Error, Result};
use crate::library::Library;

/// Length of the window transcribed at once.
pub const WINDOW_MS: u64 = 10_000;
/// New audio needed before the next pass.
pub const STEP_MS: u64 = 3_000;
/// CPU threads for live passes: few, so the recording and the battery are
/// not affected.
const LIVE_THREADS: u32 = 2;
/// Stable words looked for at the start of a new window.
const ALIGN_WORDS: usize = 6;
/// Without a match by text, words timed this close before the last stable
/// word are kept: word times run late more often than early.
const ALIGN_SLACK_MS: u64 = 1_500;

/// Converts audio at any rate to 16 kHz by linear interpolation, keeping
/// its place between calls so chunk borders leave no seams.
#[derive(Clone, Debug)]
pub struct Resampler {
    rate: u32,
    /// Position of the next output sample in the next chunk's samples
    /// (-1 is `last`).
    pos: f64,
    last: Option<f32>,
}

impl Resampler {
    pub fn new(rate: u32) -> Self {
        Resampler {
            rate: rate.max(1),
            pos: 0.0,
            last: None,
        }
    }

    /// Appends `input` at the resampler's rate to `out` at 16 kHz.
    pub fn push(&mut self, input: &[f32], out: &mut Vec<f32>) {
        if self.rate == RATE {
            out.extend_from_slice(input);
            return;
        }
        if input.is_empty() {
            return;
        }
        let step = f64::from(self.rate) / f64::from(RATE);
        // Index -1 is the last sample of the previous chunk.
        let prev = self.last.unwrap_or(input[0]);
        let at = |i: isize| -> f32 { if i < 0 { prev } else { input[i as usize] } };
        let mut pos = self.pos;
        let end = input.len() as f64 - 1.0;
        // Each output needs the input sample after it, so the last one
        // waits for the next chunk.
        while pos < end {
            let i = pos.floor();
            let frac = (pos - i) as f32;
            let a = at(i as isize);
            let b = at(i as isize + 1);
            out.push(a + (b - a) * frac);
            pos += step;
        }
        self.pos = pos - input.len() as f64;
        self.last = input.last().copied();
    }
}

/// The audio heard so far that is not stable text yet, at 16 kHz.
#[derive(Clone, Debug)]
pub struct LiveAudio {
    resampler: Resampler,
    /// Samples from `start_ms` on.
    samples: Vec<f32>,
    start_ms: u64,
}

impl LiveAudio {
    pub fn new(rate: u32) -> Self {
        LiveAudio {
            resampler: Resampler::new(rate),
            samples: Vec::new(),
            start_ms: 0,
        }
    }

    /// Adds audio at the rate the recorder runs at. A new rate restarts
    /// the resampler (a microphone change).
    pub fn push(&mut self, samples: &[f32], rate: u32) {
        if rate != self.resampler.rate {
            self.resampler = Resampler::new(rate);
        }
        self.resampler.push(samples, &mut self.samples);
    }

    /// Everything heard, in ms since the recording started.
    pub fn heard_ms(&self) -> u64 {
        self.start_ms + ms_of(self.samples.len())
    }

    /// The samples from `from_ms` on (from the start of the buffer when
    /// that is later).
    fn from(&self, from_ms: u64) -> &[f32] {
        let skip = samples_of(from_ms.saturating_sub(self.start_ms)).min(self.samples.len());
        &self.samples[skip..]
    }

    /// Forgets the audio before `ms`.
    fn drop_before(&mut self, ms: u64) {
        let n = samples_of(ms.saturating_sub(self.start_ms)).min(self.samples.len());
        self.samples.drain(..n);
        self.start_ms += ms_of(n);
    }
}

fn samples_of(ms: u64) -> usize {
    (ms * u64::from(RATE) / 1000) as usize
}

fn ms_of(samples: usize) -> u64 {
    samples as u64 * 1000 / u64::from(RATE)
}

/// What the recording screen shows.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct LiveText {
    /// Text that will not change any more while recording.
    pub stable: String,
    /// Text of the last pass after the stable text; it may still change.
    pub tentative: String,
    /// The stable words with their times since the start.
    pub words: Vec<Word>,
    /// Audio heard so far.
    pub heard_ms: u64,
    /// Live work is paused for low battery.
    pub paused: bool,
}

/// Compares words without case or punctuation.
fn key(word: &str) -> String {
    word.chars()
        .filter(|c| c.is_alphanumeric())
        .flat_map(char::to_lowercase)
        .collect()
}

fn join(words: &[Word]) -> String {
    let mut out = String::new();
    for w in words {
        if !out.is_empty() {
            out.push(' ');
        }
        out.push_str(&w.text);
    }
    out
}

/// Stable and tentative text built from passes over a sliding window.
#[derive(Clone, Debug, Default)]
pub struct LiveTranscriber {
    stable: Vec<Word>,
    tentative: Vec<Word>,
    /// Where the stable text ends: the next window starts here.
    stable_ms: u64,
    /// `heard_ms` at the last pass.
    last_pass_ms: u64,
    paused: bool,
}

impl LiveTranscriber {
    pub fn new() -> Self {
        Self::default()
    }

    pub fn text(&self, audio: &LiveAudio) -> LiveText {
        LiveText {
            stable: join(&self.stable),
            tentative: join(&self.tentative),
            words: self.stable.clone(),
            heard_ms: audio.heard_ms(),
            paused: self.paused,
        }
    }

    /// Where the next window starts when `heard_ms` of audio came in.
    pub fn window_start(&self, heard_ms: u64) -> u64 {
        self.stable_ms.max(heard_ms.saturating_sub(WINDOW_MS))
    }

    /// Whether enough new audio came in for a pass.
    pub fn due(&self, audio: &LiveAudio) -> bool {
        audio.heard_ms() >= self.last_pass_ms + STEP_MS
    }

    /// Low battery: no passes, and audio beyond the window is dropped so
    /// memory stays small. Its text is left to the pass after recording.
    pub fn pause(&mut self, audio: &mut LiveAudio) {
        self.paused = true;
        let heard = audio.heard_ms();
        if heard > self.stable_ms + WINDOW_MS {
            self.commit_all(heard - WINDOW_MS);
            audio.drop_before(self.stable_ms);
        }
    }

    pub fn resume(&mut self) {
        self.paused = false;
    }

    /// Makes all tentative words stable and moves the start to `ms`.
    fn commit_all(&mut self, ms: u64) {
        self.stable.append(&mut self.tentative);
        self.stable_ms = self.stable_ms.max(ms);
    }

    /// One pass when it is due (or always with `force`). Returns whether
    /// the text changed.
    pub fn step(
        &mut self,
        audio: &mut LiveAudio,
        engine: &dyn SpeechEngine,
        request: &SpeechRequest<'_>,
        force: bool,
    ) -> std::result::Result<bool, String> {
        if self.paused || !(force || self.due(audio)) {
            return Ok(false);
        }
        let heard = audio.heard_ms();
        self.last_pass_ms = heard;
        // Audio that no longer fits the window: its text is final as is.
        let mut changed = false;
        let cut = self.window_start(heard);
        if cut > self.stable_ms {
            let (keep, old): (Vec<Word>, Vec<Word>) =
                self.tentative.drain(..).partition(|w| w.at_ms >= cut);
            changed |= !old.is_empty();
            self.stable.extend(old);
            self.tentative = keep;
            self.stable_ms = cut;
        }
        let start = self.stable_ms;
        let window = audio.from(start);
        let pcm: Vec<i16> = window
            .iter()
            .map(|s| (s.clamp(-1.0, 1.0) * 32767.0) as i16)
            .collect();
        if vad::speech_regions(&pcm, VadSettings::default()).is_empty() {
            // Silence: what was tentative stays, and the window moves on.
            changed |= !self.tentative.is_empty();
            self.commit_all(heard.saturating_sub(vad_pad()));
            audio.drop_before(self.stable_ms);
            return Ok(changed);
        }
        // The window holds stable text again, so stable text is not given
        // as a prompt (Whisper then tends to skip it and what follows).
        let req = SpeechRequest {
            threads: request.threads.clamp(1, LIVE_THREADS),
            ..request.clone()
        };
        let segments = engine.transcribe(window, &req)?;
        // Only the last window is kept for the next pass.
        audio.drop_before(self.window_start(heard + STEP_MS));
        let mut words: Vec<Word> = Vec::new();
        for seg in segments {
            let mut ws = words_from_pieces(&seg.pieces);
            // A character split over two tokens arrives as replacement
            // characters (a music note before speech, for one).
            ws.retain(|w| !w.text.contains('\u{FFFD}'));
            let text = join(&ws);
            if text.trim().is_empty() || hallucination(&text, &seg).is_some() {
                continue;
            }
            let from = start + seg.from_ms;
            for w in &mut ws {
                w.at_ms = (start + w.at_ms).max(from);
            }
            words.extend(ws);
        }
        // The window starts before the end of the stable text: find where
        // that end is in the new words, by text (word times are rough).
        let from = align(&self.stable, &words);
        words.drain(..from);
        // Words two passes agree on become stable.
        let agreed = self
            .tentative
            .iter()
            .zip(&words)
            .take_while(|(a, b)| key(&a.text) == key(&b.text))
            .count();
        if agreed > 0 {
            let rest = words.split_off(agreed);
            self.stable.extend(words);
            words = rest;
            changed = true;
        }
        changed |= words != self.tentative;
        self.tentative = words;
        Ok(changed)
    }

    /// When recording stops: everything is stable.
    pub fn finish(&mut self, audio: &LiveAudio) -> LiveText {
        self.commit_all(audio.heard_ms());
        self.text(audio)
    }
}

/// The padding the speech detector adds around speech; silence shorter
/// than this at the end of the window may still be the start of a word.
fn vad_pad() -> u64 {
    VadSettings::default().pad_ms
}

/// Where the new words go on after the stable text. The window starts up
/// to ten seconds back, so the new words begin with stable text again: the
/// longest tail of the stable words (two words at least, or one long word)
/// found in the new words marks the place. Without a match, the words
/// timed after the last stable word (with some slack), less a repeat of it.
fn align(stable: &[Word], words: &[Word]) -> usize {
    let Some(last) = stable.last() else {
        return 0;
    };
    let keys: Vec<String> = words.iter().map(|w| key(&w.text)).collect();
    for k in (1..=ALIGN_WORDS.min(stable.len())).rev() {
        let tail: Vec<String> = stable[stable.len() - k..]
            .iter()
            .map(|w| key(&w.text))
            .collect();
        if k == 1 && (stable.len() > 1 || tail[0].chars().count() < 4) {
            break;
        }
        if let Some(p) = keys.windows(k).position(|w| w == tail.as_slice()) {
            return p + k;
        }
    }
    let from = words
        .iter()
        .position(|w| w.at_ms + ALIGN_SLACK_MS > last.at_ms)
        .unwrap_or(words.len());
    if keys.get(from) == Some(&key(&last.text)) {
        from + 1
    } else {
        from
    }
}

/// The live transcript of the recording running on this device.
pub(crate) struct LiveSession {
    audio: Mutex<LiveAudio>,
    state: Mutex<LiveTranscriber>,
    low_power: AtomicBool,
    lang: Option<String>,
    prompt: String,
    model_path: std::path::PathBuf,
    /// Loaded on the first pass, off the caller's thread.
    engine: Mutex<Option<Arc<dyn SpeechEngine>>>,
    /// The text after the last pass, readable while a pass runs.
    last: Mutex<LiveText>,
}

impl LiveSession {
    fn new(rate: u32, lang: Option<String>, model_path: std::path::PathBuf) -> Self {
        LiveSession {
            audio: Mutex::new(LiveAudio::new(rate)),
            state: Mutex::new(LiveTranscriber::new()),
            low_power: AtomicBool::new(false),
            lang,
            prompt: String::new(),
            model_path,
            engine: Mutex::new(None),
            last: Mutex::new(LiveText::default()),
        }
    }

    fn keep(&self, text: &LiveText) {
        *self.last.lock().unwrap_or_else(|e| e.into_inner()) = text.clone();
    }
}

/// How a live transcript was started.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct LiveStart {
    /// The speech model the live passes use.
    pub model: String,
}

impl Library {
    /// The model for live passes: the smallest installed model that suits
    /// `lang` (live passes have to keep up with speech).
    fn live_model(&self, lang: Option<&str>) -> Option<(String, std::path::PathBuf)> {
        let english = lang == Some("en");
        let mut entries: Vec<_> = super::models::CATALOG
            .iter()
            .filter(|e| english || !e.english_only)
            .collect();
        entries.sort_by_key(|e| e.size_mb);
        entries
            .into_iter()
            .find_map(|e| Some((e.id.to_owned(), self.speech_model_file(e.id)?)))
    }

    /// Starts a live transcript for the voice note being recorded.
    /// `lang` is a Whisper language code or `auto`; `vocabulary_of` is a
    /// recording or note whose words help the model, when there is one.
    /// Fails when no speech model is installed or this build has no
    /// speech engine of its own.
    pub fn start_live_transcript(&self, lang: &str, rate: u32) -> Result<LiveStart> {
        if !super::jobs::built_in_engine() {
            return Err(Error::NotFound(
                "on-device transcription is not part of this build".into(),
            ));
        }
        let lang = (lang != "auto" && !lang.trim().is_empty()).then(|| lang.trim().to_owned());
        let (model, model_path) = self
            .live_model(lang.as_deref())
            .ok_or_else(|| Error::NotFound("no speech model is installed".into()))?;
        let session = LiveSession::new(rate, lang, model_path);
        *self.speech.live.lock().unwrap_or_else(|e| e.into_inner()) = Some(Arc::new(session));
        Ok(LiveStart { model })
    }

    fn live_session(&self) -> Option<Arc<LiveSession>> {
        self.speech
            .live
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .clone()
    }

    /// Adds microphone audio (mono, -1 to 1, at `rate`). Cheap: only
    /// buffers. Does nothing without a live transcript.
    pub fn push_live_audio(&self, samples: &[f32], rate: u32) {
        if let Some(s) = self.live_session() {
            s.audio
                .lock()
                .unwrap_or_else(|e| e.into_inner())
                .push(samples, rate);
        }
    }

    /// Runs a pass when one is due (blocking; call it from a worker about
    /// once a second). `engine` replaces the built-in one, for tests and
    /// apps with their own. Returns the text when it changed.
    pub fn step_live_transcript(
        &self,
        engine: Option<&dyn SpeechEngine>,
    ) -> Result<Option<LiveText>> {
        let Some(s) = self.live_session() else {
            return Ok(None);
        };
        let mut state = s.state.lock().unwrap_or_else(|e| e.into_inner());
        if s.low_power.load(Ordering::SeqCst) {
            let mut audio = s.audio.lock().unwrap_or_else(|e| e.into_inner());
            let was = state.paused;
            state.pause(&mut audio);
            let text = state.text(&audio);
            s.keep(&text);
            return Ok((!was).then_some(text));
        }
        if state.paused {
            state.resume();
        }
        // The pass works on a copy, so the recorder is never held up.
        let mut audio = s.audio.lock().unwrap_or_else(|e| e.into_inner()).clone();
        if !state.due(&audio) {
            return Ok(None);
        }
        let built_in;
        let engine: &dyn SpeechEngine = match engine {
            Some(e) => e,
            None => {
                built_in = self.live_engine(&s)?;
                built_in.as_ref()
            }
        };
        let request = SpeechRequest {
            lang: s.lang.as_deref(),
            prompt: &s.prompt,
            translate: false,
            threads: LIVE_THREADS,
            model_path: &s.model_path,
        };
        let before = audio.heard_ms();
        let changed = state
            .step(&mut audio, engine, &request, false)
            .map_err(|e| Error::InvalidArgument(format!("live transcript: {e}")))?;
        // Keep what came in during the pass; drop what became stable.
        {
            let mut shared = s.audio.lock().unwrap_or_else(|e| e.into_inner());
            let new = shared.from(before).to_vec();
            audio.samples.extend_from_slice(&new);
            audio.resampler = shared.resampler.clone();
            *shared = audio;
        }
        let text = state.text(&s.audio.lock().unwrap_or_else(|e| e.into_inner()));
        s.keep(&text);
        Ok(changed.then_some(text))
    }

    fn live_engine(&self, s: &LiveSession) -> Result<Arc<dyn SpeechEngine>> {
        let slot = s.engine.lock().unwrap_or_else(|e| e.into_inner());
        if let Some(e) = slot.as_ref() {
            return Ok(Arc::clone(e));
        }
        #[cfg(feature = "whisper")]
        {
            let mut slot = slot;
            let engine: Arc<dyn SpeechEngine> =
                Arc::new(super::whisper::Whisper::open(&s.model_path).ok_or_else(|| {
                    Error::InvalidArgument("the speech model did not load".into())
                })?);
            *slot = Some(Arc::clone(&engine));
            Ok(engine)
        }
        #[cfg(not(feature = "whisper"))]
        {
            Err(Error::NotFound(
                "on-device transcription is not part of this build".into(),
            ))
        }
    }

    /// The live text after the last pass; never waits for one.
    pub fn live_transcript(&self) -> Option<LiveText> {
        let s = self.live_session()?;
        let mut text = s.last.lock().unwrap_or_else(|e| e.into_inner()).clone();
        text.heard_ms = s.audio.lock().unwrap_or_else(|e| e.into_inner()).heard_ms();
        Some(text)
    }

    /// Low battery (under 20% and not charging) or heat: pauses live
    /// passes until cleared.
    pub fn set_live_low_power(&self, low: bool) {
        if let Some(s) = self.live_session() {
            s.low_power.store(low, Ordering::SeqCst);
        }
    }

    /// Ends the live transcript when the recording stops and gives its
    /// last text, without waiting for a pass that is running (that pass
    /// is thrown away). The recording's own job makes the stored
    /// transcript.
    pub fn stop_live_transcript(&self) -> Option<LiveText> {
        let s = self
            .speech
            .live
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .take()?;
        let audio = s.audio.lock().unwrap_or_else(|e| e.into_inner());
        Some(match s.state.try_lock() {
            Ok(mut state) => state.finish(&audio),
            Err(_) => {
                let mut last = s.last.lock().unwrap_or_else(|e| e.into_inner()).clone();
                last.stable = [last.stable, std::mem::take(&mut last.tentative)]
                    .join(" ")
                    .trim()
                    .to_owned();
                last.heard_ms = audio.heard_ms();
                last
            }
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::speech::engine::{EngineInfo, EngineSegment};
    use crate::speech::transcript::Piece;

    /// Speech at 440 Hz with a level the detector takes for speech.
    fn tone_at(ms: u64, rate: u32) -> Vec<f32> {
        (0..(ms * u64::from(rate) / 1000))
            .map(|i| (i as f32 * 440.0 * std::f32::consts::TAU / rate as f32).sin() * 0.3)
            .collect()
    }

    fn tone(ms: u64) -> Vec<f32> {
        tone_at(ms, RATE)
    }

    /// An engine that "hears" a script: word `i` is spoken at `i * 500` ms
    /// of the recording. It reports the words whose time lies in the
    /// window, except the last `unsure` ones, which it gets wrong.
    struct Script {
        words: Vec<&'static str>,
        /// Where the window starts, set by the test before each pass.
        start: Mutex<u64>,
        unsure: usize,
    }

    impl SpeechEngine for Script {
        fn info(&self) -> EngineInfo {
            EngineInfo {
                id: "script".into(),
                version: "1".into(),
            }
        }

        fn transcribe(
            &self,
            samples: &[f32],
            _: &SpeechRequest<'_>,
        ) -> std::result::Result<Vec<EngineSegment>, String> {
            let start = *self.start.lock().unwrap();
            let end = start + ms_of(samples.len());
            let heard: Vec<(usize, u64)> = (0..self.words.len())
                .map(|i| (i, i as u64 * 500))
                .filter(|(_, at)| *at >= start && *at + 400 <= end)
                .collect();
            let n = heard.len();
            let pieces = heard
                .into_iter()
                .enumerate()
                .map(|(k, (i, at))| Piece {
                    text: if k + self.unsure >= n {
                        format!(" {}x", self.words[i])
                    } else {
                        format!(" {}", self.words[i])
                    },
                    from_ms: at - start,
                    to_ms: at - start + 400,
                    p: 0.9,
                })
                .collect();
            Ok(vec![EngineSegment {
                from_ms: 0,
                to_ms: end - start,
                lang: "en".into(),
                pieces,
                avg_logprob: -0.2,
                no_speech: 0.0,
                approximate: false,
            }])
        }
    }

    fn request(path: &std::path::Path) -> SpeechRequest<'_> {
        SpeechRequest {
            lang: Some("en"),
            prompt: "",
            translate: false,
            threads: 4,
            model_path: path,
        }
    }

    #[test]
    fn resamples_without_seams() {
        let mut r = Resampler::new(48_000);
        let input: Vec<f32> = (0..4800).map(|i| i as f32).collect();
        let mut whole = Vec::new();
        r.push(&input, &mut whole);
        let mut r = Resampler::new(48_000);
        let mut parts = Vec::new();
        for c in input.chunks(333) {
            r.push(c, &mut parts);
        }
        assert_eq!(whole.len(), 1600);
        assert_eq!(parts.len(), whole.len());
        for (a, b) in whole.iter().zip(&parts) {
            assert!((a - b).abs() < 1e-3, "{a} {b}");
        }
        // Every third input sample, a straight line stays straight.
        assert!((whole[10] - 30.0).abs() < 1e-3);
        let mut up = Vec::new();
        Resampler::new(8_000).push(&[0.0, 1.0, 2.0, 3.0], &mut up);
        assert_eq!(up.len(), 6);
        assert!((up[1] - 0.5).abs() < 1e-6);
        let mut same = Vec::new();
        Resampler::new(RATE).push(&[0.25; 10], &mut same);
        assert_eq!(same, vec![0.25; 10]);
    }

    #[test]
    fn waits_for_three_seconds_of_audio() {
        let mut audio = LiveAudio::new(RATE);
        let t = LiveTranscriber::new();
        audio.push(&tone(2_900), RATE);
        assert!(!t.due(&audio));
        audio.push(&tone(200), RATE);
        assert!(t.due(&audio));
    }

    /// Feeds 3-second chunks and runs a pass after each, the way the
    /// worker does.
    fn run(engine: &Script, total_ms: u64) -> (LiveTranscriber, LiveAudio, Vec<LiveText>) {
        let path = std::path::PathBuf::from("m");
        let mut audio = LiveAudio::new(48_000);
        let mut t = LiveTranscriber::new();
        let mut seen = Vec::new();
        let mut fed = 0;
        while fed < total_ms {
            let chunk = STEP_MS.min(total_ms - fed);
            // At 48 kHz in small blocks, like a microphone tap.
            for b in tone_at(chunk, 48_000).chunks(480) {
                audio.push(b, 48_000);
            }
            fed += chunk;
            *engine.start.lock().unwrap() = t.window_start(audio.heard_ms());
            if t.step(&mut audio, engine, &request(&path), false).unwrap() {
                seen.push(t.text(&audio));
            }
        }
        (t, audio, seen)
    }

    #[test]
    fn agreed_words_become_stable_and_the_rest_stays_tentative() {
        let script = Script {
            words: "the nucleus contains the dna and the membrane keeps the cell together"
                .split(' ')
                .collect(),
            start: Mutex::new(0),
            unsure: 1,
        };
        let (mut t, audio, seen) = run(&script, 6_000);
        assert!(!seen.is_empty());
        let last = seen.last().unwrap();
        // The first pass is all tentative; the second agrees on its start.
        assert_eq!(seen[0].stable, "");
        assert!(seen[0].tentative.starts_with("the nucleus"));
        assert!(last.stable.starts_with("the nucleus contains"), "{last:?}");
        assert!(last.tentative.ends_with('x'), "unsure word stays tentative");
        // Stable words keep their times since the start of the recording.
        assert_eq!(last.words[1].text, "nucleus");
        assert_eq!(last.words[1].at_ms, 500);
        let end = t.finish(&audio);
        assert_eq!(end.tentative, "");
        assert!(end.stable.len() >= last.stable.len());
        assert_eq!(end.heard_ms, 6_000);
    }

    #[test]
    fn long_speech_moves_the_window_and_never_repeats_words() {
        let words: Vec<&'static str> = (0..60)
            .map(|i| &*Box::leak(format!("w{i}").into_boxed_str()))
            .collect();
        let script = Script {
            words: words.clone(),
            start: Mutex::new(0),
            unsure: 1,
        };
        let (mut t, audio, _) = run(&script, 30_000);
        // The buffer never holds much more than a window.
        assert!(ms_of(audio.samples.len()) <= WINDOW_MS + STEP_MS);
        let end = t.finish(&audio);
        let got: Vec<&str> = end.stable.split(' ').collect();
        // In order, no word twice.
        let mut seen = std::collections::HashSet::new();
        for g in &got {
            assert!(seen.insert(g.trim_end_matches('x')), "{g} twice in {got:?}");
        }
        assert!(got.len() >= 50, "{got:?}");
        assert_eq!(got[0], "w0");
    }

    #[test]
    fn silence_makes_the_text_stable_without_a_pass() {
        struct Never;
        impl SpeechEngine for Never {
            fn info(&self) -> EngineInfo {
                EngineInfo {
                    id: "never".into(),
                    version: "1".into(),
                }
            }
            fn transcribe(
                &self,
                _: &[f32],
                _: &SpeechRequest<'_>,
            ) -> std::result::Result<Vec<EngineSegment>, String> {
                Err("called on silence".into())
            }
        }
        let mut audio = LiveAudio::new(RATE);
        let mut t = LiveTranscriber::new();
        t.tentative = vec![Word {
            text: "hello".into(),
            at_ms: 0,
            conf: 0.9,
        }];
        audio.push(&vec![0.0; samples_of(4_000)], RATE);
        let path = std::path::PathBuf::from("m");
        assert!(t.step(&mut audio, &Never, &request(&path), false).unwrap());
        let text = t.text(&audio);
        assert_eq!(text.stable, "hello");
        assert_eq!(text.tentative, "");
        assert!(audio.samples.len() < samples_of(1_000));
    }

    #[test]
    fn low_power_pauses_and_keeps_memory_small() {
        let mut audio = LiveAudio::new(RATE);
        let mut t = LiveTranscriber::new();
        audio.push(&tone(25_000), RATE);
        t.pause(&mut audio);
        assert!(t.text(&audio).paused);
        assert!(ms_of(audio.samples.len()) <= WINDOW_MS);
        assert_eq!(audio.heard_ms(), 25_000);
        let path = std::path::PathBuf::from("m");
        let script = Script {
            words: vec!["a"],
            start: Mutex::new(0),
            unsure: 0,
        };
        assert!(!t.step(&mut audio, &script, &request(&path), true).unwrap());
        t.resume();
        assert!(!t.text(&audio).paused);
    }

    #[test]
    fn broken_characters_never_show() {
        struct Broken;
        impl SpeechEngine for Broken {
            fn info(&self) -> EngineInfo {
                EngineInfo {
                    id: "broken".into(),
                    version: "1".into(),
                }
            }
            fn transcribe(
                &self,
                _: &[f32],
                _: &SpeechRequest<'_>,
            ) -> std::result::Result<Vec<EngineSegment>, String> {
                let piece = |text: &str, at: u64| Piece {
                    text: text.into(),
                    from_ms: at,
                    to_ms: at + 300,
                    p: 0.9,
                };
                Ok(vec![EngineSegment {
                    from_ms: 0,
                    to_ms: 3_000,
                    lang: "en".into(),
                    pieces: vec![
                        piece(" \u{FFFD}\u{FFFD}", 0),
                        piece(" Good", 500),
                        piece(" morning", 1_000),
                    ],
                    avg_logprob: -0.2,
                    no_speech: 0.0,
                    approximate: false,
                }])
            }
        }
        let mut audio = LiveAudio::new(RATE);
        audio.push(&tone(3_000), RATE);
        let mut t = LiveTranscriber::new();
        let path = std::path::PathBuf::from("m");
        assert!(t.step(&mut audio, &Broken, &request(&path), false).unwrap());
        assert_eq!(t.text(&audio).tentative, "Good morning");
    }

    #[test]
    fn new_words_are_aligned_to_the_stable_end_by_text() {
        let w = |t: &str, at: u64| Word {
            text: t.into(),
            at_ms: at,
            conf: 1.0,
        };
        let stable = vec![w("the", 0), w("cell", 500), w("membrane.", 1000)];
        // Heard again from "cell", with other times and case.
        let again = [w("Cell", 900), w("membrane", 1700), w("keeps", 2000)];
        assert_eq!(align(&stable, &again), 2);
        // A single short common word is no proof; times decide, and a
        // repeat of the last stable word is dropped.
        let short = [w("the", 300), w("membrane", 1100)];
        assert_eq!(align(&[w("the", 0)], &short), 1);
        assert_eq!(align(&stable[..1], &[w("the", 0), w("x", 100)]), 1);
        // Nothing in common: the words after the last stable time, with
        // slack for late times, less a repeat of the last stable word.
        assert_eq!(align(&stable, &[w("old", 800), w("new", 1200)]), 0);
        let late = vec![w("x", 0), w("alpha", 10_000)];
        assert_eq!(
            align(&late, &[w("old", 7_000), w("Alpha", 9_000), w("b", 9_500)]),
            2
        );
        assert_eq!(align(&late, &[w("old", 7_000), w("new", 9_000)]), 1);
        assert_eq!(align(&[], &again), 0);
    }

    #[test]
    fn library_session_without_engine_build_or_model() {
        let dir = tempfile::tempdir().unwrap();
        let lib = Library::open(dir.path()).unwrap();
        // Nothing happens without a session.
        lib.push_live_audio(&[0.0; 160], RATE);
        assert_eq!(lib.step_live_transcript(None).unwrap(), None);
        assert!(lib.live_transcript().is_none());
        assert!(lib.stop_live_transcript().is_none());
        // No model (and, without `whisper`, no engine): refused.
        assert!(lib.start_live_transcript("auto", 48_000).is_err());
    }

    #[test]
    fn library_session_with_an_engine_from_the_test() {
        let dir = tempfile::tempdir().unwrap();
        let lib = Library::open(dir.path()).unwrap();
        let session = LiveSession::new(RATE, Some("en".into()), "m".into());
        *lib.speech.live.lock().unwrap() = Some(Arc::new(session));
        let script = Script {
            words: vec![
                "one", "two", "three", "four", "five", "six", "seven", "eight",
            ],
            start: Mutex::new(0),
            unsure: 0,
        };
        lib.push_live_audio(&tone(3_000), RATE);
        let first = lib.step_live_transcript(Some(&script)).unwrap().unwrap();
        assert_eq!(first.tentative, "one two three four five six");
        assert_eq!(lib.step_live_transcript(Some(&script)).unwrap(), None);
        lib.set_live_low_power(true);
        lib.push_live_audio(&tone(3_000), RATE);
        assert!(
            lib.step_live_transcript(Some(&script))
                .unwrap()
                .unwrap()
                .paused
        );
        lib.set_live_low_power(false);
        let next = lib.step_live_transcript(Some(&script)).unwrap().unwrap();
        assert!(!next.paused);
        assert!(next.stable.starts_with("one two three"), "{next:?}");
        let end = lib.stop_live_transcript().unwrap();
        assert_eq!(end.tentative, "");
        assert_eq!(end.heard_ms, 6_000);
        assert!(lib.live_transcript().is_none());
    }

    /// With whisper.cpp: `INKSTEAD_TEST_WHISPER_MODEL` (a ggml model, e.g.
    /// tiny.en) and `INKSTEAD_TEST_SPEECH_WAV` (16 kHz mono 16-bit WAV).
    /// Feeds the audio in one-second blocks as 48 kHz and prints the text.
    #[cfg(feature = "whisper")]
    #[test]
    #[ignore = "needs INKSTEAD_TEST_WHISPER_MODEL and INKSTEAD_TEST_SPEECH_WAV"]
    fn real_whisper_live() {
        let model = std::path::PathBuf::from(std::env::var("INKSTEAD_TEST_WHISPER_MODEL").unwrap());
        let wav = std::fs::read(std::env::var("INKSTEAD_TEST_SPEECH_WAV").unwrap()).unwrap();
        let data = wav.windows(4).position(|w| w == b"data").unwrap() + 8;
        let samples: Vec<f32> = wav[data..]
            .chunks_exact(2)
            .map(|b| f32::from(i16::from_le_bytes([b[0], b[1]])) / 32768.0)
            .collect();
        let engine = crate::speech::whisper::Whisper::open(&model).unwrap();
        let mut audio = LiveAudio::new(48_000);
        let mut t = LiveTranscriber::new();
        let req = SpeechRequest {
            lang: Some("en"),
            prompt: "",
            translate: false,
            threads: 2,
            model_path: &model,
        };
        for block in samples.chunks(RATE as usize) {
            let up: Vec<f32> = block.iter().flat_map(|s| [*s, *s, *s]).collect();
            audio.push(&up, 48_000);
            let started = std::time::Instant::now();
            if t.step(&mut audio, &engine, &req, false).unwrap() {
                let text = t.text(&audio);
                eprintln!(
                    "{:>6} ms ({:?}) stable: {:?} | tentative: {:?}",
                    text.heard_ms,
                    started.elapsed(),
                    text.stable,
                    text.tentative
                );
            }
        }
        t.step(&mut audio, &engine, &req, true).unwrap();
        let end = t.finish(&audio);
        eprintln!("final: {}", end.stable);
        assert!(end.stable.to_lowercase().contains("nucleus"));
    }
}
