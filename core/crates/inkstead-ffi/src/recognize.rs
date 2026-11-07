// SPDX-License-Identifier: GPL-3.0-or-later

//! Handwriting to text and OCR (AUD-12, AUD-13). The app supplies its
//! platform engine (Vision, ML Kit) as a `TextRecognizerAdapter`; the core
//! picks the engine, draws the strokes, maps the words back and keeps the
//! results.

use std::collections::BTreeSet;

use crate::ink::{InkNotebook, InkPage, Rect, invalid, lock};
use crate::{InkLibrary, InksteadError, core};
use core::recognize::{self as rec, files, ocr};

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum RecognizerInput {
    /// A gray picture (Vision, Core Vision Kit).
    Image,
    /// Stroke points with timing (ML Kit Digital Ink).
    Ink,
}

#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct RecognizerInfo {
    /// Written to the result files, for example `apple-vision`.
    pub id: String,
    pub version: String,
    pub input: RecognizerInput,
}

#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct RecognizerPoint {
    /// pt on the page.
    pub x: f64,
    pub y: f64,
    /// Unix milliseconds.
    pub t_ms: i64,
}

#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct RecognizerTrace {
    pub points: Vec<RecognizerPoint>,
}

/// A word as the engine reports it.
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct RecognizerWord {
    pub text: String,
    /// Other readings, best first.
    pub alt: Vec<String>,
    /// 0 to 1.
    pub conf: f64,
    /// In image pixels (top left origin) for an image, pt for ink; `None`
    /// when the engine reports no boxes.
    pub rect: Option<Rect>,
    /// Line number, when the engine groups words into lines.
    pub line: Option<u32>,
}

#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct RecognizerOutput {
    pub words: Vec<RecognizerWord>,
    /// Set when recognition failed (model missing, engine error).
    pub error: Option<String>,
}

/// The platform's text recognizer. Called off the main thread; may block
/// until the engine is done.
#[uniffi::export(callback_interface)]
pub trait TextRecognizerAdapter: Send + Sync {
    fn info(&self) -> RecognizerInfo;
    /// BCP 47 tags of the languages it can read.
    fn languages(&self) -> Vec<String>;
    /// Reads an 8-bit gray picture, row by row. Called for image engines.
    fn recognize_image(
        &self,
        width: u32,
        height: u32,
        pixels: Vec<u8>,
        langs: Vec<String>,
        context: Option<String>,
        printed: bool,
    ) -> RecognizerOutput;
    /// Reads strokes. Called for ink engines.
    fn recognize_ink(
        &self,
        traces: Vec<RecognizerTrace>,
        langs: Vec<String>,
        context: Option<String>,
    ) -> RecognizerOutput;
}

pub(crate) struct Adapter(pub(crate) Box<dyn TextRecognizerAdapter>);

impl rec::TextRecognizer for Adapter {
    fn info(&self) -> rec::EngineInfo {
        let i = self.0.info();
        rec::EngineInfo {
            id: i.id,
            version: i.version,
            input: match i.input {
                RecognizerInput::Image => rec::InputKind::Image,
                RecognizerInput::Ink => rec::InputKind::Ink,
            },
        }
    }

    fn languages(&self) -> Vec<String> {
        self.0.languages()
    }

    fn recognize(
        &self,
        input: rec::Input<'_>,
        request: &rec::Request<'_>,
    ) -> Result<Vec<rec::EngineWord>, String> {
        let langs = request.langs.to_vec();
        let context = request.context.map(str::to_owned);
        let out = match input {
            rec::Input::Image(img) => self.0.recognize_image(
                img.width,
                img.height,
                img.pixels.clone(),
                langs,
                context,
                request.printed,
            ),
            rec::Input::Ink(traces) => self.0.recognize_ink(
                traces
                    .iter()
                    .map(|t| RecognizerTrace {
                        points: t
                            .points
                            .iter()
                            .map(|&(x, y, t_ms)| RecognizerPoint { x, y, t_ms })
                            .collect(),
                    })
                    .collect(),
                langs,
                context,
            ),
        };
        if let Some(e) = out.error {
            return Err(e);
        }
        Ok(out
            .words
            .into_iter()
            .map(|w| rec::EngineWord {
                text: w.text,
                alt: w.alt,
                conf: w.conf,
                bbox: w.rect.map(|r| {
                    let (x, y) = (f64::from(r.x), f64::from(r.y));
                    [x, y, x + f64::from(r.width), y + f64::from(r.height)]
                }),
                line: w.line,
            })
            .collect())
    }
}

/// Recognition settings (AUD-12, AUD-13).
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct RecognizeSettings {
    /// BCP 47 tags, in order of preference.
    pub langs: Vec<String>,
    /// "Ignore highlighter and shapes when recognizing".
    pub ignore_marks: bool,
    /// "Engine: core engine only".
    pub core_only: bool,
    /// Text before the selection, for engines that use it.
    pub context: Option<String>,
}

impl RecognizeSettings {
    pub(crate) fn options(&self) -> rec::RecognizeOptions {
        rec::RecognizeOptions {
            langs: self.langs.clone(),
            ignore_marks: self.ignore_marks,
            context: self.context.clone(),
        }
    }
}

/// Picks the engine. The core engine is not built in yet (its model comes
/// with the model download of AUD-09), so only the platform engine can
/// answer for now.
pub(crate) fn engine<'a>(
    platform: &'a Adapter,
    settings: &RecognizeSettings,
) -> Result<&'a dyn rec::TextRecognizer, InksteadError> {
    let setting = if settings.core_only {
        rec::EngineSetting::CoreOnly
    } else {
        rec::EngineSetting::Automatic
    };
    rec::choose_engine(Some(platform), None, &settings.langs, setting).ok_or_else(|| {
        InksteadError::NotFound {
            detail: "no text recognizer for these languages".into(),
        }
    })
}

#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct RecognizedWord {
    pub text: String,
    pub alt: Vec<String>,
    pub conf: f64,
    /// Shown underlined in the preview.
    pub low_confidence: bool,
    /// pt on the page (or in the file's unit for OCR).
    pub rect: Rect,
    pub line: u32,
    /// Stroke ids; empty for OCR.
    pub strokes: Vec<String>,
}

impl From<&files::Word> for RecognizedWord {
    fn from(w: &files::Word) -> Self {
        let b = w.bbox;
        RecognizedWord {
            text: w.text.clone(),
            alt: w.alt.clone(),
            conf: w.conf,
            low_confidence: w.low_confidence(),
            rect: Rect {
                x: b[0] as f32,
                y: b[1] as f32,
                width: (b[2] - b[0]) as f32,
                height: (b[3] - b[1]) as f32,
            },
            line: w.line,
            strokes: w.strokes.clone(),
        }
    }
}

#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct RecognizedText {
    pub engine: String,
    pub engine_version: String,
    pub langs: Vec<String>,
    pub words: Vec<RecognizedWord>,
    /// Lines joined by newlines, words by spaces, in reading order.
    pub text: String,
    /// Offer math recognition (AUD-18) instead.
    pub looks_like_math: bool,
    /// False when the page changed since it was recognized.
    pub current: bool,
}

fn text_of(file: &files::TextFile, current: bool) -> RecognizedText {
    let text = file.plain_text();
    RecognizedText {
        engine: file.engine.clone(),
        engine_version: file.engine_version.clone(),
        langs: file.lang.clone(),
        words: file.words.iter().map(Into::into).collect(),
        looks_like_math: rec::looks_like_math(&text),
        text,
        current,
    }
}

fn notebook_dir(page: &InkPage) -> Result<std::path::PathBuf, InksteadError> {
    page.notebook
        .as_ref()
        .map(|b| lock(b).dir())
        .ok_or_else(|| invalid("a handwriting block has no notebook page text"))
}

#[uniffi::export]
impl InkPage {
    /// "To text" on a lasso selection: recognizes the strokes `ids`.
    /// Nothing is stored. Call off the main thread.
    pub fn recognize_selection(
        &self,
        ids: Vec<String>,
        platform: Box<dyn TextRecognizerAdapter>,
        settings: RecognizeSettings,
    ) -> Result<RecognizedText, InksteadError> {
        let wanted: BTreeSet<String> = ids.into_iter().collect();
        // Copied out so the page stays usable while the engine works.
        let strokes: Vec<core::ink::Stroke> = self
            .editor()
            .page()
            .strokes()
            .into_iter()
            .filter(|s| wanted.contains(s.id.as_str()))
            .collect();
        let platform = Adapter(platform);
        let engine = engine(&platform, &settings)?;
        let file = rec::recognize_strokes(&strokes, engine, &settings.options())?;
        Ok(text_of(&file, true))
    }

    /// Background recognition for search: recognizes the whole page and
    /// stores the result next to it, unless the stored one is current.
    /// Call off the main thread, 5 seconds after writing stops.
    pub fn recognize_for_search(
        &self,
        platform: Box<dyn TextRecognizerAdapter>,
        settings: RecognizeSettings,
    ) -> Result<RecognizedText, InksteadError> {
        let dir = notebook_dir(self)?;
        let strokes = self.editor().page().strokes();
        let platform = Adapter(platform);
        let engine = engine(&platform, &settings)?;
        let file = rec::recognize_page(&dir, &self.id, &strokes, engine, &settings.options())?;
        Ok(text_of(&file, true))
    }

    /// The stored result for this page ("Show recognized text"), or `None`
    /// when the page was never recognized.
    pub fn recognized_text(
        &self,
        ignore_marks: bool,
    ) -> Result<Option<RecognizedText>, InksteadError> {
        let dir = notebook_dir(self)?;
        let Some(file) = files::read_text(&files::text_path(&dir, &self.id))? else {
            return Ok(None);
        };
        let strokes = self.editor().page().strokes();
        let current = files::is_current(&file, &strokes, ignore_marks);
        Ok(Some(text_of(&file, current)))
    }

    /// "Correct" under "Read as": stores `text` for the word written with
    /// `strokes`, so search, tasks and every device read it from now on and
    /// a new recognition of the page keeps it. An empty `text` takes the
    /// correction off. Returns the stored result, or `None` when the page
    /// was never recognized or no word has those strokes.
    pub fn correct_recognized_word(
        &self,
        strokes: Vec<String>,
        text: String,
    ) -> Result<Option<RecognizedText>, InksteadError> {
        let dir = notebook_dir(self)?;
        let path = files::text_path(&dir, &self.id);
        let Some(mut file) = files::read_text(&path)? else {
            return Ok(None);
        };
        if !file.correct(&strokes, &text) {
            return Ok(None);
        }
        files::write_text(&path, &file)?;
        let current = files::is_current(&file, &self.editor().page().strokes(), true);
        Ok(Some(text_of(&file, current)))
    }
}

#[uniffi::export]
impl InkNotebook {
    /// Pages whose recognized text is missing or stale, for the background
    /// queue.
    pub fn pages_to_recognize(&self, ignore_marks: bool) -> Result<Vec<String>, InksteadError> {
        let book = lock(&self.inner);
        Ok(rec::pages_to_recognize(&book, ignore_marks)?
            .into_iter()
            .map(|p| p.as_str().to_owned())
            .collect())
    }
}

#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct OcrPageText {
    /// From 0; always 0 for an image.
    pub page: u32,
    pub engine: String,
    pub words: Vec<RecognizedWord>,
    pub text: String,
    /// Probably handwriting: offer the handwriting route.
    pub handwritten: bool,
}

fn ocr_page_of(file: &files::OcrFile, page: &files::OcrPage) -> OcrPageText {
    OcrPageText {
        page: page.page,
        engine: page.engine.clone().unwrap_or_else(|| file.engine.clone()),
        words: page.words.iter().map(Into::into).collect(),
        text: page.plain_text(),
        handwritten: !page.words.is_empty() && page.mean_confidence() < ocr::HANDWRITTEN_BELOW,
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Record)]
pub struct OcrProgress {
    pub done: u32,
    pub total: u32,
}

#[uniffi::export]
impl InkLibrary {
    /// OCR of one page of the PDF or image at item `path` (an image in a
    /// notebook is `Name.ink/assets/<file>`). The app renders the page as
    /// an 8-bit gray picture; `width` and `height` are the page size in
    /// `unit`, `pt` for a PDF page and `px` for an image. Stores the
    /// result in `<file>.ocr.json`. Call off the main thread.
    #[allow(clippy::too_many_arguments)]
    pub fn ocr_page(
        &self,
        path: String,
        page: u32,
        unit: String,
        width: f64,
        height: f64,
        image_width: u32,
        image_height: u32,
        pixels: Vec<u8>,
        platform: Box<dyn TextRecognizerAdapter>,
        settings: RecognizeSettings,
    ) -> Result<OcrPageText, InksteadError> {
        if unit != "pt" && unit != "px" {
            return Err(invalid("unit is pt or px"));
        }
        let file = core::paths::fs_path(self.inner.root(), &path);
        let image = rec::GrayImage {
            width: image_width,
            height: image_height,
            pixels,
        };
        let frame = ocr::PageFrame {
            page,
            unit,
            width,
            height,
        };
        let platform = Adapter(platform);
        let engine = engine(&platform, &settings)?;
        let stored = ocr::recognize_file_page(&file, &image, &frame, engine, &settings.langs)?;
        let all = files::read_ocr(&files::ocr_path(&file))?
            .ok_or_else(|| invalid("the OCR result was not stored"))?;
        Ok(ocr_page_of(&all, &stored))
    }

    /// Pages of the file still to recognize, open page first. `text_layer`
    /// lists the pages with their own text.
    pub fn ocr_plan(
        &self,
        path: String,
        page_count: u32,
        open_page: u32,
        text_layer: Vec<u32>,
    ) -> Result<Vec<u32>, InksteadError> {
        let file = core::paths::fs_path(self.inner.root(), &path);
        let done = ocr::done_pages(&file)?;
        Ok(ocr::plan(
            page_count,
            open_page,
            &text_layer.into_iter().collect(),
            &done,
        ))
    }

    /// "Recognizing text: 12 of 40 pages".
    pub fn ocr_progress(
        &self,
        path: String,
        page_count: u32,
        text_layer: Vec<u32>,
    ) -> Result<OcrProgress, InksteadError> {
        let file = core::paths::fs_path(self.inner.root(), &path);
        let p = ocr::progress(&file, page_count, &text_layer.into_iter().collect())?;
        Ok(OcrProgress {
            done: p.done,
            total: p.total,
        })
    }

    /// The recognized text of one page of the file, if it was recognized.
    pub fn ocr_text(&self, path: String, page: u32) -> Result<Option<OcrPageText>, InksteadError> {
        let file = core::paths::fs_path(self.inner.root(), &path);
        let Some(all) = files::read_ocr(&files::ocr_path(&file))? else {
            return Ok(None);
        };
        Ok(all.page(page).map(|p| ocr_page_of(&all, p)))
    }
}
