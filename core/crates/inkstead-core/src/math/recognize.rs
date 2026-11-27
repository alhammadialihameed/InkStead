// SPDX-License-Identifier: GPL-3.0-or-later

//! Math recognition (AUD-18 step 2) behind an adapter.
//!
//! The engine is an image-to-LaTeX model, downloaded on demand like the
//! speech models (AUD-09) and run in the core with tract (see
//! [`super::model`]). Without it a lasso selection is read by the text
//! recognizer (AUD-12) and the words are turned into LaTeX by our own
//! parser; that handles single-line formulas such as `3/4 + 2^5` or
//! `x^2 - 4 = 0`, not stacked fractions or roots drawn as such. Another
//! engine plugs in through [`MathRecognizer`] without changing the apps.

use super::{MathSettings, normalize_latex};
use crate::error::{Error, Result};
use crate::ink::Stroke;
use crate::recognize::{self as rec, EngineInfo, GrayImage, RecognizeOptions, TextRecognizer};

/// One reading of a formula.
#[derive(Clone, Debug, PartialEq)]
pub struct MathCandidate {
    pub latex: String,
    /// 0 to 1.
    pub conf: f64,
}

/// An image-to-LaTeX engine. Called off the main thread.
pub trait MathRecognizer: Send + Sync {
    fn info(&self) -> EngineInfo;
    /// Readings of the formula in `image` (black on white, 8-bit gray).
    fn recognize(&self, image: &GrayImage) -> std::result::Result<Vec<MathCandidate>, String>;
}

/// The core's own math engine: the downloaded model (see
/// [`super::model`]), when one is installed and loads.
pub fn core_engine() -> Option<std::sync::Arc<super::model::MathModel>> {
    super::model::installed_engine().ok().flatten()
}

/// Whether handwritten formulas can be read by a math engine, rather than
/// through the text recognizer: a math model is installed.
pub fn math_engine_available() -> bool {
    super::model::installed()
}

/// What "Math" on a lasso selection found.
#[derive(Clone, Debug, PartialEq)]
pub struct MathRecognition {
    /// The best guess first, then up to two alternatives.
    pub candidates: Vec<MathCandidate>,
    /// The engine that read the strokes.
    pub engine: String,
    /// Read through the text recognizer because no math engine is
    /// available.
    pub from_text: bool,
}

/// Up to this many readings.
const MAX_CANDIDATES: usize = 3;

/// LaTeX for recognized text, when it reads as a formula.
pub fn latex_from_text(text: &str, settings: &MathSettings) -> Option<String> {
    let line = text.lines().map(str::trim).collect::<Vec<_>>().join(" ");
    normalize_latex(&line, settings).ok()
}

/// Readings of a formula from text recognition: the best words, then the
/// words with one engine alternative swapped in.
pub fn candidates_from_text(file: &rec::TextFile, settings: &MathSettings) -> Vec<MathCandidate> {
    let words: Vec<&str> = file.words.iter().map(|w| w.text.as_str()).collect();
    if words.is_empty() {
        return Vec::new();
    }
    let conf = file.words.iter().map(|w| w.conf).sum::<f64>() / file.words.len() as f64;
    let mut texts = vec![words.join(" ")];
    // #171: the reader can join a handwritten "a x b" into "ax b"; the split reading is offered next.
    for (i, w) in words.iter().enumerate() {
        if let Some(split) = split_times(w, i + 1 < words.len(), i > 0) {
            let mut v: Vec<String> = words.iter().map(|s| (*s).to_string()).collect();
            v[i] = split;
            texts.push(v.join(" "));
        }
    }
    for (i, w) in file.words.iter().enumerate() {
        for alt in w.alt.iter().take(2) {
            let mut v = words.clone();
            v[i] = alt.as_str();
            texts.push(v.join(" "));
        }
    }
    let mut out: Vec<MathCandidate> = Vec::new();
    for (n, t) in texts.iter().enumerate() {
        if out.len() >= MAX_CANDIDATES {
            break;
        }
        if let Some(latex) = latex_from_text(t, settings)
            && !out.iter().any(|c| c.latex == latex)
        {
            // Alternatives are less likely than the best reading.
            let c = if n == 0 { conf } else { conf * 0.8 };
            out.push(MathCandidate {
                latex,
                conf: (c * 100.0).round() / 100.0,
            });
        }
    }
    if out.is_empty() {
        // Unreadable as a formula: still show the best guess.
        out.push(MathCandidate {
            latex: texts[0].clone(),
            conf: 0.0,
        });
    }
    out
}

/// A two-letter word that may be an operand and a times sign read as one: "ax" before another word reads "a x",
/// "xb" after one reads "x b". The x itself, and anything longer, stays as it is.
fn split_times(word: &str, has_next: bool, has_prev: bool) -> Option<String> {
    let chars: Vec<char> = word.chars().collect();
    if chars.len() != 2 {
        return None;
    }
    let operand = |c: char| c.is_alphanumeric() && c != 'x' && c != 'X';
    if has_next && operand(chars[0]) && chars[1] == 'x' {
        return Some(format!("{} x", chars[0]));
    }
    if has_prev && chars[0] == 'x' && operand(chars[1]) {
        return Some(format!("x {}", chars[1]));
    }
    None
}

/// Reads the formula in `strokes` (a lasso selection): with `math` when
/// given, else with the core math engine, else through `text`.
pub fn recognize_math(
    strokes: &[Stroke],
    math: Option<&dyn MathRecognizer>,
    text: Option<&dyn TextRecognizer>,
    options: &RecognizeOptions,
    settings: &MathSettings,
) -> Result<MathRecognition> {
    let own = if math.is_none() { core_engine() } else { None };
    if let Some(engine) = math.or(own.as_deref().map(|m| m as &dyn MathRecognizer)) {
        let kept: Vec<&Stroke> = strokes
            .iter()
            .filter(|s| rec::recognizable(s, options.ignore_marks))
            .collect();
        let info = engine.info();
        let Some(raster) = rec::raster::rasterize(&kept) else {
            return Ok(MathRecognition {
                candidates: Vec::new(),
                engine: info.id,
                from_text: false,
            });
        };
        let mut candidates = engine
            .recognize(&raster.image)
            .map_err(|e| Error::InvalidArgument(format!("recognizer {}: {e}", info.id)))?;
        candidates.sort_by(|a, b| b.conf.total_cmp(&a.conf));
        candidates.truncate(MAX_CANDIDATES);
        return Ok(MathRecognition {
            candidates,
            engine: info.id,
            from_text: false,
        });
    }
    let Some(text) = text else {
        return Err(Error::NotFound("no math recognition engine".into()));
    };
    let file = rec::recognize_strokes(strokes, text, options)?;
    Ok(MathRecognition {
        candidates: candidates_from_text(&file, settings),
        engine: file.engine,
        from_text: true,
    })
}
