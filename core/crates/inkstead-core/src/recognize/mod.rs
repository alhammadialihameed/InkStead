// SPDX-License-Identifier: GPL-3.0-or-later

//! Handwriting to text (AUD-12) and OCR (AUD-13).
//!
//! The recognizers themselves are adapters: Apple Vision, ML Kit and Core
//! Vision Kit come in from the apps, and the core engine (PaddleOCR) plugs
//! in the same way. The core decides which one to use, draws the strokes
//! for image engines, maps the words back to the page and its strokes, puts
//! them in reading order and keeps the results next to the page
//! (`docs/formats/recognition-format.md`).

pub mod files;
pub mod layout;
pub mod ocr;
pub mod raster;

#[cfg(test)]
mod tests;

use crate::error::{Error, Result};
use crate::ink::{Stroke, Tool};

pub use files::{OcrFile, OcrPage, TextFile, Word};

/// Words under this confidence are shown underlined in the preview.
pub const LOW_CONFIDENCE: f64 = 0.6;

/// What a recognizer reads.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum InputKind {
    /// A picture of the strokes or of a page (Vision, Core Vision Kit,
    /// PaddleOCR).
    Image,
    /// The stroke points with their timing (ML Kit Digital Ink).
    Ink,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct EngineInfo {
    /// Written to the result files as `engine`, for example `apple-vision`.
    pub id: String,
    pub version: String,
    pub input: InputKind,
}

/// An 8-bit gray image, row by row, no padding.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct GrayImage {
    pub width: u32,
    pub height: u32,
    pub pixels: Vec<u8>,
}

/// One stroke as an ink engine gets it: points in pt on the page, with the
/// time in Unix milliseconds.
#[derive(Clone, Debug, PartialEq)]
pub struct InkTrace {
    pub points: Vec<(f64, f64, i64)>,
}

#[derive(Clone, Copy, Debug)]
pub enum Input<'a> {
    Image(&'a GrayImage),
    Ink(&'a [InkTrace]),
}

/// What the recognizer is asked.
#[derive(Clone, Copy, Debug)]
pub struct Request<'a> {
    /// BCP 47 tags, in order of preference.
    pub langs: &'a [String],
    /// Text before the selection, for engines that use it to pick words.
    pub context: Option<&'a str>,
    /// Printed text (OCR) rather than handwriting.
    pub printed: bool,
}

/// A word as an engine reports it.
#[derive(Clone, Debug, PartialEq)]
pub struct EngineWord {
    pub text: String,
    pub alt: Vec<String>,
    pub conf: f64,
    /// In the input's coordinates: pixels for an image, pt for ink. `None`
    /// when the engine reports no boxes (ML Kit Digital Ink).
    pub bbox: Option<[f64; 4]>,
    /// Line number, when the engine groups words into lines.
    pub line: Option<u32>,
}

/// A text recognizer. Implemented by the platform adapters and the core
/// engine. Called off the main thread.
pub trait TextRecognizer: Send + Sync {
    fn info(&self) -> EngineInfo;
    /// BCP 47 tags of the languages it can read.
    fn languages(&self) -> Vec<String>;
    fn recognize(&self, input: Input<'_>, request: &Request<'_>)
    -> Result<Vec<EngineWord>, String>;
}

/// The "Engine" setting.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum EngineSetting {
    /// The platform engine when it covers the languages, otherwise the core
    /// engine.
    #[default]
    Automatic,
    /// Only the core engine, for the same result on every platform.
    CoreOnly,
}

fn primary(tag: &str) -> String {
    tag.split(['-', '_'])
        .next()
        .unwrap_or_default()
        .to_ascii_lowercase()
}

/// Whether an engine that reads `supported` covers every language in
/// `wanted`. Only the primary language subtag counts: `nl-NL` covers `nl`.
pub fn covers(supported: &[String], wanted: &[String]) -> bool {
    let have: Vec<String> = supported.iter().map(|t| primary(t)).collect();
    wanted.iter().all(|w| have.contains(&primary(w)))
}

/// Picks the engine for `langs`. Without a core engine (its model is not
/// downloaded yet) the platform engine is used even when it does not cover
/// every language; with neither, `None`.
pub fn choose_engine<'a>(
    platform: Option<&'a dyn TextRecognizer>,
    core: Option<&'a dyn TextRecognizer>,
    langs: &[String],
    setting: EngineSetting,
) -> Option<&'a dyn TextRecognizer> {
    match setting {
        EngineSetting::CoreOnly => core,
        EngineSetting::Automatic => match platform {
            Some(p) if covers(&p.languages(), langs) => Some(p),
            _ => core.or(platform),
        },
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct RecognizeOptions {
    /// BCP 47 tags, in order of preference.
    pub langs: Vec<String>,
    /// Leave out highlighter, tape and shapes ("Ignore highlighter and
    /// shapes when recognizing", on by default).
    pub ignore_marks: bool,
    /// Text before the selection.
    pub context: Option<String>,
}

impl Default for RecognizeOptions {
    fn default() -> Self {
        RecognizeOptions {
            langs: vec!["nl".into(), "en".into(), "ar".into()],
            ignore_marks: true,
            context: None,
        }
    }
}

/// Whether a stroke is handed to the recognizer.
pub fn recognizable(stroke: &Stroke, ignore_marks: bool) -> bool {
    if stroke.points.is_empty() {
        return false;
    }
    !ignore_marks
        || !(matches!(stroke.style.tool, Tool::Highlighter | Tool::Tape)
            || stroke.shape().is_some())
}

/// Recognizes `strokes` (a lasso selection or a whole page) with `engine`.
/// Strokes the options leave out are skipped; the result's `inkHash` covers
/// the strokes that were read.
pub fn recognize_strokes(
    strokes: &[Stroke],
    engine: &dyn TextRecognizer,
    options: &RecognizeOptions,
) -> Result<TextFile> {
    let kept: Vec<&Stroke> = strokes
        .iter()
        .filter(|s| recognizable(s, options.ignore_marks))
        .collect();
    let info = engine.info();
    let mut file = TextFile::new(&info, &options.langs, files::ink_hash(&kept));
    if kept.is_empty() {
        return Ok(file);
    }
    let request = Request {
        langs: &options.langs,
        context: options.context.as_deref(),
        printed: false,
    };
    let fail = |e: String| Error::InvalidArgument(format!("recognizer {}: {e}", info.id));
    let (words, keep_lines) = match info.input {
        InputKind::Image => {
            let Some(raster) = raster::rasterize(&kept) else {
                return Ok(file);
            };
            let mut words = engine
                .recognize(Input::Image(&raster.image), &request)
                .map_err(fail)?;
            // Lines are found in the picture, where tilted writing has been
            // turned level; on the page its boxes would step down.
            if words.iter().all(|w| w.line.is_none() && w.bbox.is_some()) {
                let boxes: Vec<[f64; 4]> = words.iter().filter_map(|w| w.bbox).collect();
                for (w, n) in words.iter_mut().zip(layout::line_numbers(&boxes)) {
                    w.line = Some(n);
                }
            }
            for w in &mut words {
                w.bbox = w.bbox.map(|b| raster.page_box(b));
            }
            let keep = words.iter().all(|w| w.line.is_some());
            (words, keep)
        }
        InputKind::Ink => {
            let traces: Vec<InkTrace> = kept.iter().map(|s| trace(s)).collect();
            let words = engine
                .recognize(Input::Ink(&traces), &request)
                .map_err(fail)?;
            let keep = !words.is_empty() && words.iter().all(|w| w.line.is_some());
            (words, keep)
        }
    };
    file.words = layout::place(words, &kept, keep_lines);
    Ok(file)
}

fn trace(stroke: &Stroke) -> InkTrace {
    InkTrace {
        points: stroke
            .points
            .iter()
            .map(|p| {
                let (x, y) = (p.x_pt(), p.y_pt());
                let (x, y) = match stroke.transform {
                    Some([a, b, c, d, e, f]) => (a * x + c * y + e, b * x + d * y + f),
                    None => (x, y),
                };
                (x, y, stroke.created + i64::from(p.t))
            })
            .collect(),
    }
}

/// Whether recognized text looks like a formula, so the app offers math
/// recognition (AUD-18) instead: an equals sign, fractions or exponents,
/// and mostly digits, letters standing for variables and operators.
pub fn looks_like_math(text: &str) -> bool {
    const OPS: &str = "=+-−×÷*/^√∫∑∏πθ<>≤≥()[]";
    let chars: Vec<char> = text.chars().filter(|c| !c.is_whitespace()).collect();
    if chars.len() < 3
        || !chars
            .iter()
            .any(|c| matches!(c, '=' | '^' | '/' | '÷' | '√' | '∫'))
    {
        return false;
    }
    let mathy = chars
        .iter()
        .filter(|c| c.is_ascii_digit() || OPS.contains(**c))
        .count();
    // Single letters between operators are variables; words are prose.
    let longest_word = text
        .split(|c: char| !c.is_alphabetic())
        .map(|w| w.chars().count())
        .max()
        .unwrap_or(0);
    mathy * 2 >= chars.len() && longest_word <= 3
}

/// Recognizes a whole page in the background and stores the result next to
/// it, unless the stored result is still current. Returns the result.
pub fn recognize_page(
    notebook_dir: &std::path::Path,
    page: &crate::ids::PageId,
    strokes: &[Stroke],
    engine: &dyn TextRecognizer,
    options: &RecognizeOptions,
) -> Result<TextFile> {
    let path = files::text_path(notebook_dir, page);
    if let Some(old) = files::read_text(&path)?
        && files::is_current(&old, strokes, options.ignore_marks)
    {
        return Ok(old);
    }
    let file = recognize_strokes(strokes, engine, options)?;
    files::write_text(&path, &file)?;
    Ok(file)
}

/// Pages of `notebook` whose stored result is missing or stale. Pages
/// without anything to recognize and without a stored result are skipped.
pub fn pages_to_recognize(
    notebook: &crate::Notebook,
    ignore_marks: bool,
) -> Result<Vec<crate::ids::PageId>> {
    let dir = notebook.dir();
    let mut out = Vec::new();
    for id in notebook.page_ids() {
        let strokes = notebook.open_page(&id)?.strokes();
        let stored = files::read_text(&files::text_path(&dir, &id))?;
        let wanted = strokes.iter().any(|s| recognizable(s, ignore_marks));
        let stale = match stored {
            Some(f) => !files::is_current(&f, &strokes, ignore_marks),
            None => wanted,
        };
        if stale {
            out.push(id);
        }
    }
    Ok(out)
}
