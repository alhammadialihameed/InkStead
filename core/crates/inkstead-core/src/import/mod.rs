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
mod pdf_pages;
mod pdfink;
pub use pdf_pages::pdf_has_recoverable_ink;
pub(crate) mod pdflite;
mod proto;
mod server;
pub use server::{WebDavFile, WebDavItem, download_webdav_file, find_webdav_files, webdav_folder};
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
    /// The PDF export of another note app, with the ink recovered from it
    /// ([`Library::import_pdf_export`]).
    PdfExport,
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
            NotebookFormat::PdfExport => "pdf",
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

/// The choices of the import sheet (flow 1, "3. Options"). Each applies
/// where the source has it; the defaults keep everything.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct ImportOptions {
    /// Folders, sections and section groups become folders; off puts
    /// everything into the one new folder.
    pub keep_folders: bool,
    /// Handwriting stays ink (strokes); off brings it over flat: pages as
    /// a PDF, a OneNote page's handwriting as a picture in its note, a
    /// PDF export as it is.
    pub keep_ink: bool,
    /// Recordings and videos attached to notes come along; off leaves
    /// them out.
    pub recordings: bool,
}

impl Default for ImportOptions {
    fn default() -> Self {
        ImportOptions {
            keep_folders: true,
            keep_ink: true,
            recordings: true,
        }
    }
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
        NotebookFormat::OneNote | NotebookFormat::PdfExport => {
            Err("not a notebook file".to_owned())
        }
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
        self.track_import("notebook", || {
            self.import_notebook_inner(source_path, parent)
        })
    }

    fn import_notebook_inner(&self, source_path: &str, parent: &str) -> Result<NotebookImport> {
        let path = Path::new(source_path);
        let name = path
            .file_name()
            .map(|n| n.to_string_lossy().into_owned())
            .unwrap_or_default();
        let format = NotebookFormat::of_name(&name).ok_or_else(|| {
            Error::InvalidArgument(format!("{name:?} is not a Goodnotes or Notability file"))
        })?;
        let book = read(path, format)?;
        let result = write::write(self, book, parent, format)?;
        // Into an encrypted folder: encrypted like the folder's own.
        self.seal_strays()?;
        self.notebook_counts(&result)?;
        Ok(result)
    }

    /// [`Library::import_notebook`] with the import sheet's options: with
    /// `keep_ink` off the pages on paper come in as a PDF of how they
    /// look, not as a notebook.
    pub fn import_notebook_with(
        &self,
        source_path: &str,
        parent: &str,
        options: &ImportOptions,
    ) -> Result<NotebookImport> {
        self.track_import("notebook", || {
            self.import_notebook_with_inner(source_path, parent, options)
        })
    }

    fn import_notebook_with_inner(
        &self,
        source_path: &str,
        parent: &str,
        options: &ImportOptions,
    ) -> Result<NotebookImport> {
        let mut result = self.import_notebook(source_path, parent)?;
        if !options.keep_ink {
            self.flatten(&mut result, parent)?;
        }
        Ok(result)
    }

    /// Replaces the notebooks of an import by PDFs of their pages.
    fn flatten(&self, result: &mut NotebookImport, parent: &str) -> Result<()> {
        for item in &mut result.items {
            if item.kind != crate::tree::ItemKind::Notebook {
                continue;
            }
            let Some(id) = item
                .notebook_id
                .as_deref()
                .and_then(|i| crate::NotebookId::parse(i).ok())
            else {
                continue;
            };
            let bytes = self.open_notebook(&id)?.pdf_bytes(&Default::default())?;
            let name = format!("{}.pdf", crate::util::safe_file_stem(&result.title));
            let pdf = self.import_bytes(&name, &bytes, parent)?;
            // The notebook was only a step on the way: removed for good.
            let entry = self.trash_item(&item.path)?;
            self.delete_trash(&entry.id)?;
            *item = pdf;
        }
        result.strokes = 0;
        Ok(())
    }

    /// Imports the PDF export of another note app (Noteful, StarNote or
    /// any app that writes handwriting into its PDFs) into `parent`. The
    /// handwriting comes back as ink on the PDF's pages ([`pdfink`]) and is
    /// taken out of the PDF itself, so it can be erased, moved and
    /// recolored. A PDF without handwriting, one that cannot be read here,
    /// or any PDF with `keep_ink` off, comes in as it is.
    pub fn import_pdf_export(
        &self,
        source_path: &str,
        parent: &str,
        options: &ImportOptions,
    ) -> Result<NotebookImport> {
        self.track_import("pdf_export", || {
            self.import_pdf_export_inner(source_path, parent, options)
        })
    }

    fn import_pdf_export_inner(
        &self,
        source_path: &str,
        parent: &str,
        options: &ImportOptions,
    ) -> Result<NotebookImport> {
        let path = Path::new(source_path);
        let bytes = std::fs::read(path).map_err(|source| Error::Io {
            path: path.to_owned(),
            source,
        })?;
        let name = path
            .file_name()
            .map(|n| crate::text::nfc(&n.to_string_lossy()))
            .unwrap_or_default();
        let title = crate::paths::split_ext(&name).0.to_owned();
        let pages = pdflite::Doc::open(bytes.clone())
            .map(|d| d.pages(usize::MAX).len() as u32)
            .unwrap_or(0);
        let recovered = if options.keep_ink {
            pdfink::recover(bytes, &title)
        } else {
            None
        };
        let Some(recovered) = recovered else {
            let item = self.import_file(source_path, parent)?;
            let result = NotebookImport {
                format: NotebookFormat::PdfExport.as_str().to_owned(),
                title,
                items: vec![item],
                pages,
                strokes: 0,
                images: 0,
                texts: 0,
                issues: Vec::new(),
            };
            self.notebook_counts(&result)?;
            return Ok(result);
        };
        let mut result = write::write(self, recovered.book, parent, NotebookFormat::PdfExport)?;
        result.pages = pages.max(result.pages);
        self.notebook_counts(&result)?;
        Ok(result)
    }
}

/// True for a PDF file name.
pub fn is_pdf_file(name: &str) -> bool {
    name.to_lowercase().ends_with(".pdf")
}

/// Writes a notebook read by another importer (the handwriting of a
/// OneNote page) into `parent`, named after its title.
pub(crate) fn write_book(lib: &Library, book: model::Book, parent: &str) -> Result<NotebookImport> {
    let r = write::write(lib, book, parent, NotebookFormat::OneNote)?;
    lib.notebook_counts(&r)?;
    Ok(r)
}

#[cfg(test)]
pub(crate) mod tests;
