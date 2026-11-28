// SPDX-License-Identifier: GPL-3.0-or-later

//! More fonts (UI-27): the signed catalog of open fonts and the fonts the
//! library keeps. Fetching and downloading resolve as promises.

use std::sync::Arc;

use inkstead_core as core;
use inkstead_core::fonts;
use napi_derive_ohos::napi;
use napi_ohos::bindgen_prelude::{AsyncTask, Buffer};
use napi_ohos::{Env, Error, Result, Task};

use crate::{InkLibrary, Js, to_js_error};

/// A family in the catalog, as "More fonts" lists it.
#[napi(object)]
pub struct CatalogFont {
    pub id: String,
    pub name: String,
    pub group: String,
    pub license: String,
    pub scripts: Vec<String>,
    pub size: f64,
    pub kept: bool,
}

/// One file of a kept family, to register with `font.registerFont`.
#[napi(object)]
pub struct KeptFontFile {
    pub style: String,
    pub path: String,
}

/// A family the library keeps ("Fonts in this library").
#[napi(object)]
pub struct KeptFont {
    pub id: String,
    pub name: String,
    pub size: f64,
    pub files: Vec<KeptFontFile>,
    pub used: bool,
    /// How many notes use it ("Used in 3 notes"); a notebook counts once.
    pub notes: u32,
}

fn kept(f: fonts::KeptFont) -> KeptFont {
    KeptFont {
        id: f.id,
        name: f.name,
        size: f.size as f64,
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

/// A font list fetch or a download: resolves to a number (the list's
/// version, or the family's size on disk).
pub struct FontTask(Option<Box<dyn FnOnce() -> core::Result<u64> + Send>>);

impl Task for FontTask {
    type Output = u64;
    type JsValue = f64;

    fn compute(&mut self) -> Result<Self::Output> {
        let run = self
            .0
            .take()
            .ok_or_else(|| Error::from_reason("already run"))?;
        run().map_err(to_js_error)
    }

    fn resolve(&mut self, _env: Env, output: Self::Output) -> Result<Self::JsValue> {
        Ok(output as f64)
    }
}

/// The name to use for a font a note names: an older built-in name becomes
/// today's (`mono` → `monospace`, `caveat` → `handwriting`). Menus write `monospace` and `handwriting`.
#[napi]
#[cfg_attr(test, allow(dead_code))] // N-API registers it; test builds leave that out.
pub fn font_name(name: String) -> String {
    fonts::font_name(&name).to_owned()
}

#[napi]
impl InkLibrary {
    /// Resolves to the version of the font list.
    #[napi(ts_return_type = "Promise<number>")]
    pub fn refresh_font_manifest(&self, base_url: Option<String>) -> AsyncTask<FontTask> {
        let lib = Arc::clone(&self.inner);
        AsyncTask::new(FontTask(Some(Box::new(move || {
            lib.refresh_font_manifest(base_url.as_deref())
        }))))
    }

    /// Keeps a font list the app fetched itself; returns its version.
    #[napi]
    pub fn set_font_manifest(&self, json: Buffer, signature: String) -> Result<f64> {
        Ok(self.inner.set_font_manifest(&json, &signature).js()? as f64)
    }

    /// "More fonts": the families matching `query` in `group` (all when
    /// empty).
    #[napi]
    pub fn font_catalog(&self, query: String, group: String) -> Vec<CatalogFont> {
        self.inner
            .font_catalog(&query, &group)
            .into_iter()
            .map(|f| CatalogFont {
                id: f.id,
                name: f.name,
                group: f.group,
                license: f.license,
                scripts: f.scripts,
                size: f.size as f64,
                kept: f.kept,
            })
            .collect()
    }

    /// Downloads a family once and keeps it; resolves to its size on disk.
    #[napi(ts_return_type = "Promise<number>")]
    pub fn download_font(&self, id: String, base_url: Option<String>) -> AsyncTask<FontTask> {
        let lib = Arc::clone(&self.inner);
        AsyncTask::new(FontTask(Some(Box::new(move || {
            lib.download_font(&id, base_url.as_deref()).map(|k| k.size)
        }))))
    }

    /// "Fonts in this library".
    #[napi]
    pub fn kept_fonts(&self) -> Vec<KeptFont> {
        self.inner.kept_fonts().into_iter().map(kept).collect()
    }

    /// Removes the kept families no note uses; returns how many.
    #[napi]
    pub fn remove_unused_fonts(&self) -> Result<u32> {
        self.inner.remove_unused_fonts().js()
    }

    /// Removes one kept family ("Remove"); refused for a family a note uses.
    #[napi]
    pub fn remove_font(&self, id: String) -> Result<()> {
        self.inner.remove_font(&id).js()
    }

    /// "Download over mobile data", synced per library; off by default.
    #[napi]
    pub fn fonts_over_mobile_data(&self) -> bool {
        self.inner.fonts_over_mobile_data()
    }

    #[napi]
    pub fn set_fonts_over_mobile_data(&self, on: bool) -> Result<()> {
        self.inner.set_fonts_over_mobile_data(on).js()
    }
}
