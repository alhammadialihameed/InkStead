// SPDX-License-Identifier: GPL-3.0-or-later
use super::*;
use crate::{
    docann::{AnnDoc, ann_doc_id},
    tree::ItemKind,
};

pub struct ReadingPosition {
    /// Zero-based. EPUB carries a fraction only.
    pub page: Option<u32>,
    pub total: Option<u32>,
    pub fraction: Option<f64>,
}

impl Library {
    /// Read the synced position without opening a reader or creating sidecars.
    /// Notebook positions only survive while a device still points at the book.
    pub fn reading_position(&self, path: &str) -> Result<Option<ReadingPosition>> {
        let rel = crate::paths::normalize(path)?;
        let _guard = self.lock_tree();
        let tree = self.tree();
        let Some(id) = tree.id_at(&rel) else {
            return Ok(None);
        };
        if (self.in_encrypted_folder(&rel) || crate::vault::is_encrypted_path(&rel))
            && !self.encryption_unlocked()
        {
            return Err(Error::Locked);
        }
        if let Some(entry) = tree.entry(id).filter(|e| e.kind == ItemKind::Notebook) {
            let Some(book) = &entry.notebook else {
                return Ok(None);
            };
            if self.log.vault().book_closed(book) {
                return Err(Error::Locked);
            }
            self.log.require_document_write(&format!("book:{book}"))?;
            let pos = self
                .settings
                .get(&self.log)?
                .positions()
                .into_iter()
                .filter(|p| p.item == id.as_str() && p.page.is_some())
                .max_by_key(|p| p.at_ms);
            let Some(page) = pos.and_then(|p| p.page) else {
                return Ok(None);
            };
            let file =
                crate::paths::fs_path(self.root(), &rel).join(crate::doc::notebook::BOOK_FILE);
            let mut book =
                crate::book::BookFile::parse(&crate::vault::files::read_file(&file)?, &file)?;
            book.pages.retain(|p| p.deleted_at.is_none());
            book.pages
                .sort_by(|a, b| a.order.cmp(&b.order).then_with(|| a.id.cmp(&b.id)));
            return Ok(book
                .pages
                .iter()
                .position(|p| p.id.as_str() == page)
                .map(|i| ReadingPosition {
                    page: Some(i as u32),
                    total: Some(book.pages.len() as u32),
                    fraction: None,
                }));
        }
        let lower = rel.to_ascii_lowercase();
        if !lower.ends_with(".pdf") && !lower.ends_with(".epub") {
            return Ok(None);
        }
        let ann = AnnDoc::load(&self.log, ann_doc_id(id))?;
        Ok(ann.latest_position().map(|pos| ReadingPosition {
            page: pos.page,
            total: None,
            fraction: Some(pos.progression),
        }))
    }
}
