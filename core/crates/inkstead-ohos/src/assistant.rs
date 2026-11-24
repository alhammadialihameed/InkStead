// SPDX-License-Identifier: GPL-3.0-or-later

//! The actions Inkstead offers the system (ORG-20): Intents Kit for Celia.
//! Encrypted notes and locked notebooks are never offered, found or named.

use napi_derive_ohos::napi;
use napi_ohos::Result;

use crate::{InkLibrary, LibraryItem, to_js_error};

#[napi(object)]
pub struct AssistantNote {
    pub path: String,
    pub title: String,
    pub first_line: String,
}

fn note(n: inkstead_core::assistant::AssistantNote) -> AssistantNote {
    AssistantNote {
        path: n.path,
        title: n.title,
        first_line: n.first_line,
    }
}

#[napi]
impl InkLibrary {
    #[napi]
    pub fn assistant_shows_notes(&self) -> bool {
        self.inner.assistant_shows_notes()
    }

    #[napi]
    pub fn set_assistant_shows_notes(&self, on: bool) -> Result<()> {
        self.inner
            .set_assistant_shows_notes(on)
            .map_err(to_js_error)
    }

    #[napi]
    pub fn assistant_find_notes(
        &self,
        query: String,
        limit: u32,
        app_locked: bool,
    ) -> Result<Vec<AssistantNote>> {
        Ok(self
            .inner
            .assistant_find_notes(&query, limit, app_locked)
            .map_err(to_js_error)?
            .into_iter()
            .map(note)
            .collect())
    }

    #[napi]
    pub fn assistant_open_note(&self, path: String, app_locked: bool) -> Result<AssistantNote> {
        self.inner
            .assistant_open_note(&path, app_locked)
            .map(note)
            .map_err(to_js_error)
    }

    #[napi]
    pub fn assistant_new_note(
        &self,
        text: String,
        app_locked: bool,
        captures_while_locked: bool,
    ) -> Result<LibraryItem> {
        self.inner
            .assistant_new_note(&text, app_locked, captures_while_locked)
            .map(Into::into)
            .map_err(to_js_error)
    }

    #[napi]
    pub fn assistant_add_to_note(
        &self,
        path: String,
        text: String,
        app_locked: bool,
        captures_while_locked: bool,
    ) -> Result<()> {
        self.inner
            .assistant_add_to_note(&path, &text, app_locked, captures_while_locked)
            .map_err(to_js_error)
    }

    #[napi]
    pub fn assistant_add_task(
        &self,
        text: String,
        due: Option<String>,
        app_locked: bool,
        captures_while_locked: bool,
    ) -> Result<String> {
        self.inner
            .assistant_add_task(&text, due.as_deref(), app_locked, captures_while_locked)
            .map_err(to_js_error)
    }
}
