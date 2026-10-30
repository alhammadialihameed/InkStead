// SPDX-License-Identifier: GPL-3.0-or-later

//! Search in handwriting, scans, PDF text and transcripts (AUD-14), the
//! same calls as the UniFFI bindings.

// The free functions are called only from ArkTS.
#![cfg_attr(test, allow(dead_code))]

use inkstead_core::index::{everywhere, sources};
use napi_derive_ohos::napi;
use napi_ohos::Result;

use crate::ink::Rect;
use crate::{InkLibrary, ItemKind, to_js_error};

#[napi(string_enum = "lowercase")]
#[derive(Clone, Copy, PartialEq, Eq)]
pub enum HitSource {
    Title,
    Text,
    Handwriting,
    Scan,
    Pdf,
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

/// One hit; see `index.d.ts`.
#[napi(object)]
pub struct SourceHit {
    pub path: String,
    pub title: String,
    pub kind: ItemKind,
    pub source: HitSource,
    pub snippet: String,
    pub line: u32,
    pub page: Option<u32>,
    pub page_id: Option<String>,
    pub target: Option<String>,
    pub at_ms: Option<i64>,
    pub end_ms: Option<i64>,
    pub speaker: Option<String>,
    pub boxes: Vec<Rect>,
    pub likely: bool,
}

#[napi(object)]
pub struct SearchResults {
    pub hits: Vec<SourceHit>,
    pub pending_pages: u32,
}

fn results(r: everywhere::SearchResults) -> SearchResults {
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
                        x: b[0],
                        y: b[1],
                        width: b[2] - b[0],
                        height: b[3] - b[1],
                    })
                    .collect(),
                likely: h.likely,
            })
            .collect(),
        pending_pages: r.pending_pages,
    }
}

#[napi]
impl InkLibrary {
    #[napi]
    pub fn search_all(&self, query: String, limit: u32) -> Result<SearchResults> {
        self.inner
            .search_all(&query, limit)
            .map(results)
            .map_err(to_js_error)
    }

    #[napi]
    pub fn search_in(&self, path: String, query: String, limit: u32) -> Result<SearchResults> {
        self.inner
            .search_in(&path, &query, limit)
            .map(results)
            .map_err(to_js_error)
    }

    #[napi]
    pub fn refresh_search_sources(&self, path: String) {
        self.inner.refresh_search_sources(&path);
    }

    #[napi]
    pub fn search_pending_pages(&self) -> u32 {
        self.inner.search_pending_pages()
    }
}
