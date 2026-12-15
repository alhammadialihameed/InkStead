// SPDX-License-Identifier: GPL-3.0-or-later

//! PDF reading through PDFium (DOC-01 to DOC-06, DOC-14, DOC-15).
//!
//! The core never changes a PDF: it reads pages, text, the outline and form
//! fields, renders pages and tiles for the Android viewer and thumbnails,
//! and writes exports to new files ([`export`]).
//!
//! PDFium is loaded at runtime (see [`engine`]). Builds without the
//! `pdfium` feature (HarmonyOS) keep the same API; every call that needs
//! PDFium returns an error there and the app uses its own PDF engine.

#[cfg(feature = "pdfium")]
pub(crate) mod engine;
#[cfg(feature = "pdfium")]
pub(crate) mod export;

use std::path::{Path, PathBuf};
#[cfg(feature = "pdfium")]
use std::sync::{Arc, Mutex};

use crate::error::{Error, Result};

/// Tells the core where the PDFium library is (iPad: inside the app's
/// `Frameworks` folder). Then PDFium is only loaded from there: when that
/// fails, every call that needs it returns an error that names the path.
/// Takes effect if PDFium is not loaded yet.
pub fn set_pdfium_library_path(path: Option<PathBuf>) {
    #[cfg(feature = "pdfium")]
    engine::set_library_path(path);
    #[cfg(not(feature = "pdfium"))]
    let _ = path;
}

/// True when this build can read PDFs itself (PDFium is built in and could
/// be loaded).
pub fn pdf_engine_available() -> bool {
    #[cfg(feature = "pdfium")]
    {
        engine::available()
    }
    #[cfg(not(feature = "pdfium"))]
    {
        false
    }
}

/// The PDFium library the core's own tests use: `INKSTEAD_PDFIUM`. Shipped
/// code never reads it, and the integration tests pass it themselves
/// (tests/common/pdfium.rs).
#[cfg(test)]
pub(crate) fn test_library() -> Option<PathBuf> {
    std::env::var_os("INKSTEAD_PDFIUM").map(PathBuf::from)
}

/// For a test that can't use PDFium: says it is skipped and why. With
/// `INKSTEAD_PDFIUM` set it fails instead.
#[cfg(test)]
pub(crate) fn skip_without_pdfium(why: &str) {
    if let Some(path) = test_library() {
        panic!(
            "INKSTEAD_PDFIUM is {}, but {why} (is the `pdfium` feature on?)",
            path.display()
        );
    }
    eprintln!(
        "SKIPPED: INKSTEAD_PDFIUM isn't set and {why}. Run core/scripts/fetch-pdfium.sh and \
         set it to the library."
    );
}

/// The error for builds and devices without PDFium.
#[cfg_attr(feature = "pdfium", allow(dead_code))]
pub(crate) fn no_engine() -> Error {
    Error::InvalidArgument("this build of Inkstead reads PDFs with the system PDF engine".into())
}

/// A rectangle in visible page points: `[x0, y0, x1, y1]`, origin top left.
pub(crate) type Box4 = [f64; 4];

/// One line of text with one box per character (`char`, not UTF-16 unit).
#[derive(Clone, Debug, PartialEq)]
pub(crate) struct Line {
    pub text: String,
    pub boxes: Vec<Box4>,
}

/// A search hit on one page.
#[derive(Clone, Debug, PartialEq)]
pub(crate) struct PdfHit {
    pub page: u32,
    pub rects: Vec<Box4>,
    pub snippet: String,
}

/// An outline entry.
#[derive(Clone, Debug, PartialEq)]
pub(crate) struct PdfOutline {
    pub title: String,
    pub level: u8,
    pub page: Option<u32>,
}

/// A form field widget.
#[derive(Clone, Debug, PartialEq)]
pub(crate) struct PdfField {
    pub name: String,
    pub kind: FieldType,
    pub rect: Box4,
    /// Text, `true`/`false` for checkboxes, the chosen export value for
    /// radio buttons (empty when none).
    pub value: String,
    /// For a radio button: this button's export value.
    pub export_value: String,
    pub read_only: bool,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[cfg_attr(not(feature = "pdfium"), allow(dead_code))]
pub(crate) enum FieldType {
    Text,
    Checkbox,
    Radio,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) struct Perms {
    pub copy: bool,
    pub modify: bool,
    pub annotate: bool,
}

/// An open PDF file.
pub(crate) struct PdfFile {
    #[cfg_attr(not(feature = "pdfium"), allow(dead_code))]
    path: PathBuf,
    #[cfg(feature = "pdfium")]
    inner: Mutex<Inner>,
}

#[cfg(feature = "pdfium")]
struct Inner {
    doc: engine::RawDoc,
    count: u32,
    sizes: Vec<Option<(f64, f64)>>,
    perms: engine::Permissions,
    /// Recently used pages' characters.
    chars: std::collections::VecDeque<(u32, Arc<Vec<engine::PageChar>>)>,
}

#[cfg(feature = "pdfium")]
const CHAR_CACHE: usize = 12;

impl PdfFile {
    /// Without PDFium the file is only checked to exist: annotations,
    /// ink and the Markdown file still work, with page sizes from the app
    /// (HarmonyOS reads PDFs with PDF Kit).
    #[cfg(not(feature = "pdfium"))]
    pub(crate) fn open(path: &Path) -> Result<PdfFile> {
        use crate::error::IoContext;
        std::fs::metadata(path).at(path)?;
        Ok(PdfFile {
            path: path.to_owned(),
        })
    }

    #[cfg(feature = "pdfium")]
    pub(crate) fn open(path: &Path) -> Result<PdfFile> {
        Self::open_with_password(path, None)
    }

    #[cfg(feature = "pdfium")]
    pub(crate) fn open_with_password(path: &Path, password: Option<&str>) -> Result<PdfFile> {
        // PDFium accepts a NUL-terminated string. Never truncate a credential.
        if password.is_some_and(|s| s.contains('\0')) {
            return Err(crate::Error::PdfPasswordIncorrect);
        }
        let engine = engine::Engine::get()?;
        let g = engine.lock();
        let doc = engine::RawDoc::open(&g, path, password)?;
        let count = doc.page_count(&g);
        let perms = doc.permissions(&g);
        Ok(PdfFile {
            path: path.to_owned(),
            inner: Mutex::new(Inner {
                doc,
                count,
                sizes: vec![None; count as usize],
                perms,
                chars: Default::default(),
            }),
        })
    }

    #[cfg(feature = "pdfium")]
    fn with<T>(&self, f: impl FnOnce(&engine::Guard<'_>, &mut Inner) -> Result<T>) -> Result<T> {
        let engine = engine::Engine::get()?;
        let g = engine.lock();
        let mut inner = self.inner.lock().unwrap_or_else(|e| e.into_inner());
        f(&g, &mut inner)
    }

    #[cfg(not(feature = "pdfium"))]
    pub(crate) fn page_count(&self) -> u32 {
        0
    }

    #[cfg(feature = "pdfium")]
    pub(crate) fn page_count(&self) -> u32 {
        self.inner.lock().unwrap_or_else(|e| e.into_inner()).count
    }

    #[cfg(not(feature = "pdfium"))]
    pub(crate) fn page_size(&self, _page: u32) -> Result<(f64, f64)> {
        Err(no_engine())
    }

    /// Visible size in points (crop box, after `/Rotate`).
    #[cfg(feature = "pdfium")]
    pub(crate) fn page_size(&self, page: u32) -> Result<(f64, f64)> {
        self.with(|g, inner| {
            if page >= inner.count {
                return Err(Error::NotFound(format!("page {page}")));
            }
            if let Some(size) = inner.sizes[page as usize] {
                return Ok(size);
            }
            // `FPDF_GetPageSizeByIndexF` ignores `/Rotate`; a loaded page
            // gives the visible size.
            let size = inner
                .doc
                .load_page(g, page, std::ptr::null_mut())?
                .visible_size();
            inner.sizes[page as usize] = Some(size);
            Ok(size)
        })
    }

    #[cfg(not(feature = "pdfium"))]
    pub(crate) fn permissions(&self) -> Perms {
        Perms {
            copy: true,
            modify: true,
            annotate: true,
        }
    }

    #[cfg(feature = "pdfium")]
    pub(crate) fn permissions(&self) -> Perms {
        let p = self.inner.lock().unwrap_or_else(|e| e.into_inner()).perms;
        Perms {
            copy: p.copy,
            modify: p.modify,
            annotate: p.annotate,
        }
    }

    #[cfg(not(feature = "pdfium"))]
    pub(crate) fn title(&self) -> String {
        String::new()
    }

    /// The `/Title` from the document information, trimmed.
    #[cfg(feature = "pdfium")]
    pub(crate) fn title(&self) -> String {
        self.with(|g, inner| Ok(inner.doc.meta(g, "Title").trim().to_owned()))
            .unwrap_or_default()
    }

    #[cfg(not(feature = "pdfium"))]
    pub(crate) fn is_rtl(&self) -> bool {
        false
    }

    #[cfg(feature = "pdfium")]
    pub(crate) fn is_rtl(&self) -> bool {
        self.with(|g, inner| Ok(inner.doc.is_rtl(g)))
            .unwrap_or(false)
    }

    #[cfg(not(feature = "pdfium"))]
    pub(crate) fn page_label(&self, _page: u32) -> String {
        String::new()
    }

    /// The page label (`/PageLabels`, "xii"), empty when there is none.
    #[cfg(feature = "pdfium")]
    pub(crate) fn page_label(&self, page: u32) -> String {
        self.with(|g, inner| Ok(inner.doc.page_label(g, page)))
            .unwrap_or_default()
    }

    #[cfg(not(feature = "pdfium"))]
    pub(crate) fn outline(&self) -> Result<Vec<PdfOutline>> {
        Err(no_engine())
    }

    /// The outline, depth first. Very large outlines are cut at 20,000
    /// entries.
    #[cfg(feature = "pdfium")]
    pub(crate) fn outline(&self) -> Result<Vec<PdfOutline>> {
        self.with(|g, inner| {
            let count = inner.count;
            Ok(inner
                .doc
                .outline(g, 20_000)
                .into_iter()
                .map(|o| PdfOutline {
                    title: o.title,
                    level: o.level,
                    page: o.page.filter(|p| *p < count),
                })
                .collect())
        })
    }

    #[cfg(feature = "pdfium")]
    fn chars(&self, page: u32) -> Result<Arc<Vec<engine::PageChar>>> {
        self.with(|g, inner| {
            if page >= inner.count {
                return Err(Error::NotFound(format!("page {page}")));
            }
            if let Some(pos) = inner.chars.iter().position(|(p, _)| *p == page) {
                let entry = inner.chars.remove(pos).expect("position is valid");
                let chars = Arc::clone(&entry.1);
                inner.chars.push_back(entry);
                return Ok(chars);
            }
            let raw = inner.doc.load_page(g, page, std::ptr::null_mut())?;
            let chars = Arc::new(raw.chars()?);
            drop(raw);
            inner.chars.push_back((page, Arc::clone(&chars)));
            while inner.chars.len() > CHAR_CACHE {
                inner.chars.pop_front();
            }
            Ok(chars)
        })
    }

    #[cfg(not(feature = "pdfium"))]
    pub(crate) fn lines(&self, _page: u32) -> Result<Vec<Line>> {
        Err(no_engine())
    }

    /// The page text as lines in reading order, with a box per character.
    #[cfg(feature = "pdfium")]
    pub(crate) fn lines(&self, page: u32) -> Result<Vec<Line>> {
        let chars = self.chars(page)?;
        Ok(lines_of(&chars))
    }

    /// The text inside `rect` (characters whose center is inside).
    pub(crate) fn text_in(&self, page: u32, rect: Box4) -> Result<String> {
        let lines = self.lines(page)?;
        let mut out: Vec<String> = Vec::new();
        for line in lines {
            let mut s = String::new();
            for (ch, b) in line.text.chars().zip(&line.boxes) {
                let (cx, cy) = ((b[0] + b[2]) / 2.0, (b[1] + b[3]) / 2.0);
                let generated = b[2] <= b[0];
                let inside = cx >= rect[0] && cx <= rect[2] && cy >= rect[1] && cy <= rect[3];
                if inside || (generated && !s.is_empty()) {
                    s.push(ch);
                }
            }
            let s = s.trim().to_owned();
            if !s.is_empty() {
                out.push(s);
            }
        }
        Ok(out.join("\n"))
    }

    #[cfg(not(feature = "pdfium"))]
    pub(crate) fn search(&self, _query: &str, _limit: usize) -> Result<Vec<PdfHit>> {
        Err(no_engine())
    }

    /// Hits for `query` (case and accents ignored, NFKC), in page order.
    #[cfg(feature = "pdfium")]
    pub(crate) fn search(&self, query: &str, limit: usize) -> Result<Vec<PdfHit>> {
        let needle = crate::text::fold(query.trim());
        if needle.is_empty() || limit == 0 {
            return Ok(Vec::new());
        }
        let mut out = Vec::new();
        for page in 0..self.page_count() {
            let chars = self.chars(page)?;
            search_page(page, &chars, &needle, limit - out.len(), &mut out);
            if out.len() >= limit {
                break;
            }
        }
        Ok(out)
    }

    #[cfg(not(feature = "pdfium"))]
    pub(crate) fn render(&self, _page: u32, _scale: f64, _clip: Option<Box4>) -> Result<Vec<u8>> {
        Err(no_engine())
    }

    /// A PNG of the page (or of `clip`, in visible points) at `scale`
    /// pixels per point, with annotations and form fields.
    #[cfg(feature = "pdfium")]
    pub(crate) fn render(&self, page: u32, scale: f64, clip: Option<Box4>) -> Result<Vec<u8>> {
        if !(scale.is_finite() && scale > 0.0) {
            return Err(Error::InvalidArgument("the scale must be positive".into()));
        }
        let (rgba, w, h) = self.with(|g, inner| {
            if page >= inner.count {
                return Err(Error::NotFound(format!("page {page}")));
            }
            let form = inner.doc.form(g);
            let raw = inner.doc.load_page(g, page, form)?;
            let (pw, ph) = raw.visible_size();
            let clip = clip.unwrap_or([0.0, 0.0, pw, ph]);
            if clip[2] <= clip[0] || clip[3] <= clip[1] {
                return Err(Error::InvalidArgument("the tile is empty".into()));
            }
            raw.render(scale, clip)
        })?;
        engine::png(&rgba, w, h)
    }

    #[cfg(not(feature = "pdfium"))]
    pub(crate) fn fields(&self, _page: u32) -> Result<Vec<PdfField>> {
        Err(no_engine())
    }

    /// The text fields, checkboxes and radio buttons on a page.
    #[cfg(feature = "pdfium")]
    pub(crate) fn fields(&self, page: u32) -> Result<Vec<PdfField>> {
        self.with(|g, inner| {
            if page >= inner.count {
                return Err(Error::NotFound(format!("page {page}")));
            }
            let form = inner.doc.form(g);
            if form.is_null() {
                return Ok(Vec::new());
            }
            let raw = inner.doc.load_page(g, page, form)?;
            let mut fields: Vec<PdfField> = raw
                .fields()
                .into_iter()
                .filter(|f| !f.name.is_empty())
                .map(|f| {
                    let kind = match f.kind {
                        engine::FIELD_CHECKBOX => FieldType::Checkbox,
                        engine::FIELD_RADIO => FieldType::Radio,
                        _ => FieldType::Text,
                    };
                    let value = match kind {
                        FieldType::Text => f.value,
                        FieldType::Checkbox => f.checked.to_string(),
                        FieldType::Radio => {
                            if f.checked {
                                f.export_value.clone()
                            } else {
                                String::new()
                            }
                        }
                    };
                    PdfField {
                        name: f.name,
                        kind,
                        rect: f.rect,
                        value,
                        export_value: f.export_value,
                        read_only: f.read_only,
                    }
                })
                .collect();
            // Every button of a radio group carries the group's value.
            let chosen: std::collections::HashMap<String, String> = fields
                .iter()
                .filter(|f| f.kind == FieldType::Radio && !f.value.is_empty())
                .map(|f| (f.name.clone(), f.value.clone()))
                .collect();
            for f in fields.iter_mut().filter(|f| f.kind == FieldType::Radio) {
                if let Some(v) = chosen.get(&f.name) {
                    f.value = v.clone();
                }
            }
            Ok(fields)
        })
    }

    #[cfg(not(feature = "pdfium"))]
    pub(crate) fn export(&self, _dest: &Path, _input: &ExportRequest) -> Result<()> {
        Err(no_engine())
    }

    #[cfg(feature = "pdfium")]
    pub(crate) fn export(&self, dest: &Path, input: &ExportRequest) -> Result<()> {
        export::export(&self.path, None, dest, input)
    }
}

#[cfg(feature = "pdfium")]
pub(crate) type ExportRequest = export::ExportInput;

/// Without PDFium there is nothing to export with.
#[cfg(not(feature = "pdfium"))]
pub(crate) struct ExportRequest;

/// Splits characters into lines at PDFium's generated line breaks.
#[cfg(feature = "pdfium")]
fn lines_of(chars: &[engine::PageChar]) -> Vec<Line> {
    let mut out = Vec::new();
    let mut cur = Line {
        text: String::new(),
        boxes: Vec::new(),
    };
    let mut last: Option<Box4> = None;
    for c in chars {
        if c.ch == '\r' || c.ch == '\n' {
            if !cur.text.is_empty() {
                out.push(std::mem::replace(
                    &mut cur,
                    Line {
                        text: String::new(),
                        boxes: Vec::new(),
                    },
                ));
            }
            last = None;
            continue;
        }
        // A generated space has no box: give it an empty one at the end of
        // the previous character, so text and boxes stay aligned.
        let b = c
            .bbox
            .unwrap_or_else(|| last.map_or([0.0; 4], |l| [l[2], l[1], l[2], l[3]]));
        cur.text.push(c.ch);
        cur.boxes.push(b);
        if c.bbox.is_some() {
            last = Some(b);
        }
    }
    if !cur.text.is_empty() {
        out.push(cur);
    }
    out
}

/// Joins character boxes into one rectangle per line run.
#[cfg_attr(not(feature = "pdfium"), allow(dead_code))]
pub(crate) fn merge_boxes(boxes: &[Box4]) -> Vec<Box4> {
    let mut out: Vec<Box4> = Vec::new();
    for b in boxes {
        if b[2] <= b[0] && b[3] <= b[1] {
            continue;
        }
        if let Some(last) = out.last_mut() {
            let h = (last[3] - last[1]).max(b[3] - b[1]).max(0.1);
            let same_line = ((last[1] + last[3]) / 2.0 - (b[1] + b[3]) / 2.0).abs() < h * 0.5;
            if same_line {
                last[0] = last[0].min(b[0]);
                last[1] = last[1].min(b[1]);
                last[2] = last[2].max(b[2]);
                last[3] = last[3].max(b[3]);
                continue;
            }
        }
        out.push(*b);
    }
    out
}

#[cfg(feature = "pdfium")]
fn search_page(
    page: u32,
    chars: &[engine::PageChar],
    needle: &str,
    limit: usize,
    out: &mut Vec<PdfHit>,
) {
    // The page as one string; line breaks become spaces.
    let mut text = String::new();
    let mut char_at: Vec<usize> = Vec::new(); // byte offset -> char index
    for (i, c) in chars.iter().enumerate() {
        let ch = if c.ch == '\r' || c.ch == '\n' {
            ' '
        } else {
            c.ch
        };
        let start = text.len();
        text.push(ch);
        char_at.extend(std::iter::repeat_n(i, text.len() - start));
    }
    char_at.push(chars.len());
    let (folded, map) = crate::text::fold_with_map(&text);
    let mut from = 0;
    let mut found = 0;
    while let Some(pos) = folded[from..].find(needle) {
        let start = from + pos;
        let end = start + needle.len();
        from = end.max(start + 1);
        while from < folded.len() && !folded.is_char_boundary(from) {
            from += 1;
        }
        let (Some(&s_byte), Some(&e_byte)) = (map.get(start), map.get(end)) else {
            break;
        };
        let (s, e) = (char_at[s_byte], char_at[e_byte].max(char_at[s_byte] + 1));
        let boxes: Vec<Box4> = chars[s..e.min(chars.len())]
            .iter()
            .filter_map(|c| c.bbox)
            .collect();
        let rects = merge_boxes(&boxes);
        let before: String = {
            let lo = s.saturating_sub(40);
            chars[lo..s].iter().map(|c| flat(c.ch)).collect()
        };
        let hit: String = chars[s..e.min(chars.len())]
            .iter()
            .map(|c| flat(c.ch))
            .collect();
        let after: String = {
            let hi = (e + 40).min(chars.len());
            chars[e.min(chars.len())..hi]
                .iter()
                .map(|c| flat(c.ch))
                .collect()
        };
        let snippet = format!(
            "{}\u{2}{}\u{3}{}",
            before.trim_start(),
            hit,
            after.trim_end()
        );
        out.push(PdfHit {
            page,
            rects,
            snippet,
        });
        found += 1;
        if found >= limit || from >= folded.len() {
            break;
        }
    }
}

#[cfg(feature = "pdfium")]
fn flat(c: char) -> char {
    if c == '\r' || c == '\n' { ' ' } else { c }
}

/// Makes a text-only PDF from reader-view blocks: used by the web page
/// import (DOC-12) when no system web view made the PDF. Written by the
/// core itself, with or without PDFium (HarmonyOS builds have none).
pub(crate) fn text_pdf(title: &str, blocks: &[crate::document::web::Block]) -> Result<Vec<u8>> {
    layout::text_pdf(title, blocks)
}

/// A PDF of Office text (DOC-11, the core route): the blocks' own headings,
/// tables in columns and a new page per slide or sheet. `title` is only
/// the PDF's `/Title`.
pub(crate) fn blocks_pdf(title: &str, blocks: &[crate::document::web::Block]) -> Result<Vec<u8>> {
    layout::blocks_pdf(title, blocks)
}

mod font;
mod layout;
pub mod notebook;

/// The path of the PDF, for messages.
impl std::fmt::Debug for PdfFile {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(f, "PdfFile({})", self.path.display())
    }
}
