// SPDX-License-Identifier: GPL-3.0-or-later

//! One snapshot per preview or undo. Keep only target names and file
//! metadata, including for sealed notes that the search index omits.
use super::*;
use crate::index::link_key;
use std::collections::{HashMap, HashSet};
use std::path::PathBuf;

#[cfg(test)]
thread_local! {pub(super) static READS:std::cell::Cell<usize>=const{std::cell::Cell::new(0)};}

#[derive(PartialEq, Eq)]
struct Stamp {
    modified: std::time::SystemTime,
    size: u64,
    #[cfg(unix)]
    unix: (u64, u64, i64, i64),
}

fn stamp(path: &Path) -> Result<Stamp> {
    #[cfg(unix)]
    use std::os::unix::fs::MetadataExt;
    let m = fs::symlink_metadata(path).at(path)?;
    if m.is_symlink() {
        return Err(Error::ImportUndoUnavailable);
    }
    Ok(Stamp {
        modified: m.modified().at(path)?,
        size: m.len(),
        #[cfg(unix)]
        unix: (m.dev(), m.ino(), m.ctime(), m.ctime_nsec()),
    })
}

struct Note {
    path: PathBuf,
    stamp: Stamp,
    targets: HashSet<String>,
}
#[derive(Default)]
pub(super) struct References {
    folders: HashMap<String, (PathBuf, Stamp)>,
    notes: HashMap<String, Note>,
    mentions: HashMap<String, usize>,
    removed: HashSet<String>,
    candidates: HashSet<String>,
}

impl References {
    pub(super) fn read(lib: &Library, keys: &HashSet<&str>) -> Result<Self> {
        let mut result = Self::default();
        let tree = lib.tree();
        for (id, rel) in &tree.paths {
            if tree
                .entry(id)
                .is_some_and(|e| matches!(e.kind, ItemKind::File | ItemKind::Text))
                && keys.contains(name_key(rel).as_str())
            {
                result.candidates.insert(paths::name(rel).to_lowercase());
            }
        }
        result.scan_folder(lib, "")?;
        for (id, rel) in &tree.paths {
            if tree.entry(id).is_some_and(|e| e.kind.is_text_doc())
                && !result.notes.contains_key(rel)
                && !keys.contains(name_key(rel).as_str())
                && !lib.ignore().is_ignored(rel, false)
            {
                return Err(Error::ImportUndoUnavailable);
            }
        }
        Ok(result)
    }

    fn scan_folder(&mut self, lib: &Library, dir: &str) -> Result<()> {
        let folder = paths::fs_path(lib.root(), dir);
        let before = stamp(&folder)?;
        let (items, skipped) = lib.read_folder_checked(dir)?;
        if skipped > 0 {
            return Err(Error::ImportUndoUnavailable);
        }
        for (rel, path, kind) in items {
            if path
                .file_name()
                .and_then(|n| n.to_str())
                .map(crate::text::nfc)
                .as_deref()
                != Some(paths::name(&rel))
            {
                return Err(Error::ImportUndoUnavailable);
            }
            if kind == ItemKind::Folder {
                if !self.folders.contains_key(&rel) {
                    self.scan_folder(lib, &rel)?;
                }
            } else if kind.is_text_doc() {
                if !self.notes.contains_key(&rel) {
                    self.read_note(lib, &rel, &path)?;
                }
            } else if !self.folders.contains_key(dir) {
                if kind == ItemKind::Notebook {
                    fs::read_dir(&path).at(&path)?;
                } else {
                    fs::File::open(&path).at(&path)?;
                }
            }
        }
        if stamp(&folder)? != before {
            return Err(Error::ImportUndoUnavailable);
        }
        self.folders.insert(dir.to_owned(), (folder, before));
        Ok(())
    }

    fn read_note(&mut self, lib: &Library, rel: &str, path: &Path) -> Result<()> {
        let before = stamp(path)?;
        #[cfg(test)]
        READS.set(READS.get() + 1);
        let mut text = crate::vault::read_note_file(lib.log().vault(), path)?
            .ok_or(Error::ImportUndoUnavailable)?;
        if stamp(path)? != before {
            return Err(Error::ImportUndoUnavailable);
        }
        // A live editor may still show the previous contents of a file
        // replaced externally. Count both sets of references.
        if let Some(note) = lib.open_note_if_live(rel) {
            text.push('\n');
            text.push_str(&note.text());
        }
        let mut targets: HashSet<_> = crate::markdown::links::extract(&text)
            .links
            .into_iter()
            .map(|link| link_key(&link.target))
            .collect();
        // Preserve the conservative check for raw HTML, incomplete
        // Markdown and other references the Markdown parser cannot resolve.
        let lower = crate::text::percent_decode(&text).to_lowercase();
        targets.extend(
            self.candidates
                .iter()
                .filter(|n| lower.contains(n.as_str()))
                .map(|n| link_key(n)),
        );
        self.forget(rel);
        self.removed.remove(rel);
        for key in &targets {
            *self.mentions.entry(key.clone()).or_default() += 1;
        }
        self.notes.insert(
            rel.into(),
            Note {
                path: path.to_owned(),
                stamp: before,
                targets,
            },
        );
        Ok(())
    }

    pub(super) fn removed(&mut self, rel: &str) {
        self.removed.insert(rel.into());
        self.forget(rel);
    }

    fn forget(&mut self, rel: &str) {
        if let Some(old) = self.notes.remove(rel) {
            for key in old.targets {
                if let Some(count) = self.mentions.get_mut(&key) {
                    *count -= 1;
                }
            }
        }
    }

    fn refresh(&mut self, lib: &Library) -> Result<()> {
        let mut changed = Vec::new();
        for (rel, (path, last)) in &self.folders {
            if stamp(path)? != *last {
                changed.push(rel.clone());
            }
        }
        for dir in changed {
            self.scan_folder(lib, &dir)?;
        }
        let mut changed = Vec::new();
        for (rel, note) in &self.notes {
            if stamp(&note.path)? != note.stamp {
                changed.push((rel.clone(), note.path.clone()));
            }
        }
        for (rel, path) in changed {
            self.read_note(lib, &rel, &path)?;
        }
        Ok(())
    }

    pub(super) fn used(&mut self, lib: &Library, rel: &str, apply: bool) -> Result<bool> {
        if apply {
            self.refresh(lib)?;
        }
        let key = link_key(rel);
        if self.mentions.get(&key).is_some_and(|n| *n > 0)
            || !lib
                .dirty
                .lock()
                .unwrap_or_else(|e| e.into_inner())
                .is_empty()
            || lib
                .open_notes()
                .iter()
                .any(|(_, n)| n.has_unsaved_changes() || n.has_remote_edits())
        {
            return Ok(true);
        }
        Ok(lib
            .indexed_link_sources(&key)?
            .iter()
            .any(|p| !self.removed.contains(p)))
    }
}
