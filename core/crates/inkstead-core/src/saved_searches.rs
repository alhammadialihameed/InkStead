// SPDX-License-Identifier: GPL-3.0-or-later

use serde::{Deserialize, Serialize};

use crate::error::{Error, Result};
use crate::library::{ChangeKind, Library};
use crate::penbox::SETTINGS_DOC;

// Give each search its own CRDT key so changes to different searches commute.
const PREFIX: &str = "savedSearches.";

#[derive(Clone, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(default)]
pub struct SavedSearch {
    /// Empty when creating a search. Keep the assigned id when updating it.
    pub id: String,
    pub name: String,
    pub query: String,
    pub folder: Option<String>,
    pub tag: Option<String>,
    pub kind: Option<String>,
}

fn search_key(id: &str) -> Result<String> {
    if id.is_empty()
        || id.len() > 64
        || !id
            .bytes()
            .all(|c| c.is_ascii_alphanumeric() || matches!(c, b'_' | b'-'))
    {
        return Err(Error::InvalidArgument("invalid saved search id".into()));
    }
    Ok(format!("{PREFIX}{id}"))
}

fn settings_error(error: serde_json::Error) -> Error {
    Error::Crdt {
        doc: SETTINGS_DOC.into(),
        message: format!("invalid saved search: {error}"),
    }
}

impl Library {
    /// Lists saved searches in name order, with ids breaking ties.
    pub fn list_saved_searches(&self) -> Result<Vec<SavedSearch>> {
        let mut searches = Vec::new();
        for (key, value) in self.settings()?.values_with_prefix(PREFIX) {
            let mut search: SavedSearch = serde_json::from_str(&value).map_err(settings_error)?;
            search.id = key[PREFIX.len()..].to_owned();
            searches.push(search);
        }
        searches.sort_by(|a, b| a.name.cmp(&b.name).then_with(|| a.id.cmp(&b.id)));
        Ok(searches)
    }

    /// Creates a search when its id is empty, otherwise saves it under that id.
    pub fn save_search(&self, mut search: SavedSearch) -> Result<SavedSearch> {
        search.name = search.name.trim().to_owned();
        if search.name.is_empty() {
            return Err(Error::InvalidArgument("a saved search needs a name".into()));
        }
        if search.id.is_empty() {
            search.id = ulid::Ulid::generate().to_string();
        }
        let key = search_key(&search.id)?;
        let value = serde_json::to_string(&search).map_err(settings_error)?;
        self.set_setting(&key, &value)?;
        self.notify(ChangeKind::Settings, None);
        Ok(search)
    }

    /// Deletes the search. An id already absent is a no-op.
    pub fn delete_saved_search(&self, id: &str) -> Result<()> {
        self.remove_setting(&search_key(id)?)?;
        self.notify(ChangeKind::Settings, None);
        Ok(())
    }
}
