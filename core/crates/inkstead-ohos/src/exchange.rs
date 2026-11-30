// SPDX-License-Identifier: GPL-3.0-or-later

//! Export and import (M8), the same API as the UniFFI bindings.

use std::path::Path;

use inkstead_core as core;
use inkstead_core::exchange as ex;
use napi_derive_ohos::napi;
use napi_ohos::Result;

use crate::{InkLibrary, ItemKind, to_js_error};

#[napi(string_enum = "lowercase")]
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

#[napi(string_enum = "lowercase")]
pub enum ImportSource {
    Inkstead,
    Obsidian,
    Folder,
    Evernote,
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

#[napi(string_enum = "camelCase")]
pub enum ImportIssueKind {
    UnsafePath,
    Encrypted,
    Unreadable,
    AppSettings,
    Trash,
    UnresolvedLink,
    EncryptedText,
    MissingAttachment,
    Unsupported,
    AppLink,
}

#[napi(object)]
pub struct ImportIssue {
    pub kind: ImportIssueKind,
    pub path: String,
    pub detail: String,
}

#[napi(object)]
pub struct ImportReport {
    pub source: ImportSource,
    pub folder: String,
    pub notes: u32,
    pub notebooks: u32,
    pub files: u32,
    pub folders: u32,
    pub relinked: u32,
    pub issues: Vec<ImportIssue>,
    pub issue_count: u32,
    pub unresolved_links: u32,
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

/// What an item of this kind can be exported as, in menu order.
#[napi]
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

/// The error's kind before its text, as ArkTS gets only the text:
/// `wrong-passphrase: the passphrase is wrong, ...`.
fn decrypt_error(e: ex::DecryptExportError) -> napi_ohos::Error {
    let kind = match &e {
        ex::DecryptExportError::WrongPassphrase => "wrong-passphrase",
        ex::DecryptExportError::Damaged => "damaged",
        ex::DecryptExportError::EncryptedToKey => "encrypted-to-key",
        ex::DecryptExportError::TooMuchWork { .. } => "too-much-work",
        ex::DecryptExportError::UnknownFormat => "unknown-format",
        ex::DecryptExportError::Io { .. } => "io",
    };
    napi_ohos::Error::from_reason(format!("{kind}: {e}"))
}

/// Opens an encrypted export (`.zip.age`) with its passphrase into the
/// `.zip` at `dest`, which the caller deletes after the import.
#[napi]
pub fn decrypt_export(src: String, passphrase: String, dest: String) -> Result<()> {
    ex::decrypt_export(Path::new(&src), &passphrase, Path::new(&dest)).map_err(decrypt_error)
}

/// Removes the unencrypted temporary files a crash left in `dir` during
/// `decryptExport`, and nothing else. Returns how many.
#[napi]
pub fn remove_decrypt_leftovers(dir: String) -> u32 {
    ex::remove_decrypt_leftovers(Path::new(&dir))
}

/// `evernote` for `.enex`; `onenote` for `.one`, `.onepkg`, `.mht` and
/// `.mhtml`; otherwise undefined.
#[napi]
pub fn app_export_source(name: String) -> Option<ImportSource> {
    ex::app_export_source(&name).map(Into::into)
}

#[napi]
impl InkLibrary {
    /// Writes the export into `dest_dir` and returns the files; `dpi` 0
    /// means 300.
    #[napi]
    pub fn export_item(
        &self,
        path: String,
        format: ExportFormat,
        dest_dir: String,
        dpi: u32,
        with_history: bool,
    ) -> Result<Vec<String>> {
        let options = ex::ExportOptions {
            dpi: if dpi == 0 { 300 } else { dpi },
            with_history,
            passphrase: None,
        };
        self.with(|lib| {
            lib.export_item(&path, format.into(), Path::new(&dest_dir), &options)
                .map(|files| {
                    files
                        .into_iter()
                        .map(|f| f.to_string_lossy().into_owned())
                        .collect()
                })
                .map_err(to_js_error)
        })
    }

    /// A folder (or `""`, the whole library) as one `.zip.age` encrypted
    /// with `passphrase` (SYN-21).
    #[napi]
    pub fn export_encrypted(
        &self,
        path: String,
        dest_dir: String,
        with_history: bool,
        passphrase: String,
    ) -> Result<Vec<String>> {
        if passphrase.is_empty() {
            return Err(to_js_error(core::Error::InvalidArgument(
                "an empty passphrase".into(),
            )));
        }
        let options = ex::ExportOptions {
            with_history,
            passphrase: Some(passphrase),
            ..Default::default()
        };
        self.with(|lib| {
            lib.export_item(&path, ex::ExportFormat::Zip, Path::new(&dest_dir), &options)
                .map(|files| {
                    files
                        .into_iter()
                        .map(|f| f.to_string_lossy().into_owned())
                        .collect()
                })
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn import_archive(&self, zip_path: String, parent: String) -> Result<ImportReport> {
        self.with(|lib| {
            lib.import_archive(Path::new(&zip_path), &parent)
                .map(Into::into)
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn import_folder(&self, source_path: String, parent: String) -> Result<ImportReport> {
        self.with(|lib| {
            lib.import_folder(Path::new(&source_path), &parent)
                .map(Into::into)
                .map_err(to_js_error)
        })
    }

    /// An Evernote `.enex` or a OneNote `.one`, `.onepkg` or `.mht` as a
    /// new folder of notes; OneNote handwriting becomes notebooks.
    #[napi]
    pub fn import_app_export(&self, path: String, parent: String) -> Result<ImportReport> {
        self.with(|lib| {
            lib.import_app_export(Path::new(&path), &parent)
                .map(Into::into)
                .map_err(to_js_error)
        })
    }
}
