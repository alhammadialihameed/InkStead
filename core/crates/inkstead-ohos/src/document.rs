// SPDX-License-Identifier: GPL-3.0-or-later

//! PDFs and EPUBs (M3) for ArkTS. HarmonyOS builds the core without
//! PDFium: PDF Kit shows the pages and does text, search and export, so
//! `pageText`, `search` (PDF), `renderPage`, `renderTile`, `formFields` and
//! `exportPdf` (and `exportPdfWith`) throw there. Highlights, ink pages,
//! margins, the Markdown
//! file and everything EPUB work. Call `setPageSize` with PDF Kit's page
//! size before `openInkPage`. Pages count from 0.

use std::path::Path;
use std::sync::Arc;

use inkstead_core as core;
use inkstead_core::document as doc;
use napi_derive_ohos::napi;
use napi_ohos::Result;
use napi_ohos::bindgen_prelude::Buffer;

use crate::{InkLibrary, InkPage, LibraryItem, to_js_error};

#[napi(string_enum = "lowercase")]
pub enum DocKind {
    Pdf,
    Epub,
}

/// What an export does with the extra margins.
#[napi(string_enum = "lowercase")]
pub enum MarginExport {
    Keep,
    Fit,
    LeaveOut,
}

/// A PDF document's export, every choice of the export sheet (flow 4).
#[napi(object)]
pub struct DocumentExportOptions {
    pub pages: Vec<u32>,
    pub highlights: bool,
    pub ink: bool,
    pub inserted_pages: bool,
    pub notes_appendix: bool,
    pub margins: MarginExport,
    pub searchable_text: bool,
    pub flatten: bool,
}

impl From<DocumentExportOptions> for doc::DocumentExportOptions {
    fn from(o: DocumentExportOptions) -> Self {
        doc::DocumentExportOptions {
            pages: o.pages,
            highlights: o.highlights,
            ink: o.ink,
            inserted_pages: o.inserted_pages,
            notes_appendix: o.notes_appendix,
            margins: match o.margins {
                MarginExport::Keep => doc::MarginExport::Keep,
                MarginExport::Fit => doc::MarginExport::Fit,
                MarginExport::LeaveOut => doc::MarginExport::LeaveOut,
            },
            searchable_text: o.searchable_text,
            flatten: o.flatten,
        }
    }
}

#[napi(object)]
pub struct DocSize {
    pub width: f64,
    pub height: f64,
}

#[napi(object)]
pub struct OutlineEntry {
    pub title: String,
    pub level: u32,
    pub page: Option<u32>,
    pub href: Option<String>,
}

#[napi(object)]
#[derive(Clone, Copy)]
pub struct DocRect {
    pub x: f64,
    pub y: f64,
    pub width: f64,
    pub height: f64,
}

impl From<doc::DocRect> for DocRect {
    fn from(r: doc::DocRect) -> Self {
        DocRect {
            x: r.x,
            y: r.y,
            width: r.width,
            height: r.height,
        }
    }
}

impl From<DocRect> for doc::DocRect {
    fn from(r: DocRect) -> Self {
        doc::DocRect {
            x: r.x,
            y: r.y,
            width: r.width,
            height: r.height,
        }
    }
}

#[napi(object)]
pub struct Highlight {
    pub id: String,
    /// `highlight`, `underline`, `strikethrough` or `note`.
    pub kind: String,
    pub page: Option<u32>,
    pub rects: Vec<DocRect>,
    pub cfi: Option<String>,
    pub quote: String,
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

#[napi(object)]
pub struct TextRun {
    pub text: String,
    pub rects: Vec<DocRect>,
}

#[napi(object)]
pub struct DocHit {
    pub page: Option<u32>,
    pub href: Option<String>,
    pub rects: Vec<DocRect>,
    pub snippet: String,
}

#[napi(string_enum = "lowercase")]
pub enum FieldKind {
    Text,
    Checkbox,
    Radio,
}

#[napi(object)]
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

#[napi(object)]
pub struct EpubLocation {
    pub href: String,
    /// A Readium Locator as JSON, or a CFI.
    pub cfi: String,
    pub progression: f64,
}

#[napi(object)]
pub struct DocBookmark {
    pub id: String,
    pub page: Option<u32>,
    pub href: Option<String>,
    pub title: String,
    pub created_ms: i64,
}

/// A heading of the reader's own outline ("Your outline", DOC-04).
#[napi(object)]
pub struct OwnOutlineEntry {
    pub id: String,
    pub title: String,
    /// 1 to 6.
    pub level: u32,
    pub page: Option<u32>,
    pub href: Option<String>,
    pub created_ms: i64,
}

/// A page in reading order: a PDF page, or a page inserted after one.
#[napi(object)]
pub struct ReadingPage {
    /// The PDF page, from 0; null for an inserted page.
    pub pdf_page: Option<u32>,
    pub ink_page: Option<String>,
}

fn outline(o: doc::OutlineEntry) -> OutlineEntry {
    OutlineEntry {
        title: o.title,
        level: u32::from(o.level),
        page: o.page,
        href: o.href,
    }
}

#[napi]
impl InkLibrary {
    /// A PDF or EPUB by library path; the same object while it is open.
    #[napi]
    pub fn open_document(&self, path: String) -> Result<InkDocument> {
        let inner = self.inner.open_document(&path).map_err(to_js_error)?;
        Ok(InkDocument {
            lib: Arc::clone(&self.inner),
            inner,
        })
    }

    /// DOC-12, the core's HTML route: a text PDF in Inkstead Text, written
    /// without PDFium, so it works on HarmonyOS too. A full-page save the
    /// app printed with ArkWeb goes through `importFile` and
    /// `setDocumentMeta` instead.
    #[napi]
    pub fn import_web_page(
        &self,
        url: String,
        html: String,
        parent: String,
    ) -> Result<LibraryItem> {
        self.inner
            .import_web_page(&url, &html, &parent)
            .map(Into::into)
            .map_err(to_js_error)
    }

    /// DOC-11: a Word, Excel or PowerPoint file (also the 97-2003 formats)
    /// as a text PDF in Inkstead Text, written without PDFium. Throws a
    /// message with `office:` for files it cannot convert.
    #[napi]
    pub fn import_office(&self, path: String, parent: String) -> Result<LibraryItem> {
        self.inner
            .import_office(&path, &parent)
            .map(Into::into)
            .map_err(to_js_error)
    }

    /// Records `source-url`, `saved`, `author`, `published`,
    /// `source-original` or `conversion-method` in `File.pdf.md`.
    #[napi]
    pub fn set_document_meta(
        &self,
        path: String,
        keys: Vec<String>,
        values: Vec<String>,
    ) -> Result<()> {
        self.inner
            .set_document_meta_lists(&path, &keys, &values)
            .map_err(to_js_error)
    }

    /// An EPUB's cover image (PDF thumbnails need PDFium).
    #[napi]
    pub fn document_thumbnail(&self, path: String, max_px: u32) -> Result<Buffer> {
        self.inner
            .document_thumbnail(&path, max_px)
            .map(Into::into)
            .map_err(to_js_error)
    }

    /// Reader-view Markdown of a web page.
    #[napi]
    pub fn web_page_markdown(&self, url: String, html: String) -> String {
        doc::web::to_markdown(&doc::web::read_page(&html), &url)
    }
}

#[napi]
pub struct InkDocument {
    lib: Arc<core::Library>,
    pub(crate) inner: Arc<doc::Document>,
}

#[napi]
impl InkDocument {
    #[napi]
    pub fn kind(&self) -> DocKind {
        match self.inner.kind() {
            doc::DocKind::Pdf => DocKind::Pdf,
            doc::DocKind::Epub => DocKind::Epub,
        }
    }

    #[napi]
    pub fn path(&self) -> String {
        self.inner.path()
    }

    #[napi]
    pub fn title(&self) -> String {
        self.inner.title()
    }

    #[napi]
    pub fn page_count(&self) -> u32 {
        self.inner.page_count()
    }

    #[napi]
    pub fn page_size(&self, page: u32) -> Result<DocSize> {
        let (width, height) = self.inner.page_size(page).map_err(to_js_error)?;
        Ok(DocSize { width, height })
    }

    /// The visible page size from PDF Kit (needed for ink pages here).
    #[napi]
    pub fn set_page_size(&self, page: u32, width: f64, height: f64) {
        self.inner.set_page_size(page, width, height);
    }

    #[napi]
    pub fn is_rtl(&self) -> bool {
        self.inner.is_rtl()
    }

    #[napi]
    pub fn outline(&self) -> Result<Vec<OutlineEntry>> {
        Ok(self
            .inner
            .outline()
            .map_err(to_js_error)?
            .into_iter()
            .map(outline)
            .collect())
    }

    #[napi]
    pub fn page_text(&self, page: u32) -> Result<Vec<TextRun>> {
        Ok(self
            .inner
            .page_text(page)
            .map_err(to_js_error)?
            .into_iter()
            .map(|t| TextRun {
                text: t.text,
                rects: t.rects.into_iter().map(Into::into).collect(),
            })
            .collect())
    }

    #[napi]
    pub fn search(&self, query: String, limit: u32) -> Result<Vec<DocHit>> {
        Ok(self
            .inner
            .search(&query, limit)
            .map_err(to_js_error)?
            .into_iter()
            .map(|h| DocHit {
                page: h.page,
                href: h.href,
                rects: h.rects.into_iter().map(Into::into).collect(),
                snippet: h.snippet,
            })
            .collect())
    }

    #[napi]
    pub fn render_page(&self, page: u32, scale: f64) -> Result<Buffer> {
        self.inner
            .render_page(page, scale)
            .map(Into::into)
            .map_err(to_js_error)
    }

    #[napi]
    pub fn render_tile(&self, page: u32, scale: f64, rect: DocRect) -> Result<Buffer> {
        self.inner
            .render_tile(page, scale, rect.into())
            .map(Into::into)
            .map_err(to_js_error)
    }

    #[napi]
    pub fn open_ink_page(&self, page: u32) -> Result<InkPage> {
        let (book, id) = self.inner.ink_page(page).map_err(to_js_error)?;
        InkPage::for_document(id, book)
    }

    #[napi]
    pub fn margin(&self, page: u32) -> f64 {
        self.inner.margin(page)
    }

    #[napi]
    pub fn set_margin(&self, page: u32, width_pt: f64) -> Result<()> {
        self.inner.set_margin(page, width_pt).map_err(to_js_error)
    }

    #[napi]
    pub fn highlights(&self) -> Vec<Highlight> {
        self.inner
            .highlights()
            .into_iter()
            .map(Into::into)
            .collect()
    }

    #[napi]
    pub fn add_highlight(
        &self,
        page: Option<u32>,
        rects: Vec<DocRect>,
        cfi: Option<String>,
        quote: String,
        color: String,
        note: String,
    ) -> Result<Highlight> {
        self.add_annotation("highlight".into(), page, rects, cfi, quote, color, note)
    }

    /// `kind`: highlight, underline, strikethrough or note.
    #[napi]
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
    ) -> Result<Highlight> {
        let rects: Vec<doc::DocRect> = rects.into_iter().map(Into::into).collect();
        self.inner
            .add_highlight(
                core::docann::AnnKind::parse(&kind),
                page,
                &rects,
                cfi,
                quote,
                &color,
                note,
            )
            .map(Into::into)
            .map_err(to_js_error)
    }

    #[napi]
    pub fn update_highlight(&self, id: String, color: String, note: String) -> Result<()> {
        self.inner
            .update_highlight(&id, &color, &note)
            .map_err(to_js_error)
    }

    /// Turns a highlight into `underline` or `strikethrough`, or back to `highlight`.
    #[napi]
    pub fn set_highlight_kind(&self, id: String, kind: String) -> Result<()> {
        self.inner
            .set_highlight_kind(&id, core::docann::AnnKind::parse(&kind))
            .map_err(to_js_error)
    }

    #[napi]
    pub fn delete_highlight(&self, id: String) -> Result<()> {
        self.inner.delete_highlight(&id).map_err(to_js_error)
    }

    #[napi]
    pub fn form_fields(&self, page: u32) -> Result<Vec<FormField>> {
        Ok(self
            .inner
            .form_fields(page)
            .map_err(to_js_error)?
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

    /// Stored even without PDFium, so values from PDF Kit's form widgets
    /// sync and land in `File.pdf.ink/form.json`.
    #[napi]
    pub fn set_form_value(&self, field_id: String, value: String) -> Result<()> {
        self.inner
            .set_form_value(&field_id, &value)
            .map_err(to_js_error)
    }

    #[napi]
    pub fn export_pdf(&self, dest_path: String, flatten: bool) -> Result<()> {
        self.inner
            .export_pdf(Path::new(&dest_path), flatten)
            .map_err(to_js_error)
    }

    /// exportPdf with every option of the export sheet.
    #[napi]
    pub fn export_pdf_with(&self, dest_path: String, options: DocumentExportOptions) -> Result<()> {
        self.inner
            .export_pdf_with(Path::new(&dest_path), &options.into())
            .map_err(to_js_error)
    }

    #[napi]
    pub fn excerpt(
        &self,
        page: u32,
        rect: DocRect,
        png: Buffer,
        note_path: String,
    ) -> Result<String> {
        self.inner
            .excerpt(&self.lib, page, rect.into(), &png, &note_path)
            .map_err(to_js_error)
    }

    #[napi]
    pub fn page_label(&self, page: u32) -> String {
        self.inner.page_label(page)
    }

    #[napi]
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

    #[napi]
    pub fn add_bookmark(
        &self,
        page: Option<u32>,
        href: Option<String>,
        title: String,
    ) -> Result<String> {
        self.inner
            .add_bookmark(page, href, &title)
            .map_err(to_js_error)
    }

    #[napi]
    pub fn remove_bookmark(&self, id: String) -> Result<()> {
        self.inner.remove_bookmark(&id).map_err(to_js_error)
    }

    /// "Your outline": the reader's own headings, in page order.
    #[napi]
    pub fn own_outline(&self) -> Vec<OwnOutlineEntry> {
        self.inner
            .own_outline()
            .into_iter()
            .map(|e| OwnOutlineEntry {
                id: e.id,
                title: e.title,
                level: u32::from(e.level),
                page: e.page,
                href: e.href,
                created_ms: e.created_ms,
            })
            .collect()
    }

    /// Adds a heading of your own (`id` null) or changes one; returns its id.
    #[napi]
    pub fn set_own_outline_entry(
        &self,
        id: Option<String>,
        title: String,
        level: u32,
        page: Option<u32>,
        href: Option<String>,
    ) -> Result<String> {
        self.inner
            .set_own_outline_entry(id.as_deref(), &title, level.min(6) as u8, page, href)
            .map_err(to_js_error)
    }

    #[napi]
    pub fn remove_own_outline_entry(&self, id: String) -> Result<()> {
        self.inner
            .remove_own_outline_entry(&id)
            .map_err(to_js_error)
    }

    /// "Insert page after": a page of your own after PDF page `page`, with a
    /// built-in paper; returns its ink page id.
    #[napi]
    pub fn insert_page_after(&self, page: u32, paper: String) -> Result<String> {
        self.inner
            .insert_page_after(page, &paper)
            .map(|p| p.as_str().to_owned())
            .map_err(to_js_error)
    }

    /// PDF pages and inserted pages in reading order.
    #[napi]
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

    /// The ink of a page made by `insertPageAfter`, to write on it.
    #[napi]
    pub fn open_inserted_page(&self, ink_page: String) -> Result<InkPage> {
        let id = core::PageId::parse(&ink_page)
            .map_err(|e| to_js_error(core::Error::InvalidArgument(e.to_string())))?;
        let (book, id) = self.inner.inserted_ink_page(&id).map_err(to_js_error)?;
        InkPage::for_document(id, book)
    }

    #[napi]
    pub fn delete_inserted_page(&self, ink_page: String) -> Result<()> {
        let id = core::PageId::parse(&ink_page)
            .map_err(|e| to_js_error(core::Error::InvalidArgument(e.to_string())))?;
        self.inner.delete_inserted_page(&id).map_err(to_js_error)
    }

    #[napi]
    pub fn epub_position(&self) -> Option<EpubLocation> {
        self.inner.epub_position().map(|l| EpubLocation {
            href: l.href,
            cfi: l.cfi,
            progression: l.progression,
        })
    }

    #[napi]
    pub fn set_epub_position(&self, loc: EpubLocation) -> Result<()> {
        self.inner
            .set_epub_position(&doc::EpubLocation {
                href: loc.href,
                cfi: loc.cfi,
                progression: loc.progression,
            })
            .map_err(to_js_error)
    }

    #[napi]
    pub fn reading_page(&self) -> Option<u32> {
        self.inner.reading_page()
    }

    #[napi]
    pub fn set_reading_page(&self, page: u32) -> Result<()> {
        self.inner.set_reading_page(page).map_err(to_js_error)
    }

    #[napi]
    pub fn epub_toc(&self) -> Result<Vec<OutlineEntry>> {
        Ok(self
            .inner
            .epub_toc()
            .map_err(to_js_error)?
            .into_iter()
            .map(outline)
            .collect())
    }

    #[napi]
    pub fn epub_resource(&self, href: String) -> Result<Buffer> {
        self.inner
            .epub_resource(&href)
            .map(Into::into)
            .map_err(to_js_error)
    }

    #[napi]
    pub fn set_language(&self, lang: String) {
        self.inner.set_language(&lang);
    }

    #[napi]
    pub fn annotations_markdown(&self) -> String {
        self.inner.annotations_markdown()
    }

    #[napi]
    pub fn save(&self) -> Result<()> {
        self.inner.save().map_err(to_js_error)
    }

    #[napi]
    pub fn close(&self) -> Result<()> {
        self.inner.close().map_err(to_js_error)
    }
}

// DOC-16: a web page as a Markdown note, fetched by the core on a worker
// thread. Rejects with `no-readable-part…` (offer "Save as PDF") or
// `network:…` (keep the link with `queueWebPage`).

#[napi(object)]
pub struct WebNote {
    pub path: String,
    pub title: String,
    pub partial: bool,
    pub pictures: u32,
    pub missing_pictures: u32,
}

#[napi(object)]
pub struct PendingWebPage {
    pub url: String,
    pub parent: String,
}

fn web_note(n: doc::webnote::WebNote) -> WebNote {
    WebNote {
        path: n.path,
        title: n.title,
        partial: n.partial,
        pictures: n.pictures,
        missing_pictures: n.missing_pictures,
    }
}

pub struct WebNoteTask {
    lib: Arc<core::Library>,
    url: String,
    parent: String,
}

impl napi_ohos::Task for WebNoteTask {
    type Output = doc::webnote::WebNote;
    type JsValue = WebNote;

    fn compute(&mut self) -> Result<Self::Output> {
        let pictures = self.lib.web_pictures();
        self.lib
            .save_web_note(
                &self.url,
                &self.parent,
                pictures,
                &doc::webnote::HttpFetcher,
            )
            .map_err(to_js_error)
    }

    fn resolve(&mut self, _env: napi_ohos::Env, output: Self::Output) -> Result<Self::JsValue> {
        Ok(web_note(output))
    }
}

pub struct WebRefreshTask {
    lib: Arc<core::Library>,
    path: String,
}

impl napi_ohos::Task for WebRefreshTask {
    type Output = String;
    type JsValue = String;

    fn compute(&mut self) -> Result<Self::Output> {
        let pictures = self.lib.web_pictures();
        self.lib
            .refresh_web_note(&self.path, pictures, &doc::webnote::HttpFetcher)
            .map_err(to_js_error)
    }

    fn resolve(&mut self, _env: napi_ohos::Env, output: Self::Output) -> Result<Self::JsValue> {
        Ok(output)
    }
}

pub struct WebPendingTask {
    lib: Arc<core::Library>,
}

impl napi_ohos::Task for WebPendingTask {
    type Output = Vec<doc::webnote::WebNote>;
    type JsValue = Vec<WebNote>;

    fn compute(&mut self) -> Result<Self::Output> {
        let pictures = self.lib.web_pictures();
        Ok(self
            .lib
            .save_pending_web_pages(pictures, &doc::webnote::HttpFetcher)
            .map_err(to_js_error)?
            .into_iter()
            .filter_map(|r| r.ok())
            .collect())
    }

    fn resolve(&mut self, _env: napi_ohos::Env, output: Self::Output) -> Result<Self::JsValue> {
        Ok(output.into_iter().map(web_note).collect())
    }
}

/// "Update the note" (DOC-16): the note with only the changed paragraphs
/// updated. Compare, then `InkNote.setTextInParts(text)` (one undo step).
#[napi(object)]
pub struct WebRefresh {
    pub text: String,
    pub changed: u32,
    pub added: u32,
    pub kept: u32,
    /// Unmarked paragraphs the page dropped: removed.
    pub removed: u32,
    pub unplaced_highlights: u32,
    /// "N paragraphs differ": changed + added + removed.
    pub paragraphs_differ: u32,
    /// What changed per paragraph, in the note's order ("− old / + new"); at
    /// most 100, the counts are complete.
    pub changes: Vec<ParagraphChange>,
}

#[napi(string_enum = "lowercase")]
pub enum ParagraphChangeKind {
    Changed,
    Added,
    Removed,
}

#[napi(object)]
pub struct ParagraphChange {
    pub kind: ParagraphChangeKind,
    /// The note's paragraph before (changed, removed).
    pub old: Option<String>,
    /// The page's paragraph now, highlights carried over (changed, added).
    pub new: Option<String>,
}

fn paragraph_change(c: doc::webmerge::ParagraphChange) -> ParagraphChange {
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

pub struct WebMergeTask {
    lib: Arc<core::Library>,
    path: String,
}

impl napi_ohos::Task for WebMergeTask {
    type Output = doc::webmerge::WebRefresh;
    type JsValue = WebRefresh;

    fn compute(&mut self) -> Result<Self::Output> {
        let pictures = self.lib.web_pictures();
        self.lib
            .merge_web_note(&self.path, pictures, &doc::webnote::HttpFetcher)
            .map_err(to_js_error)
    }

    fn resolve(&mut self, _env: napi_ohos::Env, r: Self::Output) -> Result<Self::JsValue> {
        Ok(WebRefresh {
            paragraphs_differ: r.paragraphs_differ(),
            text: r.text,
            changed: r.changed,
            added: r.added,
            kept: r.kept,
            removed: r.removed,
            unplaced_highlights: r.unplaced_highlights,
            changes: r.changes.into_iter().map(paragraph_change).collect(),
        })
    }
}

#[napi]
impl InkLibrary {
    #[napi(ts_return_type = "Promise<WebNote>")]
    pub fn save_web_note(
        &self,
        url: String,
        parent: String,
    ) -> napi_ohos::bindgen_prelude::AsyncTask<WebNoteTask> {
        napi_ohos::bindgen_prelude::AsyncTask::new(WebNoteTask {
            lib: Arc::clone(&self.inner),
            url,
            parent,
        })
    }

    /// The note's new text, to compare before replacing it.
    #[napi(ts_return_type = "Promise<string>")]
    pub fn refresh_web_note(
        &self,
        path: String,
    ) -> napi_ohos::bindgen_prelude::AsyncTask<WebRefreshTask> {
        napi_ohos::bindgen_prelude::AsyncTask::new(WebRefreshTask {
            lib: Arc::clone(&self.inner),
            path,
        })
    }

    /// "Update the note": only the paragraphs the page changed, merged in.
    /// The note is not changed here.
    #[napi(ts_return_type = "Promise<WebRefresh>")]
    pub fn merge_web_note(
        &self,
        path: String,
    ) -> napi_ohos::bindgen_prelude::AsyncTask<WebMergeTask> {
        napi_ohos::bindgen_prelude::AsyncTask::new(WebMergeTask {
            lib: Arc::clone(&self.inner),
            path,
        })
    }

    #[napi]
    pub fn queue_web_page(&self, url: String, parent: String) -> Result<()> {
        self.inner
            .queue_web_page(&url, &parent)
            .map_err(to_js_error)
    }

    #[napi]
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

    /// Back online: saves the waiting links as notes; resolves to the notes made. Links that
    /// still fail for the network stay; links that fail otherwise are dropped.
    #[napi(ts_return_type = "Promise<WebNote[]>")]
    pub fn save_pending_web_pages(&self) -> napi_ohos::bindgen_prelude::AsyncTask<WebPendingTask> {
        napi_ohos::bindgen_prelude::AsyncTask::new(WebPendingTask {
            lib: Arc::clone(&self.inner),
        })
    }

    #[napi]
    pub fn web_pictures(&self) -> bool {
        self.inner.web_pictures()
    }

    #[napi]
    pub fn set_web_pictures(&self, on: bool) -> Result<()> {
        self.inner.set_web_pictures(on).map_err(to_js_error)
    }
}
