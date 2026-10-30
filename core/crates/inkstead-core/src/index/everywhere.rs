// SPDX-License-Identifier: GPL-3.0-or-later

//! "Search everything" (ORG-09 in M5, AUD-14): one query over typed text,
//! names, handwriting, scans, PDF text and transcripts, with the place of
//! every hit so the apps can open the page with the words boxed or the
//! recording at the word.
//!
//! The settings `search.handwriting`, `search.transcripts` and
//! `search.alternatives` (synced, default on) turn sources and the
//! engines' alternative readings off.

use super::query::{self, Query, Term};
use super::sources::{ChunkWord, HitSource};
use super::{ChunkHit, api};
use crate::error::Result;
use crate::library::Library;
use crate::paths;
use crate::text::fold;
use crate::tree::ItemKind;

/// Characters of context in a snippet of recognized text.
const SNIPPET_CHARS: usize = 160;
/// Words shown before the first match.
const LEAD_WORDS: usize = 6;

/// One hit of [`Library::search_all`]. In `snippet` the matched words are
/// wrapped in U+0002 and U+0003.
#[derive(Clone, Debug, PartialEq)]
pub struct SourceHit {
    pub path: String,
    pub title: String,
    pub kind: ItemKind,
    pub source: HitSource,
    pub snippet: String,
    /// For typed text, the line in the note, from 0.
    pub line: u32,
    /// The page from 0: notebook page in order, PDF page.
    pub page: Option<u32>,
    /// The notebook page (`p-<ULID>`), to open it.
    pub page_id: Option<String>,
    /// An image in a notebook (`assets/<file>`), or the recording id
    /// (`r_<ULID>`) of a transcript in a notebook.
    pub target: Option<String>,
    /// Transcript: when the first matched word was said, ms into the
    /// recording; the cue's start when words have no times.
    pub at_ms: Option<i64>,
    /// Transcript: the end of the cue.
    pub end_ms: Option<i64>,
    pub speaker: Option<String>,
    /// The matched words on the page: `[min_x, min_y, max_x, max_y]` in pt
    /// (px for an image).
    pub boxes: Vec<[f64; 4]>,
    /// Found through an engine's other reading of a word, or inside a
    /// longer word ("Matched a likely reading").
    pub likely: bool,
}

/// What [`Library::search_all`] returns.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct SearchResults {
    /// Best first.
    pub hits: Vec<SourceHit>,
    /// Notebook pages with ink that are not recognized yet, so the app can
    /// say "3 pages are still being recognized".
    pub pending_pages: u32,
}

/// Which sources a query looks in, after `in:` and the settings.
fn wanted_sources(q: &Query, handwriting: bool, transcripts: bool) -> Vec<HitSource> {
    let mut out: Vec<HitSource> = if q.sources.is_empty() {
        HitSource::ALL.to_vec()
    } else {
        q.sources.clone()
    };
    if !handwriting && q.sources.is_empty() {
        out.retain(|s| *s != HitSource::Handwriting);
    }
    if !transcripts && q.sources.is_empty() {
        out.retain(|s| *s != HitSource::Transcript);
    }
    out
}

/// The word as compared: folded, without punctuation around it.
fn bare(word: &str) -> String {
    fold(word)
        .trim_matches(|c: char| !c.is_alphanumeric())
        .to_owned()
}

fn word_matches(word: &str, term: &str, prefix: bool, partial: bool) -> bool {
    !word.is_empty()
        && (word == term || (prefix && word.starts_with(term)) || (partial && word.contains(term)))
}

/// The words of `words` that match `terms`: by their own text, else by an
/// alternative reading (then `likely`), else as part of a longer word.
fn locate(
    words: &[ChunkWord],
    terms: &[Term],
    partial: bool,
    alternatives: bool,
) -> (Vec<usize>, bool) {
    let bares: Vec<String> = words.iter().map(|w| bare(&w.text)).collect();
    let mut hits: Vec<usize> = Vec::new();
    let mut likely = partial;
    for t in terms {
        let parts: Vec<&str> = t.text.split(' ').filter(|p| !p.is_empty()).collect();
        if parts.len() > 1 {
            // A phrase: consecutive words.
            for i in 0..bares.len().saturating_sub(parts.len() - 1) {
                let ok = parts.iter().enumerate().all(|(k, p)| {
                    let last = k + 1 == parts.len();
                    word_matches(&bares[i + k], p, last && t.prefix, false)
                });
                if ok {
                    hits.extend(i..i + parts.len());
                }
            }
            continue;
        }
        let mut found = false;
        for (i, w) in bares.iter().enumerate() {
            if word_matches(w, &t.text, t.prefix, partial) {
                hits.push(i);
                found = true;
            }
        }
        if !found && alternatives {
            for (i, w) in words.iter().enumerate() {
                if w.alt
                    .iter()
                    .any(|a| word_matches(&bare(a), &t.text, t.prefix, partial))
                {
                    hits.push(i);
                    found = true;
                    likely = true;
                }
            }
        }
        if !found {
            // The tokenizer splits words the way we do not (`cell-kern`).
            for (i, w) in bares.iter().enumerate() {
                if word_matches(w, &t.text, false, true) {
                    hits.push(i);
                }
            }
        }
    }
    hits.sort_unstable();
    hits.dedup();
    (hits, likely)
}

/// A snippet of a few words before the first match, the matches marked.
fn word_snippet(words: &[ChunkWord], hits: &[usize]) -> String {
    let first = hits.first().copied().unwrap_or(0);
    let start = first.saturating_sub(LEAD_WORDS);
    let mut out = String::new();
    if start > 0 {
        out.push('\u{2026}');
    }
    let mut chars = 0;
    let mut end = start;
    for (i, w) in words.iter().enumerate().skip(start) {
        if chars > SNIPPET_CHARS && i > first {
            break;
        }
        if i > start {
            out.push(' ');
        }
        if hits.binary_search(&i).is_ok() {
            out.push('\u{2}');
            out.push_str(&w.text);
            out.push('\u{3}');
        } else {
            out.push_str(&w.text);
        }
        chars += w.text.chars().count() + 1;
        end = i + 1;
    }
    if end < words.len() {
        out.push('\u{2026}');
    }
    out
}

fn chunk_hit(c: ChunkHit, terms: &[Term], alternatives: bool) -> (SourceHit, f64) {
    let (hits, likely) = locate(&c.words, terms, c.partial, alternatives);
    let boxes: Vec<[f64; 4]> = hits.iter().filter_map(|i| c.words.get(*i)?.bbox).collect();
    let at_ms = hits
        .first()
        .and_then(|i| c.words.get(*i)?.at_ms)
        .or(c.start_ms);
    let mut rank = c.rank * c.source.weight();
    if likely {
        // Less sure than a word read as it is.
        rank *= 0.5;
    }
    let hit = SourceHit {
        path: c.row.path,
        title: c.row.name,
        kind: c.row.kind,
        source: c.source,
        snippet: word_snippet(&c.words, &hits),
        line: 0,
        page: c.page,
        page_id: c.page_id,
        target: c.target,
        at_ms,
        end_ms: c.end_ms,
        speaker: c.speaker,
        boxes,
        likely,
    };
    (hit, rank)
}

impl Library {
    /// Searches typed text, names, handwriting, scans, PDF text and
    /// transcripts with the query syntax of ORG-10, plus `in:` for one
    /// source. Best matches first, at most `limit`.
    pub fn search_all(&self, query: &str, limit: u32) -> Result<SearchResults> {
        self.search_sources(query, None, limit)
    }

    /// "Search this book" (AUD-14): the hits in one notebook, PDF or file,
    /// in page order, so the app can step through them.
    pub fn search_in(&self, path: &str, query: &str, limit: u32) -> Result<SearchResults> {
        let rel = paths::normalize(path)?;
        let mut results = self.search_sources(query, Some(&rel), limit)?;
        results.hits.sort_by(|a, b| {
            (a.page, a.at_ms, a.line)
                .cmp(&(b.page, b.at_ms, b.line))
                .then_with(|| a.source.cmp(&b.source))
        });
        Ok(results)
    }

    fn search_sources(&self, query: &str, item: Option<&str>, limit: u32) -> Result<SearchResults> {
        let q = query::parse(query);
        let pending_pages = self.search_pending_pages();
        if q.is_empty() || limit == 0 {
            return Ok(SearchResults {
                hits: Vec::new(),
                pending_pages,
            });
        }
        let setting = |key: &str| crate::templates::setting_bool(self, key, true);
        let alternatives = setting("search.alternatives");
        let sources = wanted_sources(
            &q,
            setting("search.handwriting"),
            setting("search.transcripts"),
        );
        let text = sources.contains(&HitSource::Text);
        let title = sources.contains(&HitSource::Title);
        let column = match (text, title) {
            (true, false) => Some("body"),
            (false, true) => Some("title"),
            _ => None,
        };
        let chunk_sources: Vec<HitSource> = sources
            .iter()
            .copied()
            .filter(|s| !matches!(s, HitSource::Text | HitSource::Title))
            .collect();
        let terms: Vec<Term> = q
            .groups
            .iter()
            .flatten()
            .filter(|t| !t.title_only)
            .cloned()
            .collect();
        let highlight = q.highlight_terms();
        let (items, chunks) = self.with_index(|index| {
            let items = if text || title {
                index.search_ranked(&q, column, item, limit)?
            } else {
                Vec::new()
            };
            let chunks = index.search_chunks(&q, &chunk_sources, alternatives, item, limit)?;
            Ok((items, chunks))
        })?;
        let mut ranked: Vec<(SourceHit, f64)> = Vec::new();
        for (row, body, rank) in items {
            let (snippet, line, source) = match &body {
                Some(body) => {
                    let (s, l) = api::snippet(body, &highlight);
                    (s, l, HitSource::Text)
                }
                None => (String::new(), 0, HitSource::Title),
            };
            ranked.push((
                SourceHit {
                    path: row.path,
                    title: row.name,
                    kind: row.kind,
                    source,
                    snippet,
                    line,
                    page: None,
                    page_id: None,
                    target: None,
                    at_ms: None,
                    end_ms: None,
                    speaker: None,
                    boxes: Vec::new(),
                    likely: false,
                },
                rank,
            ));
        }
        for c in chunks {
            ranked.push(chunk_hit(c, &terms, alternatives));
        }
        // bm25 is negative; closer to zero is a weaker match.
        ranked.sort_by(|a, b| a.1.total_cmp(&b.1));
        ranked.truncate(limit as usize);
        Ok(SearchResults {
            hits: ranked.into_iter().map(|(h, _)| h).collect(),
            pending_pages,
        })
    }

    /// Notebook pages with ink still waiting for recognition (0 without an
    /// index).
    pub fn search_pending_pages(&self) -> u32 {
        self.with_index(|index| index.pending_pages()).unwrap_or(0)
    }

    /// Reads the recognized text, OCR results and transcripts of the item
    /// that `path` belongs to into the index again. Call it after writing
    /// such a file: `Name.ink/p-<ULID>.text.json`, `Name.ink/audio/r_….vtt`,
    /// `File.pdf.ocr.json`, `Voice notes/audio/x.vtt`, or with the item's
    /// own path. Does nothing without an index or for a path outside the
    /// library's items.
    pub fn refresh_search_sources(&self, path: &str) {
        let Ok(rel) = paths::normalize(path) else {
            return;
        };
        if let Some(owner) = self.source_owner(&rel) {
            self.index_refresh(&[owner.as_str()]);
        }
    }

    /// The item whose sources include the file at `rel`.
    fn source_owner(&self, rel: &str) -> Option<String> {
        let name = paths::name(rel);
        if let Some(file) = name.strip_suffix(crate::recognize::files::OCR_SUFFIX) {
            let owner = paths::join(paths::parent(rel), file);
            if self.item(&owner).is_ok() {
                return Some(owner);
            }
        }
        if let Some(stem) = name.strip_suffix(".vtt") {
            let parent = paths::parent(rel);
            for ext in ["m4a", "aac", "mp3", "wav", "ogg", "opus", "flac", "caf"] {
                let owner = paths::join(parent, &format!("{stem}.{ext}"));
                if self.item(&owner).is_ok() {
                    return Some(owner);
                }
            }
        }
        // A file inside a notebook package (a page's .text.json, an asset)
        // belongs to the notebook, or to the PDF the notebook annotates,
        // even where the file on its own reads as an item.
        let mut up = paths::parent(rel).to_owned();
        while !up.is_empty() {
            if let Some(doc) = up.strip_suffix(".ink") {
                if (doc.ends_with(".pdf") || doc.ends_with(".epub")) && self.item(doc).is_ok() {
                    return Some(doc.to_owned());
                }
                if let Ok(item) = self.item(&up)
                    && item.kind == ItemKind::Notebook
                {
                    return Some(item.path);
                }
            }
            up = paths::parent(&up).to_owned();
        }
        // The item itself, or the notebook (or PDF) the file is inside.
        let mut p = rel.to_owned();
        loop {
            if let Ok(item) = self.item(&p)
                && item.kind != ItemKind::Folder
            {
                return Some(item.path);
            }
            if let Some(doc) = p.strip_suffix(".ink")
                && (doc.ends_with(".pdf") || doc.ends_with(".epub"))
                && self.item(doc).is_ok()
            {
                return Some(doc.to_owned());
            }
            if p.is_empty() {
                return None;
            }
            p = paths::parent(&p).to_owned();
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn w(text: &str, alt: &[&str]) -> ChunkWord {
        ChunkWord {
            text: text.into(),
            alt: alt.iter().map(|a| (*a).to_owned()).collect(),
            bbox: Some([0.0, 0.0, 1.0, 1.0]),
            at_ms: None,
        }
    }

    fn terms(q: &str) -> Vec<Term> {
        query::parse(q).groups.into_iter().flatten().collect()
    }

    #[test]
    fn finds_words_phrases_and_readings() {
        let words = vec![
            w("Three", &[]),
            w("cases", &[]),
            w("of", &[]),
            w("damping.", &[]),
            w("dampimg", &["damping"]),
            w("celkern", &[]),
        ];
        assert_eq!(
            locate(&words, &terms("damping"), false, true),
            (vec![3], false)
        );
        assert_eq!(
            locate(&words, &terms("\"cases of\""), false, true),
            (vec![1, 2], false)
        );
        assert_eq!(
            locate(&words, &terms("damp*"), false, true),
            (vec![3, 4], false)
        );
        assert_eq!(locate(&words, &terms("kern"), true, true), (vec![5], true));
        let only_alt = vec![w("dampimg", &["damping"])];
        assert_eq!(
            locate(&only_alt, &terms("damping"), false, true),
            (vec![0], true)
        );
        assert_eq!(
            locate(&only_alt, &terms("damping"), false, false),
            (vec![], false)
        );
        let s = word_snippet(&words, &[3]);
        assert_eq!(s, "Three cases of \u{2}damping.\u{3} dampimg celkern");
        let long: Vec<ChunkWord> = (0..100).map(|i| w(&format!("word{i}"), &[])).collect();
        let s = word_snippet(&long, &[50]);
        assert!(s.starts_with("\u{2026}word44 "));
        assert!(s.contains("\u{2}word50\u{3}"));
        assert!(s.ends_with('\u{2026}'));
    }
}
