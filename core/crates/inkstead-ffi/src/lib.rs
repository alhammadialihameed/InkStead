// SPDX-License-Identifier: GPL-3.0-or-later

//! UniFFI bindings for the Swift (iPadOS, iOS) and Kotlin (Android) apps.
//!
//! This crate only translates types; all logic lives in `inkstead-core`.
//! The exported API is deliberately small in M0:
//!
//! - `core_version() -> String`
//! - `open_library(path) -> InkLibrary`
//! - `open_library_as_device(path, device_id) -> InkLibrary`
//! - `InkLibrary.list_notebooks() -> [NotebookSummary]`
//! - `InkLibrary.create_notebook(title) -> NotebookSummary`

use std::sync::{Arc, Mutex};

use inkstead_core as core;

uniffi::setup_scaffolding!();

/// Errors thrown to Swift and Kotlin.
#[derive(Debug, thiserror::Error, uniffi::Error)]
pub enum InksteadError {
    /// A file or folder could not be read or written.
    #[error("{detail}")]
    Io { detail: String },
    /// A file is damaged or not in the expected format.
    #[error("{detail}")]
    Format { detail: String },
    /// A file was written by a newer version of Inkstead.
    #[error("{detail}")]
    NewerVersion { detail: String },
    #[error("{detail}")]
    NotFound { detail: String },
    #[error("{detail}")]
    InvalidArgument { detail: String },
    /// The CRDT log could not be read.
    #[error("{detail}")]
    Sync { detail: String },
}

impl From<core::Error> for InksteadError {
    fn from(e: core::Error) -> Self {
        let detail = e.to_string();
        match e {
            core::Error::Io { .. } => InksteadError::Io { detail },
            core::Error::Json { .. } | core::Error::Format { .. } => {
                InksteadError::Format { detail }
            }
            core::Error::NewerVersion { .. } => InksteadError::NewerVersion { detail },
            core::Error::NotFound(_) => InksteadError::NotFound { detail },
            core::Error::InvalidArgument(_) => InksteadError::InvalidArgument { detail },
            core::Error::Crdt { .. } => InksteadError::Sync { detail },
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum NotebookKind {
    /// A handwritten notebook (`Name.ink/`).
    Ink,
    /// A Markdown note (`Name.md`).
    Markdown,
}

impl From<core::NotebookKind> for NotebookKind {
    fn from(kind: core::NotebookKind) -> Self {
        match kind {
            core::NotebookKind::Ink => NotebookKind::Ink,
            core::NotebookKind::Markdown => NotebookKind::Markdown,
        }
    }
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct NotebookSummary {
    pub id: String,
    pub title: String,
    pub kind: NotebookKind,
    /// Last change, Unix milliseconds.
    pub modified_ms: i64,
}

impl From<core::NotebookSummary> for NotebookSummary {
    fn from(s: core::NotebookSummary) -> Self {
        NotebookSummary {
            id: s.id,
            title: s.title,
            kind: s.kind.into(),
            modified_ms: s.modified_ms,
        }
    }
}

/// The core version string, for Settings > About.
#[uniffi::export]
pub fn core_version() -> String {
    core::core_version()
}

/// Opens (and if needed creates) the library folder at `path`.
#[uniffi::export]
pub fn open_library(path: String) -> Result<Arc<InkLibrary>, InksteadError> {
    InkLibrary::open(path, core::OpenOptions::default())
}

/// Like `open_library`, with the device id the app keeps in its private
/// storage (`d-` followed by a ULID).
#[uniffi::export]
pub fn open_library_as_device(
    path: String,
    device_id: String,
) -> Result<Arc<InkLibrary>, InksteadError> {
    let device = core::DeviceId::parse(&device_id).map_err(|e| InksteadError::InvalidArgument {
        detail: e.to_string(),
    })?;
    InkLibrary::open(
        path,
        core::OpenOptions {
            device_id: Some(device),
        },
    )
}

/// Makes a new device id for `open_library_as_device`.
#[uniffi::export]
pub fn new_device_id() -> String {
    core::DeviceId::generate().to_string()
}

/// An open library. Safe to use from any thread.
#[derive(uniffi::Object)]
pub struct InkLibrary {
    inner: Mutex<core::Library>,
}

impl InkLibrary {
    fn open(path: String, options: core::OpenOptions) -> Result<Arc<Self>, InksteadError> {
        let inner = core::Library::open_with(path, options)?;
        Ok(Arc::new(InkLibrary {
            inner: Mutex::new(inner),
        }))
    }

    fn with<T>(&self, f: impl FnOnce(&core::Library) -> T) -> T {
        let guard = self.inner.lock().unwrap_or_else(|e| e.into_inner());
        f(&guard)
    }
}

#[uniffi::export]
impl InkLibrary {
    pub fn id(&self) -> String {
        self.with(|lib| lib.id().to_owned())
    }

    pub fn name(&self) -> String {
        self.with(|lib| lib.name().to_owned())
    }

    pub fn device_id(&self) -> String {
        self.with(|lib| lib.device_id().to_string())
    }

    /// Notebooks and Markdown notes, newest first.
    pub fn list_notebooks(&self) -> Result<Vec<NotebookSummary>, InksteadError> {
        self.with(|lib| Ok(lib.list_notebooks()?.into_iter().map(Into::into).collect()))
    }

    /// Creates a notebook with one empty A4 page.
    pub fn create_notebook(&self, title: String) -> Result<NotebookSummary, InksteadError> {
        self.with(|lib| Ok(lib.create_notebook(&title)?.into()))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn api_round_trip() {
        let dir = tempfile::tempdir().unwrap();
        let lib = open_library(dir.path().to_string_lossy().into_owned()).unwrap();
        assert!(lib.list_notebooks().unwrap().is_empty());
        let created = lib.create_notebook("Biology".into()).unwrap();
        assert_eq!(created.kind, NotebookKind::Ink);
        assert_eq!(lib.list_notebooks().unwrap(), vec![created]);
        assert_eq!(core_version(), env!("CARGO_PKG_VERSION"));
    }

    #[test]
    fn errors_map_to_ffi_errors() {
        let err = open_library_as_device("/tmp".into(), "not-a-device".into()).err();
        assert!(matches!(err, Some(InksteadError::InvalidArgument { .. })));
        let file = tempfile::NamedTempFile::new().unwrap();
        let err = open_library(file.path().to_string_lossy().into_owned()).err();
        assert!(matches!(
            err,
            Some(InksteadError::Io { .. } | InksteadError::InvalidArgument { .. })
        ));
        assert!(new_device_id().starts_with("d-"));
    }
}
