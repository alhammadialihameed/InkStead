// SPDX-License-Identifier: GPL-3.0-or-later

//! Look up, translate and search the web from a selection (UI-28): what
//! the menu offers, and the text handed to the system. The apps use the
//! system's dictionary, translation and browser.

use inkstead_core as core;

use crate::{InkLibrary, InksteadError};

/// What the selection menu shows.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct SelectionTools {
    pub look_up: bool,
    pub translate: bool,
    /// "Replace" on the translation card: the text is the person's own.
    pub replace: bool,
    pub search_web: bool,
    /// Ask before "Search the web": the note is encrypted.
    pub confirm_web: bool,
    /// The text to hand over: one line, trimmed.
    pub text: String,
}

#[uniffi::export]
impl InkLibrary {
    /// `kind`: `markdown`, `text-box`, `sticky-note`, `pdf`, `epub` or
    /// `handwriting`.
    pub fn selection_tools(
        &self,
        path: String,
        text: String,
        kind: String,
    ) -> Result<SelectionTools, InksteadError> {
        let kind = core::selection::SelectionKind::parse(&kind).ok_or_else(|| {
            InksteadError::from(core::Error::InvalidArgument(format!("unknown kind {kind}")))
        })?;
        let t = self.inner.selection_tools(&path, &text, kind)?;
        Ok(SelectionTools {
            look_up: t.look_up,
            translate: t.translate,
            replace: t.replace,
            search_web: t.search_web,
            confirm_web: t.confirm_web,
            text: t.text,
        })
    }
}

/// A search address from a template with `%s` (for an engine that is not
/// the system's own).
#[uniffi::export]
pub fn selection_search_url(template: String, text: String) -> String {
    core::selection::search_url(&template, &text)
}
