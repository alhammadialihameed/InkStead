// SPDX-License-Identifier: GPL-3.0-or-later

//! Updates from other devices (SYN-04, SYN-05).
//!
//! A batch of updates is written to this device's log first, so nothing is
//! lost when the app stops halfway. Then each update reaches the document
//! it belongs to:
//!
//! - the manifest: the folder tree on disk follows (see
//!   [`crate::materialize`]);
//! - the settings document: the observer hears `Settings` or `Handoff`;
//! - a note or page that the app has open: the update waits in the note or
//!   page editor until the app takes it (`take_remote_edits`,
//!   `take_remote_change`), so the app's view and the document never
//!   disagree about offsets;
//! - anything else: its readable file is written again.

use std::collections::{HashMap, HashSet};
use std::sync::Arc;

use yrs::updates::decoder::Decode;
use yrs::{Map, Transact, Update};

use crate::crdt::log::FileCursor;
use crate::doc::note::Note;
use crate::doc::notebook::{BOOK_FILE, Notebook};
use crate::error::Result;
use crate::ids::{ItemId, NotebookId, PageId};
use crate::library::{ChangeKind, Library};
use crate::manifest::{MANIFEST_DOC, Tree};
use crate::paths;
use crate::penbox::SETTINGS_DOC;
use crate::tree::ItemKind;
use crate::vault::marks::MARKS_DOC;

/// Merges the updates of one document in a batch into one.
fn group(updates: &[(String, Vec<u8>)]) -> Vec<(String, Vec<u8>)> {
    let mut order: Vec<String> = Vec::new();
    let mut by_doc: HashMap<String, Vec<Vec<u8>>> = HashMap::new();
    for (doc, data) in updates {
        if !by_doc.contains_key(doc) {
            order.push(doc.clone());
        }
        by_doc.entry(doc.clone()).or_default().push(data.clone());
    }
    order
        .into_iter()
        .filter_map(|doc| {
            let list = by_doc.remove(&doc)?;
            let merged = if list.len() == 1 {
                list.into_iter().next()?
            } else {
                yrs::merge_updates_v1(&list).ok()?
            };
            Some((doc, merged))
        })
        .collect()
}

impl Library {
    /// Applies updates (Yrs v1) from other devices. See the module notes.
    pub(crate) fn apply_remote_batch(&self, updates: &[(String, Vec<u8>)]) -> Result<()> {
        self.apply_batch(updates, None)
    }

    /// Applies updates that other devices wrote to their own log folders
    /// in a cloud folder (see [`crate::cloudfolder`]). They are in the log
    /// already, so nothing is appended; the log's index is refreshed once
    /// the notes' earlier states were taken.
    pub(crate) fn apply_shared_batch(
        &self,
        updates: &[(String, Vec<u8>)],
        seen: &HashMap<String, FileCursor>,
    ) -> Result<()> {
        if updates.is_empty() {
            self.log().refresh()?;
        } else {
            self.apply_batch(updates, Some(seen))?;
        }
        let _guard = self.lock_tree();
        self.reprotect_migration_records()
    }

    fn apply_batch(
        &self,
        updates: &[(String, Vec<u8>)],
        seen: Option<&HashMap<String, FileCursor>>,
    ) -> Result<()> {
        let shared = seen.is_some();
        if updates.is_empty() {
            return Ok(());
        }
        // Records of encrypted notes (SYN-23) come sealed, one by one; they
        // are stored as they came and opened when the library is unlocked.
        let (sealed, plain): (Vec<_>, Vec<_>) = updates
            .iter()
            .cloned()
            .partition(|(doc, _)| doc.starts_with(crate::vault::SEALED_PREFIX));
        let mut updates = group(&plain);
        let _guard = self.lock_tree();
        let vault = Arc::clone(self.log().vault());
        // What each note knew before, to find lines typed at the same place
        // on two devices (MD-12).
        let sealed_docs = sealed
            .iter()
            .filter_map(|(doc, _)| doc.strip_prefix(crate::vault::SEALED_PREFIX));
        let note_docs: HashSet<_> = updates
            .iter()
            .map(|(doc, _)| doc.as_str())
            .chain(sealed_docs)
            .filter(|doc| doc.starts_with("md:"))
            .collect();
        let mut known = HashMap::new();
        if let Some(seen) = seen {
            for (doc, records) in self.log().ingested_note_updates(seen, &note_docs)? {
                let vector = crate::crdt::update_state_vector(&doc, records)?;
                known.insert(doc, vector);
            }
        } else {
            for doc in note_docs {
                match crate::crdt::stored_state_vector(self.log(), doc) {
                    Ok(sv) => {
                        known.insert(doc.to_owned(), sv);
                    }
                    Err(crate::error::Error::Locked) => {}
                    Err(e) => return Err(e),
                }
            }
        }
        if shared {
            self.log().refresh()?;
        }
        let metadata = |doc: &str| matches!(doc, MANIFEST_DOC | SETTINGS_DOC | MARKS_DOC);
        if !shared {
            for (doc, data) in updates.iter().filter(|(doc, _)| metadata(doc)) {
                self.log().append_remote(doc, data)?;
            }
            // Store ciphertext before deciding which plain records the batch can append. An opening has to
            // cover all the protected records that have arrived, including ones from this batch.
            for (wire, data) in &sealed {
                let doc = &wire[crate::vault::SEALED_PREFIX.len()..];
                self.log().append_sealed(doc, data)?;
            }
        }
        self.apply_batch_metadata(&updates)?;
        if vault.is_set_up() {
            let known = self.refresh_incoming_protection(&updates)?;
            let mut deferred = HashSet::new();
            for (doc, data) in updates.iter().filter(|(doc, _)| !metadata(doc)) {
                if !self.incoming_doc_known(doc, &known) {
                    if !shared {
                        self.log().store_locked_update(doc, data)?;
                    }
                    deferred.insert(doc.clone());
                } else if !shared {
                    self.log().append_remote(doc, data)?;
                }
            }
            updates.retain(|(doc, _)| !deferred.contains(doc));
            if vault.is_unlocked() {
                self.flush_classified_incoming()?;
            }
        } else if !shared {
            for (doc, data) in updates.iter().filter(|(doc, _)| !metadata(doc)) {
                self.log().append_remote(doc, data)?;
            }
        }
        for (wire, data) in &sealed {
            let doc = &wire[crate::vault::SEALED_PREFIX.len()..];
            match vault.open_update(doc, data) {
                Ok(update) => updates.push((doc.to_owned(), update)),
                Err(crate::error::Error::Locked) => vault.mark_pending(doc),
                // A record that doesn't open is skipped; the log keeps it.
                Err(_) => {}
            }
        }
        // An encrypted note can't be written while locked: it waits for
        // the next unlock. E5: so does a document with sealed records and no decryption mark, or one whose state can't
        // be told, also when its id is missing from the sealed set.
        if !vault.is_unlocked() {
            let log = self.log();
            updates.retain(|(doc, _)| {
                if vault.is_sealed(doc) || log.stays_sealed(doc).unwrap_or(true) {
                    vault.mark_pending(doc);
                    false
                } else {
                    true
                }
            });
        }
        // Files left behind by notes and pages closed since.
        self.write_dirty()?;
        let touched: HashSet<String> = updates.iter().map(|(doc, _)| doc.clone()).collect();
        for (_, data) in updates
            .iter()
            .filter(|(doc, _)| doc == crate::study::history::STUDY_DOC)
        {
            self.apply_study_update(data)?;
        }
        // New, moved, trashed and restored items first; new items are
        // written from their documents, which this batch may hold.
        let report = self.reconcile_locked(false, &touched)?;
        let written: HashSet<&str> = report.documents.iter().map(String::as_str).collect();
        let tree = self.tree();
        let mut pages: Option<HashMap<PageId, NotebookId>> = None;
        let mut changed: Vec<String> = Vec::new();
        // Files that arrived in this batch may have companions waiting.
        for rel in &report.documents {
            crate::document::source_arrived(self, rel);
        }
        for (doc, data) in &updates {
            // The companions of a PDF or EPUB are derived files: the update
            // is in the log already, so a failure to write them (the file
            // missing, unreadable) must not hold back the other changes. They
            // are written again on the next open.
            match crate::document::route_remote(self, doc, data) {
                Ok(Some(path)) => {
                    changed.push(path);
                    continue;
                }
                Ok(None) => {}
                Err(_) => continue,
            }
            // Handwriting blocks (M4): standalone pages outside notebooks.
            if let Ok(Some(path)) = self.route_ink_block(&tree, doc, data) {
                changed.push(path);
                continue;
            }
            if let Some(item) = doc.strip_prefix("md:") {
                let Ok(id) = ItemId::parse(item) else {
                    continue;
                };
                let Some(path) = tree.path(&id) else { continue };
                if written.contains(path) {
                    continue;
                }
                if self.remote_note(doc, &id, path, data, known.get(doc))? {
                    changed.push(path.to_owned());
                }
            } else if let Some(nb) = doc.strip_prefix("book:") {
                let Ok(nb) = NotebookId::parse(nb) else {
                    continue;
                };
                if let Some(path) = self.remote_book(&tree, &nb, data, &written)? {
                    changed.push(path);
                }
            } else if let Some(page) = doc.strip_prefix("page:") {
                let Ok(page) = PageId::parse(page) else {
                    continue;
                };
                let map = pages.get_or_insert_with(|| self.page_notebooks(&tree));
                let Some(nb) = map.get(&page).cloned() else {
                    continue;
                };
                if let Some(path) = self.remote_page(&tree, &nb, &page, doc, data, &written)? {
                    changed.push(path);
                }
            }
        }
        changed.sort();
        changed.dedup();
        if !changed.is_empty() {
            let refs: Vec<&str> = changed.iter().map(String::as_str).collect();
            self.index_refresh(&refs);
        }
        for path in changed {
            self.notify(ChangeKind::Document, Some(path));
        }
        Ok(())
    }

    fn apply_batch_metadata(&self, updates: &[(String, Vec<u8>)]) -> Result<()> {
        if let Some((_, data)) = updates.iter().find(|(doc, _)| doc == MANIFEST_DOC) {
            self.manifest.apply_logged(data)?;
            self.forget_tree();
        }
        if let Some((_, data)) = updates.iter().find(|(doc, _)| doc == SETTINGS_DOC) {
            self.apply_settings_update(data)?;
        }
        // Rebuild the protected set from the batch's tree and settings before routing content.
        self.tree();
        Ok(())
    }

    pub(crate) fn refresh_incoming_protection(
        &self,
        updates: &[(String, Vec<u8>)],
    ) -> Result<HashSet<String>> {
        let tree = self.tree();
        let mut protected_items = HashSet::new();
        for folder in self.encrypted_folder_ids()? {
            if let Ok(folder) = ItemId::parse(&folder) {
                protected_items.extend(tree.subtree(&folder));
            }
        }
        let vault = self.log().vault();
        let protected_books = vault.notebooks();
        let mut protected_notes = Self::sealed_items(&tree);
        let mut known = HashSet::new();
        for (id, entry) in &tree.entries {
            let protected_parent = protected_items.contains(id)
                || entry
                    .original_parent
                    .as_ref()
                    .is_some_and(|parent| protected_items.contains(parent));
            if matches!(entry.kind, ItemKind::Note | ItemKind::Text) {
                known.insert(id.to_string());
                if entry.kind == ItemKind::Note && protected_parent {
                    protected_notes.insert(id.to_string());
                }
            }
            if entry.kind == ItemKind::InkBlock {
                if let Some(page) = entry
                    .notebook
                    .as_deref()
                    .and_then(|doc| doc.strip_prefix("page:"))
                {
                    known.insert(page.to_owned());
                }
                continue;
            }
            let Some(nb) = entry
                .notebook
                .as_deref()
                .and_then(|id| NotebookId::parse(id).ok())
            else {
                continue;
            };
            let book_doc = crate::doc::notebook::book_doc_id(&nb);
            let mut pages = self.notebook_page_ids(&nb).unwrap_or_default();
            if updates.iter().any(|(doc, _)| doc == &book_doc) {
                pages.extend(self.incoming_book_pages(&book_doc, updates)?);
            }
            known.insert(nb.to_string());
            let protected = protected_parent || protected_books.contains(nb.as_str());
            if protected {
                vault.add_sealed_book_key(nb.as_str());
                if let Some(path) = tree.path(id) {
                    vault.add_sealed_dir(&paths::fs_path(self.root(), path));
                }
            }
            for page in pages {
                if protected {
                    vault.add_sealed_book_key(page.as_str());
                }
                known.insert(page.to_string());
            }
        }
        vault.set_sealed(protected_notes);
        Ok(known)
    }

    fn incoming_book_pages(
        &self,
        doc_id: &str,
        updates: &[(String, Vec<u8>)],
    ) -> Result<Vec<PageId>> {
        let doc = crate::crdt::new_doc();
        let pages = doc.get_or_insert_map("pages");
        let prior = match self.log().read_doc(doc_id) {
            Ok(records) => records,
            Err(crate::error::Error::Locked) => Vec::new(),
            Err(error) => return Err(error),
        };
        {
            let mut txn = doc.transact_mut();
            for update in prior.iter().chain(
                updates
                    .iter()
                    .filter(|(id, _)| id == doc_id)
                    .map(|(_, data)| data),
            ) {
                let update =
                    Update::decode_v1(update).map_err(|error| crate::error::Error::Crdt {
                        doc: doc_id.to_owned(),
                        message: error.to_string(),
                    })?;
                txn.apply_update(update)
                    .map_err(|error| crate::error::Error::Crdt {
                        doc: doc_id.to_owned(),
                        message: error.to_string(),
                    })?;
            }
        }
        let txn = doc.transact();
        Ok(pages
            .keys(&txn)
            .filter_map(|id| PageId::parse(id).ok())
            .collect())
    }

    fn incoming_doc_known(&self, doc: &str, known: &HashSet<String>) -> bool {
        crate::vault::item_of(doc).is_none_or(|item| known.contains(item))
            || self.log().vault().is_sealed(doc)
            || self.log().stays_sealed(doc).unwrap_or(false)
    }

    pub(crate) fn flush_classified_incoming(&self) -> Result<()> {
        let known = self.refresh_incoming_protection(&[])?;
        let log = self.log();
        let first = log.seal_locked_updates_when(|doc| self.incoming_doc_known(doc, &known));
        // A kept book update can establish the membership of a kept page.
        let stats = if first.sealed > 0 && first.kept > 0 {
            let known = self.refresh_incoming_protection(&[])?;
            log.seal_locked_updates_when(|doc| self.incoming_doc_known(doc, &known))
        } else {
            first
        };
        if stats.kept > 0 {
            crate::crash::log_event("locked_updates.kept", None);
        }
        self.dirty
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .extend(log.vault().take_pending());
        Ok(())
    }

    /// A note changed on another device. True when its file was written.
    fn remote_note(
        &self,
        doc: &str,
        id: &ItemId,
        path: &str,
        data: &[u8],
        known: Option<&yrs::StateVector>,
    ) -> Result<bool> {
        if let Some(note) = self
            .open_notes()
            .into_iter()
            .find(|(_, n)| n.doc_id() == doc)
            .map(|(_, n)| n)
        {
            note.queue_remote(data.to_vec());
            self.dirty
                .lock()
                .unwrap_or_else(|e| e.into_inner())
                .insert(doc.to_owned());
            self.notify(ChangeKind::Document, Some(path.to_owned()));
            return Ok(false);
        }
        // An edit made to the file outside Inkstead goes in first, so the
        // file written next keeps it.
        let report = self.check_content(id, path, ItemKind::Note)?;
        self.after_reconcile(&report);
        // Cloud folder mode: that edit is still settling. Writing the log's
        // text now would lose it; the file is written once it is read in.
        if report.settling {
            self.dirty
                .lock()
                .unwrap_or_else(|e| e.into_inner())
                .insert(doc.to_owned());
            return Ok(false);
        }
        let note = Note::open(
            Arc::clone(self.log()),
            doc.to_owned(),
            path.to_owned(),
            paths::fs_path(self.root(), path),
            self.save_hook(),
        )?;
        if let Some(known) = known {
            note.separate_joined_lines(data, known);
        }
        note.save()?;
        Ok(true)
    }

    /// The folder path of the live notebook with this id.
    fn book_path(&self, tree: &Tree, nb: &NotebookId) -> Option<String> {
        tree.paths
            .iter()
            .find(|(id, _)| {
                tree.entry(id).is_some_and(|e| {
                    e.kind == ItemKind::Notebook && e.notebook.as_deref() == Some(nb.as_str())
                })
            })
            .map(|(_, p)| p.clone())
    }

    /// Runs `f` on the open notebook, or on a copy loaded from the log.
    fn with_book<T>(
        &self,
        nb: &NotebookId,
        path: &str,
        f: impl FnOnce(&Notebook, bool) -> Result<T>,
    ) -> Result<Option<T>> {
        if let Some(book) = self.open_notebook_if_live(nb) {
            let book = book.lock().unwrap_or_else(|e| e.into_inner());
            return f(&book, true).map(Some);
        }
        let dir = paths::fs_path(self.root(), path);
        if !crate::vault::files::file_exists(&dir.join(BOOK_FILE)) {
            return Ok(None);
        }
        let book = Notebook::open(Arc::clone(self.log()), dir)?;
        f(&book, false).map(Some)
    }

    fn remote_book(
        &self,
        tree: &Tree,
        nb: &NotebookId,
        data: &[u8],
        written: &HashSet<&str>,
    ) -> Result<Option<String>> {
        let Some(path) = self.book_path(tree, nb) else {
            return Ok(None);
        };
        if written.contains(path.as_str()) {
            return Ok(None);
        }
        let log = Arc::clone(self.log());
        let done = self.with_book(nb, &path, |book, open| {
            if open {
                book.apply_logged(data)?;
            } else {
                // Loaded from the log with the change in it: pages turned
                // there get their preview turned too (PAG-28).
                book.follow_turns(&book.saved_turns())?;
            }
            book.save()?;
            // Pages that arrived before their entry in the notebook.
            for id in book.page_ids() {
                let file = book.dir().join(format!("{id}.inkj"));
                if !file.exists() && log.has_doc(&crate::doc::page::page_doc_id(&id))? {
                    book.write_page(&id)?;
                }
            }
            Ok(())
        })?;
        Ok(done.map(|_| path))
    }

    fn remote_page(
        &self,
        tree: &Tree,
        nb: &NotebookId,
        page: &PageId,
        doc: &str,
        data: &[u8],
        written: &HashSet<&str>,
    ) -> Result<Option<String>> {
        let Some(path) = self.book_path(tree, nb) else {
            return Ok(None);
        };
        if written.contains(path.as_str()) {
            return Ok(None);
        }
        let dirty = &self.dirty;
        let done = self.with_book(nb, &path, |book, _| {
            if let Some(editor) = book.cached_editor(page) {
                editor
                    .lock()
                    .unwrap_or_else(|e| e.into_inner())
                    .queue_remote(data.to_vec());
                dirty
                    .lock()
                    .unwrap_or_else(|e| e.into_inner())
                    .insert(doc.to_owned());
                return Ok(());
            }
            if book.page_ids().contains(page) {
                book.write_page(page)?;
            }
            Ok(())
        })?;
        Ok(done.map(|_| path))
    }

    /// Which notebook each page belongs to.
    fn page_notebooks(&self, tree: &Tree) -> HashMap<PageId, NotebookId> {
        let mut out = HashMap::new();
        for id in tree.paths.keys() {
            let Some(entry) = tree.entry(id) else {
                continue;
            };
            let Some(nb) = entry
                .notebook
                .as_deref()
                .and_then(|n| NotebookId::parse(n).ok())
            else {
                continue;
            };
            for page in self.notebook_page_ids(&nb).unwrap_or_default() {
                out.insert(page, nb.clone());
            }
        }
        out
    }

    /// Writes the files of documents whose note or page was open with
    /// updates the app never took, once they are closed.
    pub(crate) fn write_dirty(&self) -> Result<()> {
        let docs: Vec<String> = self
            .dirty
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .iter()
            .cloned()
            .collect();
        if docs.is_empty() {
            return Ok(());
        }
        let open_notes: HashSet<String> = self
            .open_notes()
            .into_iter()
            .map(|(_, n)| n.doc_id())
            .collect();
        let tree = self.tree();
        let mut pages: Option<HashMap<PageId, NotebookId>> = None;
        let mut done: Vec<String> = Vec::new();
        let vault = Arc::clone(self.log().vault());
        for doc in docs {
            if let Some(item) = doc.strip_prefix("md:") {
                if open_notes.contains(&doc) || (vault.is_sealed(&doc) && !vault.is_unlocked()) {
                    continue;
                }
                if let Ok(id) = ItemId::parse(item)
                    && let Some(path) = tree.path(&id)
                {
                    // An outside edit goes in first; one still settling
                    // keeps the note waiting.
                    let report = self.check_content(&id, path, ItemKind::Note)?;
                    self.after_reconcile(&report);
                    if report.settling {
                        continue;
                    }
                    let note = Note::open(
                        Arc::clone(self.log()),
                        doc.clone(),
                        path.to_owned(),
                        paths::fs_path(self.root(), path),
                        self.save_hook(),
                    )?;
                    note.save()?;
                }
                done.push(doc);
            } else if let Some(page) = doc.strip_prefix("page:") {
                let Ok(page) = PageId::parse(page) else {
                    done.push(doc);
                    continue;
                };
                let map = pages.get_or_insert_with(|| self.page_notebooks(&tree));
                let Some(nb) = map.get(&page).cloned() else {
                    done.push(doc);
                    continue;
                };
                let Some(path) = self.book_path(&tree, &nb) else {
                    done.push(doc);
                    continue;
                };
                let finished = self
                    .with_book(&nb, &path, |book, _| {
                        if book.cached_editor(&page).is_some() {
                            return Ok(false);
                        }
                        book.write_page(&page)?;
                        Ok(true)
                    })?
                    .unwrap_or(true);
                if finished {
                    done.push(doc);
                }
            } else {
                done.push(doc);
            }
        }
        let mut dirty = self.dirty.lock().unwrap_or_else(|e| e.into_inner());
        for doc in done {
            dirty.remove(&doc);
        }
        Ok(())
    }
}
