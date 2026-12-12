// SPDX-License-Identifier: GPL-3.0-or-later
use super::*;

pub struct TagRemoval {
    pub matched: u32,
    pub changed: Vec<String>,
    pub pending: Vec<String>,
    pub locked: Vec<String>,
    pub failed: Vec<String>,
}

impl Library {
    /// Pending paths are exact preview matches. Locked paths cannot be checked.
    pub fn remove_tag_everywhere(
        &self,
        tag: &str,
        descendants: bool,
        preview: bool,
    ) -> Result<TagRemoval> {
        let edit = TagEdit {
            source: source_key(tag)?,
            target: None,
            descendants,
        };
        let _guard = self.lock_tree();
        if !preview {
            self.after_reconcile(&self.scan_external_locked()?);
        }
        let tree = self.tree();
        let mut report = TagRemoval {
            matched: 0,
            changed: vec![],
            pending: vec![],
            locked: vec![],
            failed: vec![],
        };
        let mut notes: Vec<_> = tree
            .paths
            .iter()
            .filter(|(id, _)| tree.entry(id).is_some_and(|e| e.kind == ItemKind::Note))
            .collect();
        notes.sort_unstable_by_key(|(_, path)| *path);
        for (id, path) in notes {
            let result = (|| {
                let text = self.note_snapshot(id, path)?;
                if edit.edits(&text)?.is_empty() {
                    return Ok(false);
                }
                report.matched += 1;
                if preview {
                    Ok(true)
                } else {
                    self.edit_note_tag(id, path, &edit)
                }
            })();
            match result {
                Ok(false) => continue,
                Ok(true) if preview => &mut report.pending,
                Ok(true) => &mut report.changed,
                Err(Error::Locked) => &mut report.locked,
                Err(_) => &mut report.failed,
            }
            .push(path.clone());
        }
        Ok(report)
    }

    pub(crate) fn note_snapshot(&self, id: &ItemId, path: &str) -> Result<String> {
        self.classified_note_snapshot(self.log().protection(&note_doc_id(id), true)?, path)
    }

    pub(crate) fn classified_note_snapshot(
        &self,
        protection: Protection,
        path: &str,
    ) -> Result<String> {
        self.check_note_access(protection, path)?;
        if let Some(note) = self.open_note_if_live(path) {
            return Ok(note.text());
        }
        vault::read_note_file(self.log().vault(), &paths::fs_path(self.root(), path))?
            .ok_or_else(|| Error::NotFound("note".into()))
    }
}
