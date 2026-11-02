// SPDX-License-Identifier: GPL-3.0-or-later

//! Import of notebooks from other note apps (M8): Goodnotes (`.goodnotes`)
//! and Notability (`.note`). Ink stays ink: every stroke becomes an
//! Inkstead stroke with its points, color, width and pen type. Pages on
//! paper become a notebook; pages written on a PDF become that PDF with
//! the ink on its pages, as if it had been annotated in Inkstead. What
//! cannot be taken over is counted in the report.
//!
//! The file formats are described in `docs/formats/goodnotes-notability.md`.

mod goodnotes;
mod lz4;
pub(crate) mod model;
mod notability;
mod paper;
mod proto;
mod write;

use std::path::Path;

use crate::error::{Error, Result};
use crate::library::Library;
use crate::tree::LibraryItem;

/// The notebook formats this module reads.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum NotebookFormat {
    Goodnotes,
    Notability,
    /// The handwriting of a OneNote page; written by the OneNote import
    /// (`exchange`), never picked by file name.
    OneNote,
}

impl NotebookFormat {
    /// From a file name: `.goodnotes` or `.note` (any case).
    pub fn of_name(name: &str) -> Option<Self> {
        let lower = name.to_lowercase();
        if lower.ends_with(".goodnotes") {
            Some(NotebookFormat::Goodnotes)
        } else if lower.ends_with(".note") {
            Some(NotebookFormat::Notability)
        } else {
            None
        }
    }

    pub fn as_str(&self) -> &'static str {
        match self {
            NotebookFormat::Goodnotes => "goodnotes",
            NotebookFormat::Notability => "notability",
            NotebookFormat::OneNote => "onenote",
        }
    }
}

/// Something that was not taken over, or not exactly.
#[derive(Clone, Debug, PartialEq)]
pub struct ImportIssue {
    /// A stable code the apps turn into words:
    ///
    /// - `shape-as-ink`: a shape was imported as strokes along its outline
    /// - `unknown-element`: an element of a kind this version cannot read
    /// - `unreadable-stroke`: stroke data that could not be decoded
    /// - `image-format`: an image in a format Inkstead does not show
    /// - `missing-attachment`: a picture or PDF the file refers to but
    ///   does not contain
    /// - `audio`: a recording (not imported)
    /// - `text-style`: formatting of typed text (the text is kept)
    /// - `pdf-split`: pages on a PDF went into that PDF, apart from the
    ///   paper pages
    /// - `pdf-page-repeated`: two pages on the same PDF page; their ink
    ///   was put together
    /// - `template`: a colored paper or cover (Inkstead pages are white)
    /// - `shape-fill`: the fill of a shape (its outline is kept)
    pub code: String,
    pub count: u32,
    /// Pages (from 1) where it happened; empty when it concerns the whole
    /// notebook.
    pub pages: Vec<u32>,
}

/// The result of [`Library::import_notebook`].
#[derive(Clone, Debug)]
pub struct NotebookImport {
    /// `goodnotes` or `notability`.
    pub format: String,
    pub title: String,
    /// What was made: a notebook, PDFs with their ink, or both.
    pub items: Vec<LibraryItem>,
    pub pages: u32,
    pub strokes: u32,
    pub images: u32,
    pub texts: u32,
    pub issues: Vec<ImportIssue>,
}

/// True for a file name this module can import.
pub fn is_notebook_file(name: &str) -> bool {
    NotebookFormat::of_name(name).is_some()
}

/// Reads a notebook file without writing anything.
fn read(path: &Path, format: NotebookFormat) -> Result<model::Book> {
    let file = std::fs::File::open(path).map_err(|source| Error::Io {
        path: path.to_owned(),
        source,
    })?;
    let bad = |message: String| Error::Format {
        path: path.to_owned(),
        message,
    };
    let mut zip = zip::ZipArchive::new(std::io::BufReader::new(file))
        .map_err(|e| bad(format!("not a {} file: {e}", format.as_str())))?;
    let mut book = match format {
        NotebookFormat::Goodnotes => goodnotes::read(&mut zip),
        NotebookFormat::Notability => notability::read(&mut zip),
        NotebookFormat::OneNote => Err("not a notebook file".to_owned()),
    }
    .map_err(bad)?;
    if book.title.trim().is_empty() {
        let name = path
            .file_name()
            .map(|n| n.to_string_lossy().into_owned())
            .unwrap_or_default();
        book.title = crate::paths::split_ext(&name).0.to_owned();
    }
    Ok(book)
}

impl Library {
    /// Imports a Goodnotes (`.goodnotes`) or Notability (`.note`) notebook
    /// into `parent`. Nothing is written when the file cannot be read.
    pub fn import_notebook(&self, source_path: &str, parent: &str) -> Result<NotebookImport> {
        let path = Path::new(source_path);
        let name = path
            .file_name()
            .map(|n| n.to_string_lossy().into_owned())
            .unwrap_or_default();
        let format = NotebookFormat::of_name(&name).ok_or_else(|| {
            Error::InvalidArgument(format!("{name:?} is not a Goodnotes or Notability file"))
        })?;
        let book = read(path, format)?;
        write::write(self, book, parent, format)
    }
}

/// Writes a notebook read by another importer (the handwriting of a
/// OneNote page) into `parent`, named after its title.
pub(crate) fn write_book(lib: &Library, book: model::Book, parent: &str) -> Result<NotebookImport> {
    write::write(lib, book, parent, NotebookFormat::OneNote)
}

#[cfg(test)]
mod tests;
