// SPDX-License-Identifier: GPL-3.0-or-later

//! Import of Goodnotes and Notability notebooks (M8).

use core::import as imp;
use inkstead_core as core;

use crate::library::LibraryItem;
use crate::{InkLibrary, InksteadError};

/// Something that was not taken over, or not exactly.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct NotebookIssue {
    /// `shape-as-ink`, `shape-fill`, `unknown-element`,
    /// `unreadable-stroke`, `image-format`, `missing-attachment`, `audio`,
    /// `text-style`, `template`, `pdf-split` or `pdf-page-repeated`; see
    /// `inkstead_core::import::ImportIssue`.
    pub code: String,
    pub count: u32,
    /// Pages from 1; empty for the notebook as a whole.
    pub pages: Vec<u32>,
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct NotebookImport {
    /// `goodnotes` or `notability`.
    pub format: String,
    pub title: String,
    /// A notebook for the pages on paper, a PDF for pages written on one.
    pub items: Vec<LibraryItem>,
    pub pages: u32,
    pub strokes: u32,
    pub images: u32,
    pub texts: u32,
    pub issues: Vec<NotebookIssue>,
}

impl From<imp::NotebookImport> for NotebookImport {
    fn from(r: imp::NotebookImport) -> Self {
        NotebookImport {
            format: r.format,
            title: r.title,
            items: r.items.into_iter().map(Into::into).collect(),
            pages: r.pages,
            strokes: r.strokes,
            images: r.images,
            texts: r.texts,
            issues: r
                .issues
                .into_iter()
                .map(|i| NotebookIssue {
                    code: i.code,
                    count: i.count,
                    pages: i.pages,
                })
                .collect(),
        }
    }
}

/// True for `.goodnotes` and `.note` file names.
#[uniffi::export]
pub fn is_notebook_file(name: String) -> bool {
    imp::is_notebook_file(&name)
}

#[uniffi::export]
impl InkLibrary {
    /// Imports a Goodnotes or Notability notebook into `parent`, with the
    /// ink as strokes. Nothing is written when the file cannot be read.
    pub fn import_notebook(
        &self,
        source_path: String,
        parent: String,
    ) -> Result<NotebookImport, InksteadError> {
        self.with(|lib| Ok(lib.import_notebook(&source_path, &parent)?.into()))
    }
}

/// A folder or file on a WebDAV server.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct WebDavItem {
    pub name: String,
    pub is_folder: bool,
    pub size: u64,
}

/// A note file below the chosen folder; `path` starts there.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct WebDavFile {
    pub path: String,
    pub size: u64,
}

/// What is in the folder `path` on the server (empty for the top), folders
/// first. `url` is what `webdav_check` returned. Blocks.
#[uniffi::export]
pub fn webdav_folder(
    url: String,
    user: String,
    password: String,
    path: String,
) -> Result<Vec<WebDavItem>, InksteadError> {
    Ok(imp::webdav_folder(&url, &user, &password, &path)?
        .into_iter()
        .map(|i| WebDavItem {
            name: i.name,
            is_folder: i.is_folder,
            size: i.size,
        })
        .collect())
}

/// Every file with one of `extensions` below the folder `path`. Blocks.
#[uniffi::export]
pub fn find_webdav_files(
    url: String,
    user: String,
    password: String,
    path: String,
    extensions: Vec<String>,
) -> Result<Vec<WebDavFile>, InksteadError> {
    Ok(
        imp::find_webdav_files(&url, &user, &password, &path, &extensions)?
            .into_iter()
            .map(|f| WebDavFile {
                path: f.path,
                size: f.size,
            })
            .collect(),
    )
}

/// Copies the file `path` of `find_webdav_files` into `target_dir`, in the
/// same folders. Blocks.
#[uniffi::export]
pub fn download_webdav_file(
    url: String,
    user: String,
    password: String,
    folder: String,
    path: String,
    target_dir: String,
) -> Result<(), InksteadError> {
    Ok(imp::download_webdav_file(
        &url,
        &user,
        &password,
        &folder,
        &path,
        &target_dir,
    )?)
}

use core::import_runs as runs;

#[derive(Clone, Debug, uniffi::Record)]
pub struct ImportRun {
    pub id: String,
    pub source: String,
    pub started_ms: i64,
    pub ended_ms: Option<i64>,
    /// running, complete, interrupted, undoing or undone.
    pub state: String,
    pub notes: u32,
    pub notebooks: u32,
    pub files: u32,
    pub issue_count: u32,
}
impl From<runs::ImportRun> for ImportRun {
    fn from(r: runs::ImportRun) -> Self {
        Self {
            id: r.id,
            source: r.source,
            started_ms: r.started_ms,
            ended_ms: r.ended_ms,
            state: r.state,
            notes: r.notes,
            notebooks: r.notebooks,
            files: r.files,
            issue_count: r.issue_count,
        }
    }
}

#[derive(Clone, Debug, uniffi::Record)]
pub struct ImportRunReport {
    pub run: ImportRun,
    pub folders: u32,
    pub relinked: u32,
    pub unresolved_links: u32,
    pub pages: u32,
    pub strokes: u32,
    pub images: u32,
    pub texts: u32,
    /// All occurrences by code, including issues beyond the immediate list.
    pub issues: std::collections::HashMap<String, u32>,
    pub outcomes: std::collections::HashMap<String, u32>,
}

#[derive(Clone, Debug, uniffi::Record)]
pub struct ImportUndo {
    /// Eligible in preview, actually moved in undo.
    pub moved: u32,
    pub changed: u32,
    pub missing: u32,
    pub used: u32,
    pub uncertain: u32,
    /// Kept in trash because a new file now occupies the original name.
    pub changed_in_trash: u32,
    pub other_devices: bool,
}
impl From<runs::ImportUndo> for ImportUndo {
    fn from(r: runs::ImportUndo) -> Self {
        Self {
            moved: r.moved,
            changed: r.changed,
            missing: r.missing,
            used: r.used,
            uncertain: r.uncertain,
            changed_in_trash: r.changed_in_trash,
            other_devices: r.other_devices,
        }
    }
}

#[uniffi::export]
impl InkLibrary {
    /// Newest first, at most 100. Open with app data for history across launches.
    pub fn list_import_runs(
        &self,
        offset: u32,
        limit: u32,
    ) -> Result<Vec<ImportRun>, InksteadError> {
        Ok(self
            .inner
            .list_import_runs(offset, limit)?
            .into_iter()
            .map(Into::into)
            .collect())
    }
    pub fn import_run_report(&self, id: String) -> Result<ImportRunReport, InksteadError> {
        let r = self.inner.import_run_report(&id)?;
        let c = r.counts;
        Ok(ImportRunReport {
            run: r.run.into(),
            folders: c.folders,
            relinked: c.relinked,
            unresolved_links: c.unresolved_links,
            pages: c.pages,
            strokes: c.strokes,
            images: c.images,
            texts: c.texts,
            issues: c.issues.into_iter().collect(),
            outcomes: r.outcomes.into_iter().collect(),
        })
    }
    /// Run off the UI thread. Warn about offline references if other_devices.
    pub fn preview_import_undo(&self, id: String) -> Result<ImportUndo, InksteadError> {
        Ok(self.inner.preview_import_undo(&id)?.into())
    }
    /// Call after confirmation. The core independently checks each item again.
    pub fn undo_import(&self, id: String) -> Result<ImportUndo, InksteadError> {
        Ok(self.inner.undo_import(&id)?.into())
    }
}

#[test]
fn import_runs_across_ffi_opens() {
    let tmp = tempfile::tempdir().unwrap();
    let path = |name: &str| tmp.path().join(name).to_string_lossy().into_owned();
    let open = || crate::open_library_with(path("Library"), path("Private"), None).unwrap();
    let lib = open();
    std::fs::write(path("Page.md"), "hello").unwrap();
    lib.import_file(path("Page.md"), String::new()).unwrap();
    drop(lib);
    let lib = open();
    let id = lib.list_import_runs(0, 10).unwrap().pop().unwrap().id;
    assert_eq!(lib.import_run_report(id.clone()).unwrap().run.notes, 1);
    assert_eq!(lib.preview_import_undo(id.clone()).unwrap().moved, 1);
    assert_eq!(lib.undo_import(id).unwrap().moved, 1);
    assert_eq!(lib.list_trash().unwrap().len(), 1);
}
