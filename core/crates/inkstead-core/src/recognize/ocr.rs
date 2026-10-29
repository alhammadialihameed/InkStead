// SPDX-License-Identifier: GPL-3.0-or-later

//! OCR of PDF pages and images (AUD-13). The app renders the page (it
//! already does to show it) and hands the core the gray image; the core runs
//! the engine, maps the words to page units and keeps them in `.ocr.json`.

use std::collections::BTreeSet;
use std::path::Path;

use super::files::{OcrFile, OcrPage, ocr_path, read_ocr, write_ocr};
use super::{
    EngineInfo, EngineWord, GrayImage, Input, InputKind, Request, TextRecognizer, Word, layout,
};
use crate::error::{Error, Result};

/// Below this mean confidence a page is probably handwritten and goes
/// through the handwriting route.
pub const HANDWRITTEN_BELOW: f64 = 0.5;

/// BLAKE3 of the size and pixels, as described in the format.
pub fn image_hash(image: &GrayImage) -> String {
    let mut h = blake3::Hasher::new();
    h.update(&image.width.to_le_bytes());
    h.update(&image.height.to_le_bytes());
    h.update(&image.pixels);
    h.finalize().to_hex().to_string()
}

/// Where the page sits: its index and its size in `unit` (`pt` for a PDF
/// page, `px` for an image).
#[derive(Clone, Debug, PartialEq)]
pub struct PageFrame {
    pub page: u32,
    pub unit: String,
    pub width: f64,
    pub height: f64,
}

/// Recognizes printed text in `image`, a rendering of the page in `frame`.
pub fn recognize_image(
    image: &GrayImage,
    frame: &PageFrame,
    engine: &dyn TextRecognizer,
    langs: &[String],
) -> Result<OcrPage> {
    let info = engine.info();
    if info.input != InputKind::Image {
        return Err(Error::InvalidArgument(format!(
            "recognizer {} does not read images",
            info.id
        )));
    }
    if image.width == 0
        || image.height == 0
        || image.pixels.len() != image.width as usize * image.height as usize
    {
        return Err(Error::InvalidArgument(
            "image size does not match its pixels".into(),
        ));
    }
    let request = Request {
        langs,
        context: None,
        printed: true,
    };
    let found = engine
        .recognize(Input::Image(image), &request)
        .map_err(|e| Error::InvalidArgument(format!("recognizer {}: {e}", info.id)))?;
    Ok(page_from_words(image, frame, found))
}

/// The page from the words an engine found in `image`, with boxes in image
/// pixels. For engines that answer later (a promise in ArkTS).
pub fn page_from_words(image: &GrayImage, frame: &PageFrame, found: Vec<EngineWord>) -> OcrPage {
    let keep_lines = !found.is_empty() && found.iter().all(|w| w.line.is_some());
    let (iw, ih) = (
        f64::from(image.width.max(1)),
        f64::from(image.height.max(1)),
    );
    let (sx, sy) = (frame.width / iw, frame.height / ih);
    let mut words: Vec<Word> = found
        .into_iter()
        .filter(|w| !w.text.trim().is_empty())
        .map(|w| {
            let b = w.bbox.unwrap_or([0.0, 0.0, iw, ih]);
            Word {
                text: w.text.trim().to_owned(),
                alt: w.alt,
                conf: w.conf,
                bbox: [b[0] * sx, b[1] * sy, b[2] * sx, b[3] * sy],
                line: w.line.unwrap_or(0),
                strokes: Vec::new(),
            }
        })
        .collect();
    layout::order(&mut words, keep_lines);
    OcrPage {
        page: frame.page,
        unit: frame.unit.clone(),
        width: frame.width,
        height: frame.height,
        image_hash: image_hash(image),
        engine: None,
        engine_version: None,
        words,
    }
}

/// Stores `page`, recognized by `engine`, in `file`'s `.ocr.json`. Returns
/// the page as stored.
pub fn store_page(
    file: &Path,
    page: OcrPage,
    engine: &EngineInfo,
    langs: &[String],
) -> Result<OcrPage> {
    let path = ocr_path(file);
    let mut ocr = read_ocr(&path)?.unwrap_or_else(|| OcrFile::new(engine, langs));
    let index = page.page;
    ocr.put(page, engine);
    write_ocr(&path, &ocr)?;
    ocr.page(index)
        .cloned()
        .ok_or_else(|| Error::InvalidArgument("the page was not stored".into()))
}

/// Recognizes one page of `file` (a PDF or an image) and stores it in the
/// file's `.ocr.json`. Returns the page as stored.
pub fn recognize_file_page(
    file: &Path,
    image: &GrayImage,
    frame: &PageFrame,
    engine: &dyn TextRecognizer,
    langs: &[String],
) -> Result<OcrPage> {
    let page = recognize_image(image, frame, engine, langs)?;
    store_page(file, page, &engine.info(), langs)
}

/// Pages of a `page_count`-page file still to recognize, in the order to
/// do them: the open page, the pages after it, then the pages before it.
/// Pages with their own text layer and pages already done are skipped.
pub fn plan(
    page_count: u32,
    open_page: u32,
    text_layer: &BTreeSet<u32>,
    done: &BTreeSet<u32>,
) -> Vec<u32> {
    let open = open_page.min(page_count.saturating_sub(1));
    (open..page_count)
        .chain(0..open)
        .filter(|p| !text_layer.contains(p) && !done.contains(p))
        .collect()
}

/// "Recognizing text: 12 of 40 pages".
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Progress {
    pub done: u32,
    pub total: u32,
}

/// Progress of OCR for `file`: pages without a text layer, and how many of
/// them are done.
pub fn progress(file: &Path, page_count: u32, text_layer: &BTreeSet<u32>) -> Result<Progress> {
    let ocr = read_ocr(&ocr_path(file))?;
    let wanted = (0..page_count).filter(|p| !text_layer.contains(p));
    let total = wanted.clone().count() as u32;
    let done = match ocr {
        Some(o) => wanted.filter(|p| o.page(*p).is_some()).count() as u32,
        None => 0,
    };
    Ok(Progress { done, total })
}

/// Pages already in `file`'s `.ocr.json`.
pub fn done_pages(file: &Path) -> Result<BTreeSet<u32>> {
    Ok(read_ocr(&ocr_path(file))?
        .map(|o| o.pages.iter().map(|p| p.page).collect())
        .unwrap_or_default())
}
