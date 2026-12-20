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
        };
        let files = self
            .inner
            .export_item(&path, format.into(), Path::new(&dest_dir), &options)?;
        Ok(files
            .into_iter()
            .map(|f| f.to_string_lossy().into_owned())
            .collect())
    }

    /// Writes a password-encrypted library export and returns its `.zip.age`
    /// path. An empty password gives `Locked`.
    pub fn export_encrypted_library(
        &self,
        dest_dir: String,
        with_history: bool,
        password: String,
    ) -> Result<String, InksteadError> {
        Ok(self
            .inner
            .export_encrypted_library(Path::new(&dest_dir), with_history, &password)?
            .to_string_lossy()
            .into_owned())
    }

    /// Imports a ZIP into a new folder in `parent`. A `.zip.age` path gives `Locked`.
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

    /// Imports a passphrase-encrypted age ZIP as a copy into `parent`.
    /// An empty password gives `Locked`, a wrong password `WrongPassword`,
    /// and malformed age or ZIP data `Format`.
    pub fn import_encrypted_archive(
        &self,
        zip_path: String,
        parent: String,
        password: String,
    ) -> Result<ImportReport, InksteadError> {
        Ok(self
            .inner
            .import_encrypted_archive(Path::new(&zip_path), &parent, &password)?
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

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn encrypted_library_export_and_import_report_password_errors() {
        core::set_work_factor_for_test(10);
        let tmp = tempfile::tempdir().unwrap();
        let source =
            crate::open_library(tmp.path().join("Source").to_string_lossy().into()).unwrap();
        source.create_note(String::new(), "A note".into()).unwrap();
        let target =
            crate::open_library(tmp.path().join("Target").to_string_lossy().into()).unwrap();
        let dest = tmp.path().join("exports").to_string_lossy().into_owned();
        assert!(matches!(
            source.export_encrypted_library(dest.clone(), false, String::new()),
            Err(InksteadError::Locked { detail }) if detail == "an archive password is required"
        ));
        let path = source
            .export_encrypted_library(dest, false, "export password".into())
            .unwrap();
        assert!(path.ends_with(".zip.age"));
        assert!(matches!(
            target.import_archive(path.clone(), String::new()),
            Err(InksteadError::Locked { detail }) if detail == "an archive password is required"
        ));
        assert!(matches!(
            target.import_encrypted_archive(path.clone(), String::new(), "wrong password".into()),
            Err(InksteadError::WrongPassword { .. })
        ));
        let report = target
            .import_encrypted_archive(path, String::new(), "export password".into())
            .unwrap();
        assert_eq!(report.source, ImportSource::Inkstead);
        assert_eq!(report.folder, "Source");
        assert_eq!(report.notes, 1);
    }

    #[test]
    fn imported_obsidian_links_resolve_render_and_backlink_through_ffi() {
        let tmp = tempfile::tempdir().unwrap();
        let vault = tmp.path().join("SyntheticVault");
        std::fs::create_dir_all(vault.join(".obsidian")).unwrap();
        std::fs::write(vault.join(".obsidian/app.json"), "{}").unwrap();
        std::fs::write(
            vault.join("Source.md"),
            "# Source\n\n[[Target]]\n\n[[Target|alias]]\n\n[Target](Target.md)\n",
        )
        .unwrap();
        std::fs::write(vault.join("Target.md"), "# Target\n\nDestination.\n").unwrap();

        let lib = crate::open_library(tmp.path().join("Lib").to_string_lossy().into()).unwrap();
        lib.attach_index(tmp.path().join("Cache").to_string_lossy().into())
            .unwrap();
        lib.reindex().unwrap();

        let report = lib
            .import_folder(vault.to_string_lossy().into(), String::new())
            .unwrap();
        assert_eq!(report.source, ImportSource::Obsidian);
        assert_eq!(report.folder, "SyntheticVault");
        assert_eq!(report.notes, 2);
        assert_eq!(report.unresolved_links, 0);

        let src = "SyntheticVault/Source.md".to_owned();
        let dst = "SyntheticVault/Target.md".to_owned();
        let text = lib.open_note(src.clone()).unwrap().text();
        let expected_href = "href=\"inkstead://open?path=SyntheticVault%2FTarget.md\"";

        let themed = lib
            .markdown_html_themed(text.clone(), src.clone(), "light".into())
            .unwrap();
        assert_eq!(
            themed.matches(expected_href).count(),
            3,
            "themed HTML:\n{themed}"
        );
        let plain = lib.markdown_html(text.clone(), src.clone()).unwrap();
        assert_eq!(
            plain.matches(expected_href).count(),
            3,
            "plain HTML:\n{plain}"
        );
        let global = crate::library::markdown_html(text, src.clone());
        assert_eq!(
            global.matches(expected_href).count(),
            3,
            "global HTML:\n{global}"
        );

        assert_eq!(
            lib.resolve_link("Target".into(), src.clone())
                .unwrap()
                .as_deref(),
            Some(dst.as_str())
        );
        assert_eq!(
            lib.resolve_link("Target|alias".into(), src.clone())
                .unwrap()
                .as_deref(),
            Some(dst.as_str())
        );
        assert_eq!(
            lib.resolve_link("Target.md".into(), src.clone())
                .unwrap()
                .as_deref(),
            Some(dst.as_str())
        );

        let back = lib.backlinks(dst).unwrap();
        assert_eq!(back.len(), 3, "backlinks: {back:?}");
        assert!(back.iter().all(|r| r.source_path == src));
    }
}
