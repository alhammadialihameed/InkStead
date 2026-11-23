// SPDX-License-Identifier: GPL-3.0-or-later

//! Look up, translate and search the web from a selection (UI-28) for
//! ArkTS: what the menu offers, and the text handed to the system.

use inkstead_core as core;
use napi_derive_ohos::napi;
use napi_ohos::Result;

use crate::{InkLibrary, to_js_error};

#[napi(object)]
pub struct SelectionTools {
    pub look_up: bool,
    pub translate: bool,
    pub replace: bool,
    pub search_web: bool,
    pub confirm_web: bool,
    pub text: String,
}

#[napi]
impl InkLibrary {
    /// `kind`: `markdown`, `text-box`, `sticky-note`, `pdf`, `epub` or
    /// `handwriting`.
    #[napi]
    pub fn selection_tools(
        &self,
        path: String,
        text: String,
        kind: String,
    ) -> Result<SelectionTools> {
        let kind = core::selection::SelectionKind::parse(&kind).ok_or_else(|| {
            to_js_error(core::Error::InvalidArgument(format!("unknown kind {kind}")))
        })?;
        let t = self
            .inner
            .selection_tools(&path, &text, kind)
            .map_err(to_js_error)?;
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

#[napi]
pub fn selection_search_url(template: String, text: String) -> String {
    core::selection::search_url(&template, &text)
}
