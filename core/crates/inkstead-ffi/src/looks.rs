// SPDX-License-Identifier: GPL-3.0-or-later

//! M9: folder colors and symbols, notebook covers and pinned items. They
//! are stored in the library's manifest and sync with it; each item's
//! looks arrive in its `LibraryItem` (`color`, `symbol`, `cover`, `pinned`).

use inkstead_core as core;

use crate::library::{LibraryItem, items};
use crate::{InkLibrary, InksteadError};

/// One built-in notebook cover.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct BuiltinCover {
    /// Set it as `builtin:<id>` with `set_notebook_cover`.
    pub id: String,
    /// English name, for the apps to translate.
    pub name: String,
    /// Its main color, `#RRGGBB`.
    pub color: String,
}

/// Folder colors as palette names; draw each with the theme's color.
#[uniffi::export]
pub fn folder_colors() -> Vec<String> {
    core::FOLDER_COLORS
        .iter()
        .map(|c| (*c).to_owned())
        .collect()
}

/// Folder symbols; map each to a platform icon.
#[uniffi::export]
pub fn folder_symbols() -> Vec<String> {
    core::FOLDER_SYMBOLS
        .iter()
        .map(|s| (*s).to_owned())
        .collect()
}

/// The built-in notebook covers, in picker order.
#[uniffi::export]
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

/// A built-in cover as PNG, `width_px` wide (64 to 2048); empty for an
/// unknown id.
#[uniffi::export]
pub fn builtin_cover_png(id: String, width_px: u32) -> Vec<u8> {
    core::builtin_cover_png(&id, width_px)
}

#[uniffi::export]
impl InkLibrary {
    /// Sets a folder's color (a name from `folder_colors()`), or removes it
    /// with `None`.
    pub fn set_folder_color(
        &self,
        path: String,
        color: Option<String>,
    ) -> Result<LibraryItem, InksteadError> {
        self.with(|lib| Ok(lib.set_folder_color(&path, color.as_deref())?.into()))
    }

    /// Sets a folder's symbol (a name from `folder_symbols()`), or removes
    /// it with `None`.
    pub fn set_folder_symbol(
        &self,
        path: String,
        symbol: Option<String>,
    ) -> Result<LibraryItem, InksteadError> {
        self.with(|lib| Ok(lib.set_folder_symbol(&path, symbol.as_deref())?.into()))
    }

    /// Pins an item (a note, notebook, file or folder) to the top of its
    /// folder and to the home screen, or unpins it.
    pub fn set_pinned(&self, path: String, pinned: bool) -> Result<LibraryItem, InksteadError> {
        self.with(|lib| Ok(lib.set_pinned(&path, pinned)?.into()))
    }

    /// The pinned items, in the order they were pinned.
    pub fn pinned_items(&self) -> Result<Vec<LibraryItem>, InksteadError> {
        self.with(|lib| Ok(items(lib.pinned_items()?)))
    }

    /// Sets a notebook's cover: `page` (its first page), `builtin:<id>`, or
    /// `None` for the default. Refused for an encrypted notebook.
    pub fn set_notebook_cover(
        &self,
        path: String,
        cover: Option<String>,
    ) -> Result<LibraryItem, InksteadError> {
        self.with(|lib| Ok(lib.set_notebook_cover(&path, cover.as_deref())?.into()))
    }

    /// Makes a picture (PNG, JPEG or WebP, at most 8 MB; `ext` may be empty)
    /// a notebook's cover. Scale it down first (about 1200 px is plenty).
    pub fn set_notebook_cover_image(
        &self,
        path: String,
        bytes: Vec<u8>,
        ext: String,
    ) -> Result<LibraryItem, InksteadError> {
        self.with(|lib| Ok(lib.set_notebook_cover_image(&path, &bytes, &ext)?.into()))
    }

    /// A notebook's cover as an encoded picture (PNG, or the stored JPEG or
    /// WebP), `width_px` wide for drawn covers. `None` for the default
    /// cover, an encrypted notebook, or a page or picture not here yet.
    pub fn notebook_cover(&self, path: String, width_px: u32) -> Option<Vec<u8>> {
        self.with(|lib| lib.notebook_cover(&path, width_px))
    }
}
