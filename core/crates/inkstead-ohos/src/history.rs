// SPDX-License-Identifier: GPL-3.0-or-later

//! Version history per note (M8, ORG-12), the same API as the UniFFI
//! bindings: notes, notebook pages, and the annotations and ink of PDFs
//! and EPUBs.

use inkstead_core as core;
use napi_derive_ohos::napi;
use napi_ohos::Result;
use napi_ohos::bindgen_prelude::Buffer;

use crate::document::InkDocument;
use crate::ink::{InkNotebook, lock, page_id};
use crate::library::LibraryItem;
use crate::{InkLibrary, to_js_error};

#[napi(string_enum = "kebab-case")]
pub enum VersionReason {
    First,
    Edited,
    BeforeChange,
    Restored,
    External,
}

impl From<core::VersionReason> for VersionReason {
    fn from(r: core::VersionReason) -> Self {
        match r {
            core::VersionReason::First => VersionReason::First,
            core::VersionReason::Edited => VersionReason::Edited,
            core::VersionReason::BeforeChange => VersionReason::BeforeChange,
            core::VersionReason::Restored => VersionReason::Restored,
            core::VersionReason::External => VersionReason::External,
        }
    }
}

#[napi(object)]
pub struct NoteVersion {
    pub id: String,
    pub time_ms: i64,
    pub device_id: String,
    pub device_name: String,
    pub this_device: bool,
    pub reason: VersionReason,
    pub name: Option<String>,
    pub restored_from_ms: Option<i64>,
    pub length: u32,
}

impl From<core::NoteVersion> for NoteVersion {
    fn from(v: core::NoteVersion) -> Self {
        NoteVersion {
            id: v.id,
            time_ms: v.time_ms,
            device_id: v.device_id,
            device_name: v.device_name,
            this_device: v.this_device,
            reason: v.reason.into(),
            name: v.name,
            restored_from_ms: v.restored_from_ms,
            length: v.length,
        }
    }
}

#[napi(string_enum = "lowercase")]
pub enum DiffKind {
    Same,
    Added,
    Removed,
}

#[napi(object)]
pub struct DiffSpan {
    pub kind: DiffKind,
    pub text: String,
}

impl From<core::DiffSpan> for DiffSpan {
    fn from(s: core::DiffSpan) -> Self {
        DiffSpan {
            kind: match s.kind {
                core::DiffKind::Same => DiffKind::Same,
                core::DiffKind::Added => DiffKind::Added,
                core::DiffKind::Removed => DiffKind::Removed,
            },
            text: s.text,
        }
    }
}

/// A version of a notebook page, or of the annotations of a document
/// (`pageId` empty).
#[napi(object)]
pub struct PageVersion {
    pub page_id: Option<String>,
    /// Position among the notebook's pages, or the PDF page, from 0.
    pub page: Option<u32>,
    pub version: NoteVersion,
}

impl From<core::PageVersion> for PageVersion {
    fn from(v: core::PageVersion) -> Self {
        PageVersion {
            page_id: v.page_id.map(|p| p.to_string()),
            page: v.page,
            version: v.version.into(),
        }
    }
}

fn optional_page(id: Option<String>) -> Result<Option<core::PageId>> {
    id.filter(|p| !p.is_empty())
        .map(|p| page_id(&p))
        .transpose()
}

#[napi]
impl InkNotebook {
    #[napi]
    pub fn page_versions(&self) -> Result<Vec<PageVersion>> {
        lock(&self.inner)
            .page_versions()
            .map(|v| v.into_iter().map(Into::into).collect())
            .map_err(to_js_error)
    }

    #[napi]
    pub fn page_version_png(
        &self,
        page_id: String,
        version: String,
        scale: f64,
        changes: bool,
    ) -> Result<Buffer> {
        let page = crate::ink::page_id(&page_id)?;
        lock(&self.inner)
            .page_version_png(&page, &version, scale as f32, changes)
            .map(Into::into)
            .map_err(to_js_error)
    }

    #[napi]
    pub fn restore_page_version(&self, page_id: String, version: String) -> Result<()> {
        let page = crate::ink::page_id(&page_id)?;
        lock(&self.inner)
            .restore_page_version(&page, &version)
            .map_err(to_js_error)
    }

    #[napi]
    pub fn name_page_version(&self, page_id: String, version: String, name: String) -> Result<()> {
        let page = crate::ink::page_id(&page_id)?;
        lock(&self.inner)
            .name_page_version(&page, &version, &name)
            .map_err(to_js_error)
    }

    #[napi]
    pub fn checkpoint_pages(&self) -> Result<bool> {
        lock(&self.inner).checkpoint_pages().map_err(to_js_error)
    }
}

#[napi]
impl InkDocument {
    #[napi]
    pub fn versions(&self) -> Result<Vec<PageVersion>> {
        self.inner
            .versions()
            .map(|v| v.into_iter().map(Into::into).collect())
            .map_err(to_js_error)
    }

    #[napi]
    pub fn annotations_version_text(&self, version: String) -> Result<String> {
        self.inner
            .annotations_version_text(&version)
            .map_err(to_js_error)
    }

    #[napi]
    pub fn annotations_version_changes(&self, version: String) -> Result<Vec<DiffSpan>> {
        self.inner
            .annotations_version_changes(&version)
            .map(|v| v.into_iter().map(Into::into).collect())
            .map_err(to_js_error)
    }

    #[napi]
    pub fn page_version_png(
        &self,
        page_id: String,
        version: String,
        scale: f64,
        changes: bool,
    ) -> Result<Buffer> {
        let page = crate::ink::page_id(&page_id)?;
        self.inner
            .page_version_png(&page, &version, scale as f32, changes)
            .map(Into::into)
            .map_err(to_js_error)
    }

    #[napi]
    pub fn restore_version(&self, page_id: Option<String>, version: String) -> Result<()> {
        let page = optional_page(page_id)?;
        self.inner
            .restore_version(page.as_ref(), &version)
            .map_err(to_js_error)
    }

    #[napi]
    pub fn name_version(
        &self,
        page_id: Option<String>,
        version: String,
        name: String,
    ) -> Result<()> {
        let page = optional_page(page_id)?;
        self.inner
            .name_version(page.as_ref(), &version, &name)
            .map_err(to_js_error)
    }
}

#[napi]
impl InkLibrary {
    #[napi]
    pub fn note_versions(&self, path: String) -> Result<Vec<NoteVersion>> {
        self.with(|lib| {
            lib.note_versions(&path)
                .map(|v| v.into_iter().map(Into::into).collect())
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn version_text(&self, path: String, version: String) -> Result<String> {
        self.with(|lib| lib.version_text(&path, &version).map_err(to_js_error))
    }

    #[napi]
    pub fn version_changes(&self, path: String, version: String) -> Result<Vec<DiffSpan>> {
        self.with(|lib| {
            lib.version_changes(&path, &version)
                .map(|v| v.into_iter().map(Into::into).collect())
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn restore_version(&self, path: String, version: String) -> Result<()> {
        self.with(|lib| lib.restore_version(&path, &version).map_err(to_js_error))
    }

    #[napi]
    pub fn copy_version(&self, path: String, version: String) -> Result<LibraryItem> {
        self.with(|lib| {
            lib.copy_version(&path, &version)
                .map(Into::into)
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn copy_notebook_version(
        &self,
        path: String,
        page_id: String,
        version: String,
    ) -> Result<LibraryItem> {
        let page = crate::ink::page_id(&page_id)?;
        self.with(|lib| {
            lib.copy_notebook_version(&path, &page, &version)
                .map(Into::into)
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn name_version(&self, path: String, version: String, name: String) -> Result<()> {
        self.with(|lib| {
            lib.name_version(&path, &version, &name)
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn checkpoint_note(&self, path: String) -> Result<bool> {
        self.with(|lib| lib.checkpoint_note(&path).map_err(to_js_error))
    }
}
