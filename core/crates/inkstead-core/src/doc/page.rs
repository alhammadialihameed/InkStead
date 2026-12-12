// SPDX-License-Identifier: GPL-3.0-or-later

//! An ink page: a Yrs document `page:<page-id>` mirrored to `<page-id>.inkj`.
//!
//! Document structure:
//!
//! - `meta` (map): `schema`, `width`, `height` (pt or null), `extra` and
//!   `pageExtra` (unknown top-level and `page` fields from an imported file).
//! - `strokes` (map): stroke id to a nested map with `d` (points, binary),
//!   `style`, `layer`, `z`, `created`, `author`, and optionally `xf`
//!   (transform) and `extra`. `d` never changes after the stroke is added;
//!   edits replace `style`, `xf`, `layer` or `z`, so concurrent edits of
//!   different fields all survive.
//! - `objects` (map): object id to a nested map with one key per field
//!   (see [`crate::objects::store`]). M1 documents hold whole objects as
//!   one value; those are converted on their first edit.

use std::path::PathBuf;
use std::sync::Arc;

use serde_json::Value;
use yrs::{Any, Map, MapPrelim, MapRef, Out, ReadTxn, Transact, TransactionMut};

use super::{any_string, extra_any, get_any, get_extra, get_f64, get_i64, get_str};
use crate::crdt::log::CrdtLog;
use crate::crdt::{DocState, SCHEMA, origin};
use crate::error::{Error, IoContext, Result};
use crate::ids::{LayerId, PageId, StrokeId};
use crate::ink::inkj::{InkjFile, PageHeader};
use crate::ink::{NewStroke, Stroke, StrokeStyle, points};
use crate::util::{any_to_json, json_to_any, now_ms};

/// Document id of a page.
pub fn page_doc_id(id: &PageId) -> String {
    format!("page:{id}")
}

/// An open ink page.
pub struct Page {
    id: PageId,
    path: std::sync::RwLock<PathBuf>,
    log: Arc<CrdtLog>,
    state: DocState,
    meta: MapRef,
    strokes: MapRef,
    objects: MapRef,
}

impl Page {
    fn load(log: Arc<CrdtLog>, id: PageId, path: PathBuf) -> Result<Self> {
        let mut roots = None;
        let state = DocState::load(&log, page_doc_id(&id), |doc| {
            roots = Some((
                doc.get_or_insert_map("meta"),
                doc.get_or_insert_map("strokes"),
                doc.get_or_insert_map("objects"),
            ));
        })?;
        let Some((meta, strokes, objects)) = roots else {
            unreachable!("roots are created by DocState::load");
        };
        Ok(Page {
            id,
            path: std::sync::RwLock::new(path),
            log,
            state,
            meta,
            strokes,
            objects,
        })
    }

    /// Opens a page. When the log has nothing for it yet but the `.inkj`
    /// file exists (a page made by another app, or a library copied without
    /// its `.inkstead/` folder), the file is imported.
    pub(crate) fn open(log: Arc<CrdtLog>, id: PageId, path: PathBuf) -> Result<Self> {
        Self::open_with_origin(log, id, path, origin::IMPORT)
    }

    /// A snapshot must never enqueue imported file content for sync.
    pub(crate) fn snapshot(log: Arc<CrdtLog>, id: PageId, path: PathBuf) -> Result<Self> {
        Self::open_with_origin(log, id, path, origin::REMOTE_LOGGED)
    }

    fn open_with_origin(
        log: Arc<CrdtLog>,
        id: PageId,
        path: PathBuf,
        source: &str,
    ) -> Result<Self> {
        let page = Self::load(log, id, path)?;
        if page.state.is_new() {
            let path = page.path();
            match crate::vault::files::read(&path) {
                Ok(bytes) => {
                    let file = InkjFile::parse(&bytes, &path)?;
                    if file.page.id != page.id {
                        return Err(Error::Format {
                            path: path.clone(),
                            message: format!("page id is {}, expected {}", file.page.id, page.id),
                        });
                    }
                    page.import(&file, source);
                }
                Err(e) if e.kind() == std::io::ErrorKind::NotFound => {}
                Err(e) => return Err(e).at(&path),
            }
        }
        Ok(page)
    }

    /// Creates a new empty page document.
    pub(crate) fn create(
        log: Arc<CrdtLog>,
        id: PageId,
        path: PathBuf,
        width: Option<f64>,
        height: Option<f64>,
    ) -> Result<Self> {
        let page = Self::load(log, id, path)?;
        page.import(
            &InkjFile::new(page.id.clone(), width, height),
            origin::IMPORT,
        );
        Ok(page)
    }

    /// Creates a page document from a file's header and content (M4: a
    /// handwriting block with its paper).
    pub(crate) fn create_from(log: Arc<CrdtLog>, file: &InkjFile, path: PathBuf) -> Result<Self> {
        if crate::vault::files::sealed_for(&path).is_some() {
            log.vault().add_sealed_book_key(file.page.id.as_str());
        }
        let page = Self::load(log, file.page.id.clone(), path)?;
        page.import(file, origin::IMPORT);
        Ok(page)
    }

    fn import(&self, file: &InkjFile, source: &str) {
        let mut txn = self.state.doc.transact_mut_with(source);
        let opt_f64 = |v: Option<f64>| v.map(Any::from).unwrap_or(Any::Null);
        self.meta.insert(&mut txn, "schema", Any::from(SCHEMA));
        self.meta
            .insert(&mut txn, "width", opt_f64(file.page.width));
        self.meta
            .insert(&mut txn, "height", opt_f64(file.page.height));
        if let Some(extra) = extra_any(&file.extra) {
            self.meta.insert(&mut txn, "extra", extra);
        }
        if let Some(extra) = extra_any(&file.page.extra) {
            self.meta.insert(&mut txn, "pageExtra", extra);
        }
        for stroke in &file.strokes {
            self.insert_stroke(&mut txn, stroke);
        }
        for object in &file.objects {
            if let Some(Value::String(_)) = object.get("id") {
                crate::objects::store::insert(&self.objects, &mut txn, object);
            }
        }
    }

    fn insert_stroke(&self, txn: &mut TransactionMut, stroke: &Stroke) {
        let style = serde_json::to_value(&stroke.style).unwrap_or(Value::Null);
        let mut fields: Vec<(&str, Any)> = vec![
            ("d", Any::from(points::encode_binary(&stroke.points))),
            ("style", json_to_any(&style)),
            ("layer", any_string(stroke.layer.as_str())),
            ("z", any_string(&stroke.z)),
            ("created", Any::from(stroke.created)),
            ("author", any_string(&stroke.author)),
        ];
        if let Some(xf) = stroke.transform {
            fields.push(("xf", transform_any(xf)));
        }
        if let Some(extra) = extra_any(&stroke.extra) {
            fields.push(("extra", extra));
        }
        self.strokes.insert(
            txn,
            stroke.id.as_str(),
            MapPrelim::from_iter(fields.into_iter().map(|(k, v)| (k, yrs::In::Any(v)))),
        );
    }

    pub fn id(&self) -> &PageId {
        &self.id
    }

    /// The `.inkj` file this page is written to.
    pub fn path(&self) -> PathBuf {
        self.path.read().unwrap_or_else(|e| e.into_inner()).clone()
    }

    /// Points the page at its file's new place (the notebook moved).
    pub(crate) fn relocate(&self, path: PathBuf) {
        *self.path.write().unwrap_or_else(|e| e.into_inner()) = path;
    }

    /// Paper width in pt, `None` when infinite.
    pub fn width(&self) -> Option<f64> {
        get_f64(&self.meta, &self.state.doc.transact(), "width")
    }

    /// Paper height in pt, `None` when infinite.
    pub fn height(&self) -> Option<f64> {
        get_f64(&self.meta, &self.state.doc.transact(), "height")
    }

    /// All strokes, sorted by `z`, then `id`. Strokes this version cannot
    /// read (written by a newer version) are left out but kept in the
    /// document.
    pub fn strokes(&self) -> Vec<Stroke> {
        let txn = self.state.doc.transact();
        let mut out: Vec<Stroke> = self
            .strokes
            .iter(&txn)
            .filter_map(|(key, value)| read_stroke(&txn, key, value))
            .collect();
        out.sort_by(|a, b| a.z.cmp(&b.z).then_with(|| a.id.cmp(&b.id)));
        out
    }

    pub fn stroke(&self, id: &StrokeId) -> Option<Stroke> {
        let txn = self.state.doc.transact();
        let value = self.strokes.get(&txn, id.as_str())?;
        read_stroke(&txn, id.as_str(), value)
    }

    pub fn stroke_count(&self) -> usize {
        self.strokes.len(&self.state.doc.transact()) as usize
    }

    /// Adds a committed stroke as one transaction and returns its id. The
    /// stroke goes on top of its layer.
    pub fn add_stroke(&self, new: NewStroke) -> Result<StrokeId> {
        if new.points.is_empty() {
            return Err(Error::InvalidArgument(
                "a stroke needs at least one point".into(),
            ));
        }
        if !(new.style.width.is_finite() && new.style.width > 0.0) {
            return Err(Error::InvalidArgument(
                "stroke width must be positive".into(),
            ));
        }
        let layer = new.layer.unwrap_or_else(LayerId::main);
        let top = {
            let txn = self.state.doc.transact();
            self.strokes
                .iter(&txn)
                .filter_map(|(_, value)| match value {
                    Out::YMap(m) => (get_str(&m, &txn, "layer").as_deref() == Some(layer.as_str()))
                        .then(|| get_str(&m, &txn, "z"))
                        .flatten(),
                    _ => None,
                })
                .filter(|z| crate::order::is_valid_key(z))
                .max()
        };
        let z = crate::order::key_after(top.as_deref())
            .map_err(|e| Error::InvalidArgument(e.to_string()))?;
        let stroke = Stroke {
            id: StrokeId::generate(),
            layer,
            z,
            style: new.style,
            created: now_ms(),
            author: self.log.device().to_string(),
            transform: None,
            points: new.points,
            extra: serde_json::Map::new(),
        };
        let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
        self.insert_stroke(&mut txn, &stroke);
        Ok(stroke.id)
    }

    /// Erases a whole stroke. Returns false when there was no such stroke.
    pub fn remove_stroke(&self, id: &StrokeId) -> bool {
        let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
        self.strokes.remove(&mut txn, id.as_str()).is_some()
    }

    fn stroke_map<T: ReadTxn>(&self, txn: &T, id: &StrokeId) -> Option<MapRef> {
        match self.strokes.get(txn, id.as_str())? {
            Out::YMap(m) => Some(m),
            _ => None,
        }
    }

    /// Replaces the style of a stroke (recolor, new width). Returns false
    /// when there was no such stroke.
    pub fn set_stroke_style(&self, id: &StrokeId, style: &StrokeStyle) -> bool {
        let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
        let Some(map) = self.stroke_map(&txn, id) else {
            return false;
        };
        let style = serde_json::to_value(style).unwrap_or(Value::Null);
        map.insert(&mut txn, "style", json_to_any(&style));
        true
    }

    /// Sets or clears the transform of a stroke (lasso move, scale,
    /// rotate). Returns false when there was no such stroke.
    pub fn set_stroke_transform(&self, id: &StrokeId, transform: Option<[f64; 6]>) -> bool {
        let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
        let Some(map) = self.stroke_map(&txn, id) else {
            return false;
        };
        match transform {
            Some(xf) => {
                map.insert(&mut txn, "xf", transform_any(xf));
            }
            None => {
                map.remove(&mut txn, "xf");
            }
        }
        true
    }

    /// The id written to `author` for strokes made here (this device).
    pub fn author(&self) -> String {
        self.log.device().to_string()
    }

    /// Changes the strokes `from` into the strokes `to` in one transaction:
    /// ids only in `from` are removed, ids only in `to` are inserted, and
    /// for ids in both only the fields that differ (`style`, `xf`, `z`,
    /// `layer`, `extra`) are set, so concurrent edits of other fields
    /// survive. A stroke in both lists that is no longer in the document
    /// (erased on another device) is not brought back.
    pub fn apply_diff(&self, from: &[Stroke], to: &[Stroke]) {
        let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
        for old in from {
            if !to.iter().any(|s| s.id == old.id) {
                self.strokes.remove(&mut txn, old.id.as_str());
            }
        }
        for new in to {
            let Some(old) = from.iter().find(|s| s.id == new.id) else {
                self.insert_stroke(&mut txn, new);
                continue;
            };
            let Some(map) = self.stroke_map(&txn, &new.id) else {
                continue;
            };
            if old.style != new.style {
                let style = serde_json::to_value(&new.style).unwrap_or(Value::Null);
                map.insert(&mut txn, "style", json_to_any(&style));
            }
            if old.transform != new.transform {
                match new.transform {
                    Some(xf) => {
                        map.insert(&mut txn, "xf", transform_any(xf));
                    }
                    None => {
                        map.remove(&mut txn, "xf");
                    }
                }
            }
            if old.z != new.z {
                map.insert(&mut txn, "z", any_string(&new.z));
            }
            if old.layer != new.layer {
                map.insert(&mut txn, "layer", any_string(new.layer.as_str()));
            }
            if old.points != new.points {
                // New points (Restyle, restore): the stroke is written again
                // as a whole.
                self.insert_stroke(&mut txn, new);
                continue;
            }
            if old.extra != new.extra {
                match extra_any(&new.extra) {
                    Some(extra) => {
                        map.insert(&mut txn, "extra", extra);
                    }
                    None => {
                        map.remove(&mut txn, "extra");
                    }
                }
            }
        }
    }

    /// Copies every stroke and object of `source` into this page with new
    /// stroke and object ids (duplicating a page, PAG-08). References
    /// between them (groups, anchors, connector ends, mirror pairs) follow
    /// the new ids.
    pub(crate) fn copy_content_from(&self, source: &Page) {
        let (strokes, objects) =
            crate::edit::fragment::renumber(source.strokes(), source.objects());
        let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
        for stroke in strokes {
            self.insert_stroke(&mut txn, &stroke);
        }
        for object in &objects {
            crate::objects::store::insert(&self.objects, &mut txn, object);
        }
    }

    /// Every object, in either CRDT form, keys sorted.
    pub fn objects(&self) -> Vec<crate::objects::ObjectJson> {
        crate::objects::store::read_all(&self.objects, &self.state.doc.transact())
    }

    /// True when the object is in the document.
    pub fn has_object(&self, id: &str) -> bool {
        self.objects.contains_key(&self.state.doc.transact(), id)
    }

    /// Changes the objects `from` into the objects `to` in one transaction,
    /// field by field, like [`Page::apply_diff`] does for strokes. An object
    /// in both lists that another device deleted is not brought back.
    pub fn apply_object_diff(
        &self,
        from: &[crate::objects::ObjectJson],
        to: &[crate::objects::ObjectJson],
    ) {
        use crate::objects::{id_of, store};
        let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
        for old in from {
            let id = id_of(old);
            if !to.iter().any(|o| id_of(o) == id)
                && let Some(id) = id
            {
                self.objects.remove(&mut txn, id);
            }
        }
        for new in to {
            let id = id_of(new);
            match from.iter().find(|o| id_of(o) == id) {
                None => store::insert(&self.objects, &mut txn, new),
                Some(old) => {
                    store::update(&self.objects, &mut txn, old, new);
                }
            }
        }
    }

    /// Splices typed text into a text box or table cell (UTF-16 offsets).
    pub fn splice_object_text(
        &self,
        current: &crate::objects::ObjectJson,
        cell: Option<&str>,
        start: u32,
        len: u32,
        text: &str,
    ) -> bool {
        let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
        crate::objects::store::splice_text(&self.objects, &mut txn, current, cell, start, len, text)
    }

    /// Sets the paper size (`None` for an infinite direction, whiteboards).
    pub(crate) fn set_size(&self, width: Option<f64>, height: Option<f64>) {
        let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
        let opt = |v: Option<f64>| v.map(Any::from).unwrap_or(Any::Null);
        self.meta.insert(&mut txn, "width", opt(width));
        self.meta.insert(&mut txn, "height", opt(height));
    }

    /// The page as an `.inkj` file.
    pub fn to_inkj(&self) -> InkjFile {
        let strokes = self.strokes();
        let txn = self.state.doc.transact();
        let objects = crate::objects::store::read_all(&self.objects, &txn);
        InkjFile {
            generator: crate::generator(),
            page: PageHeader {
                id: self.id.clone(),
                width: get_f64(&self.meta, &txn, "width"),
                height: get_f64(&self.meta, &txn, "height"),
                extra: get_extra(&self.meta, &txn, "pageExtra"),
            },
            strokes,
            objects,
            extra: get_extra(&self.meta, &txn, "extra"),
        }
    }

    /// True when there are changes not yet written to the log.
    pub fn has_unsaved_changes(&self) -> bool {
        self.state.has_pending()
    }

    /// Writes new changes to this device's log, then rewrites the `.inkj`
    /// file if its content changed.
    pub fn save(&self) -> Result<()> {
        self.save_inkj().map(drop)
    }

    /// The part of a save that needs the page: its `.inkj` content and the changes for the log are
    /// taken. The caller writes both (`PendingSave::write`).
    pub(crate) fn begin_save(
        &self,
    ) -> (PathBuf, InkjFile, crate::crdt::PendingFlush, Arc<CrdtLog>) {
        (
            self.path(),
            self.to_inkj(),
            self.state.take_flush(),
            self.log.clone(),
        )
    }

    /// [`Page::save`], returning the `.inkj` text.
    pub(crate) fn save_inkj(&self) -> Result<String> {
        self.state.flush(&self.log)?;
        let json = self.to_inkj().to_json();
        let path = self.path();
        self.write_file(&path, json.as_bytes())?;
        self.log.wrote_file(&path, json.as_bytes());
        Ok(json)
    }

    pub(crate) fn write_file(&self, path: &std::path::Path, bytes: &[u8]) -> Result<()> {
        self.log
            .write_document_file(&self.state.doc_id, path, bytes)
            .map(drop)
    }

    /// Sets the paper size if it differs (a restored version).
    pub(crate) fn set_size_if_changed(&self, width: Option<f64>, height: Option<f64>) {
        if self.width() != width || self.height() != height {
            self.set_size(width, height);
        }
    }

    /// State vector for sync (Yrs v1 encoding).
    pub fn state_vector(&self) -> Vec<u8> {
        self.state.state_vector()
    }

    /// Changes the holder of `state_vector` has not seen (Yrs v1 update).
    pub fn encode_since(&self, state_vector: &[u8]) -> Result<Vec<u8>> {
        self.state.encode_since(state_vector)
    }

    /// Applies an update from another device. It is written to this
    /// device's log on the next [`Page::save`].
    pub fn apply_update(&self, update: &[u8]) -> Result<()> {
        self.state.apply_remote(update)
    }

    /// Applies an update from another device that is already in the log.
    pub(crate) fn apply_logged(&self, update: &[u8]) -> Result<()> {
        self.state.apply_logged(update)
    }
}

fn transform_any(xf: [f64; 6]) -> Any {
    Any::Array(xf.iter().map(|v| Any::from(*v)).collect())
}

fn read_stroke<T: ReadTxn>(txn: &T, key: &str, value: Out) -> Option<Stroke> {
    let Out::YMap(map) = value else {
        return None;
    };
    let id = StrokeId::parse(key).ok()?;
    let points = match get_any(&map, txn, "d")? {
        Any::Buffer(bytes) => points::decode_binary(&bytes).ok()?,
        _ => return None,
    };
    let style: StrokeStyle =
        serde_json::from_value(any_to_json(&get_any(&map, txn, "style")?)).ok()?;
    let layer = LayerId::parse(&get_str(&map, txn, "layer")?).ok()?;
    let transform = match get_any(&map, txn, "xf") {
        Some(Any::Array(values)) if values.len() == 6 => {
            let mut xf = [0.0; 6];
            for (slot, v) in xf.iter_mut().zip(values.iter()) {
                *slot = match v {
                    Any::Number(n) => n.as_f64()?,
                    _ => return None,
                };
            }
            Some(xf)
        }
        _ => None,
    };
    Some(Stroke {
        id,
        layer,
        z: get_str(&map, txn, "z").unwrap_or_default(),
        style,
        created: get_i64(&map, txn, "created").unwrap_or(0),
        author: get_str(&map, txn, "author").unwrap_or_default(),
        transform,
        points,
        extra: get_extra(&map, txn, "extra"),
    })
}
