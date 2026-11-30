// SPDX-License-Identifier: GPL-3.0-or-later

//! Export and import (SYN-21, SYN-22, ORG-15, ORG-16).
//!
//! Export writes new files outside the library: a notebook or a note as
//! PDF, a notebook's pages as PNG, a note or notebook as Markdown with its
//! pictures and handwriting as images, and a folder or the whole library as
//! a `.zip`. Import takes a `.zip` (an Inkstead export or any zipped folder)
//! or a folder (an Obsidian vault) into a new folder of the library, keeps
//! links and attachments working, and reports what it could not take over.
//! Exports of other note apps (an Evernote `.enex`, a OneNote `.one`,
//! `.onepkg` or `.mht`) come in the same way, converted to Markdown notes
//! first.

mod apps;
mod backup;
mod decrypt;
mod enex;
mod export;
mod graph;
pub(crate) mod html;
mod import;
mod mht;
mod onenote;

#[cfg(test)]
mod app_tests;
#[cfg(test)]
mod onenote_tests;
#[cfg(test)]
mod tests;

pub use apps::app_export_source;
pub use backup::is_backup_file;
pub use decrypt::{DecryptExportError, decrypt_export, remove_decrypt_leftovers};
pub use export::{ExportFormat, ExportOptions, export_formats};
pub use graph::{
    ONENOTE_SCOPE, OneNoteAccount, OneNoteNotebook, OneNoteProgress, OneNoteSection,
    is_onenote_sign_in, onenote_sign_in_finish, onenote_sign_in_start,
    set_onenote_endpoints_for_test,
};
pub use import::{ImportIssue, ImportIssueKind, ImportReport, ImportSource};

/// Name of the file at the root of an Inkstead `.zip` that marks it as one.
pub const EXPORT_MARKER: &str = ".inkstead-export.json";

/// The text file at the root of an Inkstead `.zip` that explains its files.
pub const EXPORT_README: &str = "README.txt";
