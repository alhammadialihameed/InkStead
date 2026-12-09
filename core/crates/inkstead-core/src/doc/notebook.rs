// SPDX-License-Identifier: GPL-3.0-or-later

//! A notebook: a Yrs document `book:<notebook-id>` mirrored to
//! `<Name>.ink/book.json`. Its pages are separate documents (see
//! [`super::page`]).
//!
//! Document structure:
//!
//! - `meta` (map): `schema`, `title`, `direction`, `created`, `extra`
//!   (unknown top-level fields of an imported `book.json`).
//! - `layers` (map): layer id to a nested map with `name`, `order`,
//!   `visible`, `locked`, `opacity` and optionally `extra`.
//! - `pages` (map): page id to a nested map with `order`, `size`,
//!   `orientation`, optionally `template` and `extra`.
//!
//! Since M4 some fields have their own keys, so edits on two devices merge
//! field by field; `book.json` shows them among the other fields:
//!
//! - layers: `deletedAt` (Unix ms) and `hiddenOn` (a nested map of page id
//!   to `true`; an array of page ids in `book.json`);
//! - pages: `locked`, `plannerDate` (a whiteboard page has the size
//!   `whiteboard`), `liveMath` and `paperColor` (see [`crate::paper`]);
//! - `meta`: `view` (`{ "openIn": "read" }`), `planner` and `defaults`
//!   (the paper for new pages);
//! - `outline` (map): outline item id to a nested map with `title`,
//!   `page`, `y`, `parent` and `order` (an array in `book.json`).
//!
//! M5 adds `meta.audioReplay` (AUD-03, in `book.json`) and a root `audio`:
//! recording id to a nested map with the fields of `audio/r_<ULID>.json`
//! (see [`crate::audio`]).

use std::collections::HashMap;
use std::fs;
use std::path::PathBuf;
use std::sync::{Arc, Mutex, Weak};

use yrs::{Any, In, Map, MapPrelim, MapRef, Out, Transact, TransactionMut};

use super::page::Page;
use super::{any_string, extra_any, get_any, get_bool, get_extra, get_f64, get_i64, get_str};
use crate::book::{BookFile, Direction, Layer, PageEntry};
use crate::crdt::log::{CrdtLog, Protection};
use crate::crdt::{DocState, SCHEMA, origin};
use crate::edit::{PageEditor, svg_path};
use crate::error::{Error, IoContext, Result};
use crate::ids::{LayerId, NotebookId, PageId};
use crate::ink::{Orientation, PaperSize};
use crate::template;
use crate::util::{any_to_json, mtime_ms, now_ms};

/// File name of the notebook structure file.
pub const BOOK_FILE: &str = "book.json";
/// Extension of notebook folders.
pub const NOTEBOOK_EXTENSION: &str = "ink";

/// Document id of a notebook.
pub fn book_doc_id(id: &NotebookId) -> String {
    format!("book:{id}")
}

/// A page in the notebook's page list, as the apps show it.
#[derive(Clone, Debug, PartialEq)]
pub struct PageSummary {
    pub id: PageId,
    /// Position among the pages that are not deleted, from 0.
    pub index: u32,
    /// Built-in template name (`blank` for none or an unknown name).
    pub template: String,
    /// Paper size in pt.
    pub width: f64,
    pub height: f64,
    pub bookmarked: bool,
    /// Last change of the page file, Unix milliseconds (0 when missing).
    pub modified_ms: i64,
    /// `paper` or `whiteboard` (M4, PAG-11).
    pub kind: String,
    /// Locked against editing (M4, PAG-20).
    pub locked: bool,
    /// The day of a planner page, `YYYY-MM-DD` (M4, PAG-24).
    pub planner_date: Option<String>,
    /// How the page is shown, clockwise: 0, 90, 180 or 270 (M12, PAG-28).
    /// `width` and `height` stay the page's own size; see
    /// [`crate::turn::PageTurn`] for the outline as shown.
    pub rotation: u32,
}

/// A page in the notebook's Deleted pages (PAG-08).
#[derive(Clone, Debug, PartialEq)]
pub struct DeletedPage {
    /// The page; its `index` is where it comes back when restored now.
    pub page: PageSummary,
    /// When it was deleted, Unix milliseconds.
    pub deleted_ms: i64,
    /// Whole days until it is removed for good, rounded up; 0 when due.
    pub days_left: u32,
}

/// Days a deleted page stays in Deleted pages (PAG-08).
pub const DELETED_PAGE_DAYS: u32 = 30;
const DAY_MS: i64 = 86_400_000;

/// An open notebook.
pub struct Notebook {
    id: NotebookId,
    dir: std::sync::RwLock<PathBuf>,
    pub(crate) log: Arc<CrdtLog>,
    pub(crate) state: DocState,
    pub(crate) meta: MapRef,
    pub(crate) layers: MapRef,
    pub(crate) pages: MapRef,
    pub(crate) editors: Mutex<HashMap<PageId, Weak<Mutex<PageEditor>>>>,
    /// Outline items (M4, PAG-13).
    pub(crate) outline: MapRef,
    /// Recordings (M5, AUD-01).
    pub(crate) audio: MapRef,
    /// The device's recorder, when opened through the library; editors
    /// stamp new items with it.
    pub(crate) recorder: Option<crate::audio::Recorder>,
    /// Version history, when opened through the library; editors save
    /// versions of their pages with it (ORG-12).
    pub(crate) history: Option<Arc<crate::history::History>>,
    /// The empty page that took the place of the last page when it was
    /// deleted, as (deleted, empty); restoring the deleted page removes
    /// the empty one again while nothing is on it.
    replaced_last: Mutex<Option<(PageId, PageId)>>,
}

/// Read-only snapshot of a notebook used to materialize a new independent copy.
pub(crate) struct NotebookCopySnapshot {
    pub(crate) title: String,
    pub(crate) direction: Direction,
    pub(crate) layers: Vec<Layer>,
    pub(crate) pages: Vec<(PageEntry, crate::ink::inkj::InkjFile)>,
    pub(crate) assets: Vec<(String, Vec<u8>)>,
}

impl Notebook {
    /// Captures the notebook's live pages with `page` replaced by
    /// `version_file`, without mutating this notebook or its history.
    pub(crate) fn snapshot_for_copy(
        &self,
        page: &PageId,
        version_file: crate::ink::inkj::InkjFile,
    ) -> Result<NotebookCopySnapshot> {
        let live_pages = self.pages();
        let mut pages = Vec::with_capacity(live_pages.len());
        let mut seen_assets = std::collections::HashSet::new();
        let mut assets = Vec::new();
        for entry in live_pages {
            let file = if entry.id == *page {
                version_file.clone()
            } else if let Some(editor) = self.cached_editor(&entry.id) {
                editor
                    .lock()
                    .unwrap_or_else(|e| e.into_inner())
                    .page()
                    .to_inkj()
            } else {
                Page::open(
                    Arc::clone(&self.log),
                    entry.id.clone(),
                    self.page_path(&entry.id),
                )?
                .to_inkj()
            };
            for object in &file.objects {
                for src in asset_srcs(&serde_json::Value::Object(object.clone())) {
                    if seen_assets.insert(src.clone())
                        && let Some(bytes) = self.asset_bytes(&src)
                    {
                        let ext = src.rsplit('.').next().unwrap_or("png").to_owned();
                        assets.push((ext, bytes));
                    }
                }
            }
            pages.push((entry, file));
        }
        Ok(NotebookCopySnapshot {
            title: self.title(),
            direction: self.direction(),
            layers: self.layers(),
            pages,
            assets,
        })
    }

    /// Creates a new notebook at `dir` with `id` from `snapshot`, using
    /// `new_page_ids` (same length as `snapshot.pages`) and fresh stroke and
    /// object ids.
    pub(crate) fn create_from_snapshot(
        log: Arc<CrdtLog>,
        id: NotebookId,
        dir: PathBuf,
        title: &str,
        snapshot: NotebookCopySnapshot,
        new_page_ids: &[PageId],
    ) -> Result<Self> {
        if snapshot.pages.len() != new_page_ids.len() {
            return Err(Error::InvalidArgument(
                "page id count does not match snapshot pages".into(),
            ));
        }
        let page_map: HashMap<String, String> = snapshot
            .pages
            .iter()
            .zip(new_page_ids.iter())
            .map(|((entry, _), new_id)| (entry.id.to_string(), new_id.to_string()))
            .collect();
        let used_layers: std::collections::HashSet<LayerId> = snapshot
            .pages
            .iter()
            .flat_map(|(_, file)| file.strokes.iter().map(|s| s.layer.clone()))
            .collect();
        let mut layers: Vec<Layer> = snapshot
            .layers
            .into_iter()
            .filter_map(|mut layer| {
                let deleted = layer.extra.contains_key("deletedAt");
                if deleted {
                    if !used_layers.contains(&layer.id) {
                        return None;
                    }
                    layer.extra.remove("deletedAt");
                }
                if let Some(serde_json::Value::Array(hidden)) = layer.extra.remove("hiddenOn") {
                    let remapped: Vec<serde_json::Value> = hidden
                        .into_iter()
                        .filter_map(|v| {
                            v.as_str()
                                .and_then(|old| page_map.get(old))
                                .map(|new_id| serde_json::Value::String(new_id.clone()))
                        })
                        .collect();
                    if !remapped.is_empty() {
                        layer
                            .extra
                            .insert("hiddenOn".into(), serde_json::Value::Array(remapped));
                    }
                }
                Some(layer)
            })
            .collect();
        if layers.is_empty() {
            layers.push(Layer::main());
        }
        let book = BookFile {
            id: id.clone(),
            title: title.to_owned(),
            direction: snapshot.direction,
            created: now_ms(),
            layers,
            pages: Vec::new(),
            extra: serde_json::Map::new(),
        };
        let notebook = Self::load(log, id, dir.clone())?;
        notebook.prepare_document_write(&notebook.state.doc_id)?;
        fs::create_dir(&dir).at(&dir)?;
        let write = || -> Result<()> {
            notebook.import(&book);
            for (ext, bytes) in &snapshot.assets {
                notebook.add_asset(bytes, ext)?;
            }
            for ((entry, file), new_id) in snapshot.pages.into_iter().zip(new_page_ids.iter()) {
                let (strokes, objects) =
                    crate::edit::fragment::renumber(file.strokes, file.objects);
                let new_file = crate::ink::inkj::InkjFile {
                    generator: file.generator,
                    page: crate::ink::inkj::PageHeader {
                        id: new_id.clone(),
                        width: file.page.width,
                        height: file.page.height,
                        extra: file.page.extra,
                    },
                    strokes,
                    objects,
                    extra: file.extra,
                };
                notebook.prepare_page_creation(new_id)?;
                let page = Page::create_from(
                    Arc::clone(&notebook.log),
                    &new_file,
                    notebook.page_path(new_id),
                )?;
                let copy_entry = PageEntry {
                    id: new_id.clone(),
                    deleted_at: None,
                    ..entry
                };
                {
                    let mut txn = notebook.state.doc.transact_mut_with(origin::LOCAL_UI);
                    insert_page(&notebook.pages, &mut txn, &copy_entry);
                }
                let mut editor = PageEditor::new(
                    page,
                    copy_entry.template.as_deref().unwrap_or(""),
                    notebook.is_rtl(),
                );
                editor.set_layers(notebook.layer_states(new_id));
                editor.set_paper_color(crate::paper::color_of(&copy_entry));
                editor.set_rotation(crate::turn::rotation_of(&copy_entry));
                editor.save()?;
            }
            notebook.save()?;
            Ok(())
        };
        if let Err(err) = write() {
            let _ = fs::remove_dir_all(&dir);
            return Err(err);
        }
        Ok(notebook)
    }

    fn load(log: Arc<CrdtLog>, id: NotebookId, dir: PathBuf) -> Result<Self> {
        if !log.vault().is_setting_unreadable() && log.vault().in_encrypted_folder(&dir) {
            log.vault().add_sealed_book_key(id.as_str());
        }
        let mut roots = None;
        let state = DocState::load(&log, book_doc_id(&id), |doc| {
            roots = Some((
                doc.get_or_insert_map("meta"),
                doc.get_or_insert_map("layers"),
                doc.get_or_insert_map("pages"),
                doc.get_or_insert_map("outline"),
                doc.get_or_insert_map("audio"),
            ));
        })?;
        let Some((meta, layers, pages, outline, audio)) = roots else {
            unreachable!("roots are created by DocState::load");
        };
        let book = Notebook {
            id,
            dir: std::sync::RwLock::new(dir),
            log,
            state,
            meta,
            layers,
            pages,
            editors: Mutex::new(HashMap::new()),
            outline,
            audio,
            recorder: None,
            history: None,
            replaced_last: Mutex::new(None),
        };
        book.log
            .vault()
            .remember_file_owner(&book.dir(), &book.state.doc_id);
        book.remember_pages(&book.page_ids());
        Ok(book)
    }

    pub(crate) fn remember_pages(&self, pages: &[PageId]) {
        self.log
            .vault()
            .remember_notebook_pages(&self.state.doc_id, pages);
    }

    /// Creates a notebook in `dir` (which must not exist yet) with one layer
    /// and one empty A4 portrait page, and saves it.
    pub(crate) fn create(log: Arc<CrdtLog>, dir: PathBuf, title: &str) -> Result<Self> {
        let book = BookFile {
            id: NotebookId::generate(),
            title: title.to_owned(),
            direction: Direction::Ltr,
            created: now_ms(),
            layers: vec![Layer::main()],
            pages: Vec::new(),
            extra: serde_json::Map::new(),
        };
        let notebook = Self::load(log, book.id.clone(), dir.clone())?;
        notebook.prepare_document_write(&notebook.state.doc_id)?;
        fs::create_dir(&dir).at(&dir)?;
        notebook.import(&book);
        notebook.insert_page_entry(
            0,
            PaperSize::A4,
            Orientation::Portrait,
            Some(template::DEFAULT),
        )?;
        notebook.save()?;
        Ok(notebook)
    }

    /// Opens the notebook in `dir`. Its id comes from `book.json`. When the
    /// log has nothing for that id yet, `book.json` is imported.
    pub(crate) fn open(log: Arc<CrdtLog>, dir: PathBuf) -> Result<Self> {
        let path = dir.join(BOOK_FILE);
        let bytes = crate::vault::files::read_file(&path)?;
        let book = BookFile::parse(&bytes, &path)?;
        let notebook = Self::load(log, book.id.clone(), dir)?;
        if notebook.state.is_new() {
            notebook.import(&book);
        }
        notebook.import_recordings();
        Ok(notebook)
    }

    fn import(&self, book: &BookFile) {
        self.remember_pages(
            &book
                .pages
                .iter()
                .map(|page| page.id.clone())
                .collect::<Vec<_>>(),
        );
        let mut txn = self.state.doc.transact_mut_with(origin::IMPORT);
        self.meta.insert(&mut txn, "schema", Any::from(SCHEMA));
        self.meta.insert(&mut txn, "title", any_string(&book.title));
        self.meta
            .insert(&mut txn, "direction", any_string(book.direction.as_str()));
        self.meta
            .insert(&mut txn, "created", Any::from(book.created));
        let mut extra = book.extra.clone();
        import_top_level(&self.meta, &self.outline, &mut txn, &mut extra);
        if let Some(extra) = extra_any(&extra) {
            self.meta.insert(&mut txn, "extra", extra);
        }
        for layer in &book.layers {
            insert_layer(&self.layers, &mut txn, layer);
        }
        for page in &book.pages {
            insert_page(&self.pages, &mut txn, page);
        }
    }

    pub fn id(&self) -> &NotebookId {
        &self.id
    }

    /// The notebook folder (`<Name>.ink/`).
    pub fn dir(&self) -> PathBuf {
        self.dir.read().unwrap_or_else(|e| e.into_inner()).clone()
    }

    /// Points the notebook and its open pages at a new folder after it was
    /// renamed or moved.
    pub(crate) fn relocate(&self, dir: PathBuf) {
        self.log
            .vault()
            .remember_file_owner(&dir, &self.state.doc_id);
        *self.dir.write().unwrap_or_else(|e| e.into_inner()) = dir;
        let editors: Vec<_> = self
            .editors
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .iter()
            .filter_map(|(id, w)| w.upgrade().map(|e| (id.clone(), e)))
            .collect();
        for (id, editor) in editors {
            let path = self.page_path(&id);
            editor
                .lock()
                .unwrap_or_else(|e| e.into_inner())
                .page()
                .relocate(path);
        }
    }

    pub fn title(&self) -> String {
        get_str(&self.meta, &self.state.doc.transact(), "title").unwrap_or_default()
    }

    /// Changes the display title. The folder name stays as it is.
    pub fn set_title(&self, title: &str) {
        let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
        self.meta.insert(&mut txn, "title", any_string(title));
    }

    pub fn direction(&self) -> Direction {
        match get_str(&self.meta, &self.state.doc.transact(), "direction").as_deref() {
            Some("rtl") => Direction::Rtl,
            _ => Direction::Ltr,
        }
    }

    /// Creation time, Unix milliseconds.
    pub fn created(&self) -> i64 {
        get_i64(&self.meta, &self.state.doc.transact(), "created").unwrap_or(0)
    }

    /// Layers sorted by `order`, then `id`.
    pub fn layers(&self) -> Vec<Layer> {
        let txn = self.state.doc.transact();
        let mut out: Vec<Layer> = self
            .layers
            .iter(&txn)
            .filter_map(|(key, value)| {
                let Out::YMap(m) = value else { return None };
                let mut extra = get_extra(&m, &txn, "extra");
                read_layer_m4(&m, &txn, &mut extra);
                Some(Layer {
                    id: LayerId::parse(key).ok()?,
                    name: get_str(&m, &txn, "name").unwrap_or_default(),
                    order: get_str(&m, &txn, "order").unwrap_or_default(),
                    visible: get_bool(&m, &txn, "visible").unwrap_or(true),
                    locked: get_bool(&m, &txn, "locked").unwrap_or(false),
                    opacity: get_f64(&m, &txn, "opacity").unwrap_or(1.0),
                    extra,
                })
            })
            .collect();
        out.sort_by(|a, b| a.order.cmp(&b.order).then_with(|| a.id.cmp(&b.id)));
        out
    }

    /// Every page entry, deleted ones included, sorted by `order`, then
    /// `id`.
    pub fn all_pages(&self) -> Vec<PageEntry> {
        let txn = self.state.doc.transact();
        let mut out: Vec<PageEntry> = self
            .pages
            .iter(&txn)
            .filter_map(|(key, value)| {
                let Out::YMap(m) = value else { return None };
                Some(PageEntry {
                    id: PageId::parse(key).ok()?,
                    order: get_str(&m, &txn, "order").unwrap_or_default(),
                    size: get_str(&m, &txn, "size").unwrap_or_else(|| "A4".into()),
                    orientation: match get_str(&m, &txn, "orientation").as_deref() {
                        Some("landscape") => Orientation::Landscape,
                        _ => Orientation::Portrait,
                    },
                    template: get_str(&m, &txn, "template"),
                    bookmark: match get_any(&m, &txn, "bookmark") {
                        Some(any @ Any::Map(_)) => match any_to_json(&any) {
                            serde_json::Value::Object(map) => Some(map),
                            _ => None,
                        },
                        _ => None,
                    },
                    deleted_at: get_i64(&m, &txn, "deletedAt"),
                    extra: {
                        let mut extra = get_extra(&m, &txn, "extra");
                        read_page_m4(&m, &txn, &mut extra);
                        extra
                    },
                })
            })
            .collect();
        out.sort_by(|a, b| a.order.cmp(&b.order).then_with(|| a.id.cmp(&b.id)));
        out
    }

    /// The pages that are not deleted, in order.
    pub fn pages(&self) -> Vec<PageEntry> {
        self.all_pages()
            .into_iter()
            .filter(|p| p.deleted_at.is_none())
            .collect()
    }

    pub(crate) fn page_path(&self, id: &PageId) -> PathBuf {
        self.dir().join(format!("{id}.inkj"))
    }

    /// The `.inkj` file of a page.
    pub(crate) fn page_file(&self, id: &PageId) -> PathBuf {
        self.page_path(id)
    }

    fn prepare_document_write(&self, doc: &str) -> Result<()> {
        if self.log.require_document_write(doc)? == Protection::Sealed {
            self.log.vault().add_sealed_dir(&self.dir());
        }
        Ok(())
    }

    pub(crate) fn prepare_book_write(&self) -> Result<()> {
        self.prepare_document_write(&self.state.doc_id)
    }

    fn prepare_page_creation(&self, id: &PageId) -> Result<()> {
        self.remember_pages(std::slice::from_ref(id));
        self.prepare_document_write(&super::page::page_doc_id(id))
    }

    pub(crate) fn create_owned_page(
        &self,
        id: &PageId,
        width: Option<f64>,
        height: Option<f64>,
    ) -> Result<Page> {
        self.prepare_page_creation(id)?;
        Page::create(
            Arc::clone(&self.log),
            id.clone(),
            self.page_path(id),
            width,
            height,
        )
    }

    fn summary_of(&self, index: usize, entry: &PageEntry) -> PageSummary {
        let size = PaperSize::from_name(&entry.size).unwrap_or(PaperSize::A4);
        let (mut width, mut height) = size.dimensions(entry.orientation);
        // PDF companion pages carry the PDF page's own size.
        if let (Some(w), Some(h)) = (
            entry.extra.get("width").and_then(serde_json::Value::as_f64),
            entry
                .extra
                .get("height")
                .and_then(serde_json::Value::as_f64),
        ) {
            (width, height) = (w, h);
        }
        if entry.size == crate::whiteboard::SIZE {
            // Whiteboards reach from -500,000 to 500,000 pt both ways.
            (width, height) = (crate::whiteboard::EXTENT, crate::whiteboard::EXTENT);
        }
        let modified_ms = fs::metadata(self.page_path(&entry.id))
            .map(|m| mtime_ms(&m))
            .unwrap_or(0);
        PageSummary {
            id: entry.id.clone(),
            index: index as u32,
            template: template::normalize(entry.template.as_deref().unwrap_or("")).to_owned(),
            width,
            height,
            bookmarked: entry.bookmark.is_some(),
            modified_ms,
            kind: if entry.size == crate::whiteboard::SIZE {
                "whiteboard".to_owned()
            } else {
                "paper".to_owned()
            },
            locked: entry
                .extra
                .get("locked")
                .and_then(serde_json::Value::as_bool)
                .unwrap_or(false),
            planner_date: entry
                .extra
                .get("plannerDate")
                .and_then(serde_json::Value::as_str)
                .map(str::to_owned),
            rotation: if entry.size == crate::whiteboard::SIZE {
                0
            } else {
                crate::turn::rotation_of(entry)
            },
        }
    }

    /// The pages that are not deleted, in order, as the apps show them.
    pub fn page_summaries(&self) -> Vec<PageSummary> {
        self.pages()
            .iter()
            .enumerate()
            .map(|(i, e)| self.summary_of(i, e))
            .collect()
    }

    pub fn page_summary(&self, id: &PageId) -> Result<PageSummary> {
        self.pages()
            .iter()
            .enumerate()
            .find(|(_, e)| &e.id == id)
            .map(|(i, e)| self.summary_of(i, e))
            .ok_or_else(|| self.page_not_found(id))
    }

    fn page_not_found(&self, id: &PageId) -> Error {
        Error::NotFound(format!("page {id} in notebook {}", self.id))
    }

    pub(crate) fn live_entry(&self, id: &PageId) -> Result<(usize, PageEntry)> {
        self.pages()
            .into_iter()
            .enumerate()
            .find(|(_, e)| &e.id == id)
            .ok_or_else(|| self.page_not_found(id))
    }

    /// An order key for a page placed at `at` among the pages that are not
    /// deleted (`live`, without the page being placed). When two pages
    /// share a key (inserted on two devices at the same moment) the live
    /// pages are renumbered first.
    pub(crate) fn key_at(&self, live: &[PageEntry], at: usize) -> Result<String> {
        let at = at.min(live.len());
        let prev = at.checked_sub(1).map(|i| live[i].order.as_str());
        let next = live.get(at).map(|e| e.order.as_str());
        if let Ok(key) = crate::order::key_between(prev, next) {
            return Ok(key);
        }
        // Renumber after the highest key in use, so the new keys never
        // collide with deleted pages.
        let mut last = self
            .all_pages()
            .into_iter()
            .map(|p| p.order)
            .filter(|o| crate::order::is_valid_key(o))
            .max();
        let mut keys = Vec::with_capacity(live.len());
        for _ in live {
            let key = crate::order::key_after(last.as_deref())
                .map_err(|e| Error::InvalidArgument(e.to_string()))?;
            keys.push(key.clone());
            last = Some(key);
        }
        {
            let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
            for (entry, key) in live.iter().zip(&keys) {
                if let Some(Out::YMap(m)) = self.pages.get(&txn, entry.id.as_str()) {
                    m.insert(&mut txn, "order", any_string(key));
                }
            }
        }
        let prev = at.checked_sub(1).map(|i| keys[i].as_str());
        let next = keys.get(at).map(String::as_str);
        crate::order::key_between(prev, next).map_err(|e| Error::InvalidArgument(e.to_string()))
    }

    fn insert_page_entry(
        &self,
        at: usize,
        size: PaperSize,
        orientation: Orientation,
        template: Option<&str>,
    ) -> Result<PageId> {
        let paper = crate::paper::Paper {
            template: template.unwrap_or("").to_owned(),
            size: size.as_str().to_owned(),
            orientation,
            color: String::new(),
        };
        self.insert_entry(at, &paper, template)
    }

    /// Inserts a page of `paper` (already normalized) without saving the
    /// notebook.
    pub(crate) fn insert_paper_entry(
        &self,
        at: usize,
        paper: &crate::paper::Paper,
    ) -> Result<PageId> {
        self.insert_entry(at, paper, Some(paper.template.as_str()))
    }

    fn insert_entry(
        &self,
        at: usize,
        paper: &crate::paper::Paper,
        template: Option<&str>,
    ) -> Result<PageId> {
        let live = self.pages();
        let order = self.key_at(&live, at)?;
        let id = PageId::generate();
        let (width, height) = crate::paper::dimensions(paper);
        let page = self.create_owned_page(&id, Some(width), Some(height))?;
        let color = crate::paper::normalize_color(&paper.color)?;
        let mut editor = PageEditor::new(page, template.unwrap_or(""), self.is_rtl());
        editor.set_paper_color(color.clone());
        editor.save()?;
        let mut extra = serde_json::Map::new();
        if let Some(c) = color {
            extra.insert(crate::paper::PAPER_COLOR_KEY.into(), serde_json::json!(c));
        }
        if paper.is_endless() {
            extra.insert("width".into(), serde_json::json!(width));
            extra.insert("height".into(), serde_json::json!(height));
        }
        let entry = PageEntry {
            id: id.clone(),
            order,
            size: paper.size.clone(),
            orientation: paper.orientation,
            template: template.map(str::to_owned),
            bookmark: None,
            deleted_at: None,
            extra,
        };
        let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
        insert_page(&self.pages, &mut txn, &entry);
        Ok(id)
    }

    /// A fresh editor for a page entry, with its template, paper color and
    /// the notebook's direction.
    pub(crate) fn page_editor_for(&self, entry: &PageEntry) -> Result<PageEditor> {
        let page = Page::open(
            Arc::clone(&self.log),
            entry.id.clone(),
            self.page_path(&entry.id),
        )?;
        let mut editor =
            PageEditor::new(page, entry.template.as_deref().unwrap_or(""), self.is_rtl());
        editor.set_paper_color(crate::paper::color_of(entry));
        // A turned page's preview stays turned (PAG-28).
        editor.set_rotation(crate::turn::rotation_of(entry));
        editor.set_layers(self.layer_states(&entry.id));
        Ok(editor)
    }

    pub(crate) fn is_rtl(&self) -> bool {
        self.direction() == Direction::Rtl
    }

    /// Appends a page without a template and creates its empty `.inkj`
    /// file. The page list in `book.json` is written on the next
    /// [`Notebook::save`].
    pub fn add_page(&self, size: PaperSize, orientation: Orientation) -> Result<PageId> {
        self.insert_page_entry(usize::MAX, size, orientation, None)
    }

    /// Inserts a page at position `at` (clamped to the end) with the given
    /// template, and saves the notebook. The page takes the paper size of
    /// the page before it (or after it, at the start).
    pub fn insert_page(&self, at: usize, template: &str) -> Result<PageSummary> {
        let live = self.pages();
        let at = at.min(live.len());
        let neighbor = at
            .checked_sub(1)
            .and_then(|i| live.get(i))
            .or_else(|| live.get(at));
        let (size, orientation) = neighbor
            .and_then(|e| PaperSize::from_name(&e.size).map(|s| (s, e.orientation)))
            .unwrap_or((PaperSize::A4, Orientation::Portrait));
        let template = (!template.is_empty()).then_some(template);
        let id = self.insert_page_entry(at, size, orientation, template)?;
        self.save()?;
        self.page_summary(&id)
    }

    /// Moves the page at position `from` to position `to` (both among the
    /// pages that are not deleted; `to` is clamped). Only its order key
    /// changes.
    pub fn move_page(&self, from: usize, to: usize) -> Result<()> {
        let mut live = self.pages();
        if from >= live.len() {
            return Err(Error::InvalidArgument(format!(
                "no page at position {from} (the notebook has {})",
                live.len()
            )));
        }
        let moved = live.remove(from);
        let to = to.min(live.len());
        if to == from {
            return Ok(());
        }
        let key = self.key_at(&live, to)?;
        {
            let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
            if let Some(Out::YMap(m)) = self.pages.get(&txn, moved.id.as_str()) {
                m.insert(&mut txn, "order", any_string(&key));
            }
        }
        self.save()
    }

    /// Copies a page (strokes with new ids, objects, template and size) to
    /// a new page right after it.
    pub fn duplicate_page(&self, id: &PageId) -> Result<PageSummary> {
        let (index, entry) = self.live_entry(id)?;
        // An open editor may hold changes not in the log yet.
        if let Some(editor) = self.cached_editor(id) {
            editor.lock().unwrap_or_else(|e| e.into_inner()).save()?;
        }
        let source = Page::open(Arc::clone(&self.log), id.clone(), self.page_path(id))?;
        let live = self.pages();
        let order = self.key_at(&live, index + 1)?;
        let new_id = PageId::generate();
        let page = self.create_owned_page(&new_id, source.width(), source.height())?;
        page.copy_content_from(&source);
        let mut editor =
            PageEditor::new(page, entry.template.as_deref().unwrap_or(""), self.is_rtl());
        editor.set_paper_color(crate::paper::color_of(&entry));
        editor.set_rotation(crate::turn::rotation_of(&entry));
        editor.save()?;
        let copy = PageEntry {
            id: new_id.clone(),
            order,
            bookmark: None,
            deleted_at: None,
            ..entry
        };
        {
            let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
            insert_page(&self.pages, &mut txn, &copy);
        }
        self.save()?;
        self.page_summary(&new_id)
    }

    /// Deletes a page: it gets a `deletedAt` time and leaves the page list,
    /// but its entry and file stay so it can be restored (PAG-08). When the
    /// last page is deleted an empty one takes its place.
    pub fn delete_page(&self, id: &PageId) -> Result<()> {
        let (_, entry) = self.live_entry(id)?;
        {
            let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
            if let Some(Out::YMap(m)) = self.pages.get(&txn, id.as_str()) {
                m.insert(&mut txn, "deletedAt", Any::from(now_ms()));
            }
        }
        if self.pages().is_empty() {
            let size = PaperSize::from_name(&entry.size).unwrap_or(PaperSize::A4);
            let empty =
                self.insert_page_entry(0, size, entry.orientation, entry.template.as_deref())?;
            *self.replaced_last.lock().unwrap_or_else(|e| e.into_inner()) =
                Some((id.clone(), empty));
        }
        self.save()
    }

    /// The pages in Deleted pages, the most recently deleted first.
    pub fn deleted_pages(&self) -> Vec<DeletedPage> {
        let all = self.all_pages();
        let now = now_ms();
        let mut out: Vec<DeletedPage> = all
            .iter()
            .filter_map(|p| {
                let deleted_ms = p.deleted_at?;
                let before = all
                    .iter()
                    .filter(|o| o.deleted_at.is_none())
                    .filter(|o| (o.order.as_str(), &o.id) < (p.order.as_str(), &p.id))
                    .count();
                let due = deleted_ms + i64::from(DELETED_PAGE_DAYS) * DAY_MS;
                let left = (due - now).max(0);
                Some(DeletedPage {
                    page: self.summary_of(before, p),
                    deleted_ms,
                    days_left: ((left + DAY_MS - 1) / DAY_MS) as u32,
                })
            })
            .collect();
        out.sort_by(|a, b| {
            b.deleted_ms
                .cmp(&a.deleted_ms)
                .then_with(|| a.page.id.cmp(&b.page.id))
        });
        out
    }

    /// Puts a deleted page back in its old place (PAG-08) and returns it.
    /// When it was the last page, the empty page that replaced it goes
    /// again, unless something was written on it.
    pub fn restore_page(&self, id: &PageId) -> Result<PageSummary> {
        let deleted = self
            .all_pages()
            .into_iter()
            .any(|p| &p.id == id && p.deleted_at.is_some());
        if !deleted {
            return Err(self.page_not_found(id));
        }
        {
            let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
            if let Some(Out::YMap(m)) = self.pages.get(&txn, id.as_str()) {
                m.remove(&mut txn, "deletedAt");
            }
        }
        let replaced = self
            .replaced_last
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .take();
        if let Some((was, empty)) = replaced
            && &was == id
            && self.live_entry(&empty).is_ok()
            && self.page_is_empty(&empty)
        {
            self.remove_page_for_good(&empty)?;
        }
        self.save()?;
        self.page_summary(id)
    }

    /// Removes the pages deleted more than `retention_days` days ago, with
    /// their files, and returns how many. Runs when the apps open a
    /// notebook.
    pub fn purge_deleted_pages(&self, retention_days: u32) -> Result<u32> {
        let cutoff = now_ms() - i64::from(retention_days) * DAY_MS;
        let due: Vec<PageId> = self
            .all_pages()
            .into_iter()
            .filter(|p| p.deleted_at.is_some_and(|t| t <= cutoff))
            .map(|p| p.id)
            .collect();
        for id in &due {
            self.remove_page_for_good(id)?;
        }
        if !due.is_empty() {
            self.save()?;
        }
        Ok(due.len() as u32)
    }

    /// Copies pages to the end of `target` with new page, stroke and object
    /// ids, their paper, the layers their ink is on and the pictures they
    /// use (PAG-08, Move to). Returns the new ids, in order. Saves `target`.
    pub fn copy_pages_to(&self, ids: &[PageId], target: &Notebook) -> Result<Vec<PageId>> {
        if self.id == target.id {
            return Err(Error::InvalidArgument(
                "the pages are in this notebook already".into(),
            ));
        }
        if !ids.is_empty() {
            target.prepare_book_write()?;
        }
        let have: std::collections::HashSet<LayerId> =
            target.layers().into_iter().map(|l| l.id).collect();
        let mut copies = Vec::with_capacity(ids.len());
        for id in ids {
            let (_, entry) = self.live_entry(id)?;
            if let Some(editor) = self.cached_editor(id) {
                editor.lock().unwrap_or_else(|e| e.into_inner()).save()?;
            }
            let source = Page::open(Arc::clone(&self.log), id.clone(), self.page_path(id))?;
            // The layers the ink is on, when the target has none of that id.
            let used: std::collections::HashSet<LayerId> =
                source.strokes().into_iter().map(|s| s.layer).collect();
            let missing: Vec<Layer> = self
                .layers()
                .into_iter()
                .filter(|l| used.contains(&l.id) && !have.contains(&l.id))
                .collect();
            if !missing.is_empty() {
                let mut txn = target.state.doc.transact_mut_with(origin::LOCAL_UI);
                for layer in &missing {
                    insert_layer(&target.layers, &mut txn, layer);
                }
            }
            // The pictures: stored by their bytes, so the src stays the same.
            for object in source.objects() {
                for src in asset_srcs(&serde_json::Value::Object(object)) {
                    if let Some(bytes) = self.asset_bytes(&src) {
                        let ext = src.rsplit('.').next().unwrap_or("png");
                        target.add_asset(&bytes, ext)?;
                    }
                }
            }
            let new_id = PageId::generate();
            let page = target.create_owned_page(&new_id, source.width(), source.height())?;
            page.copy_content_from(&source);
            let mut editor = PageEditor::new(
                page,
                entry.template.as_deref().unwrap_or(""),
                target.is_rtl(),
            );
            editor.set_paper_color(crate::paper::color_of(&entry));
            editor.set_rotation(crate::turn::rotation_of(&entry));
            editor.save()?;
            let live = target.pages();
            let order = target.key_at(&live, live.len())?;
            let copy = PageEntry {
                id: new_id.clone(),
                order,
                deleted_at: None,
                ..entry
            };
            {
                let mut txn = target.state.doc.transact_mut_with(origin::LOCAL_UI);
                insert_page(&target.pages, &mut txn, &copy);
            }
            copies.push(new_id);
        }
        target.save()?;
        Ok(copies)
    }

    /// Removes pages for good, with their files (Undo of Move to, for the
    /// copies it made).
    pub fn remove_pages(&self, ids: &[PageId]) -> Result<()> {
        for id in ids {
            self.remove_page_for_good(id)?;
        }
        if self.pages().is_empty() {
            self.insert_page_entry(
                0,
                PaperSize::A4,
                Orientation::Portrait,
                Some(template::DEFAULT),
            )?;
        }
        self.save()
    }

    /// Whether a page has no strokes and no objects.
    fn page_is_empty(&self, id: &PageId) -> bool {
        if let Some(editor) = self.cached_editor(id) {
            let editor = editor.lock().unwrap_or_else(|e| e.into_inner());
            return editor.strokes().is_empty() && editor.objects().is_empty();
        }
        Page::open(Arc::clone(&self.log), id.clone(), self.page_path(id))
            .map(|p| p.strokes().is_empty() && p.objects().is_empty())
            .unwrap_or(false)
    }

    /// Removes a page entry and its files, without saving the notebook.
    fn remove_page_for_good(&self, id: &PageId) -> Result<()> {
        {
            let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
            self.pages.remove(&mut txn, id.as_str());
        }
        self.editors
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .remove(id);
        let inkj = self.page_path(id);
        for path in [svg_path(&inkj), inkj] {
            match fs::remove_file(&path) {
                Ok(()) => {}
                Err(e) if e.kind() == std::io::ErrorKind::NotFound => {}
                Err(e) => return Err(e).at(&path),
            }
        }
        Ok(())
    }

    /// Test hook: pretends a deleted page was deleted at `deleted_ms`.
    #[doc(hidden)]
    pub fn set_page_deleted_at_for_test(&self, id: &PageId, deleted_ms: i64) {
        let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
        if let Some(Out::YMap(m)) = self.pages.get(&txn, id.as_str()) {
            m.insert(&mut txn, "deletedAt", Any::from(deleted_ms));
        }
    }

    /// Changes the template of a page and rewrites its SVG preview.
    pub fn set_template(&self, id: &PageId, template: &str) -> Result<()> {
        self.live_entry(id)?;
        {
            let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
            if let Some(Out::YMap(m)) = self.pages.get(&txn, id.as_str()) {
                if template.is_empty() {
                    m.remove(&mut txn, "template");
                } else {
                    m.insert(&mut txn, "template", any_string(template));
                }
            }
        }
        self.save()?;
        match self.cached_editor(id) {
            Some(editor) => {
                let mut editor = editor.lock().unwrap_or_else(|e| e.into_inner());
                editor.set_template(template);
                editor.write_svg()
            }
            None => self.fresh_editor(id, template)?.write_svg(),
        }
    }

    /// Turns pages a quarter at a time (PAG-28): `quarters` clockwise, or
    /// counterclockwise when negative. Each page turns from its own
    /// rotation, with everything on it; the page's coordinates stay. All
    /// pages turn in one change, which syncs like moving a page. Turning
    /// the other way undoes it. Whiteboards don't turn.
    pub fn rotate_pages(&self, ids: &[PageId], quarters: i32) -> Result<Vec<PageSummary>> {
        let mut entries = Vec::with_capacity(ids.len());
        for id in ids {
            let (_, entry) = self.live_entry(id)?;
            if entry.size != crate::whiteboard::SIZE {
                entries.push(entry);
            }
        }
        if quarters.rem_euclid(4) != 0 && !entries.is_empty() {
            let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
            for entry in &entries {
                let now = crate::turn::turned(crate::turn::rotation_of(entry), quarters);
                if let Some(Out::YMap(m)) = self.pages.get(&txn, entry.id.as_str()) {
                    if now == 0 {
                        m.remove(&mut txn, crate::turn::KEY);
                    } else {
                        m.insert(&mut txn, crate::turn::KEY, Any::from(f64::from(now)));
                    }
                }
            }
        }
        self.save()?;
        let mut out = Vec::with_capacity(entries.len());
        for entry in &entries {
            let rotation = crate::turn::turned(crate::turn::rotation_of(entry), quarters);
            match self.cached_editor(&entry.id) {
                Some(editor) => {
                    let mut editor = editor.lock().unwrap_or_else(|e| e.into_inner());
                    editor.set_rotation(rotation);
                    editor.write_svg()?;
                }
                None => {
                    let template = entry.template.as_deref().unwrap_or("");
                    self.fresh_editor(&entry.id, template)?.write_svg()?;
                }
            }
            out.push(self.page_summary(&entry.id)?);
        }
        Ok(out)
    }

    /// Sets or clears the bookmark of a page. Setting keeps an existing
    /// bookmark's name and color.
    pub fn set_bookmark(&self, id: &PageId, bookmarked: bool) -> Result<()> {
        let (_, entry) = self.live_entry(id)?;
        if entry.bookmark.is_some() == bookmarked {
            return Ok(());
        }
        {
            let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
            if let Some(Out::YMap(m)) = self.pages.get(&txn, id.as_str()) {
                if bookmarked {
                    m.insert(&mut txn, "bookmark", Any::Map(Arc::new(HashMap::new())));
                } else {
                    m.remove(&mut txn, "bookmark");
                }
            }
        }
        self.save()
    }

    /// Saves every page the app has open.
    pub(crate) fn save_open_editors(&self) -> Result<()> {
        let open: Vec<Arc<Mutex<PageEditor>>> = self
            .editors
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .values()
            .filter_map(Weak::upgrade)
            .collect();
        for editor in open {
            editor.lock().unwrap_or_else(|e| e.into_inner()).save()?;
        }
        Ok(())
    }

    pub(crate) fn cached_editor(&self, id: &PageId) -> Option<Arc<Mutex<PageEditor>>> {
        self.editors
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .get(id)
            .and_then(Weak::upgrade)
    }

    fn fresh_editor(&self, id: &PageId, template: &str) -> Result<PageEditor> {
        let page = Page::open(Arc::clone(&self.log), id.clone(), self.page_path(id))?;
        let mut editor = PageEditor::new(page, template, self.is_rtl());
        editor.set_layers(self.layer_states(id));
        if let Ok((_, entry)) = self.live_entry(id) {
            editor.set_paper_color(crate::paper::color_of(&entry));
            editor.set_rotation(crate::turn::rotation_of(&entry));
        }
        Ok(editor)
    }

    /// Opens a page for editing. While the returned editor is alive, every
    /// call for the same page returns it, so a page is never open twice.
    pub fn open_editor(&self, id: &PageId) -> Result<Arc<Mutex<PageEditor>>> {
        let (_, entry) = self.live_entry(id)?;
        let mut editors = self.editors.lock().unwrap_or_else(|e| e.into_inner());
        if let Some(editor) = editors.get(id).and_then(Weak::upgrade) {
            return Ok(editor);
        }
        editors.retain(|_, w| w.strong_count() > 0);
        let page = Page::open(Arc::clone(&self.log), id.clone(), self.page_path(id))?;
        let mut new_editor =
            PageEditor::new(page, entry.template.as_deref().unwrap_or(""), self.is_rtl());
        new_editor.set_layers(self.layer_states(id));
        new_editor.set_paper_color(crate::paper::color_of(&entry));
        new_editor.set_rotation(crate::turn::rotation_of(&entry));
        new_editor.set_locked(self.page_locked(id));
        if let Some(recorder) = &self.recorder {
            new_editor.set_audio_source(recorder.clone(), self.id.clone());
        }
        if let Some(history) = &self.history {
            new_editor.set_history(Arc::clone(history));
        }
        let editor = Arc::new(Mutex::new(new_editor));
        editors.insert(id.clone(), Arc::downgrade(&editor));
        Ok(editor)
    }

    /// The SVG preview of a page, for thumbnails. It is the saved file;
    /// when the file is missing it is written first.
    /// Deleted pages have one too.
    pub fn page_svg(&self, id: &PageId) -> Result<String> {
        let entry = self
            .all_pages()
            .into_iter()
            .find(|p| &p.id == id)
            .ok_or_else(|| self.page_not_found(id))?;
        let path = svg_path(&self.page_path(id));
        match crate::vault::files::read_to_string(&path) {
            Ok(svg) => return Ok(svg),
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => {}
            Err(e) => return Err(e).at(&path),
        }
        let svg = match self.cached_editor(id) {
            Some(editor) => {
                let editor = editor.lock().unwrap_or_else(|e| e.into_inner());
                editor.write_svg()?;
                editor.svg()
            }
            None => {
                let editor = self.fresh_editor(id, entry.template.as_deref().unwrap_or(""))?;
                editor.write_svg()?;
                editor.svg()
            }
        };
        Ok(svg)
    }

    /// Opens a page of this notebook.
    pub fn open_page(&self, id: &PageId) -> Result<Page> {
        let listed = self
            .pages
            .contains_key(&self.state.doc.transact(), id.as_str());
        if !listed {
            return Err(self.page_not_found(id));
        }
        Page::open(Arc::clone(&self.log), id.clone(), self.page_path(id))
    }

    /// The notebook as a `book.json` file.
    pub fn to_book(&self) -> BookFile {
        let layers = self.layers();
        let pages = self.all_pages();
        let txn = self.state.doc.transact();
        BookFile {
            id: self.id.clone(),
            title: get_str(&self.meta, &txn, "title").unwrap_or_default(),
            direction: match get_str(&self.meta, &txn, "direction").as_deref() {
                Some("rtl") => Direction::Rtl,
                _ => Direction::Ltr,
            },
            created: get_i64(&self.meta, &txn, "created").unwrap_or(0),
            layers,
            pages,
            extra: {
                let mut extra = get_extra(&self.meta, &txn, "extra");
                read_top_level(&self.meta, &self.outline, &txn, &mut extra);
                extra
            },
        }
    }

    pub fn has_unsaved_changes(&self) -> bool {
        self.state.has_pending()
    }

    /// Writes new changes to this device's log, then rewrites `book.json`
    /// if its content changed.
    pub fn save(&self) -> Result<()> {
        self.state.flush(&self.log)?;
        let path = self.dir().join(BOOK_FILE);
        let json = self.to_book().to_json();
        self.log
            .write_document_file(&self.state.doc_id, &path, json.as_bytes())?;
        self.log.wrote_file(&path, json.as_bytes());
        self.write_recordings()
    }

    /// State vector for sync (Yrs v1 encoding).
    pub fn state_vector(&self) -> Vec<u8> {
        self.state.state_vector()
    }

    /// Changes the holder of `state_vector` has not seen (Yrs v1 update).
    pub fn encode_since(&self, state_vector: &[u8]) -> Result<Vec<u8>> {
        self.state.encode_since(state_vector)
    }

    /// Applies an update from another device.
    pub fn apply_update(&self, update: &[u8]) -> Result<()> {
        let before = self.turns();
        self.state.apply_remote(update)?;
        self.remember_pages(&self.page_ids());
        self.follow_turns(&before)
    }

    /// Applies an update from another device that is already in the log.
    pub(crate) fn apply_logged(&self, update: &[u8]) -> Result<()> {
        let before = self.turns();
        self.state.apply_logged(update)?;
        self.remember_pages(&self.page_ids());
        self.follow_turns(&before)
    }

    /// Each page's turn (PAG-28), deleted pages included.
    fn turns(&self) -> HashMap<PageId, u32> {
        self.all_pages()
            .iter()
            .map(|e| (e.id.clone(), crate::turn::rotation_of(e)))
            .collect()
    }

    /// The turns `book.json` on disk has, for a notebook loaded from the
    /// log after another device changed it (before it is saved).
    pub(crate) fn saved_turns(&self) -> HashMap<PageId, u32> {
        let path = self.dir().join(BOOK_FILE);
        crate::vault::files::read_file(&path)
            .ok()
            .and_then(|bytes| BookFile::parse(&bytes, &path).ok())
            .map(|book| {
                book.pages
                    .iter()
                    .map(|e| (e.id.clone(), crate::turn::rotation_of(e)))
                    .collect()
            })
            .unwrap_or_default()
    }

    /// Pages another device turned since `before`: an open editor takes
    /// the new turn and every such page gets its preview rewritten, as
    /// when the page is turned here.
    pub(crate) fn follow_turns(&self, before: &HashMap<PageId, u32>) -> Result<()> {
        for entry in self.all_pages() {
            let Some(&was) = before.get(&entry.id) else {
                continue;
            };
            let now = crate::turn::rotation_of(&entry);
            if now == was {
                continue;
            }
            match self.cached_editor(&entry.id) {
                Some(editor) => {
                    let mut editor = editor.lock().unwrap_or_else(|e| e.into_inner());
                    editor.set_rotation(now);
                    editor.write_svg()?;
                }
                None if self.page_path(&entry.id).exists() => {
                    let template = entry.template.as_deref().unwrap_or("");
                    self.fresh_editor(&entry.id, template)?.write_svg()?;
                }
                None => {}
            }
        }
        Ok(())
    }

    /// Loads a notebook document from the log alone and writes its folder:
    /// `book.json` and every page whose document is in the log. Used for
    /// notebooks that arrive from another device. Returns `None` when the
    /// log has nothing for it yet.
    pub(crate) fn materialize(
        log: Arc<CrdtLog>,
        id: NotebookId,
        dir: PathBuf,
    ) -> Result<Option<Self>> {
        let doc = book_doc_id(&id);
        if !log.has_doc(&doc)? {
            return Ok(None);
        }
        let protection = log.protection(&doc, true)?;
        if protection == Protection::Pending
            || (protection == Protection::Sealed && !log.vault().is_unlocked())
        {
            log.vault().mark_pending(&doc);
            return Ok(None);
        }
        fs::create_dir_all(&dir).at(&dir)?;
        let notebook = Self::load(log, id, dir)?;
        notebook.save()?;
        notebook.write_pages()?;
        Ok(Some(notebook))
    }

    /// Writes the files of every page whose document is in the log.
    pub(crate) fn write_pages(&self) -> Result<()> {
        for entry in self.all_pages() {
            if self.log.has_doc(&super::page::page_doc_id(&entry.id))? {
                self.write_page(&entry.id)?;
            }
        }
        Ok(())
    }

    /// Rewrites one page's `.inkj` and preview from the log (or from the
    /// open editor).
    pub(crate) fn write_page(&self, id: &PageId) -> Result<()> {
        let template = self
            .all_pages()
            .into_iter()
            .find(|p| &p.id == id)
            .and_then(|p| p.template)
            .unwrap_or_default();
        match self.cached_editor(id) {
            Some(editor) => editor.lock().unwrap_or_else(|e| e.into_inner()).save(),
            None => self.fresh_editor(id, &template)?.save(),
        }
    }

    /// The ids of every page entry, deleted ones included.
    pub fn page_ids(&self) -> Vec<PageId> {
        let txn = self.state.doc.transact();
        self.pages
            .keys(&txn)
            .filter_map(|k| PageId::parse(k).ok())
            .collect()
    }

    /// Reads a `book.json` changed outside Inkstead (SYN-02): the title,
    /// direction, layers and pages that differ are set in the document.
    /// Page entries missing from the file are kept.
    pub(crate) fn import_changes(&self, book: &BookFile) {
        self.remember_pages(
            &book
                .pages
                .iter()
                .map(|page| page.id.clone())
                .collect::<Vec<_>>(),
        );
        let now = self.to_book();
        let mut txn = self.state.doc.transact_mut_with(origin::IMPORT);
        if now.title != book.title {
            self.meta.insert(&mut txn, "title", any_string(&book.title));
        }
        if now.direction != book.direction {
            self.meta
                .insert(&mut txn, "direction", any_string(book.direction.as_str()));
        }
        if now.extra != book.extra {
            let mut extra = book.extra.clone();
            import_top_level(&self.meta, &self.outline, &mut txn, &mut extra);
            match extra_any(&extra) {
                Some(any) => {
                    self.meta.insert(&mut txn, "extra", any);
                }
                None => {
                    self.meta.remove(&mut txn, "extra");
                }
            }
        }
        for layer in &book.layers {
            if now.layers.iter().find(|l| l.id == layer.id) != Some(layer) {
                insert_layer(&self.layers, &mut txn, layer);
            }
        }
        for page in &book.pages {
            if now.pages.iter().find(|p| p.id == page.id) != Some(page) {
                insert_page(&self.pages, &mut txn, page);
            }
        }
    }

    /// Reads a page file changed outside Inkstead: strokes are added,
    /// removed or changed by id. Returns false when the page is open in an
    /// editor (it is read again later).
    pub(crate) fn import_page_file(&self, file: &crate::ink::inkj::InkjFile) -> Result<bool> {
        let id = file.page.id.clone();
        if self.cached_editor(&id).is_some() || !self.page_ids().contains(&id) {
            return Ok(false);
        }
        let page = Page::open(Arc::clone(&self.log), id.clone(), self.page_path(&id))?;
        let mut strokes = file.strokes.clone();
        for s in &mut strokes {
            if s.layer.as_str().is_empty() {
                s.layer = LayerId::main();
            }
        }
        page.apply_diff(&page.strokes(), &strokes);
        page.save()?;
        drop(page);
        self.write_page(&id)?;
        Ok(true)
    }
}

fn nested(fields: Vec<(&'static str, Any)>) -> MapPrelim {
    MapPrelim::from_iter(fields.into_iter().map(|(k, v)| (k, In::Any(v))))
}

pub(crate) fn insert_layer(layers: &MapRef, txn: &mut TransactionMut, layer: &Layer) {
    let mut extra = layer.extra.clone();
    let m4 = take_layer_m4(&mut extra);
    let mut fields = vec![
        ("name", any_string(&layer.name)),
        ("order", any_string(&layer.order)),
        ("visible", Any::Bool(layer.visible)),
        ("locked", Any::Bool(layer.locked)),
        ("opacity", Any::from(layer.opacity)),
    ];
    if let Some(extra) = extra_any(&extra) {
        fields.push(("extra", extra));
    }
    if let Some(d) = m4.0 {
        fields.push(("deletedAt", Any::from(d)));
    }
    let mut prelim: Vec<(&str, In)> = fields.into_iter().map(|(k, v)| (k, In::Any(v))).collect();
    if !m4.1.is_empty() {
        prelim.push((
            "hiddenOn",
            In::Map(MapPrelim::from_iter(
                m4.1.into_iter().map(|p| (p, In::Any(Any::Bool(true)))),
            )),
        ));
    }
    layers.insert(txn, layer.id.as_str(), MapPrelim::from_iter(prelim));
}

/// M4 layer fields: `deletedAt` and the pages the layer is hidden on.
fn take_layer_m4(
    extra: &mut serde_json::Map<String, serde_json::Value>,
) -> (Option<i64>, Vec<String>) {
    let deleted = extra.remove("deletedAt").and_then(|v| v.as_i64());
    let hidden = match extra.remove("hiddenOn") {
        Some(serde_json::Value::Array(a)) => a
            .into_iter()
            .filter_map(|v| v.as_str().map(str::to_owned))
            .collect(),
        _ => Vec::new(),
    };
    (deleted, hidden)
}

fn read_layer_m4<T: yrs::ReadTxn>(
    m: &MapRef,
    txn: &T,
    extra: &mut serde_json::Map<String, serde_json::Value>,
) {
    if let Some(d) = get_i64(m, txn, "deletedAt") {
        extra.insert("deletedAt".into(), serde_json::json!(d));
    }
    if let Some(Out::YMap(h)) = m.get(txn, "hiddenOn") {
        let mut pages: Vec<String> = h
            .iter(txn)
            .filter(|(_, v)| matches!(v, Out::Any(Any::Bool(true))))
            .map(|(k, _)| k.to_owned())
            .collect();
        pages.sort();
        if !pages.is_empty() {
            extra.insert("hiddenOn".into(), serde_json::json!(pages));
        }
    }
}

/// Page fields with their own keys since M4.
const PAGE_M4: [&str; 5] = [
    "locked",
    crate::turn::KEY,
    "plannerDate",
    crate::math::live::KEY,
    crate::paper::PAPER_COLOR_KEY,
];

fn read_page_m4<T: yrs::ReadTxn>(
    m: &MapRef,
    txn: &T,
    extra: &mut serde_json::Map<String, serde_json::Value>,
) {
    for key in PAGE_M4 {
        if let Some(any) = get_any(m, txn, key) {
            extra.insert(key.into(), any_to_json(&any));
        }
    }
}

/// Top-level `book.json` fields with their own keys since M4.
fn import_top_level(
    meta: &MapRef,
    outline: &MapRef,
    txn: &mut TransactionMut,
    extra: &mut serde_json::Map<String, serde_json::Value>,
) {
    for key in [
        "view",
        "planner",
        crate::audio::store::REPLAY_KEY,
        crate::math::live::KEY,
        crate::paper::DEFAULTS_KEY,
    ] {
        match extra.remove(key) {
            Some(v) => {
                meta.insert(txn, key, crate::util::json_to_any(&v));
            }
            None => {
                meta.remove(txn, key);
            }
        }
    }
    let items = match extra.remove("outline") {
        Some(serde_json::Value::Array(a)) => a,
        _ => Vec::new(),
    };
    let keep: std::collections::HashSet<String> = items
        .iter()
        .filter_map(|i| i.get("id").and_then(|v| v.as_str()).map(str::to_owned))
        .collect();
    let old: Vec<String> = outline.keys(txn).map(str::to_owned).collect();
    for k in old {
        if !keep.contains(&k) {
            outline.remove(txn, &k);
        }
    }
    for item in items {
        let Some(id) = item.get("id").and_then(|v| v.as_str()).map(str::to_owned) else {
            continue;
        };
        crate::outline::insert_item(outline, txn, &id, &item);
    }
}

fn read_top_level<T: yrs::ReadTxn>(
    meta: &MapRef,
    outline: &MapRef,
    txn: &T,
    extra: &mut serde_json::Map<String, serde_json::Value>,
) {
    for key in [
        "view",
        "planner",
        crate::audio::store::REPLAY_KEY,
        crate::math::live::KEY,
        crate::paper::DEFAULTS_KEY,
    ] {
        if let Some(any) = get_any(meta, txn, key) {
            extra.insert(key.into(), any_to_json(&any));
        }
    }
    let items = crate::outline::read_items(outline, txn);
    if !items.is_empty() {
        extra.insert("outline".into(), serde_json::Value::Array(items));
    }
}

pub(crate) fn insert_page(pages: &MapRef, txn: &mut TransactionMut, page: &PageEntry) {
    let mut page_extra = page.extra.clone();
    let mut m4 = Vec::new();
    for key in PAGE_M4 {
        if let Some(v) = page_extra.remove(key) {
            m4.push((key, crate::util::json_to_any(&v)));
        }
    }
    let page = &PageEntry {
        extra: page_extra,
        ..page.clone()
    };
    let mut fields = vec![
        ("order", any_string(&page.order)),
        ("size", any_string(&page.size)),
        ("orientation", any_string(page.orientation.as_str())),
    ];
    if let Some(template) = &page.template {
        fields.push(("template", any_string(template)));
    }
    if let Some(bookmark) = &page.bookmark {
        fields.push((
            "bookmark",
            crate::util::json_to_any(&serde_json::Value::Object(bookmark.clone())),
        ));
    }
    if let Some(deleted_at) = page.deleted_at {
        fields.push(("deletedAt", Any::from(deleted_at)));
    }
    if let Some(extra) = extra_any(&page.extra) {
        fields.push(("extra", extra));
    }
    fields.extend(m4);
    pages.insert(txn, page.id.as_str(), nested(fields));
}

/// PDF companions (`File.pdf.ink/`, M3): a notebook whose pages belong to
/// PDF pages. Ids are chosen by the caller so that two devices writing on
/// the same PDF page at once end up with the same page.
impl Notebook {
    /// Opens the notebook in `dir`, or creates it there with `id` and no
    /// pages. When the log already holds the document (from another
    /// device), it is used.
    pub(crate) fn open_or_create_with_id(
        log: Arc<CrdtLog>,
        dir: PathBuf,
        id: NotebookId,
        title: &str,
    ) -> Result<Self> {
        if dir.join(BOOK_FILE).is_file() {
            return Self::open(log, dir);
        }
        fs::create_dir_all(&dir).at(&dir)?;
        let notebook = Self::load(log, id.clone(), dir)?;
        if notebook.state.is_new() {
            notebook.import(&BookFile {
                id,
                title: title.to_owned(),
                direction: Direction::Ltr,
                created: now_ms(),
                layers: vec![Layer::main()],
                pages: Vec::new(),
                extra: serde_json::Map::new(),
            });
        }
        notebook.save()?;
        Ok(notebook)
    }

    /// Adds a page with this id, order key, size in pt and extra fields,
    /// unless the notebook lists it already. True when it was added.
    pub(crate) fn ensure_page(
        &self,
        id: &PageId,
        order: &str,
        width: f64,
        height: f64,
        extra: serde_json::Map<String, serde_json::Value>,
    ) -> Result<bool> {
        let listed = self
            .pages
            .contains_key(&self.state.doc.transact(), id.as_str());
        if listed {
            return Ok(false);
        }
        if self.log.has_doc(&super::page::page_doc_id(id))? {
            self.prepare_page_creation(id)?;
        } else {
            let page = self.create_owned_page(id, Some(width), Some(height))?;
            PageEditor::new(page, "", self.is_rtl()).save()?;
        }
        let mut extra = extra;
        extra.insert("width".into(), serde_json::json!(width));
        extra.insert("height".into(), serde_json::json!(height));
        let entry = PageEntry {
            id: id.clone(),
            order: order.to_owned(),
            size: "custom".to_owned(),
            orientation: Orientation::Portrait,
            template: None,
            bookmark: None,
            deleted_at: None,
            extra,
        };
        {
            let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
            insert_page(&self.pages, &mut txn, &entry);
        }
        Ok(true)
    }

    /// The unknown fields of a page entry.
    pub(crate) fn page_extra(&self, id: &PageId) -> serde_json::Map<String, serde_json::Value> {
        let txn = self.state.doc.transact();
        match self.pages.get(&txn, id.as_str()) {
            Some(Out::YMap(m)) => get_extra(&m, &txn, "extra"),
            _ => serde_json::Map::new(),
        }
    }

    /// Sets (or with `None` removes) one unknown field of a page entry.
    pub(crate) fn set_page_extra(
        &self,
        id: &PageId,
        key: &str,
        value: Option<serde_json::Value>,
    ) -> Result<()> {
        let mut extra = self.page_extra(id);
        match value {
            Some(v) => {
                extra.insert(key.to_owned(), v);
            }
            None => {
                extra.remove(key);
            }
        }
        let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
        let Some(Out::YMap(m)) = self.pages.get(&txn, id.as_str()) else {
            return Err(self.page_not_found(id));
        };
        match extra_any(&extra) {
            Some(any) => {
                m.insert(&mut txn, "extra", any);
            }
            None => {
                m.remove(&mut txn, "extra");
            }
        }
        Ok(())
    }
}

/// The asset `src`s (`assets/...`) anywhere in an object's JSON.
fn asset_srcs(value: &serde_json::Value) -> Vec<String> {
    let mut out = Vec::new();
    fn walk(v: &serde_json::Value, out: &mut Vec<String>) {
        match v {
            serde_json::Value::String(s) if crate::assets::is_asset_src(s) => out.push(s.clone()),
            serde_json::Value::Array(a) => a.iter().for_each(|x| walk(x, out)),
            serde_json::Value::Object(m) => m.values().for_each(|x| walk(x, out)),
            _ => {}
        }
    }
    walk(value, &mut out);
    out
}
