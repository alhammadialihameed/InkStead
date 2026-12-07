// SPDX-License-Identifier: GPL-3.0-or-later

//! Version history per note (ORG-12).
//!
//! A version is the whole text of a note at one moment, kept in the CRDT
//! log so it reaches every device through sync like any other change:
//!
//! - `hist:<item id>` lists the versions of a note: `versions` (map) holds
//!   one small map per version id (time, device, reason, hash and size),
//!   `names` (map) the names people gave versions, and `pruned` (map) the
//!   ids of versions that were cleaned up.
//! - `hist:<item id>:<version id>` holds the text itself, zstd-compressed,
//!   in `v.md`. It is written once and never changed.
//!
//! Each version has a document of its own so that a pruned version really
//! goes away: compaction leaves out the documents listed in `pruned`
//! (see [`Library::compact_log`]). Yrs keeps deleted content in merged
//! updates, so a text stored inside the list itself would stay in the log.
//!
//! The text is stored rather than a state vector into the note's own
//! history because the note documents garbage-collect deleted text: an old
//! state can't be rebuilt from them.
//!
//! Versions are written by the device that made the change: when a note is
//! first opened, after 10 minutes of editing, when it is closed, before a
//! large change (a restore, a paste or delete of more than 5,000
//! characters, a change made outside Inkstead) and after a restore.
//!
//! Notebook pages and the annotations of a PDF or EPUB keep versions the
//! same way, each page on its own (see [`pages`]): the text of a page
//! version is its `.inkj` file, `hist:<page id>` lists them. The
//! annotations of a document are kept as JSON in `hist:ann-<item id>`.

use std::collections::{HashMap, HashSet};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

use similar::{Algorithm, ChangeTag, TextDiff};
use ulid::Ulid;
use yrs::{Any, Map, MapRef, Out, ReadTxn, Transact, TransactionMut};

use crate::cache::Cache;
use crate::crdt::log::CrdtLog;
use crate::crdt::{DocState, load_plain, origin};
use crate::doc::note::note_doc_id;
use crate::doc::{any_string, get_str};
use crate::error::{Error, Result};
use crate::library::{ChangeKind, DEVICE_NAME_KEY, Library};
use crate::paths;
use crate::tree::{ItemKind, LibraryItem};
use crate::util::now_ms;

pub mod pages;

pub use pages::PageVersion;

const PREFIX: &str = "hist:";
const MINUTE_MS: i64 = 60_000;
const HOUR_MS: i64 = 60 * MINUTE_MS;
const DAY_MS: i64 = 24 * HOUR_MS;
/// A note being edited gets a version after this long.
pub const EDIT_INTERVAL_MS: i64 = 10 * MINUTE_MS;
/// A paste or delete this long (characters) saves a version first.
pub const LARGE_CHANGE: usize = 5_000;
/// Erasing more strokes than this at once saves a version first.
pub const LARGE_ERASE: usize = 100;
/// Most compressed text kept per note; the oldest unnamed versions go
/// first beyond it.
pub const MAX_BYTES: i64 = 16 * 1024 * 1024;
/// Most unnamed versions kept per note.
pub const MAX_VERSIONS: usize = 400;
/// Longest a word diff may take before it settles for a coarser one.
const DIFF_TIME: Duration = Duration::from_secs(1);

/// Why a version was saved.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum VersionReason {
    /// The note as it was when version history first saw it.
    First,
    /// After a stretch of editing, or when the note was closed.
    Edited,
    /// Just before a restore, a large paste or delete, or a change made
    /// outside Inkstead.
    BeforeChange,
    /// Right after an older version was restored.
    Restored,
    /// The file was changed outside Inkstead.
    External,
}

impl VersionReason {
    fn as_str(self) -> &'static str {
        match self {
            VersionReason::First => "first",
            VersionReason::Edited => "edited",
            VersionReason::BeforeChange => "before-change",
            VersionReason::Restored => "restored",
            VersionReason::External => "external",
        }
    }

    fn parse(s: &str) -> Self {
        match s {
            "first" => VersionReason::First,
            "before-change" => VersionReason::BeforeChange,
            "restored" => VersionReason::Restored,
            "external" => VersionReason::External,
            // Reasons from newer versions of the app read as edits.
            _ => VersionReason::Edited,
        }
    }
}

/// One saved version of a note.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct NoteVersion {
    /// `v-<ULID>`.
    pub id: String,
    pub time_ms: i64,
    pub device_id: String,
    /// The device's sync name; empty when it had none.
    pub device_name: String,
    /// True when this device saved it.
    pub this_device: bool,
    pub reason: VersionReason,
    /// A name given by the person ("Before the exam"). Named versions are
    /// never pruned.
    pub name: Option<String>,
    /// For [`VersionReason::Restored`]: the time of the version brought
    /// back.
    pub restored_from_ms: Option<i64>,
    /// Length of the text in UTF-16 code units.
    pub length: u32,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum DiffKind {
    Same,
    Added,
    Removed,
}

/// A run of text in a word diff.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct DiffSpan {
    pub kind: DiffKind,
    pub text: String,
}

/// The id of a version list, from the document it keeps versions of: a
/// note (`md:<item id>`), a notebook page (`page:<page id>`) or the
/// annotations of a document (`ann:<item id>`).
pub(crate) fn list_doc_id(doc: &str) -> Option<String> {
    if let Some(item) = doc.strip_prefix("md:") {
        item.starts_with("i-").then(|| format!("{PREFIX}{item}"))
    } else if let Some(page) = doc.strip_prefix("page:") {
        page.starts_with("p-").then(|| format!("{PREFIX}{page}"))
    } else if let Some(item) = doc.strip_prefix("ann:") {
        item.starts_with("i-")
            .then(|| format!("{PREFIX}ann-{item}"))
    } else {
        None
    }
}

fn text_doc_id(list_doc: &str, version: &str) -> String {
    format!("{list_doc}:{version}")
}

fn valid_version_id(id: &str) -> bool {
    id.strip_prefix("v-").is_some_and(|u| {
        !u.is_empty() && u.len() <= 64 && u.chars().all(|c| c.is_ascii_alphanumeric())
    })
}

fn hash(text: &str) -> String {
    let h = blake3::hash(text.as_bytes());
    h.to_hex()[..32].to_owned()
}

/// A version's entry in `versions`, as read.
#[derive(Clone, Debug)]
struct Entry {
    id: String,
    time_ms: i64,
    device: String,
    device_name: String,
    reason: VersionReason,
    hash: String,
    size: i64,
    length: u32,
    from_ms: Option<i64>,
}

fn read_entry(id: &str, value: &Any) -> Option<Entry> {
    let Any::Map(map) = value else {
        return None;
    };
    let s = |k: &str| match map.get(k) {
        Some(Any::String(s)) => s.to_string(),
        _ => String::new(),
    };
    let n = |k: &str| match map.get(k) {
        Some(Any::Number(n)) => n.as_i64().or_else(|| n.as_f64().map(|f| f as i64)),
        _ => None,
    };
    Some(Entry {
        id: id.to_owned(),
        time_ms: n("t")?,
        device: s("d"),
        device_name: s("n"),
        reason: VersionReason::parse(&s("r")),
        hash: s("h"),
        size: n("s").unwrap_or(0),
        length: n("l").unwrap_or(0).clamp(0, i64::from(u32::MAX)) as u32,
        from_ms: n("f"),
    })
}

fn entry_any(e: &Entry) -> Any {
    let mut map = HashMap::new();
    map.insert("t".to_owned(), Any::from(e.time_ms));
    map.insert("d".to_owned(), any_string(&e.device));
    map.insert("n".to_owned(), any_string(&e.device_name));
    map.insert("r".to_owned(), any_string(e.reason.as_str()));
    map.insert("h".to_owned(), any_string(&e.hash));
    map.insert("s".to_owned(), Any::from(e.size));
    map.insert("l".to_owned(), Any::from(i64::from(e.length)));
    if let Some(f) = e.from_ms {
        map.insert("f".to_owned(), Any::from(f));
    }
    Any::Map(Arc::new(map))
}

/// The version list of one note, loaded from the log.
struct List {
    state: DocState,
    versions: MapRef,
    names: MapRef,
    pruned: MapRef,
}

impl List {
    fn load(log: &CrdtLog, doc_id: String) -> Result<Self> {
        let mut roots = None;
        let state = DocState::load(log, doc_id, |doc| {
            roots = Some((
                doc.get_or_insert_map("versions"),
                doc.get_or_insert_map("names"),
                doc.get_or_insert_map("pruned"),
            ));
        })?;
        let Some((versions, names, pruned)) = roots else {
            unreachable!("roots are created by DocState::load");
        };
        Ok(List {
            state,
            versions,
            names,
            pruned,
        })
    }

    /// Every version, oldest first.
    fn entries<T: ReadTxn>(&self, txn: &T) -> Vec<Entry> {
        let mut out: Vec<Entry> = self
            .versions
            .iter(txn)
            .filter_map(|(id, v)| match v {
                Out::Any(any) => read_entry(id, &any),
                _ => None,
            })
            .collect();
        out.sort_by(|a, b| (a.time_ms, &a.id).cmp(&(b.time_ms, &b.id)));
        out
    }

    fn name<T: ReadTxn>(&self, txn: &T, id: &str) -> Option<String> {
        get_str(&self.names, txn, id).filter(|n| !n.is_empty())
    }

    fn pruned_ids<T: ReadTxn>(&self, txn: &T) -> Vec<String> {
        self.pruned.keys(txn).map(str::to_owned).collect()
    }

    fn remove(&self, txn: &mut TransactionMut, id: &str) {
        self.versions.remove(txn, id);
        self.names.remove(txn, id);
        self.pruned.insert(txn, id, Any::Bool(true));
    }

    /// Thins out old versions (ORG-12 retention): every version of the last
    /// 24 hours, then the newest one per hour up to 7 days, per day up to
    /// 30 days and per week up to a year. Named versions always stay, and
    /// so does the newest version. Beyond [`MAX_VERSIONS`] or [`MAX_BYTES`]
    /// the oldest unnamed versions go first. The result depends only on the
    /// list and `now`, so two devices pruning at once agree.
    fn prune(&self, txn: &mut TransactionMut, now: i64) {
        let entries = self.entries(txn);
        let Some(newest) = entries.last().map(|e| e.id.clone()) else {
            return;
        };
        let named: HashSet<String> = entries
            .iter()
            .filter(|e| self.name(txn, &e.id).is_some())
            .map(|e| e.id.clone())
            .collect();
        let mut buckets: HashSet<(u8, i64)> = HashSet::new();
        let mut keep: Vec<&Entry> = Vec::new();
        let mut drop: Vec<String> = Vec::new();
        // Newest first, so each bucket keeps its newest version.
        for e in entries.iter().rev() {
            let age = now - e.time_ms;
            let bucket = if age < DAY_MS {
                None
            } else if age < 7 * DAY_MS {
                Some((1, e.time_ms.div_euclid(HOUR_MS)))
            } else if age < 30 * DAY_MS {
                Some((2, e.time_ms.div_euclid(DAY_MS)))
            } else if age < 365 * DAY_MS {
                Some((3, e.time_ms.div_euclid(7 * DAY_MS)))
            } else {
                Some((4, e.time_ms))
            };
            let kept = e.id == newest
                || named.contains(&e.id)
                || match bucket {
                    None => true,
                    Some((4, _)) => false,
                    Some(b) => buckets.insert(b),
                };
            if kept {
                keep.push(e);
            } else {
                drop.push(e.id.clone());
            }
        }
        // Size limits, oldest unnamed first (`keep` is newest first).
        let mut count = keep.iter().filter(|e| !named.contains(&e.id)).count();
        let mut bytes: i64 = keep.iter().map(|e| e.size).sum();
        for e in keep.iter().rev() {
            if count <= MAX_VERSIONS && bytes <= MAX_BYTES {
                break;
            }
            if e.id == newest || named.contains(&e.id) {
                continue;
            }
            count -= 1;
            bytes -= e.size;
            drop.push(e.id.clone());
        }
        for id in drop {
            self.remove(txn, &id);
        }
    }
}

/// Reads the text of a version.
fn read_text(log: &CrdtLog, list_doc: &str, version: &str) -> Result<String> {
    let doc_id = text_doc_id(list_doc, version);
    let missing = || Error::NotFound(format!("version {version}"));
    let doc = load_plain(log, &doc_id)?.ok_or_else(missing)?;
    let v = doc.get_or_insert_map("v");
    let txn = doc.transact();
    let Some(Out::Any(Any::Buffer(bytes))) = v.get(&txn, "md") else {
        return Err(missing());
    };
    let raw = zstd::bulk::decompress(&bytes, 1 << 30).map_err(|e| Error::Crdt {
        doc: doc_id.clone(),
        message: format!("damaged version text: {e}"),
    })?;
    String::from_utf8(raw).map_err(|_| Error::Crdt {
        doc: doc_id,
        message: "version text is not UTF-8".into(),
    })
}

/// What this device knows about a note while it is being edited.
#[derive(Default)]
struct Session {
    /// Hash of the newest version, once looked up (`Some(None)`: none).
    last_hash: Option<Option<String>>,
    /// When the first change since the newest version was saved.
    dirty_since: Option<i64>,
}

/// Writes versions for this device. Shared by the library and the notes
/// it opens.
pub(crate) struct History {
    log: Arc<CrdtLog>,
    cache: Arc<Cache>,
    device: String,
    sessions: Mutex<HashMap<String, Session>>,
}

impl History {
    pub(crate) fn new(log: Arc<CrdtLog>, cache: Arc<Cache>, device: String) -> Self {
        History {
            log,
            cache,
            device,
            sessions: Mutex::default(),
        }
    }

    fn sessions(&self) -> std::sync::MutexGuard<'_, HashMap<String, Session>> {
        self.sessions.lock().unwrap_or_else(|e| e.into_inner())
    }

    fn latest_hash(&self, list_doc: &str) -> Result<Option<String>> {
        let list = List::load(&self.log, list_doc.to_owned())?;
        let txn = list.state.doc.transact();
        Ok(list.entries(&txn).pop().map(|e| e.hash))
    }

    /// Saves a version of `text` now. Returns its id.
    pub(crate) fn write(
        &self,
        list_doc: &str,
        text: &str,
        reason: VersionReason,
        from_ms: Option<i64>,
        now: i64,
    ) -> Result<String> {
        let id = format!("v-{}", Ulid::generate());
        let packed = zstd::bulk::compress(text.as_bytes(), 3).map_err(|e| Error::Crdt {
            doc: list_doc.to_owned(),
            message: format!("cannot compress a version: {e}"),
        })?;
        // The text first: a list entry must never point at nothing.
        let mut slot = None;
        let doc = DocState::load(&self.log, text_doc_id(list_doc, &id), |d| {
            slot = Some(d.get_or_insert_map("v"));
        })?;
        if let Some(v) = slot {
            let mut txn = doc.doc.transact_mut_with(origin::HISTORY);
            v.insert(&mut txn, "md", Any::Buffer(Arc::from(packed.as_slice())));
        }
        doc.flush(&self.log)?;
        let list = List::load(&self.log, list_doc.to_owned())?;
        let entry = Entry {
            id: id.clone(),
            time_ms: now,
            device: self.device.clone(),
            device_name: self.cache.get_str(DEVICE_NAME_KEY).unwrap_or_default(),
            reason,
            hash: hash(text),
            size: packed.len() as i64,
            length: text.encode_utf16().count() as u32,
            from_ms,
        };
        {
            let mut txn = list.state.doc.transact_mut_with(origin::HISTORY);
            list.versions
                .insert(&mut txn, id.as_str(), entry_any(&entry));
            list.prune(&mut txn, now);
        }
        list.state.flush(&self.log)?;
        for (doc, s) in self.sessions().iter_mut() {
            if list_doc_id(doc).as_deref() == Some(list_doc) {
                s.last_hash = Some(Some(entry.hash.clone()));
                s.dirty_since = None;
            }
        }
        Ok(id)
    }

    /// Saves a version when `text` differs from the newest one. True when
    /// it did.
    pub(crate) fn checkpoint(
        &self,
        note_doc: &str,
        text: &str,
        reason: VersionReason,
    ) -> Result<bool> {
        self.checkpoint_at(note_doc, text, reason, now_ms())
    }

    fn checkpoint_at(
        &self,
        note_doc: &str,
        text: &str,
        reason: VersionReason,
        now: i64,
    ) -> Result<bool> {
        let Some(list_doc) = list_doc_id(note_doc) else {
            return Ok(false);
        };
        let latest = self.latest_hash(&list_doc)?;
        let reason = if latest.is_none() {
            VersionReason::First
        } else {
            reason
        };
        let h = hash(text);
        // The newest by time, or the last one written here: another
        // device's clock may be ahead.
        let mine = self
            .sessions()
            .get(note_doc)
            .and_then(|s| s.last_hash.clone())
            .flatten();
        if latest.as_deref() == Some(h.as_str()) || mine.as_deref() == Some(h.as_str()) {
            return Ok(false);
        }
        self.write(&list_doc, text, reason, None, now)?;
        let mut sessions = self.sessions();
        let s = sessions.entry(note_doc.to_owned()).or_default();
        s.last_hash = Some(Some(h));
        s.dirty_since = None;
        Ok(true)
    }

    /// A note was opened for editing: a note with no versions gets its
    /// first one, so the state before any edit can come back.
    pub(crate) fn opened(&self, note_doc: &str, text: &str) -> Result<()> {
        self.opened_with(note_doc, || text.to_owned())
    }

    /// [`History::opened`], making the text only when it is needed.
    pub(crate) fn opened_with(&self, doc: &str, text: impl FnOnce() -> String) -> Result<()> {
        let note_doc = doc;
        let Some(list_doc) = list_doc_id(note_doc) else {
            return Ok(());
        };
        let latest = self.latest_hash(&list_doc)?;
        let latest = match latest {
            Some(h) => Some(h),
            None => {
                let text = text();
                self.write(&list_doc, &text, VersionReason::First, None, now_ms())?;
                Some(hash(&text))
            }
        };
        self.sessions()
            .entry(note_doc.to_owned())
            .or_default()
            .last_hash = Some(latest);
        Ok(())
    }

    /// A note was saved: once it has been changed for [`EDIT_INTERVAL_MS`]
    /// since the newest version, a version is saved.
    pub(crate) fn saved(&self, note_doc: &str, text: &str) -> Result<()> {
        self.saved_at(note_doc, text, now_ms())
    }

    fn saved_at(&self, note_doc: &str, text: &str, now: i64) -> Result<()> {
        let Some(list_doc) = list_doc_id(note_doc) else {
            return Ok(());
        };
        let known = self
            .sessions()
            .get(note_doc)
            .and_then(|s| s.last_hash.clone());
        let last = match known {
            Some(h) => h,
            None => self.latest_hash(&list_doc)?,
        };
        let h = hash(text);
        let due = {
            let mut sessions = self.sessions();
            let s = sessions.entry(note_doc.to_owned()).or_default();
            s.last_hash = Some(last.clone());
            if last.as_deref() == Some(h.as_str()) {
                s.dirty_since = None;
                false
            } else if last.is_none() {
                true
            } else {
                let since = *s.dirty_since.get_or_insert(now);
                now - since >= EDIT_INTERVAL_MS
            }
        };
        if due {
            let reason = if last.is_none() {
                VersionReason::First
            } else {
                VersionReason::Edited
            };
            self.write(&list_doc, text, reason, None, now)?;
        }
        Ok(())
    }

    /// True when `doc` has a version list.
    pub(crate) fn has_versions(&self, doc: &str) -> bool {
        let known = self
            .sessions()
            .get(doc)
            .and_then(|s| s.last_hash.clone())
            .flatten()
            .is_some();
        known || list_doc_id(doc).is_some_and(|list| self.log.has_doc(&list).unwrap_or(false))
    }

    /// True when `doc` was changed since its newest version and no version
    /// was saved for it yet.
    pub(crate) fn is_dirty(&self, doc: &str) -> bool {
        self.sessions()
            .get(doc)
            .is_some_and(|s| s.dirty_since.is_some())
    }

    /// Drops every version of a note deleted for good.
    pub(crate) fn forget(&self, note_doc: &str) -> Result<()> {
        let Some(list_doc) = list_doc_id(note_doc) else {
            return Ok(());
        };
        if !self.log.has_doc(&list_doc)? {
            return Ok(());
        }
        let list = List::load(&self.log, list_doc)?;
        {
            let mut txn = list.state.doc.transact_mut_with(origin::HISTORY);
            let ids: Vec<String> = list.versions.keys(&txn).map(str::to_owned).collect();
            for id in ids {
                list.remove(&mut txn, &id);
            }
        }
        list.state.flush(&self.log)?;
        self.sessions().remove(note_doc);
        Ok(())
    }
}

/// The versions in a list, newest first. Empty when the list is new.
///
/// The list and each version's text are separate documents, so another
/// device can have an entry before its text. Such a version is left out
/// until the text is here: every version listed can be opened.
pub(crate) fn versions_in(log: &CrdtLog, list_doc: &str) -> Result<Vec<NoteVersion>> {
    if !log.has_doc(list_doc)? {
        return Ok(Vec::new());
    }
    let list = List::load(log, list_doc.to_owned())?;
    let txn = list.state.doc.transact();
    let me = log.device().to_string();
    let mut entries = Vec::new();
    for e in list.entries(&txn).into_iter().rev() {
        if log.has_doc(&text_doc_id(list_doc, &e.id))? {
            entries.push(e);
        }
    }
    Ok(entries
        .into_iter()
        .map(|e| NoteVersion {
            name: list.name(&txn, &e.id),
            this_device: e.device == me,
            id: e.id,
            time_ms: e.time_ms,
            device_id: e.device,
            device_name: e.device_name,
            reason: e.reason,
            restored_from_ms: e.from_ms,
            length: e.length,
        })
        .collect())
}

/// The text of a version, after checking its id.
pub(crate) fn checked_text(log: &CrdtLog, list_doc: &str, version: &str) -> Result<String> {
    if !valid_version_id(version) {
        return Err(Error::InvalidArgument(format!(
            "{version:?} is not a version id"
        )));
    }
    read_text(log, list_doc, version)
}

/// Names a version in a list, or clears its name with an empty one.
pub(crate) fn name_in(log: &CrdtLog, list_doc: &str, version: &str, name: &str) -> Result<()> {
    let list = List::load(log, list_doc.to_owned())?;
    let name = name.trim();
    {
        let mut txn = list.state.doc.transact_mut_with(origin::LOCAL_UI);
        if list.versions.get(&txn, version).is_none() {
            return Err(Error::NotFound(format!("version {version}")));
        }
        if name.is_empty() {
            list.names.remove(&mut txn, version);
        } else {
            list.names.insert(&mut txn, version, any_string(name));
        }
    }
    list.state.flush(log)
}

/// The text documents of pruned versions, which compaction can leave out.
pub(crate) fn pruned_docs(log: &CrdtLog) -> Result<HashSet<String>> {
    let mut out = HashSet::new();
    for doc in log.doc_ids()? {
        let Some(rest) = doc.strip_prefix(PREFIX) else {
            continue;
        };
        if rest.contains(':') {
            continue;
        }
        // An encrypted note's history can't be read while locked; its
        // pruned versions go at the next unlocked compaction.
        let list = match List::load(log, doc.clone()) {
            Err(Error::Locked) => continue,
            other => other?,
        };
        let txn = list.state.doc.transact();
        for id in list.pruned_ids(&txn) {
            out.insert(text_doc_id(&doc, &id));
        }
    }
    Ok(out)
}

/// Word-level changes from `old` to `new`. Within a run of changes the
/// removed text comes first, then the added text; spaces between two
/// changed words belong to the change, so the result reads as whole
/// phrases rather than alternating words.
pub fn word_diff(old: &str, new: &str) -> Vec<DiffSpan> {
    let diff = TextDiff::configure()
        .algorithm(Algorithm::Myers)
        .deadline(Instant::now() + DIFF_TIME)
        .diff_words(old, new);
    let raw: Vec<(DiffKind, &str)> = diff
        .iter_all_changes()
        .map(|c| {
            let kind = match c.tag() {
                ChangeTag::Equal => DiffKind::Same,
                ChangeTag::Insert => DiffKind::Added,
                ChangeTag::Delete => DiffKind::Removed,
            };
            (kind, c.value())
        })
        .collect();
    let mut out: Vec<DiffSpan> = Vec::new();
    let mut removed = String::new();
    let mut added = String::new();
    let flush = |out: &mut Vec<DiffSpan>, removed: &mut String, added: &mut String| {
        for (kind, text) in [(DiffKind::Removed, removed), (DiffKind::Added, added)] {
            if !text.is_empty() {
                out.push(DiffSpan {
                    kind,
                    text: std::mem::take(text),
                });
            }
        }
    };
    for (i, &(kind, text)) in raw.iter().enumerate() {
        let changed = |k: Option<&(DiffKind, &str)>| k.is_some_and(|(k, _)| *k != DiffKind::Same);
        let gap = kind == DiffKind::Same
            && text.trim().is_empty()
            && i > 0
            && changed(raw.get(i - 1))
            && changed(raw.get(i + 1));
        match kind {
            _ if gap => {
                removed.push_str(text);
                added.push_str(text);
            }
            DiffKind::Removed => removed.push_str(text),
            DiffKind::Added => added.push_str(text),
            DiffKind::Same => {
                flush(&mut out, &mut removed, &mut added);
                match out.last_mut() {
                    Some(last) if last.kind == DiffKind::Same => last.text.push_str(text),
                    _ => out.push(DiffSpan {
                        kind,
                        text: text.to_owned(),
                    }),
                }
            }
        }
    }
    flush(&mut out, &mut removed, &mut added);
    out
}

impl Library {
    /// The version list of the note at `path`.
    fn version_list(&self, path: &str) -> Result<(String, String)> {
        let rel = paths::normalize(path)?;
        let id = self
            .item_id(&rel)
            .ok_or_else(|| Error::NotFound(format!("note {rel}")))?;
        let note_doc = note_doc_id(&id);
        let list_doc =
            list_doc_id(&note_doc).ok_or_else(|| Error::NotFound(format!("note {rel}")))?;
        Ok((rel, list_doc))
    }

    /// The saved versions of a note, newest first.
    pub fn note_versions(&self, path: &str) -> Result<Vec<NoteVersion>> {
        let (_, list_doc) = self.version_list(path)?;
        versions_in(self.log(), &list_doc)
    }

    /// The text of a version.
    pub fn version_text(&self, path: &str, version: &str) -> Result<String> {
        let (_, list_doc) = self.version_list(path)?;
        checked_text(self.log(), &list_doc, version)
    }

    /// What changed in a version, word by word, against the version saved
    /// before it. The oldest version is all `Same`.
    pub fn version_changes(&self, path: &str, version: &str) -> Result<Vec<DiffSpan>> {
        let versions = self.note_versions(path)?;
        let at = versions
            .iter()
            .position(|v| v.id == version)
            .ok_or_else(|| Error::NotFound(format!("version {version}")))?;
        let text = self.version_text(path, version)?;
        let before = match versions.get(at + 1) {
            Some(older) => self.version_text(path, &older.id)?,
            None => text.clone(),
        };
        Ok(word_diff(&before, &text))
    }

    /// Makes the note's text what it was in `version`. The change is a
    /// normal edit: it syncs to other devices, merges with their edits and
    /// can be undone. The note as it was is saved as a version first. An
    /// app with the note open reads its text again afterwards.
    pub fn restore_version(&self, path: &str, version: &str) -> Result<()> {
        let old = self.version_text(path, version)?;
        let from_ms = self
            .note_versions(path)?
            .into_iter()
            .find(|v| v.id == version)
            .map(|v| v.time_ms);
        let note = self.open_note(path)?;
        let now = note.text();
        if now == old {
            return Ok(());
        }
        let note_doc = note.doc_id();
        self.history
            .checkpoint(&note_doc, &now, VersionReason::BeforeChange)?;
        note.apply_edits(crate::merge::diff(&now, &old), origin::LOCAL_UI)?;
        note.save()?;
        if let Some(list_doc) = list_doc_id(&note_doc) {
            self.history
                .write(&list_doc, &old, VersionReason::Restored, from_ms, now_ms())?;
        }
        Ok(())
    }

    /// Creates a new Markdown note next to `path` holding the text of
    /// `version`, picking a free name ("Plan (2).md", "Plan (3).md", ...).
    /// The original note and its version history are left untouched.
    /// Encrypted notes fail closed with [`Error::Locked`] while the vault is
    /// locked, and their copies stay encrypted.
    pub fn copy_version(&self, path: &str, version: &str) -> Result<LibraryItem> {
        let rel = paths::normalize(path)?;
        let item = self.item(&rel)?;
        if item.kind != ItemKind::Note {
            return Err(Error::InvalidArgument(format!("{rel} is not a note")));
        }
        let encrypt = item.encrypted
            || crate::vault::is_encrypted_path(&rel)
            || self.in_encrypted_folder(&item.parent);
        if encrypt && !self.log().vault().is_unlocked() {
            return Err(Error::Locked);
        }
        let text = self.version_text(&rel, version)?;
        let _guard = self.lock_tree();
        let (parent, dir) = self.folder_dir(&item.parent)?;
        let new_rel =
            self.write_new_note_with(&parent, &dir, &item.name, text.as_bytes(), encrypt)?;
        self.index_refresh(&[new_rel.as_str()]);
        self.notify(ChangeKind::Tree, None);
        self.item(&new_rel)
    }

    /// Names a version ("Before the exam"), or clears its name with an
    /// empty one. Named versions are never pruned.
    pub fn name_version(&self, path: &str, version: &str, name: &str) -> Result<()> {
        let (_, list_doc) = self.version_list(path)?;
        name_in(self.log(), &list_doc, version, name)
    }

    /// Saves a version of the note if it changed since the newest one. The
    /// apps call it when a note is closed. True when a version was saved.
    pub fn checkpoint_note(&self, path: &str) -> Result<bool> {
        let rel = paths::normalize(path)?;
        let Some(note) = self.load_note(&rel)? else {
            return Err(Error::NotFound(format!("note {rel}")));
        };
        note.save()?;
        self.history
            .checkpoint(&note.doc_id(), &note.text(), VersionReason::Edited)
    }

    pub(crate) fn history(&self) -> &Arc<History> {
        &self.history
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn setup() -> (tempfile::TempDir, Library) {
        let dir = tempfile::tempdir().unwrap();
        let lib = Library::open(dir.path()).unwrap();
        (dir, lib)
    }

    #[test]
    fn opening_saves_the_first_version() {
        let (_dir, lib) = setup();
        let item = lib.create_note("", "Plan").unwrap();
        let note = lib.open_note(&item.path).unwrap();
        let versions = lib.note_versions(&item.path).unwrap();
        assert_eq!(versions.len(), 1);
        assert_eq!(versions[0].reason, VersionReason::First);
        assert!(versions[0].this_device);
        assert_eq!(
            lib.version_text(&item.path, &versions[0].id).unwrap(),
            note.text()
        );
        // Opening again saves nothing new.
        drop(note);
        lib.open_note(&item.path).unwrap();
        assert_eq!(lib.note_versions(&item.path).unwrap().len(), 1);
    }

    #[test]
    fn a_version_after_ten_minutes_of_editing() {
        let (_dir, lib) = setup();
        let item = lib.create_note("", "Plan").unwrap();
        let note = lib.open_note(&item.path).unwrap();
        let doc = note.doc_id();
        let h = lib.history();
        // After the first version, saved at the real time on opening.
        let t0 = now_ms() + DAY_MS;
        h.saved_at(&doc, "one", t0).unwrap();
        h.saved_at(&doc, "one two", t0 + 5 * MINUTE_MS).unwrap();
        assert_eq!(lib.note_versions(&item.path).unwrap().len(), 1);
        h.saved_at(&doc, "one two three", t0 + 10 * MINUTE_MS)
            .unwrap();
        let versions = lib.note_versions(&item.path).unwrap();
        assert_eq!(versions.len(), 2);
        assert_eq!(versions[0].reason, VersionReason::Edited);
        assert_eq!(
            lib.version_text(&item.path, &versions[0].id).unwrap(),
            "one two three"
        );
        // Unchanged since: nothing new, however long.
        h.saved_at(&doc, "one two three", t0 + 60 * MINUTE_MS)
            .unwrap();
        assert_eq!(lib.note_versions(&item.path).unwrap().len(), 2);
        // Closing saves the last state once.
        note.set_text("one two three four");
        assert!(lib.checkpoint_note(&item.path).unwrap());
        assert!(!lib.checkpoint_note(&item.path).unwrap());
        assert_eq!(lib.note_versions(&item.path).unwrap().len(), 3);
    }

    #[test]
    fn restore_is_an_edit_that_can_be_undone() {
        let (_dir, lib) = setup();
        let item = lib.create_note("", "Plan").unwrap();
        let note = lib.open_note(&item.path).unwrap();
        let first = note.text();
        let v1 = lib.note_versions(&item.path).unwrap()[0].id.clone();
        note.set_text("# Plan\n\nA long day 😀 with مرحبا\n");
        lib.checkpoint_note(&item.path).unwrap();
        lib.restore_version(&item.path, &v1).unwrap();
        // Byte-identical, in the document and the file.
        assert_eq!(note.text(), first);
        assert_eq!(
            std::fs::read_to_string(lib.root().join(&item.path)).unwrap(),
            first
        );
        let versions = lib.note_versions(&item.path).unwrap();
        assert_eq!(versions[0].reason, VersionReason::Restored);
        assert_eq!(
            versions[0].restored_from_ms,
            Some(versions.last().unwrap().time_ms)
        );
        assert!(note.undo());
        assert_eq!(note.text(), "# Plan\n\nA long day 😀 with مرحبا\n");
    }

    #[test]
    fn large_pastes_save_the_text_before() {
        let (_dir, lib) = setup();
        let item = lib.create_note("", "Plan").unwrap();
        let note = lib.open_note(&item.path).unwrap();
        note.insert(0, "kept ").unwrap();
        note.save().unwrap();
        let big = "x".repeat(LARGE_CHANGE + 1);
        note.insert(0, &big).unwrap();
        let versions = lib.note_versions(&item.path).unwrap();
        assert_eq!(versions[0].reason, VersionReason::BeforeChange);
        assert!(
            lib.version_text(&item.path, &versions[0].id)
                .unwrap()
                .starts_with("kept ")
        );
    }

    #[test]
    fn names_and_word_changes() {
        let (_dir, lib) = setup();
        let item = lib.create_note("", "Plan").unwrap();
        let note = lib.open_note(&item.path).unwrap();
        note.set_text("the quick fox");
        lib.checkpoint_note(&item.path).unwrap();
        note.set_text("the slow brown fox");
        lib.checkpoint_note(&item.path).unwrap();
        let versions = lib.note_versions(&item.path).unwrap();
        let changes = lib.version_changes(&item.path, &versions[0].id).unwrap();
        let removed: String = changes
            .iter()
            .filter(|s| s.kind == DiffKind::Removed)
            .map(|s| s.text.as_str())
            .collect();
        let added: String = changes
            .iter()
            .filter(|s| s.kind == DiffKind::Added)
            .map(|s| s.text.as_str())
            .collect();
        assert_eq!(removed, "quick");
        assert_eq!(added.trim(), "slow brown");
        lib.name_version(&item.path, &versions[1].id, " Before the exam ")
            .unwrap();
        let named = lib.note_versions(&item.path).unwrap();
        assert_eq!(named[1].name.as_deref(), Some("Before the exam"));
        lib.name_version(&item.path, &versions[1].id, "").unwrap();
        assert_eq!(lib.note_versions(&item.path).unwrap()[1].name, None);
        assert!(lib.name_version(&item.path, "v-NOPE", "x").is_err());
    }

    #[test]
    fn a_year_of_editing_stays_within_the_limits() {
        let (_dir, lib) = setup();
        let item = lib.create_note("", "Plan").unwrap();
        let note = lib.open_note(&item.path).unwrap();
        let doc = note.doc_id();
        let list_doc = list_doc_id(&doc).unwrap();
        let h = lib.history();
        let start = now_ms() + DAY_MS;
        let mut named = None;
        // Three versions a day for a year, one every 8 hours.
        let mut t = start;
        let mut n = 0;
        while t < start + 365 * DAY_MS {
            let id = h
                .write(
                    &list_doc,
                    &format!("text {n}"),
                    VersionReason::Edited,
                    None,
                    t,
                )
                .unwrap();
            if n == 10 {
                named = Some(id.clone());
                lib.name_version(&item.path, &id, "Before the exam")
                    .unwrap();
            }
            n += 1;
            t += 8 * HOUR_MS;
        }
        let versions = lib.note_versions(&item.path).unwrap();
        let now = t - 8 * HOUR_MS;
        // 24 h: 3, the week after: 3 a day, then one a day and one a week.
        assert!(
            versions.len() <= 3 + 6 * 3 + 24 + 49 + 1,
            "{}",
            versions.len()
        );
        assert!(versions.iter().any(|v| Some(&v.id) == named.as_ref()));
        let recent = versions.iter().filter(|v| now - v.time_ms < DAY_MS).count();
        assert_eq!(recent, 3);
        let mut weeks: Vec<i64> = versions
            .iter()
            .filter(|v| now - v.time_ms >= 30 * DAY_MS && v.name.is_none())
            .map(|v| v.time_ms.div_euclid(7 * DAY_MS))
            .collect();
        let before = weeks.len();
        weeks.dedup();
        assert_eq!(weeks.len(), before, "one version per week after 30 days");
        // Pruned texts leave the log on compaction.
        let pruned = pruned_docs(lib.log()).unwrap();
        // The written versions and the first one, from opening.
        assert_eq!(pruned.len(), n + 1 - versions.len());
        lib.compact_log().unwrap();
        let docs = lib.log().doc_ids().unwrap();
        assert!(pruned.iter().all(|d| !docs.contains(d)));
        for v in versions.iter().take(3) {
            lib.version_text(&item.path, &v.id).unwrap();
        }
    }

    #[test]
    fn the_size_limit_drops_the_oldest_first() {
        let (_dir, lib) = setup();
        let item = lib.create_note("", "Plan").unwrap();
        let note = lib.open_note(&item.path).unwrap();
        let list_doc = list_doc_id(&note.doc_id()).unwrap();
        let h = lib.history();
        let now = now_ms() + DAY_MS;
        for n in 0..(MAX_VERSIONS + 20) {
            h.write(
                &list_doc,
                &format!("v{n}"),
                VersionReason::Edited,
                None,
                now + n as i64,
            )
            .unwrap();
        }
        let versions = lib.note_versions(&item.path).unwrap();
        // Plus the first version from opening, which is the oldest.
        assert_eq!(versions.len(), MAX_VERSIONS);
        assert_eq!(
            lib.version_text(&item.path, &versions[0].id).unwrap(),
            format!("v{}", MAX_VERSIONS + 19)
        );
    }

    #[test]
    fn deleting_for_good_drops_the_history() {
        let (_dir, lib) = setup();
        let item = lib.create_note("", "Plan").unwrap();
        drop(lib.open_note(&item.path).unwrap());
        let entry = lib.trash_item(&item.path).unwrap();
        lib.delete_trash(&entry.id).unwrap();
        assert!(!pruned_docs(lib.log()).unwrap().is_empty());
    }

    #[test]
    fn word_diff_keeps_phrases_together() {
        let d = word_diff("# Plan\n", "Read chapter three and make cards\n");
        assert_eq!(
            d,
            vec![
                DiffSpan {
                    kind: DiffKind::Removed,
                    text: "# Plan".into()
                },
                DiffSpan {
                    kind: DiffKind::Added,
                    text: "Read chapter three and make cards".into()
                },
                DiffSpan {
                    kind: DiffKind::Same,
                    text: "\n".into()
                },
            ]
        );
        let d = word_diff("the quick fox jumps", "the slow brown fox jumps");
        let text = |k| {
            d.iter()
                .filter(|s| s.kind == k)
                .map(|s| s.text.as_str())
                .collect::<String>()
        };
        assert_eq!(text(DiffKind::Removed), "quick");
        assert_eq!(text(DiffKind::Added), "slow brown");
    }

    #[test]
    fn word_diff_marks_words() {
        let d = word_diff("a b c", "a x c");
        assert_eq!(
            d,
            vec![
                DiffSpan {
                    kind: DiffKind::Same,
                    text: "a ".into()
                },
                DiffSpan {
                    kind: DiffKind::Removed,
                    text: "b".into()
                },
                DiffSpan {
                    kind: DiffKind::Added,
                    text: "x".into()
                },
                DiffSpan {
                    kind: DiffKind::Same,
                    text: " c".into()
                },
            ]
        );
    }

    #[test]
    fn copy_version_creates_sibling_note_without_touching_original() {
        let (_dir, lib) = setup();
        lib.create_folder("", "School").unwrap();
        let item = lib.create_note("School", "Plan").unwrap();
        let note = lib.open_note(&item.path).unwrap();
        let v1_text = "# Plan\n\nFirst draft 😀 مرحبا\n";
        note.set_text(v1_text);
        lib.checkpoint_note(&item.path).unwrap();
        let v1 = lib.note_versions(&item.path).unwrap()[0].id.clone();

        let v2_text = "# Plan\n\nCurrent draft\n";
        note.set_text(v2_text);
        lib.checkpoint_note(&item.path).unwrap();
        let before_versions = lib.note_versions(&item.path).unwrap();

        let copy = lib.copy_version(&item.path, &v1).unwrap();
        assert_eq!(copy.parent, "School");
        assert_eq!(copy.path, "School/Plan (2).md");
        assert_eq!(copy.name, "Plan (2)");
        assert_eq!(copy.kind, ItemKind::Note);
        assert!(!copy.encrypted);
        assert_eq!(
            std::fs::read_to_string(lib.root().join(&copy.path)).unwrap(),
            v1_text
        );
        // Original note and its history are untouched.
        assert_eq!(note.text(), v2_text);
        assert_eq!(lib.note_versions(&item.path).unwrap(), before_versions);

        // Second copy gets the next free suffix.
        let copy2 = lib.copy_version(&item.path, &v1).unwrap();
        assert_eq!(copy2.path, "School/Plan (3).md");
        assert_eq!(copy2.name, "Plan (3)");

        // Error cases: missing version, non-note item.
        assert!(matches!(
            lib.copy_version(&item.path, "v-01ZZZZZZZZZZZZZZZZZZZZZZ"),
            Err(Error::NotFound(_))
        ));
        let book = lib.create_notebook_in("School", "Lab").unwrap();
        assert!(matches!(
            lib.copy_version(&book.path, &v1),
            Err(Error::InvalidArgument(_))
        ));
    }

    #[test]
    fn copy_version_encrypted_note_fails_closed_when_locked_and_stays_encrypted() {
        crate::set_work_factor_for_test(10);
        let dir = tempfile::tempdir().unwrap();
        let data = tempfile::tempdir().unwrap();
        let lib = Library::open_with(
            dir.path(),
            crate::OpenOptions {
                app_data_dir: Some(data.path().to_owned()),
                ..Default::default()
            },
        )
        .unwrap();
        lib.set_up_encryption("correct horse battery staple", false)
            .unwrap();
        let item = lib.create_note("", "Diary").unwrap();
        let diary = lib.encrypt_item(&item.path).unwrap();
        assert_eq!(diary.path, "Diary.md.age");
        let note = lib.open_note(&diary.path).unwrap();
        note.set_text("Secret draft one\n");
        lib.checkpoint_note(&diary.path).unwrap();
        let v1 = lib.note_versions(&diary.path).unwrap()[0].id.clone();
        note.set_text("Secret draft two\n");
        lib.checkpoint_note(&diary.path).unwrap();
        drop(note);

        // Locked: fails closed for both real and bogus version ids without writing files.
        lib.lock_encryption().unwrap();
        assert!(matches!(
            lib.copy_version(&diary.path, &v1),
            Err(Error::Locked)
        ));
        assert!(matches!(
            lib.copy_version(&diary.path, "v-NOPE"),
            Err(Error::Locked)
        ));
        assert!(!lib.root().join("Diary (2).md").exists());
        assert!(!lib.root().join("Diary (2).md.age").exists());

        // Unlocked: copy succeeds and remains encrypted.
        lib.unlock_encryption("correct horse battery staple")
            .unwrap();
        let copy = lib.copy_version(&diary.path, &v1).unwrap();
        assert_eq!(copy.path, "Diary (2).md.age");
        assert!(copy.encrypted);
        assert!(!lib.root().join("Diary (2).md").exists());
        let opened = lib.open_note(&copy.path).unwrap();
        assert_eq!(opened.text(), "Secret draft one\n");
        drop(opened);

        // Re-locking protects the copy too.
        lib.lock_encryption().unwrap();
        assert!(matches!(lib.open_note(&copy.path), Err(Error::Locked)));
    }
}
