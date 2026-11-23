// SPDX-License-Identifier: GPL-3.0-or-later

//! The actions Inkstead offers the system (ORG-20): App Intents on iPad
//! and iPhone. Encrypted notes and locked notebooks are never offered,
//! found or named.

use crate::{InkLibrary, InksteadError, LibraryItem};

/// A note as the system sees it: its title and first line.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct AssistantNote {
    pub path: String,
    pub title: String,
    pub first_line: String,
}

impl From<inkstead_core::assistant::AssistantNote> for AssistantNote {
    fn from(n: inkstead_core::assistant::AssistantNote) -> Self {
        AssistantNote {
            path: n.path,
            title: n.title,
            first_line: n.first_line,
        }
    }
}

#[uniffi::export]
impl InkLibrary {
    /// "Show notes to the system assistant" (synced, on).
    pub fn assistant_shows_notes(&self) -> bool {
        self.inner.assistant_shows_notes()
    }

    pub fn set_assistant_shows_notes(&self, on: bool) -> Result<(), InksteadError> {
        Ok(self.inner.set_assistant_shows_notes(on)?)
    }

    pub fn assistant_find_notes(
        &self,
        query: String,
        limit: u32,
    ) -> Result<Vec<AssistantNote>, InksteadError> {
        Ok(self
            .inner
            .assistant_find_notes(&query, limit)?
            .into_iter()
            .map(Into::into)
            .collect())
    }

    pub fn assistant_open_note(&self, path: String) -> Result<AssistantNote, InksteadError> {
        Ok(self.inner.assistant_open_note(&path)?.into())
    }

    pub fn assistant_new_note(&self, text: String) -> Result<LibraryItem, InksteadError> {
        Ok(self.inner.assistant_new_note(&text)?.into())
    }

    /// Fails with `Locked` while the app is locked and quick capture while
    /// locked is off.
    pub fn assistant_add_to_note(
        &self,
        path: String,
        text: String,
        app_locked: bool,
        captures_while_locked: bool,
    ) -> Result<(), InksteadError> {
        Ok(self
            .inner
            .assistant_add_to_note(&path, &text, app_locked, captures_while_locked)?)
    }

    /// `due` is `YYYY-MM-DD`. Returns the task file's path.
    pub fn assistant_add_task(
        &self,
        text: String,
        due: Option<String>,
    ) -> Result<String, InksteadError> {
        Ok(self.inner.assistant_add_task(&text, due.as_deref())?)
    }
}
