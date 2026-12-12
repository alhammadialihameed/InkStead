// SPDX-License-Identifier: GPL-3.0-or-later
//! Slide ink travels with its Markdown in a reserved trailing HTML comment.
//! A content change invalidates ink. A slide number is never a lookup key.
use super::*;
use crate::{
    Error, paths,
    tree::ItemKind,
    util::{b64_decode, b64_encode},
};
use std::collections::HashMap;

const PREFIX: &str = "\n<!-- inkstead-slide-v1 ";
pub struct SlideMarks {
    pub id: String,
    pub data: Vec<u8>,
    pub stale: bool,
    pub ambiguous: bool,
}

pub(super) fn parts(slide: &str) -> (&str, Option<(&str, &str)>) {
    if let Some((body, tail)) = slide.rsplit_once(PREFIX)
        && let Some((key, data)) = tail.strip_suffix(" -->").and_then(|s| s.split_once(' '))
        && key.len() == 64
        && key.bytes().all(|b| b.is_ascii_hexdigit())
        && !data.contains('\n')
    {
        return (body, Some((key, data)));
    }
    (slide, None)
}

fn identities(note: &str, text: &str) -> Vec<(std::ops::Range<usize>, SlideMarks)> {
    let mut counts = HashMap::new();
    let mut slides: Vec<_> = split(text)
        .into_iter()
        .map(|range| {
            let (body, stored) = parts(&text[range.clone()]);
            let mut hash = blake3::Hasher::new();
            hash.update(note.as_bytes()).update(body.as_bytes());
            let id = hash.finalize().to_hex().to_string();
            *counts.entry(id.clone()).or_insert(0usize) += 1;
            let data =
                stored.and_then(|(key, data)| if key == id { b64_decode(data) } else { None });
            (
                range,
                SlideMarks {
                    id,
                    stale: stored.is_some() && data.is_none(),
                    data: data.unwrap_or_default(),
                    ambiguous: false,
                },
            )
        })
        .collect();
    for (_, slide) in &mut slides {
        if counts[&slide.id] > 1 {
            slide.ambiguous = true;
            slide.data.clear();
        }
    }
    slides
}

impl Library {
    /// In deck order, for the supplied presentation snapshot only.
    pub fn slide_marks(&self, path: &str, text: &str) -> Result<Vec<SlideMarks>> {
        let path = paths::normalize(path)?;
        let _guard = self.lock_tree();
        let tree = self.tree();
        let id = tree
            .id_at(&path)
            .filter(|id| tree.entry(id).is_some_and(|e| e.kind == ItemKind::Note))
            .ok_or_else(|| Error::NotFound("note".into()))?;
        if self.note_snapshot(id, &path)? != text {
            return Err(Error::InvalidArgument("presentation has changed".into()));
        }
        Ok(identities(id.as_str(), text)
            .into_iter()
            .map(|(_, m)| m)
            .collect())
    }

    /// Store opaque drawing bytes. Empty clears the marks on this slide.
    pub fn save_slide_marks(&self, path: &str, key: &str, data: &[u8]) -> Result<()> {
        let path = paths::normalize(path)?;
        let _guard = self.lock_tree();
        let tree = self.tree();
        let id = tree
            .id_at(&path)
            .filter(|id| tree.entry(id).is_some_and(|e| e.kind == ItemKind::Note))
            .ok_or_else(|| Error::NotFound("note".into()))?;
        self.check_note_access(id, &path)?;
        let note = self.open_note(&path)?;
        let doc = note.doc_id();
        let changed = note.edit_text(|text| {
            let (range, _) = identities(id.as_str(), text)
                .into_iter()
                .find(|(_, m)| m.id == key && !m.ambiguous)
                .ok_or_else(|| Error::InvalidArgument("slide changed or ambiguous".into()))?;
            let slide = &text[range.clone()];
            let start = range.start + parts(slide).0.len();
            let marker = if data.is_empty() {
                String::new()
            } else {
                format!("{PREFIX}{key} {} -->", b64_encode(data).replace('-', "+"))
            };
            if text[start..range.end] == marker {
                return Ok(vec![]);
            }
            self.history
                .checkpoint(&doc, text, crate::VersionReason::BeforeChange)?;
            let map = Utf16Map::new(text);
            Ok(vec![(
                map.at(start),
                map.at(range.end) - map.at(start),
                marker,
            )])
        })?;
        if changed {
            note.save()?;
        }
        Ok(())
    }
}
