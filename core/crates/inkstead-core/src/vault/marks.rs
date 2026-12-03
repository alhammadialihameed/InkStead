// SPDX-License-Identifier: GPL-3.0-or-later

//! E5 (R-03): the lasting proof that someone chose to decrypt an item (E5g-1). It's its own synced record, never part
//! of the encryption setting. Entries are only ever added, so two devices' records merge as a union, and a setting
//! change can't remove them. A missing or lost entry can only keep an item sealed, never open it.
//!
//! Each entry is `<item>/sealed/<n>.<token>` or `<item>/opened/<n>.<token>`, numbered one past the highest known for
//! that item, with a token that keeps two devices' entries apart. An opening records the sealings it saw. An item is
//! opened only when one opening saw every sealing there is: a later sealing, or one made on another device that the
//! opening never saw, always wins (E5g-2).

use std::collections::HashSet;

use yrs::{Any, Map, MapRef, Transact};

use crate::crdt::log::CrdtLog;
use crate::crdt::{DocState, SCHEMA, origin};
use crate::error::Result;

/// The synced document of the marks. It's never sealed (`vault::item_of` gives no item for it), so it reads while
/// locked too, and it holds only item ids and generation numbers: never a title, a path or any text (R03v3-1).
pub(crate) const MARKS_DOC: &str = "marks:decrypted";

/// What the marks say about one item.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub(crate) enum SealState {
    /// Deliberately decrypted since its last sealing.
    Opened,
    /// Sealed, or nothing known: it stays sealed.
    Sealed,
}

struct Marks {
    state: DocState,
    meta: MapRef,
    marks: MapRef,
}

impl Marks {
    fn load(log: &CrdtLog) -> Result<Self> {
        let mut roots = None;
        let state = DocState::load(log, MARKS_DOC.to_owned(), |doc| {
            roots = Some((
                doc.get_or_insert_map("meta"),
                doc.get_or_insert_map("marks"),
            ));
        })?;
        let Some((meta, marks)) = roots else {
            unreachable!("roots are created by DocState::load");
        };
        Ok(Marks { state, meta, marks })
    }

    /// The marks of `item`: every sealing's key, what each opening saw of the sealings, and the highest generation.
    fn entries(&self, item: &str) -> (HashSet<String>, Vec<HashSet<String>>, u64) {
        let txn = self.state.doc.transact();
        let mut sealings = HashSet::new();
        let mut openings = Vec::new();
        let mut top = 0;
        for (key, value) in self.marks.iter(&txn) {
            let Some(rest) = key.strip_prefix(item).and_then(|r| r.strip_prefix('/')) else {
                continue;
            };
            let Some((kind, gen_token)) = rest.split_once('/') else {
                continue;
            };
            let n = gen_token
                .split_once('.')
                .map_or(gen_token, |(n, _)| n)
                .parse::<u64>()
                .unwrap_or(0);
            top = top.max(n);
            match kind {
                "sealed" => {
                    sealings.insert(key.to_owned());
                }
                "opened" => {
                    let seen = match value {
                        yrs::Out::Any(Any::String(s)) => s
                            .split('\n')
                            .filter(|k| !k.is_empty())
                            .map(str::to_owned)
                            .collect(),
                        _ => HashSet::new(),
                    };
                    openings.push(seen);
                }
                _ => {}
            }
        }
        (sealings, openings, top)
    }

    /// Opened only when one opening saw every sealing there is. A sealing that an opening didn't see (a later one, or
    /// one made on another device at the same time) always wins (E5g-2).
    fn is_opened(&self, item: &str) -> bool {
        let (sealings, openings, _) = self.entries(item);
        openings.iter().any(|seen| sealings.is_subset(seen))
    }

    fn add(&self, log: &CrdtLog, items: &[&str], kind: &str) -> Result<()> {
        let planned: Vec<(String, Any)> = items
            .iter()
            .map(|item| {
                let (sealings, _, top) = self.entries(item);
                let key = format!("{item}/{kind}/{}.{}", top + 1, unique_token());
                let value = if kind == "opened" {
                    // What this opening saw: every sealing known here now.
                    let mut seen: Vec<String> = sealings.into_iter().collect();
                    seen.sort();
                    Any::from(seen.join("\n"))
                } else {
                    Any::from(true)
                };
                (key, value)
            })
            .collect();
        {
            let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
            self.meta.insert(&mut txn, "schema", Any::from(SCHEMA));
            for (key, value) in planned {
                self.marks.insert(&mut txn, key, value);
            }
        }
        self.state.flush(log)
    }

    /// Every item that's opened now.
    fn opened(&self) -> HashSet<String> {
        let txn = self.state.doc.transact();
        let items: HashSet<String> = self
            .marks
            .iter(&txn)
            .filter_map(|(key, _)| key.split_once('/').map(|(item, _)| item.to_owned()))
            .collect();
        drop(txn);
        items
            .into_iter()
            .filter(|item| self.is_opened(item))
            .collect()
    }
}

/// A token that keeps two devices' marks of the same generation apart.
fn unique_token() -> String {
    static COUNTER: std::sync::atomic::AtomicU64 = std::sync::atomic::AtomicU64::new(0);
    let mut h = blake3::Hasher::new();
    h.update(&crate::util::now_ms().to_le_bytes());
    h.update(
        &COUNTER
            .fetch_add(1, std::sync::atomic::Ordering::SeqCst)
            .to_le_bytes(),
    );
    h.update(&std::process::id().to_le_bytes());
    h.update(format!("{:p}", &COUNTER).as_bytes());
    crate::util::hex(&h.finalize().as_bytes()[..8])
}

/// Tests only: the next opened mark for one of these items fails to save.
#[cfg(test)]
pub(crate) static FAIL_NEXT_OPENED: std::sync::Mutex<Vec<String>> =
    std::sync::Mutex::new(Vec::new());

/// Tests only: the next migration fails, for the test that it never fails an unlock.
#[cfg(test)]
pub(crate) static FAIL_MIGRATION: std::sync::Mutex<Vec<std::path::PathBuf>> =
    std::sync::Mutex::new(Vec::new());

/// Tests only: these items act as an app before E5 would: no marks are written for them.
#[cfg(test)]
pub(crate) static OLDER_APP_ITEMS: std::sync::Mutex<Vec<String>> =
    std::sync::Mutex::new(Vec::new());

#[cfg(test)]
pub(crate) fn is_older_app(item: &str) -> bool {
    older_app(&[item])
}

#[cfg(test)]
fn older_app(items: &[&str]) -> bool {
    let older = OLDER_APP_ITEMS.lock().unwrap_or_else(|e| e.into_inner());
    items.iter().any(|i| older.iter().any(|o| o == i))
}

/// Records that `items` were deliberately decrypted.
pub(crate) fn mark_opened(log: &CrdtLog, items: &[&str]) -> Result<()> {
    #[cfg(test)]
    if older_app(items) {
        return Ok(());
    }
    #[cfg(test)]
    {
        let mut fail = FAIL_NEXT_OPENED.lock().unwrap_or_else(|e| e.into_inner());
        if let Some(i) = fail.iter().position(|f| items.contains(&f.as_str())) {
            fail.remove(i);
            return Err(crate::error::Error::InvalidArgument(
                "test: the mark can't be saved".into(),
            ));
        }
    }
    Marks::load(log)?.add(log, items, "opened")
}

/// Records that `items` were sealed: an earlier decryption no longer allows plain.
pub(crate) fn mark_sealed(log: &CrdtLog, items: &[&str]) -> Result<()> {
    #[cfg(test)]
    if older_app(items) {
        return Ok(());
    }
    Marks::load(log)?.add(log, items, "sealed")
}

/// Runs a decryption, and records `items` as deliberately decrypted only once it has succeeded. A decryption that
/// fails leaves no proof behind, so other devices keep the items sealed.
pub(crate) fn opened_after<T>(
    log: &CrdtLog,
    items: &[&str],
    decrypt: impl FnOnce() -> Result<T>,
) -> Result<T> {
    let out = decrypt()?;
    mark_opened(log, items)?;
    Ok(out)
}

/// The keys of every sealing of `item` known here.
pub(crate) fn sealings(log: &CrdtLog, item: &str) -> Result<HashSet<String>> {
    Ok(Marks::load(log)?.entries(item).0)
}

/// True when `item` has any mark, sealed or opened. When the marks can't be read, true: nothing is assumed about it.
pub(crate) fn has_any_mark(log: &CrdtLog, item: &str) -> bool {
    match Marks::load(log) {
        Ok(marks) => {
            let (sealings, openings, _) = marks.entries(item);
            !sealings.is_empty() || !openings.is_empty()
        }
        Err(_) => true,
    }
}

/// The items the marks allow to be plain. When the marks can't be read, none: everything stays sealed.
pub(crate) fn opened_items(log: &CrdtLog) -> HashSet<String> {
    // Read again only when the marks' records changed (should 7). The revision covers the log's own paths, so two
    // libraries never share an entry.
    let Ok(revision) = log.doc_revision(MARKS_DOC) else {
        return HashSet::new();
    };
    {
        let cache = OPENED_CACHE.lock().unwrap_or_else(|e| e.into_inner());
        if let Some((_, opened)) = cache.iter().find(|(r, _)| *r == revision) {
            return opened.clone();
        }
    }
    let Ok(marks) = Marks::load(log) else {
        return HashSet::new();
    };
    let opened = marks.opened();
    let mut cache = OPENED_CACHE.lock().unwrap_or_else(|e| e.into_inner());
    cache.retain(|(r, _)| *r != revision);
    cache.push((revision, opened.clone()));
    if cache.len() > OPENED_CACHE_SIZE {
        cache.remove(0);
    }
    opened
}

/// The opened items of the last few marks revisions read.
static OPENED_CACHE: std::sync::Mutex<Vec<(u64, HashSet<String>)>> =
    std::sync::Mutex::new(Vec::new());
const OPENED_CACHE_SIZE: usize = 8;

/// What the marks allow for `item`, read from the log as it is now, with every device's marks that arrived. Anything
/// that can't be read counts as sealed.
pub(crate) fn seal_state(log: &CrdtLog, item: &str) -> SealState {
    if opened_items(log).contains(item) {
        SealState::Opened
    } else {
        SealState::Sealed
    }
}
