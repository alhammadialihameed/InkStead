// SPDX-License-Identifier: GPL-3.0-or-later

//! Finishing ORG-19: the import sheet's options, PDF exports with their ink
//! recovered, whole backups of other note apps, and OneNote through a
//! Microsoft account (Microsoft Graph).

use std::path::Path;
use std::sync::Arc;

use inkstead_core::exchange as ex;
use inkstead_core::import as imp;

use crate::exchange::ImportReport;
use crate::import::NotebookImport;
use crate::transport::CloudAuthRequest;
use crate::{InkLibrary, InksteadError};

/// The choices of the import sheet (flow 1, "3. Options").
#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Record)]
pub struct ImportOptions {
    /// Folders, sections and section groups become folders.
    pub keep_folders: bool,
    /// Handwriting stays ink; off brings pages over flat.
    pub keep_ink: bool,
    /// Attached recordings and videos come along.
    pub recordings: bool,
}

impl From<ImportOptions> for imp::ImportOptions {
    fn from(o: ImportOptions) -> Self {
        imp::ImportOptions {
            keep_folders: o.keep_folders,
            keep_ink: o.keep_ink,
            recordings: o.recordings,
        }
    }
}

/// True for a backup archive name (`.zip`, Noteful's `.nbk`).
#[uniffi::export]
pub fn is_backup_file(name: String) -> bool {
    ex::is_backup_file(&name)
}

/// True for a PDF file name.
#[uniffi::export]
pub fn is_pdf_file(name: String) -> bool {
    imp::is_pdf_file(&name)
}

#[uniffi::export]
impl InkLibrary {
    /// `import_notebook` with the options: without ink kept, the pages
    /// come in as a PDF of how they look.
    pub fn import_notebook_with(
        &self,
        source_path: String,
        parent: String,
        options: ImportOptions,
    ) -> Result<NotebookImport, InksteadError> {
        Ok(self
            .inner
            .import_notebook_with(&source_path, &parent, &options.into())?
            .into())
    }

    /// The PDF export of another note app (Noteful, StarNote): the
    /// handwriting comes back as ink on the PDF's pages. A PDF without
    /// handwriting comes in as it is.
    pub fn import_pdf_export(
        &self,
        source_path: String,
        parent: String,
        options: ImportOptions,
    ) -> Result<NotebookImport, InksteadError> {
        Ok(self
            .inner
            .import_pdf_export(&source_path, &parent, &options.into())?
            .into())
    }

    /// `import_app_export` with the options.
    pub fn import_app_export_with(
        &self,
        path: String,
        parent: String,
        options: ImportOptions,
    ) -> Result<ImportReport, InksteadError> {
        Ok(self
            .inner
            .import_app_export_with(Path::new(&path), &parent, &options.into())?
            .into())
    }

    /// A whole backup of another note app, a folder or an archive, into a
    /// new folder: every notebook, PDF and export in it.
    pub fn import_backup(
        &self,
        path: String,
        parent: String,
        options: ImportOptions,
    ) -> Result<ImportReport, InksteadError> {
        Ok(self
            .inner
            .import_backup(Path::new(&path), &parent, &options.into())?
            .into())
    }
}

/// A section of a OneNote notebook.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct OneNoteSection {
    pub id: String,
    pub name: String,
    /// Section groups it is in, outermost first.
    pub groups: Vec<String>,
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct OneNoteNotebook {
    pub id: String,
    pub name: String,
    pub sections: Vec<OneNoteSection>,
}

#[derive(Clone, Debug, Default, PartialEq, Eq, uniffi::Record)]
pub struct OneNoteProgress {
    pub sections_done: u32,
    pub sections: u32,
    pub pages_done: u32,
    pub pages: u32,
    pub title: String,
}

/// Starts signing in to a Microsoft account to import OneNote notebooks:
/// open the URL in the platform's browser session. An empty `client_id`
/// (this build has none) throws.
#[uniffi::export]
pub fn onenote_sign_in_start(
    client_id: String,
    redirect_uri: String,
) -> Result<CloudAuthRequest, InksteadError> {
    Ok(ex::onenote_sign_in_start(&client_id, &redirect_uri)?.into())
}

/// True for the redirect of a OneNote sign-in this app started.
#[uniffi::export]
pub fn is_onenote_sign_in(redirect_url: String) -> bool {
    ex::is_onenote_sign_in(&redirect_url)
}

/// Finishes the sign-in with the redirect URL. Waits for the network: call
/// it off the main thread.
#[uniffi::export]
pub fn onenote_sign_in_finish(redirect_url: String) -> Result<Arc<OneNoteAccount>, InksteadError> {
    Ok(Arc::new(OneNoteAccount {
        inner: ex::onenote_sign_in_finish(&redirect_url)?,
    }))
}

/// A signed-in Microsoft account, for one import. Its tokens stay in
/// memory and are dropped by `sign_out` or when it goes away.
#[derive(uniffi::Object)]
pub struct OneNoteAccount {
    inner: ex::OneNoteAccount,
}

#[uniffi::export]
impl OneNoteAccount {
    /// The notebooks with their sections. Waits for the network.
    pub fn notebooks(&self) -> Result<Vec<OneNoteNotebook>, InksteadError> {
        Ok(self
            .inner
            .notebooks()?
            .into_iter()
            .map(|n| OneNoteNotebook {
                id: n.id,
                name: n.name,
                sections: n
                    .sections
                    .into_iter()
                    .map(|s| OneNoteSection {
                        id: s.id,
                        name: s.name,
                        groups: s.groups,
                    })
                    .collect(),
            })
            .collect())
    }

    /// Imports notebooks or sections (`ids` may name either) into a new
    /// folder in `parent`. Waits for the network; read `progress`
    /// meanwhile. Nothing is left behind when it fails or is cancelled.
    pub fn import_into(
        &self,
        library: Arc<InkLibrary>,
        ids: Vec<String>,
        parent: String,
        options: ImportOptions,
    ) -> Result<ImportReport, InksteadError> {
        Ok(self
            .inner
            .import(&library.inner, &ids, &parent, &options.into())?
            .into())
    }

    pub fn progress(&self) -> OneNoteProgress {
        let p = self.inner.progress();
        OneNoteProgress {
            sections_done: p.sections_done,
            sections: p.sections,
            pages_done: p.pages_done,
            pages: p.pages,
            title: p.title,
        }
    }

    /// Stops a running import; nothing of it is kept.
    pub fn cancel(&self) {
        self.inner.cancel();
    }

    /// Forgets the tokens.
    pub fn sign_out(&self) {
        self.inner.sign_out();
    }
}
