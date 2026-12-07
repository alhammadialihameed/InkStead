// SPDX-License-Identifier: GPL-3.0-or-later

//! Version history per note (M8, ORG-12): the timeline, a version's text
//! and changes, restore and names. Notebooks keep versions per page, and
//! PDFs and EPUBs of their annotations and ink pages.

use inkstead_core as core;

use crate::ink::lock;
use crate::{InkDocument, InkLibrary, InkNotebook, InksteadError, LibraryItem};

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum VersionReason {
    /// The note as it was when version history first saw it.
    First,
    /// After a stretch of editing, or when the note was closed.
    Edited,
    /// Just before a restore, a large paste or delete, or a change made
    /// outside Inkstead.
    BeforeChange,
    /// Right after an older version was restored.
    Restored,
    /// The file was changed outside Inkstead.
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

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct NoteVersion {
    pub id: String,
    pub time_ms: i64,
    pub device_id: String,
    /// The device's sync name; empty when it had none.
    pub device_name: String,
    pub this_device: bool,
    pub reason: VersionReason,
    pub name: Option<String>,
    /// For a restore: the time of the version brought back.
    pub restored_from_ms: Option<i64>,
    /// Length of the text in UTF-16 code units.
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

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum DiffKind {
    Same,
    Added,
    Removed,
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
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

/// A version of a notebook page, or of the annotations of a document.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct PageVersion {
    /// The page; `None` for the annotations of a PDF or EPUB.
    pub page_id: Option<String>,
    /// The page's position among the notebook's pages, or the PDF page of
    /// a document's ink, from 0. `None` for annotations.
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

fn optional_page(id: Option<String>) -> Result<Option<core::PageId>, InksteadError> {
    id.map(|p| crate::ink::page_id(&p)).transpose()
}

#[uniffi::export]
impl InkNotebook {
    /// The saved versions of every page, newest first.
    pub fn page_versions(&self) -> Result<Vec<PageVersion>, InksteadError> {
        Ok(lock(&self.inner)
            .page_versions()?
            .into_iter()
            .map(Into::into)
            .collect())
    }

    /// A PNG of a page as it was in `version`, `scale` pixels per pt. With
    /// `changes`, strokes added since the version before are green and
    /// removed ones red.
    pub fn page_version_png(
        &self,
        page_id: String,
        version: String,
        scale: f32,
        changes: bool,
    ) -> Result<Vec<u8>, InksteadError> {
        let page = crate::ink::page_id(&page_id)?;
        Ok(lock(&self.inner).page_version_png(&page, &version, scale, changes)?)
    }

    /// Makes a page what it was in `version`, as an edit that syncs and that
    /// Undo in the page takes back. An open page gets the change from
    /// `take_remote_change`.
    pub fn restore_page_version(
        &self,
        page_id: String,
        version: String,
    ) -> Result<(), InksteadError> {
        let page = crate::ink::page_id(&page_id)?;
        Ok(lock(&self.inner).restore_page_version(&page, &version)?)
    }

    /// Names a version of a page, or clears the name with an empty one.
    pub fn name_page_version(
        &self,
        page_id: String,
        version: String,
        name: String,
    ) -> Result<(), InksteadError> {
        let page = crate::ink::page_id(&page_id)?;
        Ok(lock(&self.inner).name_page_version(&page, &version, &name)?)
    }

    /// Saves a version of every page changed since its newest one. Call it
    /// when the notebook is closed. True when a version was saved.
    pub fn checkpoint_pages(&self) -> Result<bool, InksteadError> {
        Ok(lock(&self.inner).checkpoint_pages()?)
    }
}

#[uniffi::export]
impl InkDocument {
    /// The versions of the annotations and of the ink pages, newest first.
    /// `close_document` saves the last ones.
    pub fn versions(&self) -> Result<Vec<PageVersion>, InksteadError> {
        Ok(self.inner.versions()?.into_iter().map(Into::into).collect())
    }

    /// The annotations as they were in `version`, as Markdown text.
    pub fn annotations_version_text(&self, version: String) -> Result<String, InksteadError> {
        Ok(self.inner.annotations_version_text(&version)?)
    }

    /// What changed in the annotations in `version`, word by word.
    pub fn annotations_version_changes(
        &self,
        version: String,
    ) -> Result<Vec<DiffSpan>, InksteadError> {
        Ok(self
            .inner
            .annotations_version_changes(&version)?
            .into_iter()
            .map(Into::into)
            .collect())
    }

    /// A PNG of an ink page as it was in `version`, on its PDF page when
    /// the core can draw PDFs here.
    pub fn page_version_png(
        &self,
        page_id: String,
        version: String,
        scale: f32,
        changes: bool,
    ) -> Result<Vec<u8>, InksteadError> {
        let page = crate::ink::page_id(&page_id)?;
        Ok(self
            .inner
            .page_version_png(&page, &version, scale, changes)?)
    }

    /// Restores the annotations (`page_id` `None`) or an ink page as they
    /// were in `version`. Read the highlights and ink again afterwards.
    pub fn restore_version(
        &self,
        page_id: Option<String>,
        version: String,
    ) -> Result<(), InksteadError> {
        let page = optional_page(page_id)?;
        Ok(self.inner.restore_version(page.as_ref(), &version)?)
    }

    /// Names a version of the annotations (`page_id` `None`) or of an ink
    /// page, or clears the name with an empty one.
    pub fn name_version(
        &self,
        page_id: Option<String>,
        version: String,
        name: String,
    ) -> Result<(), InksteadError> {
        let page = optional_page(page_id)?;
        Ok(self.inner.name_version(page.as_ref(), &version, &name)?)
    }
}

#[uniffi::export]
impl InkLibrary {
    /// The saved versions of a note, newest first.
    pub fn note_versions(&self, path: String) -> Result<Vec<NoteVersion>, InksteadError> {
        self.with(|lib| {
            Ok(lib
                .note_versions(&path)?
                .into_iter()
                .map(Into::into)
                .collect())
        })
    }

    /// The text of a version, for the preview.
    pub fn version_text(&self, path: String, version: String) -> Result<String, InksteadError> {
        self.with(|lib| Ok(lib.version_text(&path, &version)?))
    }

    /// What changed in a version against the one before it, word by word.
    pub fn version_changes(
        &self,
        path: String,
        version: String,
    ) -> Result<Vec<DiffSpan>, InksteadError> {
        self.with(|lib| {
            Ok(lib
                .version_changes(&path, &version)?
                .into_iter()
                .map(Into::into)
                .collect())
        })
    }

    /// Makes the note's text what it was in `version`, as a normal edit
    /// that syncs and can be undone. An open editor reads the note's text
    /// again afterwards.
    pub fn restore_version(&self, path: String, version: String) -> Result<(), InksteadError> {
        self.with(|lib| Ok(lib.restore_version(&path, &version)?))
    }

    /// Creates a new Markdown note next to `path` holding the text of
    /// `version`, without changing the original note or its history.
    pub fn copy_version(
        &self,
        path: String,
        version: String,
    ) -> Result<LibraryItem, InksteadError> {
        self.with(|lib| Ok(lib.copy_version(&path, &version)?.into()))
    }

    /// Creates a new notebook next to the notebook at `path`, copying its live
    /// pages with `page_id` set to `version`, without changing the original
    /// notebook or its history.
    pub fn copy_notebook_version(
        &self,
        path: String,
        page_id: String,
        version: String,
    ) -> Result<LibraryItem, InksteadError> {
        let page = crate::ink::page_id(&page_id)?;
        self.with(|lib| Ok(lib.copy_notebook_version(&path, &page, &version)?.into()))
    }

    /// Names a version, or clears the name with an empty one.
    pub fn name_version(
        &self,
        path: String,
        version: String,
        name: String,
    ) -> Result<(), InksteadError> {
        self.with(|lib| Ok(lib.name_version(&path, &version, &name)?))
    }

    /// Saves a version if the note changed since the newest one. Call it
    /// when a note is closed. True when a version was saved.
    pub fn checkpoint_note(&self, path: String) -> Result<bool, InksteadError> {
        self.with(|lib| Ok(lib.checkpoint_note(&path)?))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn versions_through_the_bindings() {
        let dir = tempfile::tempdir().unwrap();
        let lib = crate::open_library(dir.path().to_string_lossy().into_owned()).unwrap();
        let item = lib.create_note(String::new(), "Plan".into()).unwrap();
        let note = lib.open_note(item.path.clone()).unwrap();
        let first = note.text();
        note.set_text("# Plan\n\nChanged\n".into());
        assert!(lib.checkpoint_note(item.path.clone()).unwrap());
        let versions = lib.note_versions(item.path.clone()).unwrap();
        assert_eq!(versions.len(), 2);
        assert_eq!(versions[1].reason, VersionReason::First);
        assert!(
            lib.version_changes(item.path.clone(), versions[0].id.clone())
                .unwrap()
                .iter()
                .any(|s| s.kind == DiffKind::Added && s.text.contains("Changed"))
        );
        lib.restore_version(item.path.clone(), versions[1].id.clone())
            .unwrap();
        assert_eq!(note.text(), first);
        lib.name_version(item.path.clone(), versions[1].id.clone(), "Start".into())
            .unwrap();
        let copy = lib
            .copy_version(item.path.clone(), versions[1].id.clone())
            .unwrap();
        assert_eq!(copy.path, "Plan (2).md");
        assert_eq!(lib.open_note(copy.path).unwrap().text(), first);
        let versions = lib.note_versions(item.path).unwrap();
        assert_eq!(versions[0].reason, VersionReason::Restored);
        assert_eq!(versions.last().unwrap().name.as_deref(), Some("Start"));
    }

    #[test]
    fn page_versions_through_the_bindings() {
        let dir = tempfile::tempdir().unwrap();
        let lib = crate::open_library(dir.path().to_string_lossy().into_owned()).unwrap();
        let summary = lib.create_notebook("Physics".into()).unwrap();
        let book = lib.open_notebook(summary.id).unwrap();
        let first = book.pages()[0].id.clone();
        let page = book.open_page(first.clone()).unwrap();
        let points: Vec<crate::InkPoint> = (0..20)
            .map(|i| crate::InkPoint {
                x: 10.0 + i as f32,
                y: 50.0,
                pressure: 0.5,
                altitude: 1.0,
                azimuth: 0.0,
                t_ms: i * 8,
            })
            .collect();
        let pen = || crate::StrokeStyle {
            tool: crate::PenTool::Fountain,
            color: "#1A1A1A".into(),
            width: 1.5,
        };
        page.add_stroke(pen(), points.clone()).unwrap();
        page.save().unwrap();
        page.add_stroke(pen(), points).unwrap();
        page.save().unwrap();
        assert!(book.checkpoint_pages().unwrap());
        let versions = book.page_versions().unwrap();
        assert_eq!(versions.len(), 2);
        assert_eq!(versions[0].page_id.as_deref(), Some(first.as_str()));
        assert_eq!(versions[0].page, Some(0));
        let copy = lib
            .copy_notebook_version(
                "Physics.ink".into(),
                first.clone(),
                versions[1].version.id.clone(),
            )
            .unwrap();
        assert_eq!(copy.path, "Physics (2).ink");
        let copy_book = lib.open_notebook(copy.notebook_id.unwrap()).unwrap();
        let copy_page = copy_book
            .open_page(copy_book.pages()[0].id.clone())
            .unwrap();
        assert_eq!(copy_page.strokes().len(), 1);
        assert_eq!(page.strokes().len(), 2);
        let png = book
            .page_version_png(first.clone(), versions[0].version.id.clone(), 1.0, true)
            .unwrap();
        assert!(png.starts_with(b"\x89PNG"));
        book.restore_page_version(first.clone(), versions[1].version.id.clone())
            .unwrap();
        assert_eq!(page.strokes().len(), 1);
        book.name_page_version(first, versions[1].version.id.clone(), "Empty".into())
            .unwrap();
        assert!(optional_page(Some("nope".into())).is_err());
    }
}
