// SPDX-License-Identifier: GPL-3.0-or-later

//! Handwriting blocks in Markdown notes (MD-18): a page stored next to
//! the note as `_ink/<note>-<code>.inkj`, shown in the note through its
//! `.svg`, which the core rewrites when the page is saved.

use std::sync::Arc;

use inkstead_core as core;

use crate::ink::InkPage;
use crate::{InkLibrary, InksteadError};

/// A new block: item paths, the embed line to insert in the note, and
/// the page size in pt.
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct InkBlockInfo {
    pub svg_path: String,
    pub inkj_path: String,
    pub embed: String,
    pub width: f32,
    pub height: f32,
}

impl From<core::inkblock::InkBlockInfo> for InkBlockInfo {
    fn from(i: core::inkblock::InkBlockInfo) -> Self {
        InkBlockInfo {
            svg_path: i.svg_path,
            inkj_path: i.inkj_path,
            embed: i.embed,
            width: i.width as f32,
            height: i.height as f32,
        }
    }
}

#[uniffi::export]
impl InkLibrary {
    /// Creates a block for the note at `note_path`. `background`: `blank`,
    /// `lined`, `dotted` or `grid`.
    pub fn create_ink_block(
        &self,
        note_path: String,
        width: f32,
        height: f32,
        background: String,
    ) -> Result<InkBlockInfo, InksteadError> {
        Ok(self
            .inner
            .create_ink_block(&note_path, f64::from(width), f64::from(height), &background)?
            .into())
    }

    /// Opens a block for drawing. Saving the page also rewrites its `.svg`.
    pub fn open_ink_block(&self, inkj_path: String) -> Result<Arc<InkPage>, InksteadError> {
        let editor = self.inner.open_ink_block(&inkj_path)?;
        let id = crate::ink::lock(&editor).page().id().clone();
        Ok(Arc::new(InkPage {
            id,
            notebook: None,
            editor,
        }))
    }

    /// Changes the size of a block (its drawing stays where it is).
    pub fn set_ink_block_size(
        &self,
        inkj_path: String,
        width: f32,
        height: f32,
    ) -> Result<(), InksteadError> {
        Ok(self
            .inner
            .set_ink_block_size(&inkj_path, f64::from(width), f64::from(height))?)
    }
}
