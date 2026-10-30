// SPDX-License-Identifier: GPL-3.0-or-later

//! Search in handwriting, scans, PDF text and transcripts (AUD-14, ORG-09
//! in M5), with where each hit is.

use inkstead_core::index::{everywhere, sources};

use crate::ink::Rect;
use crate::{InkLibrary, InksteadError, ItemKind};

/// Where a hit was found; the apps show an icon per source (pen, scan,
/// waveform).
#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum HitSource {
    /// An item's name.
    Title,
    /// Typed text in a note.
    Text,
    Handwriting,
    /// OCR of a scan, a photo or a scanned PDF page.
    Scan,
    /// A PDF's own text.
    Pdf,
    /// Spoken words in a transcript.
    Transcript,
}

impl From<sources::HitSource> for HitSource {
    fn from(s: sources::HitSource) -> Self {
        match s {
            sources::HitSource::Title => HitSource::Title,
            sources::HitSource::Text => HitSource::Text,
            sources::HitSource::Handwriting => HitSource::Handwriting,
            sources::HitSource::Scan => HitSource::Scan,
            sources::HitSource::Pdf => HitSource::Pdf,
            sources::HitSource::Transcript => HitSource::Transcript,
        }
    }
}

/// One hit. Matched words in `snippet` sit between U+0002 and U+0003.
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct SourceHit {
    pub path: String,
    pub title: String,
    pub kind: ItemKind,
    pub source: HitSource,
    pub snippet: String,
    /// Typed text: the line in the note, from 0.
    pub line: u32,
    /// The page from 0 (notebook page in order, PDF page).
    pub page: Option<u32>,
    /// The notebook page to open.
    pub page_id: Option<String>,
    /// An image in a notebook (`assets/<file>`) or the recording id
    /// (`r_<ULID>`) of a transcript in a notebook.
    pub target: Option<String>,
    /// Transcript: when the first matched word was said (ms into the
    /// recording). Start playback a little before it.
    pub at_ms: Option<i64>,
    pub end_ms: Option<i64>,
    pub speaker: Option<String>,
    /// The matched words on the page, in pt (px for an image), to draw a
    /// box around.
    pub boxes: Vec<Rect>,
    /// Found through another reading of a word or inside a longer word.
    pub likely: bool,
}

#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct SearchResults {
    pub hits: Vec<SourceHit>,
    /// "3 pages are still being recognized".
    pub pending_pages: u32,
}

impl From<everywhere::SearchResults> for SearchResults {
    fn from(r: everywhere::SearchResults) -> Self {
        SearchResults {
            hits: r
                .hits
                .into_iter()
                .map(|h| SourceHit {
                    path: h.path,
                    title: h.title,
                    kind: h.kind.into(),
                    source: h.source.into(),
                    snippet: h.snippet,
                    line: h.line,
                    page: h.page,
                    page_id: h.page_id,
                    target: h.target,
                    at_ms: h.at_ms,
                    end_ms: h.end_ms,
                    speaker: h.speaker,
                    boxes: h
                        .boxes
                        .iter()
                        .map(|b| Rect {
                            x: b[0] as f32,
                            y: b[1] as f32,
                            width: (b[2] - b[0]) as f32,
                            height: (b[3] - b[1]) as f32,
                        })
                        .collect(),
                    likely: h.likely,
                })
                .collect(),
            pending_pages: r.pending_pages,
        }
    }
}

#[uniffi::export]
impl InkLibrary {
    /// Searches typed text, names, handwriting, scans, PDF text and
    /// transcripts (the query syntax of `search`, plus `in:handwriting`,
    /// `in:scan`, `in:pdf`, `in:audio`, `in:text`, `in:title`). Best first.
    pub fn search_all(&self, query: String, limit: u32) -> Result<SearchResults, InksteadError> {
        Ok(self.inner.search_all(&query, limit)?.into())
    }

    /// "Search this book": the hits in one notebook, PDF or file, in page
    /// order.
    pub fn search_in(
        &self,
        path: String,
        query: String,
        limit: u32,
    ) -> Result<SearchResults, InksteadError> {
        Ok(self.inner.search_in(&path, &query, limit)?.into())
    }

    /// Reads the item that `path` belongs to into the index again; call it
    /// after writing a `.text.json`, `.ocr.json` or `.vtt`.
    pub fn refresh_search_sources(&self, path: String) {
        self.inner.refresh_search_sources(&path);
    }

    /// Notebook pages with ink still waiting for recognition.
    pub fn search_pending_pages(&self) -> u32 {
        self.inner.search_pending_pages()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn finds_recognized_handwriting() {
        let dir = tempfile::tempdir().unwrap();
        let root = dir.path();
        let lib = crate::open_library(root.to_string_lossy().into_owned()).unwrap();
        let item = lib
            .create_notebook_in(String::new(), "Physics".into())
            .unwrap();
        let book = lib
            .open_notebook(item.notebook_id.clone().unwrap())
            .unwrap();
        let page = book.pages()[0].id.clone();
        drop(book);
        let rel = format!("{}/{page}.text.json", item.path);
        std::fs::write(
            root.join(&rel),
            r#"{ "format": "inkstead-text/1", "engine": "test", "engineVersion": "1", "lang": ["en"],
                 "inkHash": "", "words": [ { "text": "damping", "conf": 0.9, "bbox": [10, 20, 50, 30], "line": 0 } ] }"#,
        )
        .unwrap();
        lib.refresh_search_sources(rel);
        let r = lib.search_all("damping".into(), 10).unwrap();
        let hit = r
            .hits
            .iter()
            .find(|h| h.source == HitSource::Handwriting)
            .unwrap();
        assert_eq!(hit.page, Some(0));
        assert_eq!(hit.page_id.as_deref(), Some(page.as_str()));
        assert_eq!(
            hit.boxes,
            [Rect {
                x: 10.0,
                y: 20.0,
                width: 40.0,
                height: 10.0
            }]
        );
    }
}
