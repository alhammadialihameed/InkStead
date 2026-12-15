// SPDX-License-Identifier: GPL-3.0-or-later

//! A Markdown note: a Yrs document `md:<path>` mirrored to the `.md` file.
//!
//! Document structure: `body` (text) holds the whole file, frontmatter
//! included; `meta` (map) holds `schema`; `cards` (map, M7) holds the
//! flashcards of the note: card id to a map with `at` (a sticky index in
//! `body`, Yrs v1 encoding) and `q` (the question when the id was given),
//! so a card keeps its id and history while the text around it changes
//! (LRN-03), and for cards made from handwriting `src` (JSON: which strokes
//! of which page, LRN-06). Text positions are UTF-16 code units, as in Swift, Kotlin and
//! ArkTS strings.
//!
//! The document id is `md:<item id>`, with the note's id in the manifest
//! (SYN-01), so it stays the same when the note is renamed or moved.

use std::collections::HashSet;
use std::fs;
use std::path::PathBuf;
use std::sync::{Arc, Mutex, MutexGuard, OnceLock};

use yrs::undo::{Options as UndoOptions, UndoManager};
use yrs::updates::decoder::Decode;
use yrs::updates::encoder::Encode;
use yrs::{
    Any, Assoc, GetString, In, IndexedSequence, Map, MapPrelim, Origin, Out, ReadTxn, StickyIndex,
    Text, TextRef, Transact,
};

use crate::crdt::log::CrdtLog;
use crate::crdt::{DocState, SCHEMA, origin};
use crate::error::{Error, IoContext, Result};
use crate::ids::ItemId;
use crate::text::utf16_to_byte;

/// Document id of a note.
pub fn note_doc_id(item: &ItemId) -> String {
    format!("md:{item}")
}

/// A flashcard in a note's card table (LRN-03).
#[derive(Clone, Debug, PartialEq, Eq)]
pub(crate) struct CardAnchor {
    pub id: String,
    /// UTF-16 offset in the body; `None` when the anchored text is gone.
    pub at: Option<u32>,
    pub question: String,
    /// Where a card made from handwriting came from (JSON), LRN-06.
    pub source: Option<String>,
}

/// Called after a note is saved, with its item path and text. The library
/// uses it to keep the search index current.
pub(crate) type SaveHook = Arc<dyn Fn(&str, &str) + Send + Sync>;

struct Inner {
    retired: bool,
    relative_path: String,
    path: PathBuf,
    state: DocState,
    body: TextRef,
    undo: UndoManager<()>,
    /// Updates from other devices (or from the file, changed outside
    /// Inkstead) waiting for [`Note::take_remote_edits`].
    queued: Vec<Vec<u8>>,
}

/// An open Markdown note. Safe to share between threads; calls are
/// serialized inside.
pub struct Note {
    log: Arc<CrdtLog>,
    hook: Option<SaveHook>,
    /// Set for notes the apps open, which save versions (ORG-12).
    history: OnceLock<Arc<crate::history::History>>,
    inner: Mutex<Inner>,
}

fn load_state(log: &CrdtLog, doc_id: String) -> Result<(DocState, TextRef, yrs::MapRef)> {
    let mut roots = None;
    let state = DocState::load(log, doc_id, |doc| {
        roots = Some((
            doc.get_or_insert_text("body"),
            doc.get_or_insert_map("meta"),
        ));
    })?;
    let Some((body, meta)) = roots else {
        unreachable!("roots are created by DocState::load");
    };
    Ok((state, body, meta))
}

fn write_initial_text(doc: &yrs::Doc, body: &TextRef, meta: &yrs::MapRef, text: &str) {
    let mut txn = doc.transact_mut_with(origin::IMPORT);
    meta.insert(&mut txn, "schema", Any::from(SCHEMA));
    if !text.is_empty() {
        body.insert(&mut txn, 0, text);
    }
}

fn undo_manager(state: &DocState, body: &TextRef) -> UndoManager<()> {
    let mut tracked = HashSet::new();
    tracked.insert(Origin::from(origin::LOCAL_UI));
    let mut undo = UndoManager::with_options(UndoOptions {
        // Every edit call is its own undo step; the apps group typing.
        capture_timeout_millis: 0,
        tracked_origins: tracked,
        ..UndoOptions::default()
    });
    undo.expand_scope(&state.doc, body);
    undo
}

fn read_file(path: &PathBuf) -> Result<String> {
    match fs::read(path) {
        Ok(bytes) => String::from_utf8(bytes).map_err(|_| Error::Format {
            path: path.clone(),
            message: "not valid UTF-8".into(),
        }),
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(String::new()),
        Err(e) => Err(e).at(path),
    }
}

/// The smallest single replacement that turns `old` into `new`: common
/// prefix and suffix are kept. Returns the UTF-16 start and length in `old`
/// and the text to insert.
pub(crate) fn diff_utf16<'a>(old: &str, new: &'a str) -> (u32, u32, &'a str) {
    let mut prefix_bytes = 0;
    let mut prefix_units = 0u32;
    for (a, b) in old.chars().zip(new.chars()) {
        if a != b {
            break;
        }
        prefix_bytes += a.len_utf8();
        prefix_units += a.len_utf16() as u32;
    }
    let mut suffix_bytes = 0;
    let mut suffix_units = 0u32;
    for (a, b) in old[prefix_bytes..]
        .chars()
        .rev()
        .zip(new[prefix_bytes..].chars().rev())
    {
        if a != b {
            break;
        }
        suffix_bytes += a.len_utf8();
        suffix_units += a.len_utf16() as u32;
    }
    let old_units: u32 = old.encode_utf16().count() as u32;
    let delete = old_units - prefix_units - suffix_units;
    (
        prefix_units,
        delete,
        &new[prefix_bytes..new.len() - suffix_bytes],
    )
}

impl Note {
    /// Opens a note. When the log has nothing for it yet and the file
    /// exists, the file's text is imported.
    pub(crate) fn open(
        log: Arc<CrdtLog>,
        doc_id: String,
        relative_path: String,
        path: PathBuf,
        hook: Option<SaveHook>,
    ) -> Result<Self> {
        let (state, body, meta) = load_state(&log, doc_id)?;
        if state.is_new() {
            let text = if crate::vault::is_encrypted_path(&relative_path)
                || crate::vault::is_encrypted_path(&path.to_string_lossy())
            {
                log.vault().read_note(&path)?
            } else {
                read_file(&path)?
            };
            write_initial_text(&state.doc, &body, &meta, &text);
        }
        let undo = undo_manager(&state, &body);
        Ok(Note {
            log,
            hook,
            history: OnceLock::new(),
            inner: Mutex::new(Inner {
                retired: false,
                relative_path,
                path,
                state,
                body,
                undo,
                queued: Vec::new(),
            }),
        })
    }

    pub(crate) fn initial_update(text: &str) -> Vec<u8> {
        let doc = crate::crdt::new_doc();
        let body = doc.get_or_insert_text("body");
        let meta = doc.get_or_insert_map("meta");
        write_initial_text(&doc, &body, &meta, text);
        doc.transact()
            .encode_state_as_update_v1(&yrs::StateVector::default())
    }

    /// The document id (`md:<item id>`).
    pub fn doc_id(&self) -> String {
        self.lock().state.doc_id.clone()
    }

    fn lock(&self) -> MutexGuard<'_, Inner> {
        self.inner.lock().unwrap_or_else(|e| e.into_inner())
    }

    /// The note's item path: relative to the library root, with `/`.
    pub fn id(&self) -> String {
        self.lock().relative_path.clone()
    }

    /// Same as [`Note::id`].
    pub fn relative_path(&self) -> String {
        self.id()
    }

    /// The `.md` file on disk.
    pub fn path(&self) -> PathBuf {
        self.lock().path.clone()
    }

    /// The file name without `.md` (or `.md.age` for an encrypted note).
    pub fn title(&self) -> String {
        let inner = self.lock();
        crate::tree::note_stem(crate::paths::name(&inner.relative_path)).to_owned()
    }

    pub fn text(&self) -> String {
        let inner = self.lock();
        inner.body.get_string(&inner.state.doc.transact())
    }

    /// Length in UTF-16 code units.
    pub fn len_utf16(&self) -> u32 {
        let inner = self.lock();
        inner.body.len(&inner.state.doc.transact())
    }

    fn check_range(inner: &Inner, index: u32, len: u32) -> Result<()> {
        let txn = inner.state.doc.transact();
        let total = inner.body.len(&txn);
        if index.checked_add(len).is_none_or(|end| end > total) {
            return Err(Error::InvalidArgument(format!(
                "range {index}+{len} is outside the text (length {total})"
            )));
        }
        // A range must not split a surrogate pair.
        let text = inner.body.get_string(&txn);
        if utf16_to_byte(&text, index).is_none() || utf16_to_byte(&text, index + len).is_none() {
            return Err(Error::InvalidArgument(format!(
                "range {index}+{len} splits a character"
            )));
        }
        Ok(())
    }

    pub(crate) fn set_history(&self, history: Arc<crate::history::History>) {
        let _ = self.history.set(history);
    }

    fn replace_locked(
        &self,
        inner: &mut Inner,
        start: u32,
        len: u32,
        text: &str,
        origin: &str,
    ) -> Result<()> {
        if inner.retired {
            return Err(Error::Locked);
        }
        Self::check_range(inner, start, len)?;
        if len == 0 && text.is_empty() {
            return Ok(());
        }
        // A large paste or delete keeps the text from before as a version.
        if origin == crate::crdt::origin::LOCAL_UI
            && (len as usize > crate::history::LARGE_CHANGE
                || text.chars().count() > crate::history::LARGE_CHANGE)
            && let Some(history) = self.history.get()
        {
            let before = inner.body.get_string(&inner.state.doc.transact());
            let _ = history.checkpoint(
                &inner.state.doc_id,
                &before,
                crate::history::VersionReason::BeforeChange,
            );
        }
        {
            let mut txn = inner.state.doc.transact_mut_with(origin);
            if len > 0 {
                inner.body.remove_range(&mut txn, start, len);
            }
            if !text.is_empty() {
                inner.body.insert(&mut txn, start, text);
            }
        }
        inner.undo.reset();
        Ok(())
    }

    /// Inserts text at a UTF-16 offset. One undo step.
    pub fn insert(&self, index: u32, text: &str) -> Result<()> {
        self.replace_locked(&mut self.lock(), index, 0, text, origin::LOCAL_UI)
    }

    /// Deletes `len` UTF-16 code units starting at `index`. One undo step.
    pub fn delete(&self, index: u32, len: u32) -> Result<()> {
        self.replace_locked(&mut self.lock(), index, len, "", origin::LOCAL_UI)
    }

    /// Replaces `len` UTF-16 code units at `start` with `text`, like an edit
    /// in a text view. One undo step.
    pub fn replace(&self, start: u32, len: u32, text: &str) -> Result<()> {
        self.replace_locked(&mut self.lock(), start, len, text, origin::LOCAL_UI)
    }

    /// Replaces the whole text. Only the changed middle part is edited, so
    /// concurrent edits elsewhere survive. One undo step.
    pub fn set_text(&self, text: &str) {
        self.set_text_with_origin(text, origin::LOCAL_UI);
    }

    /// Replaces the whole text with each changed part edited on its own,
    /// in one transaction: one undo step, and edits in between (from other
    /// devices, or the person's highlights) are not touched. For "Update the
    /// note" (DOC-16).
    pub fn set_text_in_parts(&self, text: &str) {
        let mut inner = self.lock();
        if inner.retired {
            return;
        }
        let old = inner.body.get_string(&inner.state.doc.transact());
        if old == text {
            return;
        }
        // The note as it was stays as a version, as before a large paste.
        if let Some(history) = self.history.get() {
            let _ = history.checkpoint(
                &inner.state.doc_id,
                &old,
                crate::history::VersionReason::BeforeChange,
            );
        }
        // Read and edited under one lock, so the ranges are always valid.
        Self::edit_locked(&mut inner, crate::merge::diff(&old, text), origin::LOCAL_UI);
    }

    pub(crate) fn set_text_with_origin(&self, text: &str, origin: &str) {
        let mut inner = self.lock();
        let old = inner.body.get_string(&inner.state.doc.transact());
        let (start, len, insert) = diff_utf16(&old, text);
        // The range comes from the text itself, so it is always valid.
        let _ = self.replace_locked(&mut inner, start, len, insert, origin);
    }

    /// Computes and applies edits against the same snapshot of the note.
    pub(crate) fn edit_text(
        &self,
        edit: impl FnOnce(&str) -> Result<Vec<crate::merge::Edit>>,
    ) -> Result<bool> {
        let mut inner = self.lock();
        if inner.retired {
            return Err(Error::Locked);
        }
        let text = inner.body.get_string(&inner.state.doc.transact());
        let edits = edit(&text)?;
        if edits.is_empty() {
            return Ok(false);
        }
        Self::edit_locked(&mut inner, edits, origin::LOCAL_UI);
        Ok(true)
    }

    /// Applies several replacements (UTF-16 start, length, new text, all
    /// against the current text and not overlapping) in one transaction.
    pub(crate) fn apply_edits(
        &self,
        mut edits: Vec<(u32, u32, String)>,
        origin: &str,
    ) -> Result<()> {
        let mut inner = self.lock();
        if inner.retired {
            return Err(Error::Locked);
        }
        for (start, len, _) in &edits {
            Self::check_range(&inner, *start, *len)?;
        }
        edits.sort_by_key(|e| std::cmp::Reverse(e.0));
        Self::edit_locked(&mut inner, edits, origin);
        Ok(())
    }

    /// Applies checked, non-overlapping edits in one transaction (one undo
    /// step for a tracked origin).
    fn edit_locked(inner: &mut Inner, mut edits: Vec<(u32, u32, String)>, origin: &str) {
        edits.sort_by_key(|e| std::cmp::Reverse(e.0));
        {
            let mut txn = inner.state.doc.transact_mut_with(origin);
            for (start, len, text) in &edits {
                if *len > 0 {
                    inner.body.remove_range(&mut txn, *start, *len);
                }
                if !text.is_empty() {
                    inner.body.insert(&mut txn, *start, text);
                }
            }
        }
        inner.undo.reset();
    }

    /// Undoes this device's last edit. Edits from other devices are never
    /// undone. Returns false when there was nothing to undo.
    pub fn undo(&self) -> bool {
        let mut inner = self.lock();
        let done = inner.undo.undo_blocking();
        inner.undo.reset();
        done
    }

    pub fn redo(&self) -> bool {
        let mut inner = self.lock();
        let done = inner.undo.redo_blocking();
        inner.undo.reset();
        done
    }

    pub fn can_undo(&self) -> bool {
        self.lock().undo.can_undo()
    }

    pub fn can_redo(&self) -> bool {
        self.lock().undo.can_redo()
    }

    pub fn retired_by_lock(&self) -> bool {
        self.lock().retired
    }

    pub fn has_unsaved_changes(&self) -> bool {
        self.lock().state.has_pending()
    }

    /// Writes new changes to this device's log, then rewrites the `.md` file
    /// atomically if its content changed.
    pub fn save(&self) -> Result<()> {
        self.save_inner(None)
    }

    /// Retire the document under the same mutex as the final save. A delayed
    /// editor callback must never write an old snapshot after the next unlock.
    pub(crate) fn save_and_retire(&self, keep: &mut dyn FnMut(Vec<u8>)) -> Result<()> {
        self.save_inner(Some(keep))
    }

    fn save_inner(&self, keep: Option<&mut dyn FnMut(Vec<u8>)>) -> Result<()> {
        let (rel, text, doc_id) = {
            let mut inner = self.lock();
            if inner.retired {
                return Err(Error::Locked);
            }
            let saved = (|| -> Result<_> {
                inner.state.flush(&self.log)?;
                let text = inner.body.get_string(&inner.state.doc.transact());
                if let Some(parent) = inner.path.parent() {
                    fs::create_dir_all(parent).at(parent)?;
                }
                // A change made outside waits to be read in. The new text is
                // already in the log and will be written once that change merges.
                if self.log.may_write(&inner.path) {
                    match crate::vault::files::write_note(
                        &self.log,
                        &inner.state.doc_id,
                        &inner.path,
                        text.as_bytes(),
                    ) {
                        Ok(Some(bytes)) => self.log.wrote_file(&inner.path, &bytes),
                        Ok(None) => {}
                        Err(Error::Locked)
                            if !crate::vault::is_encrypted_path(&inner.path.to_string_lossy()) =>
                        {
                            return Ok(None);
                        }
                        Err(error) => return Err(error),
                    }
                }
                Ok(Some((
                    inner.relative_path.clone(),
                    text,
                    inner.state.doc_id.clone(),
                )))
            })();
            if let Some(keep) = keep {
                let pending = if inner.state.has_pending() {
                    inner
                        .state
                        .encode_since(&[])
                        .and_then(|update| {
                            self.log.vault().seal(
                                &inner.state.doc_id,
                                crate::crdt::log::RecordKind::Update as u8,
                                &update,
                            )
                        })
                        .map(Some)
                } else {
                    Ok(None)
                };
                inner.retired = true;
                inner.queued.clear();
                drop(inner.state.take_flush());
                inner.state.doc = crate::crdt::new_doc();
                inner.body = inner.state.doc.get_or_insert_text("body");
                inner.undo = undo_manager(&inner.state, &inner.body);
                if let Some(sealed) = pending? {
                    keep(sealed);
                }
            }
            let Some(saved) = saved? else {
                return Ok(());
            };
            saved
        };
        if let Some(hook) = &self.hook {
            hook(&rel, &text);
        }
        if let Some(history) = self.history.get() {
            // A version that can't be saved must not fail the save.
            let _ = history.saved(&doc_id, &text);
        }
        Ok(())
    }

    /// Points the note at a new path after its file was moved. The
    /// document stays the same.
    pub(crate) fn relocate(&self, relative_path: String, path: PathBuf) {
        let mut inner = self.lock();
        inner.relative_path = relative_path;
        inner.path = path;
    }

    /// The card table (LRN-03): every card id with the UTF-16 offset its
    /// anchor points at now (`None` when that text is gone) and its
    /// question.
    pub(crate) fn card_anchors(&self) -> Vec<CardAnchor> {
        let inner = self.lock();
        let cards = inner.state.doc.get_or_insert_map("cards");
        let txn = inner.state.doc.transact();
        let mut out: Vec<CardAnchor> = cards
            .iter(&txn)
            .filter_map(|(id, v)| {
                let Out::YMap(m) = v else { return None };
                let at = match m.get(&txn, "at") {
                    Some(Out::Any(Any::Buffer(b))) => StickyIndex::decode_v1(&b)
                        .ok()
                        .and_then(|s| s.get_offset(&txn))
                        .map(|o| o.index),
                    _ => None,
                };
                let q = match m.get(&txn, "q") {
                    Some(Out::Any(Any::String(s))) => s.to_string(),
                    _ => String::new(),
                };
                let source = match m.get(&txn, "src") {
                    Some(Out::Any(Any::String(s))) => Some(s.to_string()),
                    _ => None,
                };
                Some(CardAnchor {
                    id: id.to_owned(),
                    at,
                    question: q,
                    source,
                })
            })
            .collect();
        out.sort_by(|a, b| a.id.cmp(&b.id));
        out
    }

    /// Adds cards to the card table, each anchored at a UTF-16 offset in
    /// the body, and writes the change to the log. Returns the update, for
    /// an open copy of the note.
    pub(crate) fn add_card_anchors(&self, new: &[(String, u32, String)]) -> Result<Vec<u8>> {
        let inner = self.lock();
        let cards = inner.state.doc.get_or_insert_map("cards");
        let before = inner.state.doc.transact().state_vector();
        {
            let mut txn = inner.state.doc.transact_mut_with(origin::IMPORT);
            for (id, at, q) in new {
                let Some(sticky) = inner.body.sticky_index(&txn, *at, Assoc::After) else {
                    continue;
                };
                let q: String = q.chars().take(200).collect();
                cards.insert(
                    &mut txn,
                    id.as_str(),
                    MapPrelim::from_iter([
                        ("at", In::Any(Any::Buffer(sticky.encode_v1().into()))),
                        ("q", In::Any(Any::from(q))),
                    ]),
                );
            }
        }
        inner.state.flush(&self.log)?;
        let update = inner
            .state
            .doc
            .transact()
            .encode_state_as_update_v1(&before);
        Ok(update)
    }

    /// Sets where a card came from (JSON, LRN-06) and writes the change to
    /// the log. Returns the update, for an open copy of the note.
    pub(crate) fn set_card_source(&self, id: &str, source: &str) -> Result<Vec<u8>> {
        let inner = self.lock();
        let cards = inner.state.doc.get_or_insert_map("cards");
        let before = inner.state.doc.transact().state_vector();
        {
            let mut txn = inner.state.doc.transact_mut_with(origin::IMPORT);
            if let Some(Out::YMap(m)) = cards.get(&txn, id) {
                m.insert(&mut txn, "src", Any::from(source));
            }
        }
        inner.state.flush(&self.log)?;
        Ok(inner
            .state
            .doc
            .transact()
            .encode_state_as_update_v1(&before))
    }

    /// Applies an update made on a separate copy of this note that holds
    /// no text edits (the card table).
    pub(crate) fn apply_own_update(&self, update: &[u8]) -> Result<()> {
        let inner = self.lock();
        if inner.retired {
            return Err(Error::Locked);
        }
        inner.state.apply_logged(update)
    }

    /// Keeps an update from another device until the app takes it with
    /// [`Note::take_remote_edits`], so the text the app shows and the text
    /// its edits refer to stay the same.
    pub(crate) fn queue_remote(&self, update: Vec<u8>) {
        let mut inner = self.lock();
        if !inner.retired {
            inner.queued.push(update);
        }
    }

    /// True when updates wait for [`Note::take_remote_edits`].
    pub fn has_remote_edits(&self) -> bool {
        !self.lock().queued.is_empty()
    }

    /// Applies the updates from other devices received since the last call
    /// and returns the text edits they made, in order (each against the
    /// text after the ones before it), so the app can apply them to its
    /// text view without moving the cursor. Empty when there are none. The
    /// file is written too, so other apps see the edits while the note is
    /// open.
    pub fn take_remote_edits(&self) -> Result<Vec<crate::merge::Edit>> {
        let edits = {
            let mut inner = self.lock();
            if inner.retired {
                return Err(Error::Locked);
            }
            if inner.queued.is_empty() {
                return Ok(Vec::new());
            }
            let before = inner.body.get_string(&inner.state.doc.transact());
            let known = inner.state.doc.transact().state_vector();
            let queued = std::mem::take(&mut inner.queued);
            for update in &queued {
                inner.state.apply_logged(update)?;
            }
            // Lines typed at the same place on two devices (MD-12).
            for update in &queued {
                crate::daily::separate_joined_lines(&inner.state.doc, &inner.body, update, &known);
            }
            let after = inner.body.get_string(&inner.state.doc.transact());
            crate::merge::diff_sequential(&before, &after)
        };
        self.save()?;
        Ok(edits)
    }

    pub fn state_vector(&self) -> Vec<u8> {
        self.lock().state.state_vector()
    }

    pub fn encode_since(&self, state_vector: &[u8]) -> Result<Vec<u8>> {
        self.lock().state.encode_since(state_vector)
    }

    pub fn apply_update(&self, update: &[u8]) -> Result<()> {
        let inner = self.lock();
        if inner.retired {
            return Err(Error::Locked);
        }
        let known = inner.state.doc.transact().state_vector();
        inner.state.apply_remote(update)?;
        crate::daily::separate_joined_lines(&inner.state.doc, &inner.body, update, &known);
        Ok(())
    }

    /// Puts a newline between lines typed at the same place on two devices
    /// (MD-12), after `update` arrived on a document whose state vector was
    /// `known`. True when the text changed.
    pub(crate) fn separate_joined_lines(&self, update: &[u8], known: &yrs::StateVector) -> bool {
        let inner = self.lock();
        crate::daily::separate_joined_lines(&inner.state.doc, &inner.body, update, known)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn diffs() {
        assert_eq!(diff_utf16("abc", "abc"), (3, 0, ""));
        assert_eq!(diff_utf16("abc", "abXc"), (2, 0, "X"));
        assert_eq!(
            diff_utf16("hello world", "hello brave world"),
            (6, 0, "brave ")
        );
        assert_eq!(diff_utf16("a😀b", "a😃b"), (1, 2, "😃"));
        assert_eq!(diff_utf16("aaa", "aa"), (2, 1, ""));
        assert_eq!(diff_utf16("", "x"), (0, 0, "x"));
    }
}
