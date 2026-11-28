// SPDX-License-Identifier: GPL-3.0-or-later

//! More fonts (UI-27): the signed catalog of open fonts and the fonts the
//! library keeps. Downloads block: call them off the main thread.

use inkstead_core::fonts;

use crate::{InkLibrary, InksteadError};

/// A family in the catalog, as "More fonts" lists it.
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct CatalogFont {
    /// Also the `font` style value of text that uses it.
    pub id: String,
    pub name: String,
    /// `serif`, `sans`, `handwriting`, `display`, `mono`, `arabic` or `cjk`.
    pub group: String,
    pub license: String,
    pub scripts: Vec<String>,
    pub size: u64,
    /// Kept in this library: it can be picked offline.
    pub kept: bool,
}

/// One file of a kept family, to register with the platform.
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct KeptFontFile {
    /// `regular`, `bold`, `italic` or `bold-italic`.
    pub style: String,
    pub path: String,
}

/// A family the library keeps ("Fonts in this library").
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct KeptFont {
    pub id: String,
    pub name: String,
    pub size: u64,
    pub files: Vec<KeptFontFile>,
    /// A note in the library uses it.
    pub used: bool,
    /// How many notes use it ("Used in 3 notes"); a notebook counts once.
    pub notes: u32,
}

impl From<fonts::CatalogFont> for CatalogFont {
    fn from(f: fonts::CatalogFont) -> Self {
        CatalogFont {
            id: f.id,
            name: f.name,
            group: f.group,
            license: f.license,
            scripts: f.scripts,
            size: f.size,
            kept: f.kept,
        }
    }
}

impl From<fonts::KeptFont> for KeptFont {
    fn from(f: fonts::KeptFont) -> Self {
        KeptFont {
            id: f.id,
            name: f.name,
            size: f.size,
            files: f
                .files
                .into_iter()
                .map(|(style, path)| KeptFontFile {
                    style,
                    path: path.to_string_lossy().into_owned(),
                })
                .collect(),
            used: f.used,
            notes: f.notes,
        }
    }
}

/// The catalog's groups, in the order the app shows them.
/// The name to use for a font a note names: an older built-in name becomes
/// today's (`mono` → `monospace`, `caveat` → `handwriting`). Menus write `monospace` and `handwriting`.
#[uniffi::export]
pub fn font_name(name: String) -> String {
    fonts::font_name(&name).to_owned()
}

#[uniffi::export]
pub fn font_groups() -> Vec<String> {
    fonts::GROUPS.iter().map(|g| (*g).to_owned()).collect()
}

#[uniffi::export]
impl InkLibrary {
    /// Fetches the signed font list (blocking); returns its version.
    pub fn refresh_font_manifest(&self, base_url: Option<String>) -> Result<u64, InksteadError> {
        Ok(self.with(|lib| lib.refresh_font_manifest(base_url.as_deref()))?)
    }

    /// Keeps a font list the app fetched itself.
    pub fn set_font_manifest(
        &self,
        json: Vec<u8>,
        signature: String,
    ) -> Result<u64, InksteadError> {
        Ok(self.with(|lib| lib.set_font_manifest(&json, &signature))?)
    }

    /// "More fonts": the families matching `query` in `group` (all when
    /// empty). Empty until a font list is kept.
    pub fn font_catalog(&self, query: String, group: String) -> Vec<CatalogFont> {
        self.with(|lib| lib.font_catalog(&query, &group))
            .into_iter()
            .map(Into::into)
            .collect()
    }

    /// Downloads a family once and keeps it in the library (blocking).
    pub fn download_font(
        &self,
        id: String,
        base_url: Option<String>,
    ) -> Result<KeptFont, InksteadError> {
        Ok(self
            .with(|lib| lib.download_font(&id, base_url.as_deref()))?
            .into())
    }

    /// "Fonts in this library".
    pub fn kept_fonts(&self) -> Vec<KeptFont> {
        self.with(|lib| lib.kept_fonts())
            .into_iter()
            .map(Into::into)
            .collect()
    }

    /// Removes the kept families no note uses; returns how many.
    pub fn remove_unused_fonts(&self) -> Result<u32, InksteadError> {
        Ok(self.with(|lib| lib.remove_unused_fonts())?)
    }

    /// Removes one kept family ("Remove"); refused for a family a note uses.
    pub fn remove_font(&self, id: String) -> Result<(), InksteadError> {
        Ok(self.with(|lib| lib.remove_font(&id))?)
    }

    /// "Download over mobile data", synced per library; off by default.
    pub fn fonts_over_mobile_data(&self) -> bool {
        self.with(|lib| lib.fonts_over_mobile_data())
    }

    pub fn set_fonts_over_mobile_data(&self, on: bool) -> Result<(), InksteadError> {
        Ok(self.with(|lib| lib.set_fonts_over_mobile_data(on))?)
    }
}
