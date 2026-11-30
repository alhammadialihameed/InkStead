// SPDX-License-Identifier: GPL-3.0-or-later

//! Export and import (M8, SYN-21, SYN-22, ORG-15, ORG-16).

use std::path::Path;

use inkstead_core as core;
use inkstead_core::exchange as ex;

use crate::{InkLibrary, InksteadError, ItemKind};

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum ExportFormat {
    Pdf,
    Png,
    Markdown,
    Zip,
}

impl From<ex::ExportFormat> for ExportFormat {
    fn from(f: ex::ExportFormat) -> Self {
        match f {
            ex::ExportFormat::Pdf => ExportFormat::Pdf,
            ex::ExportFormat::Png => ExportFormat::Png,
            ex::ExportFormat::Markdown => ExportFormat::Markdown,
            ex::ExportFormat::Zip => ExportFormat::Zip,
        }
    }
}

impl From<ExportFormat> for ex::ExportFormat {
    fn from(f: ExportFormat) -> Self {
        match f {
            ExportFormat::Pdf => ex::ExportFormat::Pdf,
            ExportFormat::Png => ex::ExportFormat::Png,
            ExportFormat::Markdown => ex::ExportFormat::Markdown,
            ExportFormat::Zip => ex::ExportFormat::Zip,
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum ImportSource {
    /// A `.zip` exported by Inkstead.
    Inkstead,
    /// An Obsidian vault, as a folder or zipped.
    Obsidian,
    Folder,
    /// An Evernote export (`.enex`).
    Evernote,
    /// A OneNote section (`.one`), notebook package (`.onepkg`), or page
    /// or section saved as a web page (`.mht`).
    OneNote,
}

impl From<ex::ImportSource> for ImportSource {
    fn from(s: ex::ImportSource) -> Self {
        match s {
            ex::ImportSource::Inkstead => ImportSource::Inkstead,
            ex::ImportSource::Obsidian => ImportSource::Obsidian,
            ex::ImportSource::Folder => ImportSource::Folder,
            ex::ImportSource::Evernote => ImportSource::Evernote,
            ex::ImportSource::OneNote => ImportSource::OneNote,
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum ImportIssueKind {
    /// A path that leaves the import (`..`, absolute) or a symbolic link.
    UnsafePath,
    /// A password-protected entry.
    Encrypted,
    Unreadable,
    /// `.obsidian/` or another library's `.inkstead/`.
    AppSettings,
    /// Obsidian's `.trash/`.
    Trash,
    /// A link whose target is not in the import.
    UnresolvedLink,
    /// Encrypted text in a note, left out.
    EncryptedText,
    /// A picture or file a note shows that the export does not hold.
    MissingAttachment,
    /// Content Inkstead does not show; `detail` names it.
    Unsupported,
    /// A link to a note of the other app that is not in the export.
    AppLink,
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct ImportIssue {
    pub kind: ImportIssueKind,
    /// The entry in the source, or for a link the item path of the note.
    pub path: String,
    /// For a link: its target as written.
    pub detail: String,
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct ImportReport {
    pub source: ImportSource,
    /// Item path of the new folder.
    pub folder: String,
    pub notes: u32,
    pub notebooks: u32,
    pub files: u32,
    pub folders: u32,
    /// Links rewritten so they still reach the imported item.
    pub relinked: u32,
    /// At most 200; `issue_count` counts all of them.
    pub issues: Vec<ImportIssue>,
    pub issue_count: u32,
    pub unresolved_links: u32,
    /// Obsidian community plugins Inkstead does not run.
    pub plugins: Vec<String>,
}

impl From<ex::ImportReport> for ImportReport {
    fn from(r: ex::ImportReport) -> Self {
        ImportReport {
            source: r.source.into(),
            folder: r.folder,
            notes: r.notes,
            notebooks: r.notebooks,
            files: r.files,
            folders: r.folders,
            relinked: r.relinked,
            issues: r
                .issues
                .into_iter()
                .map(|i| ImportIssue {
                    kind: match i.kind {
                        ex::ImportIssueKind::UnsafePath => ImportIssueKind::UnsafePath,
                        ex::ImportIssueKind::Encrypted => ImportIssueKind::Encrypted,
                        ex::ImportIssueKind::Unreadable => ImportIssueKind::Unreadable,
                        ex::ImportIssueKind::AppSettings => ImportIssueKind::AppSettings,
                        ex::ImportIssueKind::Trash => ImportIssueKind::Trash,
                        ex::ImportIssueKind::UnresolvedLink => ImportIssueKind::UnresolvedLink,
                        ex::ImportIssueKind::EncryptedText => ImportIssueKind::EncryptedText,
                        ex::ImportIssueKind::MissingAttachment => {
                            ImportIssueKind::MissingAttachment
                        }
                        ex::ImportIssueKind::Unsupported => ImportIssueKind::Unsupported,
                        ex::ImportIssueKind::AppLink => ImportIssueKind::AppLink,
                    },
                    path: i.path,
                    detail: i.detail,
                })
                .collect(),
            issue_count: r.issue_count,
            unresolved_links: r.unresolved_links,
            plugins: r.plugins,
        }
    }
}

/// What an item of this kind can be exported as, in menu order. The
/// library root counts as a folder.
#[uniffi::export]
pub fn export_formats(kind: ItemKind) -> Vec<ExportFormat> {
    let kind = match kind {
        ItemKind::Folder => core::ItemKind::Folder,
        ItemKind::Notebook => core::ItemKind::Notebook,
        ItemKind::Note => core::ItemKind::Note,
        ItemKind::File => core::ItemKind::File,
    };
    ex::export_formats(kind)
        .into_iter()
        .map(Into::into)
        .collect()
}

/// Why an encrypted export could not be opened. Nothing was written. An
/// error type of its own: these aren't errors of the library.
#[derive(Debug, thiserror::Error, uniffi::Error)]
pub enum DecryptExportError {
    /// The passphrase is wrong, or the start of the file was changed or
    /// damaged. The two can't be told apart: say both.
    #[error("{detail}")]
    WrongPassphrase { detail: String },
    /// The file is cut off, changed or no encrypted export at all.
    #[error("{detail}")]
    Damaged { detail: String },
    /// Encrypted for a key, like an automatic backup: no passphrase opens
    /// it.
    #[error("{detail}")]
    EncryptedToKey { detail: String },
    /// Opening it takes more memory than is allowed. The passphrase was
    /// not tried.
    #[error("{detail}")]
    TooMuchWork { detail: String },
    /// Another version of the age format.
    #[error("{detail}")]
    UnknownFormat { detail: String },
    /// Reading the file or writing the result failed, for example because
    /// the disk is full. It says nothing about the file or the passphrase.
    #[error("{detail}")]
    Io { detail: String },
}

impl From<ex::DecryptExportError> for DecryptExportError {
    fn from(e: ex::DecryptExportError) -> Self {
        let detail = e.to_string();
        match e {
            ex::DecryptExportError::WrongPassphrase => Self::WrongPassphrase { detail },
            ex::DecryptExportError::Damaged => Self::Damaged { detail },
            ex::DecryptExportError::EncryptedToKey => Self::EncryptedToKey { detail },
            ex::DecryptExportError::TooMuchWork { .. } => Self::TooMuchWork { detail },
            ex::DecryptExportError::UnknownFormat => Self::UnknownFormat { detail },
            ex::DecryptExportError::Io { .. } => Self::Io { detail },
        }
    }
}

/// Opens an encrypted export (`.zip.age`) with its passphrase into the
/// `.zip` at `dest`, which `import_archive` then takes. It takes 256 MiB of
/// memory for a moment. Delete `dest` after the import: it is not
/// encrypted. Always use the same folder for `dest`, and call
/// [`remove_decrypt_leftovers`] for it when the app starts.
#[uniffi::export]
pub fn decrypt_export(
    src: String,
    passphrase: String,
    dest: String,
) -> Result<(), DecryptExportError> {
    ex::decrypt_export(Path::new(&src), &passphrase, Path::new(&dest))?;
    Ok(())
}

/// Removes the unencrypted temporary files a crash left in `dir` while
/// [`decrypt_export`] was writing there, and nothing else. Returns how many.
#[uniffi::export]
pub fn remove_decrypt_leftovers(dir: String) -> u32 {
    ex::remove_decrypt_leftovers(Path::new(&dir))
}

/// The app whose export a file name looks like: `.enex` is Evernote;
/// `.one`, `.onepkg`, `.mht` and `.mhtml` OneNote; `None` for anything
/// else.
#[uniffi::export]
pub fn app_export_source(name: String) -> Option<ImportSource> {
    ex::app_export_source(&name).map(Into::into)
}

#[uniffi::export]
impl InkLibrary {
    /// Exports the item at `path` (`""` for the whole library) into the
    /// folder `dest_dir` and returns the files written there. `dpi` is for
    /// PNG pages and the page pictures in Markdown (300 by default);
    /// `with_history` adds `.inkstead/crdt/` to a library `.zip`. Throws
    /// `InvalidArgument` for a format the item does not have.
    pub fn export_item(
        &self,
        path: String,
        format: ExportFormat,
        dest_dir: String,
        dpi: u32,
        with_history: bool,
    ) -> Result<Vec<String>, InksteadError> {
        let options = ex::ExportOptions {
            dpi: if dpi == 0 { 300 } else { dpi },
            with_history,
            passphrase: None,
        };
        let files = self
            .inner
            .export_item(&path, format.into(), Path::new(&dest_dir), &options)?;
        Ok(files
            .into_iter()
            .map(|f| f.to_string_lossy().into_owned())
            .collect())
    }

    /// Exports a folder (or `""`, the whole library) as one `.zip.age`,
    /// encrypted with `passphrase` (SYN-21, Settings › Backup and export ›
    /// Export as an encrypted .zip.age). The zip is streamed through the
    /// encryption; none of it is on disk unencrypted.
    pub fn export_encrypted(
        &self,
        path: String,
        dest_dir: String,
        with_history: bool,
        passphrase: String,
    ) -> Result<Vec<String>, InksteadError> {
        if passphrase.is_empty() {
            return Err(core::Error::InvalidArgument("an empty passphrase".into()).into());
        }
        let options = ex::ExportOptions {
            with_history,
            passphrase: Some(passphrase),
            ..Default::default()
        };
        let files =
            self.inner
                .export_item(&path, ex::ExportFormat::Zip, Path::new(&dest_dir), &options)?;
        Ok(files
            .into_iter()
            .map(|f| f.to_string_lossy().into_owned())
            .collect())
    }

    /// Imports a `.zip` (an Inkstead export, a zipped vault or any zipped
    /// folder) into a new folder in `parent`. Nothing is left behind when
    /// it fails.
    pub fn import_archive(
        &self,
        zip_path: String,
        parent: String,
    ) -> Result<ImportReport, InksteadError> {
        Ok(self
            .inner
            .import_archive(Path::new(&zip_path), &parent)?
            .into())
    }

    /// Imports a folder, usually an Obsidian vault, as a copy into a new
    /// folder in `parent`. The source is not changed.
    pub fn import_folder(
        &self,
        source_path: String,
        parent: String,
    ) -> Result<ImportReport, InksteadError> {
        Ok(self
            .inner
            .import_folder(Path::new(&source_path), &parent)?
            .into())
    }

    /// Imports an Evernote notebook (`.enex`), a OneNote section (`.one`)
    /// or notebook package (`.onepkg`), or a OneNote page saved as a web
    /// page (`.mht`) into a new folder in `parent`, as Markdown notes with
    /// their attachments; the handwriting of a OneNote page becomes a
    /// notebook next to its note. Nothing is left behind when it fails.
    pub fn import_app_export(
        &self,
        path: String,
        parent: String,
    ) -> Result<ImportReport, InksteadError> {
        Ok(self
            .inner
            .import_app_export(Path::new(&path), &parent)?
            .into())
    }
}
