// SPDX-License-Identifier: GPL-3.0-or-later

//! Handwriting blocks in Markdown notes (MD-18): a page stored next to
//! the note as `_ink/<note>-<code>.inkj`, shown in the note through its
//! `.svg`, which the core rewrites when the page is saved.

// The file mirrors the UniFFI version line by line; conversions that are
// needed there (f32 to f64, Result types) are no-ops here.
#![allow(
    clippy::needless_question_mark,
    clippy::useless_conversion,
    clippy::map_identity,
    clippy::redundant_field_names
)]

use inkstead_core as core;
use napi_derive_ohos::napi;
use napi_ohos::Result;

use crate::Js;

use crate::InkLibrary;
use crate::ink::InkPage;

/// A new block: item paths, the embed line to insert in the note, and
/// the page size in pt.
#[napi(object)]
pub struct InkBlockInfo {
    pub svg_path: String,
    pub inkj_path: String,
    pub embed: String,
    pub width: f64,
    pub height: f64,
}

impl From<core::inkblock::InkBlockInfo> for InkBlockInfo {
    fn from(i: core::inkblock::InkBlockInfo) -> Self {
        InkBlockInfo {
            svg_path: i.svg_path,
            inkj_path: i.inkj_path,
            embed: i.embed,
            width: i.width,
            height: i.height,
        }
    }
}

#[napi]
impl InkLibrary {
    #[napi]
    /// Creates a block for the note at `note_path`. `background`: `blank`,
    /// `lined`, `dotted` or `grid`.
    pub fn create_ink_block(
        &self,
        note_path: String,
        width: f64,
        height: f64,
        background: String,
    ) -> Result<InkBlockInfo> {
        Ok(self
            .inner
            .create_ink_block(&note_path, width, height, &background)
            .js()?
            .into())
    }

    #[napi]
    /// Opens a block for drawing. Saving the page also rewrites its `.svg`.
    pub fn open_ink_block(&self, inkj_path: String) -> Result<InkPage> {
        let editor = self.inner.open_ink_block(&inkj_path).js()?;
        let id = crate::ink::lock(&editor).page().id().clone();
        Ok(InkPage {
            id,
            notebook: None,
            editor,
        })
    }

    #[napi]
    /// Changes the size of a block (its drawing stays where it is).
    pub fn set_ink_block_size(&self, inkj_path: String, width: f64, height: f64) -> Result<()> {
        Ok(self
            .inner
            .set_ink_block_size(&inkj_path, width, height)
            .js()?)
    }
}
