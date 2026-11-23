// SPDX-License-Identifier: GPL-3.0-or-later

//! Titles in system search (ORG-08, Q-ORG-10): Spotlight on iPad and
//! iPhone, AppSearch on Android. Titles only; encrypted notes, encrypted
//! folders and locked notebooks are never listed.

use crate::{InkLibrary, InksteadError};

/// A note or notebook as system search sees it: a title, no content.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct SystemSearchItem {
    /// `<library id>:<path>`.
    pub id: String,
    pub path: String,
    pub title: String,
    pub notebook: bool,
    pub modified_ms: i64,
}

impl From<inkstead_core::system_search::SystemSearchItem> for SystemSearchItem {
    fn from(i: inkstead_core::system_search::SystemSearchItem) -> Self {
        SystemSearchItem {
            id: i.id,
            path: i.path,
            title: i.title,
            notebook: i.notebook,
            modified_ms: i.modified_ms,
        }
    }
}

/// The path a system search identifier names, when it belongs to the
/// library `library_id`.
#[uniffi::export]
pub fn system_search_path(id: String, library_id: String) -> Option<String> {
    inkstead_core::system_search::system_search_path(&id, &library_id)
}

#[uniffi::export]
impl InkLibrary {
    /// "Titles in system search" (per library, synced, on).
    pub fn system_search_on(&self) -> bool {
        self.inner.system_search_on()
    }

    pub fn set_system_search_on(&self, on: bool) -> Result<(), InksteadError> {
        Ok(self.inner.set_system_search_on(on)?)
    }

    /// Every title that may be in system search now; empty while off.
    pub fn system_search_items(&self) -> Result<Vec<SystemSearchItem>, InksteadError> {
        Ok(self
            .inner
            .system_search_items()?
            .into_iter()
            .map(Into::into)
            .collect())
    }

    /// One entry, or `None` when it may not be shown.
    pub fn system_search_item(&self, path: String) -> Option<SystemSearchItem> {
        self.inner.system_search_item(&path).map(Into::into)
    }
}
