// SPDX-License-Identifier: GPL-3.0-or-later

//! The trash (ORG-05): `.inkstead/trash/<id>/<name>` holds the trashed item
//! and `.inkstead/trash/<id>.json` where it came from. Other apps no longer
//! see it; the apps purge entries older than 30 days.

use std::fs;
use std::path::PathBuf;

use serde::{Deserialize, Serialize};

use crate::error::{Error, IoContext, Result};
use crate::ids::new_library_id as new_ulid;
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
    /// `t-<ULID>`.
    pub id: String,
    /// Display name, as in [`LibraryItem::name`].
    pub name: String,
    pub kind: ItemKind,
    /// Item path of the folder it was in.
    pub original_parent: String,
    pub trashed_ms: i64,
    /// Whole days until the 30-day purge, rounded up; 0 when due.
    pub days_left: u32,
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
    id.starts_with("t-")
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
    fn trash_dir(&self) -> PathBuf {
        self.root().join(INKSTEAD_DIR).join(TRASH_DIR)
    }

    fn read_meta(&self, id: &str) -> Option<TrashMeta> {
        let path = self.trash_dir().join(format!("{id}.json"));
        let bytes = fs::read(path).ok()?;
        serde_json::from_slice(&bytes).ok()
    }

    /// The entry for `id`. An entry folder without its JSON file (written by
    /// a crash in between) is still listed, as an item from the root.
    fn trash_entry(&self, id: &str, now: i64) -> Option<(TrashEntry, PathBuf)> {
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
            } else {
                ItemKind::File
            });
        let display = match kind {
            ItemKind::Note => name.strip_suffix(".md").unwrap_or(&name).to_owned(),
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
        let trashed_ms = meta
            .as_ref()
            .map(|m| m.trashed_ms)
            .unwrap_or_else(|| fs::metadata(&dir).map(|m| mtime_ms(&m)).unwrap_or(now));
        Some((
            TrashEntry {
                id: id.to_owned(),
                name: display,
                kind,
                original_parent: meta.map(|m| m.original_parent).unwrap_or_default(),
                trashed_ms,
                days_left: days_left(trashed_ms, now),
            },
            item_path,
        ))
    }

    /// Moves an item to the trash. Links to it are left as they are (they
    /// show as missing until it is restored).
    pub fn trash_item(&self, path: &str) -> Result<TrashEntry> {
        let _guard = self.lock_tree();
        let item: LibraryItem = self.item(path)?;
        if item.path.is_empty() {
            return Err(Error::InvalidArgument(
                "the library root cannot be trashed".into(),
            ));
        }
        for (open, note) in self.open_notes_within(&item.path) {
            note.save()?;
            self.forget_note(&open);
        }
        let id = format!("t-{}", new_ulid());
        let dir = self.trash_dir().join(&id);
        fs::create_dir_all(&dir).at(&dir)?;
        let name = paths::name(&item.path).to_owned();
        let from = paths::fs_path(self.root(), &item.path);
        // Recents come back on restore, so they are kept with the entry.
        let mut extra = serde_json::Map::new();
        let recents = self.recents_within(&item.path);
        if !recents.is_empty() {
            extra.insert(RECENT_KEY.to_owned(), serde_json::json!(recents));
        }
        let meta = TrashMeta {
            format: TRASH_FORMAT,
            name: name.clone(),
            kind: item.kind.as_str().to_owned(),
            original_parent: item.parent.clone(),
            trashed_ms: now_ms(),
            device: self.device_id().to_string(),
            extra,
        };
        let json = serde_json::to_value(&meta).unwrap_or(serde_json::Value::Null);
        write_atomic(
            &self.trash_dir().join(format!("{id}.json")),
            to_pretty_json(&json).as_bytes(),
        )?;
        fs::rename(&from, dir.join(&name)).at(&from)?;
        self.index_refresh(&[item.path.as_str()]);
        self.remove_recents(&item.path);
        Ok(TrashEntry {
            id,
            name: item.name,
            kind: item.kind,
            original_parent: item.parent,
            trashed_ms: meta.trashed_ms,
            days_left: RETENTION_DAYS,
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
        let _guard = self.lock_tree();
        if !valid_id(id) {
            return Err(Error::InvalidArgument(format!("{id:?} is not a trash id")));
        }
        let (entry, from) = self
            .trash_entry(id, now_ms())
            .ok_or_else(|| Error::NotFound(format!("trash entry {id}")))?;
        let parent = match self.item(&entry.original_parent) {
            Ok(p) if p.kind == ItemKind::Folder => p.path,
            _ => String::new(),
        };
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
        let notes: Vec<String> = self
            .walk(&rel)?
            .into_iter()
            .filter(|s| s.kind == ItemKind::Note)
            .map(|s| s.path)
            .collect();
        self.adopt_notes(&notes, None)?;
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
        if !dir.exists() {
            return Err(Error::NotFound(format!("trash entry {id}")));
        }
        self.remove_trash_files(id)
    }

    fn remove_trash_files(&self, id: &str) -> Result<()> {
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
