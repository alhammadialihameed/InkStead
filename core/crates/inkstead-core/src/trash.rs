// SPDX-License-Identifier: GPL-3.0-or-later

//! The trash (ORG-05): `.inkstead/trash/<id>/<name>` holds the trashed item
//! and `.inkstead/trash/<id>.json` where it came from. Other apps no longer
//! see it; the apps purge entries older than 30 days.
//!
//! A deleted recording (M5, AUD-06) is an entry `a-<ULID>` (the ULID of
//! its `r_<ULID>`) holding its audio file, metadata and transcript; its
//! JSON names the notebook, the recording and its title.

use std::fs;
use std::path::PathBuf;

use serde::{Deserialize, Serialize};

use crate::error::{Error, IoContext, Result};
use crate::ids::ItemId;
use crate::library::{INKSTEAD_DIR, Library};
use crate::paths;
use crate::text::nfc;
use crate::tree::{ItemKind, LibraryItem};
use crate::util::{mtime_ms, now_ms, to_pretty_json, unique_name, write_atomic};

/// Folder of the trash inside [`INKSTEAD_DIR`].
pub const TRASH_DIR: &str = "trash";
/// Days an entry stays in the trash by default.
pub const RETENTION_DAYS: u32 = 30;
const DAY_MS: i64 = 86_400_000;
const TRASH_FORMAT: u64 = 1;
/// Key in the entry's JSON for the recents it had: `[[path, openedMs], ...]`.
const RECENT_KEY: &str = "recent";

/// One item in the trash.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct TrashEntry {
    /// The item id (`i-<ULID>`), or `t-<ULID>` for entries trashed
    /// before the manifest existed.
    pub id: String,
    /// Display name, as in [`LibraryItem::name`].
    pub name: String,
    pub kind: ItemKind,
    /// Item path of the folder it was in.
    pub original_parent: String,
    pub trashed_ms: i64,
    /// Whole days until the 30-day purge, rounded up; 0 when due.
    pub days_left: u32,
    /// A protected source or descendant while the vault is closed.
    pub locked: bool,
}

/// `.inkstead/trash/<id>.json`.
#[derive(Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
struct TrashMeta {
    format: u64,
    /// The file or folder name inside `<id>/`.
    name: String,
    kind: String,
    original_parent: String,
    trashed_ms: i64,
    device: String,
    #[serde(flatten)]
    extra: serde_json::Map<String, serde_json::Value>,
}

fn valid_id(id: &str) -> bool {
    (id.starts_with("t-") || id.starts_with("i-") || id.starts_with("a-"))
        && id.len() <= 64
        && id[2..]
            .chars()
            .all(|c| c.is_ascii_alphanumeric() || c == '_' || c == '-')
}

fn days_left(trashed_ms: i64, now: i64) -> u32 {
    let due = trashed_ms + i64::from(RETENTION_DAYS) * DAY_MS;
    let left = due - now;
    if left <= 0 {
        0
    } else {
        ((left + DAY_MS - 1) / DAY_MS).min(i64::from(RETENTION_DAYS)) as u32
    }
}

impl Library {
    pub(crate) fn trash_dir(&self) -> PathBuf {
        self.root().join(INKSTEAD_DIR).join(TRASH_DIR)
    }

    fn read_meta(&self, id: &str) -> Option<TrashMeta> {
        let path = self.trash_dir().join(format!("{id}.json"));
        let bytes = fs::read(path).ok()?;
        serde_json::from_slice(&bytes).ok()
    }

    /// The entry for `id`. An entry folder without its JSON file (written by
    /// a crash in between) is still listed, as an item from the root.
    pub(crate) fn trash_entry(&self, id: &str, now: i64) -> Option<(TrashEntry, PathBuf)> {
        let dir = self.trash_dir().join(id);
        let meta = self.read_meta(id);
        let name = match &meta {
            Some(m) => m.name.clone(),
            None => fs::read_dir(&dir)
                .ok()?
                .filter_map(|e| e.ok())
                .map(|e| nfc(&e.file_name().to_string_lossy()))
                .find(|n| !n.starts_with('.'))?,
        };
        let item_path = dir.join(&name);
        let fs_meta = fs::symlink_metadata(&item_path).ok()?;
        let kind = meta
            .as_ref()
            .and_then(|m| ItemKind::parse(&m.kind))
            .unwrap_or(if fs_meta.is_dir() {
                ItemKind::Folder
            } else if name.ends_with(".md") {
                ItemKind::Note
            } else if crate::tree::is_text_name(&name) {
                ItemKind::Text
            } else {
                ItemKind::File
            });
        let recording_book = meta
            .as_ref()
            .filter(|_| id.starts_with("a-"))
            .and_then(|m| m.extra.get("notebook"))
            .and_then(|v| v.as_str());
        let locked = self.trash_locked(id, recording_book);
        let title = meta
            .as_ref()
            .and_then(|m| m.extra.get("title"))
            .and_then(|t| t.as_str())
            .filter(|_| !locked && id.starts_with("a-"));
        let display = match kind {
            ItemKind::Note => name.strip_suffix(".md").unwrap_or(&name).to_owned(),
            ItemKind::Notebook if locked => name.strip_suffix(".ink").unwrap_or(&name).to_owned(),
            ItemKind::Notebook => {
                let book = item_path.join(crate::doc::notebook::BOOK_FILE);
                fs::read(&book)
                    .ok()
                    .and_then(|b| crate::book::BookFile::parse(&b, &book).ok())
                    .map(|b| b.title)
                    .unwrap_or_else(|| name.strip_suffix(".ink").unwrap_or(&name).to_owned())
            }
            _ => name.clone(),
        };
        let display = title.map_or(display, str::to_owned);
        let trashed_ms = meta
            .as_ref()
            .map(|m| m.trashed_ms)
            .unwrap_or_else(|| fs::metadata(&dir).map(|m| mtime_ms(&m)).unwrap_or(now));
        Some((
            TrashEntry {
                id: id.to_owned(),
                name: display,
                kind,
                original_parent: match meta {
                    Some(m) => m.original_parent,
                    None => self.manifest_original_parent(id).unwrap_or_default(),
                },
                trashed_ms,
                days_left: days_left(trashed_ms, now),
                locked,
            },
            item_path,
        ))
    }

    /// Writes `.inkstead/trash/<id>.json` for an item the core moves to
    /// the trash.
    pub(crate) fn write_trash_json(
        &self,
        id: &str,
        name: &str,
        kind: ItemKind,
        original_parent: &str,
        trashed_ms: i64,
        device: &str,
    ) -> Result<()> {
        let mut extra = serde_json::Map::new();
        // Recents come back on restore, so they are kept with the entry.
        let old = paths::join(original_parent, name);
        let recents = self.recents_within(&old);
        if !recents.is_empty() {
            extra.insert(RECENT_KEY.to_owned(), serde_json::json!(recents));
        }
        self.write_meta(id, name, kind, original_parent, trashed_ms, device, extra)
    }

    /// Writes `.inkstead/trash/<id>.json` for an entry that is not a
    /// library item (a recording), with its own fields in `extra`.
    pub(crate) fn write_trash_meta(
        &self,
        id: &str,
        name: &str,
        kind: ItemKind,
        original_parent: &str,
        trashed_ms: i64,
        extra: serde_json::Map<String, serde_json::Value>,
    ) -> Result<()> {
        let device = self.device_id().to_string();
        self.write_meta(id, name, kind, original_parent, trashed_ms, &device, extra)
    }

    /// The fields of an entry's JSON this module does not use itself.
    pub(crate) fn trash_extra(
        &self,
        id: &str,
    ) -> Option<serde_json::Map<String, serde_json::Value>> {
        self.read_meta(id).map(|m| m.extra)
    }

    #[allow(clippy::too_many_arguments)]
    fn write_meta(
        &self,
        id: &str,
        name: &str,
        kind: ItemKind,
        original_parent: &str,
        trashed_ms: i64,
        device: &str,
        extra: serde_json::Map<String, serde_json::Value>,
    ) -> Result<()> {
        let meta = TrashMeta {
            format: TRASH_FORMAT,
            name: name.to_owned(),
            kind: kind.as_str().to_owned(),
            original_parent: original_parent.to_owned(),
            trashed_ms,
            device: device.to_owned(),
            extra,
        };
        let json = serde_json::to_value(&meta).unwrap_or(serde_json::Value::Null);
        fs::create_dir_all(self.trash_dir()).at(self.trash_dir())?;
        write_atomic(
            &self.trash_dir().join(format!("{id}.json")),
            to_pretty_json(&json).as_bytes(),
        )
    }

    /// Where a trashed item came from, by the manifest.
    fn manifest_original_parent(&self, id: &str) -> Option<String> {
        let tree = self.tree();
        let entry = tree.entry(&ItemId::parse(id).ok()?)?;
        let parent = entry.original_parent.as_ref().or(entry.parent.as_ref())?;
        tree.path(parent).map(str::to_owned)
    }

    /// Both ordinary trash and conditional import undo use the same
    /// replicated ORG-05 change. The caller holds the tree lock.
    pub(crate) fn commit_trash(&self, id: &ItemId, sv: &str, trashed_ms: i64) -> Result<()> {
        let tree = self.tree();
        let parent = tree.entry(id).and_then(|e| e.parent.as_ref());
        self.manifest.trash(
            id,
            trashed_ms,
            sv,
            self.device_id().as_str(),
            parent,
            crate::crdt::origin::LOCAL_UI,
        );
        self.commit_manifest()
    }

    /// Moves an item to the trash. Links to it are left as they are (they
    /// show as missing until it is restored). Other devices move it to
    /// their trash too; an edit made there before they learn of it brings
    /// it back (ORG-05).
    pub fn trash_item(&self, path: &str) -> Result<TrashEntry> {
        let _guard = self.lock_tree();
        let item: LibraryItem = self.item(path)?;
        if item.path.is_empty() {
            return Err(Error::InvalidArgument(
                "the library root cannot be trashed".into(),
            ));
        }
        let id = self
            .id_locked(&item.path)
            .ok_or_else(|| Error::NotFound(format!("item {}", item.path)))?;
        for (_, note) in self.open_notes_within(&item.path) {
            note.save()?;
        }
        for book in self.open_notebooks() {
            let book = book.lock().unwrap_or_else(|e| e.into_inner());
            if book
                .dir()
                .starts_with(paths::fs_path(self.root(), &item.path))
            {
                book.save()?;
            }
        }
        let tree = self.tree();
        let sv = self.trash_state_vectors(&tree, &id)?;
        let trashed_ms = now_ms();
        self.commit_trash(&id, &sv, trashed_ms)?;
        let report = self.apply_tree(&std::collections::HashSet::new())?;
        self.after_reconcile(&report);
        self.index_refresh(&[item.path.as_str()]);
        self.remove_recents(&item.path);
        Ok(TrashEntry {
            id: id.to_string(),
            name: item.name,
            kind: item.kind,
            original_parent: item.parent,
            trashed_ms,
            days_left: RETENTION_DAYS,
            locked: self.trash_locked(id.as_str(), None),
        })
    }

    /// The trash, most recently trashed first.
    pub fn list_trash(&self) -> Result<Vec<TrashEntry>> {
        let dir = self.trash_dir();
        let entries = match fs::read_dir(&dir) {
            Ok(e) => e,
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => return Ok(Vec::new()),
            Err(e) => return Err(e).at(&dir),
        };
        let now = now_ms();
        let mut out: Vec<TrashEntry> = entries
            .filter_map(|e| e.ok())
            .filter(|e| e.file_type().is_ok_and(|t| t.is_dir()))
            .filter_map(|e| e.file_name().to_str().map(str::to_owned))
            .filter(|id| valid_id(id))
            .filter_map(|id| self.trash_entry(&id, now).map(|(e, _)| e))
            .collect();
        out.sort_by(|a, b| {
            b.trashed_ms
                .cmp(&a.trashed_ms)
                .then_with(|| a.id.cmp(&b.id))
        });
        Ok(out)
    }

    /// Puts an item back in its original folder, or in the root when that
    /// folder is gone. A taken name gets " (2)", " (3)", ...
    pub fn restore_trash(&self, id: &str) -> Result<LibraryItem> {
        if !valid_id(id) {
            return Err(Error::InvalidArgument(format!("{id:?} is not a trash id")));
        }
        if id.starts_with("a-") {
            return self.restore_recording(id);
        }
        let _guard = self.lock_tree();
        if id.starts_with("t-") {
            return self.restore_legacy(id);
        }
        let item_id = ItemId::parse(id)
            .map_err(|_| Error::InvalidArgument(format!("{id:?} is not a trash id")))?;
        let tree = self.tree();
        let entry = tree
            .entry(&item_id)
            .filter(|e| e.trashed_at.is_some())
            .cloned()
            .ok_or_else(|| Error::NotFound(format!("trash entry {id}")))?;
        let recents: Vec<(String, i64)> = self
            .read_meta(id)
            .and_then(|m| m.extra.get(RECENT_KEY).cloned())
            .and_then(|v| serde_json::from_value(v).ok())
            .unwrap_or_default();
        let old_parent = self
            .read_meta(id)
            .map(|m| m.original_parent)
            .unwrap_or_default();
        let parent = entry.original_parent.clone().filter(|p| {
            tree.path(p).is_some() && tree.entry(p).is_some_and(|e| e.kind == ItemKind::Folder)
        });
        // A name taken in the folder meanwhile gets " (2)", " (3)", ...
        let folder = parent.as_ref().and_then(|p| tree.path(p)).unwrap_or("");
        self.check_trashed_arrival_locked(&tree, &item_id, folder)?;
        let dir = paths::fs_path(self.root(), folder);
        let base = crate::manifest::disk_name(entry.kind, &entry.name);
        let taken = |name: &str| {
            tree.id_at(&paths::join(folder, name)).is_some()
                || fs::symlink_metadata(dir.join(name)).is_ok()
        };
        let mut n = 1;
        let name = loop {
            let candidate = crate::manifest::numbered(entry.kind, &base, n);
            if !taken(&candidate) {
                break candidate;
            }
            n += 1;
        };
        if name != entry.name {
            self.manifest
                .set_name(&item_id, &name, crate::crdt::origin::LOCAL_UI);
        }
        self.manifest.untrash(
            &item_id,
            parent.as_ref(),
            &self.hlc.now(),
            crate::crdt::origin::LOCAL_UI,
        );
        self.commit_manifest()?;
        let report = self.apply_tree(&std::collections::HashSet::new())?;
        self.after_reconcile(&report);
        let rel = self
            .tree()
            .path(&item_id)
            .map(str::to_owned)
            .ok_or_else(|| Error::NotFound(format!("trash entry {id}")))?;
        let _ = fs::remove_file(self.trash_dir().join(format!("{id}.json")));
        let _ = fs::remove_dir_all(self.trash_dir().join(id));
        // Back into a folder that was encrypted meanwhile: encrypted now.
        // While locked it can't be, and comes back as it went.
        let rel = match self.seal_arrival_locked(&rel) {
            Err(Error::Locked) => rel,
            r => r?,
        };
        self.index_refresh(&[rel.as_str()]);
        let old = paths::join(&old_parent, &entry.name);
        let recents: Vec<(String, i64)> = recents
            .into_iter()
            .filter_map(|(p, at)| paths::rebase(&p, &old, &rel).map(|p| (p, at)))
            .collect();
        self.add_recents(&recents);
        self.item(&rel)
    }

    /// Restores an entry trashed before the manifest existed: the files go
    /// back and are read like items added outside Inkstead.
    fn restore_legacy(&self, id: &str) -> Result<LibraryItem> {
        let (entry, from) = self
            .trash_entry(id, now_ms())
            .ok_or_else(|| Error::NotFound(format!("trash entry {id}")))?;
        let parent = match self.item(&entry.original_parent) {
            Ok(p) if p.kind == ItemKind::Folder => p.path,
            _ => String::new(),
        };
        self.check_legacy_trashed_arrival_locked(entry.kind, &from, &parent)?;
        let dir = paths::fs_path(self.root(), &parent);
        let name = from
            .file_name()
            .map(|n| nfc(&n.to_string_lossy()))
            .unwrap_or_default();
        let (stem, suffix) = match entry.kind {
            ItemKind::Folder => (name.clone(), String::new()),
            ItemKind::Notebook => (
                name.strip_suffix(".ink").unwrap_or(&name).to_owned(),
                ".ink".to_owned(),
            ),
            _ => match paths::split_ext(&name) {
                (s, Some(e)) => (s.to_owned(), format!(".{e}")),
                (s, None) => (s.to_owned(), String::new()),
            },
        };
        let new_name = unique_name(&dir, &stem, &suffix)?;
        let target = dir.join(&new_name);
        let recents: Vec<(String, i64)> = self
            .read_meta(id)
            .and_then(|m| m.extra.get(RECENT_KEY).cloned())
            .and_then(|v| serde_json::from_value(v).ok())
            .unwrap_or_default();
        fs::rename(&from, &target).at(&target)?;
        let rel = paths::join(&parent, &new_name);
        let _ = fs::remove_file(self.trash_dir().join(format!("{id}.json")));
        let _ = fs::remove_dir_all(self.trash_dir().join(id));
        let report = self.scan_external_locked()?;
        self.after_reconcile(&report);
        self.index_refresh(&[rel.as_str()]);
        let old = paths::join(&entry.original_parent, &name);
        let recents: Vec<(String, i64)> = recents
            .into_iter()
            .filter_map(|(p, at)| paths::rebase(&p, &old, &rel).map(|p| (p, at)))
            .collect();
        self.add_recents(&recents);
        self.item(&rel)
    }

    /// Deletes one trash entry for good.
    pub fn delete_trash(&self, id: &str) -> Result<()> {
        let _guard = self.lock_tree();
        if !valid_id(id) {
            return Err(Error::InvalidArgument(format!("{id:?} is not a trash id")));
        }
        let dir = self.trash_dir().join(id);
        let known = ItemId::parse(id)
            .ok()
            .filter(|i| self.tree().entry(i).is_some_and(|e| e.trashed_at.is_some()));
        if !dir.exists() && known.is_none() {
            return Err(Error::NotFound(format!("trash entry {id}")));
        }
        self.forget_trashed(id)?;
        self.remove_trash_files(id)
    }

    /// Removes a trashed item and everything inside it from the manifest,
    /// so other devices delete it too.
    fn forget_trashed(&self, id: &str) -> Result<()> {
        let Ok(item) = ItemId::parse(id) else {
            return Ok(());
        };
        let tree = self.tree();
        if tree.entry(&item).is_none_or(|e| e.trashed_at.is_none()) {
            return Ok(());
        }
        // Deleted for good: the versions of its notes go too.
        for doc in self.docs_of(&tree, &item)? {
            self.history().forget(&doc)?;
        }
        // And the versions of the annotations and ink of its documents.
        for sub in tree.subtree(&item) {
            // A web note's fetched paragraphs (DOC-16): only now, so Restore
            // still finds them.
            self.remove_setting(&format!(
                "{}{sub}",
                crate::document::webnote::FETCH_KEY_PREFIX
            ))?;
            if tree
                .entry(&sub)
                .is_some_and(|e| e.kind == crate::tree::ItemKind::File)
            {
                self.history().forget(&crate::docann::ann_doc_id(&sub))?;
                let ink = crate::document::ink_notebook_id(&sub);
                for page in self.notebook_page_ids(&ink)? {
                    self.history()
                        .forget(&crate::doc::page::page_doc_id(&page))?;
                }
            }
        }
        self.manifest
            .remove(&tree.subtree(&item), crate::crdt::origin::LOCAL_UI);
        self.commit_manifest()?;
        self.cache.remove_item(id)?;
        self.notify(crate::library::ChangeKind::Tree, None);
        Ok(())
    }

    /// Removes an entry's files (after a recording was restored).
    pub(crate) fn remove_trash_entry(&self, id: &str) -> Result<()> {
        self.remove_trash_files(id)
    }

    fn remove_trash_files(&self, id: &str) -> Result<()> {
        self.cache.remove(&format!("undo-restore:{id}"))?;
        let dir = self.trash_dir().join(id);
        match fs::remove_dir_all(&dir) {
            Ok(()) => {}
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => {}
            Err(e) => return Err(e).at(&dir),
        }
        let json = self.trash_dir().join(format!("{id}.json"));
        match fs::remove_file(&json) {
            Ok(()) => Ok(()),
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(()),
            Err(e) => Err(e).at(&json),
        }
    }

    /// Deletes every trash entry for good.
    pub fn empty_trash(&self) -> Result<()> {
        let entries = self.list_trash()?;
        let _guard = self.lock_tree();
        for entry in entries {
            self.forget_trashed(&entry.id)?;
            self.remove_trash_files(&entry.id)?;
        }
        Ok(())
    }

    /// Deletes the entries trashed more than `retention_days` days ago and
    /// returns how many. The apps call it with 30 when a library opens.
    /// Safe to run on two devices at once.
    pub fn purge_trash(&self, retention_days: u32) -> Result<u32> {
        let entries = self.list_trash()?;
        let _guard = self.lock_tree();
        let cutoff = now_ms() - i64::from(retention_days) * DAY_MS;
        let mut purged = 0;
        for entry in entries.iter().filter(|e| e.trashed_ms <= cutoff) {
            self.forget_trashed(&entry.id)?;
            self.remove_trash_files(&entry.id)?;
            purged += 1;
        }
        Ok(purged)
    }

    /// Test hook: pretends an entry was trashed at `trashed_ms`.
    #[doc(hidden)]
    pub fn set_trashed_ms_for_test(&self, id: &str, trashed_ms: i64) -> Result<()> {
        let mut meta = self
            .read_meta(id)
            .ok_or_else(|| Error::NotFound(format!("trash entry {id}")))?;
        meta.trashed_ms = trashed_ms;
        let json = serde_json::to_value(&meta).unwrap_or(serde_json::Value::Null);
        write_atomic(
            &self.trash_dir().join(format!("{id}.json")),
            to_pretty_json(&json).as_bytes(),
        )
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn counting_days() {
        let now = 100 * DAY_MS;
        assert_eq!(days_left(now, now), 30);
        assert_eq!(days_left(now - DAY_MS / 2, now), 30);
        assert_eq!(days_left(now - 7 * DAY_MS, now), 23);
        assert_eq!(days_left(now - 30 * DAY_MS, now), 0);
        assert!(valid_id("t-01ABC"));
        assert!(!valid_id("t-../x"));
        assert!(!valid_id("x"));
    }
}
