// SPDX-License-Identifier: GPL-3.0-or-later

//! UniFFI bindings for the Swift (iPadOS, iOS) and Kotlin (Android) apps.
//!
//! This crate only translates types; all logic lives in `inkstead-core`.
//! The API is described in `core/README.md`.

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
mod design;
mod display;
pub use design::*;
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
mod knowledge;
mod library;
mod livemath;
mod looks;
mod math;
mod onenote;
mod pageflow;
mod paper;
mod planner;
mod recognize;
mod scan;
mod search;
mod secrets;
mod selection;
mod shapes;
mod slides;
mod speech;
mod study;
mod sync;
mod system_search;
mod tables;
mod tasks;
mod touch;
mod transport;
mod watercolor;
mod workspace;

pub use ai::*;
pub use audio::*;
pub use canvas::*;
pub use collab::*;
pub use document::*;
pub use encryption::*;
pub use exchange::*;
pub use fill::*;
pub use graph::*;
pub use history::*;
pub use import::{ImportRun, ImportRunReport, ImportUndo};
pub use ink::*;
pub use inkblock::*;
pub use library::*;
pub use planner::*;
pub use recognize::*;
pub use scan::*;
pub use slides::{SlideSplit, SlideSplitInfo, slide_split_info, slide_split_patch};
pub use speech::*;
pub use sync::*;
pub use tables::*;
pub use workspace::*;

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
    /// The CRDT log could not be read, or sync failed (network, server,
    /// pairing or recovery).
    #[error("{detail}")]
    Sync { detail: String },
    /// An encrypted note is locked (SYN-23), or an encrypted archive needs a password.
    #[error("{detail}")]
    Locked { detail: String },
    /// A password or recovery code is wrong.
    #[error("{detail}")]
    WrongPassword { detail: String },
    /// A new password for encrypted notes is too easy to guess.
    #[error("{detail}")]
    WeakPassword { detail: String },
    /// This device's sync keys are gone from the keystore while the library is set up to sync: offer the recovery
    /// code. The core never makes new keys here.
    #[error("{detail}")]
    SecretsMissing { detail: String },
    /// This device's sync keys cannot be read yet (the device was not unlocked since it started): sync starts once
    /// they can, at the next `retry_sync_if_unavailable`.
    #[error("{detail}")]
    SecretsUnavailable { detail: String },
    /// A WebDAV or Nextcloud address uses plain http outside the person's own
    /// network (#877): offer "Edit address".
    #[error("{detail}")]
    InsecureTransport { detail: String },
    #[error("{detail}")]
    ImportUndoUnavailable { detail: String },
    #[error("this PDF requires a password")]
    PdfPasswordRequired,
    #[error("incorrect PDF password")]
    PdfPasswordIncorrect,
    #[error("PDF opening cancelled")]
    PdfOpenCancelled,
}

impl From<core::Error> for InksteadError {
    fn from(e: core::Error) -> Self {
        let detail = e.to_string();
        match e {
            core::Error::PdfPasswordRequired => Self::PdfPasswordRequired,
            core::Error::PdfPasswordIncorrect => Self::PdfPasswordIncorrect,
            core::Error::PdfOpenCancelled => Self::PdfOpenCancelled,

            core::Error::Io { .. } => InksteadError::Io { detail },
            core::Error::Json { .. }
            | core::Error::Format { .. }
            | core::Error::EncryptionSettingUnreadable => InksteadError::Format { detail },
            core::Error::NewerVersion { .. } => InksteadError::NewerVersion { detail },
            core::Error::NotFound(_) => InksteadError::NotFound { detail },
            core::Error::InvalidArgument(_) => InksteadError::InvalidArgument { detail },
            core::Error::Crdt { .. } | core::Error::Sync(_) => InksteadError::Sync { detail },
            core::Error::Index(_) => InksteadError::Io { detail },
            core::Error::Locked | core::Error::PasswordRequired => InksteadError::Locked { detail },
            core::Error::WrongPassword => InksteadError::WrongPassword { detail },
            core::Error::WeakPassword => InksteadError::WeakPassword { detail },
            core::Error::SecretsMissing => InksteadError::SecretsMissing { detail },
            core::Error::SecretsUnavailable => InksteadError::SecretsUnavailable { detail },
            core::Error::InsecureTransport => InksteadError::InsecureTransport { detail },
            core::Error::ImportUndoUnavailable => InksteadError::ImportUndoUnavailable { detail },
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
            app_data_dir: None,
            ..Default::default()
        },
    )
}

/// Makes a new device id for `open_library_as_device`.
#[uniffi::export]
pub fn new_device_id() -> String {
    core::DeviceId::generate().to_string()
}

/// An open library. Safe to use from any thread; search, reindex and
/// listings can run on background threads alongside each other.
#[derive(uniffi::Object)]
pub struct InkLibrary {
    pub(crate) inner: Arc<core::Library>,
}

/// The library opened last, for [`markdown_html`].
static LAST_OPENED: Mutex<Option<Weak<core::Library>>> = Mutex::new(None);

pub(crate) fn last_opened() -> Option<Arc<core::Library>> {
    LAST_OPENED
        .lock()
        .unwrap_or_else(|e| e.into_inner())
        .as_ref()
        .and_then(Weak::upgrade)
}

impl InkLibrary {
    pub(crate) fn open(
        path: String,
        options: core::OpenOptions,
    ) -> Result<Arc<Self>, InksteadError> {
        Ok(Self::wrap(core::Library::open_shared(path, options)?))
    }

    pub(crate) fn wrap(inner: Arc<core::Library>) -> Arc<Self> {
        *LAST_OPENED.lock().unwrap_or_else(|e| e.into_inner()) = Some(Arc::downgrade(&inner));
        Arc::new(InkLibrary { inner })
    }

    fn with<T>(&self, f: impl FnOnce(&core::Library) -> T) -> T {
        f(&self.inner)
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

    /// Debug builds and performance runs: the fixed notebook of `pages`
    /// pages of handwriting (`docs/perf/measuring.md`), created once.
    pub fn seed_perf_notebook(&self, pages: u32) -> Result<NotebookSummary, InksteadError> {
        self.with(|lib| Ok(lib.seed_perf_notebook(pages)?.into()))
    }

    /// Opens a notebook by id (`b-...`). Opening it again while it is open
    /// returns the same notebook, which receives changes from other devices.
    pub fn open_notebook(&self, id: String) -> Result<Arc<InkNotebook>, InksteadError> {
        let id = core::NotebookId::parse(&id).map_err(|e| InksteadError::InvalidArgument {
            detail: e.to_string(),
        })?;
        let notebook = self.with(|lib| lib.open_notebook_shared(&id))?;
        Ok(InkNotebook::new(notebook))
    }

    /// Moves pages to the end of another notebook (PAG-08, Move to). The
    /// pages wait in the source's Deleted pages; returns the copies' ids.
    pub fn move_pages(
        &self,
        from: String,
        page_ids: Vec<String>,
        to: String,
    ) -> Result<Vec<String>, InksteadError> {
        let (from, to) = (notebook_id(&from)?, notebook_id(&to)?);
        let pages = page_ids
            .iter()
            .map(|p| ink::page_id(p))
            .collect::<Result<Vec<_>, _>>()?;
        let copies = self.with(|lib| lib.move_pages(&from, &pages, &to))?;
        Ok(copies.iter().map(ToString::to_string).collect())
    }

    /// Undoes a move: the pages come back in their places and the copies go.
    pub fn undo_move_pages(
        &self,
        from: String,
        page_ids: Vec<String>,
        to: String,
        copies: Vec<String>,
    ) -> Result<(), InksteadError> {
        let (from, to) = (notebook_id(&from)?, notebook_id(&to)?);
        let pages = page_ids
            .iter()
            .map(|p| ink::page_id(p))
            .collect::<Result<Vec<_>, _>>()?;
        let copies = copies
            .iter()
            .map(|p| ink::page_id(p))
            .collect::<Result<Vec<_>, _>>()?;
        Ok(self.with(|lib| lib.undo_move_pages(&from, &pages, &to, &copies))?)
    }

    /// The pen box, in order. Six defaults until it is first saved.
    pub fn pen_presets(&self) -> Result<Vec<PenPreset>, InksteadError> {
        self.with(|lib| Ok(lib.pen_presets()?.into_iter().map(Into::into).collect()))
    }

    /// Replaces the pen box (at most 24 presets). Give new presets an empty
    /// id; the core assigns one.
    pub fn set_pen_presets(&self, presets: Vec<PenPreset>) -> Result<(), InksteadError> {
        let presets = presets
            .into_iter()
            .map(PenPreset::into_core)
            .collect::<Result<Vec<_>, _>>()?;
        self.with(|lib| Ok(lib.set_pen_presets(presets)?))
    }
}

fn notebook_id(id: &str) -> Result<core::NotebookId, InksteadError> {
    core::NotebookId::parse(id).map_err(|e| InksteadError::InvalidArgument {
        detail: e.to_string(),
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn existing_clients_keep_the_pre_r15_scheduling_id() {
        let dir = tempfile::tempdir().unwrap();
        let lib = open_library(dir.path().to_string_lossy().into_owned()).unwrap();
        let item = lib.create_note(String::new(), "Home".into()).unwrap();
        let note = lib.open_note(item.path).unwrap();
        note.set_text("- [ ] Water plants (@2030-01-01 09:00 UTC)\n".into());
        note.save().unwrap();

        let plain = lib.reminders(0, 10).unwrap().remove(0);
        let checked = lib.reminders_checked(0, 10).unwrap().reminders.remove(0);
        assert_eq!(plain.id, "r-7b5146f18b31526968a120b3");
        assert_eq!(checked.id, "r-7b5146f18b31526968a120b3");
    }

    #[test]
    fn tied_reminders_keep_the_legacy_order_at_the_limit() {
        let dir = tempfile::tempdir().unwrap();
        let data = tempfile::tempdir().unwrap();
        let metadata = dir.path().join(".inkstead");
        std::fs::create_dir(&metadata).unwrap();
        std::fs::write(
            metadata.join("library.json"),
            r#"{"id":"r15-tie-fixture","name":"Reminders","format":1,"created":"2026-01-01T00:00:00Z"}"#,
        )
        .unwrap();
        let lib = InkLibrary::open(
            dir.path().to_string_lossy().into_owned(),
            core::OpenOptions {
                app_data_dir: Some(data.path().to_owned()),
                ..core::OpenOptions::default()
            },
        )
        .unwrap();
        let item = lib.create_note(String::new(), "Home".into()).unwrap();
        let note = lib.open_note(item.path).unwrap();
        note.set_text(
            "- [ ] Water plants (@2030-01-01 09:00 UTC)\n- [ ] Buy milk (@2030-01-01 09:00 UTC)\n"
                .into(),
        );
        note.save().unwrap();

        // Buy milk sorts first by legacy id. Water plants sorts first by scoped id.
        let reminders = lib.reminders(0, 2).unwrap();
        assert_eq!(reminders.len(), 2);
        assert_eq!(reminders[0].fire_at_ms, reminders[1].fire_at_ms);
        assert_eq!(reminders[0].id, "r-7008a37314d565877c6e29e7");
        assert_eq!(reminders[0].scoped_id, "r2-5467135347c87beb3dd01603");
        assert_eq!(reminders[1].id, "r-7b5146f18b31526968a120b3");
        assert_eq!(reminders[1].scoped_id, "r2-14f64b82e58c54120f304ef1");
        let expected = vec![reminders[0].clone()];
        assert_eq!(lib.reminders(0, 1).unwrap(), expected);
        assert_eq!(lib.reminders_checked(0, 1).unwrap().reminders, expected);
    }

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

    fn pt(x: f32, y: f32, t_ms: u32) -> InkPoint {
        InkPoint {
            x,
            y,
            pressure: 0.5,
            altitude: 1.0,
            azimuth: 0.8,
            t_ms,
        }
    }

    fn pen(tool: PenTool) -> StrokeStyle {
        StrokeStyle {
            tool,
            color: "#1A1A1A".into(),
            width: 1.5,
        }
    }

    #[test]
    fn notebook_and_page_api() {
        let dir = tempfile::tempdir().unwrap();
        let lib = open_library(dir.path().to_string_lossy().into_owned()).unwrap();
        let summary = lib.create_notebook("Physics".into()).unwrap();
        let book = lib.open_notebook(summary.id.clone()).unwrap();
        assert_eq!(book.id(), summary.id);
        assert_eq!(book.title(), "Physics");
        assert_eq!(builtin_templates(), ["blank", "lined", "dotted", "grid"]);

        let first = book.pages()[0].clone();
        assert_eq!(first.template, "lined");
        let second = book.add_page(1, "grid".into()).unwrap();
        assert_eq!(second.index, 1);
        book.move_page(1, 0).unwrap();
        assert_eq!(book.pages()[0].id, second.id);
        book.set_bookmark(first.id.clone(), true).unwrap();
        assert!(book.pages()[1].bookmarked);

        let page = book.open_page(first.id.clone()).unwrap();
        let points: Vec<InkPoint> = (0..50).map(|i| pt(10.0 + i as f32, 50.0, i * 8)).collect();
        // The live outline equals the committed one.
        let live = stroke_outline(pen(PenTool::Fountain), points.clone());
        let view = page.add_stroke(pen(PenTool::Fountain), points).unwrap();
        assert_eq!(view.outline, live);
        assert!(view.bbox.width > 48.0 && view.bbox.height > 0.5);
        assert!(page.can_undo());

        let ids = page.select_lasso(vec![0.0, 40.0, 100.0, 40.0, 100.0, 60.0, 0.0, 60.0]);
        assert_eq!(ids, vec![view.id.clone()]);
        let moved = page.transform(
            ids.clone(),
            Affine {
                a: 1.0,
                b: 0.0,
                c: 0.0,
                d: 1.0,
                tx: 0.0,
                ty: 100.0,
            },
        );
        assert_eq!(moved.removed, ids);
        assert!(moved.added[0].bbox.y > 140.0);
        let cut = page.erase_partial(vec![pt(30.0, 150.0, 0), pt(30.0, 151.0, 8)], 3.0);
        assert_eq!(cut.added.len(), 2);
        let erased = page.erase_strokes_at(vec![pt(55.0, 150.0, 0)], 2.0);
        assert_eq!(erased.removed.len(), 1);
        assert_eq!(page.strokes().len(), 1);
        page.undo();
        page.undo();
        page.undo();
        assert_eq!(page.strokes()[0].id, view.id);
        page.redo();
        assert!(page.can_redo());
        page.save().unwrap();
        let svg = book.page_svg(first.id.clone()).unwrap();
        assert!(svg.contains("<path data-id=\""));
        assert_eq!(page.summary().unwrap().index, 1);

        let copy = book.duplicate_page(first.id.clone()).unwrap();
        assert_eq!(copy.index, 2);
        book.delete_page(second.id.clone()).unwrap();
        assert_eq!(book.pages().len(), 2);
        book.set_template(copy.id.clone(), "dotted".into()).unwrap();
        assert_eq!(book.pages()[1].template, "dotted");

        let presets = lib.pen_presets().unwrap();
        assert_eq!(presets.len(), 6);
        assert_eq!(presets[3].style.tool, PenTool::Fountain);
        lib.set_pen_presets(presets[..2].to_vec()).unwrap();
        assert_eq!(lib.pen_presets().unwrap().len(), 2);
        let bad = PenPreset {
            id: String::new(),
            name: "Bad".into(),
            style: StrokeStyle {
                tool: PenTool::Pencil,
                color: "blue".into(),
                width: 1.0,
            },
        };
        assert!(matches!(
            lib.set_pen_presets(vec![bad]),
            Err(InksteadError::InvalidArgument { .. })
        ));
        assert!(stroke_outline(pen(PenTool::Ballpoint), Vec::new()).is_empty());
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
