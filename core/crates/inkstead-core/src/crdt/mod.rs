// SPDX-License-Identifier: GPL-3.0-or-later

//! CRDT documents.
//!
//! Every note, notebook and page is a Yrs document. The document is the
//! source of truth; the readable files (`.md`, `book.json`, `.inkj`) are
//! written from it. Changes are kept as Yrs updates in the per-device log
//! ([`log::CrdtLog`]).

pub mod log;

use std::sync::{Arc, Mutex};

use yrs::updates::decoder::Decode;
use yrs::updates::encoder::Encode;
use yrs::{Doc, OffsetKind, Options, Origin, ReadTxn, StateVector, Transact, Update};

use crate::error::{Error, Result};
use log::{CrdtLog, RecordKind};

/// Transaction origins (SYN-01). They let the core tell its own edits from
/// remote ones, for undo and to avoid echoing updates back.
pub mod origin {
    pub const LOCAL_UI: &str = "local-ui";
    pub const REMOTE: &str = "remote";
    pub const IMPORT: &str = "import";
    /// Link updates after a rename or move (MD-07).
    pub const RENAME: &str = "rename";
    /// Changes the core makes while writing the readable files (SYN-02).
    pub const MATERIALIZER: &str = "materializer";
    /// Bringing back an item or a version.
    pub const RESTORE: &str = "restore";
    /// Versions saved for version history (ORG-12).
    pub const HISTORY: &str = "history";
    /// Updates from other devices that the sync engine has already written
    /// to the log; they are not written again.
    pub const REMOTE_LOGGED: &str = "remote-logged";
}

/// Schema version stored in every document's `meta.schema`.
pub const SCHEMA: i64 = 1;

const LOG_OBSERVER: &str = "inkstead-log";

/// Loads a stored document without root types, for its state vector or to
/// copy its state.
pub(crate) fn load_plain(log: &CrdtLog, doc_id: &str) -> Result<Option<Doc>> {
    decode_stored_doc(doc_id, log.read_doc(doc_id)?)
}

fn decode_stored_doc(doc_id: &str, updates: Vec<Vec<u8>>) -> Result<Option<Doc>> {
    if updates.is_empty() {
        return Ok(None);
    }
    let doc = new_doc();
    {
        let mut txn = doc.transact_mut_with(origin::REMOTE);
        for bytes in &updates {
            let update = Update::decode_v1(bytes).map_err(|e| Error::Crdt {
                doc: doc_id.to_owned(),
                message: format!("cannot decode a stored update: {e}"),
            })?;
            txn.apply_update(update).map_err(|e| Error::Crdt {
                doc: doc_id.to_owned(),
                message: format!("cannot apply a stored update: {e}"),
            })?;
        }
    }
    Ok(Some(doc))
}

/// The state vector of a stored document (empty when there is none).
pub(crate) fn stored_state_vector(log: &CrdtLog, doc_id: &str) -> Result<StateVector> {
    Ok(match load_plain(log, doc_id)? {
        Some(doc) => doc.transact().state_vector(),
        None => StateVector::default(),
    })
}

/// The state vector before a shared batch has been put into the index.
pub(crate) fn indexed_state_vector(log: &CrdtLog, doc_id: &str) -> Result<StateVector> {
    Ok(
        match decode_stored_doc(doc_id, log.read_indexed_doc(doc_id)?)? {
            Some(doc) => doc.transact().state_vector(),
            None => StateVector::default(),
        },
    )
}

/// True when `now` has changes that `then` does not.
pub(crate) fn is_ahead(now: &StateVector, then: &StateVector) -> bool {
    now.iter().any(|(client, clock)| *clock > then.get(client))
}

/// The full state of a stored document as one update (v1), if any.
pub(crate) fn stored_state(log: &CrdtLog, doc_id: &str) -> Result<Option<Vec<u8>>> {
    Ok(load_plain(log, doc_id)?.map(|doc| {
        doc.transact()
            .encode_state_as_update_v1(&StateVector::default())
    }))
}

/// What to send another device for the whole of a stored document: its
/// state as one update, or for an encrypted note (SYN-23) its sealed
/// records one by one under `sealed:<doc>`. Works while locked; plain
/// records of an encrypted note not sealed yet are not sent.
pub(crate) fn outgoing_state(log: &CrdtLog, doc_id: &str) -> Result<Vec<(String, Vec<u8>)>> {
    // E5: a document with sealed records and no decryption mark is sent only sealed, also when its id is missing from
    // the sealed set.
    if log.vault().is_sealed(doc_id) || log.stays_sealed(doc_id)? {
        let wire = format!("{}{doc_id}", crate::vault::SEALED_PREFIX);
        // E5: what a sealed pack covers goes with the synced marks, never under a wire name of its own.
        return Ok(log
            .sealed_records(doc_id)?
            .into_iter()
            .map(|r| (wire.clone(), r))
            .collect());
    }
    Ok(stored_state(log, doc_id)?
        .map(|s| vec![(doc_id.to_owned(), s)])
        .unwrap_or_default())
}

/// A Yrs document together with the updates not yet written to the log.
pub(crate) struct DocState {
    pub doc: Doc,
    pub doc_id: String,
    pending: Arc<Mutex<Vec<Vec<u8>>>>,
    loaded_records: usize,
}

/// A new Yrs document with the core's options (UTF-16 offsets).
pub(crate) fn new_doc() -> Doc {
    Doc::with_options(Options {
        offset_kind: OffsetKind::Utf16,
        ..Options::default()
    })
}

impl DocState {
    /// Creates the document and replays every update stored for `doc_id`.
    /// Updates made after this call are collected for [`DocState::flush`].
    pub fn load(log: &CrdtLog, doc_id: String, roots: impl FnOnce(&Doc)) -> Result<Self> {
        let doc = new_doc();
        // Root types must be created before any transaction is open.
        roots(&doc);
        let updates = log.read_doc(&doc_id)?;
        {
            let mut txn = doc.transact_mut_with(origin::REMOTE);
            for bytes in &updates {
                let update = Update::decode_v1(bytes).map_err(|e| Error::Crdt {
                    doc: doc_id.clone(),
                    message: format!("cannot decode a stored update: {e}"),
                })?;
                txn.apply_update(update).map_err(|e| Error::Crdt {
                    doc: doc_id.clone(),
                    message: format!("cannot apply a stored update: {e}"),
                })?;
            }
        }
        let pending = Arc::new(Mutex::new(Vec::new()));
        let sink = Arc::clone(&pending);
        let hooks = log.hooks().cloned();
        let id = doc_id.clone();
        // E5: read once at load; a document whose state can't be told goes out sealed.
        let keep_sealed = log.stays_sealed(&doc_id).unwrap_or(true);
        doc.observe_update_v1(LOG_OBSERVER, move |txn, event| {
            let logged = txn
                .origin()
                .is_some_and(|o| o == &Origin::from(origin::REMOTE_LOGGED));
            if !logged {
                sink.lock()
                    .unwrap_or_else(|e| e.into_inner())
                    .push(event.update.clone());
            }
            // Everything that did not come from another device goes out.
            let remote = logged
                || txn
                    .origin()
                    .is_some_and(|o| o == &Origin::from(origin::REMOTE));
            if !remote && let Some(hooks) = &hooks {
                hooks.local_update(&id, &event.update, keep_sealed);
            }
        })
        .map_err(|e| Error::Crdt {
            doc: doc_id.clone(),
            message: format!("cannot observe updates: {e}"),
        })?;
        Ok(DocState {
            doc,
            doc_id,
            pending,
            loaded_records: updates.len(),
        })
    }

    /// True when the log held nothing for this document.
    pub fn is_new(&self) -> bool {
        self.loaded_records == 0
    }

    pub fn has_pending(&self) -> bool {
        !self
            .pending
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .is_empty()
    }

    /// Writes the collected updates to the log as one record.
    pub fn flush(&self, log: &CrdtLog) -> Result<()> {
        self.take_flush().write(log)
    }

    /// [`DocState::flush`] in two parts: the collected updates are taken now, and
    /// [`PendingFlush::write`] merges and writes them later, without whatever holds this
    /// document (a page save, #182). Updates commute, so records may reach the log in any order.
    pub fn take_flush(&self) -> PendingFlush {
        PendingFlush {
            updates: std::mem::take(&mut *self.pending.lock().unwrap_or_else(|e| e.into_inner())),
            pending: self.pending.clone(),
            doc_id: self.doc_id.clone(),
        }
    }

    /// The document's state vector (Yrs v1 encoding).
    pub fn state_vector(&self) -> Vec<u8> {
        self.doc.transact().state_vector().encode_v1()
    }

    /// Everything the holder of `state_vector` has not seen, as one Yrs v1
    /// update. An empty state vector gives the full state.
    pub fn encode_since(&self, state_vector: &[u8]) -> Result<Vec<u8>> {
        let sv = if state_vector.is_empty() {
            StateVector::default()
        } else {
            StateVector::decode_v1(state_vector).map_err(|e| Error::Crdt {
                doc: self.doc_id.clone(),
                message: format!("invalid state vector: {e}"),
            })?
        };
        Ok(self.doc.transact().encode_state_as_update_v1(&sv))
    }

    /// Applies a Yrs v1 update from another device that is already in the
    /// log.
    pub fn apply_logged(&self, update: &[u8]) -> Result<()> {
        self.apply_with(update, origin::REMOTE_LOGGED)
    }

    /// Applies a Yrs v1 update from another device.
    pub fn apply_remote(&self, update: &[u8]) -> Result<()> {
        self.apply_with(update, origin::REMOTE)
    }

    fn apply_with(&self, update: &[u8], origin_name: &str) -> Result<()> {
        let update = Update::decode_v1(update).map_err(|e| Error::Crdt {
            doc: self.doc_id.clone(),
            message: format!("cannot decode update: {e}"),
        })?;
        self.doc
            .transact_mut_with(origin_name)
            .apply_update(update)
            .map_err(|e| Error::Crdt {
                doc: self.doc_id.clone(),
                message: format!("cannot apply update: {e}"),
            })
    }
}

/// Updates taken by [`DocState::take_flush`], to be written to the log.
pub struct PendingFlush {
    updates: Vec<Vec<u8>>,
    pending: Arc<Mutex<Vec<Vec<u8>>>>,
    doc_id: String,
}

impl PendingFlush {
    /// Writes the updates to the log as one record. When that fails they are kept, ahead of newer
    /// ones, so a later save can retry.
    pub fn write(self, log: &CrdtLog) -> Result<()> {
        if self.updates.is_empty() {
            return Ok(());
        }
        let merged = if self.updates.len() == 1 {
            Ok(self.updates[0].clone())
        } else {
            yrs::merge_updates_v1(&self.updates).map_err(|e| Error::Crdt {
                doc: self.doc_id.clone(),
                message: format!("cannot merge updates: {e}"),
            })
        };
        let result =
            merged.and_then(|merged| log.append(RecordKind::Update, &self.doc_id, &merged));
        if result.is_err() {
            let mut pending = self.pending.lock().unwrap_or_else(|e| e.into_inner());
            let newer = std::mem::take(&mut *pending);
            *pending = self.updates;
            pending.extend(newer);
        }
        result
    }
}
