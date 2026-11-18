// SPDX-License-Identifier: GPL-3.0-or-later

//! Handwriting to text and OCR (AUD-12, AUD-13). Core Vision Kit answers
//! with a promise, so recognition runs in two steps here: the core
//! prepares the engine's input (`prepareSelection`, `prepareForSearch`),
//! the app runs `textRecognition.recognizeText` on it and hands the words
//! back to `finish`. OCR works the same way with `finishOcrPage`.

use std::collections::BTreeSet;
use std::path::PathBuf;

use inkstead_core as core;
use inkstead_core::recognize::{self as rec, files, ocr};
use napi_derive_ohos::napi;
use napi_ohos::Result;
use napi_ohos::bindgen_prelude::Buffer;

use crate::ink::{InkNotebook, InkPage, Rect, invalid, lock};
use crate::{InkLibrary, to_js_error};

#[napi(string_enum = "lowercase")]
#[derive(Clone, Copy, PartialEq, Eq)]
pub enum RecognizerInput {
    /// A gray picture (Core Vision Kit).
    Image,
    /// Stroke points with timing.
    Ink,
}

impl From<RecognizerInput> for rec::InputKind {
    fn from(i: RecognizerInput) -> Self {
        match i {
            RecognizerInput::Image => rec::InputKind::Image,
            RecognizerInput::Ink => rec::InputKind::Ink,
        }
    }
}

/// The engine that read the input; written to the result files.
#[napi(object)]
pub struct RecognizerInfo {
    /// For example `harmony-vision`.
    pub id: String,
    pub version: String,
}

/// A point of a stroke: pt on the page, Unix milliseconds.
#[napi(object)]
pub struct RecognizerPoint {
    pub x: f64,
    pub y: f64,
    pub t_ms: i64,
}

#[napi(object)]
pub struct RecognizerTrace {
    pub points: Vec<RecognizerPoint>,
}

/// A word as the engine reports it.
///
/// - `rect`: image pixels (top left origin) for an image, pt for ink;
///   absent when the engine reports no boxes.
/// - `line`: line number, when the engine groups words into lines.
#[napi(object)]
pub struct RecognizerWord {
    pub text: String,
    pub alt: Vec<String>,
    pub conf: f64,
    pub rect: Option<Rect>,
    pub line: Option<u32>,
}

fn engine_words(words: Vec<RecognizerWord>) -> Vec<rec::EngineWord> {
    words
        .into_iter()
        .map(|w| rec::EngineWord {
            text: w.text,
            alt: w.alt,
            conf: w.conf,
            bbox: w.rect.map(|r| [r.x, r.y, r.x + r.width, r.y + r.height]),
            line: w.line,
        })
        .collect()
}

/// Recognition settings: languages (BCP 47, in order of preference),
/// "Ignore highlighter and shapes when recognizing" and the text before
/// the selection.
#[napi(object)]
pub struct RecognizeSettings {
    pub langs: Vec<String>,
    pub ignore_marks: bool,
    pub context: Option<String>,
}

impl RecognizeSettings {
    fn options(&self) -> rec::RecognizeOptions {
        rec::RecognizeOptions {
            langs: self.langs.clone(),
            ignore_marks: self.ignore_marks,
            context: self.context.clone(),
        }
    }
}

/// A recognized word: `rect` in pt on the page (or in the file's unit for
/// OCR), `strokes` the stroke ids (empty for OCR), `lowConfidence` shown
/// underlined in the preview.
#[napi(object)]
pub struct RecognizedWord {
    pub text: String,
    pub alt: Vec<String>,
    pub conf: f64,
    pub low_confidence: bool,
    pub rect: Rect,
    pub line: u32,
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
                x: b[0],
                y: b[1],
                width: b[2] - b[0],
                height: b[3] - b[1],
            },
            line: w.line,
            strokes: w.strokes.clone(),
        }
    }
}

/// The text of a selection or page: `text` has lines joined by newlines
/// and words by spaces, in reading order; `looksLikeMath` offers math
/// recognition instead; `current` is false when the page changed since.
#[napi(object)]
pub struct RecognizedText {
    pub engine: String,
    pub engine_version: String,
    pub langs: Vec<String>,
    pub words: Vec<RecognizedWord>,
    pub text: String,
    pub looks_like_math: bool,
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

/// Input prepared for the engine. Give the engine `image()` (8-bit gray,
/// `imageWidth` by `imageHeight`) or `traces()`, then call `finish` with
/// its words. When `isEmpty`, there is nothing to recognize: call
/// `finish` with no words.
#[napi]
pub struct TextRecognition {
    prepared: rec::Prepared,
    /// Where to store the result, for background recognition.
    store: Option<(PathBuf, core::PageId)>,
}

#[napi]
impl TextRecognition {
    #[napi(getter)]
    pub fn is_empty(&self) -> bool {
        self.prepared.is_empty()
    }

    #[napi(getter)]
    pub fn image_width(&self) -> u32 {
        self.prepared.image().map_or(0, |i| i.width)
    }

    #[napi(getter)]
    pub fn image_height(&self) -> u32 {
        self.prepared.image().map_or(0, |i| i.height)
    }

    #[napi]
    pub fn image(&self) -> Option<Buffer> {
        self.prepared.image().map(|i| i.pixels.clone().into())
    }

    #[napi]
    pub fn traces(&self) -> Vec<RecognizerTrace> {
        traces_of(self.prepared.traces())
    }

    /// How many times to ask the engine: one, unless ink is written over
    /// earlier ink (#248). Read pass `n` from `passImage(n)` or
    /// `passTraces(n)` and give every pass's words to `finishPasses`.
    #[napi(getter)]
    pub fn passes(&self) -> u32 {
        u32::try_from(self.prepared.passes()).unwrap_or(1)
    }

    #[napi]
    pub fn pass_image_width(&self, n: u32) -> u32 {
        self.prepared.pass_image(n as usize).map_or(0, |i| i.width)
    }

    #[napi]
    pub fn pass_image_height(&self, n: u32) -> u32 {
        self.prepared.pass_image(n as usize).map_or(0, |i| i.height)
    }

    #[napi]
    pub fn pass_image(&self, n: u32) -> Option<Buffer> {
        self.prepared
            .pass_image(n as usize)
            .map(|i| i.pixels.clone().into())
    }

    #[napi]
    pub fn pass_traces(&self, n: u32) -> Vec<RecognizerTrace> {
        traces_of(self.prepared.pass_traces(n as usize))
    }

    /// The result from each pass's words, in pass order; each pass keeps
    /// its own lines. For background recognition it is also stored.
    #[napi]
    pub fn finish_passes(
        &self,
        engine: RecognizerInfo,
        words: Vec<Vec<RecognizerWord>>,
    ) -> Result<RecognizedText> {
        let info = self.info(engine);
        let found = words.into_iter().map(engine_words).collect();
        let file = self.prepared.finish_passes(&info, found);
        self.store(&file)?;
        Ok(text_of(&file, true))
    }

    /// The result from the engine's words. For background recognition it
    /// is also stored next to the page.
    #[napi]
    pub fn finish(
        &self,
        engine: RecognizerInfo,
        words: Vec<RecognizerWord>,
    ) -> Result<RecognizedText> {
        let info = self.info(engine);
        let file = self.prepared.finish(&info, engine_words(words));
        self.store(&file)?;
        Ok(text_of(&file, true))
    }
}

impl TextRecognition {
    fn info(&self, engine: RecognizerInfo) -> rec::EngineInfo {
        rec::EngineInfo {
            id: engine.id,
            version: engine.version,
            input: if self.prepared.image().is_some() {
                rec::InputKind::Image
            } else {
                rec::InputKind::Ink
            },
        }
    }

    fn store(&self, file: &files::TextFile) -> Result<()> {
        if let Some((dir, page)) = &self.store {
            files::write_text(&files::text_path(dir, page), file).map_err(to_js_error)?;
        }
        Ok(())
    }
}

fn traces_of(traces: &[rec::InkTrace]) -> Vec<RecognizerTrace> {
    traces
        .iter()
        .map(|t| RecognizerTrace {
            points: t
                .points
                .iter()
                .map(|&(x, y, t_ms)| RecognizerPoint { x, y, t_ms })
                .collect(),
        })
        .collect()
}

fn notebook_dir(page: &InkPage) -> Result<PathBuf> {
    page.notebook
        .as_ref()
        .map(|b| lock(b).dir())
        .ok_or_else(|| invalid("a handwriting block has no notebook page text"))
}

#[napi]
impl InkPage {
    /// "To text" on a lasso selection of the strokes `ids`. Nothing is
    /// stored.
    #[napi]
    pub fn prepare_selection(
        &self,
        ids: Vec<String>,
        input: RecognizerInput,
        settings: RecognizeSettings,
    ) -> TextRecognition {
        let wanted: BTreeSet<String> = ids.into_iter().collect();
        let strokes: Vec<core::ink::Stroke> = lock(&self.editor)
            .page()
            .strokes()
            .into_iter()
            .filter(|s| wanted.contains(s.id.as_str()))
            .collect();
        TextRecognition {
            prepared: rec::Prepared::new(&strokes, input.into(), &settings.options()),
            store: None,
        }
    }

    /// Background recognition for search, 5 seconds after writing stops.
    /// `null` when the stored result is still current.
    #[napi]
    pub fn prepare_for_search(
        &self,
        input: RecognizerInput,
        settings: RecognizeSettings,
    ) -> Result<Option<TextRecognition>> {
        let dir = notebook_dir(self)?;
        let strokes = lock(&self.editor).page().strokes();
        let stored = files::read_text(&files::text_path(&dir, &self.id)).map_err(to_js_error)?;
        if stored.is_some_and(|f| files::is_current(&f, &strokes, settings.ignore_marks)) {
            return Ok(None);
        }
        Ok(Some(TextRecognition {
            prepared: rec::Prepared::new(&strokes, input.into(), &settings.options()),
            store: Some((dir, self.id.clone())),
        }))
    }

    /// The stored result for this page ("Show recognized text"), or `null`
    /// when the page was never recognized.
    #[napi]
    pub fn recognized_text(&self, ignore_marks: bool) -> Result<Option<RecognizedText>> {
        let dir = notebook_dir(self)?;
        let Some(file) =
            files::read_text(&files::text_path(&dir, &self.id)).map_err(to_js_error)?
        else {
            return Ok(None);
        };
        let strokes = lock(&self.editor).page().strokes();
        let current = files::is_current(&file, &strokes, ignore_marks);
        Ok(Some(text_of(&file, current)))
    }

    /// "Correct" under "Read as": stores `text` for the word written with
    /// `strokes`; an empty `text` takes the correction off. `None` when the
    /// page was never recognized or no word has those strokes.
    #[napi]
    pub fn correct_recognized_word(
        &self,
        strokes: Vec<String>,
        text: String,
    ) -> Result<Option<RecognizedText>> {
        let dir = notebook_dir(self)?;
        let path = files::text_path(&dir, &self.id);
        let Some(mut file) = files::read_text(&path).map_err(to_js_error)? else {
            return Ok(None);
        };
        if !file.correct(&strokes, &text) {
            return Ok(None);
        }
        files::write_text(&path, &file).map_err(to_js_error)?;
        let current = files::is_current(&file, &lock(&self.editor).page().strokes(), true);
        Ok(Some(text_of(&file, current)))
    }
}

#[napi]
impl InkNotebook {
    /// Pages whose recognized text is missing or stale.
    #[napi]
    pub fn pages_to_recognize(&self, ignore_marks: bool) -> Result<Vec<String>> {
        let book = lock(&self.inner);
        Ok(rec::pages_to_recognize(&book, ignore_marks)
            .map_err(to_js_error)?
            .into_iter()
            .map(|p| p.as_str().to_owned())
            .collect())
    }
}

/// OCR text of one page: `page` from 0 (0 for an image); `handwritten`
/// offers the handwriting route.
#[napi(object)]
pub struct OcrPageText {
    pub page: u32,
    pub engine: String,
    pub words: Vec<RecognizedWord>,
    pub text: String,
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

/// The page that was recognized: item `path` of the PDF or image (an
/// image in a notebook is `Name.ink/assets/<file>`), `page` from 0, the
/// page size in `unit` (`pt` for a PDF page, `px` for an image), and the
/// gray picture given to the engine.
#[napi(object)]
pub struct OcrInput {
    pub path: String,
    pub page: u32,
    pub unit: String,
    pub width: f64,
    pub height: f64,
    pub image_width: u32,
    pub image_height: u32,
}

#[napi(object)]
pub struct OcrProgress {
    pub done: u32,
    pub total: u32,
}

#[napi]
impl InkLibrary {
    /// Stores the words Core Vision Kit found on a page rendered as an
    /// 8-bit gray picture (`pixels`), with boxes in image pixels, in
    /// `<file>.ocr.json`.
    #[napi]
    pub fn finish_ocr_page(
        &self,
        input: OcrInput,
        pixels: Buffer,
        engine: RecognizerInfo,
        words: Vec<RecognizerWord>,
        langs: Vec<String>,
    ) -> Result<OcrPageText> {
        if input.unit != "pt" && input.unit != "px" {
            return Err(invalid("unit is pt or px"));
        }
        let image = rec::GrayImage {
            width: input.image_width,
            height: input.image_height,
            pixels: pixels.to_vec(),
        };
        if image.pixels.len() != image.width as usize * image.height as usize {
            return Err(invalid("image size does not match its pixels"));
        }
        let frame = ocr::PageFrame {
            page: input.page,
            unit: input.unit,
            width: input.width,
            height: input.height,
        };
        let info = rec::EngineInfo {
            id: engine.id,
            version: engine.version,
            input: rec::InputKind::Image,
        };
        let file = core::paths::fs_path(self.inner.root(), &input.path);
        let page = ocr::page_from_words(&image, &frame, engine_words(words));
        let stored = ocr::store_page(&file, page, &info, &langs).map_err(to_js_error)?;
        let all = files::read_ocr(&files::ocr_path(&file))
            .map_err(to_js_error)?
            .ok_or_else(|| invalid("the OCR result was not stored"))?;
        Ok(ocr_page_of(&all, &stored))
    }

    /// Pages of the file still to recognize, open page first. `textLayer`
    /// lists the pages with their own text.
    #[napi]
    pub fn ocr_plan(
        &self,
        path: String,
        page_count: u32,
        open_page: u32,
        text_layer: Vec<u32>,
    ) -> Result<Vec<u32>> {
        let file = core::paths::fs_path(self.inner.root(), &path);
        let done = ocr::done_pages(&file).map_err(to_js_error)?;
        Ok(ocr::plan(
            page_count,
            open_page,
            &text_layer.into_iter().collect(),
            &done,
        ))
    }

    /// "Recognizing text: 12 of 40 pages".
    #[napi]
    pub fn ocr_progress(
        &self,
        path: String,
        page_count: u32,
        text_layer: Vec<u32>,
    ) -> Result<OcrProgress> {
        let file = core::paths::fs_path(self.inner.root(), &path);
        let p = ocr::progress(&file, page_count, &text_layer.into_iter().collect())
            .map_err(to_js_error)?;
        Ok(OcrProgress {
            done: p.done,
            total: p.total,
        })
    }

    /// The recognized text of one page of the file, if it was recognized.
    #[napi]
    pub fn ocr_text(&self, path: String, page: u32) -> Result<Option<OcrPageText>> {
        let file = core::paths::fs_path(self.inner.root(), &path);
        let Some(all) = files::read_ocr(&files::ocr_path(&file)).map_err(to_js_error)? else {
            return Ok(None);
        };
        Ok(all.page(page).map(|p| ocr_page_of(&all, p)))
    }
}
