// SPDX-License-Identifier: GPL-3.0-or-later

//! Where the text for summaries and questions comes from (AUD-16 step 3,
//! AUD-17 step 3): Markdown, recognized handwriting (AUD-12), the PDF text
//! layer, OCR (AUD-13) and, once they exist, transcripts (AUD-08).
//!
//! Every kind of text is a [`TextSource`]: it turns one library item into
//! [`Segment`]s in reading order, each with an [`Anchor`] that says where
//! it is (a line under a heading, a box on a page, a moment in a
//! recording). Summaries, questions and the question index only see
//! segments, so a new kind of text is one more source in
//! [`standard_sources`] or [`super::Assistant::add_source`].

use std::sync::Arc;

use crate::error::Result;
use crate::library::Library;
use crate::paths;
use crate::recognize::files;
use crate::tree::ItemKind;

/// What kind of text a segment is.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum SourceKind {
    /// Markdown.
    Note,
    /// Recognized handwriting.
    Handwriting,
    /// A PDF's own text.
    PdfText,
    /// Text recognized in a scan, picture or PDF page.
    Ocr,
    /// A recording's transcript.
    Transcript,
    /// Text the user selected, passed in by the app.
    Selection,
}

impl SourceKind {
    pub fn as_str(self) -> &'static str {
        match self {
            SourceKind::Note => "note",
            SourceKind::Handwriting => "handwriting",
            SourceKind::PdfText => "pdf",
            SourceKind::Ocr => "ocr",
            SourceKind::Transcript => "transcript",
            SourceKind::Selection => "selection",
        }
    }

    pub fn parse(s: &str) -> Option<Self> {
        Some(match s {
            "note" => SourceKind::Note,
            "handwriting" => SourceKind::Handwriting,
            "pdf" => SourceKind::PdfText,
            "ocr" => SourceKind::Ocr,
            "transcript" => SourceKind::Transcript,
            "selection" => SourceKind::Selection,
            _ => return None,
        })
    }
}

/// Where a segment is in its item.
#[derive(Clone, Debug, PartialEq)]
pub enum Anchor {
    /// A line of a Markdown note (from 0), under `heading` when there is
    /// one.
    Line { line: u32, heading: Option<String> },
    /// A handwritten page: its id, its position (from 0) and the box of
    /// the text in pt.
    Page {
        page_id: String,
        index: u32,
        bbox: Option<[f64; 4]>,
    },
    /// A page of a PDF or picture (from 0), with the box in the file's
    /// unit.
    DocPage { page: u32, bbox: Option<[f64; 4]> },
    /// A moment in a recording: the item path of the `.m4a` and the time
    /// in milliseconds.
    Time { recording: String, ms: i64 },
    /// A selection the app passed in.
    Selection,
}

impl Anchor {
    /// The page this anchor is on, for page ranges ("Summarize chapter").
    pub fn page(&self) -> Option<u32> {
        match self {
            Anchor::Page { index, .. } => Some(*index),
            Anchor::DocPage { page, .. } => Some(*page),
            _ => None,
        }
    }

    /// The link target that opens the item at this spot, as written in
    /// Markdown: `Note#Heading`, `Biology.ink#p-…`, `Chapter3.pdf#page=4`,
    /// `Biology.ink/audio/r_….m4a#t=754`.
    pub fn link(&self, item_path: &str) -> String {
        let note = item_path.strip_suffix(".md").unwrap_or(item_path);
        match self {
            Anchor::Line {
                heading: Some(h), ..
            } => format!("{note}#{h}"),
            Anchor::Line { heading: None, .. } | Anchor::Selection => note.to_owned(),
            Anchor::Page { page_id, .. } => format!("{item_path}#{page_id}"),
            Anchor::DocPage { page, .. } => format!("{item_path}#page={}", page + 1),
            Anchor::Time { recording, ms } => format!("{recording}#t={}", ms / 1000),
        }
    }
}

/// A piece of text in reading order.
#[derive(Clone, Debug, PartialEq)]
pub struct Segment {
    pub text: String,
    pub kind: SourceKind,
    pub anchor: Anchor,
}

/// A library item a source reads.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ItemRef {
    pub path: String,
    pub kind: ItemKind,
}

/// One kind of text in the library.
pub trait TextSource: Send + Sync {
    fn kind(&self) -> SourceKind;
    /// The segments of `item` in reading order; empty when the item has
    /// no text of this kind.
    fn segments(&self, lib: &Library, item: &ItemRef) -> Result<Vec<Segment>>;
}

/// The sources the core has: Markdown, handwriting, PDF text and OCR.
pub fn standard_sources() -> Vec<Arc<dyn TextSource>> {
    vec![
        Arc::new(MarkdownSource),
        Arc::new(HandwritingSource),
        Arc::new(DocumentSource),
    ]
}

/// The text of `item` from every source, in the order the sources come.
pub fn gather(
    lib: &Library,
    sources: &[Arc<dyn TextSource>],
    item: &ItemRef,
) -> Result<Vec<Segment>> {
    let mut out = Vec::new();
    for s in sources {
        out.extend(
            s.segments(lib, item)?
                .into_iter()
                .filter(|seg| !seg.text.trim().is_empty()),
        );
    }
    Ok(out)
}

/// Markdown notes: paragraphs with the heading they are under. Front
/// matter and Inkstead's own comments are left out.
pub struct MarkdownSource;

impl TextSource for MarkdownSource {
    fn kind(&self) -> SourceKind {
        SourceKind::Note
    }

    fn segments(&self, lib: &Library, item: &ItemRef) -> Result<Vec<Segment>> {
        if !matches!(item.kind, ItemKind::Note | ItemKind::Text) {
            return Ok(Vec::new());
        }
        // An encrypted note (SYN-23) is read through its document, which
        // only opens while the encrypted notes are unlocked.
        if crate::vault::is_encrypted_path(&item.path) {
            let text = lib
                .open_note(&item.path)
                .map(|n| n.text())
                .unwrap_or_default();
            return Ok(markdown_segments(&text));
        }
        let abs = paths::fs_path(lib.root(), &item.path);
        let Ok(text) = std::fs::read_to_string(&abs) else {
            return Ok(Vec::new());
        };
        Ok(markdown_segments(&text))
    }
}

/// The line after the front matter, from 0.
fn body_start(lines: &[&str]) -> usize {
    if lines.first().map(|l| l.trim_end()) != Some("---") {
        return 0;
    }
    lines
        .iter()
        .enumerate()
        .skip(1)
        .find(|(_, l)| matches!(l.trim_end(), "---" | "..."))
        .map_or(0, |(i, _)| i + 1)
}

/// The heading text of a line like `## Cells`, without the marks.
fn heading_of(line: &str) -> Option<String> {
    let t = line.trim_start();
    let hashes = t.chars().take_while(|&c| c == '#').count();
    if hashes == 0 || hashes > 6 {
        return None;
    }
    let rest = &t[hashes..];
    if !rest.is_empty() && !rest.starts_with(' ') {
        return None;
    }
    let h = rest.trim().trim_end_matches('#').trim();
    (!h.is_empty()).then(|| h.to_owned())
}

/// Paragraphs of a Markdown text, each anchored at its first line.
pub fn markdown_segments(text: &str) -> Vec<Segment> {
    let lines: Vec<&str> = text.lines().collect();
    let mut out = Vec::new();
    let mut heading: Option<String> = None;
    let mut para: Vec<&str> = Vec::new();
    let mut para_start = 0usize;
    let mut in_comment = false;
    let mut in_fence = false;
    let flush =
        |para: &mut Vec<&str>, start: usize, heading: &Option<String>, out: &mut Vec<Segment>| {
            if !para.is_empty() {
                out.push(Segment {
                    text: para.join("\n"),
                    kind: SourceKind::Note,
                    anchor: Anchor::Line {
                        line: u32::try_from(start).unwrap_or(u32::MAX),
                        heading: heading.clone(),
                    },
                });
                para.clear();
            }
        };
    for (i, line) in lines.iter().enumerate().skip(body_start(&lines)) {
        let t = line.trim();
        if in_comment {
            if t.contains("-->") {
                in_comment = false;
            }
            continue;
        }
        if !in_fence && t.starts_with("<!--") {
            if !t.contains("-->") {
                in_comment = true;
            }
            continue;
        }
        if t.starts_with("```") || t.starts_with("~~~") {
            in_fence = !in_fence;
        }
        if !in_fence && let Some(h) = heading_of(line) {
            flush(&mut para, para_start, &heading, &mut out);
            heading = Some(h);
            out.push(Segment {
                text: (*line).to_owned(),
                kind: SourceKind::Note,
                anchor: Anchor::Line {
                    line: u32::try_from(i).unwrap_or(u32::MAX),
                    heading: heading.clone(),
                },
            });
            continue;
        }
        if t.is_empty() && !in_fence {
            flush(&mut para, para_start, &heading, &mut out);
            continue;
        }
        if para.is_empty() {
            para_start = i;
        }
        para.push(line);
    }
    flush(&mut para, para_start, &heading, &mut out);
    out
}

/// Handwritten notebooks: the recognized text of each page, line by line,
/// in page order. Pages that were never recognized have no text yet.
pub struct HandwritingSource;

impl TextSource for HandwritingSource {
    fn kind(&self) -> SourceKind {
        SourceKind::Handwriting
    }

    fn segments(&self, lib: &Library, item: &ItemRef) -> Result<Vec<Segment>> {
        if item.kind != ItemKind::Notebook {
            return Ok(Vec::new());
        }
        let Some(id) = lib.item(&item.path)?.notebook_id else {
            return Ok(Vec::new());
        };
        let id = crate::ids::NotebookId::parse(&id)
            .map_err(|e| crate::Error::InvalidArgument(e.to_string()))?;
        let book = lib.open_notebook_shared(&id)?;
        let (dir, pages) = {
            let b = super::lock(&book);
            (b.dir(), b.pages())
        };
        let mut out = Vec::new();
        for (index, page) in pages.iter().enumerate() {
            let Some(file) = files::read_text(&files::text_path(&dir, &page.id))? else {
                continue;
            };
            for (text, bbox) in lines_of(&file.words) {
                out.push(Segment {
                    text,
                    kind: SourceKind::Handwriting,
                    anchor: Anchor::Page {
                        page_id: page.id.as_str().to_owned(),
                        index: u32::try_from(index).unwrap_or(u32::MAX),
                        bbox: Some(bbox),
                    },
                });
            }
        }
        Ok(out)
    }
}

/// Words grouped by line, with the box around each line.
fn lines_of(words: &[files::Word]) -> Vec<(String, [f64; 4])> {
    let mut out: Vec<(String, [f64; 4])> = Vec::new();
    let mut current: Option<u32> = None;
    for w in words {
        if current == Some(w.line) && !out.is_empty() {
            let last = out.len() - 1;
            let (text, b) = &mut out[last];
            text.push(' ');
            text.push_str(&w.text);
            *b = union(*b, w.bbox);
        } else {
            out.push((w.text.clone(), w.bbox));
        }
        current = Some(w.line);
    }
    out
}

fn union(a: [f64; 4], b: [f64; 4]) -> [f64; 4] {
    [
        a[0].min(b[0]),
        a[1].min(b[1]),
        a[2].max(b[2]),
        a[3].max(b[3]),
    ]
}

/// PDFs and pictures: the PDF's own text where a page has it, otherwise
/// the OCR result, page by page.
pub struct DocumentSource;

fn is_pdf(path: &str) -> bool {
    path.to_lowercase().ends_with(".pdf")
}

fn is_image(path: &str) -> bool {
    let p = path.to_lowercase();
    [
        ".png", ".jpg", ".jpeg", ".heic", ".webp", ".tif", ".tiff", ".gif",
    ]
    .iter()
    .any(|e| p.ends_with(e))
}

impl TextSource for DocumentSource {
    fn kind(&self) -> SourceKind {
        SourceKind::PdfText
    }

    fn segments(&self, lib: &Library, item: &ItemRef) -> Result<Vec<Segment>> {
        if item.kind != ItemKind::File || !(is_pdf(&item.path) || is_image(&item.path)) {
            return Ok(Vec::new());
        }
        let abs = paths::fs_path(lib.root(), &item.path);
        let ocr = files::read_ocr(&files::ocr_path(&abs))?;
        let mut pages: Vec<(u32, Vec<Segment>)> = Vec::new();
        if is_pdf(&item.path)
            && let Ok(doc) = lib.open_document(&item.path)
        {
            for page in 0..doc.page_count() {
                let runs = doc.page_text(page).unwrap_or_default();
                let segs: Vec<Segment> = runs
                    .into_iter()
                    .filter(|r| !r.text.trim().is_empty())
                    .map(|r| {
                        let bbox = r.rects.iter().fold(None, |acc: Option<[f64; 4]>, d| {
                            let b = [d.x, d.y, d.x + d.width, d.y + d.height];
                            Some(acc.map_or(b, |a| union(a, b)))
                        });
                        Segment {
                            text: r.text,
                            kind: SourceKind::PdfText,
                            anchor: Anchor::DocPage { page, bbox },
                        }
                    })
                    .collect();
                if !segs.is_empty() {
                    pages.push((page, segs));
                }
            }
        }
        if let Some(ocr) = ocr {
            for p in &ocr.pages {
                if pages.iter().any(|(n, _)| *n == p.page) {
                    continue;
                }
                let segs = lines_of(&p.words)
                    .into_iter()
                    .map(|(text, bbox)| Segment {
                        text,
                        kind: SourceKind::Ocr,
                        anchor: Anchor::DocPage {
                            page: p.page,
                            bbox: Some(bbox),
                        },
                    })
                    .collect();
                pages.push((p.page, segs));
            }
        }
        pages.sort_by_key(|(n, _)| *n);
        Ok(pages.into_iter().flat_map(|(_, s)| s).collect())
    }
}
