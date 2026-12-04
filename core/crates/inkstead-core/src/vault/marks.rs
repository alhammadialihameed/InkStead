// SPDX-License-Identifier: GPL-3.0-or-later

//! E5 (R-03): the lasting proof that someone chose to decrypt an item (E5g-1). It's its own synced record, never part
//! of the encryption setting. Entries are only ever added, so two devices' records merge as a union, and a setting
//! change can't remove them. A missing or lost entry can only keep an item sealed, never open it.
//!
//! Each entry is `<item>/sealed/<n>.<token>` or `<item>/opened/<n>.<token>`, numbered one past the highest known for
//! that item, with a token that keeps two devices' entries apart. An opening records the sealings it saw. An item is
//! opened only when one opening saw every sealing there is: a later sealing, or one made on another device that the
//! opening never saw, always wins (E5g-2).

use std::collections::{HashMap, HashSet};

use yrs::{Any, Map, MapRef, Transact};

use crate::crdt::log::{CrdtLog, MigrationCandidate};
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
    /// The marks of `item`: every sealing's key; for each opening, the sealings it saw and the digests of the sealed
    /// records it saw; and the highest generation.
    #[allow(clippy::type_complexity)]
    fn entries(&self, item: &str) -> (HashSet<String>, Vec<(HashSet<String>, HashSet<u64>)>, u64) {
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
                    // One line per sealing key it saw, and `#` and a digest per sealed record it saw.
                    let mut seen = HashSet::new();
                    let mut digests = HashSet::new();
                    if let yrs::Out::Any(Any::String(s)) = value {
                        for line in s.split('\n').filter(|l| !l.is_empty()) {
                            match line.strip_prefix('#') {
                                Some(hex) => {
                                    if let Ok(d) = u64::from_str_radix(hex, 16) {
                                        digests.insert(d);
                                    }
                                }
                                None => {
                                    seen.insert(line.to_owned());
                                }
                            }
                        }
                    }
                    openings.push((seen, digests));
                }
                _ => {}
            }
        }
        (sealings, openings, top)
    }

    fn add(&self, log: &CrdtLog, items: &[&str], kind: &str) -> Result<()> {
        self.add_with_digests(log, items, kind, None)
    }

    fn add_with_digests(
        &self,
        log: &CrdtLog,
        items: &[&str],
        kind: &str,
        captured: Option<&HashMap<String, HashSet<u64>>>,
    ) -> Result<()> {
        let mut planned: Vec<(String, Any)> = Vec::new();
        for item in items {
            let (sealings, _, top) = self.entries(item);
            let key = format!("{item}/{kind}/{}.{}", top + 1, unique_token());
            let value = if kind == "opened" {
                // What this opening saw: every sealing known here now, and every sealed record of the item's
                // documents, on any device. A sealed record it didn't see always wins (`crdt::log::proven`).
                let mut lines: Vec<String> = sealings.into_iter().collect();
                let digests = match captured {
                    Some(captured) => captured[*item].clone(),
                    None => log.sealed_digests_for_item(item)?,
                };
                lines.extend(digests.into_iter().map(|d| format!("#{d:016x}")));
                lines.sort();
                Any::from(lines.join("\n"))
            } else {
                Any::from(true)
            };
            planned.push((key, value));
        }
        {
            let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
            self.meta.insert(&mut txn, "schema", Any::from(SCHEMA));
            for (key, value) in planned {
                self.marks.insert(&mut txn, key, value);
            }
        }
        self.state.flush(log)
    }

    /// Every item that's opened now, with the digests of the sealed records its openings saw: only openings that saw
    /// every sealing count.
    fn opened(&self) -> HashMap<String, HashSet<u64>> {
        let txn = self.state.doc.transact();
        let items: HashSet<String> = self
            .marks
            .iter(&txn)
            .filter_map(|(key, _)| key.split_once('/').map(|(item, _)| item.to_owned()))
            .collect();
        drop(txn);
        let mut out = HashMap::new();
        for item in items {
            let (sealings, openings, _) = self.entries(&item);
            let mut digests: Option<HashSet<u64>> = None;
            for (seen, saw) in openings {
                if sealings.is_subset(&seen) {
                    digests.get_or_insert_with(HashSet::new).extend(saw);
                }
            }
            if let Some(digests) = digests {
                out.insert(item, digests);
            }
        }
        out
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

/// Tests only: a peer's sealing arrives after selection and before the migration opening.
#[cfg(test)]
pub(super) struct MigrationDelivery {
    pub root: std::path::PathBuf,
    pub doc: String,
    pub sealed: Vec<u8>,
}

#[cfg(test)]
pub(super) static MIGRATION_DELIVERIES: std::sync::Mutex<Vec<MigrationDelivery>> =
    std::sync::Mutex::new(Vec::new());

#[cfg(test)]
pub(super) fn deliver_during_migration(log: &CrdtLog) -> Result<()> {
    let mut deliveries = MIGRATION_DELIVERIES
        .lock()
        .unwrap_or_else(|e| e.into_inner());
    if let Some(i) = deliveries
        .iter()
        .position(|delivery| delivery.root == log.root())
    {
        let delivery = deliveries.remove(i);
        let peer = CrdtLog::new(
            delivery.root,
            crate::DeviceId::parse("d-late-migration").unwrap(),
        );
        peer.append_sealed(&delivery.doc, &delivery.sealed)?;
    }
    Ok(())
}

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
    // Loading the marks refreshes the shared index before capturing the sealings. The digest collection
    // refreshes again to include records that arrived while the opening was being prepared.
    Marks::load(log)?.add(log, items, "opened")
}

/// Writes only the digests that made the item eligible. An unseen sealing invalidates the opening even if it
/// arrives immediately after the final check.
pub(crate) fn mark_migration_opened(log: &CrdtLog, candidate: &MigrationCandidate) -> Result<bool> {
    let marks = Marks::load(log)?;
    let items: Vec<_> = candidate.digests.keys().map(String::as_str).collect();
    if items.iter().any(|item| {
        let (sealings, openings, _) = marks.entries(item);
        !sealings.is_empty() || !openings.is_empty()
    }) || !log.matches_migration_candidate(candidate)?
    {
        return Ok(false);
    }
    marks.add_with_digests(log, &items, "opened", Some(&candidate.digests))?;
    Ok(true)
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

/// True when every sealing of `item` was seen by some opening (none at all counts as seen). When the marks can't be read,
/// an error.
pub(crate) fn sealings_all_seen(log: &CrdtLog, item: &str) -> Result<bool> {
    let (sealings, openings, _) = Marks::load(log)?.entries(item);
    let mut seen: HashSet<String> = HashSet::new();
    for (saw, _) in openings {
        seen.extend(saw);
    }
    Ok(sealings.is_subset(&seen))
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
pub(crate) fn opened_items(log: &CrdtLog) -> HashMap<String, HashSet<u64>> {
    // Read again only when the marks' records changed (should 7). The revision covers the log's own paths, so two
    // libraries never share an entry.
    let Ok(revision) = log.doc_revision(MARKS_DOC) else {
        return HashMap::new();
    };
    {
        let cache = OPENED_CACHE.lock().unwrap_or_else(|e| e.into_inner());
        if let Some((_, opened)) = cache.iter().find(|(r, _)| *r == revision) {
            return opened.clone();
        }
    }
    let Ok(marks) = Marks::load(log) else {
        return HashMap::new();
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

/// E5: records in the synced marks what each new sealed pack covers: `<item>/pack/<pack digest>`, with the original
/// digests as the value. Older versions keep and send the marks as an ordinary document, so no new wire name is needed.
pub(crate) fn record_packs(log: &CrdtLog, packs: &[(String, u64, Vec<u64>)]) -> Result<()> {
    #[cfg(test)]
    {
        let mut fail = FAIL_RECORD_PACKS.lock().unwrap_or_else(|e| e.into_inner());
        if let Some(i) = fail.iter().position(|p| p.as_path() == log.root_for_test()) {
            fail.remove(i);
            return Err(crate::error::Error::InvalidArgument(
                "test: the packs can't be recorded".into(),
            ));
        }
    }
    let marks = Marks::load(log)?;
    {
        let mut txn = marks.state.doc.transact_mut_with(origin::LOCAL_UI);
        marks.meta.insert(&mut txn, "schema", Any::from(SCHEMA));
        for (doc, pack, originals) in packs {
            let Some(item) = super::item_of(doc) else {
                continue;
            };
            let value: Vec<String> = originals.iter().map(|d| format!("{d:016x}")).collect();
            marks.marks.insert(
                &mut txn,
                format!("{item}/pack/{pack:016x}"),
                Any::from(value.join("\n")),
            );
        }
    }
    marks.state.flush(log)
}

/// E5: records in the synced marks every local pack whose sources aren't there yet (a `record_packs` that failed after
/// its pack was written). Called at each compaction and unlock; a failure is tried again next time.
pub(crate) fn reconcile_packs(log: &CrdtLog) -> Result<()> {
    let synced = pack_sources(log);
    let missing: Vec<(String, u64, Vec<u64>)> = log
        .local_pack_sources()?
        .into_iter()
        .filter(|(_, pack, _)| !synced.contains_key(pack))
        .collect();
    if missing.is_empty() {
        return Ok(());
    }
    record_packs(log, &missing)
}

/// Tests only: the next `record_packs` of these logs (by their folder) fails.
#[cfg(test)]
pub(crate) static FAIL_RECORD_PACKS: std::sync::Mutex<Vec<std::path::PathBuf>> =
    std::sync::Mutex::new(Vec::new());

/// E5: every pack the synced marks know of, with the original sealed records it covers. Read again only when the
/// marks' records changed. Unreadable marks give none, so those packs stay unseen.
pub(crate) fn pack_sources(log: &CrdtLog) -> HashMap<u64, Vec<u64>> {
    let Ok(revision) = log.doc_revision(MARKS_DOC) else {
        return HashMap::new();
    };
    {
        let cache = PACKS_CACHE.lock().unwrap_or_else(|e| e.into_inner());
        if let Some((_, packs)) = cache.iter().find(|(r, _)| *r == revision) {
            return packs.clone();
        }
    }
    let Ok(marks) = Marks::load(log) else {
        return HashMap::new();
    };
    let mut packs = HashMap::new();
    {
        let txn = marks.state.doc.transact();
        for (key, value) in marks.marks.iter(&txn) {
            let Some((_, pack)) = key.split_once("/pack/") else {
                continue;
            };
            let (Ok(pack), yrs::Out::Any(Any::String(list))) =
                (u64::from_str_radix(pack, 16), value)
            else {
                continue;
            };
            let originals: Option<Vec<u64>> = list
                .split('\n')
                .filter(|l| !l.is_empty())
                .map(|l| u64::from_str_radix(l, 16).ok())
                .collect();
            if let Some(originals) = originals {
                packs.insert(pack, originals);
            }
        }
    }
    let mut cache = PACKS_CACHE.lock().unwrap_or_else(|e| e.into_inner());
    cache.retain(|(r, _)| *r != revision);
    cache.push((revision, packs.clone()));
    if cache.len() > OPENED_CACHE_SIZE {
        cache.remove(0);
    }
    packs
}

/// The packs of the last few marks revisions read.
#[allow(clippy::type_complexity)]
static PACKS_CACHE: std::sync::Mutex<Vec<(u64, HashMap<u64, Vec<u64>>)>> =
    std::sync::Mutex::new(Vec::new());

/// The opened items of the last few marks revisions read.
#[allow(clippy::type_complexity)]
static OPENED_CACHE: std::sync::Mutex<Vec<(u64, HashMap<String, HashSet<u64>>)>> =
    std::sync::Mutex::new(Vec::new());
const OPENED_CACHE_SIZE: usize = 8;

/// What the marks allow for `item`, read from the log as it is now, with every device's marks that arrived. Anything
/// that can't be read counts as sealed.
pub(crate) fn seal_state(log: &CrdtLog, item: &str) -> SealState {
    if opened_items(log).contains_key(item) {
        SealState::Opened
    } else {
        SealState::Sealed
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{DeviceId, crdt::log::RecordKind};

    #[test]
    fn an_opening_covers_a_protected_tail_that_arrives_after_the_initial_read() {
        let dir = tempfile::tempdir().unwrap();
        let log = |device| CrdtLog::new(dir.path().to_owned(), DeviceId::parse(device).unwrap());
        let a = log("d-a");
        let b = log("d-b");
        let c = log("d-c");
        let identity = age::x25519::Identity::generate();
        for device in [&a, &b, &c] {
            device.vault().unlock(identity.clone()).unwrap();
        }
        let doc = "md:i-x";
        let append_sealed = |log: &CrdtLog, bytes| {
            let sealed = log
                .vault()
                .seal(doc, RecordKind::Update as u8, bytes)
                .unwrap();
            log.append_sealed(doc, &sealed).unwrap();
        };
        append_sealed(&a, b"A's record");
        append_sealed(&b, b"B's first record");
        assert_eq!(
            c.read_doc(doc).unwrap(),
            vec![b"A's record".to_vec(), b"B's first record".to_vec()]
        );
        let opening = Marks::load(&c).unwrap();
        pack_sources(&c);

        // The peer's update arrives after C loaded the marks and before C saves the opening.
        append_sealed(&b, b"B's new record");
        opening.add(&c, &["i-x"], "opened").unwrap();
        let fresh = log("d-c");
        assert!(!fresh.stays_sealed(doc).unwrap());
        assert_eq!(seal_state(&fresh, "i-x"), SealState::Opened);
    }
}
