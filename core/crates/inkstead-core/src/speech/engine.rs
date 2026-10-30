// SPDX-License-Identifier: GPL-3.0-or-later

//! The speech engines behind transcription (AUD-08) and speaker
//! recognition (AUD-10), as adapters. whisper.cpp is built into the core
//! with the `whisper` feature (`whisper.rs`); an app can also hand in an
//! engine of its own through the bindings. The core decides what goes to
//! the engine, joins and checks what comes back and keeps the result.

use std::io::Write as _;

use super::transcript::Piece;

/// Who made a transcript, for the `NOTE` line and the settings screen.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct EngineInfo {
    /// `whisper.cpp`, or what an app's adapter reports.
    pub id: String,
    pub version: String,
}

/// What a speech engine is asked for one piece of audio.
#[derive(Clone, Debug)]
pub struct SpeechRequest<'a> {
    /// A Whisper language code, or `None` to detect it.
    pub lang: Option<&'a str>,
    /// Words from the note (title, tags, headings), to help with names
    /// and jargon (Whisper's initial prompt).
    pub prompt: &'a str,
    /// Whisper's "translate to English".
    pub translate: bool,
    /// CPU threads, at least 1.
    pub threads: u32,
    /// The model file in the app's model folder.
    pub model_path: &'a std::path::Path,
}

/// A segment as an engine reports it, times relative to the piece.
#[derive(Clone, Debug, PartialEq)]
pub struct EngineSegment {
    pub from_ms: u64,
    pub to_ms: u64,
    /// Language detected for the piece (`nl`, `ar`, ...), empty when not
    /// known.
    pub lang: String,
    /// The text pieces with their times. An engine without word times
    /// passes one piece for the whole segment.
    pub pieces: Vec<Piece>,
    /// Average log probability of the tokens; 0 when not known.
    pub avg_logprob: f32,
    /// Probability that the segment is no speech at all, 0 to 1.
    pub no_speech: f32,
    /// The engine gave no word times: spread them evenly.
    pub approximate: bool,
}

/// A speech-to-text engine. Called off the main thread, one piece of at
/// most 30 seconds at a time.
pub trait SpeechEngine: Send + Sync {
    fn info(&self) -> EngineInfo;
    /// Transcribes `samples` (16 kHz mono, -1 to 1).
    fn transcribe(
        &self,
        samples: &[f32],
        request: &SpeechRequest<'_>,
    ) -> Result<Vec<EngineSegment>, String>;
}

/// A speaker turn from a diarizer, in ms of the whole recording.
pub use super::transcript::Turn;

/// Speaker diarization (sherpa-onnx in the spec, or an app's adapter).
pub trait SpeakerDiarizer: Send + Sync {
    /// The speaker turns of `samples` (16 kHz mono, -1 to 1). `speakers`
    /// is the number of speakers, 0 for automatic.
    fn diarize(&self, samples: &[f32], speakers: u32) -> Result<Vec<Turn>, String>;
}

/// zlib compression ratio of a text, as Whisper uses it to spot
/// repetition: long repeated phrases compress very well.
pub fn compression_ratio(text: &str) -> f64 {
    if text.is_empty() {
        return 0.0;
    }
    let mut z = flate2::write::ZlibEncoder::new(Vec::new(), flate2::Compression::default());
    if z.write_all(text.as_bytes()).is_err() {
        return 0.0;
    }
    match z.finish() {
        Ok(out) if !out.is_empty() => text.len() as f64 / out.len() as f64,
        _ => 0.0,
    }
}

/// Above this compression ratio a segment is a repetition loop.
pub const MAX_COMPRESSION_RATIO: f64 = 2.4;
/// Below this average log probability a segment is unreliable.
pub const MIN_AVG_LOGPROB: f32 = -1.0;

/// Why a segment is left out of the transcript, if it is: `repetition` or
/// `lowConfidence`. Segments that are probably no speech and unsure are
/// left out as `lowConfidence` too.
pub fn hallucination(text: &str, seg: &EngineSegment) -> Option<&'static str> {
    if compression_ratio(text) > MAX_COMPRESSION_RATIO {
        return Some("repetition");
    }
    if seg.avg_logprob != 0.0 && seg.avg_logprob < MIN_AVG_LOGPROB {
        return Some("lowConfidence");
    }
    if seg.no_speech > 0.6 && seg.avg_logprob < -0.5 {
        return Some("lowConfidence");
    }
    None
}

#[cfg(test)]
mod tests {
    use super::*;

    fn seg(logprob: f32) -> EngineSegment {
        EngineSegment {
            from_ms: 0,
            to_ms: 1000,
            lang: "en".into(),
            pieces: Vec::new(),
            avg_logprob: logprob,
            no_speech: 0.0,
            approximate: false,
        }
    }

    #[test]
    fn spots_repetition_and_doubt() {
        let normal = "The nucleus contains the DNA, and the membrane keeps the cell together.";
        assert!(compression_ratio(normal) < 2.0);
        assert_eq!(hallucination(normal, &seg(-0.3)), None);
        let loop_text = "Thank you. ".repeat(30);
        assert!(compression_ratio(&loop_text) > MAX_COMPRESSION_RATIO);
        assert_eq!(hallucination(&loop_text, &seg(-0.3)), Some("repetition"));
        assert_eq!(hallucination(normal, &seg(-1.4)), Some("lowConfidence"));
        assert_eq!(compression_ratio(""), 0.0);
    }
}
