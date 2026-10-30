// SPDX-License-Identifier: GPL-3.0-or-later

//! Token estimates and passages.
//!
//! A passage is a few hundred tokens of one item that stay together under
//! one anchor: a paragraph group under a heading, a page of handwriting, a
//! PDF page. Passages are what the model cites by number and what the
//! question index stores. Summaries group passages into chunks of about
//! 3,000 tokens with 200 tokens of overlap (AUD-16 step 4).

use super::sources::{Anchor, Segment, SourceKind};

/// Passages for summaries and questions, in tokens.
pub const PASSAGE_TOKENS: u32 = 350;
/// Summary chunks (AUD-16).
pub const CHUNK_TOKENS: u32 = 3000;
pub const CHUNK_OVERLAP: u32 = 200;

/// An estimate of the tokens `text` takes. Tokenizers differ per model;
/// this errs on the high side so a request fits: about four characters per
/// token for Latin text, two and a half for Arabic and other scripts, one
/// per character for Chinese, Japanese and Korean.
pub fn estimate_tokens(text: &str) -> u32 {
    let mut quarters: u64 = 0;
    for c in text.chars() {
        quarters += if c.is_ascii() {
            1
        } else if is_cjk(c) {
            4
        } else {
            2
        };
    }
    u32::try_from(quarters.div_ceil(4)).unwrap_or(u32::MAX)
}

fn is_cjk(c: char) -> bool {
    matches!(c as u32,
        0x3040..=0x30FF | 0x3400..=0x4DBF | 0x4E00..=0x9FFF | 0xAC00..=0xD7AF | 0xF900..=0xFAFF)
}

/// Words, for the "under 100 words" check (AUD-16).
pub fn word_count(text: &str) -> usize {
    text.split_whitespace()
        .filter(|w| w.chars().any(char::is_alphanumeric))
        .count()
}

/// A numbered piece of text the model can cite.
#[derive(Clone, Debug, PartialEq)]
pub struct Passage {
    /// Stable for the same text at the same place.
    pub id: String,
    /// The item path.
    pub path: String,
    pub kind: SourceKind,
    pub anchor: Anchor,
    pub text: String,
    pub tokens: u32,
}

pub(crate) fn passage_id(path: &str, anchor: &Anchor, text: &str) -> String {
    let mut h = blake3::Hasher::new();
    h.update(path.as_bytes());
    h.update(b"\0");
    h.update(format!("{anchor:?}").as_bytes());
    h.update(b"\0");
    h.update(text.as_bytes());
    crate::util::hex(&h.finalize().as_bytes()[..10])
}

/// Segments stay in one passage only under the same heading, on the same
/// page or in the same recording.
fn same_place(a: &Anchor, b: &Anchor) -> bool {
    match (a, b) {
        (Anchor::Line { heading: x, .. }, Anchor::Line { heading: y, .. }) => x == y,
        (Anchor::Page { page_id: x, .. }, Anchor::Page { page_id: y, .. }) => x == y,
        (Anchor::DocPage { page: x, .. }, Anchor::DocPage { page: y, .. }) => x == y,
        (Anchor::Time { recording: x, .. }, Anchor::Time { recording: y, .. }) => x == y,
        (Anchor::Selection, Anchor::Selection) => true,
        _ => false,
    }
}

/// Splits text that is longer than `max` tokens at word boundaries.
fn split_long(text: &str, max: u32) -> Vec<String> {
    if estimate_tokens(text) <= max {
        return vec![text.to_owned()];
    }
    let mut out = Vec::new();
    let mut current = String::new();
    for word in text.split_inclusive(char::is_whitespace) {
        if !current.is_empty() && estimate_tokens(&current) + estimate_tokens(word) > max {
            out.push(std::mem::take(&mut current));
        }
        current.push_str(word);
    }
    if !current.trim().is_empty() {
        out.push(current);
    }
    out
}

/// Joins the segments of one item into passages of at most `max` tokens.
pub fn passages(path: &str, segments: &[Segment], max: u32) -> Vec<Passage> {
    let mut out: Vec<Passage> = Vec::new();
    let mut open: Option<(SourceKind, Anchor, String)> = None;
    let close = |open: &mut Option<(SourceKind, Anchor, String)>, out: &mut Vec<Passage>| {
        if let Some((kind, anchor, text)) = open.take() {
            let text = text.trim().to_owned();
            if !text.is_empty() {
                out.push(Passage {
                    id: passage_id(path, &anchor, &text),
                    path: path.to_owned(),
                    kind,
                    tokens: estimate_tokens(&text),
                    anchor,
                    text,
                });
            }
        }
    };
    for seg in segments {
        for piece in split_long(&seg.text, max) {
            let fits = open.as_ref().is_some_and(|(kind, anchor, text)| {
                *kind == seg.kind
                    && same_place(anchor, &seg.anchor)
                    && estimate_tokens(text) + estimate_tokens(&piece) < max
            });
            if fits {
                if let Some((_, _, text)) = open.as_mut() {
                    text.push('\n');
                    text.push_str(&piece);
                }
            } else {
                close(&mut open, &mut out);
                open = Some((seg.kind, seg.anchor.clone(), piece));
            }
        }
    }
    close(&mut open, &mut out);
    out
}

/// Groups passages into chunks of about `max` tokens; each chunk after the
/// first starts with the passages that make up the last `overlap` tokens
/// of the one before. Returns index ranges into `passages`.
pub fn chunks(passages: &[Passage], max: u32, overlap: u32) -> Vec<std::ops::Range<usize>> {
    let mut out = Vec::new();
    let mut start = 0;
    while start < passages.len() {
        let mut end = start;
        let mut total = 0;
        while end < passages.len() && (end == start || total + passages[end].tokens <= max) {
            total += passages[end].tokens;
            end += 1;
        }
        out.push(start..end);
        if end >= passages.len() {
            break;
        }
        // Step back over the overlap, but always move forward.
        let mut back = end;
        let mut kept = 0;
        while back > start + 1 && kept + passages[back - 1].tokens <= overlap {
            kept += passages[back - 1].tokens;
            back -= 1;
        }
        start = back.max(start + 1);
    }
    out
}
