// SPDX-License-Identifier: GPL-3.0-or-later
use super::*;
use serde::{Deserialize, de::IgnoredAny};
use std::collections::BTreeSet;

// Inspect the arrays without decoding point streams or creating page editors.
#[derive(Deserialize, Default)]
struct Marks {
    #[serde(default)]
    strokes: Vec<IgnoredAny>,
    #[serde(default)]
    objects: Vec<IgnoredAny>,
}

impl Document {
    /// Zero-based PDF pages with Inkstead annotations or ink, excluding empty
    /// companion pages, bookmarks and inserted notebook pages.
    pub fn annotated_pages(&self) -> Result<Vec<u32>> {
        let count = self.pdf()?.page_count();
        self.log.require_document_write(&ann_doc_id(&self.item))?;
        let mut pages: BTreeSet<_> = lock(&self.ann)
            .annotations()
            .into_iter()
            .filter_map(|a| a.page)
            .collect();
        let dir = companion(&self.abs(), ".ink");
        let ink = lock(&self.ink).clone();
        let book = ink.as_ref().map(|b| lock(b));
        let entries = if let Some(nb) = &book {
            nb.pages()
        } else {
            let path = dir.join(BOOK_FILE);
            match crate::vault::files::read_file(&path) {
                Ok(bytes) => crate::book::BookFile::parse(&bytes, &path)?.pages,
                Err(Error::Io { source, .. }) if source.kind() == std::io::ErrorKind::NotFound => {
                    vec![]
                }
                Err(e) => return Err(e),
            }
        };
        for entry in entries.into_iter().filter(|e| e.deleted_at.is_none()) {
            let Some(index) = page_of_ink_id(entry.id.as_str()) else {
                continue;
            };
            if pages.contains(&index) || (count != 0 && index >= count) {
                continue;
            }
            self.log
                .require_document_write(&crate::doc::page::page_doc_id(&entry.id))?;
            let marked = if let Some(ed) = book.as_ref().and_then(|b| b.cached_editor(&entry.id)) {
                let ed = lock(&ed);
                ed.page().stroke_count() != 0 || !ed.page().objects().is_empty()
            } else {
                let path = dir.join(format!("{}.inkj", entry.id));
                let bytes = crate::vault::files::read_file(&path)?;
                let marks: Marks = serde_json::from_slice(&bytes)
                    .map_err(|source| Error::Json { path, source })?;
                !marks.strokes.is_empty() || !marks.objects.is_empty()
            };
            if marked {
                pages.insert(index);
            }
        }
        Ok(pages
            .into_iter()
            .filter(|&p| count == 0 || p < count)
            .collect())
    }
}
