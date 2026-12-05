// SPDX-License-Identifier: GPL-3.0-or-later

//! N-API bindings for the HarmonyOS app (ArkTS), built with ohos-rs.
//! Same M0 API as the UniFFI bindings for Swift and Kotlin:
//!
//! ```ts
//! import core from 'libinkstead_ohos.so';
//! core.coreVersion(): string
//! core.openLibrary(path: string): InkLibrary
//! core.openLibraryAsDevice(path: string, deviceId: string): InkLibrary
//! core.newDeviceId(): string
//! library.listNotebooks(): NotebookSummary[]
//! library.createNotebook(title: string): NotebookSummary
//! ```
//!
//! M1 adds notebooks, pages and the pen box, M2 the library tree, trash,
//! Markdown notes and search, M2b sync; see `index.d.ts`.

use std::sync::{Arc, Mutex, Weak};

mod ai;
mod applock;
mod assistant;
mod audio;
mod backup;
mod canvas;
mod circle;
mod cloudfolder;
mod collab;
mod crash;
mod display;
mod document;
mod encryption;
mod exchange;
mod fill;
mod fonts;
mod graph;
mod history;
mod import;
mod ink;
mod inkblock;
#[cfg(target_env = "ohos")]
mod key_guard;
mod knowledge;
mod library;
mod livemath;
mod looks;
mod math;
mod media;
mod onenote;
mod pageflow;
mod paper;
mod planner;
mod recognize;
mod search;
mod secrets;
mod selection;
mod shapes;
mod slides;
mod speech;
mod study;
mod sync;
mod system_search;
mod tasks;
mod touch;
mod transport;
mod watercolor;
mod workspace;

pub use ai::*;
pub use applock::*;
pub use assistant::*;
pub use audio::*;
pub use canvas::*;
pub use collab::*;
pub use crash::*;
pub use document::*;
pub use exchange::*;
pub use fill::*;
pub use ink::*;
pub use inkblock::*;
pub use library::*;
pub use looks::*;
pub use media::*;
pub use planner::*;
pub use recognize::*;
pub use secrets::use_device_keystore;
pub use selection::*;
pub use speech::*;
pub use sync::*;
pub use transport::*;
pub use workspace::*;

use inkstead_core as core;
use napi_derive_ohos::napi;
use napi_ohos::{Error, Result};

pub(crate) fn to_js_error(e: core::Error) -> Error {
    Error::from_reason(e.to_string())
}

/// Turns core errors into JS errors with `.js()?` (M4).
pub(crate) trait Js<T> {
    fn js(self) -> Result<T>;
}

impl<T> Js<T> for core::Result<T> {
    fn js(self) -> Result<T> {
        self.map_err(to_js_error)
    }
}

impl<T> Js<T> for Result<T> {
    fn js(self) -> Result<T> {
        self
    }
}

#[napi(string_enum = "lowercase")]
pub enum NotebookKind {
    Ink,
    Markdown,
}

/// `modifiedMs` is a number (Unix milliseconds); it stays exact up to the
/// year 287396.
#[napi(object)]
pub struct NotebookSummary {
    pub id: String,
    pub title: String,
    pub kind: NotebookKind,
    pub modified_ms: i64,
}

impl From<core::NotebookSummary> for NotebookSummary {
    fn from(s: core::NotebookSummary) -> Self {
        NotebookSummary {
            id: s.id,
            title: s.title,
            kind: match s.kind {
                core::NotebookKind::Ink => NotebookKind::Ink,
                core::NotebookKind::Markdown => NotebookKind::Markdown,
            },
            modified_ms: s.modified_ms,
        }
    }
}

/// Whether a thrown error's message is the core's plain-http refusal (#877):
/// a WebDAV or Nextcloud address with http:// outside the person's own
/// network. Offer "Edit address" on this, not on the sentence.
#[napi]
pub fn is_insecure_transport_error(message: String) -> bool {
    message.contains(&core::Error::InsecureTransport.to_string())
}

#[napi]
pub fn core_version() -> String {
    core::core_version()
}

#[napi]
pub fn new_device_id() -> String {
    core::DeviceId::generate().to_string()
}

#[napi]
pub fn open_library(path: String) -> Result<InkLibrary> {
    InkLibrary::open(path, core::OpenOptions::default())
}

#[napi]
pub fn open_library_as_device(path: String, device_id: String) -> Result<InkLibrary> {
    let device =
        core::DeviceId::parse(&device_id).map_err(|e| Error::from_reason(e.to_string()))?;
    InkLibrary::open(
        path,
        core::OpenOptions {
            device_id: Some(device),
            app_data_dir: None,
            ..Default::default()
        },
    )
}

#[napi]
pub struct InkLibrary {
    pub(crate) inner: Arc<core::Library>,
}

/// The library opened last, for `markdownHtml`.
static LAST_OPENED: Mutex<Option<Weak<core::Library>>> = Mutex::new(None);

pub(crate) fn last_opened() -> Option<Arc<core::Library>> {
    LAST_OPENED
        .lock()
        .unwrap_or_else(|e| e.into_inner())
        .as_ref()
        .and_then(Weak::upgrade)
}

impl InkLibrary {
    pub(crate) fn open(path: String, options: core::OpenOptions) -> Result<Self> {
        Ok(Self::wrap(
            core::Library::open_shared(path, options).map_err(to_js_error)?,
        ))
    }

    pub(crate) fn wrap(inner: Arc<core::Library>) -> Self {
        *LAST_OPENED.lock().unwrap_or_else(|e| e.into_inner()) = Some(Arc::downgrade(&inner));
        InkLibrary { inner }
    }

    fn with<T>(&self, f: impl FnOnce(&core::Library) -> T) -> T {
        f(&self.inner)
    }
}

#[napi]
impl InkLibrary {
    #[napi]
    pub fn id(&self) -> String {
        self.with(|lib| lib.id().to_owned())
    }

    #[napi]
    pub fn name(&self) -> String {
        self.with(|lib| lib.name().to_owned())
    }

    #[napi]
    pub fn device_id(&self) -> String {
        self.with(|lib| lib.device_id().to_string())
    }

    #[napi]
    pub fn list_notebooks(&self) -> Result<Vec<NotebookSummary>> {
        self.with(|lib| {
            lib.list_notebooks()
                .map(|list| list.into_iter().map(Into::into).collect())
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn create_notebook(&self, title: String) -> Result<NotebookSummary> {
        self.with(|lib| {
            lib.create_notebook(&title)
                .map(Into::into)
                .map_err(to_js_error)
        })
    }

    /// Debug builds and performance runs: the fixed notebook of `pages`
    /// pages of handwriting (`docs/perf/measuring.md`), created once.
    #[napi]
    pub fn seed_perf_notebook(&self, pages: u32) -> Result<NotebookSummary> {
        self.with(|lib| {
            lib.seed_perf_notebook(pages)
                .map(Into::into)
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn open_notebook(&self, id: String) -> Result<InkNotebook> {
        let id = core::NotebookId::parse(&id).map_err(|e| Error::from_reason(e.to_string()))?;
        let notebook = self
            .with(|lib| lib.open_notebook_shared(&id))
            .map_err(to_js_error)?;
        Ok(InkNotebook::new(notebook))
    }

    /// Moves pages to the end of another notebook (PAG-08, Move to); returns the copies' ids.
    #[napi]
    pub fn move_pages(
        &self,
        from: String,
        page_ids: Vec<String>,
        to: String,
    ) -> Result<Vec<String>> {
        let from = core::NotebookId::parse(&from).map_err(|e| Error::from_reason(e.to_string()))?;
        let to = core::NotebookId::parse(&to).map_err(|e| Error::from_reason(e.to_string()))?;
        let pages = page_ids
            .iter()
            .map(|p| ink::page_id(p))
            .collect::<Result<Vec<_>>>()?;
        let copies = self
            .with(|lib| lib.move_pages(&from, &pages, &to))
            .map_err(to_js_error)?;
        Ok(copies.iter().map(ToString::to_string).collect())
    }

    /// Undoes a move: the pages come back in their places and the copies go.
    #[napi]
    pub fn undo_move_pages(
        &self,
        from: String,
        page_ids: Vec<String>,
        to: String,
        copies: Vec<String>,
    ) -> Result<()> {
        let from = core::NotebookId::parse(&from).map_err(|e| Error::from_reason(e.to_string()))?;
        let to = core::NotebookId::parse(&to).map_err(|e| Error::from_reason(e.to_string()))?;
        let pages = page_ids
            .iter()
            .map(|p| ink::page_id(p))
            .collect::<Result<Vec<_>>>()?;
        let copies = copies
            .iter()
            .map(|p| ink::page_id(p))
            .collect::<Result<Vec<_>>>()?;
        self.with(|lib| lib.undo_move_pages(&from, &pages, &to, &copies))
            .map_err(to_js_error)
    }

    #[napi]
    pub fn pen_presets(&self) -> Result<Vec<PenPreset>> {
        self.with(|lib| {
            lib.pen_presets()
                .map(|list| list.into_iter().map(Into::into).collect())
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn set_pen_presets(&self, presets: Vec<PenPreset>) -> Result<()> {
        let presets = presets
            .into_iter()
            .map(PenPreset::into_core)
            .collect::<Result<Vec<_>>>()?;
        self.with(|lib| lib.set_pen_presets(presets).map_err(to_js_error))
    }
}
