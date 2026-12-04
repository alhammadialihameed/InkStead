// SPDX-License-Identifier: GPL-3.0-or-later

//! `p-<ULID>.text.json` and `<file>.ocr.json`.

use std::io::ErrorKind;
use std::path::{Path, PathBuf};

use serde::{Deserialize, Serialize};

use super::EngineInfo;
use crate::error::{Error, IoContext, Result};
use crate::ids::PageId;
use crate::ink::Stroke;
use crate::util::write_if_changed;

pub const TEXT_FORMAT: &str = "inkstead-text/1";
pub const OCR_FORMAT: &str = "inkstead-ocr/1";
/// Added to a file's name for its OCR result.
pub const OCR_SUFFIX: &str = ".ocr.json";
/// Added to a page id for its handwriting result.
pub const TEXT_SUFFIX: &str = ".text.json";

fn is_empty<T>(v: &[T]) -> bool {
    v.is_empty()
}

/// A recognized word.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Word {
    pub text: String,
    #[serde(default, skip_serializing_if = "is_empty")]
    pub alt: Vec<String>,
    pub conf: f64,
    pub bbox: [f64; 4],
    #[serde(default)]
    pub line: u32,
    /// Stroke ids; empty in OCR results.
    #[serde(default, skip_serializing_if = "is_empty")]
    pub strokes: Vec<String>,
}

impl Word {
    pub fn low_confidence(&self) -> bool {
        self.conf < super::LOW_CONFIDENCE
    }

    pub(crate) fn round(&mut self) {
        self.conf = (self.conf.clamp(0.0, 1.0) * 100.0).round() / 100.0;
        self.bbox = self.bbox.map(|v| (v * 100.0).round() / 100.0);
    }
}

/// Words joined into lines, in reading order.
fn plain_text(words: &[Word]) -> String {
    let mut out = String::new();
    let mut line = None;
    for w in words {
        match line {
            None => {}
            Some(l) if l == w.line => out.push(' '),
            Some(_) => out.push('\n'),
        }
        out.push_str(&w.text);
        line = Some(w.line);
    }
    out
}

/// The handwriting of one page or selection.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct TextFile {
    pub format: String,
    pub engine: String,
    pub engine_version: String,
    pub lang: Vec<String>,
    pub ink_hash: String,
    pub words: Vec<Word>,
    /// Words corrected by hand ("Correct" under "Read as"), by their
    /// strokes. Kept when the page is recognized again and applied to the
    /// word with the same strokes, so a correction lasts until that ink
    /// changes.
    #[serde(default, skip_serializing_if = "is_empty")]
    pub fixes: Vec<Fix>,
}

/// A word corrected by hand.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Fix {
    /// The word's stroke ids, sorted.
    pub strokes: Vec<String>,
    pub text: String,
}

impl TextFile {
    pub fn new(engine: &EngineInfo, lang: &[String], ink_hash: String) -> Self {
        TextFile {
            format: TEXT_FORMAT.into(),
            engine: engine.id.clone(),
            engine_version: engine.version.clone(),
            lang: lang.to_vec(),
            ink_hash,
            words: Vec::new(),
            fixes: Vec::new(),
        }
    }

    /// Puts the corrected words in place of what was recognized.
    pub fn apply_fixes(&mut self) {
        for fix in &self.fixes {
            for w in &mut self.words {
                let mut ids = w.strokes.clone();
                ids.sort();
                if !ids.is_empty() && ids == fix.strokes {
                    w.text = fix.text.clone();
                    w.alt.clear();
                    w.conf = 1.0;
                }
            }
        }
    }

    /// Corrects the word written with `strokes`. An empty `text` takes the
    /// correction off. Returns false when no word has those strokes.
    pub fn correct(&mut self, strokes: &[String], text: &str) -> bool {
        let mut ids = strokes.to_vec();
        ids.sort();
        ids.dedup();
        let known = self.words.iter().any(|w| {
            let mut w_ids = w.strokes.clone();
            w_ids.sort();
            w_ids == ids
        });
        if ids.is_empty() || !known {
            return false;
        }
        self.fixes.retain(|f| f.strokes != ids);
        let text = text.trim();
        if !text.is_empty() {
            self.fixes.push(Fix {
                strokes: ids,
                text: text.to_owned(),
            });
        }
        self.apply_fixes();
        true
    }

    pub fn plain_text(&self) -> String {
        plain_text(&self.words)
    }

    pub fn to_json(&self) -> String {
        let mut s = serde_json::to_string_pretty(self).expect("text file serializes");
        s.push('\n');
        s
    }
}

/// `Name.ink/p-<ULID>.text.json`.
pub fn text_path(notebook_dir: &Path, page: &PageId) -> PathBuf {
    notebook_dir.join(format!("{}{TEXT_SUFFIX}", page.as_str()))
}

fn read_json<T: for<'de> Deserialize<'de>>(path: &Path, format: &str) -> Result<Option<T>> {
    let bytes = match crate::vault::files::read(path) {
        Ok(b) => b,
        Err(e) if e.kind() == ErrorKind::NotFound => return Ok(None),
        Err(e) => return Err(e).at(path),
    };
    let value: serde_json::Value =
        serde_json::from_slice(&bytes).map_err(|source| Error::Json {
            path: path.to_owned(),
            source,
        })?;
    // A file in another format, newer or not ours, is treated as absent:
    // it is derived and will be recomputed.
    if value.get("format").and_then(|f| f.as_str()) != Some(format) {
        return Ok(None);
    }
    serde_json::from_value(value)
        .map(Some)
        .map_err(|source| Error::Json {
            path: path.to_owned(),
            source,
        })
}

pub fn read_text(path: &Path) -> Result<Option<TextFile>> {
    read_json(path, TEXT_FORMAT)
}

/// Writes `file` when it changed. Returns whether it wrote.
/// Corrections stored in the file before are kept and applied, so a new
/// recognition result does not undo them.
pub fn write_text(path: &Path, file: &TextFile) -> Result<bool> {
    let mut file = file.clone();
    if file.fixes.is_empty()
        && let Ok(Some(old)) = read_text(path)
    {
        file.fixes = old.fixes;
    }
    file.apply_fixes();
    let json = file.to_json();
    if let Some(log) = crate::vault::files::log_for(path)
        && let Some(page) = path
            .file_name()
            .and_then(|name| name.to_str())
            .and_then(|name| name.strip_suffix(TEXT_SUFFIX))
            .and_then(|id| PageId::parse(id).ok())
    {
        let doc = crate::doc::page::page_doc_id(&page);
        return log
            .write_document_file(&doc, path, json.as_bytes())
            .map(|(_, changed)| changed);
    }
    write_if_changed(path, json.as_bytes())
}

/// The ink hash of `strokes`, as described in the format.
pub fn ink_hash(strokes: &[&Stroke]) -> String {
    let mut sorted: Vec<&&Stroke> = strokes.iter().collect();
    sorted.sort_by(|a, b| a.id.as_str().cmp(b.id.as_str()));
    let mut h = blake3::Hasher::new();
    for s in sorted {
        h.update(s.id.as_str().as_bytes());
        h.update(&[0]);
        if let Some(m) = s.transform {
            for v in m {
                h.update(&v.to_le_bytes());
            }
        }
        for p in &s.points {
            h.update(&p.x.to_le_bytes());
            h.update(&p.y.to_le_bytes());
        }
    }
    h.finalize().to_hex().to_string()
}

/// Whether `file` still describes `strokes` (the whole page).
pub fn is_current(file: &TextFile, strokes: &[Stroke], ignore_marks: bool) -> bool {
    let kept: Vec<&Stroke> = strokes
        .iter()
        .filter(|s| super::recognizable(s, ignore_marks))
        .collect();
    file.ink_hash == ink_hash(&kept)
}

/// The text of one page of a PDF or of an image.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct OcrPage {
    pub page: u32,
    /// `pt` or `px`.
    pub unit: String,
    pub width: f64,
    pub height: f64,
    pub image_hash: String,
    /// Only when it differs from the file's engine.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub engine: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub engine_version: Option<String>,
    pub words: Vec<Word>,
}

impl OcrPage {
    pub fn plain_text(&self) -> String {
        plain_text(&self.words)
    }

    /// Mean confidence, or 0 without words. Pages with a low mean are
    /// probably handwritten and get the handwriting route.
    pub fn mean_confidence(&self) -> f64 {
        if self.words.is_empty() {
            return 0.0;
        }
        self.words.iter().map(|w| w.conf).sum::<f64>() / self.words.len() as f64
    }
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct OcrFile {
    pub format: String,
    pub engine: String,
    pub engine_version: String,
    pub lang: Vec<String>,
    pub pages: Vec<OcrPage>,
}

impl OcrFile {
    pub fn new(engine: &EngineInfo, lang: &[String]) -> Self {
        OcrFile {
            format: OCR_FORMAT.into(),
            engine: engine.id.clone(),
            engine_version: engine.version.clone(),
            lang: lang.to_vec(),
            pages: Vec::new(),
        }
    }

    pub fn page(&self, index: u32) -> Option<&OcrPage> {
        self.pages
            .binary_search_by_key(&index, |p| p.page)
            .ok()
            .map(|i| &self.pages[i])
    }

    /// Adds or replaces a page recognized by `engine`.
    pub fn put(&mut self, mut page: OcrPage, engine: &EngineInfo) {
        if engine.id == self.engine && engine.version == self.engine_version {
            page.engine = None;
            page.engine_version = None;
        } else {
            page.engine = Some(engine.id.clone());
            page.engine_version = Some(engine.version.clone());
        }
        match self.pages.binary_search_by_key(&page.page, |p| p.page) {
            Ok(i) => self.pages[i] = page,
            Err(i) => self.pages.insert(i, page),
        }
    }

    pub fn to_json(&self) -> String {
        let mut s = serde_json::to_string_pretty(self).expect("ocr file serializes");
        s.push('\n');
        s
    }
}

/// `Chapter3.pdf` → `Chapter3.pdf.ocr.json`.
pub fn ocr_path(file: &Path) -> PathBuf {
    let mut name = file.file_name().unwrap_or_default().to_os_string();
    name.push(OCR_SUFFIX);
    file.with_file_name(name)
}

pub fn read_ocr(path: &Path) -> Result<Option<OcrFile>> {
    read_json(path, OCR_FORMAT)
}

pub fn write_ocr(path: &Path, file: &OcrFile) -> Result<bool> {
    write_if_changed(path, file.to_json().as_bytes())
}
