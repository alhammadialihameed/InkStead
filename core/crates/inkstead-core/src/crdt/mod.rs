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
use yrs::{Doc, OffsetKind, Options, ReadTxn, StateVector, Transact, Update};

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
}

/// Schema version stored in every document's `meta.schema`.
pub const SCHEMA: i64 = 1;

const LOG_OBSERVER: &str = "inkstead-log";

/// A Yrs document together with the updates not yet written to the log.
pub(crate) struct DocState {
    pub doc: Doc,
    pub doc_id: String,
    pending: Arc<Mutex<Vec<Vec<u8>>>>,
    loaded_records: usize,
}

impl DocState {
    /// Creates the document and replays every update stored for `doc_id`.
    /// Updates made after this call are collected for [`DocState::flush`].
    pub fn load(log: &CrdtLog, doc_id: String, roots: impl FnOnce(&Doc)) -> Result<Self> {
        let doc = Doc::with_options(Options {
            offset_kind: OffsetKind::Utf16,
            ..Options::default()
        });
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
        doc.observe_update_v1(LOG_OBSERVER, move |_, event| {
            sink.lock()
                .unwrap_or_else(|e| e.into_inner())
                .push(event.update.clone());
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
        let updates = std::mem::take(&mut *self.pending.lock().unwrap_or_else(|e| e.into_inner()));
        if updates.is_empty() {
            return Ok(());
        }
        let merged = if updates.len() == 1 {
            updates[0].clone()
        } else {
            yrs::merge_updates_v1(&updates).map_err(|e| Error::Crdt {
                doc: self.doc_id.clone(),
                message: format!("cannot merge updates: {e}"),
            })?
        };
        if let Err(e) = log.append(RecordKind::Update, &self.doc_id, &merged) {
            // Keep the updates so a later save can retry.
            let mut pending = self.pending.lock().unwrap_or_else(|e| e.into_inner());
            let newer = std::mem::take(&mut *pending);
            *pending = updates;
            pending.extend(newer);
            return Err(e);
        }
        Ok(())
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

    /// Applies a Yrs v1 update from another device.
    pub fn apply_remote(&self, update: &[u8]) -> Result<()> {
        let update = Update::decode_v1(update).map_err(|e| Error::Crdt {
            doc: self.doc_id.clone(),
            message: format!("cannot decode update: {e}"),
        })?;
        self.doc
            .transact_mut_with(origin::REMOTE)
            .apply_update(update)
            .map_err(|e| Error::Crdt {
                doc: self.doc_id.clone(),
                message: format!("cannot apply update: {e}"),
            })
    }
}
