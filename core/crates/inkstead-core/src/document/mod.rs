// SPDX-License-Identifier: GPL-3.0-or-later

//! Documents in the library (M3): a PDF or EPUB file with its companions.
//!
//! - `File.pdf.ink/` is a notebook whose pages belong to the PDF's pages
//!   (DOC-02, Q-DOC-1). Its id is `b-doc-<item ULID>` and page N (from 1)
//!   is `p-doc-<item ULID>-NNNNN`, so every device names them the same.
//!   It also holds `form.json` (DOC-15).
//! - `File.pdf.md` / `Book.epub.md` mirror the annotation document
//!   `ann:<item id>` (DOC-07, see [`crate::docann`]).
//!
//! The companions follow the file when it is renamed or moved, and are not
//! listed as items of their own.

pub mod office;
mod versions;
pub mod web;
pub mod webmerge;
pub mod webnote;

use std::collections::{BTreeMap, HashMap};
use std::fs;
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex, MutexGuard, OnceLock, Weak};

use serde_json::{Value, json};
use sha2::{Digest, Sha256};

use crate::cache::Cache;
use crate::crdt::log::CrdtLog;
use crate::doc::notebook::{BOOK_FILE, Notebook};
use crate::docann::markdown::{self, RenderContext};
use crate::docann::{
    AnnDoc, AnnKind, Annotation, Excerpt, LocatorInfo, ReaderPos, ann_doc_id, locator_info,
    new_short_id,
};
use crate::epub::Epub;
use crate::error::{Error, IoContext, Result};
use crate::ids::{ItemId, NotebookId, PageId};
use crate::library::Library;
use crate::paths;
use crate::pdf::PdfFile;
use crate::tree::LibraryItem;
use crate::util::{now_ms, safe_file_stem, to_pretty_json, write_if_changed};

/// Reading position and progress go into the Markdown file at most this
/// often (Q-DOC-8), and always on close.
const POSITION_INTERVAL_MS: i64 = 5 * 60 * 1000;

/// How much text around a highlight is kept as its quote anchor.
const CONTEXT_CHARS: usize = 32;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum DocKind {
    Pdf,
    Epub,
}

impl DocKind {
    fn of(path: &str) -> Option<DocKind> {
        let lower = path.to_lowercase();
        if lower.ends_with(".pdf") {
            Some(DocKind::Pdf)
        } else if lower.ends_with(".epub") {
            Some(DocKind::Epub)
        } else {
            None
        }
    }

    fn as_str(self) -> &'static str {
        match self {
            DocKind::Pdf => "pdf",
            DocKind::Epub => "epub",
        }
    }
}

/// A rectangle in PDF points, origin at the top left of the visible page.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct DocRect {
    pub x: f64,
    pub y: f64,
    pub width: f64,
    pub height: f64,
}

impl DocRect {
    fn from_box(b: [f64; 4]) -> DocRect {
        DocRect {
            x: b[0],
            y: b[1],
            width: b[2] - b[0],
            height: b[3] - b[1],
        }
    }

    fn to_box(self) -> [f64; 4] {
        [self.x, self.y, self.x + self.width, self.y + self.height]
    }

    fn to_quad(self) -> [f64; 8] {
        let [x0, y0, x1, y1] = self.to_box();
        [x0, y0, x1, y0, x0, y1, x1, y1]
    }

    fn from_quad(q: &[f64; 8]) -> DocRect {
        let xs = [q[0], q[2], q[4], q[6]];
        let ys = [q[1], q[3], q[5], q[7]];
        let min = |v: [f64; 4]| v.iter().copied().fold(f64::INFINITY, f64::min);
        let max = |v: [f64; 4]| v.iter().copied().fold(f64::NEG_INFINITY, f64::max);
        DocRect::from_box([min(xs), min(ys), max(xs), max(ys)])
    }

    fn is_valid(self) -> bool {
        [self.x, self.y, self.width, self.height]
            .iter()
            .all(|v| v.is_finite())
            && self.width > 0.0
            && self.height > 0.0
    }
}

/// What an export does with the extra margins (DOC-05).
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum MarginExport {
    /// The page grows by its margin.
    #[default]
    Keep,
    /// The page with its margin is scaled into the page's own size.
    Fit,
    /// No margin, and none of the ink that is only in it. Ink that crosses
    /// the edge stays, cut off where the page ends.
    LeaveOut,
}

/// What a PDF document's export takes (DOC-06).
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct DocumentExportOptions {
    /// PDF pages from 0, in this order; empty for all of them. With some of
    /// the pages, or in another order, the export is a new PDF: it has no
    /// outline, and its form fields can't be filled in.
    pub pages: Vec<u32>,
    /// Highlights, underlines, strikethroughs and their notes.
    pub highlights: bool,
    /// The ink written on the PDF's pages.
    pub ink: bool,
    /// The pages inserted in Inkstead, with everything on them, each after
    /// the PDF page it was inserted behind.
    pub inserted_pages: bool,
    /// The notes again at the end, each with its page and the highlighted
    /// text. Adds nothing when the chosen pages have no notes.
    pub notes_appendix: bool,
    pub margins: MarginExport,
    /// The recognized words as invisible text on the pages that have no
    /// text of their own, and on the inserted pages.
    pub searchable_text: bool,
    /// Drawn into the pages, or as annotations that other apps can edit.
    pub flatten: bool,
}

impl Default for DocumentExportOptions {
    fn default() -> Self {
        DocumentExportOptions {
            pages: Vec::new(),
            highlights: true,
            ink: true,
            inserted_pages: true,
            notes_appendix: false,
            margins: MarginExport::Keep,
            searchable_text: false,
            flatten: false,
        }
    }
}

/// A page in reading order (see [`Document::reading_order`]).
#[derive(Clone, Debug, PartialEq)]
pub struct ReadingPage {
    /// The PDF page, from 0; `None` for a page inserted between them.
    pub pdf_page: Option<u32>,
    /// Its ink page, when it has one.
    pub ink_page: Option<PageId>,
}

#[derive(Clone, Debug, PartialEq)]
pub struct OutlineEntry {
    pub title: String,
    pub level: u8,
    pub page: Option<u32>,
    pub href: Option<String>,
}

/// One line of text in reading order, with one rectangle per character
/// (Unicode scalar value) of `text`.
#[derive(Clone, Debug, PartialEq)]
pub struct TextRun {
    pub text: String,
    pub rects: Vec<DocRect>,
}

/// A search hit. The match in `snippet` sits between U+0002 and U+0003.
#[derive(Clone, Debug, PartialEq)]
pub struct DocHit {
    pub page: Option<u32>,
    pub href: Option<String>,
    pub rects: Vec<DocRect>,
    pub snippet: String,
}

/// A highlight, underline, strikethrough or note (DOC-03, DOC-09).
#[derive(Clone, Debug, PartialEq)]
pub struct Highlight {
    pub id: String,
    pub kind: AnnKind,
    pub page: Option<u32>,
    pub rects: Vec<DocRect>,
    pub cfi: Option<String>,
    pub quote: String,
    /// `#RRGGBBAA`.
    pub color: String,
    pub note: String,
    pub created_ms: i64,
}

impl From<&Annotation> for Highlight {
    fn from(a: &Annotation) -> Highlight {
        Highlight {
            id: a.id.clone(),
            kind: a.kind,
            page: a.page,
            rects: a.quads.iter().map(DocRect::from_quad).collect(),
            cfi: a.locator.clone().or_else(|| a.cfi.clone()),
            quote: a.text.clone(),
            color: a.color.clone(),
            note: a.note.clone(),
            created_ms: a.created_ms,
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum FieldKind {
    Text,
    Checkbox,
    Radio,
}

/// A form field widget (DOC-15). For a radio button `id` is
/// `<name>#<export value>`, for other fields the name.
#[derive(Clone, Debug, PartialEq)]
pub struct FormField {
    pub id: String,
    pub name: String,
    pub kind: FieldKind,
    pub page: u32,
    pub rect: DocRect,
    /// Text, `true`/`false` for a checkbox, the chosen export value of the
    /// group for a radio button.
    pub value: String,
    /// For a radio button: the export values of its group on this page.
    pub options: Vec<String>,
    pub read_only: bool,
}

/// An EPUB reading position.
#[derive(Clone, Debug, PartialEq)]
pub struct EpubLocation {
    pub href: String,
    pub cfi: String,
    /// 0 to 1 in the whole book.
    pub progression: f64,
}

enum Source {
    Pdf(PdfFile),
    Epub(Box<Epub>),
}

#[derive(Default)]
struct MdState {
    /// The Markdown file as the core last wrote or read it: the base that
    /// an edit made elsewhere is compared with.
    last_text: Option<String>,
    last_position_ms: i64,
}

/// How the Markdown file on disk relates to what the core last wrote.
enum Recorded {
    /// It is that file.
    Same,
    /// It changed since; this is what the core wrote.
    Base(String),
    /// Nothing is remembered (written by an older build, or the cache was
    /// rebuilt).
    Unknown,
}

/// An open PDF or EPUB.
pub struct Document {
    kind: DocKind,
    item: ItemId,
    root: PathBuf,
    log: Arc<CrdtLog>,
    /// Remembers the Markdown file the core wrote, across opens.
    cache: Arc<Cache>,
    device: String,
    rel: Mutex<String>,
    source: Source,
    ann: Mutex<AnnDoc>,
    ink: Mutex<Option<Arc<Mutex<Notebook>>>>,
    sha256: OnceLock<String>,
    rtl: OnceLock<bool>,
    /// Page sizes given by the app, for builds without PDFium.
    sizes: Mutex<HashMap<u32, (f64, f64)>>,
    chapters: Vec<(String, String)>,
    md: Mutex<MdState>,
    lang: Mutex<String>,
    /// Version history of the annotations and the ink (ORG-12).
    history: Arc<crate::history::History>,
}

impl std::fmt::Debug for Document {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(f, "Document({})", lock(&self.rel))
    }
}

fn lock<T>(m: &Mutex<T>) -> MutexGuard<'_, T> {
    m.lock().unwrap_or_else(|e| e.into_inner())
}

/// Open documents by item id, so updates from other devices reach them.
fn registry() -> &'static Mutex<HashMap<String, Weak<Document>>> {
    static OPEN: OnceLock<Mutex<HashMap<String, Weak<Document>>>> = OnceLock::new();
    OPEN.get_or_init(|| Mutex::new(HashMap::new()))
}

/// Registry key: libraries are told apart by their root folder.
fn reg_key(root: &Path, item: &ItemId) -> String {
    format!("{}\u{0}{item}", root.display())
}

fn ulid_of(item: &ItemId) -> &str {
    item.as_str().strip_prefix("i-").unwrap_or(item.as_str())
}

/// The id of a document's ink notebook.
pub fn ink_notebook_id(item: &ItemId) -> NotebookId {
    NotebookId::parse(&format!("b-doc-{}", ulid_of(item))).expect("valid id")
}

/// The id of the ink page for PDF page `page` (from 0).
pub fn ink_page_id(item: &ItemId, page: u32) -> PageId {
    PageId::parse(&format!("p-doc-{}-{:05}", ulid_of(item), page + 1)).expect("valid id")
}

/// The fractional order key of PDF page `page`: `c` and three base-62
/// digits, so PDF pages sort in order and pages can be inserted between.
/// Every run of whitespace (newlines included) as one space.
fn one_line(s: &str) -> String {
    let mut out = String::with_capacity(s.len());
    for c in s.chars() {
        if !c.is_whitespace() {
            out.push(c);
        } else if !out.ends_with(' ') {
            out.push(' ');
        }
    }
    out
}

pub(crate) fn page_order(page: u32) -> String {
    const DIGITS: &[u8; 62] = b"0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz";
    let n = page.min(62 * 62 * 62 - 1) as usize;
    let mut s = String::from("c");
    for i in [n / 3844, (n / 62) % 62, n % 62] {
        s.push(DIGITS[i] as char);
    }
    s
}

/// The PDF page (from 0) of a companion ink page, from its id.
fn page_of_ink_id(id: &str) -> Option<u32> {
    if !id.starts_with("p-doc-") {
        return None;
    }
    id.rsplit('-').next()?.parse::<u32>().ok()?.checked_sub(1)
}

pub(crate) fn companion(abs: &Path, suffix: &str) -> PathBuf {
    let mut name = abs.file_name().unwrap_or_default().to_os_string();
    name.push(suffix);
    abs.with_file_name(name)
}

/// Stores a file the core wrote inside the library and tells the sync
/// layer about it.
fn write_lib_file(log: &CrdtLog, path: &Path, bytes: &[u8]) -> Result<bool> {
    let changed = write_if_changed(path, bytes)?;
    if changed {
        log.wrote_file(path, bytes);
    }
    Ok(changed)
}

impl Library {
    /// Opens a PDF or EPUB by item path. Opening it again while it is open
    /// returns the same document.
    pub fn open_document(&self, path: &str) -> Result<Arc<Document>> {
        let rel = paths::normalize(path)?;
        let kind = DocKind::of(&rel)
            .ok_or_else(|| Error::InvalidArgument(format!("{path:?} is not a PDF or EPUB")))?;
        let item = self
            .item_id(&rel)
            .ok_or_else(|| Error::NotFound(format!("document {rel}")))?;
        if let Some(doc) = lock(registry())
            .get(&reg_key(self.root(), &item))
            .and_then(Weak::upgrade)
        {
            return Ok(doc);
        }
        let abs = paths::fs_path(self.root(), &rel);
        let source = match kind {
            DocKind::Pdf => Source::Pdf(PdfFile::open(&abs)?),
            DocKind::Epub => Source::Epub(Box::new(Epub::open(&abs)?)),
        };
        let chapters = match &source {
            Source::Epub(e) => {
                let toc = e.toc();
                e.spine
                    .iter()
                    .map(|s| (s.href.clone(), e.chapter_title(&s.href, &toc)))
                    .collect()
            }
            Source::Pdf(_) => Vec::new(),
        };
        let ann = AnnDoc::load(self.log(), ann_doc_id(&item))?;
        let lang = self
            .setting("language")
            .ok()
            .flatten()
            .map(|v| serde_json::from_str::<String>(&v).unwrap_or(v))
            .unwrap_or_else(|| "en".to_owned());
        let doc = Arc::new(Document {
            kind,
            item: item.clone(),
            root: self.root().to_path_buf(),
            log: Arc::clone(self.log()),
            cache: Arc::clone(&self.cache),
            device: self.device_id().to_string(),
            rel: Mutex::new(rel),
            source,
            ann: Mutex::new(ann),
            ink: Mutex::new(None),
            sha256: OnceLock::new(),
            rtl: OnceLock::new(),
            sizes: Mutex::new(HashMap::new()),
            chapters,
            md: Mutex::new(MdState::default()),
            lang: Mutex::new(lang),
            history: Arc::clone(&self.history),
        });
        // Take in edits made to the Markdown file while it was closed.
        doc.read_markdown()?;
        doc.versions_opened();
        lock(registry()).insert(reg_key(self.root(), &item), Arc::downgrade(&doc));
        Ok(doc)
    }

    /// A PNG of a PDF's first page, at most `max_px` on the long side, or
    /// an EPUB's cover image as stored in the book (PNG or JPEG).
    pub fn document_thumbnail(&self, path: &str, max_px: u32) -> Result<Vec<u8>> {
        let rel = paths::normalize(path)?;
        let abs = paths::fs_path(self.root(), &rel);
        match DocKind::of(&rel) {
            Some(DocKind::Pdf) => {
                let pdf = PdfFile::open(&abs)?;
                let (w, h) = pdf.page_size(0)?;
                let scale = f64::from(max_px.max(16)) / w.max(h).max(1.0);
                pdf.render(0, scale, None)
            }
            Some(DocKind::Epub) => Epub::open(&abs)?
                .cover()
                .ok_or_else(|| Error::NotFound(format!("cover of {rel}"))),
            None => Err(Error::InvalidArgument(format!(
                "{path:?} is not a PDF or EPUB"
            ))),
        }
    }

    /// Saves a web page as a PDF in `parent` (DOC-12, the core route): the
    /// reader view of `html` laid out as text, with `source-url`, `saved`
    /// and, when found, `author` and `published` in `Title.pdf.md`.
    pub fn import_web_page(&self, url: &str, html: &str, parent: &str) -> Result<LibraryItem> {
        let page = web::read_page(html);
        if page.blocks.is_empty() {
            return Err(Error::InvalidArgument(
                "the page has no readable text".into(),
            ));
        }
        let title = if page.title.trim().is_empty() {
            url.to_owned()
        } else {
            page.title.clone()
        };
        let bytes = crate::pdf::text_pdf(&title, &page.blocks)?;
        let name = format!("{}.pdf", safe_file_stem(&title));
        let item = self.import_bytes(&name, &bytes, parent)?;
        let mut meta = vec![
            ("source-url", url.to_owned()),
            ("saved", crate::util::rfc3339_utc(now_ms())),
        ];
        if let Some(a) = page.author.clone() {
            meta.push(("author", a));
        }
        if let Some(p) = page.published.clone() {
            meta.push(("published", p));
        }
        self.set_document_meta(&item.path, &meta)?;
        Ok(item)
    }

    /// Converts an Office file to a PDF in `parent` (DOC-11, the core route
    /// for Android and HarmonyOS): its text laid out in Inkstead Text, with
    /// `source-original` and `conversion-method: inkstead-text` in
    /// `Name.pdf.md`. The original is not copied; the apps keep it next to
    /// the PDF. Files that cannot be converted fail with one of the
    /// [`office`] messages.
    pub fn import_office(&self, source: &str, parent: &str) -> Result<LibraryItem> {
        let path = Path::new(source);
        let size = fs::metadata(path).at(path)?.len();
        if size > office::MAX_FILE {
            return Err(office::err(office::NOT_SUPPORTED));
        }
        let bytes = fs::read(path).at(path)?;
        let text = office::read_office(&bytes)?;
        let original = path
            .file_name()
            .map(|n| n.to_string_lossy().into_owned())
            .unwrap_or_default();
        let stem = path
            .file_stem()
            .map(|n| n.to_string_lossy().into_owned())
            .unwrap_or_default();
        let title = text.title.clone().unwrap_or_else(|| stem.clone());
        let pdf = crate::pdf::blocks_pdf(&title, &text.blocks)?;
        let name = format!("{}.pdf", safe_file_stem(&stem));
        let item = self.import_bytes(&name, &pdf, parent)?;
        self.set_document_meta(
            &item.path,
            &[
                ("source-original", original),
                ("conversion-method", "inkstead-text".to_owned()),
            ],
        )?;
        Ok(item)
    }

    /// Records where a PDF came from after the app made it itself (web view
    /// print, Office conversion), with keys from
    /// [`markdown::IMPORT_KEYS`]. Writes `File.pdf.md`.
    pub fn set_document_meta(&self, path: &str, meta: &[(&str, String)]) -> Result<()> {
        let doc = self.open_document(path)?;
        {
            let ann = lock(&doc.ann);
            ann.init(doc.kind.as_str(), now_ms());
            for (k, v) in meta {
                if markdown::IMPORT_KEYS.contains(k) {
                    ann.set_meta_str(k, Some(v));
                }
            }
        }
        doc.changed()
    }

    /// [`Library::set_document_meta`] with the keys and values as two
    /// lists of the same length (the shape the bindings pass).
    pub fn set_document_meta_lists(
        &self,
        path: &str,
        keys: &[String],
        values: &[String],
    ) -> Result<()> {
        if keys.len() != values.len() {
            return Err(Error::InvalidArgument(format!(
                "{} keys but {} values",
                keys.len(),
                values.len()
            )));
        }
        let meta: Vec<(&str, String)> = keys
            .iter()
            .map(String::as_str)
            .zip(values.iter().cloned())
            .collect();
        self.set_document_meta(path, &meta)
    }

    /// Writes bytes as a new file in `parent` through the normal import.
    pub(crate) fn import_bytes(
        &self,
        name: &str,
        bytes: &[u8],
        parent: &str,
    ) -> Result<LibraryItem> {
        let dir = std::env::temp_dir().join(format!("inkstead-import-{}", ulid::Ulid::generate()));
        fs::create_dir_all(&dir).at(&dir)?;
        let tmp = dir.join(name);
        let result = fs::write(&tmp, bytes)
            .at(&tmp)
            .and_then(|()| self.import_file(&tmp.to_string_lossy(), parent));
        let _ = fs::remove_dir_all(&dir);
        result
    }
}

impl Document {
    fn pdf(&self) -> Result<&PdfFile> {
        match &self.source {
            Source::Pdf(p) => Ok(p),
            Source::Epub(_) => Err(Error::InvalidArgument("not a PDF".into())),
        }
    }

    fn epub(&self) -> Result<&Epub> {
        match &self.source {
            Source::Epub(e) => Ok(e),
            Source::Pdf(_) => Err(Error::InvalidArgument("not an EPUB".into())),
        }
    }

    fn abs(&self) -> PathBuf {
        paths::fs_path(&self.root, &lock(&self.rel))
    }

    pub fn kind(&self) -> DocKind {
        self.kind
    }

    /// The item path.
    pub fn path(&self) -> String {
        lock(&self.rel).clone()
    }

    /// The document's own title, or its file name without the extension.
    pub fn title(&self) -> String {
        let t = match &self.source {
            Source::Pdf(p) => p.title(),
            Source::Epub(e) => e.title.clone(),
        };
        if !t.trim().is_empty() {
            return t.trim().to_owned();
        }
        let rel = lock(&self.rel);
        paths::split_ext(paths::name(&rel)).0.to_owned()
    }

    /// Pages of a PDF; for an EPUB the number of positions (1,024
    /// characters each, as Readium counts them).
    pub fn page_count(&self) -> u32 {
        match &self.source {
            Source::Pdf(p) => p.page_count(),
            Source::Epub(e) => e.positions().1 as u32,
        }
    }

    /// Visible page size in points (after `/Rotate`).
    pub fn page_size(&self, page: u32) -> Result<(f64, f64)> {
        match self.pdf()?.page_size(page) {
            Ok(size) => Ok(size),
            Err(e) => lock(&self.sizes).get(&page).copied().ok_or(e),
        }
    }

    /// Tells the core a page's visible size when it reads PDFs without
    /// PDFium (HarmonyOS, where PDF Kit shows the pages). Ignored when the
    /// core can read the page itself.
    pub fn set_page_size(&self, page: u32, width: f64, height: f64) {
        if width > 0.0 && height > 0.0 {
            lock(&self.sizes).insert(page, (width, height));
        }
    }

    /// Right to left: the PDF says so (`/Direction /R2L`), or most letters
    /// on its first page are Arabic or Hebrew; for an EPUB the spine's
    /// direction or language.
    pub fn is_rtl(&self) -> bool {
        match &self.source {
            Source::Pdf(p) => *self.rtl.get_or_init(|| {
                p.is_rtl()
                    || p.lines(0).is_ok_and(|lines| {
                        let (mut rtl, mut all) = (0usize, 0usize);
                        for c in lines.iter().flat_map(|l| l.text.chars()) {
                            if c.is_alphabetic() {
                                all += 1;
                                if matches!(c as u32, 0x0590..=0x08FF | 0xFB1D..=0xFDFF | 0xFE70..=0xFEFF) {
                                    rtl += 1;
                                }
                            }
                        }
                        all > 0 && rtl * 2 > all
                    })
            }),
            Source::Epub(e) => e.rtl,
        }
    }

    /// The PDF outline or the EPUB table of contents.
    pub fn outline(&self) -> Result<Vec<OutlineEntry>> {
        match &self.source {
            Source::Pdf(p) => Ok(p
                .outline()?
                .into_iter()
                .map(|o| OutlineEntry {
                    title: o.title,
                    level: o.level,
                    page: o.page,
                    href: None,
                })
                .collect()),
            Source::Epub(_) => self.epub_toc(),
        }
    }

    pub fn epub_toc(&self) -> Result<Vec<OutlineEntry>> {
        Ok(self
            .epub()?
            .toc()
            .into_iter()
            .map(|t| OutlineEntry {
                title: t.title,
                level: t.level,
                page: None,
                href: Some(t.href),
            })
            .collect())
    }

    /// A file inside the EPUB, by its path from the zip root (every EPUB
    /// href in this API is one).
    pub fn epub_resource(&self, href: &str) -> Result<Vec<u8>> {
        self.epub()?.resource(href)
    }

    /// May text be copied out of the document (Q-DOC-6)?
    pub fn can_copy(&self) -> bool {
        match &self.source {
            Source::Pdf(p) => p.permissions().copy,
            Source::Epub(_) => true,
        }
    }

    /// The text of a PDF page, line by line. Empty when the PDF does not
    /// allow copying text.
    pub fn page_text(&self, page: u32) -> Result<Vec<TextRun>> {
        let pdf = self.pdf()?;
        if !pdf.permissions().copy {
            return Ok(Vec::new());
        }
        Ok(pdf
            .lines(page)?
            .into_iter()
            .map(|l| TextRun {
                text: l.text,
                rects: l.boxes.into_iter().map(DocRect::from_box).collect(),
            })
            .collect())
    }

    /// Searches the whole document (case and diacritics folded).
    pub fn search(&self, query: &str, limit: u32) -> Result<Vec<DocHit>> {
        let limit = limit.max(1) as usize;
        match &self.source {
            Source::Pdf(p) => Ok(p
                .search(query, limit)?
                .into_iter()
                .map(|h| DocHit {
                    page: Some(h.page),
                    href: None,
                    rects: h.rects.into_iter().map(DocRect::from_box).collect(),
                    snippet: h.snippet,
                })
                .collect()),
            Source::Epub(e) => Ok(e
                .search(query, limit)
                .into_iter()
                .map(|h| DocHit {
                    page: None,
                    href: Some(h.href),
                    rects: Vec::new(),
                    snippet: h.snippet,
                })
                .collect()),
        }
    }

    /// A PNG of a whole page at `scale` pixels per point.
    pub fn render_page(&self, page: u32, scale: f64) -> Result<Vec<u8>> {
        self.pdf()?.render(page, scale, None)
    }

    /// A PNG of part of a page (a tile), `rect` in points.
    pub fn render_tile(&self, page: u32, scale: f64, rect: DocRect) -> Result<Vec<u8>> {
        if !rect.is_valid() {
            return Err(Error::InvalidArgument("the tile is empty".into()));
        }
        self.pdf()?.render(page, scale, Some(rect.to_box()))
    }

    /// The printed page label of a PDF page ("iv", "12"), or the page
    /// number from 1 when the PDF has none.
    pub fn page_label(&self, page: u32) -> String {
        match &self.source {
            Source::Pdf(p) => {
                let label = p.page_label(page);
                if label.trim().is_empty() {
                    (page + 1).to_string()
                } else {
                    label
                }
            }
            Source::Epub(_) => (page + 1).to_string(),
        }
    }

    // --- Bookmarks (DOC-04) ---

    pub fn bookmarks(&self) -> Vec<crate::docann::Bookmark> {
        lock(&self.ann).bookmarks()
    }

    /// Adds a bookmark at a PDF page or an EPUB href. Returns its id.
    pub fn add_bookmark(
        &self,
        page: Option<u32>,
        href: Option<String>,
        title: &str,
    ) -> Result<String> {
        let id = new_short_id('b');
        {
            let ann = lock(&self.ann);
            ann.init(self.kind.as_str(), now_ms());
            ann.set_bookmark(&crate::docann::Bookmark {
                id: id.clone(),
                page,
                href,
                title: title.to_owned(),
                created_ms: now_ms(),
            });
        }
        self.changed()?;
        Ok(id)
    }

    pub fn remove_bookmark(&self, id: &str) -> Result<()> {
        if !lock(&self.ann).remove_bookmark(id) {
            return Err(Error::NotFound(format!("bookmark {id}")));
        }
        self.changed()
    }

    // --- Your outline (DOC-04) ---

    /// The reader's own outline ("Your outline"), in page order.
    pub fn own_outline(&self) -> Vec<crate::docann::OwnOutlineEntry> {
        lock(&self.ann).own_outline()
    }

    /// Adds a heading of the reader's own outline at a PDF page or an EPUB
    /// href, or renames and moves the one with `id`. Returns its id.
    pub fn set_own_outline_entry(
        &self,
        id: Option<&str>,
        title: &str,
        level: u8,
        page: Option<u32>,
        href: Option<String>,
    ) -> Result<String> {
        let title = title.trim();
        if title.is_empty() {
            return Err(Error::InvalidArgument("a heading needs a title".into()));
        }
        let ann = lock(&self.ann);
        let existing = id.and_then(|id| ann.own_outline().into_iter().find(|e| e.id == id));
        if id.is_some() && existing.is_none() {
            return Err(Error::NotFound(format!(
                "outline entry {}",
                id.unwrap_or_default()
            )));
        }
        let entry = crate::docann::OwnOutlineEntry {
            id: existing
                .as_ref()
                .map_or_else(|| new_short_id('o'), |e| e.id.clone()),
            title: title.to_owned(),
            level: level.clamp(1, 6),
            page,
            href,
            created_ms: existing.as_ref().map_or_else(now_ms, |e| e.created_ms),
        };
        ann.init(self.kind.as_str(), now_ms());
        ann.set_outline_entry(&entry);
        drop(ann);
        self.changed()?;
        Ok(entry.id)
    }

    pub fn remove_own_outline_entry(&self, id: &str) -> Result<()> {
        if !lock(&self.ann).remove_outline_entry(id) {
            return Err(Error::NotFound(format!("outline entry {id}")));
        }
        self.changed()
    }

    // --- Ink (DOC-02) and margins (DOC-05) ---

    /// The companion notebook `File.pdf.ink/`, created on first use.
    pub fn ink_notebook(&self) -> Result<Arc<Mutex<Notebook>>> {
        let mut slot = lock(&self.ink);
        if let Some(book) = slot.as_ref() {
            return Ok(Arc::clone(book));
        }
        let dir = companion(&self.abs(), ".ink");
        let title = self.title();
        let mut book = Notebook::open_or_create_with_id(
            Arc::clone(&self.log),
            dir,
            ink_notebook_id(&self.item),
            &title,
        )?;
        book.history = Some(Arc::clone(&self.history));
        let book = Arc::new(Mutex::new(book));
        *slot = Some(Arc::clone(&book));
        Ok(book)
    }

    /// The ink page for PDF page `page`, added to the notebook when new.
    pub fn ink_page(&self, page: u32) -> Result<(Arc<Mutex<Notebook>>, PageId)> {
        let (w, h) = self.page_size(page)?;
        let book = self.ink_notebook()?;
        let id = ink_page_id(&self.item, page);
        {
            let nb = lock(&book);
            let mut extra = serde_json::Map::new();
            extra.insert("pdf-page".into(), json!(page + 1));
            if nb.ensure_page(&id, &page_order(page), w, h, extra)? {
                nb.save()?;
            }
        }
        Ok((book, id))
    }

    /// "Insert page after" (DOC-01 step 8): a blank page of your own after
    /// PDF page `page` (from 0), after any extra pages already there. It
    /// lives only in the companion notebook, the size of the PDF page, with
    /// `paper` (a built-in template: `blank`, `lined`, `dotted`, `grid`).
    pub fn insert_page_after(&self, page: u32, paper: &str) -> Result<PageId> {
        if page >= self.page_count() {
            return Err(Error::InvalidArgument(format!("no page {page}")));
        }
        let (w, h) = self.page_size(page)?;
        let book = self.ink_notebook()?;
        let base = page_order(page);
        let nb = lock(&book);
        // After the PDF page and the extra pages already behind it: their
        // keys are the page's key with more `V`s, which sort before the
        // next PDF page's key.
        let last = nb
            .pages()
            .into_iter()
            .filter(|p| p.deleted_at.is_none() && p.order.starts_with(&base))
            .map(|p| p.order)
            .max()
            .unwrap_or_else(|| base.clone());
        let order = format!("{last}V");
        let id = PageId::generate();
        let mut extra = serde_json::Map::new();
        extra.insert("extra-page".into(), json!(true));
        extra.insert("after-pdf-page".into(), json!(page + 1));
        nb.ensure_page(&id, &order, w, h, extra)?;
        if crate::template::BUILTIN.contains(&paper) {
            nb.set_template(&id, paper)?;
        }
        nb.save()?;
        Ok(id)
    }

    /// The pages in reading order: each PDF page (`pdf_page`, with its ink
    /// page once it has one) and the extra pages inserted between them
    /// (`pdf_page` `None`).
    pub fn reading_order(&self) -> Vec<ReadingPage> {
        let mut out: Vec<(String, ReadingPage)> = (0..self.page_count())
            .map(|p| {
                (
                    page_order(p),
                    ReadingPage {
                        pdf_page: Some(p),
                        ink_page: None,
                    },
                )
            })
            .collect();
        if let Some(book) = self.existing_ink() {
            for entry in lock(&book).pages() {
                if entry.deleted_at.is_some() {
                    continue;
                }
                if entry.extra.get("extra-page").and_then(Value::as_bool) == Some(true) {
                    out.push((
                        entry.order.clone(),
                        ReadingPage {
                            pdf_page: None,
                            ink_page: Some(entry.id.clone()),
                        },
                    ));
                } else if let Some(p) = page_of_ink_id(entry.id.as_str())
                    && let Some(slot) = out.iter_mut().find(|(_, r)| r.pdf_page == Some(p))
                {
                    slot.1.ink_page = Some(entry.id.clone());
                }
            }
        }
        out.sort_by(|a, b| a.0.cmp(&b.0));
        out.into_iter().map(|(_, r)| r).collect()
    }

    /// The ink of an inserted page, to write on it like any PDF page's ink.
    /// Only pages made by `insert_page_after`.
    pub fn inserted_ink_page(&self, id: &PageId) -> Result<(Arc<Mutex<Notebook>>, PageId)> {
        let book = self.ink_notebook()?;
        let is_extra = lock(&book).pages().iter().any(|p| {
            p.id == *id
                && p.deleted_at.is_none()
                && p.extra.get("extra-page").and_then(Value::as_bool) == Some(true)
        });
        if !is_extra {
            return Err(Error::InvalidArgument(format!(
                "{id} is not an inserted page"
            )));
        }
        Ok((book, id.clone()))
    }

    /// Removes an inserted page; PDF pages cannot be removed here.
    pub fn delete_inserted_page(&self, id: &PageId) -> Result<()> {
        let book = self.ink_notebook()?;
        let nb = lock(&book);
        let is_extra = nb.pages().iter().any(|p| {
            p.id == *id && p.extra.get("extra-page").and_then(Value::as_bool) == Some(true)
        });
        if !is_extra {
            return Err(Error::InvalidArgument(format!(
                "{id} is not an inserted page"
            )));
        }
        nb.delete_page(id)?;
        nb.save()
    }

    /// Extra width on the right of a page, in points (DOC-05).
    pub fn margin(&self, page: u32) -> f64 {
        let Some(book) = self.existing_ink() else {
            return 0.0;
        };
        let id = ink_page_id(&self.item, page);
        margin_of(&lock(&book), &id)
    }

    /// Sets the margin on the right of a page; 0 removes it. Capped at
    /// 2,000 points. Ink in the margin is kept either way.
    pub fn set_margin(&self, page: u32, width_pt: f64) -> Result<()> {
        if !width_pt.is_finite() || width_pt < 0.0 {
            return Err(Error::InvalidArgument(
                "the margin must be 0 or more".into(),
            ));
        }
        let width = width_pt.min(2000.0);
        let (book, id) = self.ink_page(page)?;
        let nb = lock(&book);
        let value = (width > 0.0)
            .then(|| json!({"left": 0, "right": width, "top": 0, "bottom": 0, "paper": "lines"}));
        nb.set_page_extra(&id, "margin", value)?;
        nb.save()
    }

    fn existing_ink(&self) -> Option<Arc<Mutex<Notebook>>> {
        if let Some(b) = lock(&self.ink).as_ref() {
            return Some(Arc::clone(b));
        }
        if companion(&self.abs(), ".ink").join(BOOK_FILE).is_file() {
            return self.ink_notebook().ok();
        }
        None
    }

    // --- Highlights (DOC-03, DOC-09) ---

    /// Every highlight, by page and from top to bottom.
    pub fn highlights(&self) -> Vec<Highlight> {
        let mut list: Vec<Highlight> = lock(&self.ann)
            .annotations()
            .iter()
            .map(Highlight::from)
            .collect();
        list.sort_by(|a, b| {
            let ta = a.rects.first().map_or(0.0, |r| r.y);
            let tb = b.rects.first().map_or(0.0, |r| r.y);
            a.page
                .cmp(&b.page)
                .then(ta.total_cmp(&tb))
                .then(a.created_ms.cmp(&b.created_ms))
        });
        list
    }

    /// Adds a highlight. `color` is `#RRGGBBAA`, `#RRGGBB` or a palette
    /// name. On a PDF an empty `quote` is filled in from the text under
    /// the rectangles, and the text around it is kept as the quote anchor.
    #[allow(clippy::too_many_arguments)]
    pub fn add_highlight(
        &self,
        kind: AnnKind,
        page: Option<u32>,
        rects: &[DocRect],
        cfi: Option<String>,
        quote: String,
        color: &str,
        note: String,
    ) -> Result<Highlight> {
        let color = normalize_color(color)?;
        let now = now_ms();
        let mut a = Annotation {
            id: new_short_id('h'),
            kind,
            color,
            page,
            quads: rects
                .iter()
                .filter(|r| r.is_valid())
                .map(|r| r.to_quad())
                .collect(),
            cfi: cfi.filter(|c| !c.is_empty()),
            text: quote,
            note,
            created_ms: now,
            modified_ms: now,
            ..Annotation::empty()
        };
        match &self.source {
            Source::Pdf(pdf) => {
                let page = page
                    .ok_or_else(|| Error::InvalidArgument("a PDF highlight needs a page".into()))?;
                let count = pdf.page_count();
                if count > 0 && page >= count {
                    return Err(Error::NotFound(format!("page {page}")));
                }
                if count > 0 && pdf.permissions().copy {
                    let (text, before, after) = self.quote_anchor(page, rects);
                    if a.text.trim().is_empty() {
                        a.text = text;
                    }
                    a.before = before;
                    a.after = after;
                }
            }
            Source::Epub(e) => {
                a.page = None;
                a.quads.clear();
                match a.cfi.as_deref().and_then(locator_info) {
                    Some(info) => {
                        // A Readium Locator: kept as it is in `locator`.
                        a.locator = a.cfi.take();
                        a.cfi = info.cfi;
                        if a.text.trim().is_empty() {
                            a.text = info.highlight;
                        }
                        // Readium's context runs to whole sentences; keep 32
                        // characters on one line, like a PDF's quote anchor.
                        let before: Vec<char> = one_line(&info.before).chars().collect();
                        a.before = before[before.len().saturating_sub(CONTEXT_CHARS)..]
                            .iter()
                            .collect();
                        a.after = one_line(&info.after).chars().take(CONTEXT_CHARS).collect();
                        a.chapter = e.spine_index(&info.href).map(|i| e.spine[i].href.clone());
                    }
                    None => a.chapter = cfi_chapter(e, a.cfi.as_deref()),
                }
            }
        }
        {
            let ann = lock(&self.ann);
            ann.init(self.kind.as_str(), now);
            ann.insert_annotation(&a);
        }
        self.changed()?;
        Ok(Highlight::from(&a))
    }

    /// The text under the rectangles and up to 32 characters before and
    /// after it on the page.
    fn quote_anchor(&self, page: u32, rects: &[DocRect]) -> (String, String, String) {
        let Ok(lines) = self.pdf().and_then(|p| p.lines(page)) else {
            return Default::default();
        };
        let mut all: Vec<char> = Vec::new();
        let mut hit: Vec<bool> = Vec::new();
        for line in &lines {
            for (c, b) in line.text.chars().zip(&line.boxes) {
                let (cx, cy) = ((b[0] + b[2]) / 2.0, (b[1] + b[3]) / 2.0);
                let inside = rects
                    .iter()
                    .any(|r| cx >= r.x && cx <= r.x + r.width && cy >= r.y && cy <= r.y + r.height);
                all.push(c);
                hit.push(inside);
            }
            all.push(' ');
            hit.push(false);
        }
        let (Some(first), Some(last)) = (hit.iter().position(|h| *h), hit.iter().rposition(|h| *h))
        else {
            return Default::default();
        };
        let text: String = all[first..=last].iter().collect();
        let before: String = all[first.saturating_sub(CONTEXT_CHARS)..first]
            .iter()
            .collect();
        let after: String = all[last + 1..(last + 1 + CONTEXT_CHARS).min(all.len())]
            .iter()
            .collect();
        (text.trim().to_owned(), before, after.trim_end().to_owned())
    }

    /// Changes the color (empty keeps it) and the note of a highlight.
    pub fn update_highlight(&self, id: &str, color: &str, note: &str) -> Result<()> {
        let color = if color.is_empty() {
            None
        } else {
            Some(normalize_color(color)?)
        };
        let found = lock(&self.ann).update_annotation(id, color.as_deref(), Some(note), now_ms());
        if !found {
            return Err(Error::NotFound(format!("highlight {id}")));
        }
        self.changed()
    }

    /// Turns a highlight into an underline or a strikethrough, or back.
    /// Notes keep their kind.
    pub fn set_highlight_kind(&self, id: &str, kind: AnnKind) -> Result<()> {
        if kind == AnnKind::Note {
            return Err(Error::InvalidArgument("a mark cannot become a note".into()));
        }
        let ann = lock(&self.ann);
        match ann.annotations().iter().find(|a| a.id == id) {
            None => return Err(Error::NotFound(format!("highlight {id}"))),
            Some(a) if a.kind == AnnKind::Note => {
                return Err(Error::InvalidArgument("a note cannot become a mark".into()));
            }
            Some(_) => {}
        }
        ann.set_annotation_kind(id, kind, now_ms());
        drop(ann);
        self.changed()
    }

    pub fn delete_highlight(&self, id: &str) -> Result<()> {
        if !lock(&self.ann).delete_annotation(id) {
            return Err(Error::NotFound(format!("highlight {id}")));
        }
        self.changed()
    }

    // --- Forms (DOC-15) ---

    /// The form fields on a page, with the values entered in Inkstead.
    pub fn form_fields(&self, page: u32) -> Result<Vec<FormField>> {
        use crate::pdf::FieldType;
        let raw = self.pdf()?.fields(page)?;
        let stored = lock(&self.ann).form_values();
        let mut options: BTreeMap<String, Vec<String>> = BTreeMap::new();
        for f in &raw {
            if f.kind == FieldType::Radio {
                options
                    .entry(f.name.clone())
                    .or_default()
                    .push(f.export_value.clone());
            }
        }
        Ok(raw
            .into_iter()
            .map(|f| {
                let kind = match f.kind {
                    FieldType::Text => FieldKind::Text,
                    FieldType::Checkbox => FieldKind::Checkbox,
                    FieldType::Radio => FieldKind::Radio,
                };
                let (id, opts) = if kind == FieldKind::Radio {
                    // This button's export value first, then the others.
                    let mut opts = vec![f.export_value.clone()];
                    for o in options.get(&f.name).into_iter().flatten() {
                        if !opts.contains(o) {
                            opts.push(o.clone());
                        }
                    }
                    (format!("{}#{}", f.name, f.export_value), opts)
                } else {
                    (f.name.clone(), Vec::new())
                };
                FormField {
                    id,
                    value: stored.get(&f.name).cloned().unwrap_or(f.value),
                    options: opts,
                    name: f.name,
                    kind,
                    page,
                    rect: DocRect::from_box(f.rect),
                    read_only: f.read_only,
                }
            })
            .collect())
    }

    /// Sets a field value. For a radio button id (`name#export`), any value
    /// but `false` or empty picks that button; a field name takes the value
    /// as it is.
    pub fn set_form_value(&self, field_id: &str, value: &str) -> Result<()> {
        self.pdf()?;
        let (name, value) = match field_id.rsplit_once('#') {
            Some((name, export)) if !name.is_empty() => {
                if value.is_empty() || value == "false" {
                    (name, String::new())
                } else {
                    (name, export.to_owned())
                }
            }
            _ => (field_id, value.to_owned()),
        };
        if name.is_empty() {
            return Err(Error::InvalidArgument("empty field name".into()));
        }
        {
            let ann = lock(&self.ann);
            ann.init(self.kind.as_str(), now_ms());
            ann.set_form_value(name, &value);
        }
        self.write_form_json()?;
        self.changed()
    }

    /// `File.pdf.ink/form.json`, so the values stay readable elsewhere.
    fn write_form_json(&self) -> Result<()> {
        if self.kind != DocKind::Pdf {
            return Ok(());
        }
        let values = lock(&self.ann).form_values();
        if values.is_empty() {
            return Ok(());
        }
        self.ink_notebook()?;
        let dir = companion(&self.abs(), ".ink");
        let fields: serde_json::Map<String, Value> = values
            .into_iter()
            .map(|(k, v)| (k, Value::String(v)))
            .collect();
        let value = json!({
            "inkstead-format": 1,
            "source-sha256": self.sha256(),
            "fields": Value::Object(fields),
        });
        write_lib_file(
            &self.log,
            &dir.join("form.json"),
            to_pretty_json(&value).as_bytes(),
        )?;
        Ok(())
    }

    // --- Export (DOC-06) ---

    /// Writes a copy of the PDF with ink, highlights, margins and form
    /// values to `dest`: drawn into the pages (`flatten`) or as annotations
    /// that other apps can edit. The pages inserted in Inkstead are left
    /// out ([`Document::export_pdf_with`] takes them). The original is not
    /// changed.
    pub fn export_pdf(&self, dest: &Path, flatten: bool) -> Result<()> {
        self.export_pdf_with(
            dest,
            &DocumentExportOptions {
                inserted_pages: false,
                flatten,
                ..Default::default()
            },
        )
    }

    /// [`Document::export_pdf`] with every option of the export sheet.
    pub fn export_pdf_with(&self, dest: &Path, options: &DocumentExportOptions) -> Result<()> {
        let pdf = self.pdf()?;
        if dest == self.abs() {
            return Err(Error::InvalidArgument(
                "the export cannot replace the original".into(),
            ));
        }
        let request = self.export_request(options)?;
        pdf.export(dest, &request)
    }

    #[cfg(feature = "pdfium")]
    fn export_request(&self, options: &DocumentExportOptions) -> Result<crate::pdf::ExportRequest> {
        use crate::pdf::export::{ExportInput, ExportMark, ExportPage, ExportStroke, MarkKind};
        let count = self.page_count();
        if let Some(page) = options.pages.iter().find(|p| **p >= count) {
            return Err(Error::InvalidArgument(format!("no page {page}")));
        }
        let takes = |page: u32| options.pages.is_empty() || options.pages.contains(&page);
        let (order, inserted) = self.export_order(options)?;
        let appendix = self.export_appendix(options, &takes)?;
        let mut pages: BTreeMap<u32, ExportPage> = BTreeMap::new();
        if let Some(book) = self.existing_ink() {
            let nb = lock(&book);
            for summary in nb.page_summaries() {
                let Some(page) = page_of_ink_id(summary.id.as_str()).filter(|p| takes(*p)) else {
                    continue;
                };
                let entry = pages.entry(page).or_default();
                if options.margins != MarginExport::LeaveOut {
                    entry.margin = margin_box_of(&nb, &summary.id);
                    entry.fit_margin = options.margins == MarginExport::Fit;
                }
                if !options.ink {
                    continue;
                }
                // Without its margin, a page takes the ink that touches it.
                let size = (options.margins == MarginExport::LeaveOut)
                    .then_some((summary.width, summary.height));
                let editor = nb.open_editor(&summary.id)?;
                let editor = lock(&editor);
                for view in editor.strokes() {
                    if size.is_some_and(|(w, h)| !touches_page(&view.outline, w, h)) {
                        continue;
                    }
                    let Some(stroke) = editor.stroke(&view.id) else {
                        continue;
                    };
                    let centerline = stroke
                        .points
                        .iter()
                        .map(|p| {
                            let (x, y) = (f64::from(p.x) / 100.0, f64::from(p.y) / 100.0);
                            match &stroke.transform {
                                Some(m) => (m[0] * x + m[2] * y + m[4], m[1] * x + m[3] * y + m[5]),
                                None => (x, y),
                            }
                        })
                        .collect();
                    let mut color = parse_rgba(view.style.color.as_str());
                    color.3 = (f64::from(color.3) * view.opacity.clamp(0.0, 1.0)).round() as u8;
                    entry.strokes.push(ExportStroke {
                        id: view.id.to_string(),
                        outline: view.outline.clone(),
                        centerline,
                        width: view.style.width,
                        color,
                        multiply: matches!(view.style.tool, crate::ink::Tool::Highlighter),
                        tape: view.style.tool == crate::ink::Tool::Tape,
                    });
                }
            }
        }
        let hidden = self.export_hidden(options, &takes, &pages)?;
        let ann = lock(&self.ann);
        for a in ann.annotations() {
            let Some(page) = a.page.filter(|p| options.highlights && takes(*p)) else {
                continue;
            };
            let kind = match a.kind {
                AnnKind::Highlight | AnnKind::Note => MarkKind::Highlight,
                AnnKind::Underline => MarkKind::Underline,
                AnnKind::Strikethrough => MarkKind::Strikeout,
            };
            let rects: Vec<[f64; 4]> = a
                .quads
                .iter()
                .map(|q| DocRect::from_quad(q).to_box())
                .collect();
            if rects.is_empty() {
                continue;
            }
            pages.entry(page).or_default().marks.push(ExportMark {
                id: a.id.clone(),
                kind,
                rects,
                color: parse_rgba(&a.color),
                note: a.note.clone(),
            });
        }
        pages.retain(|_, p| !p.strokes.is_empty() || !p.marks.is_empty() || !p.margin.is_empty());
        Ok(ExportInput {
            pages,
            form: ann.form_values(),
            flatten: options.flatten,
            hidden,
            order,
            inserted,
            appendix,
        })
    }

    #[cfg(not(feature = "pdfium"))]
    fn export_request(
        &self,
        _options: &DocumentExportOptions,
    ) -> Result<crate::pdf::ExportRequest> {
        Err(crate::pdf::no_engine())
    }

    /// The pages of an export in order, and the PDF of the inserted pages
    /// among them. No order when it is the PDF's own pages.
    #[cfg(feature = "pdfium")]
    #[allow(clippy::type_complexity)]
    fn export_order(
        &self,
        options: &DocumentExportOptions,
    ) -> Result<(Option<Vec<crate::pdf::export::ExportSlot>>, Option<Vec<u8>>)> {
        use crate::pdf::export::ExportSlot;
        // The inserted pages behind each PDF page.
        let mut behind: BTreeMap<u32, Vec<PageId>> = BTreeMap::new();
        if options.inserted_pages {
            let mut last = None;
            for page in self.reading_order() {
                match (page.pdf_page, page.ink_page, last) {
                    (Some(p), _, _) => last = Some(p),
                    (None, Some(id), Some(p)) => behind.entry(p).or_default().push(id),
                    _ => {}
                }
            }
        }
        if options.pages.is_empty() && behind.is_empty() {
            return Ok((None, None));
        }
        let all: Vec<u32> = (0..self.page_count()).collect();
        let chosen = if options.pages.is_empty() {
            &all
        } else {
            &options.pages
        };
        let mut order = Vec::new();
        let mut ids = Vec::new();
        for page in chosen {
            order.push(ExportSlot::Pdf(*page));
            for id in behind.get(page).into_iter().flatten() {
                order.push(ExportSlot::Inserted(ids.len() as u32));
                ids.push(id.clone());
            }
        }
        if ids.is_empty() {
            return Ok((Some(order), None));
        }
        let book = self.ink_notebook()?;
        let pdf = lock(&book).pdf_bytes(&crate::pdf::notebook::PdfOptions {
            pages: ids,
            bookmarks: false,
            recognized_text: options.searchable_text,
            ..Default::default()
        })?;
        Ok((Some(order), Some(pdf)))
    }

    /// The recognized words of the chosen pages, in visible page points. A
    /// page has them only when all of them can be seen under the ink of the
    /// export (`pages`). A file that was never recognized, or whose words
    /// can't be read, has none.
    #[cfg(feature = "pdfium")]
    fn export_hidden(
        &self,
        options: &DocumentExportOptions,
        takes: &dyn Fn(u32) -> bool,
        pages: &BTreeMap<u32, crate::pdf::export::ExportPage>,
    ) -> Result<Vec<crate::pdf::notebook::HiddenPage>> {
        use crate::pdf::shown::sees_scan;
        use crate::recognize::files::{ocr_path, read_ocr};
        if !options.searchable_text {
            return Ok(Vec::new());
        }
        let Some(ocr) = read_ocr(&ocr_path(&self.abs())).ok().flatten() else {
            return Ok(Vec::new());
        };
        let count = self.page_count();
        let mut out = Vec::new();
        for page in &ocr.pages {
            let sized = page.width > 0.0 && page.height > 0.0;
            if !sized || page.words.is_empty() || page.page >= count || !takes(page.page) {
                continue;
            }
            // The words are in the points or pixels of what was recognized.
            let (width, height) = self.page_size(page.page)?;
            let (sx, sy) = (width / page.width, height / page.height);
            let strokes = pages.get(&page.page).map_or(&[][..], |p| &p.strokes[..]);
            let words: Vec<([f64; 4], String)> = page
                .words
                .iter()
                .map(|w| {
                    let [x0, y0, x1, y1] = w.bbox;
                    ([x0 * sx, y0 * sy, x1 * sx, y1 * sy], w.text.clone())
                })
                .collect();
            let boxes: Vec<[f64; 4]> = words.iter().map(|(bbox, _)| *bbox).collect();
            if !sees_scan(&boxes, (width, height), strokes) {
                continue;
            }
            out.push(crate::pdf::notebook::HiddenPage {
                page: page.page,
                width,
                height,
                words,
            });
        }
        Ok(out)
    }

    /// The notes on the chosen pages as a PDF for the end of the export, by
    /// page and from top to bottom; `None` when there are none.
    #[cfg(feature = "pdfium")]
    fn export_appendix(
        &self,
        options: &DocumentExportOptions,
        takes: &dyn Fn(u32) -> bool,
    ) -> Result<Option<Vec<u8>>> {
        use crate::document::web::{Block, BlockKind};
        if !options.notes_appendix {
            return Ok(None);
        }
        let (title, page_word) = markdown::notes_words(&lock(&self.lang));
        let block = |kind: BlockKind, text: String| Block { kind, text };
        let mut blocks = Vec::new();
        for h in self.highlights() {
            let Some(page) = h.page.filter(|p| takes(*p)) else {
                continue;
            };
            if h.note.trim().is_empty() {
                continue;
            }
            let label = self.page_label(page);
            blocks.push(block(BlockKind::Heading(3), format!("{page_word} {label}")));
            if !h.quote.trim().is_empty() {
                blocks.push(block(BlockKind::Quote, one_line(h.quote.trim())));
            }
            for line in h.note.lines().map(str::trim).filter(|l| !l.is_empty()) {
                blocks.push(block(BlockKind::Paragraph, line.to_owned()));
            }
        }
        if blocks.is_empty() {
            return Ok(None);
        }
        crate::pdf::text_pdf(title, &blocks).map(Some)
    }

    // --- Excerpts (DOC-10) ---

    /// Puts an excerpt of a PDF page into a note: the image (`png`, made by
    /// the app with or without ink) in `_excerpts/` next to the note, the
    /// text under `rect` as a quote (when copying is allowed) and a
    /// `[[File.pdf#page=N]]` link with a block id. An empty `note_path`
    /// uses the collection note `Excerpts - File.md` next to the PDF.
    /// Returns the note path.
    pub fn excerpt(
        &self,
        lib: &Library,
        page: u32,
        rect: DocRect,
        png: &[u8],
        note_path: &str,
    ) -> Result<String> {
        let pdf = self.pdf()?;
        if page >= pdf.page_count() {
            return Err(Error::NotFound(format!("page {page}")));
        }
        let rel = self.path();
        let pdf_name = paths::name(&rel).to_owned();
        let stem = paths::split_ext(&pdf_name).0.to_owned();
        let note_rel = if note_path.trim().is_empty() {
            let parent = paths::parent(&rel).to_owned();
            let target = paths::join(&parent, &format!("Excerpts - {stem}.md"));
            if lib.item(&target).is_ok() {
                target
            } else {
                lib.create_note(&parent, &format!("Excerpts - {stem}"))?
                    .path
            }
        } else {
            paths::normalize(note_path)?
        };
        let note = lib.open_note(&note_rel)?;
        let id = new_short_id('k');
        let folder = paths::parent(&note_rel).to_owned();
        let mut block = String::new();
        let existing = note.text();
        if !existing.is_empty() && !existing.ends_with("\n\n") {
            block.push_str(if existing.ends_with('\n') {
                "\n"
            } else {
                "\n\n"
            });
        }
        if !png.is_empty() {
            let excerpts = paths::join(&folder, "_excerpts");
            if lib.item(&excerpts).is_err() {
                lib.create_folder(&folder, "_excerpts")?;
            }
            let file = format!("{}-p{}-{id}.png", safe_file_stem(&stem), page + 1);
            let item = lib.import_bytes(&file, png, &excerpts)?;
            let link = if folder.is_empty() {
                item.path.clone()
            } else {
                item.path
                    .strip_prefix(&format!("{folder}/"))
                    .unwrap_or(&item.path)
                    .to_owned()
            };
            block.push_str(&format!("![[{link}]]\n"));
        }
        if pdf.permissions().copy && rect.is_valid() {
            let text = pdf.text_in(page, rect.to_box()).unwrap_or_default();
            for line in text.lines().filter(|l| !l.trim().is_empty()) {
                block.push_str(&format!("> {}\n", line.trim()));
            }
        }
        block.push_str(&format!(
            "> Source: [[{pdf_name}#page={n}|{stem}, p. {n}]] ^{id}\n",
            n = page + 1
        ));
        note.insert(note.len_utf16(), &block)?;
        note.save()?;
        {
            let ann = lock(&self.ann);
            ann.init(self.kind.as_str(), now_ms());
            ann.add_excerpt(&Excerpt {
                id,
                page,
                target: note_rel.clone(),
                created_ms: now_ms(),
            });
        }
        self.changed()?;
        Ok(note_rel)
    }

    // --- Reading position (DOC-08, Q-DOC-8) ---

    /// The newest EPUB position from any device.
    pub fn epub_position(&self) -> Option<EpubLocation> {
        let pos = lock(&self.ann).latest_position()?;
        Some(EpubLocation {
            href: pos.href?,
            cfi: pos.cfi.unwrap_or_default(),
            progression: pos.progression,
        })
    }

    pub fn set_epub_position(&self, loc: &EpubLocation) -> Result<()> {
        self.epub()?;
        let info = locator_info(&loc.cfi);
        let href = match &info {
            Some(i) if loc.href.is_empty() => i.href.clone(),
            _ => loc.href.clone(),
        };
        self.set_position(ReaderPos {
            device: self.device.clone(),
            page: None,
            href: Some(href),
            cfi: Some(loc.cfi.clone()).filter(|c| !c.is_empty()),
            progression: loc.progression.clamp(0.0, 1.0),
            at_ms: now_ms(),
        })
    }

    /// The page a PDF was last read at, on any device.
    pub fn reading_page(&self) -> Option<u32> {
        lock(&self.ann).latest_position()?.page
    }

    pub fn set_reading_page(&self, page: u32) -> Result<()> {
        let count = match self.pdf()?.page_count() {
            0 => page + 1,
            n => n,
        };
        let page = page.min(count - 1);
        self.set_position(ReaderPos {
            device: self.device.clone(),
            page: Some(page),
            href: None,
            cfi: None,
            progression: f64::from(page + 1) / f64::from(count),
            at_ms: now_ms(),
        })
    }

    fn set_position(&self, pos: ReaderPos) -> Result<()> {
        let ann = lock(&self.ann);
        ann.init(self.kind.as_str(), now_ms());
        ann.set_position(&pos);
        ann.flush(&self.log)
    }

    /// The language for generated headings (`en`, `nl`, `ar`).
    pub fn set_language(&self, lang: &str) {
        *lock(&self.lang) = lang.to_owned();
    }

    // --- Saving ---

    /// Writes the Markdown file and the ink. Called on pause and close;
    /// the reading position goes into the file at most every 5 minutes.
    pub fn save(&self) -> Result<()> {
        self.save_with(false)
    }

    /// Like [`Document::save`], and always writes the reading position.
    pub fn close(&self) -> Result<()> {
        self.save_with(true)?;
        self.checkpoint_versions()
    }

    fn save_with(&self, close: bool) -> Result<()> {
        if let Some(book) = lock(&self.ink).as_ref() {
            lock(book).save()?;
        }
        self.read_markdown()?;
        let due = close || now_ms() - lock(&self.md).last_position_ms >= POSITION_INTERVAL_MS;
        let position = if due { self.position_fields() } else { None };
        self.write_markdown(position)
    }

    /// `position` and `progress` for the front matter.
    fn position_fields(&self) -> Option<(String, u32)> {
        let pos = lock(&self.ann).latest_position()?;
        let progress = (pos.progression * 100.0).round().clamp(0.0, 100.0) as u32;
        let position = match (&self.source, pos.page) {
            (Source::Pdf(_), Some(p)) => (p + 1).to_string(),
            _ => match pos.cfi.as_deref().and_then(locator_info) {
                Some(LocatorInfo {
                    position: Some(n), ..
                }) => n.to_string(),
                _ => pos.cfi.clone().or(pos.href.clone()).unwrap_or_default(),
            },
        };
        Some((position, progress))
    }

    /// After every change: store it in the log and rewrite the Markdown.
    fn changed(&self) -> Result<()> {
        lock(&self.ann).flush(&self.log)?;
        self.versions_saved();
        self.write_markdown(None)
    }

    fn md_path(&self) -> PathBuf {
        companion(&self.abs(), ".md")
    }

    fn sha256(&self) -> String {
        self.sha256
            .get_or_init(|| {
                let Ok(mut file) = fs::File::open(self.abs()) else {
                    return String::new();
                };
                let mut hasher = Sha256::new();
                let mut buf = vec![0u8; 1 << 16];
                loop {
                    match std::io::Read::read(&mut file, &mut buf) {
                        Ok(0) => break,
                        Ok(n) => hasher.update(&buf[..n]),
                        Err(_) => return String::new(),
                    }
                }
                crate::util::hex(&hasher.finalize())
            })
            .clone()
    }

    fn context(&self, position: Option<(String, u32)>) -> RenderContext {
        let name = paths::name(&self.path()).to_owned();
        let mut ink_embeds = BTreeMap::new();
        if let Some(book) = self.existing_ink() {
            let nb = lock(&book);
            for s in nb.page_summaries() {
                let Some(page) = page_of_ink_id(s.id.as_str()) else {
                    continue;
                };
                let svg = nb.dir().join(format!("{}.svg", s.id));
                let inked = fs::read_to_string(&svg).is_ok_and(|t| t.contains("<path"));
                if inked {
                    ink_embeds.insert(page, format!("{name}.ink/{}.svg", s.id));
                }
            }
        }
        let (position, progress) = match position {
            Some((p, g)) => (Some(p), Some(g)),
            None => (None, None),
        };
        RenderContext {
            kind: self.kind.as_str().to_owned(),
            source_sha256: self.sha256(),
            pages: match &self.source {
                Source::Pdf(p) => Some(p.page_count()).filter(|n| *n > 0),
                Source::Epub(_) => None,
            },
            source_name: name,
            chapters: self.chapters.clone(),
            ink_embeds,
            rtl: self.is_rtl(),
            lang: lock(&self.lang).clone(),
            position,
            progress,
            include_empty_pages: false,
        }
    }

    /// Writes `File.pdf.md` when there is anything worth keeping.
    ///
    /// Holds the Markdown state for the whole write, so a read-back on
    /// another thread never compares the file with a base it did not come
    /// from.
    fn write_markdown(&self, position: Option<(String, u32)>) -> Result<()> {
        let path = self.md_path();
        let mut md = lock(&self.md);
        {
            let ann = lock(&self.ann);
            if ann.is_empty() && !path.exists() {
                return Ok(());
            }
            if let Some((p, g)) = &position {
                ann.set_meta_str("md-position", Some(p));
                ann.set_meta_str("md-progress", Some(&g.to_string()));
                ann.flush(&self.log)?;
            }
        }
        let wrote_position = position.is_some();
        let ctx = self.context(position);
        let text = markdown::render(&lock(&self.ann), &ctx, false);
        let text = format!("{}\n", text.trim_end());
        if !write_lib_file(&self.log, &path, text.as_bytes())?
            && !matches!(self.recorded(&text), Recorded::Same)
        {
            // Unchanged on disk, but not remembered (an older build wrote
            // it): remember it now.
            self.log.wrote_file(&path, text.as_bytes());
        }
        md.last_text = Some(text);
        if wrote_position {
            md.last_position_ms = now_ms();
        }
        Ok(())
    }

    /// The library path of the Markdown file.
    fn md_rel(&self) -> String {
        format!("{}.md", self.path())
    }

    /// Compares `text` with the Markdown file the core last wrote (or
    /// read), as remembered in the cache.
    fn recorded(&self, text: &str) -> Recorded {
        match self.cache.file(&self.md_rel()) {
            None => Recorded::Unknown,
            Some(r) if r.hash == *blake3::hash(text.as_bytes()).as_bytes() => Recorded::Same,
            Some(r) => r.base.map_or(Recorded::Unknown, Recorded::Base),
        }
    }

    /// Takes in edits made to the Markdown file outside Inkstead.
    ///
    /// Only what was changed in the file since the core last wrote or read
    /// it counts as an edit (a three-way merge against that base). A file
    /// the core wrote itself, from a state that sync has moved past since,
    /// changes nothing: an older note, a missing note or a missing unit in
    /// it is not "the user removed it".
    fn read_markdown(&self) -> Result<()> {
        let path = self.md_path();
        let mut md = lock(&self.md);
        let text = match fs::read_to_string(&path) {
            Ok(t) => t,
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => return Ok(()),
            Err(e) => return Err(e).at(&path),
        };
        if md.last_text.as_deref() == Some(text.as_str()) {
            return Ok(());
        }
        let base = match self.recorded(&text) {
            Recorded::Same => {
                md.last_text = Some(text);
                return Ok(());
            }
            Recorded::Base(base) => Some(base),
            Recorded::Unknown => md.last_text.clone(),
        };
        let parsed = markdown::parse(&text, &self.chapters);
        if parsed.ours {
            let base = base.map(|b| markdown::parse(&b, &self.chapters));
            let ctx = self.context(None);
            let ann = lock(&self.ann);
            ann.init(self.kind.as_str(), now_ms());
            let current = markdown::parse(&markdown::render(&ann, &ctx, false), &self.chapters);
            markdown::apply(&ann, &parsed, base.as_ref(), &current, now_ms());
            ann.flush(&self.log)?;
        }
        // This file is now the base: it is not read back a second time.
        self.log.wrote_file(&path, text.as_bytes());
        md.last_text = Some(text);
        Ok(())
    }

    /// The annotations without anchors, for sharing ("Export annotations",
    /// DOC-07).
    pub fn annotations_markdown(&self) -> String {
        let ctx = self.context(None);
        markdown::render(&lock(&self.ann), &ctx, true)
    }
}

impl Drop for Document {
    fn drop(&mut self) {
        let key = reg_key(&self.root, &self.item);
        let mut open = lock(registry());
        if open.get(&key).is_some_and(|w| w.strong_count() == 0) {
            open.remove(&key);
        }
    }
}

fn margin_of(nb: &Notebook, id: &PageId) -> f64 {
    nb.page_extra(id)
        .get("margin")
        .and_then(|m| m.get("right"))
        .and_then(Value::as_f64)
        .unwrap_or(0.0)
}

/// Whether an outline (`x0, y0, x1, y1, ...`) has a point on a page of `w`
/// by `h`.
#[cfg(feature = "pdfium")]
fn touches_page(outline: &[f32], w: f64, h: f64) -> bool {
    outline.chunks_exact(2).any(|p| {
        let (x, y) = (f64::from(p[0]), f64::from(p[1]));
        (0.0..=w).contains(&x) && (0.0..=h).contains(&y)
    })
}

/// The whole margin of a page: `{left, right, top, bottom, paper}` in
/// visible points (annotation-format.md). Each side is capped at 2,000.
#[cfg(feature = "pdfium")]
fn margin_box_of(nb: &Notebook, id: &PageId) -> crate::pdf::export::Margin {
    let extra = nb.page_extra(id);
    let Some(m) = extra.get("margin") else {
        return Default::default();
    };
    let side = |k: &str| {
        m.get(k)
            .and_then(Value::as_f64)
            .filter(|v| v.is_finite())
            .unwrap_or(0.0)
            .clamp(0.0, 2000.0)
    };
    crate::pdf::export::Margin {
        left: side("left"),
        right: side("right"),
        top: side("top"),
        bottom: side("bottom"),
        paper: m
            .get("paper")
            .and_then(Value::as_str)
            .unwrap_or("lines")
            .to_owned(),
    }
}

/// `epubcfi(/6/14!/...)` to the href of that spine item.
fn cfi_chapter(epub: &Epub, cfi: Option<&str>) -> Option<String> {
    let cfi = cfi?;
    let body = cfi.strip_prefix("epubcfi(").unwrap_or(cfi);
    let step = body.split('!').next()?.split('/').nth(2)?;
    let n: usize = step.split(['[', ',', ':']).next()?.parse().ok()?;
    // Spine item steps are even numbers from 2.
    let index = (n / 2).checked_sub(1)?;
    epub.spine.get(index).map(|s| s.href.clone())
}

/// `#RRGGBBAA` from a color or a palette name.
fn normalize_color(color: &str) -> Result<String> {
    if let Some(v) = crate::docann::color_value(color) {
        return Ok(v);
    }
    crate::ink::Color::parse(color)
        .map(|c| c.as_str().to_owned())
        .map_err(Error::InvalidArgument)
}

#[cfg(feature = "pdfium")]
fn parse_rgba(hex: &str) -> crate::pdf::export::Rgba {
    let h = hex.trim_start_matches('#');
    let byte = |i: usize| {
        h.get(i..i + 2)
            .and_then(|s| u8::from_str_radix(s, 16).ok())
            .unwrap_or(255)
    };
    crate::pdf::export::Rgba(byte(0), byte(2), byte(4), byte(6))
}

/// Updates from other devices for a document's annotations and companion
/// notebook. Returns the document's item path when the update was one.
pub(crate) fn route_remote(lib: &Library, doc: &str, data: &[u8]) -> Result<Option<String>> {
    let ulid = if let Some(id) = doc.strip_prefix("ann:i-") {
        id.to_owned()
    } else if let Some(id) = doc.strip_prefix("book:b-doc-") {
        id.to_owned()
    } else if let Some(id) = doc.strip_prefix("page:p-doc-") {
        match id.rsplit_once('-') {
            Some((u, _)) => u.to_owned(),
            None => return Ok(None),
        }
    } else {
        return Ok(None);
    };
    let Ok(item) = ItemId::parse(&format!("i-{ulid}")) else {
        return Ok(None);
    };
    let Some(rel) = lib.tree().path(&item).map(str::to_owned) else {
        return Ok(None);
    };
    if DocKind::of(&rel).is_none() {
        return Ok(None);
    }
    let abs = paths::fs_path(lib.root(), &rel);
    let open = lock(registry())
        .get(&reg_key(lib.root(), &item))
        .and_then(Weak::upgrade);
    if !abs.is_file() {
        // The file itself has not arrived yet (blobs travel apart from the
        // documents): the update is in the log, and the companions are
        // written by `source_arrived` once the file is there.
        return Ok(Some(rel));
    }
    if doc.starts_with("ann:") {
        match open {
            Some(d) => {
                lock(&d.ann).apply_logged(data)?;
                d.write_form_json()?;
                d.write_markdown(None)?;
            }
            None => {
                // Bring the Markdown file up to date now, or write it when
                // this is the first annotation (the file may have arrived
                // before it).
                let d = lib.open_document(&rel)?;
                d.write_form_json()?;
                d.write_markdown(None)?;
            }
        }
        return Ok(Some(rel));
    }
    let book = match open.as_ref().and_then(|d| lock(&d.ink).clone()) {
        Some(b) => b,
        None => Arc::new(Mutex::new(Notebook::open_or_create_with_id(
            Arc::clone(lib.log()),
            companion(&abs, ".ink"),
            ink_notebook_id(&item),
            paths::split_ext(paths::name(&rel)).0,
        )?)),
    };
    let live = open.is_some_and(|d| lock(&d.ink).is_some());
    let nb = lock(&book);
    if doc.starts_with("book:") {
        if live {
            nb.apply_logged(data)?;
        }
        nb.save()?;
        for id in nb.page_ids() {
            let file = nb.dir().join(format!("{id}.inkj"));
            if !file.exists() && lib.log().has_doc(&crate::doc::page::page_doc_id(&id))? {
                nb.write_page(&id)?;
            }
        }
    } else if let Ok(page) = PageId::parse(doc.strip_prefix("page:").unwrap_or("")) {
        if let Some(editor) = nb.cached_editor(&page) {
            lock(&editor).queue_remote(data.to_vec());
            lock(&lib.dirty).insert(doc.to_owned());
        } else if nb.page_ids().contains(&page) {
            nb.write_page(&page)?;
        }
    }
    Ok(Some(rel))
}

/// A PDF or EPUB at `rel` was just written from sync: writes its
/// `File.pdf.md` and `form.json` from the log when the annotation document
/// arrived before the file. Failures are left for the next open.
pub(crate) fn source_arrived(lib: &Library, rel: &str) {
    if DocKind::of(rel).is_none() {
        return;
    }
    let Some(item) = lib.item_id(rel) else {
        return;
    };
    let abs = paths::fs_path(lib.root(), rel);
    if !abs.is_file() {
        return;
    }
    let nb_id = ink_notebook_id(&item);
    if lib
        .log()
        .has_doc(&crate::doc::notebook::book_doc_id(&nb_id))
        .unwrap_or(false)
        && !companion(&abs, ".ink").join(BOOK_FILE).is_file()
        && let Ok(nb) = Notebook::open_or_create_with_id(
            Arc::clone(lib.log()),
            companion(&abs, ".ink"),
            nb_id,
            paths::split_ext(paths::name(rel)).0,
        )
    {
        let _ = nb.save();
        for id in nb.page_ids() {
            if lib
                .log()
                .has_doc(&crate::doc::page::page_doc_id(&id))
                .unwrap_or(false)
            {
                let _ = nb.write_page(&id);
            }
        }
    }
    if !lib.log().has_doc(&ann_doc_id(&item)).unwrap_or(false) {
        return;
    }
    if let Ok(d) = lib.open_document(rel) {
        let _ = d.write_form_json();
        let _ = d.write_markdown(None);
    }
}

/// Moves `File.pdf.md` and `File.pdf.ink/` along with their document.
pub(crate) fn move_companions(from: &Path, to: &Path) -> Result<()> {
    let name = from
        .file_name()
        .map(|n| n.to_string_lossy().to_lowercase())
        .unwrap_or_default();
    if !(name.ends_with(".pdf") || name.ends_with(".epub")) {
        return Ok(());
    }
    for suffix in [".md", ".ink"] {
        let (a, b) = (companion(from, suffix), companion(to, suffix));
        if a.exists() && !b.exists() {
            fs::rename(&a, &b).at(&b)?;
        }
    }
    Ok(())
}

/// Follows a rename or move of an open document made through the library.
pub(crate) fn follow_move(lib: &Library, from: &str, to: &str) {
    let open: Vec<Arc<Document>> = lock(registry())
        .values()
        .filter_map(Weak::upgrade)
        .filter(|d| d.root == lib.root())
        .collect();
    for d in open {
        let cur = d.path();
        if let Some(new) = paths::rebase(&cur, from, to) {
            *lock(&d.rel) = new;
            if let Some(book) = lock(&d.ink).as_ref() {
                let dir = companion(&d.abs(), ".ink");
                lock(book).relocate(dir);
            }
        }
    }
}

#[cfg(test)]
mod tests;
#[cfg(test)]
mod webnote_tests;
