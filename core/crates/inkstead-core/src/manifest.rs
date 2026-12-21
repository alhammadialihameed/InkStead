// SPDX-License-Identifier: GPL-3.0-or-later

//! The manifest (SYN-01): one Yrs document per library that holds the
//! folder tree. Every folder, note, notebook and other file is an entry
//! with a stable item id, its name, its parent folder and its properties.
//! The readable folder on disk is written from it, and changes made on
//! disk are read back into it (see [`crate::materialize`]).
//!
//! Document `manifest`:
//!
//! - `meta` (map): `schema`, `migrated` (true once a folder scan filled
//!   the manifest).
//! - `entries` (map): item id to a nested map with `kind`, `name` (the
//!   file or folder name), `parent` (item id, `""` for the root),
//!   `created`, `createdBy`, `moved` (hybrid logical clock time of the last
//!   change of `parent`), and optionally `notebook` (the `book.json` id),
//!   `trashedAt`, `trashedSv`, `trashedBy`, `originalParent` and `blob`.
//!
//! Each property is its own key, so a rename on one device and a move on
//! another both apply; two renames of the same item end with one name on
//! every device.

use std::collections::{BTreeMap, BTreeSet, HashMap, HashSet};
use std::sync::Arc;

use yrs::{Any, In, Map, MapPrelim, MapRef, Out, ReadTxn, Transact};

use crate::crdt::log::CrdtLog;
use crate::crdt::{DocState, SCHEMA, origin};
use crate::doc::{any_string, get_any, get_bool, get_i64, get_str};
use crate::error::Result;
use crate::ids::ItemId;
use crate::paths;
use crate::tree::ItemKind;
use crate::util::safe_file_stem;

/// Document id of the manifest.
pub const MANIFEST_DOC: &str = "manifest";

/// Prefix of the entry fields that hold a notebook asset's blob reference.
const ASSET_PREFIX: &str = "asset:";

/// Prefix of the entry fields that hold a derived file's blob reference.
const DERIVED_PREFIX: &str = "derived:";

/// A file's content on the sync server (SYN-18).
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct BlobRef {
    /// Blob id, hex.
    pub id: String,
    pub size: u64,
}

/// One manifest entry.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Entry {
    pub id: ItemId,
    pub kind: ItemKind,
    /// File or folder name as chosen (`Plan.md`, `Biology.ink`, `Courses`).
    pub name: String,
    /// `None` for the root.
    pub parent: Option<ItemId>,
    pub created: i64,
    pub created_by: String,
    /// Hybrid logical clock time of the last move (or the creation).
    pub moved: String,
    /// For notebooks: the `book.json` id.
    pub notebook: Option<String>,
    pub trashed_at: Option<i64>,
    /// The state vectors of the item's documents when it was trashed, as
    /// JSON `{ docId: base64 }`.
    pub trashed_sv: Option<String>,
    pub trashed_by: Option<String>,
    pub original_parent: Option<ItemId>,
    pub blob: Option<BlobRef>,
    /// The ids of the contents `blob` came after, newest first.
    pub blob_was: Vec<String>,
    /// M9: folder color, folder symbol, notebook cover and pin.
    pub looks: Looks,
}

/// M9: how an item looks in the library (`crate::looks`). Each is its own
/// key of the entry, so a color chosen on one device and a pin on another
/// both apply.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Looks {
    /// `color`: a palette name for a folder (`blue`).
    pub color: Option<String>,
    /// `symbol`: a symbol name for a folder (`star`).
    pub symbol: Option<String>,
    /// `cover`: a notebook's cover (`page`, `builtin:<id>`, `image:assets/...`).
    pub cover: Option<String>,
    /// `pinned`: hybrid logical clock time of the pin, so pins sort by when
    /// they were made.
    pub pinned: Option<String>,
}

/// The entry keys of [`Looks`].
pub(crate) const LOOK_KEYS: [&str; 4] = ["color", "symbol", "cover", "pinned"];

impl Entry {
    pub fn new(
        kind: ItemKind,
        name: &str,
        parent: Option<ItemId>,
        device: &str,
        moved: String,
    ) -> Self {
        Entry {
            id: ItemId::generate(),
            kind,
            name: name.to_owned(),
            parent,
            created: crate::util::now_ms(),
            created_by: device.to_owned(),
            moved,
            notebook: None,
            trashed_at: None,
            trashed_sv: None,
            trashed_by: None,
            original_parent: None,
            blob: None,
            blob_was: Vec::new(),
            looks: Looks::default(),
        }
    }
}

fn read_entry<T: ReadTxn>(txn: &T, key: &str, value: Out) -> Option<Entry> {
    let Out::YMap(m) = value else { return None };
    let id = ItemId::parse(key).ok()?;
    let kind = ItemKind::parse(&get_str(&m, txn, "kind")?)?;
    let parent = get_str(&m, txn, "parent")
        .filter(|p| !p.is_empty())
        .and_then(|p| ItemId::parse(&p).ok());
    let blob = match get_any(&m, txn, "blob") {
        Some(Any::Map(map)) => {
            let id = match map.get("id") {
                Some(Any::String(s)) => s.to_string(),
                _ => String::new(),
            };
            let size = match map.get("size") {
                Some(Any::Number(n)) => n.as_f64().unwrap_or(0.0) as u64,
                _ => 0,
            };
            (!id.is_empty()).then_some(BlobRef { id, size })
        }
        _ => None,
    };
    let blob_was = match get_any(&m, txn, "blob") {
        Some(Any::Map(map)) => match map.get("was") {
            Some(Any::Array(ids)) => ids
                .iter()
                .filter_map(|v| match v {
                    Any::String(s) => Some(s.to_string()),
                    _ => None,
                })
                .collect(),
            _ => Vec::new(),
        },
        _ => Vec::new(),
    };
    Some(Entry {
        id,
        kind,
        name: get_str(&m, txn, "name").unwrap_or_default(),
        parent,
        created: get_i64(&m, txn, "created").unwrap_or(0),
        created_by: get_str(&m, txn, "createdBy").unwrap_or_default(),
        moved: get_str(&m, txn, "moved").unwrap_or_default(),
        notebook: get_str(&m, txn, "notebook"),
        trashed_at: get_i64(&m, txn, "trashedAt"),
        trashed_sv: get_str(&m, txn, "trashedSv"),
        trashed_by: get_str(&m, txn, "trashedBy"),
        original_parent: get_str(&m, txn, "originalParent")
            .filter(|p| !p.is_empty())
            .and_then(|p| ItemId::parse(&p).ok()),
        blob,
        blob_was,
        looks: Looks {
            color: get_str(&m, txn, "color").filter(|v| !v.is_empty()),
            symbol: get_str(&m, txn, "symbol").filter(|v| !v.is_empty()),
            cover: get_str(&m, txn, "cover").filter(|v| !v.is_empty()),
            pinned: get_str(&m, txn, "pinned").filter(|v| !v.is_empty()),
        },
    })
}

fn opt_id(id: &Option<ItemId>) -> Any {
    any_string(id.as_ref().map_or("", |i| i.as_str()))
}

fn blob_any(blob: &BlobRef) -> Any {
    let mut map = HashMap::new();
    map.insert("id".to_owned(), any_string(&blob.id));
    map.insert("size".to_owned(), Any::from(blob.size as f64));
    Any::Map(Arc::new(map))
}

/// A file item's blob reference, with the contents it came after.
fn file_blob_any(blob: &BlobRef, was: &[String]) -> Any {
    let mut map = HashMap::new();
    map.insert("id".to_owned(), any_string(&blob.id));
    map.insert("size".to_owned(), Any::from(blob.size as f64));
    if !was.is_empty() {
        let was: Vec<Any> = was.iter().map(|w| any_string(w)).collect();
        map.insert("was".to_owned(), Any::Array(was.into()));
    }
    Any::Map(Arc::new(map))
}

/// The manifest document of a library.
pub struct Manifest {
    state: DocState,
    meta: MapRef,
    entries: MapRef,
}

impl Manifest {
    pub(crate) fn load(log: &CrdtLog) -> Result<Self> {
        let mut roots = None;
        let state = DocState::load(log, MANIFEST_DOC.to_owned(), |doc| {
            roots = Some((
                doc.get_or_insert_map("meta"),
                doc.get_or_insert_map("entries"),
            ));
        })?;
        let Some((meta, entries)) = roots else {
            unreachable!("roots are created by DocState::load");
        };
        Ok(Manifest {
            state,
            meta,
            entries,
        })
    }

    /// True once a folder scan has filled the manifest (or another device's
    /// manifest arrived).
    pub fn is_migrated(&self) -> bool {
        let txn = self.state.doc.transact();
        get_bool(&self.meta, &txn, "migrated") == Some(true) || self.entries.len(&txn) > 0
    }

    pub(crate) fn mark_migrated(&self) {
        let mut txn = self.state.doc.transact_mut_with(origin::IMPORT);
        self.meta.insert(&mut txn, "schema", Any::from(SCHEMA));
        self.meta.insert(&mut txn, "migrated", Any::Bool(true));
    }

    /// Every entry.
    pub fn entries(&self) -> HashMap<ItemId, Entry> {
        let txn = self.state.doc.transact();
        self.entries
            .iter(&txn)
            .filter_map(|(k, v)| read_entry(&txn, k, v).map(|e| (e.id.clone(), e)))
            .collect()
    }

    pub fn entry(&self, id: &ItemId) -> Option<Entry> {
        let txn = self.state.doc.transact();
        let value = self.entries.get(&txn, id.as_str())?;
        read_entry(&txn, id.as_str(), value)
    }

    /// Adds entries in one transaction.
    pub(crate) fn add(&self, entries: &[Entry], origin_name: &str) {
        if entries.is_empty() {
            return;
        }
        let mut txn = self.state.doc.transact_mut_with(origin_name);
        for e in entries {
            let mut fields: Vec<(&str, Any)> = vec![
                ("kind", any_string(e.kind.as_str())),
                ("name", any_string(&e.name)),
                ("parent", opt_id(&e.parent)),
                ("created", Any::from(e.created)),
                ("createdBy", any_string(&e.created_by)),
                ("moved", any_string(&e.moved)),
            ];
            if let Some(nb) = &e.notebook {
                fields.push(("notebook", any_string(nb)));
            }
            if let Some(at) = e.trashed_at {
                fields.push(("trashedAt", Any::from(at)));
            }
            if let Some(sv) = &e.trashed_sv {
                fields.push(("trashedSv", any_string(sv)));
            }
            if let Some(by) = &e.trashed_by {
                fields.push(("trashedBy", any_string(by)));
            }
            if e.original_parent.is_some() {
                fields.push(("originalParent", opt_id(&e.original_parent)));
            }
            if let Some(blob) = &e.blob {
                fields.push(("blob", file_blob_any(blob, &e.blob_was)));
            }
            let looks = &e.looks;
            for (key, value) in LOOK_KEYS.into_iter().zip([
                &looks.color,
                &looks.symbol,
                &looks.cover,
                &looks.pinned,
            ]) {
                if let Some(v) = value {
                    fields.push((key, any_string(v)));
                }
            }
            self.entries.insert(
                &mut txn,
                e.id.as_str(),
                MapPrelim::from_iter(fields.into_iter().map(|(k, v)| (k, In::Any(v)))),
            );
        }
    }

    fn update(
        &self,
        id: &ItemId,
        origin_name: &str,
        f: impl FnOnce(&MapRef, &mut yrs::TransactionMut),
    ) -> bool {
        let mut txn = self.state.doc.transact_mut_with(origin_name);
        match self.entries.get(&txn, id.as_str()) {
            Some(Out::YMap(m)) => {
                f(&m, &mut txn);
                true
            }
            _ => false,
        }
    }

    pub(crate) fn set_name(&self, id: &ItemId, name: &str, origin_name: &str) -> bool {
        self.update(id, origin_name, |m, txn| {
            if get_str(m, txn, "name").as_deref() != Some(name) {
                m.insert(txn, "name", any_string(name));
            }
        })
    }

    pub(crate) fn set_parent(
        &self,
        id: &ItemId,
        parent: Option<&ItemId>,
        moved: &str,
        origin_name: &str,
    ) -> bool {
        self.update(id, origin_name, |m, txn| {
            m.insert(txn, "parent", any_string(parent.map_or("", |p| p.as_str())));
            m.insert(txn, "moved", any_string(moved));
        })
    }

    /// M6: changes an entry's kind (a text file becoming a text document).
    /// False when the entry is missing or already of that kind.
    pub(crate) fn set_kind(&self, id: &ItemId, kind: ItemKind, origin_name: &str) -> bool {
        let mut changed = false;
        self.update(id, origin_name, |m, txn| {
            if get_str(m, txn, "kind").as_deref() != Some(kind.as_str()) {
                m.insert(txn, "kind", any_string(kind.as_str()));
                changed = true;
            }
        });
        changed
    }

    /// M6: an extra string field of an entry (`capturedVia`). Other
    /// devices keep fields they do not know.
    pub(crate) fn set_extra(&self, id: &ItemId, key: &str, value: &str, origin_name: &str) -> bool {
        self.update(id, origin_name, |m, txn| {
            m.insert(txn, key, any_string(value));
        })
    }

    /// M9: sets (`Some`) or removes (`None`) one of the [`Looks`] keys.
    /// False when the entry is missing or the value is already so.
    pub(crate) fn set_look(
        &self,
        id: &ItemId,
        key: &str,
        value: Option<&str>,
        origin_name: &str,
    ) -> bool {
        debug_assert!(LOOK_KEYS.contains(&key));
        let mut changed = false;
        self.update(id, origin_name, |m, txn| {
            let now = get_str(m, txn, key).filter(|v| !v.is_empty());
            if now.as_deref() == value {
                return;
            }
            match value {
                Some(v) => {
                    m.insert(txn, key, any_string(v));
                }
                None => {
                    m.remove(txn, key);
                }
            }
            changed = true;
        });
        changed
    }

    /// M6: reads an extra string field of an entry.
    pub fn extra(&self, id: &ItemId, key: &str) -> Option<String> {
        let txn = self.state.doc.transact();
        match self.entries.get(&txn, id.as_str())? {
            Out::YMap(m) => get_str(&m, &txn, key),
            _ => None,
        }
    }

    /// M5: blob references of files derived from an item (recognized text
    /// next to a page, PDF or image), by file name relative to the folder
    /// that holds them. One field per file, `derived:<name>`; unlike
    /// assets, a newer result replaces the reference.
    pub(crate) fn derived(&self, id: &ItemId) -> BTreeMap<String, BlobRef> {
        let txn = self.state.doc.transact();
        let mut out = BTreeMap::new();
        let Some(Out::YMap(m)) = self.entries.get(&txn, id.as_str()) else {
            return out;
        };
        for (key, value) in m.iter(&txn) {
            let Some(name) = key.strip_prefix(DERIVED_PREFIX) else {
                continue;
            };
            if let Out::Any(Any::Map(map)) = value
                && let Some(Any::String(blob)) = map.get("id")
            {
                let size = match map.get("size") {
                    Some(Any::Number(n)) => n.as_f64().unwrap_or(0.0) as u64,
                    _ => 0,
                };
                out.insert(
                    name.to_owned(),
                    BlobRef {
                        id: blob.to_string(),
                        size,
                    },
                );
            }
        }
        out
    }

    pub(crate) fn set_derived(
        &self,
        id: &ItemId,
        refs: &[(String, BlobRef)],
        origin_name: &str,
    ) -> bool {
        self.update(id, origin_name, |m, txn| {
            for (name, blob) in refs {
                m.insert(txn, format!("{DERIVED_PREFIX}{name}"), blob_any(blob));
            }
        })
    }

    pub(crate) fn set_notebook(&self, id: &ItemId, notebook: &str, origin_name: &str) -> bool {
        self.update(id, origin_name, |m, txn| {
            if get_str(m, txn, "notebook").as_deref() != Some(notebook) {
                m.insert(txn, "notebook", any_string(notebook));
            }
        })
    }

    /// Sets the blob of a file item, which came after the contents `was`.
    pub(crate) fn set_file_blob(
        &self,
        id: &ItemId,
        blob: &BlobRef,
        was: &[String],
        origin_name: &str,
    ) -> bool {
        self.update(id, origin_name, |m, txn| {
            m.insert(txn, "blob", file_blob_any(blob, was));
        })
    }

    pub(crate) fn set_blob(&self, id: &ItemId, blob: Option<&BlobRef>, origin_name: &str) -> bool {
        self.update(id, origin_name, |m, txn| match blob {
            Some(b) => {
                m.insert(txn, "blob", blob_any(b));
            }
            None => {
                m.remove(txn, "blob");
            }
        })
    }

    /// The blob references of a notebook's assets, by `src`
    /// (`assets/<hash>.<ext>`). Each asset is its own field of the entry,
    /// `asset:<src>`, so devices adding different assets never overwrite
    /// each other's.
    pub(crate) fn assets(&self, id: &ItemId) -> BTreeMap<String, BlobRef> {
        let txn = self.state.doc.transact();
        let mut out = BTreeMap::new();
        let Some(Out::YMap(m)) = self.entries.get(&txn, id.as_str()) else {
            return out;
        };
        for (key, value) in m.iter(&txn) {
            let Some(src) = key.strip_prefix(ASSET_PREFIX) else {
                continue;
            };
            if let Out::Any(Any::Map(map)) = value
                && let Some(Any::String(blob)) = map.get("id")
            {
                let size = match map.get("size") {
                    Some(Any::Number(n)) => n.as_f64().unwrap_or(0.0) as u64,
                    _ => 0,
                };
                out.insert(
                    src.to_owned(),
                    BlobRef {
                        id: blob.to_string(),
                        size,
                    },
                );
            }
        }
        out
    }

    /// Assets of a notebook that were deleted (a recording in the trash,
    /// M5): their field holds `{gone: <Unix ms>}` instead of a reference,
    /// so no device gives them a new one or fetches them again.
    pub(crate) fn gone_assets(&self, id: &ItemId) -> BTreeSet<String> {
        let txn = self.state.doc.transact();
        let Some(Out::YMap(m)) = self.entries.get(&txn, id.as_str()) else {
            return BTreeSet::new();
        };
        m.iter(&txn)
            .filter_map(|(key, value)| {
                let src = key.strip_prefix(ASSET_PREFIX)?;
                match value {
                    Out::Any(Any::Map(map)) if map.contains_key("gone") => Some(src.to_owned()),
                    _ => None,
                }
            })
            .collect()
    }

    /// Marks an asset of the notebook item `id` deleted.
    pub(crate) fn set_asset_gone(
        &self,
        id: &ItemId,
        src: &str,
        at: i64,
        origin_name: &str,
    ) -> bool {
        self.update(id, origin_name, |m, txn| {
            let mut map = HashMap::new();
            map.insert("gone".to_owned(), Any::from(at as f64));
            m.insert(txn, format!("{ASSET_PREFIX}{src}"), Any::Map(Arc::new(map)));
        })
    }

    /// Removes an asset's field, so the blob pass gives it a reference
    /// again (a restored recording).
    pub(crate) fn clear_asset(&self, id: &ItemId, src: &str, origin_name: &str) -> bool {
        self.update(id, origin_name, |m, txn| {
            m.remove(txn, &format!("{ASSET_PREFIX}{src}"));
        })
    }

    /// Sets the blob references of assets of the notebook item `id`.
    pub(crate) fn set_assets(
        &self,
        id: &ItemId,
        refs: &[(String, BlobRef)],
        origin_name: &str,
    ) -> bool {
        self.update(id, origin_name, |m, txn| {
            for (src, blob) in refs {
                m.insert(txn, format!("{ASSET_PREFIX}{src}"), blob_any(blob));
            }
        })
    }

    pub(crate) fn trash(
        &self,
        id: &ItemId,
        at: i64,
        sv: &str,
        by: &str,
        original_parent: Option<&ItemId>,
        origin_name: &str,
    ) -> bool {
        self.update(id, origin_name, |m, txn| {
            m.insert(txn, "trashedAt", Any::from(at));
            m.insert(txn, "trashedSv", any_string(sv));
            m.insert(txn, "trashedBy", any_string(by));
            m.insert(
                txn,
                "originalParent",
                any_string(original_parent.map_or("", |p| p.as_str())),
            );
        })
    }

    /// Takes an item out of the trash, into `parent`.
    pub(crate) fn untrash(
        &self,
        id: &ItemId,
        parent: Option<&ItemId>,
        moved: &str,
        origin_name: &str,
    ) -> bool {
        self.update(id, origin_name, |m, txn| {
            for key in ["trashedAt", "trashedSv", "trashedBy", "originalParent"] {
                m.remove(txn, key);
            }
            m.insert(txn, "parent", any_string(parent.map_or("", |p| p.as_str())));
            m.insert(txn, "moved", any_string(moved));
        })
    }

    /// Removes entries for good.
    pub(crate) fn remove(&self, ids: &[ItemId], origin_name: &str) {
        if ids.is_empty() {
            return;
        }
        let mut txn = self.state.doc.transact_mut_with(origin_name);
        for id in ids {
            self.entries.remove(&mut txn, id.as_str());
        }
    }

    pub(crate) fn flush(&self, log: &CrdtLog) -> Result<()> {
        self.state.flush(log)
    }

    pub(crate) fn apply_logged(&self, update: &[u8]) -> Result<()> {
        self.state.apply_logged(update)
    }

    pub fn state_vector(&self) -> Vec<u8> {
        self.state.state_vector()
    }

    pub fn encode_since(&self, sv: &[u8]) -> Result<Vec<u8>> {
        self.state.encode_since(sv)
    }
}

/// Where each live item is: the folder tree computed from the manifest.
#[derive(Clone, Debug, Default)]
pub struct Tree {
    /// Item path of each live item.
    pub paths: HashMap<ItemId, String>,
    /// Item by path, compared without case.
    by_path: HashMap<String, ItemId>,
    /// Items in the trash (trashed themselves, not inside a trashed folder).
    pub trashed: Vec<ItemId>,
    /// Items whose move closed a cycle; they are shown in the root.
    pub cycle_breaks: Vec<ItemId>,
    pub entries: HashMap<ItemId, Entry>,
}

impl Tree {
    pub fn path(&self, id: &ItemId) -> Option<&str> {
        self.paths.get(id).map(String::as_str)
    }

    pub fn id_at(&self, path: &str) -> Option<&ItemId> {
        self.by_path.get(&path.to_lowercase())
    }

    pub fn entry(&self, id: &ItemId) -> Option<&Entry> {
        self.entries.get(id)
    }

    /// The live items at and below `path`.
    pub fn within(&self, path: &str) -> Vec<(&ItemId, &str)> {
        self.paths
            .iter()
            .filter(|(_, p)| paths::is_within(p, path))
            .map(|(id, p)| (id, p.as_str()))
            .collect()
    }

    /// The entry and every entry below it, live or not.
    pub fn subtree(&self, id: &ItemId) -> Vec<ItemId> {
        let mut children: HashMap<&ItemId, Vec<&ItemId>> = HashMap::new();
        for e in self.entries.values() {
            if let Some(p) = &e.parent {
                children.entry(p).or_default().push(&e.id);
            }
        }
        let mut out = Vec::new();
        let mut stack = vec![id];
        let mut seen = HashSet::new();
        while let Some(next) = stack.pop() {
            if !seen.insert(next) {
                continue;
            }
            out.push(next.clone());
            if let Some(list) = children.get(next) {
                stack.extend(list.iter().copied());
            }
        }
        out
    }
}

/// Makes a name from another device safe to use on disk: one path
/// component, no leading dot, and the extension its kind needs.
pub fn disk_name(kind: ItemKind, name: &str) -> String {
    let safe = |s: &str| safe_file_stem(&s.replace(['/', '\\'], "-"));
    match kind {
        ItemKind::Note => {
            let ext = if crate::vault::is_encrypted_path(name) {
                ".md.age"
            } else {
                ".md"
            };
            format!("{}{ext}", safe(crate::tree::note_stem(name)))
        }
        ItemKind::Notebook => {
            let stem = name.strip_suffix(".ink").unwrap_or(name);
            format!("{}.ink", safe(stem))
        }
        ItemKind::Folder | ItemKind::File | ItemKind::Text => safe(name),
        ItemKind::InkBlock => safe(name),
    }
}

pub(crate) fn numbered(kind: ItemKind, name: &str, n: usize) -> String {
    if n <= 1 {
        return name.to_owned();
    }
    let (stem, suffix) = match kind {
        ItemKind::Folder => (name, String::new()),
        ItemKind::Notebook => (name.strip_suffix(".ink").unwrap_or(name), ".ink".to_owned()),
        ItemKind::Note if crate::vault::is_encrypted_path(name) => {
            (crate::tree::note_stem(name), ".md.age".to_owned())
        }
        _ => match paths::split_ext(name) {
            (stem, Some(ext)) => (stem, format!(".{ext}")),
            (stem, None) => (stem, String::new()),
        },
    };
    format!("{stem} ({n}){suffix}")
}

/// Computes the tree: which items are live, their paths, and which moves
/// close a cycle (SYN-05: the move with the highest clock time is undone,
/// and that item shows in the root). Items whose parent is missing or not a
/// folder show in the root. Two items with the same name in one folder (made
/// on two devices at once) both stay; the younger one gets " (2)" on disk.
pub fn compute_tree(entries: HashMap<ItemId, Entry>) -> Tree {
    // Effective parents: missing parents and non-folders count as the root.
    let mut parent: HashMap<&ItemId, Option<&ItemId>> = HashMap::new();
    for e in entries.values() {
        let p = e.parent.as_ref().filter(|p| {
            entries
                .get(*p)
                .is_some_and(|pe| pe.kind == ItemKind::Folder)
        });
        parent.insert(&e.id, p);
    }
    // Break cycles.
    let mut cycle_breaks = Vec::new();
    let mut ids: Vec<&ItemId> = entries.keys().collect();
    ids.sort();
    for start in ids {
        let mut seen: Vec<&ItemId> = Vec::new();
        let mut at = start;
        loop {
            if let Some(pos) = seen.iter().position(|s| *s == at) {
                let cycle = &seen[pos..];
                let breaker = cycle
                    .iter()
                    .max_by(|a, b| {
                        entries[**a]
                            .moved
                            .cmp(&entries[**b].moved)
                            .then_with(|| a.cmp(b))
                    })
                    .copied();
                if let Some(b) = breaker {
                    parent.insert(b, None);
                    cycle_breaks.push(b.clone());
                }
                break;
            }
            seen.push(at);
            match parent.get(at).copied().flatten() {
                Some(p) => at = p,
                None => break,
            }
        }
    }
    // Liveness: neither the item nor a folder above it is trashed.
    let mut memo: HashMap<&ItemId, bool> = HashMap::new();
    for id in entries.keys() {
        let mut chain = Vec::new();
        let mut at = Some(id);
        let mut v = true;
        while let Some(cur) = at {
            if let Some(known) = memo.get(cur) {
                v = *known;
                break;
            }
            chain.push(cur);
            at = parent.get(cur).copied().flatten();
        }
        for c in chain.iter().rev() {
            if entries[*c].trashed_at.is_some() {
                v = false;
            }
            memo.insert(c, v);
        }
    }
    let trashed: Vec<ItemId> = entries
        .values()
        .filter(|e| e.trashed_at.is_some())
        .filter(|e| match parent.get(&e.id).copied().flatten() {
            Some(p) => memo.get(p).copied().unwrap_or(true),
            None => true,
        })
        .map(|e| e.id.clone())
        .collect();
    // Children per live folder, then names and paths from the root down.
    let mut children: BTreeMap<Option<&ItemId>, Vec<&Entry>> = BTreeMap::new();
    for e in entries.values() {
        if memo.get(&e.id).copied().unwrap_or(false) {
            children.entry(parent[&e.id]).or_default().push(e);
        }
    }
    let mut paths_out = HashMap::new();
    let mut by_path = HashMap::new();
    let mut queue: Vec<(Option<&ItemId>, String)> = vec![(None, String::new())];
    while let Some((folder, folder_path)) = queue.pop() {
        let Some(list) = children.get_mut(&folder) else {
            continue;
        };
        list.sort_by(|a, b| a.created.cmp(&b.created).then_with(|| a.id.cmp(&b.id)));
        let mut taken: HashSet<String> = HashSet::new();
        for e in list.iter() {
            let base = disk_name(e.kind, &e.name);
            let mut n = 1;
            let name = loop {
                let candidate = numbered(e.kind, &base, n);
                if taken.insert(candidate.to_lowercase()) {
                    break candidate;
                }
                n += 1;
            };
            let path = paths::join(&folder_path, &name);
            by_path.insert(path.to_lowercase(), e.id.clone());
            paths_out.insert(e.id.clone(), path.clone());
            if e.kind == ItemKind::Folder {
                queue.push((Some(&e.id), path));
            }
        }
    }
    Tree {
        paths: paths_out,
        by_path,
        trashed,
        cycle_breaks,
        entries,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn entry(kind: ItemKind, name: &str, parent: Option<&Entry>, moved: &str) -> Entry {
        let mut e = Entry::new(
            kind,
            name,
            parent.map(|p| p.id.clone()),
            "d-a",
            moved.into(),
        );
        e.created = moved.len() as i64;
        e
    }

    #[test]
    fn paths_names_and_cycles() {
        let a = entry(ItemKind::Folder, "A", None, "1");
        let b = entry(ItemKind::Folder, "B", Some(&a), "2");
        let note = entry(ItemKind::Note, "Plan.md", Some(&b), "3");
        let mut twin = entry(ItemKind::Note, "plan.md", Some(&b), "4");
        twin.created = 99;
        let mut bad = entry(ItemKind::Note, "../x", None, "5");
        bad.parent = Some(note.id.clone());
        let tree = compute_tree(
            [&a, &b, &note, &twin, &bad]
                .into_iter()
                .map(|e| (e.id.clone(), e.clone()))
                .collect(),
        );
        assert_eq!(tree.path(&note.id), Some("A/B/Plan.md"));
        assert_eq!(tree.path(&twin.id), Some("A/B/plan (2).md"));
        assert_eq!(tree.path(&bad.id), Some("Untitled..-x.md"));
        assert_eq!(tree.id_at("a/b/PLAN.md"), Some(&note.id));

        // A moved into B while B moved into A: the later move is undone.
        let mut a2 = a.clone();
        a2.parent = Some(b.id.clone());
        a2.moved = "9".into();
        let tree = compute_tree(
            [&a2, &b, &note]
                .into_iter()
                .map(|e| (e.id.clone(), e.clone()))
                .collect(),
        );
        assert_eq!(tree.cycle_breaks, vec![a.id.clone()]);
        assert_eq!(tree.path(&a.id), Some("A"));
        assert_eq!(tree.path(&note.id), Some("A/B/Plan.md"));

        // Trash hides the item and what is inside it.
        let mut b2 = b.clone();
        b2.trashed_at = Some(5);
        let tree = compute_tree(
            [&a, &b2, &note]
                .into_iter()
                .map(|e| (e.id.clone(), e.clone()))
                .collect(),
        );
        assert_eq!(tree.path(&a.id), Some("A"));
        assert!(tree.path(&b.id).is_none());
        assert!(tree.path(&note.id).is_none());
        assert_eq!(tree.trashed, vec![b.id.clone()]);
        assert_eq!(tree.subtree(&b.id).len(), 2);
    }
}
