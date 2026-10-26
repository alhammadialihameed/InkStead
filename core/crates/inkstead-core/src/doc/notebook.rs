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

use std::fs;
use std::path::{Path, PathBuf};
use std::sync::Arc;

use yrs::{Any, In, Map, MapPrelim, MapRef, Out, Transact, TransactionMut};

use super::page::Page;
use super::{any_string, extra_any, get_bool, get_extra, get_f64, get_i64, get_str};
use crate::book::{BookFile, Direction, Layer, PageEntry};
use crate::crdt::log::CrdtLog;
use crate::crdt::{DocState, SCHEMA, origin};
use crate::error::{Error, IoContext, Result};
use crate::ids::{LayerId, NotebookId, PageId};
use crate::ink::{Orientation, PaperSize};
use crate::util::{now_ms, write_if_changed};

/// File name of the notebook structure file.
pub const BOOK_FILE: &str = "book.json";
/// Extension of notebook folders.
pub const NOTEBOOK_EXTENSION: &str = "ink";

/// Document id of a notebook.
pub fn book_doc_id(id: &NotebookId) -> String {
    format!("book:{id}")
}

/// An open notebook.
pub struct Notebook {
    id: NotebookId,
    dir: PathBuf,
    log: Arc<CrdtLog>,
    state: DocState,
    meta: MapRef,
    layers: MapRef,
    pages: MapRef,
}

impl Notebook {
    fn load(log: Arc<CrdtLog>, id: NotebookId, dir: PathBuf) -> Result<Self> {
        let mut roots = None;
        let state = DocState::load(&log, book_doc_id(&id), |doc| {
            roots = Some((
                doc.get_or_insert_map("meta"),
                doc.get_or_insert_map("layers"),
                doc.get_or_insert_map("pages"),
            ));
        })?;
        let Some((meta, layers, pages)) = roots else {
            unreachable!("roots are created by DocState::load");
        };
        Ok(Notebook {
            id,
            dir,
            log,
            state,
            meta,
            layers,
            pages,
        })
    }

    /// Creates a notebook in `dir` (which must not exist yet) with one layer
    /// and one empty A4 portrait page, and saves it.
    pub(crate) fn create(log: Arc<CrdtLog>, dir: PathBuf, title: &str) -> Result<Self> {
        fs::create_dir(&dir).at(&dir)?;
        let book = BookFile {
            id: NotebookId::generate(),
            title: title.to_owned(),
            direction: Direction::Ltr,
            created: now_ms(),
            layers: vec![Layer::main()],
            pages: Vec::new(),
            extra: serde_json::Map::new(),
        };
        let notebook = Self::load(log, book.id.clone(), dir)?;
        notebook.import(&book);
        notebook.add_page(PaperSize::A4, Orientation::Portrait)?;
        notebook.save()?;
        Ok(notebook)
    }

    /// Opens the notebook in `dir`. Its id comes from `book.json`. When the
    /// log has nothing for that id yet, `book.json` is imported.
    pub(crate) fn open(log: Arc<CrdtLog>, dir: PathBuf) -> Result<Self> {
        let path = dir.join(BOOK_FILE);
        let bytes = fs::read(&path).at(&path)?;
        let book = BookFile::parse(&bytes, &path)?;
        let notebook = Self::load(log, book.id.clone(), dir)?;
        if notebook.state.is_new() {
            notebook.import(&book);
        }
        Ok(notebook)
    }

    fn import(&self, book: &BookFile) {
        let mut txn = self.state.doc.transact_mut_with(origin::IMPORT);
        self.meta.insert(&mut txn, "schema", Any::from(SCHEMA));
        self.meta.insert(&mut txn, "title", any_string(&book.title));
        self.meta
            .insert(&mut txn, "direction", any_string(book.direction.as_str()));
        self.meta
            .insert(&mut txn, "created", Any::from(book.created));
        if let Some(extra) = extra_any(&book.extra) {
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
    pub fn dir(&self) -> &Path {
        &self.dir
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
                Some(Layer {
                    id: LayerId::parse(key).ok()?,
                    name: get_str(&m, &txn, "name").unwrap_or_default(),
                    order: get_str(&m, &txn, "order").unwrap_or_default(),
                    visible: get_bool(&m, &txn, "visible").unwrap_or(true),
                    locked: get_bool(&m, &txn, "locked").unwrap_or(false),
                    opacity: get_f64(&m, &txn, "opacity").unwrap_or(1.0),
                    extra: get_extra(&m, &txn, "extra"),
                })
            })
            .collect();
        out.sort_by(|a, b| a.order.cmp(&b.order).then_with(|| a.id.cmp(&b.id)));
        out
    }

    /// Pages sorted by `order`, then `id`.
    pub fn pages(&self) -> Vec<PageEntry> {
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
                    extra: get_extra(&m, &txn, "extra"),
                })
            })
            .collect();
        out.sort_by(|a, b| a.order.cmp(&b.order).then_with(|| a.id.cmp(&b.id)));
        out
    }

    fn page_path(&self, id: &PageId) -> PathBuf {
        self.dir.join(format!("{id}.inkj"))
    }

    /// Appends a page and creates its empty `.inkj` file. The page list in
    /// `book.json` is written on the next [`Notebook::save`].
    pub fn add_page(&self, size: PaperSize, orientation: Orientation) -> Result<PageId> {
        let last = self
            .pages()
            .into_iter()
            .map(|p| p.order)
            .filter(|o| crate::order::is_valid_key(o))
            .max();
        let order = crate::order::key_after(last.as_deref())
            .map_err(|e| Error::InvalidArgument(e.to_string()))?;
        let id = PageId::generate();
        let (width, height) = size.dimensions(orientation);
        let page = Page::create(
            Arc::clone(&self.log),
            id.clone(),
            self.page_path(&id),
            Some(width),
            Some(height),
        )?;
        page.save()?;
        let entry = PageEntry {
            id: id.clone(),
            order,
            size: size.as_str().to_owned(),
            orientation,
            template: None,
            extra: serde_json::Map::new(),
        };
        let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
        insert_page(&self.pages, &mut txn, &entry);
        Ok(id)
    }

    /// Opens a page of this notebook.
    pub fn open_page(&self, id: &PageId) -> Result<Page> {
        let listed = self
            .pages
            .contains_key(&self.state.doc.transact(), id.as_str());
        if !listed {
            return Err(Error::NotFound(format!(
                "page {id} in notebook {}",
                self.id
            )));
        }
        Page::open(Arc::clone(&self.log), id.clone(), self.page_path(id))
    }

    /// The notebook as a `book.json` file.
    pub fn to_book(&self) -> BookFile {
        let layers = self.layers();
        let pages = self.pages();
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
            extra: get_extra(&self.meta, &txn, "extra"),
        }
    }

    pub fn has_unsaved_changes(&self) -> bool {
        self.state.has_pending()
    }

    /// Writes new changes to this device's log, then rewrites `book.json`
    /// if its content changed.
    pub fn save(&self) -> Result<()> {
        self.state.flush(&self.log)?;
        write_if_changed(
            &self.dir.join(BOOK_FILE),
            self.to_book().to_json().as_bytes(),
        )?;
        Ok(())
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
        self.state.apply_remote(update)
    }
}

fn nested(fields: Vec<(&'static str, Any)>) -> MapPrelim {
    MapPrelim::from_iter(fields.into_iter().map(|(k, v)| (k, In::Any(v))))
}

fn insert_layer(layers: &MapRef, txn: &mut TransactionMut, layer: &Layer) {
    let mut fields = vec![
        ("name", any_string(&layer.name)),
        ("order", any_string(&layer.order)),
        ("visible", Any::Bool(layer.visible)),
        ("locked", Any::Bool(layer.locked)),
        ("opacity", Any::from(layer.opacity)),
    ];
    if let Some(extra) = extra_any(&layer.extra) {
        fields.push(("extra", extra));
    }
    layers.insert(txn, layer.id.as_str(), nested(fields));
}

fn insert_page(pages: &MapRef, txn: &mut TransactionMut, page: &PageEntry) {
    let mut fields = vec![
        ("order", any_string(&page.order)),
        ("size", any_string(&page.size)),
        ("orientation", any_string(page.orientation.as_str())),
    ];
    if let Some(template) = &page.template {
        fields.push(("template", any_string(template)));
    }
    if let Some(extra) = extra_any(&page.extra) {
        fields.push(("extra", extra));
    }
    pages.insert(txn, page.id.as_str(), nested(fields));
}
