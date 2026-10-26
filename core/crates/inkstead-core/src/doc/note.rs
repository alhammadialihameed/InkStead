// SPDX-License-Identifier: GPL-3.0-or-later

//! A Markdown note: a Yrs document `md:<path>` mirrored to the `.md` file.
//!
//! Document structure: `body` (text) holds the whole file, frontmatter
//! included; `meta` (map) holds `schema`. Text positions are UTF-16 code
//! units, as in Swift, Kotlin and ArkTS strings.
//!
//! In M0 a note is identified by its path relative to the library root. The
//! manifest with stable item ids (SYN-01) replaces this in M2.

use std::fs;
use std::path::{Path, PathBuf};
use std::sync::Arc;

use yrs::{Any, GetString, Map, Text, TextRef, Transact};

use crate::crdt::log::CrdtLog;
use crate::crdt::{DocState, SCHEMA, origin};
use crate::error::{Error, IoContext, Result};
use crate::util::write_if_changed;

/// Document id of a note.
pub fn note_doc_id(relative_path: &str) -> String {
    format!("md:{relative_path}")
}

/// An open Markdown note.
pub struct Note {
    relative_path: String,
    path: PathBuf,
    log: Arc<CrdtLog>,
    state: DocState,
    body: TextRef,
}

impl Note {
    /// Opens a note. When the log has nothing for it yet and the file
    /// exists, the file's text is imported.
    pub(crate) fn open(log: Arc<CrdtLog>, relative_path: String, path: PathBuf) -> Result<Self> {
        let mut roots = None;
        let state = DocState::load(&log, note_doc_id(&relative_path), |doc| {
            roots = Some((
                doc.get_or_insert_text("body"),
                doc.get_or_insert_map("meta"),
            ));
        })?;
        let Some((body, meta)) = roots else {
            unreachable!("roots are created by DocState::load");
        };
        if state.is_new() {
            let text = match fs::read(&path) {
                Ok(bytes) => String::from_utf8(bytes).map_err(|_| Error::Format {
                    path: path.clone(),
                    message: "not valid UTF-8".into(),
                })?,
                Err(e) if e.kind() == std::io::ErrorKind::NotFound => String::new(),
                Err(e) => return Err(e).at(&path),
            };
            let mut txn = state.doc.transact_mut_with(origin::IMPORT);
            meta.insert(&mut txn, "schema", Any::from(SCHEMA));
            if !text.is_empty() {
                body.insert(&mut txn, 0, &text);
            }
        }
        Ok(Note {
            relative_path,
            path,
            log,
            state,
            body,
        })
    }

    /// The note's id in M0: its path relative to the library, with `/`.
    pub fn id(&self) -> &str {
        &self.relative_path
    }

    pub fn path(&self) -> &Path {
        &self.path
    }

    /// The file name without `.md`.
    pub fn title(&self) -> String {
        self.path
            .file_stem()
            .map(|s| s.to_string_lossy().into_owned())
            .unwrap_or_default()
    }

    pub fn text(&self) -> String {
        self.body.get_string(&self.state.doc.transact())
    }

    /// Length in UTF-16 code units.
    pub fn len_utf16(&self) -> u32 {
        self.body.len(&self.state.doc.transact())
    }

    fn check_range(&self, index: u32, len: u32) -> Result<()> {
        let total = self.len_utf16();
        if index.checked_add(len).is_none_or(|end| end > total) {
            return Err(Error::InvalidArgument(format!(
                "range {index}+{len} is outside the text (length {total})"
            )));
        }
        Ok(())
    }

    /// Inserts text at a UTF-16 offset.
    pub fn insert(&self, index: u32, text: &str) -> Result<()> {
        self.check_range(index, 0)?;
        let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
        self.body.insert(&mut txn, index, text);
        Ok(())
    }

    /// Deletes `len` UTF-16 code units starting at `index`.
    pub fn delete(&self, index: u32, len: u32) -> Result<()> {
        self.check_range(index, len)?;
        let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
        self.body.remove_range(&mut txn, index, len);
        Ok(())
    }

    pub fn has_unsaved_changes(&self) -> bool {
        self.state.has_pending()
    }

    /// Writes new changes to this device's log, then rewrites the `.md` file
    /// if its content changed.
    pub fn save(&self) -> Result<()> {
        self.state.flush(&self.log)?;
        write_if_changed(&self.path, self.text().as_bytes())?;
        Ok(())
    }

    pub fn state_vector(&self) -> Vec<u8> {
        self.state.state_vector()
    }

    pub fn encode_since(&self, state_vector: &[u8]) -> Result<Vec<u8>> {
        self.state.encode_since(state_vector)
    }

    pub fn apply_update(&self, update: &[u8]) -> Result<()> {
        self.state.apply_remote(update)
    }
}
