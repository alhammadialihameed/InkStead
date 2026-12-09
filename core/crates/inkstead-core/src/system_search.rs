// SPDX-License-Identifier: GPL-3.0-or-later

//! Titles in system search (ORG-08, Q-ORG-10): note and notebook titles
//! go into Spotlight (iPad, iPhone) and AppSearch (Android), so a note can
//! be found from the home screen. The apps hand the system what this
//! module lists; the rules live here so all platforms index the same.
//!
//! - "Titles in system search" (`search.systemTitles`, on, per library,
//!   synced): off means nothing is listed, and the apps remove the
//!   library's entries.
//! - Only titles, never content.
//! - Never an encrypted note (SYN-23), anything in an encrypted folder, an
//!   encrypted or locked notebook (PAG-25), or a note's views (AUD-23).
//!
//! Privacy: the titles stay in the device's own search index; nothing
//! leaves the device, and the note's text is never handed over.

use crate::error::Result;
use crate::library::Library;
use crate::paths;
use crate::templates::setting_bool;
use crate::tree::{ItemKind, Scanned};
use crate::vault::is_encrypted_path;

/// Synced, per library: titles may go into system search.
pub const SYSTEM_SEARCH_KEY: &str = "search.systemTitles";

/// A note or notebook as system search sees it: a title, no content.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct SystemSearchItem {
    /// `<library id>:<path>`; the system's identifier for the entry.
    pub id: String,
    pub path: String,
    pub title: String,
    /// A handwritten notebook rather than a Markdown note.
    pub notebook: bool,
    pub modified_ms: i64,
}

/// The system's identifier for `path` in the library `library_id`.
pub fn system_search_id(library_id: &str, path: &str) -> String {
    format!("{library_id}:{path}")
}

/// The path an identifier names, when it belongs to `library_id`.
pub fn system_search_path(id: &str, library_id: &str) -> Option<String> {
    id.strip_prefix(library_id)?
        .strip_prefix(':')
        .filter(|p| !p.is_empty())
        .map(str::to_owned)
}

/// What may never be shown, worked out once for a whole listing.
struct Hidden {
    encrypted_folders: Vec<String>,
    locked_books: Vec<String>,
}

impl Hidden {
    fn hides(&self, path: &str) -> bool {
        is_encrypted_path(path)
            || path.split('/').any(|part| part.ends_with(".views"))
            || self
                .encrypted_folders
                .iter()
                .chain(&self.locked_books)
                .any(|f| !f.is_empty() && paths::is_within(path, f))
    }
}

impl Library {
    pub fn system_search_on(&self) -> bool {
        setting_bool(self, SYSTEM_SEARCH_KEY, true)
    }

    pub fn set_system_search_on(&self, on: bool) -> Result<()> {
        self.set_setting(SYSTEM_SEARCH_KEY, if on { "true" } else { "false" })
    }

    fn system_search_hidden(&self) -> Hidden {
        Hidden {
            encrypted_folders: self.encrypted_folder_paths(),
            locked_books: self.locked_notebook_paths(false),
        }
    }

    fn system_search_entry(&self, path: &str, hidden: &Hidden) -> Option<SystemSearchItem> {
        if hidden.hides(path) {
            return None;
        }
        let item = self.item(path).ok()?;
        if !matches!(item.kind, ItemKind::Note | ItemKind::Notebook)
            || item.encrypted
            || item.locked
        {
            return None;
        }
        Some(SystemSearchItem {
            id: system_search_id(self.id(), &item.path),
            path: item.path,
            title: item.name,
            notebook: item.kind == ItemKind::Notebook,
            modified_ms: item.modified_ms,
        })
    }

    /// Every title that may be in system search now; empty while the
    /// setting is off. The apps replace the library's entries with these.
    pub fn system_search_items(&self) -> Result<Vec<SystemSearchItem>> {
        if !self.system_search_on() {
            return Ok(Vec::new());
        }
        // EN-1: which folders are encrypted isn't known, so the device's search gets no update (1042-1).
        if self.encryption_setting_unreadable() {
            return Err(crate::error::Error::EncryptionSettingUnreadable);
        }
        let hidden = self.system_search_hidden();
        let mut out: Vec<SystemSearchItem> = self
            .walk("")?
            .into_iter()
            .filter(|s: &Scanned| matches!(s.kind, ItemKind::Note | ItemKind::Notebook))
            .filter_map(|s| self.system_search_entry(&s.path, &hidden))
            .collect();
        out.sort_by(|a, b| a.path.cmp(&b.path));
        Ok(out)
    }

    /// One entry, for a single change or when the system asks about an
    /// identifier; `None` when it may not be shown (or is gone).
    pub fn system_search_item(&self, path: &str) -> Option<SystemSearchItem> {
        if !self.system_search_on() {
            return None;
        }
        let rel = paths::normalize(path).ok()?;
        if self.encryption_setting_unreadable() && self.in_encrypted_folder(&rel) {
            return None;
        }
        self.system_search_entry(&rel, &self.system_search_hidden())
    }
}

#[cfg(test)]
#[path = "system_search_tests.rs"]
mod tests;
