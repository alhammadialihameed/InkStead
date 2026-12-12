// SPDX-License-Identifier: GPL-3.0-or-later

//! Import from other note apps (ORG-19): an Evernote export (`.enex`), a
//! OneNote section (`.one`) or notebook package (`.onepkg`), or a OneNote
//! page saved as a web page (`.mht`) comes in as a new folder of Markdown
//! notes with their pictures and files, like any other import:
//! everything is written to the staging folder first and checked there by
//! `finish_import`, so the report is the same as for a `.zip`.
//!
//! The formats are described in `docs/formats/note-app-import.md`.

use std::fs;
use std::path::{Path, PathBuf};

use super::import::{ImportIssueKind, ImportReport, ImportSource};
use super::{enex, mht, onenote};
use crate::error::{Error, IoContext, Result};
use crate::import::ImportOptions;
use crate::library::Library;
use crate::relink::encode_destination;
use crate::text::nfc;
use crate::util::{safe_file_stem, unique_name};

/// Folder in the import that holds the attachments, one subfolder per note.
pub(super) const ATTACHMENTS: &str = "attachments";

/// The app whose export a file name looks like: `.enex` is Evernote;
/// `.one`, `.onepkg`, `.mht` and `.mhtml` OneNote.
pub fn app_export_source(name: &str) -> Option<ImportSource> {
    let lower = name.to_lowercase();
    if lower.ends_with(".enex") {
        Some(ImportSource::Evernote)
    } else if lower.ends_with(".mht") || lower.ends_with(".mhtml") || onenote::is_onenote_file(name)
    {
        Some(ImportSource::OneNote)
    } else {
        None
    }
}

impl Library {
    /// Imports an export of another note app into a new folder in `parent`,
    /// named after the file: an Evernote notebook (`.enex`), a OneNote
    /// section (`.one`) or notebook package (`.onepkg`), or a OneNote page
    /// or section saved as a web page (`.mht`). Notes become Markdown with
    /// their attachments, and the handwriting of a OneNote page a notebook
    /// next to its note; nothing is written when the file cannot be read.
    pub fn import_app_export(&self, path: &Path, parent: &str) -> Result<ImportReport> {
        self.import_app_export_with(path, parent, &ImportOptions::default())
    }

    /// [`Library::import_app_export`] with the import sheet's options:
    /// sections of a OneNote package in one folder, handwriting as a
    /// picture, attached recordings left out.
    pub fn import_app_export_with(
        &self,
        path: &Path,
        parent: &str,
        options: &ImportOptions,
    ) -> Result<ImportReport> {
        self.track_import("app_export", || {
            self.import_app_export_with_inner(path, parent, options)
        })
    }

    fn import_app_export_with_inner(
        &self,
        path: &Path,
        parent: &str,
        options: &ImportOptions,
    ) -> Result<ImportReport> {
        let name = path
            .file_name()
            .map(|n| n.to_string_lossy().into_owned())
            .unwrap_or_default();
        let source = app_export_source(&name).ok_or_else(|| {
            Error::InvalidArgument(format!("{name:?} is not an Evernote or OneNote export"))
        })?;
        let staging = self.staging()?;
        let top = staging.0.join("in");
        fs::create_dir_all(&top).at(&top)?;
        let mut report = ImportReport::new(source);
        let mut inks = Vec::new();
        match source {
            ImportSource::Evernote => enex::read(path, &top, &mut report)?,
            _ if onenote::is_onenote_file(&name) => {
                inks = onenote::read(path, &top, &staging.0.join("package"), &mut report, options)?;
            }
            _ => mht::read(path, &top, &mut report)?,
        }
        let stem = nfc(crate::paths::split_ext(&name).0);
        self.finish_app_import(&top, &stem, parent, report, inks)
    }

    /// Moves the converted export in `top` into place as `stem` in
    /// `parent`, then writes the handwriting of OneNote pages as notebooks
    /// next to their notes.
    pub(super) fn finish_app_import(
        &self,
        top: &Path,
        stem: &str,
        parent: &str,
        report: ImportReport,
        inks: Vec<onenote::InkPage>,
    ) -> Result<ImportReport> {
        let own = report.issues.len();
        // The attachment folders are not counted as folders of notes.
        let attachment_dirs = attachment_folders(top);
        let planned: Vec<String> = inks
            .iter()
            .map(|i| crate::paths::join(&i.folder, &format!("{}.ink", i.stem)))
            .collect();
        let mut report = self.finish_import(top, stem, parent, report, &planned)?;
        report.folders = report.folders.saturating_sub(attachment_dirs);
        for ink in inks {
            let book = crate::import::model::Book {
                title: ink.stem,
                pages: vec![ink.sheet],
                ..Default::default()
            };
            let folder = crate::paths::join(&report.folder, &ink.folder);
            let note = crate::paths::join(&folder, &format!("{}.md", book.title));
            // The notes are in place already; a notebook that cannot be
            // written is reported, not a reason to undo them.
            match crate::import::write_book(self, book, &folder) {
                Ok(_) => report.notebooks += 1,
                Err(e) => report.issue(ImportIssueKind::Unreadable, &note, &e.to_string()),
            }
        }
        // Issues found while converting name the note inside the import.
        let folder = report.folder.clone();
        for issue in report.issues.iter_mut().take(own) {
            issue.path = crate::paths::join(&folder, &issue.path);
        }
        self.exchange_counts(&report)?;
        Ok(report)
    }
}

/// The attachment folders in `dir` and below (a OneNote package has one
/// per section), with their folders per note.
fn attachment_folders(dir: &Path) -> u32 {
    let Ok(entries) = fs::read_dir(dir) else {
        return 0;
    };
    let mut n = 0;
    for entry in entries.filter_map(|e| e.ok()) {
        if !entry.file_type().is_ok_and(|t| t.is_dir()) {
            continue;
        }
        if entry.file_name() == ATTACHMENTS {
            n += 1 + fs::read_dir(entry.path())
                .map(|d| d.count() as u32)
                .unwrap_or(0);
        } else {
            n += attachment_folders(&entry.path());
        }
    }
    n
}

/// Picks the file name for a new note in `dir` and reserves it, so a later
/// note with the same title gets " (2)". Returns the name without `.md`.
pub(super) fn reserve_note(dir: &Path, title: &str) -> Result<String> {
    let stem = safe_file_stem(if title.trim().is_empty() {
        "Untitled"
    } else {
        title
    });
    let name = unique_name(dir, &stem, ".md")?;
    let path = dir.join(&name);
    fs::write(&path, b"").at(&path)?;
    Ok(name.trim_end_matches(".md").to_owned())
}

/// Picks a free path for an attachment of the note `note`. Returns the
/// path on disk and the path relative to the import's top folder.
pub(super) fn place_attachment(top: &Path, note: &str, name: &str) -> Result<(PathBuf, String)> {
    let folder = link_safe(note);
    let dir = top.join(ATTACHMENTS).join(&folder);
    fs::create_dir_all(&dir).at(&dir)?;
    let (stem, ext) = crate::paths::split_ext(name);
    let suffix = ext
        .map(|e| format!(".{}", link_safe(&safe_file_stem(e))))
        .unwrap_or_default();
    let file = unique_name(&dir, &link_safe(&safe_file_stem(stem)), &suffix)?;
    Ok((dir.join(&file), format!("{ATTACHMENTS}/{folder}/{file}")))
}

/// A name that can stand in `![[...]]`: no brackets, `#`, `^` or `|`.
fn link_safe(name: &str) -> String {
    name.replace(['[', ']', '#', '^', '|'], "-")
}

/// Writes an attachment of the note `note` and returns its path relative
/// to the import's top folder.
pub(super) fn save_attachment(top: &Path, note: &str, name: &str, bytes: &[u8]) -> Result<String> {
    let (path, rel) = place_attachment(top, note, name)?;
    fs::write(&path, bytes).at(&path)?;
    Ok(rel)
}

/// A link destination as Markdown writes it: in `<>` when it holds
/// spaces or parentheses.
pub(super) fn destination(href: &str) -> String {
    if href.contains(|c: char| c.is_whitespace() || c == '(' || c == ')') {
        format!("<{}>", href.replace('<', "%3C").replace('>', "%3E"))
    } else {
        href.to_owned()
    }
}

/// Markdown that shows an attachment: a picture as an embed, as Inkstead
/// writes pasted pictures, anything else as a link with its file name.
pub(super) fn embed(rel: &str, image: bool) -> String {
    if image {
        format!("![[{rel}]]")
    } else {
        let name = rel.rsplit('/').next().unwrap_or(rel);
        format!(
            "[{}]({})",
            name.replace(['[', ']'], ""),
            encode_destination(rel)
        )
    }
}

/// True for file names Inkstead shows as pictures.
pub(super) fn is_image_name(name: &str) -> bool {
    let lower = name.to_lowercase();
    [
        ".png", ".jpg", ".jpeg", ".gif", ".webp", ".heic", ".bmp", ".svg",
    ]
    .iter()
    .any(|e| lower.ends_with(e))
}

/// An extension for a MIME type, for attachments without a file name.
pub(super) fn extension_for(mime: &str) -> &'static str {
    match mime.to_lowercase().as_str() {
        "image/png" => "png",
        "image/jpeg" | "image/jpg" | "image/pjpeg" => "jpg",
        "image/gif" => "gif",
        "image/webp" => "webp",
        "image/heic" => "heic",
        "image/bmp" => "bmp",
        "image/svg+xml" => "svg",
        "application/pdf" => "pdf",
        "audio/mpeg" | "audio/mp3" => "mp3",
        "audio/mp4" | "audio/x-m4a" | "audio/m4a" => "m4a",
        "audio/wav" | "audio/x-wav" => "wav",
        "audio/amr" => "amr",
        "video/mp4" => "mp4",
        "text/plain" => "txt",
        "text/html" => "html",
        "application/zip" => "zip",
        "application/msword" => "doc",
        "application/vnd.openxmlformats-officedocument.wordprocessingml.document" => "docx",
        "application/vnd.ms-excel" => "xls",
        "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" => "xlsx",
        "application/vnd.ms-powerpoint" => "ppt",
        "application/vnd.openxmlformats-officedocument.presentationml.presentation" => "pptx",
        _ => "bin",
    }
}

/// A YAML front matter block from `(key, value)` pairs; values are quoted
/// so that any text is valid YAML. Lists are written in flow style.
pub(super) fn front_matter(fields: &[(&str, FrontValue)]) -> String {
    let mut out = String::from("---\n");
    for (key, value) in fields {
        match value {
            FrontValue::Text(t) => out.push_str(&format!("{key}: {}\n", quote(t))),
            FrontValue::List(items) => {
                let items: Vec<String> = items.iter().map(|i| quote(i)).collect();
                out.push_str(&format!("{key}: [{}]\n", items.join(", ")));
            }
        }
    }
    out.push_str("---\n\n");
    out
}

pub(super) enum FrontValue {
    Text(String),
    List(Vec<String>),
}

/// A YAML double-quoted scalar (JSON's string syntax is valid YAML).
fn quote(s: &str) -> String {
    serde_json::Value::String(s.to_owned()).to_string()
}

/// A tag as Inkstead reads it: no `#`, white space as `-`.
pub(super) fn tag_name(tag: &str) -> Option<String> {
    let t: String = tag
        .trim()
        .trim_start_matches('#')
        .split_whitespace()
        .collect::<Vec<_>>()
        .join("-");
    (!t.is_empty()).then_some(t)
}

/// Writes a note's text and sets its modification time.
pub(super) fn write_note(dir: &Path, stem: &str, text: &str, modified: Option<i64>) -> Result<()> {
    let path = dir.join(format!("{stem}.md"));
    fs::write(&path, text).at(&path)?;
    if let Some(ms) = modified.filter(|ms| *ms > 0) {
        let time = std::time::UNIX_EPOCH + std::time::Duration::from_millis(ms as u64);
        if let Ok(file) = fs::File::options().write(true).open(&path) {
            let _ = file.set_modified(time);
        }
    }
    Ok(())
}

/// Reports what a conversion left out of a note.
pub(super) fn report_skipped(
    report: &mut ImportReport,
    note: &str,
    skipped: &super::html::Skipped,
) {
    for _ in 0..skipped.encrypted {
        report.issue(ImportIssueKind::EncryptedText, note, "");
    }
    for _ in 0..skipped.missing {
        report.issue(ImportIssueKind::MissingAttachment, note, "");
    }
    for tag in &skipped.unsupported {
        report.issue(ImportIssueKind::Unsupported, note, tag);
    }
}
