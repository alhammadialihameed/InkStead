// SPDX-License-Identifier: GPL-3.0-or-later

//! M9: folder colors and symbols, notebook covers and pinned items, the
//! same API as the UniFFI bindings.

use inkstead_core as core;
use napi_derive_ohos::napi;
use napi_ohos::Result;
use napi_ohos::bindgen_prelude::Buffer;

use crate::library::{LibraryItem, items};
use crate::{InkLibrary, to_js_error};

#[napi(object)]
pub struct BuiltinCover {
    pub id: String,
    pub name: String,
    pub color: String,
}

#[napi]
pub fn folder_colors() -> Vec<String> {
    core::FOLDER_COLORS
        .iter()
        .map(|c| (*c).to_owned())
        .collect()
}

#[napi]
pub fn folder_symbols() -> Vec<String> {
    core::FOLDER_SYMBOLS
        .iter()
        .map(|s| (*s).to_owned())
        .collect()
}

#[napi]
pub fn builtin_covers() -> Vec<BuiltinCover> {
    core::builtin_covers()
        .into_iter()
        .map(|c| BuiltinCover {
            id: c.id,
            name: c.name,
            color: c.color,
        })
        .collect()
}

/// Empty for an unknown id.
#[napi]
pub fn builtin_cover_png(id: String, width_px: u32) -> Buffer {
    core::builtin_cover_png(&id, width_px).into()
}

#[napi]
impl InkLibrary {
    #[napi]
    pub fn set_folder_color(&self, path: String, color: Option<String>) -> Result<LibraryItem> {
        self.with(|lib| {
            lib.set_folder_color(&path, color.as_deref())
                .map(Into::into)
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn set_folder_symbol(&self, path: String, symbol: Option<String>) -> Result<LibraryItem> {
        self.with(|lib| {
            lib.set_folder_symbol(&path, symbol.as_deref())
                .map(Into::into)
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn set_pinned(&self, path: String, pinned: bool) -> Result<LibraryItem> {
        self.with(|lib| {
            lib.set_pinned(&path, pinned)
                .map(Into::into)
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn pinned_items(&self) -> Result<Vec<LibraryItem>> {
        self.with(|lib| lib.pinned_items().map(items).map_err(to_js_error))
    }

    #[napi]
    pub fn set_notebook_cover(&self, path: String, cover: Option<String>) -> Result<LibraryItem> {
        self.with(|lib| {
            lib.set_notebook_cover(&path, cover.as_deref())
                .map(Into::into)
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn set_notebook_cover_image(
        &self,
        path: String,
        bytes: Buffer,
        ext: String,
    ) -> Result<LibraryItem> {
        self.with(|lib| {
            lib.set_notebook_cover_image(&path, &bytes, &ext)
                .map(Into::into)
                .map_err(to_js_error)
        })
    }

    /// `null` for the default cover, an encrypted notebook, or a page or
    /// picture not here yet.
    #[napi]
    pub fn notebook_cover(&self, path: String, width_px: u32) -> Option<Buffer> {
        self.with(|lib| lib.notebook_cover(&path, width_px).map(Into::into))
    }
}
