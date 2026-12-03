// SPDX-License-Identifier: GPL-3.0-or-later

//! E5 (R-03): the lasting proof that someone chose to decrypt an item (E5g-1). It's its own synced record, never part
//! of the encryption setting. Entries are only ever added, so two devices' records merge as a union, and a setting
//! change can't remove them. A missing or lost entry can only keep an item sealed, never open it.
//!
//! Each entry is a generation, `<item>/sealed/<n>` or `<item>/opened/<n>`, numbered one past the highest known for that
//! item. An item may be opened only while its highest `opened` generation is above its highest `sealed` one, so a
//! later sealing needs a new decryption before plain is allowed again (E5g-2).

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

    /// The highest `sealed` and `opened` generations of `item`.
    fn generations(&self, item: &str) -> (u64, u64) {
        let txn = self.state.doc.transact();
        let (mut sealed, mut opened) = (0, 0);
        for (key, _) in self.marks.iter(&txn) {
            let Some(rest) = key.strip_prefix(item).and_then(|r| r.strip_prefix('/')) else {
                continue;
            };
            let Some((kind, n)) = rest.split_once('/') else {
                continue;
            };
            let Ok(n) = n.parse::<u64>() else {
                continue;
            };
            match kind {
                "sealed" => sealed = sealed.max(n),
                "opened" => opened = opened.max(n),
                _ => {}
            }
        }
        (sealed, opened)
    }

    fn add(&self, log: &CrdtLog, items: &[&str], kind: &str) -> Result<()> {
        let next: Vec<u64> = items
            .iter()
            .map(|item| {
                let (sealed, opened) = self.generations(item);
                sealed.max(opened) + 1
            })
            .collect();
        {
            let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
            self.meta.insert(&mut txn, "schema", Any::from(SCHEMA));
            for (item, n) in items.iter().zip(next) {
                self.marks
                    .insert(&mut txn, format!("{item}/{kind}/{n}"), Any::from(true));
            }
        }
        self.state.flush(log)
    }

    /// Every item whose highest `opened` generation is above its highest `sealed` one.
    fn opened(&self) -> std::collections::HashSet<String> {
        let txn = self.state.doc.transact();
        let items: std::collections::HashSet<String> = self
            .marks
            .iter(&txn)
            .filter_map(|(key, _)| key.split_once('/').map(|(item, _)| item.to_owned()))
            .collect();
        drop(txn);
        items
            .into_iter()
            .filter(|item| {
                let (sealed, opened) = self.generations(item);
                opened > sealed
            })
            .collect()
    }
}

/// Tests only: the next opened mark for one of these items fails to save.
#[cfg(test)]
pub(crate) static FAIL_NEXT_OPENED: std::sync::Mutex<Vec<String>> =
    std::sync::Mutex::new(Vec::new());

/// Records that `items` were deliberately decrypted.
pub(crate) fn mark_opened(log: &CrdtLog, items: &[&str]) -> Result<()> {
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

/// The items the marks allow to be plain. When the marks can't be read, none: everything stays sealed.
pub(crate) fn opened_items(log: &CrdtLog) -> std::collections::HashSet<String> {
    Marks::load(log).map(|m| m.opened()).unwrap_or_default()
}

/// What the marks allow for `item`, read from the log as it is now, with every device's marks that arrived. Anything
/// that can't be read counts as sealed.
pub(crate) fn seal_state(log: &CrdtLog, item: &str) -> SealState {
    match Marks::load(log) {
        Ok(marks) => {
            let (sealed, opened) = marks.generations(item);
            if opened > sealed {
                SealState::Opened
            } else {
                SealState::Sealed
            }
        }
        Err(_) => SealState::Sealed,
    }
}
