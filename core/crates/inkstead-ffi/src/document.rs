// SPDX-License-Identifier: GPL-3.0-or-later

//! PDFs and EPUBs (M3): reading, ink, highlights, forms, export, excerpts
//! and reading position. Rectangles are in PDF points with the origin at
//! the top left of the visible page; pages count from 0.

use std::path::{Path, PathBuf};
use std::sync::Arc;

use inkstead_core as core;
use inkstead_core::document as doc;

use crate::{InkLibrary, InkPage, InksteadError, LibraryItem};

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum DocKind {
    Pdf,
    Epub,
}

#[derive(Clone, Copy, Debug, PartialEq, uniffi::Record)]
pub struct DocSize {
    pub width: f32,
    pub height: f32,
}

#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct OutlineEntry {
    pub title: String,
    pub level: u8,
    pub page: Option<u32>,
    pub href: Option<String>,
}

#[derive(Clone, Copy, Debug, PartialEq, uniffi::Record)]
pub struct DocRect {
    pub x: f32,
    pub y: f32,
    pub width: f32,
    pub height: f32,
}

impl From<doc::DocRect> for DocRect {
    fn from(r: doc::DocRect) -> Self {
        DocRect {
            x: r.x as f32,
            y: r.y as f32,
            width: r.width as f32,
            height: r.height as f32,
        }
    }
}

impl From<DocRect> for doc::DocRect {
    fn from(r: DocRect) -> Self {
        doc::DocRect {
            x: f64::from(r.x),
            y: f64::from(r.y),
            width: f64::from(r.width),
            height: f64::from(r.height),
        }
    }
}

/// A highlight or note. For an EPUB, `cfi` holds what the app passed: a
/// Readium Locator as JSON (or a CFI).
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct Highlight {
    pub id: String,
    /// `highlight`, `underline`, `strikethrough` or `note`.
    pub kind: String,
    pub page: Option<u32>,
    pub rects: Vec<DocRect>,
    pub cfi: Option<String>,
    pub quote: String,
    /// `#RRGGBBAA`.
    pub color: String,
    pub note: String,
    pub created_ms: i64,
}

impl From<doc::Highlight> for Highlight {
    fn from(h: doc::Highlight) -> Self {
        Highlight {
            id: h.id,
            kind: h.kind.as_str().to_owned(),
            page: h.page,
            rects: h.rects.into_iter().map(Into::into).collect(),
            cfi: h.cfi,
            quote: h.quote,
            color: h.color,
            note: h.note,
            created_ms: h.created_ms,
        }
    }
}

/// One line of text in reading order, one rectangle per character
/// (Unicode scalar value) of `text`.
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct TextRun {
    pub text: String,
    pub rects: Vec<DocRect>,
}

/// A search hit; the match in `snippet` sits between U+0002 and U+0003.
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct DocHit {
    pub page: Option<u32>,
    pub href: Option<String>,
    pub rects: Vec<DocRect>,
    pub snippet: String,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum FieldKind {
    Text,
    Checkbox,
    Radio,
}

/// A form field. A radio button's `id` is `<name>#<export value>`; its
/// `options` are the export values of its group.
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct FormField {
    pub id: String,
    pub name: String,
    pub kind: FieldKind,
    pub page: u32,
    pub rect: DocRect,
    pub value: String,
    pub options: Vec<String>,
    pub read_only: bool,
}

/// An EPUB position. `cfi` holds a Readium Locator as JSON (or a CFI).
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct EpubLocation {
    pub href: String,
    pub cfi: String,
    /// 0 to 1 in the whole book.
    pub progression: f32,
}

/// A bookmark (DOC-04), stored in `File.pdf.md` too.
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct DocBookmark {
    pub id: String,
    pub page: Option<u32>,
    pub href: Option<String>,
    pub title: String,
    pub created_ms: i64,
}

/// A heading of the reader's own outline ("Your outline", DOC-04).
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct OwnOutlineEntry {
    pub id: String,
    pub title: String,
    /// 1 to 6.
    pub level: u8,
    pub page: Option<u32>,
    pub href: Option<String>,
    pub created_ms: i64,
}

/// A page in reading order: a PDF page, or a page inserted after one.
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct ReadingPage {
    /// The PDF page, from 0; `None` for an inserted page.
    pub pdf_page: Option<u32>,
    /// Its ink page id, when it has one.
    pub ink_page: Option<String>,
}

fn kind_of(name: &str) -> core::docann::AnnKind {
    core::docann::AnnKind::parse(name)
}

/// An open PDF or EPUB. Safe to use from any thread.
#[derive(uniffi::Object)]
pub struct InkDocument {
    lib: Arc<core::Library>,
    pub(crate) inner: Arc<doc::Document>,
}

#[uniffi::export]
impl InkLibrary {
    /// Opens a PDF or EPUB by item path. Opening it again while it is open
    /// returns the same document.
    pub fn open_document(&self, path: String) -> Result<Arc<InkDocument>, InksteadError> {
        let inner = self.inner.open_document(&path)?;
        Ok(Arc::new(InkDocument {
            lib: Arc::clone(&self.inner),
            inner,
        }))
    }

    /// Retry a protected PDF in memory. Pass null to cancel, or an exact
    /// password (including whitespace) to attempt opening the original.
    pub fn open_pdf_with_password(
        &self,
        path: String,
        password: Option<String>,
    ) -> Result<Arc<InkDocument>, InksteadError> {
        let inner = self
            .inner
            .open_pdf_with_password(&path, password.as_deref())?;
        Ok(Arc::new(InkDocument {
            lib: Arc::clone(&self.inner),
            inner,
        }))
    }

    /// Saves a web page as a PDF from its HTML (DOC-12, the route without
    /// a web view print), with its source in `Title.pdf.md`.
    pub fn import_web_page(
        &self,
        url: String,
        html: String,
        parent: String,
    ) -> Result<LibraryItem, InksteadError> {
        Ok(self.inner.import_web_page(&url, &html, &parent)?.into())
    }

    /// Converts a Word, Excel or PowerPoint file (also the 97-2003 formats)
    /// to a text PDF in `parent` (DOC-11, the route on Android), with its
    /// origin in `Name.pdf.md`. The original is not copied. Files that
    /// cannot be converted fail with a message that starts with `office:`
    /// (password protected, not supported, damaged, no text).
    pub fn import_office(
        &self,
        path: String,
        parent: String,
    ) -> Result<LibraryItem, InksteadError> {
        Ok(self.inner.import_office(&path, &parent)?.into())
    }

    /// After the app imported a PDF it made itself (web view print, Office
    /// conversion): records `source-url`, `saved`, `author`, `published`,
    /// `source-original` or `conversion-method` in `File.pdf.md`. Other
    /// keys are ignored.
    pub fn set_document_meta(
        &self,
        path: String,
        keys: Vec<String>,
        values: Vec<String>,
    ) -> Result<(), InksteadError> {
        Ok(self.inner.set_document_meta_lists(&path, &keys, &values)?)
    }

    /// A library thumbnail: the first page of a PDF as PNG (at most
    /// `max_px` on the long side), or an EPUB's cover image (PNG or JPEG).
    pub fn document_thumbnail(&self, path: String, max_px: u32) -> Result<Vec<u8>, InksteadError> {
        Ok(self.inner.document_thumbnail(&path, max_px)?)
    }

    /// Reader-view Markdown of a web page (for "Also save as markdown").
    pub fn web_page_markdown(&self, url: String, html: String) -> String {
        let page = doc::web::read_page(&html);
        doc::web::to_markdown(&page, &url)
    }
}

/// Where PDFium is. It is then only loaded from there; when that fails, calls that need it return
/// an error that names the path. Call this before anything opens a PDF.
#[uniffi::export]
pub fn set_pdfium_library_path(path: Option<String>) {
    core::pdf::set_pdfium_library_path(path.map(PathBuf::from));
}

/// True when this build and device can read PDFs in the core.
#[uniffi::export]
pub fn pdf_engine_available() -> bool {
    core::pdf::pdf_engine_available()
}

#[uniffi::export]
impl InkDocument {
    pub fn kind(&self) -> DocKind {
        match self.inner.kind() {
            doc::DocKind::Pdf => DocKind::Pdf,
            doc::DocKind::Epub => DocKind::Epub,
        }
    }

    pub fn path(&self) -> String {
        self.inner.path()
    }

    pub fn title(&self) -> String {
        self.inner.title()
    }

    /// PDF pages; for an EPUB the number of Readium positions.
    pub fn page_count(&self) -> u32 {
        self.inner.page_count()
    }

    pub fn page_size(&self, page: u32) -> Result<DocSize, InksteadError> {
        let (w, h) = self.inner.page_size(page)?;
        Ok(DocSize {
            width: w as f32,
            height: h as f32,
        })
    }

    /// For builds that read PDFs without the core's PDFium: the visible
    /// size of a page. Not needed on iPad and Android.
    pub fn set_page_size(&self, page: u32, width: f32, height: f32) {
        self.inner
            .set_page_size(page, f64::from(width), f64::from(height));
    }

    pub fn is_rtl(&self) -> bool {
        self.inner.is_rtl()
    }

    /// False when the PDF does not allow copying text (Q-DOC-6).
    pub fn can_copy(&self) -> bool {
        self.inner.can_copy()
    }

    pub fn outline(&self) -> Result<Vec<OutlineEntry>, InksteadError> {
        Ok(self.inner.outline()?.into_iter().map(outline).collect())
    }

    /// Empty when copying text is not allowed.
    pub fn page_text(&self, page: u32) -> Result<Vec<TextRun>, InksteadError> {
        Ok(self
            .inner
            .page_text(page)?
            .into_iter()
            .map(|t| TextRun {
                text: t.text,
                rects: t.rects.into_iter().map(Into::into).collect(),
            })
            .collect())
    }

    pub fn search(&self, query: String, limit: u32) -> Result<Vec<DocHit>, InksteadError> {
        Ok(self
            .inner
            .search(&query, limit)?
            .into_iter()
            .map(|h| DocHit {
                page: h.page,
                href: h.href,
                rects: h.rects.into_iter().map(Into::into).collect(),
                snippet: h.snippet,
            })
            .collect())
    }

    /// PNG of a page at `scale` pixels per point.
    pub fn render_page(&self, page: u32, scale: f32) -> Result<Vec<u8>, InksteadError> {
        Ok(self.inner.render_page(page, f64::from(scale))?)
    }

    /// PNG of a tile of a page; `rect` in points.
    pub fn render_tile(
        &self,
        page: u32,
        scale: f32,
        rect: DocRect,
    ) -> Result<Vec<u8>, InksteadError> {
        Ok(self
            .inner
            .render_tile(page, f64::from(scale), rect.into())?)
    }

    /// The ink page over PDF page `page` (in `File.pdf.ink/`), in visible
    /// page points.
    pub fn open_ink_page(&self, page: u32) -> Result<Arc<InkPage>, InksteadError> {
        let (book, id) = self.inner.ink_page(page)?;
        InkPage::for_document(id, book)
    }

    /// Extra width on the right of a page, in points (DOC-05).
    pub fn margin(&self, page: u32) -> f32 {
        self.inner.margin(page) as f32
    }

    pub fn set_margin(&self, page: u32, width_pt: f32) -> Result<(), InksteadError> {
        Ok(self.inner.set_margin(page, f64::from(width_pt))?)
    }

    pub fn highlights(&self) -> Vec<Highlight> {
        self.inner
            .highlights()
            .into_iter()
            .map(Into::into)
            .collect()
    }

    /// A highlight; `color` is `#RRGGBBAA`. An empty `quote` on a PDF is
    /// read from the text under `rects`.
    pub fn add_highlight(
        &self,
        page: Option<u32>,
        rects: Vec<DocRect>,
        cfi: Option<String>,
        quote: String,
        color: String,
        note: String,
    ) -> Result<Highlight, InksteadError> {
        self.add_annotation("highlight".into(), page, rects, cfi, quote, color, note)
    }

    /// Like `add_highlight` with a kind: `highlight`, `underline`,
    /// `strikethrough` or `note`.
    #[allow(clippy::too_many_arguments)]
    pub fn add_annotation(
        &self,
        kind: String,
        page: Option<u32>,
        rects: Vec<DocRect>,
        cfi: Option<String>,
        quote: String,
        color: String,
        note: String,
    ) -> Result<Highlight, InksteadError> {
        let rects: Vec<doc::DocRect> = rects.into_iter().map(Into::into).collect();
        Ok(self
            .inner
            .add_highlight(kind_of(&kind), page, &rects, cfi, quote, &color, note)?
            .into())
    }

    /// Changes color (empty keeps it) and note.
    pub fn update_highlight(
        &self,
        id: String,
        color: String,
        note: String,
    ) -> Result<(), InksteadError> {
        Ok(self.inner.update_highlight(&id, &color, &note)?)
    }

    /// Changes the note only while it is still `expected`, and the color
    /// (empty keeps it). False when the note changed since: then nothing
    /// changes.
    pub fn update_highlight_if(
        &self,
        id: String,
        color: String,
        note: String,
        expected: String,
    ) -> Result<bool, InksteadError> {
        Ok(self
            .inner
            .update_highlight_if(&id, &color, &note, &expected)?)
    }

    /// Changes only the color; the note stays as it is.
    pub fn update_highlight_color(&self, id: String, color: String) -> Result<(), InksteadError> {
        Ok(self.inner.update_highlight_color(&id, &color)?)
    }

    /// Turns a highlight into `underline` or `strikethrough`, or back to `highlight`.
    pub fn set_highlight_kind(&self, id: String, kind: String) -> Result<(), InksteadError> {
        Ok(self.inner.set_highlight_kind(&id, kind_of(&kind))?)
    }

    pub fn delete_highlight(&self, id: String) -> Result<(), InksteadError> {
        Ok(self.inner.delete_highlight(&id)?)
    }

    pub fn form_fields(&self, page: u32) -> Result<Vec<FormField>, InksteadError> {
        Ok(self
            .inner
            .form_fields(page)?
            .into_iter()
            .map(|f| FormField {
                id: f.id,
                name: f.name,
                kind: match f.kind {
                    doc::FieldKind::Text => FieldKind::Text,
                    doc::FieldKind::Checkbox => FieldKind::Checkbox,
                    doc::FieldKind::Radio => FieldKind::Radio,
                },
                page: f.page,
                rect: f.rect.into(),
                value: f.value,
                options: f.options,
                read_only: f.read_only,
            })
            .collect())
    }

    /// Text as is, `true`/`false` for a checkbox; for a radio button id,
    /// `true` picks it.
    pub fn set_form_value(&self, field_id: String, value: String) -> Result<(), InksteadError> {
        Ok(self.inner.set_form_value(&field_id, &value)?)
    }

    /// A copy with ink, highlights, margins and form values; `flatten`
    /// draws them into the pages, otherwise they are annotations. The
    /// original is not changed.
    pub fn export_pdf(&self, dest_path: String, flatten: bool) -> Result<(), InksteadError> {
        Ok(self.inner.export_pdf(Path::new(&dest_path), flatten)?)
    }

    /// Adds the image, the text under `rect` and a `[[File.pdf#page=N]]`
    /// link to the note (empty path: `Excerpts - File.md` next to the PDF).
    /// Returns the note path.
    pub fn excerpt(
        &self,
        page: u32,
        rect: DocRect,
        png: Vec<u8>,
        note_path: String,
    ) -> Result<String, InksteadError> {
        Ok(self
            .inner
            .excerpt(&self.lib, page, rect.into(), &png, &note_path)?)
    }

    /// The printed label of a PDF page ("iv"), or its number from 1.
    pub fn page_label(&self, page: u32) -> String {
        self.inner.page_label(page)
    }

    pub fn bookmarks(&self) -> Vec<DocBookmark> {
        self.inner
            .bookmarks()
            .into_iter()
            .map(|b| DocBookmark {
                id: b.id,
                page: b.page,
                href: b.href,
                title: b.title,
                created_ms: b.created_ms,
            })
            .collect()
    }

    /// A bookmark at a PDF page or an EPUB href; returns its id.
    pub fn add_bookmark(
        &self,
        page: Option<u32>,
        href: Option<String>,
        title: String,
    ) -> Result<String, InksteadError> {
        Ok(self.inner.add_bookmark(page, href, &title)?)
    }

    pub fn remove_bookmark(&self, id: String) -> Result<(), InksteadError> {
        Ok(self.inner.remove_bookmark(&id)?)
    }

    /// "Your outline": the reader's own headings, in page order.
    pub fn own_outline(&self) -> Vec<OwnOutlineEntry> {
        self.inner
            .own_outline()
            .into_iter()
            .map(|e| OwnOutlineEntry {
                id: e.id,
                title: e.title,
                level: e.level,
                page: e.page,
                href: e.href,
                created_ms: e.created_ms,
            })
            .collect()
    }

    /// Adds a heading of your own (`id` `None`) or changes one. Returns
    /// its id.
    pub fn set_own_outline_entry(
        &self,
        id: Option<String>,
        title: String,
        level: u8,
        page: Option<u32>,
        href: Option<String>,
    ) -> Result<String, InksteadError> {
        Ok(self
            .inner
            .set_own_outline_entry(id.as_deref(), &title, level, page, href)?)
    }

    pub fn remove_own_outline_entry(&self, id: String) -> Result<(), InksteadError> {
        Ok(self.inner.remove_own_outline_entry(&id)?)
    }

    /// "Insert page after": a page of your own after PDF page `page`, with a
    /// built-in paper (`blank`, `lined`, `dotted`, `grid`). Returns its ink
    /// page id.
    pub fn insert_page_after(&self, page: u32, paper: String) -> Result<String, InksteadError> {
        Ok(self
            .inner
            .insert_page_after(page, &paper)?
            .as_str()
            .to_owned())
    }

    /// PDF pages and inserted pages in reading order.
    pub fn reading_order(&self) -> Vec<ReadingPage> {
        self.inner
            .reading_order()
            .into_iter()
            .map(|r| ReadingPage {
                pdf_page: r.pdf_page,
                ink_page: r.ink_page.map(|p| p.as_str().to_owned()),
            })
            .collect()
    }

    /// The ink of a page made by `insert_page_after`, to write on it.
    pub fn open_inserted_page(&self, ink_page: String) -> Result<Arc<InkPage>, InksteadError> {
        let id = core::PageId::parse(&ink_page).map_err(|e| InksteadError::InvalidArgument {
            detail: e.to_string(),
        })?;
        let (book, id) = self.inner.inserted_ink_page(&id)?;
        InkPage::for_document(id, book)
    }

    pub fn delete_inserted_page(&self, ink_page: String) -> Result<(), InksteadError> {
        let id = core::PageId::parse(&ink_page).map_err(|e| InksteadError::InvalidArgument {
            detail: e.to_string(),
        })?;
        Ok(self.inner.delete_inserted_page(&id)?)
    }

    pub fn epub_position(&self) -> Option<EpubLocation> {
        self.inner.epub_position().map(|l| EpubLocation {
            href: l.href,
            cfi: l.cfi,
            progression: l.progression as f32,
        })
    }

    pub fn set_epub_position(&self, loc: EpubLocation) -> Result<(), InksteadError> {
        Ok(self.inner.set_epub_position(&doc::EpubLocation {
            href: loc.href,
            cfi: loc.cfi,
            progression: f64::from(loc.progression),
        })?)
    }

    /// The page a PDF was last read at, on any device.
    pub fn reading_page(&self) -> Option<u32> {
        self.inner.reading_page()
    }

    pub fn set_reading_page(&self, page: u32) -> Result<(), InksteadError> {
        Ok(self.inner.set_reading_page(page)?)
    }

    pub fn epub_toc(&self) -> Result<Vec<OutlineEntry>, InksteadError> {
        Ok(self.inner.epub_toc()?.into_iter().map(outline).collect())
    }

    pub fn epub_resource(&self, href: String) -> Result<Vec<u8>, InksteadError> {
        Ok(self.inner.epub_resource(&href)?)
    }

    /// Headings in `File.pdf.md` in this language (`en`, `nl`, `ar`).
    pub fn set_language(&self, lang: String) {
        self.inner.set_language(&lang);
    }

    /// The annotations as Markdown without anchors, for sharing.
    pub fn annotations_markdown(&self) -> String {
        self.inner.annotations_markdown()
    }

    /// Writes `File.pdf.md` and the ink. Call on pause and on close.
    pub fn save(&self) -> Result<(), InksteadError> {
        Ok(self.inner.save()?)
    }

    /// Like `save`, and always writes the reading position to the file. Not named `close`:
    /// the Kotlin bindings already give every object an `AutoCloseable.close()`.
    pub fn close_document(&self) -> Result<(), InksteadError> {
        Ok(self.inner.close()?)
    }
}

fn outline(o: doc::OutlineEntry) -> OutlineEntry {
    OutlineEntry {
        title: o.title,
        level: o.level,
        page: o.page,
        href: o.href,
    }
}

// DOC-16: a web page as a Markdown note. The core fetches the page once as
// an anonymous visitor, finds its readable part and writes the note, so
// every platform saves the same note. Blocking: call off the main thread.

/// What "Save as note" made.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct WebNote {
    pub path: String,
    pub title: String,
    /// Only what an anonymous visitor sees was saved (login or paywall).
    pub partial: bool,
    pub pictures: u32,
    pub missing_pictures: u32,
}

/// "Update the note" (DOC-16): the note with only the changed paragraphs
/// updated. Show the comparison, then put `text` in the open note with
/// `InkNote.setTextInParts` (one undo step).
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct WebRefresh {
    pub text: String,
    /// Paragraphs the page rewrote.
    pub changed: u32,
    /// New paragraphs from the page.
    pub added: u32,
    /// Note paragraphs no longer on the page that were kept.
    pub kept: u32,
    /// Unmarked paragraphs the page dropped: removed.
    pub removed: u32,
    /// Highlights whose words left the page (their old paragraph was kept).
    pub unplaced_highlights: u32,
    /// "N paragraphs differ": changed + added + removed.
    pub paragraphs_differ: u32,
    /// What changed per paragraph, in the note's order, for the "The page
    /// changed" sheet ("− old / + new"); at most 100, the counts are complete.
    pub changes: Vec<ParagraphChange>,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum ParagraphChangeKind {
    Changed,
    Added,
    Removed,
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct ParagraphChange {
    pub kind: ParagraphChangeKind,
    /// The note's paragraph before (changed, removed).
    pub old: Option<String>,
    /// The page's paragraph now, highlights carried over (changed, added).
    pub new: Option<String>,
}

impl From<doc::webmerge::ParagraphChange> for ParagraphChange {
    fn from(c: doc::webmerge::ParagraphChange) -> Self {
        use doc::webmerge::ParagraphChangeKind as K;
        ParagraphChange {
            kind: match c.kind {
                K::Changed => ParagraphChangeKind::Changed,
                K::Added => ParagraphChangeKind::Added,
                K::Removed => ParagraphChangeKind::Removed,
            },
            old: c.old,
            new: c.new,
        }
    }
}

impl From<doc::webmerge::WebRefresh> for WebRefresh {
    fn from(r: doc::webmerge::WebRefresh) -> Self {
        WebRefresh {
            paragraphs_differ: r.paragraphs_differ(),
            text: r.text,
            changed: r.changed,
            added: r.added,
            kept: r.kept,
            removed: r.removed,
            unplaced_highlights: r.unplaced_highlights,
            changes: r.changes.into_iter().map(Into::into).collect(),
        }
    }
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct PendingWebPage {
    pub url: String,
    pub parent: String,
}

impl From<doc::webnote::WebNote> for WebNote {
    fn from(n: doc::webnote::WebNote) -> Self {
        WebNote {
            path: n.path,
            title: n.title,
            partial: n.partial,
            pictures: n.pictures,
            missing_pictures: n.missing_pictures,
        }
    }
}

#[uniffi::export]
impl InkLibrary {
    /// "Save as note" (DOC-16). Fails with a message starting with
    /// `no-readable-part` (offer "Save as PDF") or `network:` (keep the
    /// link with `queue_web_page`).
    pub fn save_web_note(&self, url: String, parent: String) -> Result<WebNote, InksteadError> {
        let pictures = self.inner.web_pictures();
        Ok(self
            .inner
            .save_web_note(&url, &parent, pictures, &doc::webnote::HttpFetcher)?
            .into())
    }

    /// "Refresh from the web": the note's new text, to compare (ORG-12)
    /// before replacing it.
    pub fn refresh_web_note(&self, path: String) -> Result<String, InksteadError> {
        let pictures = self.inner.web_pictures();
        Ok(self
            .inner
            .refresh_web_note(&path, pictures, &doc::webnote::HttpFetcher)?)
    }

    /// "Update the note" (DOC-16): fetches the page again and merges only
    /// the paragraphs it changed into the note, keeping highlights and the
    /// person's own writing. The note is not changed here.
    pub fn merge_web_note(&self, path: String) -> Result<WebRefresh, InksteadError> {
        let pictures = self.inner.web_pictures();
        Ok(self
            .inner
            .merge_web_note(&path, pictures, &doc::webnote::HttpFetcher)?
            .into())
    }

    /// No network: keeps the link for later (device data).
    pub fn queue_web_page(&self, url: String, parent: String) -> Result<(), InksteadError> {
        Ok(self.inner.queue_web_page(&url, &parent)?)
    }

    pub fn pending_web_pages(&self) -> Vec<PendingWebPage> {
        self.inner
            .pending_web_pages()
            .into_iter()
            .map(|p| PendingWebPage {
                url: p.url,
                parent: p.parent,
            })
            .collect()
    }

    /// Back online: saves the waiting links; returns the notes made.
    pub fn save_pending_web_pages(&self) -> Result<Vec<WebNote>, InksteadError> {
        let pictures = self.inner.web_pictures();
        Ok(self
            .inner
            .save_pending_web_pages(pictures, &doc::webnote::HttpFetcher)?
            .into_iter()
            .filter_map(|r| r.ok().map(Into::into))
            .collect())
    }

    /// "Download pictures" (synced, on by default).
    pub fn web_pictures(&self) -> bool {
        self.inner.web_pictures()
    }

    pub fn set_web_pictures(&self, on: bool) -> Result<(), InksteadError> {
        Ok(self.inner.set_web_pictures(on)?)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn pdf_challenges_are_distinct_from_library_unlock_errors() {
        assert!(matches!(
            InksteadError::from(core::Error::PdfPasswordRequired),
            InksteadError::PdfPasswordRequired
        ));
        assert!(matches!(
            InksteadError::from(core::Error::PdfPasswordIncorrect),
            InksteadError::PdfPasswordIncorrect
        ));
        let dir = tempfile::tempdir().unwrap();
        let lib = crate::open_library(dir.path().to_string_lossy().into_owned()).unwrap();
        assert!(matches!(
            lib.open_pdf_with_password("missing.pdf".into(), None),
            Err(InksteadError::PdfOpenCancelled)
        ));
    }
}
