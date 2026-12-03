// SPDX-License-Identifier: GPL-3.0-or-later

//! Annotations of a PDF or EPUB (DOC-07): one Yrs document per source
//! document, `ann:<item id>`, mirrored to `File.pdf.md` / `Book.epub.md`
//! (see [`markdown`] and `docs/formats/annotation-format.md`).
//!
//! Document structure:
//!
//! - `meta` (map): `schema`, `kind` (`pdf` or `epub`), `created`,
//!   `frontmatter` (the user's own front matter lines), and import
//!   metadata (`source-url`, `saved`, `author`, `published`,
//!   `source-original`, `conversion-method`).
//! - `annotations` (map): id to a nested map with `kind`, `color`, `page`
//!   (from 0), `quads` (JSON), `cfi`, `chapter`, `locator`, `text`,
//!   `before`, `after`, `note` (Y.Text), `created`, `modified`.
//! - `bookmarks` (map): id to `{page, href, title, created}`.
//! - `outline` (map): the reader's own outline ("Your outline", DOC-04),
//!   id to `{title, level, page, href, created}`.
//! - `reader` (map): device id to `{page, href, cfi, progression, at}`.
//! - `form` (map): fully qualified field name to its value (DOC-15).
//! - `excerpts` (map): id to `{page, target, created}` (DOC-10).
//! - `free_text` (Y.Text): everything above the first `##`.
//! - `sections` (map): section key (`page:12`, `chapter:<href>`) to the free
//!   text under that heading outside annotation units.

pub mod markdown;

use std::collections::BTreeMap;
use std::sync::Arc;

use yrs::{
    Any, GetString, Map, MapPrelim, MapRef, Out, ReadTxn, Text, TextPrelim, TextRef, Transact,
    TransactionMut,
};

use crate::crdt::log::CrdtLog;
use crate::crdt::{DocState, SCHEMA, origin};
use crate::doc::{any_string, get_f64, get_i64, get_str};
use crate::error::Result;
use crate::ids::ItemId;

/// Document id of the annotations of the source document `item`.
pub fn ann_doc_id(item: &ItemId) -> String {
    format!("ann:{item}")
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum AnnKind {
    Highlight,
    Underline,
    Strikethrough,
    Note,
}

impl AnnKind {
    pub fn as_str(&self) -> &'static str {
        match self {
            AnnKind::Highlight => "highlight",
            AnnKind::Underline => "underline",
            AnnKind::Strikethrough => "strikethrough",
            AnnKind::Note => "note",
        }
    }

    pub fn parse(s: &str) -> AnnKind {
        match s {
            "underline" => AnnKind::Underline,
            "strikethrough" | "strikeout" => AnnKind::Strikethrough,
            "note" => AnnKind::Note,
            _ => AnnKind::Highlight,
        }
    }
}

/// One highlight or note.
#[derive(Clone, Debug, PartialEq)]
pub struct Annotation {
    pub id: String,
    pub kind: AnnKind,
    /// `#RRGGBBAA`.
    pub color: String,
    /// PDF page index, from 0.
    pub page: Option<u32>,
    /// Per line: x1, y1 (top left), x2, y2 (top right), x3, y3 (bottom
    /// left), x4, y4 (bottom right), visible page points, y down.
    pub quads: Vec<[f64; 8]>,
    /// EPUB CFI (range).
    pub cfi: Option<String>,
    /// EPUB chapter: the spine item's href.
    pub chapter: Option<String>,
    /// Readium locator as JSON, when the app gave one.
    pub locator: Option<String>,
    pub text: String,
    pub before: String,
    pub after: String,
    pub note: String,
    pub created_ms: i64,
    pub modified_ms: i64,
}

impl Annotation {
    /// An annotation with every field empty, for struct update syntax.
    pub fn empty() -> Self {
        Annotation {
            id: String::new(),
            kind: AnnKind::Highlight,
            color: String::new(),
            page: None,
            quads: Vec::new(),
            cfi: None,
            chapter: None,
            locator: None,
            text: String::new(),
            before: String::new(),
            after: String::new(),
            note: String::new(),
            created_ms: 0,
            modified_ms: 0,
        }
    }

    /// Top of the first quad, for ordering.
    pub fn top(&self) -> f64 {
        self.quads.first().map_or(0.0, |q| q[1].min(q[3]))
    }

    pub fn left(&self) -> f64 {
        self.quads.first().map_or(0.0, |q| q[0].min(q[4]))
    }
}

#[derive(Clone, Debug, PartialEq)]
pub struct Bookmark {
    pub id: String,
    pub page: Option<u32>,
    pub href: Option<String>,
    pub title: String,
    pub created_ms: i64,
}

/// An entry of the reader's own outline.
#[derive(Clone, Debug, PartialEq)]
pub struct OwnOutlineEntry {
    pub id: String,
    pub title: String,
    /// 1 for a top heading, up to 6.
    pub level: u8,
    pub page: Option<u32>,
    pub href: Option<String>,
    pub created_ms: i64,
}

/// A reading position.
#[derive(Clone, Debug, PartialEq)]
pub struct ReaderPos {
    pub device: String,
    pub page: Option<u32>,
    pub href: Option<String>,
    pub cfi: Option<String>,
    /// 0 to 1 in the whole document.
    pub progression: f64,
    pub at_ms: i64,
}

#[derive(Clone, Debug, PartialEq)]
pub struct Excerpt {
    pub id: String,
    pub page: u32,
    /// The note the excerpt went into, item path.
    pub target: String,
    pub created_ms: i64,
}

/// The annotation document of one PDF or EPUB.
pub struct AnnDoc {
    state: DocState,
    meta: MapRef,
    annotations: MapRef,
    bookmarks: MapRef,
    outline: MapRef,
    reader: MapRef,
    form: MapRef,
    excerpts: MapRef,
    sections: MapRef,
    free_text: TextRef,
}

impl std::fmt::Debug for AnnDoc {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(f, "AnnDoc({})", self.state.doc_id)
    }
}

/// Replaces the content of a Y.Text with the smallest edit.
fn set_text(txn: &mut TransactionMut, text: &TextRef, new: &str) {
    let old = text.get_string(txn);
    if old == new {
        return;
    }
    let a: Vec<u16> = old.encode_utf16().collect();
    let b: Vec<u16> = new.encode_utf16().collect();
    let mut start = a.iter().zip(&b).take_while(|(x, y)| x == y).count();
    // Never split a surrogate pair.
    while start > 0 && (0xDC00..0xE000).contains(&a.get(start).copied().unwrap_or(0)) {
        start -= 1;
    }
    let mut end = 0;
    while end < a.len() - start
        && end < b.len() - start
        && a[a.len() - 1 - end] == b[b.len() - 1 - end]
    {
        end += 1;
    }
    while end > 0 && (0xDC00..0xE000).contains(&a.get(a.len() - end).copied().unwrap_or(0)) {
        end -= 1;
    }
    let remove = (a.len() - start - end) as u32;
    if remove > 0 {
        text.remove_range(txn, start as u32, remove);
    }
    let insert = String::from_utf16_lossy(&b[start..b.len() - end]);
    if !insert.is_empty() {
        text.insert(txn, start as u32, &insert);
    }
}

fn nested(fields: Vec<(&str, Any)>) -> MapPrelim {
    MapPrelim::from_iter(
        fields
            .into_iter()
            .map(|(k, v)| (k.to_owned(), yrs::In::Any(v))),
    )
}

impl AnnDoc {
    pub(crate) fn load(log: &CrdtLog, doc_id: String) -> Result<Self> {
        let mut roots = None;
        let state = DocState::load(log, doc_id, |doc| {
            roots = Some((
                doc.get_or_insert_map("meta"),
                doc.get_or_insert_map("annotations"),
                doc.get_or_insert_map("bookmarks"),
                doc.get_or_insert_map("outline"),
                doc.get_or_insert_map("reader"),
                doc.get_or_insert_map("form"),
                doc.get_or_insert_map("excerpts"),
                doc.get_or_insert_map("sections"),
                doc.get_or_insert_text("free_text"),
            ));
        })?;
        let Some((
            meta,
            annotations,
            bookmarks,
            outline,
            reader,
            form,
            excerpts,
            sections,
            free_text,
        )) = roots
        else {
            unreachable!("roots are created by DocState::load");
        };
        Ok(AnnDoc {
            state,
            meta,
            annotations,
            bookmarks,
            outline,
            reader,
            form,
            excerpts,
            sections,
            free_text,
        })
    }

    pub fn doc_id(&self) -> &str {
        &self.state.doc_id
    }

    /// A document backed by an empty log in a temporary folder, which is
    /// never written (tests, previews of old versions).
    pub(crate) fn detached(doc_id: &str) -> Self {
        let dir = std::env::temp_dir().join(format!("inkstead-ann-{}", ulid::Ulid::generate()));
        let log = CrdtLog::new(dir, crate::ids::DeviceId::generate());
        Self::load(&log, doc_id.to_owned()).expect("empty log")
    }

    /// True when nothing was ever stored (no annotation file needed yet).
    pub fn is_empty(&self) -> bool {
        let txn = self.state.doc.transact();
        self.annotations.len(&txn) == 0
            && self.bookmarks.len(&txn) == 0
            && self.outline.len(&txn) == 0
            && self.form.len(&txn) == 0
            && self.excerpts.len(&txn) == 0
            && self.free_text.len(&txn) == 0
            && self.sections.len(&txn) == 0
            && get_str(&self.meta, &txn, "frontmatter").is_none_or(|s| s.is_empty())
            && crate::docann::markdown::IMPORT_KEYS
                .iter()
                .all(|k| get_str(&self.meta, &txn, k).is_none_or(|s| s.is_empty()))
    }

    /// Sets `schema`, `kind` and `created` the first time.
    pub(crate) fn init(&self, kind: &str, now: i64) {
        let txn = self.state.doc.transact();
        if get_i64(&self.meta, &txn, "schema").is_some() {
            return;
        }
        drop(txn);
        let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
        self.meta.insert(&mut txn, "schema", Any::from(SCHEMA));
        self.meta.insert(&mut txn, "kind", any_string(kind));
        self.meta.insert(&mut txn, "created", Any::from(now));
    }

    pub fn created(&self) -> i64 {
        get_i64(&self.meta, &self.state.doc.transact(), "created").unwrap_or(0)
    }

    pub fn meta_str(&self, key: &str) -> Option<String> {
        get_str(&self.meta, &self.state.doc.transact(), key)
    }

    pub(crate) fn set_meta_str(&self, key: &str, value: Option<&str>) {
        let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
        match value {
            Some(v) => {
                if get_str(&self.meta, &txn, key).as_deref() != Some(v) {
                    self.meta.insert(&mut txn, key, any_string(v));
                }
            }
            None => {
                self.meta.remove(&mut txn, key);
            }
        }
    }

    fn read_annotation<T: ReadTxn>(txn: &T, id: &str, m: &MapRef) -> Annotation {
        let quads: Vec<[f64; 8]> = get_str(m, txn, "quads")
            .and_then(|s| serde_json::from_str(&s).ok())
            .unwrap_or_default();
        let note = note_of(m, txn);
        Annotation {
            id: id.to_owned(),
            kind: AnnKind::parse(&get_str(m, txn, "kind").unwrap_or_default()),
            color: get_str(m, txn, "color").unwrap_or_else(|| "#FFE066FF".into()),
            page: get_i64(m, txn, "page").and_then(|p| u32::try_from(p).ok()),
            quads,
            cfi: get_str(m, txn, "cfi"),
            chapter: get_str(m, txn, "chapter"),
            locator: get_str(m, txn, "locator"),
            text: get_str(m, txn, "text").unwrap_or_default(),
            before: get_str(m, txn, "before").unwrap_or_default(),
            after: get_str(m, txn, "after").unwrap_or_default(),
            note,
            created_ms: get_i64(m, txn, "created").unwrap_or(0),
            modified_ms: get_i64(m, txn, "modified").unwrap_or(0),
        }
    }

    /// Every annotation, in id order.
    pub fn annotations(&self) -> Vec<Annotation> {
        let txn = self.state.doc.transact();
        let mut out: Vec<Annotation> = self
            .annotations
            .iter(&txn)
            .filter_map(|(id, v)| match v {
                Out::YMap(m) => Some(Self::read_annotation(&txn, id, &m)),
                _ => None,
            })
            .collect();
        out.sort_by(|a, b| a.id.cmp(&b.id));
        out
    }

    pub fn annotation(&self, id: &str) -> Option<Annotation> {
        let txn = self.state.doc.transact();
        match self.annotations.get(&txn, id) {
            Some(Out::YMap(m)) => Some(Self::read_annotation(&txn, id, &m)),
            _ => None,
        }
    }

    pub(crate) fn insert_annotation(&self, a: &Annotation) {
        let mut fields = vec![
            ("kind", any_string(a.kind.as_str())),
            ("color", any_string(&a.color)),
            (
                "quads",
                any_string(&serde_json::to_string(&a.quads).unwrap_or_else(|_| "[]".into())),
            ),
            ("text", any_string(&a.text)),
            ("before", any_string(&a.before)),
            ("after", any_string(&a.after)),
            ("created", Any::from(a.created_ms)),
            ("modified", Any::from(a.modified_ms)),
        ];
        if let Some(p) = a.page {
            fields.push(("page", Any::from(i64::from(p))));
        }
        for (key, value) in [
            ("cfi", &a.cfi),
            ("chapter", &a.chapter),
            ("locator", &a.locator),
        ] {
            if let Some(v) = value {
                fields.push((key, any_string(v)));
            }
        }
        let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
        let m = self
            .annotations
            .insert(&mut txn, a.id.as_str(), nested(fields));
        m.insert(&mut txn, "note", TextPrelim::new(a.note.as_str()));
    }

    /// Changes color and note. False when there is no such annotation.
    pub(crate) fn update_annotation(
        &self,
        id: &str,
        color: Option<&str>,
        note: Option<&str>,
        now: i64,
    ) -> bool {
        let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
        let Some(Out::YMap(m)) = self.annotations.get(&txn, id) else {
            return false;
        };
        Self::apply_update(&mut txn, &m, color, note, now);
        true
    }

    /// Like [`Self::update_annotation`], but only while the stored note is
    /// still `expected`, checked in the same transaction (CMT-8). `None`
    /// when there is no such annotation, `Some(false)` when its note changed
    /// since: then nothing is changed.
    pub(crate) fn update_annotation_if(
        &self,
        id: &str,
        color: Option<&str>,
        note: &str,
        expected: &str,
        now: i64,
    ) -> Option<bool> {
        let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
        let Some(Out::YMap(m)) = self.annotations.get(&txn, id) else {
            return None;
        };
        // The note as it's read everywhere else: Yrs text, or a plain string from older files (CMT-8).
        if note_of(&m, &txn) != expected {
            return Some(false);
        }
        Self::apply_update(&mut txn, &m, color, Some(note), now);
        Some(true)
    }

    fn apply_update(
        txn: &mut TransactionMut,
        m: &MapRef,
        color: Option<&str>,
        note: Option<&str>,
        now: i64,
    ) {
        let mut changed = false;
        if let Some(color) = color
            && get_str(m, &*txn, "color").as_deref() != Some(color)
        {
            m.insert(txn, "color", any_string(color));
            changed = true;
        }
        if let Some(note) = note {
            match m.get(&*txn, "note") {
                Some(Out::YText(t)) => {
                    if t.get_string(&*txn) != note {
                        set_text(txn, &t, note);
                        changed = true;
                    }
                }
                _ => {
                    m.insert(txn, "note", TextPrelim::new(note));
                    changed = true;
                }
            }
        }
        if changed {
            m.insert(txn, "modified", Any::from(now));
        }
    }

    /// Changes the kind of an annotation; false when there is none.
    pub(crate) fn set_annotation_kind(&self, id: &str, kind: AnnKind, now: i64) -> bool {
        let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
        let Some(Out::YMap(m)) = self.annotations.get(&txn, id) else {
            return false;
        };
        if get_str(&m, &txn, "kind").as_deref() != Some(kind.as_str()) {
            m.insert(&mut txn, "kind", any_string(kind.as_str()));
            m.insert(&mut txn, "modified", Any::from(now));
        }
        true
    }

    pub(crate) fn delete_annotation(&self, id: &str) -> bool {
        let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
        self.annotations.remove(&mut txn, id).is_some()
    }

    pub fn bookmarks(&self) -> Vec<Bookmark> {
        let txn = self.state.doc.transact();
        let mut out: Vec<Bookmark> = self
            .bookmarks
            .iter(&txn)
            .filter_map(|(id, v)| match v {
                Out::YMap(m) => Some(Bookmark {
                    id: id.to_owned(),
                    page: get_i64(&m, &txn, "page").and_then(|p| u32::try_from(p).ok()),
                    href: get_str(&m, &txn, "href"),
                    title: get_str(&m, &txn, "title").unwrap_or_default(),
                    created_ms: get_i64(&m, &txn, "created").unwrap_or(0),
                }),
                _ => None,
            })
            .collect();
        out.sort_by(|a, b| {
            a.page
                .cmp(&b.page)
                .then_with(|| a.created_ms.cmp(&b.created_ms))
                .then_with(|| a.id.cmp(&b.id))
        });
        out
    }

    pub(crate) fn set_bookmark(&self, b: &Bookmark) {
        let mut fields = vec![
            ("title", any_string(&b.title)),
            ("created", Any::from(b.created_ms)),
        ];
        if let Some(p) = b.page {
            fields.push(("page", Any::from(i64::from(p))));
        }
        if let Some(h) = &b.href {
            fields.push(("href", any_string(h)));
        }
        let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
        self.bookmarks
            .insert(&mut txn, b.id.as_str(), nested(fields));
    }

    pub(crate) fn remove_bookmark(&self, id: &str) -> bool {
        let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
        self.bookmarks.remove(&mut txn, id).is_some()
    }

    /// The reader's own outline, in page order.
    pub fn own_outline(&self) -> Vec<OwnOutlineEntry> {
        let txn = self.state.doc.transact();
        let mut out: Vec<OwnOutlineEntry> = self
            .outline
            .iter(&txn)
            .filter_map(|(id, v)| match v {
                Out::YMap(m) => Some(OwnOutlineEntry {
                    id: id.to_owned(),
                    title: get_str(&m, &txn, "title").unwrap_or_default(),
                    level: get_i64(&m, &txn, "level").map_or(1, |l| l.clamp(1, 6) as u8),
                    page: get_i64(&m, &txn, "page").and_then(|p| u32::try_from(p).ok()),
                    href: get_str(&m, &txn, "href"),
                    created_ms: get_i64(&m, &txn, "created").unwrap_or(0),
                }),
                _ => None,
            })
            .collect();
        out.sort_by(|a, b| {
            a.page
                .cmp(&b.page)
                .then_with(|| a.created_ms.cmp(&b.created_ms))
                .then_with(|| a.id.cmp(&b.id))
        });
        out
    }

    pub(crate) fn set_outline_entry(&self, e: &OwnOutlineEntry) {
        let mut fields = vec![
            ("title", any_string(&e.title)),
            ("level", Any::from(i64::from(e.level.clamp(1, 6)))),
            ("created", Any::from(e.created_ms)),
        ];
        if let Some(p) = e.page {
            fields.push(("page", Any::from(i64::from(p))));
        }
        if let Some(h) = &e.href {
            fields.push(("href", any_string(h)));
        }
        let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
        self.outline.insert(&mut txn, e.id.as_str(), nested(fields));
    }

    pub(crate) fn remove_outline_entry(&self, id: &str) -> bool {
        let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
        self.outline.remove(&mut txn, id).is_some()
    }

    /// Every device's position, newest first.
    pub fn positions(&self) -> Vec<ReaderPos> {
        let txn = self.state.doc.transact();
        let mut out: Vec<ReaderPos> = self
            .reader
            .iter(&txn)
            .filter_map(|(device, v)| match v {
                Out::YMap(m) => Some(ReaderPos {
                    device: device.to_owned(),
                    page: get_i64(&m, &txn, "page").and_then(|p| u32::try_from(p).ok()),
                    href: get_str(&m, &txn, "href"),
                    cfi: get_str(&m, &txn, "cfi"),
                    progression: get_f64(&m, &txn, "progression").unwrap_or(0.0),
                    at_ms: get_i64(&m, &txn, "at").unwrap_or(0),
                }),
                _ => None,
            })
            .collect();
        out.sort_by(|a, b| b.at_ms.cmp(&a.at_ms).then_with(|| a.device.cmp(&b.device)));
        out
    }

    /// The newest position of any device.
    pub fn latest_position(&self) -> Option<ReaderPos> {
        self.positions().into_iter().next()
    }

    pub(crate) fn set_position(&self, pos: &ReaderPos) {
        let mut fields = vec![
            ("progression", Any::from(pos.progression)),
            ("at", Any::from(pos.at_ms)),
        ];
        if let Some(p) = pos.page {
            fields.push(("page", Any::from(i64::from(p))));
        }
        if let Some(h) = &pos.href {
            fields.push(("href", any_string(h)));
        }
        if let Some(c) = &pos.cfi {
            fields.push(("cfi", any_string(c)));
        }
        let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
        self.reader
            .insert(&mut txn, pos.device.as_str(), nested(fields));
    }

    pub fn form_values(&self) -> BTreeMap<String, String> {
        let txn = self.state.doc.transact();
        self.form
            .iter(&txn)
            .filter_map(|(k, v)| match v {
                Out::Any(Any::String(s)) => Some((k.to_owned(), s.to_string())),
                Out::Any(Any::Bool(b)) => Some((k.to_owned(), b.to_string())),
                _ => None,
            })
            .collect()
    }

    pub(crate) fn set_form_value(&self, name: &str, value: &str) {
        let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
        if get_str(&self.form, &txn, name).as_deref() != Some(value) {
            self.form.insert(&mut txn, name, any_string(value));
        }
    }

    pub fn excerpts(&self) -> Vec<Excerpt> {
        let txn = self.state.doc.transact();
        let mut out: Vec<Excerpt> = self
            .excerpts
            .iter(&txn)
            .filter_map(|(id, v)| match v {
                Out::YMap(m) => Some(Excerpt {
                    id: id.to_owned(),
                    page: get_i64(&m, &txn, "page")
                        .and_then(|p| u32::try_from(p).ok())
                        .unwrap_or(0),
                    target: get_str(&m, &txn, "target").unwrap_or_default(),
                    created_ms: get_i64(&m, &txn, "created").unwrap_or(0),
                }),
                _ => None,
            })
            .collect();
        out.sort_by(|a, b| {
            a.created_ms
                .cmp(&b.created_ms)
                .then_with(|| a.id.cmp(&b.id))
        });
        out
    }

    pub(crate) fn add_excerpt(&self, e: &Excerpt) {
        let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
        self.excerpts.insert(
            &mut txn,
            e.id.as_str(),
            nested(vec![
                ("page", Any::from(i64::from(e.page))),
                ("target", any_string(&e.target)),
                ("created", Any::from(e.created_ms)),
            ]),
        );
    }

    pub(crate) fn remove_excerpt(&self, id: &str) -> bool {
        let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
        self.excerpts.remove(&mut txn, id).is_some()
    }

    pub(crate) fn remove_form_value(&self, name: &str) {
        let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
        self.form.remove(&mut txn, name);
    }

    pub fn free_text(&self) -> String {
        self.free_text.get_string(&self.state.doc.transact())
    }

    pub(crate) fn set_free_text(&self, text: &str) {
        let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
        set_text(&mut txn, &self.free_text, text);
    }

    pub fn sections(&self) -> BTreeMap<String, String> {
        let txn = self.state.doc.transact();
        self.sections
            .iter(&txn)
            .filter_map(|(k, v)| match v {
                Out::Any(Any::String(s)) => Some((k.to_owned(), s.to_string())),
                _ => None,
            })
            .collect()
    }

    pub(crate) fn set_section(&self, key: &str, text: &str) {
        let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
        if text.trim().is_empty() {
            self.sections.remove(&mut txn, key);
        } else if get_str(&self.sections, &txn, key).as_deref() != Some(text) {
            self.sections.insert(&mut txn, key, any_string(text));
        }
    }

    /// The newest change time of anything in the document (for the
    /// `modified` property), or `created`.
    pub fn modified(&self) -> i64 {
        let mut m = self.created();
        for a in self.annotations() {
            m = m.max(a.modified_ms).max(a.created_ms);
        }
        for b in self.bookmarks() {
            m = m.max(b.created_ms);
        }
        for e in self.excerpts() {
            m = m.max(e.created_ms);
        }
        m
    }

    #[allow(dead_code)]
    pub(crate) fn has_pending(&self) -> bool {
        self.state.has_pending()
    }

    pub(crate) fn flush(&self, log: &Arc<CrdtLog>) -> Result<()> {
        self.state.flush(log)
    }

    pub(crate) fn apply_logged(&self, update: &[u8]) -> Result<()> {
        self.state.apply_logged(update)
    }
}

/// The parts of a Readium Locator (JSON) the core uses. The apps pass a
/// Locator where the contract says `cfi` for EPUBs (Readium gives no CFI on
/// iOS); the core keeps the string as it is and only reads these fields.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct LocatorInfo {
    pub href: String,
    /// `locations.totalProgression`, else `locations.progression` (0..1).
    pub progression: Option<f64>,
    /// `locations.position`.
    pub position: Option<u64>,
    /// `locations.cfi`, when a reader gave one.
    pub cfi: Option<String>,
    pub highlight: String,
    pub before: String,
    pub after: String,
}

/// Reads a Readium Locator JSON string; `None` for anything else (a CFI).
pub fn locator_info(s: &str) -> Option<LocatorInfo> {
    let t = s.trim();
    if !t.starts_with('{') {
        return None;
    }
    let v: serde_json::Value = serde_json::from_str(t).ok()?;
    let loc = v.get("locations");
    let text = v.get("text");
    let s = |o: Option<&serde_json::Value>, k: &str| {
        o.and_then(|o| o.get(k))
            .and_then(serde_json::Value::as_str)
            .unwrap_or_default()
            .to_owned()
    };
    let f = |k: &str| {
        loc.and_then(|l| l.get(k))
            .and_then(serde_json::Value::as_f64)
    };
    Some(LocatorInfo {
        href: v
            .get("href")
            .and_then(serde_json::Value::as_str)
            .unwrap_or_default()
            .to_owned(),
        progression: f("totalProgression").or_else(|| f("progression")),
        position: loc
            .and_then(|l| l.get("position"))
            .and_then(serde_json::Value::as_u64),
        cfi: Some(s(loc, "cfi")).filter(|c| !c.is_empty()),
        highlight: s(text, "highlight"),
        before: s(text, "before"),
        after: s(text, "after"),
    })
}

/// A short annotation id: a letter and nine lowercase base-32 characters,
/// fit for an Obsidian block id (`^h01jbx4q8r`).
pub fn new_short_id(prefix: char) -> String {
    let ulid = ulid::Ulid::generate().to_string().to_lowercase();
    // Time (milliseconds, last digits) plus randomness.
    format!("{prefix}{}{}", &ulid[6..10], &ulid[20..26])
}

/// The named highlight colors (DOC-03) and their values.
pub const PALETTE: &[(&str, &str)] = &[
    ("yellow", "#FFE066FF"),
    ("green", "#A5D6A7FF"),
    ("blue", "#90CAF9FF"),
    ("pink", "#F48FB1FF"),
    ("orange", "#FFB74DFF"),
    ("red", "#EF9A9AFF"),
    ("purple", "#CE93D8FF"),
];

/// The palette name of a color, or the color as written.
pub fn color_name(hex: &str) -> String {
    let upper = hex.to_ascii_uppercase();
    PALETTE
        .iter()
        .find(|(_, v)| *v == upper || v[..7] == upper)
        .map(|(n, _)| (*n).to_owned())
        .unwrap_or(upper)
}

/// A color by palette name or hex, as `#RRGGBBAA`.
/// The palette name closest to a color (by RGB), for callout metadata
/// such as `[!quote|yellow]`; the exact color stays in the anchor.
pub fn nearest_color_name(hex: &str) -> String {
    let rgb = |h: &str| -> Option<[i32; 3]> {
        let h = h.trim_start_matches('#');
        let b = |i: usize| i32::from_str_radix(h.get(i..i + 2)?, 16).ok();
        Some([b(0)?, b(2)?, b(4)?])
    };
    let Some(c) = rgb(hex) else {
        return color_name(hex);
    };
    // Nearest hue: highlighter colors differ in hue far more than in
    // lightness.
    let hue = |[r, g, b]: [i32; 3]| -> i32 {
        let (max, min) = (r.max(g).max(b), r.min(g).min(b));
        if max == min {
            return 0;
        }
        let d = f64::from(max - min);
        let h = if max == r {
            f64::from(g - b) / d
        } else if max == g {
            2.0 + f64::from(b - r) / d
        } else {
            4.0 + f64::from(r - g) / d
        };
        ((h * 60.0).round() as i32).rem_euclid(360)
    };
    let hc = hue(c);
    PALETTE
        .iter()
        .filter_map(|(n, v)| {
            let d = (hue(rgb(v)?) - hc).abs();
            Some((d.min(360 - d), *n))
        })
        .min()
        .map_or_else(|| color_name(hex), |(_, n)| n.to_owned())
}

pub fn color_value(name: &str) -> Option<String> {
    let name = name.trim();
    if let Some((_, v)) = PALETTE.iter().find(|(n, _)| n.eq_ignore_ascii_case(name)) {
        return Some((*v).to_owned());
    }
    crate::ink::Color::parse(name)
        .ok()
        .map(|c| c.as_str().to_owned())
}

/// An annotation's note: Yrs text, or a plain string as older files have it. Every reader and the
/// expected-note check use this, so they agree on what the note is.
fn note_of<T: ReadTxn>(m: &MapRef, txn: &T) -> String {
    match m.get(txn, "note") {
        Some(Out::YText(t)) => t.get_string(txn),
        Some(Out::Any(Any::String(s))) => s.to_string(),
        _ => String::new(),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn short_ids_are_block_ids() {
        let a = new_short_id('h');
        assert_eq!(a.len(), 11);
        assert!(a.chars().all(|c| c.is_ascii_alphanumeric()));
        assert_ne!(a, new_short_id('h'));
    }

    #[test]
    fn colors_by_name() {
        assert_eq!(color_name("#ffe066ff"), "yellow");
        assert_eq!(color_name("#123456FF"), "#123456FF");
        assert_eq!(color_value("Green").as_deref(), Some("#A5D6A7FF"));
        assert_eq!(color_value("#123456").as_deref(), Some("#123456FF"));
    }

    #[test]
    fn a_note_stored_as_a_plain_string_is_the_note() {
        let doc = crate::crdt::new_doc();
        let anns = doc.get_or_insert_map("a");
        let mut txn = doc.transact_mut();
        let m = anns.insert(&mut txn, "h", nested(Vec::new()));
        m.insert(&mut txn, "note", any_string("CANARY-TEXT older"));
        // The expected-note check compares with this, as read_annotation does.
        assert_eq!(note_of(&m, &txn), "CANARY-TEXT older");
        let t = m.insert(&mut txn, "note", TextPrelim::new("newer"));
        assert_eq!(t.get_string(&txn), "newer");
        assert_eq!(note_of(&m, &txn), "newer");
    }

    /// CMT-8: a note stored as a plain string (older files) is what the expected-note check compares, so a change made
    /// against it is saved, and one made against anything else is refused.
    #[test]
    fn a_plain_string_note_is_checked_and_replaced() {
        let dir = tempfile::tempdir().unwrap();
        let data = tempfile::tempdir().unwrap();
        let lib = crate::Library::open_with(
            dir.path(),
            crate::OpenOptions {
                device_id: None,
                app_data_dir: Some(data.path().to_owned()),
                ..Default::default()
            },
        )
        .unwrap();
        let ann = AnnDoc::load(lib.log(), "ann-plain-note".into()).unwrap();
        {
            let mut txn = ann.state.doc.transact_mut();
            let m = ann.annotations.insert(
                &mut txn,
                "h1",
                nested(vec![("kind", any_string("highlight"))]),
            );
            m.insert(&mut txn, "note", any_string("older"));
        }
        assert_eq!(
            ann.update_annotation_if("h1", None, "mine", "CANARY-TEXT other", 1),
            Some(false)
        );
        assert_eq!(
            ann.update_annotation_if("h1", None, "mine", "older", 2),
            Some(true)
        );
        let txn = ann.state.doc.transact();
        let Some(Out::YMap(m)) = ann.annotations.get(&txn, "h1") else {
            panic!("the annotation is gone");
        };
        assert_eq!(note_of(&m, &txn), "mine");
    }

    #[test]
    fn set_text_keeps_surrogates_whole() {
        let doc = crate::crdt::new_doc();
        let t = doc.get_or_insert_text("t");
        let mut txn = doc.transact_mut();
        t.insert(&mut txn, 0, "a\u{1F600}b");
        set_text(&mut txn, &t, "a\u{1F601}b");
        assert_eq!(t.get_string(&txn), "a\u{1F601}b");
        set_text(&mut txn, &t, "");
        assert_eq!(t.get_string(&txn), "");
    }
}
