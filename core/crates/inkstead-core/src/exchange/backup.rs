// SPDX-License-Identifier: GPL-3.0-or-later

//! A whole backup of another note app at once (ORG-19, flow 1 "Choose the
//! export"): a folder or an archive that holds notebooks, PDFs and other
//! exports. Goodnotes' backup folder (`.goodnotes` files), Notability's
//! auto-backup folder (`.note` files), a folder of Noteful or StarNote PDFs,
//! and backup archives that are zip files inside (Noteful's backup is said
//! to be one; neither app documents its format, so this is best effort).
//!
//! Every file the core can read comes in through its own import, into one
//! new folder named after the backup; the backup's folders are kept unless
//! the options say otherwise. Files that cannot be read are listed in the
//! report and the rest comes in. A backup without a single readable file
//! fails with a message that asks for a PDF export instead.

use std::fs;
use std::path::{Path, PathBuf};

use super::apps::app_export_source;
use super::import::{ImportIssueKind, ImportReport, ImportSource, unzip};
use crate::error::{Error, IoContext, Result};
use crate::import::{ImportOptions, NotebookImport, is_notebook_file, is_pdf_file};
use crate::library::Library;
use crate::text::nfc;
use crate::tree::ItemKind;

/// Files in a backup at most.
const MAX_FILES: usize = 20_000;

/// True for a file name that may be a backup archive of a note app: a zip,
/// or Noteful's `.nbk`.
pub fn is_backup_file(name: &str) -> bool {
    let lower = name.to_lowercase();
    lower.ends_with(".zip") || lower.ends_with(".nbk")
}

/// What a file in a backup is.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Kind {
    Notebook,
    Pdf,
    AppExport,
    /// Pictures, Markdown and anything else Inkstead opens as a file.
    Plain,
}

fn kind_of(name: &str) -> Option<Kind> {
    let lower = name.to_lowercase();
    if is_notebook_file(name) {
        Some(Kind::Notebook)
    } else if is_pdf_file(name) {
        Some(Kind::Pdf)
    } else if app_export_source(name).is_some() {
        Some(Kind::AppExport)
    } else if [
        ".md",
        ".markdown",
        ".txt",
        ".png",
        ".jpg",
        ".jpeg",
        ".heic",
        ".gif",
        ".webp",
        ".epub",
    ]
    .iter()
    .any(|e| lower.ends_with(e))
    {
        Some(Kind::Plain)
    } else {
        None
    }
}

/// Files to import: (path on disk, folder relative to the backup, kind).
fn collect(
    dir: &Path,
    rel: &str,
    out: &mut Vec<(PathBuf, String, Kind)>,
    depth: u32,
) -> Result<()> {
    if depth > 32 || out.len() >= MAX_FILES {
        return Ok(());
    }
    let mut entries: Vec<_> = fs::read_dir(dir).at(dir)?.filter_map(|e| e.ok()).collect();
    entries.sort_by_key(|e| e.file_name());
    for entry in entries {
        let name = nfc(&entry.file_name().to_string_lossy());
        if name.starts_with('.') || name == "__MACOSX" {
            continue;
        }
        let Ok(ft) = entry.file_type() else { continue };
        if ft.is_symlink() {
            continue;
        }
        let path = entry.path();
        if ft.is_dir() {
            // A notebook package kept as a folder is not opened here.
            let inner = crate::paths::join(rel, &name);
            collect(&path, &inner, out, depth + 1)?;
        } else if let Some(kind) = kind_of(&name) {
            out.push((path, rel.to_owned(), kind));
        }
    }
    Ok(())
}

impl Library {
    /// Imports a backup of another note app, a folder or an archive, into
    /// a new folder in `parent`. See the module notes.
    pub fn import_backup(
        &self,
        path: &Path,
        parent: &str,
        options: &ImportOptions,
    ) -> Result<ImportReport> {
        self.track_import("backup", || self.import_backup_inner(path, parent, options))
    }

    fn import_backup_inner(
        &self,
        path: &Path,
        parent: &str,
        options: &ImportOptions,
    ) -> Result<ImportReport> {
        let meta = fs::metadata(path).at(path)?;
        let staging = self.staging()?;
        let mut report = ImportReport::new(ImportSource::Folder);
        let root = if meta.is_dir() {
            if let (Ok(src), Ok(lib)) = (path.canonicalize(), self.root().canonicalize())
                && (src.starts_with(&lib) || lib.starts_with(&src))
            {
                return Err(Error::InvalidArgument(
                    "a folder inside this library, or around it, cannot be imported".into(),
                ));
            }
            path.to_owned()
        } else {
            let unpacked = staging.0.join("backup");
            fs::create_dir_all(&unpacked).at(&unpacked)?;
            unzip(path, &unpacked, &mut report).map_err(|_| Error::Format {
                path: path.to_owned(),
                message: "this backup cannot be read: export your notebooks as PDF in the app \
                          and import those"
                    .into(),
            })?;
            unpacked
        };
        let mut files = Vec::new();
        collect(&root, "", &mut files, 0)?;
        if files.is_empty() {
            return Err(Error::Format {
                path: path.to_owned(),
                message: "nothing in this backup can be read: export your notebooks as PDF in \
                          the app and import those"
                    .into(),
            });
        }
        let stem = nfc(&path
            .file_stem()
            .or_else(|| path.file_name())
            .map(|s| s.to_string_lossy().into_owned())
            .unwrap_or_else(|| "Import".into()));
        let top = self.create_folder(parent, &stem)?;
        report.folder = top.path.clone();
        report.folders += 1;
        let mut folders: std::collections::HashMap<String, String> = Default::default();
        for (file, rel, kind) in files {
            let target = if options.keep_folders && !rel.is_empty() {
                self.backup_folder(&top.path, &rel, &mut folders, &mut report)?
            } else {
                top.path.clone()
            };
            let source = file.to_string_lossy().into_owned();
            let shown = crate::paths::join(
                &rel,
                &file.file_name().unwrap_or_default().to_string_lossy(),
            );
            let result: Result<()> = match kind {
                Kind::Notebook => self
                    .import_notebook_with(&source, &target, options)
                    .map(|r| count_notebook(&mut report, &r)),
                Kind::Pdf => self
                    .import_pdf_export(&source, &target, options)
                    .map(|r| count_notebook(&mut report, &r)),
                Kind::AppExport => self
                    .import_app_export_with(&file, &target, options)
                    .map(|r| {
                        report.notes += r.notes;
                        report.notebooks += r.notebooks;
                        report.files += r.files;
                        report.folders += r.folders;
                        report.issue_count += r.issue_count;
                        report.unresolved_links += r.unresolved_links;
                        report.relinked += r.relinked;
                        for i in r.issues {
                            if report.issues.len() < super::import::MAX_LISTED {
                                report.issues.push(i);
                            }
                        }
                    }),
                Kind::Plain => self.import_file(&source, &target).map(|item| {
                    if item.kind == ItemKind::Note {
                        report.notes += 1;
                    } else {
                        report.files += 1;
                    }
                }),
            };
            if let Err(e) = result {
                report.issue(ImportIssueKind::Unreadable, &shown, &e.to_string());
            }
        }
        self.exchange_counts(&report)?;
        Ok(report)
    }

    /// The library folder for `rel` (a folder inside the backup), made once.
    fn backup_folder(
        &self,
        top: &str,
        rel: &str,
        made: &mut std::collections::HashMap<String, String>,
        report: &mut ImportReport,
    ) -> Result<String> {
        if let Some(p) = made.get(rel) {
            return Ok(p.clone());
        }
        let (up, name) = match rel.rfind('/') {
            Some(i) => (&rel[..i], &rel[i + 1..]),
            None => ("", rel),
        };
        let parent = if up.is_empty() {
            top.to_owned()
        } else {
            self.backup_folder(top, up, made, report)?
        };
        let item = self.create_folder(&parent, name)?;
        report.folders += 1;
        made.insert(rel.to_owned(), item.path.clone());
        Ok(item.path)
    }
}

/// Adds a notebook import to the report: notebooks and PDFs, and what it
/// could not take over, by code (`shape-as-ink`, ...).
fn count_notebook(report: &mut ImportReport, r: &NotebookImport) {
    for item in &r.items {
        if item.kind == ItemKind::Notebook {
            report.notebooks += 1;
        } else {
            report.files += 1;
        }
    }
    let path = r.items.first().map(|i| i.path.clone()).unwrap_or_default();
    for issue in &r.issues {
        let pages: Vec<String> = issue.pages.iter().map(u32::to_string).collect();
        let detail = if pages.is_empty() {
            issue.code.clone()
        } else {
            format!("{} (pages {})", issue.code, pages.join(", "))
        };
        report.issue(ImportIssueKind::Unsupported, &path, &detail);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn pdf_with_ink() -> Vec<u8> {
        crate::import::pdflite::tests_support::build_pdf(
            &["0 0 1 RG 2 w 1 J 100 100 m 150 200 200 50 250 150 c S"],
            None,
        )
    }

    #[test]
    fn a_folder_of_pdfs_keeps_its_folders_and_recovers_ink() {
        let tmp = tempfile::tempdir().unwrap();
        let backup = tmp.path().join("Noteful export");
        fs::create_dir_all(backup.join("School")).unwrap();
        fs::write(backup.join("School/Biology.pdf"), pdf_with_ink()).unwrap();
        fs::write(backup.join("Plan.md"), "# Plan\n").unwrap();
        fs::write(backup.join("notes.db"), b"unknown").unwrap();
        let lib = Library::open(tmp.path().join("lib")).unwrap();
        let r = lib
            .import_backup(&backup, "", &ImportOptions::default())
            .unwrap();
        assert_eq!(r.folder, "Noteful export");
        assert_eq!((r.notes, r.files, r.folders), (1, 1, 2));
        assert!(r.issues.is_empty(), "{:?}", r.issues);
        let pdf = lib.item("Noteful export/School/Biology.pdf").unwrap();
        assert_eq!(pdf.kind, ItemKind::File);
        // The ink went onto the PDF's pages as strokes.
        let abs = crate::paths::fs_path(lib.root(), "Noteful export/School/Biology.pdf.ink");
        assert!(abs.is_dir(), "{abs:?}");

        let flat = lib
            .import_backup(
                &backup,
                "",
                &ImportOptions {
                    keep_folders: false,
                    keep_ink: false,
                    recordings: true,
                },
            )
            .unwrap();
        assert_eq!(flat.folder, "Noteful export (2)");
        assert!(lib.item("Noteful export (2)/Biology.pdf").is_ok());
        let abs = crate::paths::fs_path(lib.root(), "Noteful export (2)/Biology.pdf.ink");
        assert!(!abs.exists());
    }

    #[test]
    fn a_zipped_backup_is_unpacked_and_an_unreadable_one_explains() {
        let tmp = tempfile::tempdir().unwrap();
        let path = tmp.path().join("Backup.nbk");
        {
            let file = fs::File::create(&path).unwrap();
            let mut zip = zip::ZipWriter::new(file);
            let opts = zip::write::SimpleFileOptions::default();
            zip.start_file("Books/Math.pdf", opts).unwrap();
            std::io::Write::write_all(&mut zip, &pdf_with_ink()).unwrap();
            zip.finish().unwrap();
        }
        let lib = Library::open(tmp.path().join("lib")).unwrap();
        let r = lib
            .import_backup(&path, "", &ImportOptions::default())
            .unwrap();
        assert_eq!(r.files, 1);
        assert!(lib.item("Backup/Books/Math.pdf").is_ok());

        let junk = tmp.path().join("Other.nbk");
        fs::write(&junk, b"not a zip").unwrap();
        let err = lib
            .import_backup(&junk, "", &ImportOptions::default())
            .unwrap_err();
        assert!(
            err.to_string().contains("export your notebooks as PDF"),
            "{err}"
        );
    }
}
