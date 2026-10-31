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
}

#[napi(string_enum = "camelCase")]
pub enum ImportIssueKind {
    UnsafePath,
    Encrypted,
    Unreadable,
    AppSettings,
    Trash,
    UnresolvedLink,
}

#[napi(object)]
pub struct ExchangeIssue {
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
    pub issues: Vec<ExchangeIssue>,
    pub issue_count: u32,
    pub unresolved_links: u32,
    pub plugins: Vec<String>,
}

impl From<ex::ImportReport> for ImportReport {
    fn from(r: ex::ImportReport) -> Self {
        ImportReport {
            source: match r.source {
                ex::ImportSource::Inkstead => ImportSource::Inkstead,
                ex::ImportSource::Obsidian => ImportSource::Obsidian,
                ex::ImportSource::Folder => ImportSource::Folder,
            },
            folder: r.folder,
            notes: r.notes,
            notebooks: r.notebooks,
            files: r.files,
            folders: r.folders,
            relinked: r.relinked,
            issues: r
                .issues
                .into_iter()
                .map(|i| ExchangeIssue {
                    kind: match i.kind {
                        ex::ImportIssueKind::UnsafePath => ImportIssueKind::UnsafePath,
                        ex::ImportIssueKind::Encrypted => ImportIssueKind::Encrypted,
                        ex::ImportIssueKind::Unreadable => ImportIssueKind::Unreadable,
                        ex::ImportIssueKind::AppSettings => ImportIssueKind::AppSettings,
                        ex::ImportIssueKind::Trash => ImportIssueKind::Trash,
                        ex::ImportIssueKind::UnresolvedLink => ImportIssueKind::UnresolvedLink,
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
}
