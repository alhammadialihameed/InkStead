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

    /// Fails with `Locked` while the app is locked.
    pub fn assistant_find_notes(
        &self,
        query: String,
        limit: u32,
        app_locked: bool,
    ) -> Result<Vec<AssistantNote>, InksteadError> {
        Ok(self
            .inner
            .assistant_find_notes(&query, limit, app_locked)?
            .into_iter()
            .map(Into::into)
            .collect())
    }

    /// While the app is locked the note comes without its first line.
    pub fn assistant_open_note(
        &self,
        path: String,
        app_locked: bool,
    ) -> Result<AssistantNote, InksteadError> {
        Ok(self.inner.assistant_open_note(&path, app_locked)?.into())
    }

    /// Fails with `Locked` while the app is locked and quick capture while
    /// locked is off.
    pub fn assistant_new_note(
        &self,
        text: String,
        app_locked: bool,
        captures_while_locked: bool,
    ) -> Result<LibraryItem, InksteadError> {
        Ok(self
            .inner
            .assistant_new_note(&text, app_locked, captures_while_locked)?
            .into())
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

    /// `due` is `YYYY-MM-DD`. Returns the task file's path. Fails with
    /// `Locked` while the app is locked and quick capture while locked is
    /// off.
    pub fn assistant_add_task(
        &self,
        text: String,
        due: Option<String>,
        app_locked: bool,
        captures_while_locked: bool,
    ) -> Result<String, InksteadError> {
        Ok(self.inner.assistant_add_task(
            &text,
            due.as_deref(),
            app_locked,
            captures_while_locked,
        )?)
    }
}
