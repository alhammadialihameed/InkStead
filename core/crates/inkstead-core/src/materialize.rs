// SPDX-License-Identifier: GPL-3.0-or-later

//! Keeping the folder and the manifest in line (SYN-02).
//!
//! The cache records where each manifest item is on disk and what the core
//! last wrote to each file. Two steps compare the three:
//!
//! 1. Reading the folder ([`Library::scan_external_locked`]): items and files
//!    that changed outside Inkstead go into the manifest and documents. A
//!    new file gets an item; a missing one goes to the trash (ORG-05); a
//!    missing and a new one with the same content are a rename or move; a
//!    note edited elsewhere is merged three ways; a changed `book.json` or
//!    page file is read by id.
//! 2. Writing the tree ([`Library::apply_tree`]): what the manifest says
//!    (changed by this device or another) is done on disk: folders made,
//!    items moved, renamed, trashed, restored or deleted, and new items
//!    written from their documents.
//!
//! The core's own writes are recorded as they happen, so they never look
//! like changes made outside Inkstead.

use std::collections::{BTreeSet, HashMap, HashSet};
use std::fs;
use std::path::{Path, PathBuf};
use std::sync::Arc;

use crate::book::BookFile;
use crate::cache::ItemRecord;
use crate::crdt::log::Protection;
use crate::crdt::{is_ahead, origin, stored_state, stored_state_vector};
use crate::doc::note::{Note, note_doc_id};
use crate::doc::notebook::{BOOK_FILE, Notebook, book_doc_id};
use crate::doc::page::page_doc_id;
use crate::error::{IoContext, Result};
use crate::ids::{ItemId, NotebookId};
use crate::ink::inkj::InkjFile;
use crate::library::{ChangeKind, INKSTEAD_DIR, Library, file_record};
use crate::manifest::{Entry, Tree};
use crate::paths;
use crate::trash::TRASH_DIR;
use crate::tree::ItemKind;
use crate::util::{b64_decode, b64_encode, mtime_ms, now_ms};

/// What a reconcile changed.
#[derive(Clone, Debug, Default)]
pub(crate) struct Report {
    /// The tree changed: lists need a refresh.
    pub tree: bool,
    /// Items whose content changed (item paths).
    pub documents: Vec<String>,
    /// Paths that moved: (old, new).
    pub moved: Vec<(String, String)>,
    /// Plain-language notes for the sync status (SYN-02, SYN-05).
    pub notices: Vec<String>,
    /// Cloud folder mode: a file changed outside Inkstead is still
    /// settling and was not read in, so it must not be written over yet.
    pub settling: bool,
}

impl Report {
    fn merge(&mut self, other: Report) {
        self.tree |= other.tree;
        self.documents.extend(other.documents);
        self.moved.extend(other.moved);
        self.notices.extend(other.notices);
        self.settling |= other.settling;
    }
}

fn depth(path: &str) -> usize {
    if path.is_empty() {
        0
    } else {
        path.matches('/').count() + 1
    }
}

fn read_bytes(path: &Path) -> Option<Vec<u8>> {
    fs::read(path).ok()
}

impl Library {
    /// Adds a manifest entry for an item the core just created at `rel`.
    pub(crate) fn register_new(
        &self,
        rel: &str,
        kind: ItemKind,
        notebook: Option<&str>,
    ) -> Result<ItemId> {
        let id = self.register_entry(rel, kind, notebook)?;
        self.record_files(rel, kind);
        Ok(id)
    }

    /// [`Library::register_new`] without recording what is on disk.
    pub(crate) fn register_entry(
        &self,
        rel: &str,
        kind: ItemKind,
        notebook: Option<&str>,
    ) -> Result<ItemId> {
        let parent_rel = paths::parent(rel);
        let parent = if parent_rel.is_empty() {
            None
        } else {
            self.id_locked(parent_rel)
        };
        let mut entry = Entry::new(
            kind,
            paths::name(rel),
            parent,
            self.device_id().as_str(),
            self.hlc.now(),
        );
        entry.notebook = notebook.map(str::to_owned);
        let id = entry.id.clone();
        self.manifest.add(&[entry], origin::LOCAL_UI);
        self.commit_manifest()?;
        self.record_live(&id, rel, kind)?;
        Ok(id)
    }

    /// [`Library::register_new`] with an id chosen by the caller (M6: daily
    /// notes and their folders get ids derived from their path, so two
    /// devices that create the same one offline make the same item). An
    /// entry that is already in the manifest is kept as it is.
    pub(crate) fn register_new_with_id(
        &self,
        rel: &str,
        kind: ItemKind,
        id: &ItemId,
    ) -> Result<()> {
        if self.manifest.entry(id).is_none() {
            let parent_rel = paths::parent(rel);
            let parent = if parent_rel.is_empty() {
                None
            } else {
                self.id_locked(parent_rel)
            };
            let mut entry = Entry::new(
                kind,
                paths::name(rel),
                parent,
                self.device_id().as_str(),
                self.hlc.now(),
            );
            entry.id = id.clone();
            self.manifest.add(&[entry], origin::LOCAL_UI);
            self.commit_manifest()?;
        }
        self.record_live(id, rel, kind)?;
        self.record_files(rel, kind);
        Ok(())
    }

    /// M6: turns a `file` item at a `.txt` or `.base` path into a text
    /// document: the manifest kind changes, the blob is dropped and the
    /// file's text goes into the document.
    pub(crate) fn convert_to_text(&self, id: &ItemId, rel: &str) -> Result<()> {
        if self.manifest.set_kind(id, ItemKind::Text, origin::IMPORT) {
            self.manifest.set_blob(id, None, origin::IMPORT);
            self.commit_manifest()?;
        }
        self.record_live(id, rel, ItemKind::Text)?;
        let fresh = !self.log().has_doc(&note_doc_id(id))?;
        self.adopt_note_file(id, rel, fresh)?;
        self.record_files(rel, ItemKind::Text);
        Ok(())
    }

    fn record_live(&self, id: &ItemId, rel: &str, kind: ItemKind) -> Result<()> {
        self.cache.set_item(&ItemRecord {
            item: id.to_string(),
            path: rel.to_owned(),
            kind: kind.as_str().to_owned(),
            trashed: false,
        })
    }

    /// Records what is on disk at `rel` now as written by the core.
    pub(crate) fn record_files(&self, rel: &str, kind: ItemKind) {
        let abs = paths::fs_path(self.root(), rel);
        let mut files = Vec::new();
        match kind {
            ItemKind::Note | ItemKind::File | ItemKind::Text => files.push((rel.to_owned(), abs)),
            ItemKind::InkBlock => files.push((rel.to_owned(), abs)),
            ItemKind::Notebook => {
                for entry in fs::read_dir(&abs).into_iter().flatten().flatten() {
                    let name = entry.file_name().to_string_lossy().into_owned();
                    if name == BOOK_FILE || name.ends_with(".inkj") {
                        files.push((paths::join(rel, &name), entry.path()));
                    }
                }
            }
            ItemKind::Folder => {}
        }
        for (rel, abs) in files {
            if let Some(bytes) = read_bytes(&abs)
                && let Some(mut record) = file_record(&abs, &bytes)
            {
                if kind == ItemKind::Note && self.in_encrypted_folder(&rel) {
                    record.base = None;
                }
                let _ = self.cache.set_file(&rel, &record);
            }
        }
    }

    /// Every visible item on disk, folders included, parents before
    /// children.
    pub(crate) fn scan_disk(&self) -> Vec<(String, ItemKind)> {
        let mut out = Vec::new();
        // Cloud folder mode: files the provider has not brought yet.
        let mut not_local = self.cloud().map(|_| BTreeSet::new());
        let mut stack = vec![String::new()];
        while let Some(rel) = stack.pop() {
            let Ok(children) = self.read_folder(&rel) else {
                continue;
            };
            for (child, abs, kind) in children {
                if kind == ItemKind::Folder {
                    stack.push(child.clone());
                }
                if let Some(not_local) = not_local.as_mut() {
                    if abs
                        .file_name()
                        .and_then(|n| n.to_str())
                        .is_some_and(crate::cloudfolder::is_placeholder_name)
                    {
                        not_local.insert(child.clone());
                    } else if kind == ItemKind::Notebook {
                        stand_ins_within(&abs, &child, not_local);
                    }
                }
                out.push((child, kind));
            }
        }
        if let (Some(cf), Some(not_local)) = (self.cloud(), not_local) {
            cf.set_not_local(not_local);
        }
        out.sort_by(|a, b| depth(&a.0).cmp(&depth(&b.0)).then_with(|| a.0.cmp(&b.0)));
        out
    }

    /// The first scan of a library: every item gets a manifest entry. Notes
    /// that have history from M2 (document `md:<path>`) keep it.
    pub(crate) fn migrate(&self) -> Result<()> {
        let disk = self.scan_disk();
        let mut ids: HashMap<String, ItemId> = HashMap::new();
        let mut entries = Vec::new();
        let device = self.device_id().to_string();
        for (rel, kind) in &disk {
            let parent = ids.get(paths::parent(rel)).cloned();
            let mut entry = Entry::new(*kind, paths::name(rel), parent, &device, self.hlc.now());
            if *kind == ItemKind::Notebook {
                entry.notebook = self.book_id_at(rel);
            }
            ids.insert(rel.clone(), entry.id.clone());
            entries.push(entry);
        }
        self.manifest.add(&entries, origin::IMPORT);
        self.manifest.mark_migrated();
        self.commit_manifest()?;
        self.cache.clear_items()?;
        for e in &entries {
            let rel = &disk
                .iter()
                .find(|(r, _)| ids[r] == e.id)
                .map(|(r, _)| r.clone())
                .unwrap_or_default();
            self.record_live(&e.id, rel, e.kind)?;
            if e.kind == ItemKind::Text {
                self.adopt_note_file(&e.id, rel, true)?;
            }
            if e.kind == ItemKind::Note {
                // History kept under the M2 document id comes along.
                let legacy = format!("md:{rel}");
                if let Some(state) = stored_state(self.log(), &legacy)? {
                    self.log().append(
                        crate::crdt::log::RecordKind::Snapshot,
                        &note_doc_id(&e.id),
                        &state,
                    )?;
                }
                self.adopt_note_file(&e.id, rel, true)?;
            }
            self.record_files(rel, e.kind);
        }
        Ok(())
    }

    fn book_id_at(&self, rel: &str) -> Option<String> {
        let path = paths::fs_path(self.root(), rel).join(BOOK_FILE);
        let bytes = fs::read(&path).ok()?;
        BookFile::parse(&bytes, &path)
            .ok()
            .map(|b| b.id.to_string())
    }

    /// Makes the note document and its file agree for a note the cache has
    /// no record of. With `file_wins` (or no document yet) the file's text
    /// goes into the document; otherwise the document is written to the
    /// file.
    pub(crate) fn adopt_note_file(&self, id: &ItemId, rel: &str, file_wins: bool) -> Result<()> {
        let abs = paths::fs_path(self.root(), rel);
        let log = self.log();
        let vault = log.vault();
        let Ok(Some(text)) = crate::vault::read_note_file(vault, &abs) else {
            return Ok(());
        };
        // A file can arrive before the manifest, so classify its destination before importing it.
        if crate::vault::is_encrypted_path(rel)
            || (rel.ends_with(".md") && self.in_encrypted_folder(rel))
        {
            vault.add_sealed(id.as_str());
        }
        let doc = note_doc_id(id);
        let protection = log.protection(&doc, true).unwrap_or(Protection::Pending);
        if protection == Protection::Pending
            || (!vault.is_unlocked() && protection == Protection::Sealed)
        {
            if file_wins && !log.has_doc(&doc)? {
                log.append_incoming(&doc, &Note::initial_update(&text), true)?;
            }
            return Ok(());
        }
        let note = match self.open_note_if_live(rel) {
            Some(n) => n,
            None => Arc::new(Note::open(
                Arc::clone(self.log()),
                note_doc_id(id),
                rel.to_owned(),
                abs,
                None,
            )?),
        };
        if note.text() != text && file_wins {
            note.set_text_with_origin(&text, origin::IMPORT);
        }
        note.save()
    }

    /// Reads changes made outside Inkstead into the manifest and documents.
    pub(crate) fn scan_external_locked(&self) -> Result<Report> {
        let mut report = Report::default();
        let tree = self.tree();
        let records: HashMap<ItemId, ItemRecord> = self
            .cache
            .items()?
            .into_iter()
            .filter_map(|r| ItemId::parse(&r.item).ok().map(|id| (id, r)))
            .collect();
        let mut live_by_path: HashMap<String, ItemId> = records
            .iter()
            .filter(|(id, r)| !r.trashed && tree.entry(id).is_some())
            .map(|(id, r)| (r.path.to_lowercase(), id.clone()))
            .collect();
        let disk = self.scan_disk();
        let pending = self.pending_import_items(&tree);
        let mut seen: HashSet<ItemId> = HashSet::new();
        let mut added: Vec<(String, ItemKind)> = Vec::new();
        for (rel, kind) in &disk {
            if tree.id_at(rel).is_some_and(|id| pending.contains(id)) {
                continue;
            }
            let lower = rel.to_lowercase();
            if let Some(id) = live_by_path.get(&lower).cloned() {
                let rec = &records[&id];
                if rec.kind == ItemKind::File.as_str() && *kind == ItemKind::Text {
                    // M6: a text file recorded before M6 becomes a text
                    // document, keeping its item.
                    self.convert_to_text(&id, rel)?;
                    seen.insert(id.clone());
                    continue;
                }
                if rec.kind == kind.as_str() {
                    seen.insert(id.clone());
                    if rec.path != *rel {
                        // Same item, the name differs only in case or form.
                        self.record_live(&id, rel, *kind)?;
                    }
                    report.merge(self.check_content(&id, rel, *kind)?);
                    continue;
                }
                live_by_path.remove(&lower);
            }
            // Not recorded: an item the manifest has at this path (a fresh
            // cache, or one written before a crash) is taken as it is.
            if let Some(id) = tree.id_at(rel).cloned()
                && tree.entry(&id).is_some_and(|e| e.kind == *kind)
                && !seen.contains(&id)
                && records
                    .get(&id)
                    .is_none_or(|r| r.trashed || r.path.to_lowercase() == lower)
            {
                seen.insert(id.clone());
                self.record_live(&id, rel, *kind)?;
                if kind.is_text_doc() && self.cache.file(rel).is_none() {
                    let fresh = !self.log().has_doc(&note_doc_id(&id))?;
                    self.adopt_note_file(&id, rel, fresh)?;
                }
                if *kind == ItemKind::Notebook {
                    self.adopt_notebook(&id, rel)?;
                }
                self.record_files(rel, *kind);
                continue;
            }
            added.push((rel.clone(), *kind));
        }
        let mut removed: Vec<(ItemId, ItemRecord)> = records
            .iter()
            .filter(|(id, r)| {
                !r.trashed
                    && !seen.contains(*id)
                    && !pending.contains(*id)
                    && tree.entry(id).is_some()
            })
            .map(|(id, r)| (id.clone(), r.clone()))
            .collect();
        removed.sort_by_key(|a| depth(&a.1.path));
        if let Some(cf) = self.cloud() {
            // A new item that is not on the device yet waits until it is.
            added.retain(|(rel, _)| paths::fs_path(self.root(), rel).exists());
            // New and missing items settle together, so a rename made
            // elsewhere is seen as one.
            let log_pending = self.log().others_pending();
            let mut keys = HashSet::new();
            let mut all = true;
            for (rel, _) in &added {
                let (size, mtime) = fingerprint(&paths::fs_path(self.root(), rel));
                let key = format!("add:{rel}");
                all &= cf.settled(&key, size, mtime, log_pending);
                keys.insert(key);
            }
            for (_, rec) in &removed {
                let key = format!("del:{}", rec.path);
                all &= cf.settled(&key, 0, 0, log_pending);
                keys.insert(key);
            }
            cf.retain_pending(|k| {
                !(k.starts_with("add:") || k.starts_with("del:")) || keys.contains(k)
            });
            if all {
                cf.retain_pending(|k| !keys.contains(k));
            } else {
                added.clear();
                removed.clear();
            }
        }
        if added.is_empty() && removed.is_empty() {
            return Ok(report);
        }
        report.tree = true;

        // Renames and moves: a missing item and a new one with the same
        // content.
        let mut renamed: HashMap<String, ItemId> = HashMap::new();
        let mut matched_removed: HashSet<ItemId> = HashSet::new();
        for (rel, kind) in &added {
            let candidate = removed.iter().find(|(id, rec)| {
                !matched_removed.contains(id)
                    && rec.kind == kind.as_str()
                    && self.same_content(id, rec, rel, *kind, &tree, &renamed)
            });
            if let Some((id, _)) = candidate {
                matched_removed.insert(id.clone());
                renamed.insert(rel.clone(), id.clone());
            }
        }
        let mut new_entries: Vec<Entry> = Vec::new();
        let mut new_ids: HashMap<String, ItemId> = HashMap::new();
        let device = self.device_id().to_string();
        let id_of_parent = |rel: &str,
                            renamed: &HashMap<String, ItemId>,
                            new_ids: &HashMap<String, ItemId>|
         -> Option<ItemId> {
            let parent = paths::parent(rel);
            if parent.is_empty() {
                return None;
            }
            renamed
                .get(parent)
                .or_else(|| new_ids.get(parent))
                .cloned()
                .or_else(|| records_path_id(&records, parent))
                .or_else(|| tree.id_at(parent).cloned())
        };
        for (rel, kind) in &added {
            if let Some(id) = renamed.get(rel) {
                let parent = id_of_parent(rel, &renamed, &new_ids);
                let old = tree.entry(id).cloned();
                if let Some(old) = old {
                    if old.parent != parent {
                        self.manifest.set_parent(
                            id,
                            parent.as_ref(),
                            &self.hlc.now(),
                            origin::IMPORT,
                        );
                    }
                    self.manifest.set_name(id, paths::name(rel), origin::IMPORT);
                    let old_path = records[id].path.clone();
                    self.cache.move_files(&old_path, rel)?;
                    self.cache.move_items(&old_path, rel)?;
                    self.record_live(id, rel, *kind)?;
                    self.follow_move(&old_path, rel);
                    report.moved.push((old_path, rel.clone()));
                }
                continue;
            }
            // Inside a folder that was renamed: the folder's item keeps
            // its children.
            let parent = id_of_parent(rel, &renamed, &new_ids);
            let mut entry = Entry::new(*kind, paths::name(rel), parent, &device, self.hlc.now());
            if *kind == ItemKind::Notebook {
                entry.notebook = self.book_id_at(rel);
            }
            new_ids.insert(rel.clone(), entry.id.clone());
            new_entries.push(entry);
        }
        self.manifest.add(&new_entries, origin::IMPORT);
        for e in &new_entries {
            let rel = new_ids
                .iter()
                .find(|(_, id)| **id == e.id)
                .map(|(r, _)| r.clone())
                .unwrap_or_default();
            self.record_live(&e.id, &rel, e.kind)?;
            if e.kind.is_text_doc() {
                self.adopt_note_file(&e.id, &rel, true)?;
            }
            self.record_files(&rel, e.kind);
            report.documents.push(rel);
        }
        let bound = self.bind_staged_imports(&new_ids, &new_entries);
        if self.active_run().is_some() {
            bound?;
        }
        // Gone from disk: to the trash, unless an item above went too.
        let now = now_ms();
        let mut trashed_paths: Vec<String> = Vec::new();
        for (id, rec) in &removed {
            if matched_removed.contains(id) {
                continue;
            }
            if trashed_paths.iter().any(|p| paths::is_within(&rec.path, p)) {
                self.cache.remove_item(id.as_str())?;
                continue;
            }
            let Some(entry) = tree.entry(id) else {
                continue;
            };
            if entry.kind == ItemKind::File && entry.blob.is_none() {
                // Nothing to bring it back from.
                self.manifest.remove(&tree.subtree(id), origin::IMPORT);
            } else {
                let sv = self.trash_state_vectors(&tree, id)?;
                self.manifest.trash(
                    id,
                    now,
                    &sv,
                    self.device_id().as_str(),
                    entry.parent.as_ref(),
                    origin::IMPORT,
                );
            }
            self.cache.remove_item(id.as_str())?;
            self.cache.remove_files_within(&rec.path)?;
            trashed_paths.push(rec.path.clone());
            report.notices.push(format!(
                "{} was deleted outside Inkstead and moved to the trash",
                entry.name
            ));
        }
        self.commit_manifest()?;
        Ok(report)
    }

    fn same_content(
        &self,
        id: &ItemId,
        rec: &ItemRecord,
        rel: &str,
        kind: ItemKind,
        tree: &Tree,
        renamed: &HashMap<String, ItemId>,
    ) -> bool {
        match kind {
            ItemKind::Note | ItemKind::File | ItemKind::Text | ItemKind::InkBlock => {
                let Some(old) = self.cache.file(&rec.path) else {
                    return false;
                };
                read_bytes(&paths::fs_path(self.root(), rel))
                    .is_some_and(|b| *blake3::hash(&b).as_bytes() == old.hash)
            }
            ItemKind::Notebook => {
                let nb = tree.entry(id).and_then(|e| e.notebook.clone());
                nb.is_some() && nb == self.book_id_at(rel)
            }
            ItemKind::Folder => {
                // A folder whose children moved with it.
                renamed.iter().any(|(new, child)| {
                    paths::parent(new) == rel
                        && self
                            .cache
                            .item(child.as_str())
                            .is_some_and(|c| paths::parent(&c.path) == rec.path)
                })
            }
        }
    }

    /// The notebook item is known but the cache has no record of its files.
    fn adopt_notebook(&self, id: &ItemId, rel: &str) -> Result<()> {
        let Some(nb) = self.book_id_at(rel) else {
            return Ok(());
        };
        if self
            .tree()
            .entry(id)
            .and_then(|e| e.notebook.clone())
            .as_deref()
            != Some(nb.as_str())
        {
            self.manifest.set_notebook(id, &nb, origin::IMPORT);
            self.commit_manifest()?;
        }
        Ok(())
    }

    /// Looks for changes made outside Inkstead to a known item's files.
    pub(crate) fn check_content(&self, id: &ItemId, rel: &str, kind: ItemKind) -> Result<Report> {
        let mut report = Report::default();
        let abs = paths::fs_path(self.root(), rel);
        if let Some(cf) = self.cloud()
            && !matches!(kind, ItemKind::Folder | ItemKind::Notebook)
            && let Ok(meta) = fs::metadata(&abs)
        {
            // Cloud folder mode: a changed file waits until it settles and
            // the log had its chance to explain it.
            let key = format!("chg:{rel}");
            let known = self
                .cache
                .file(rel)
                .is_some_and(|r| r.size == meta.len() && r.mtime == mtime_ms(&meta));
            let fp = (meta.len(), mtime_ms(&meta));
            if known || cf.settled(&key, fp.0, fp.1, self.log().others_pending()) {
                cf.forget(&key);
            } else {
                report.settling = true;
                return Ok(report);
            }
        }
        match kind {
            ItemKind::Folder => {}
            ItemKind::Note | ItemKind::Text => {
                if let Some(changed) = self.changed_file(rel, &abs) {
                    self.merge_note(id, rel, &abs, changed)?;
                    report.documents.push(rel.to_owned());
                }
            }
            ItemKind::InkBlock => {
                if let Some(bytes) = self.changed_file(rel, &abs)
                    && self.import_ink_block(&abs, &bytes).unwrap_or(false)
                {
                    self.record_files(rel, kind);
                    report.documents.push(rel.to_owned());
                }
            }
            ItemKind::File => {
                if self.changed_file(rel, &abs).is_some() {
                    self.record_files(rel, kind);
                    match self.sync_engine() {
                        // The pass gives the new content its reference.
                        Some(engine) => engine.run_blobs(),
                        // Without sync there are no keys to make one with.
                        None => {
                            self.manifest.set_blob(id, None, origin::IMPORT);
                            self.commit_manifest()?;
                        }
                    }
                    report.documents.push(rel.to_owned());
                }
            }
            ItemKind::Notebook => {
                let mut book_changed = None;
                let mut pages = Vec::new();
                for entry in fs::read_dir(&abs).into_iter().flatten().flatten() {
                    let name = entry.file_name().to_string_lossy().into_owned();
                    let file_rel = paths::join(rel, &name);
                    if name == BOOK_FILE {
                        book_changed = self.changed_file(&file_rel, &entry.path());
                    } else if name.ends_with(".inkj")
                        && let Some(bytes) = self.changed_file(&file_rel, &entry.path())
                    {
                        pages.push((file_rel, entry.path(), bytes));
                    }
                }
                if book_changed.is_none() && pages.is_empty() {
                    return Ok(report);
                }
                let Some(nb) = self.tree().entry(id).and_then(|e| e.notebook.clone()) else {
                    return Ok(report);
                };
                let Ok(nb) = NotebookId::parse(&nb) else {
                    return Ok(report);
                };
                let shared = self.open_notebook_if_live(&nb);
                let fresh;
                let guard;
                let notebook: &Notebook = match &shared {
                    Some(b) => {
                        guard = b.lock().unwrap_or_else(|e| e.into_inner());
                        &guard
                    }
                    None => {
                        fresh = Notebook::open(Arc::clone(self.log()), abs.clone())?;
                        &fresh
                    }
                };
                if let Some(bytes) = book_changed {
                    let path = abs.join(BOOK_FILE);
                    match BookFile::parse(&bytes, &path) {
                        Ok(book) if book.id == nb => {
                            notebook.import_changes(&book);
                            notebook.save()?;
                        }
                        _ => report.notices.push(format!(
                            "{rel}/{BOOK_FILE} was changed outside Inkstead and can't be read; it was left as it is"
                        )),
                    }
                }
                for (file_rel, path, bytes) in pages {
                    match InkjFile::parse(&bytes, &path) {
                        Ok(file) => {
                            if !notebook.import_page_file(&file)? {
                                // Read again once the page is closed.
                                let _ = self.cache.remove_files_within(&file_rel);
                            }
                        }
                        Err(_) => report.notices.push(format!(
                            "{file_rel} was changed outside Inkstead and can't be read; it was left as it is"
                        )),
                    }
                }
                report.documents.push(rel.to_owned());
            }
        }
        Ok(report)
    }

    /// The new content of a file when it differs from what the core last
    /// wrote (by size and time first, then by hash).
    fn changed_file(&self, rel: &str, abs: &Path) -> Option<Vec<u8>> {
        let meta = fs::metadata(abs).ok()?;
        let record = self.cache.file(rel);
        if let Some(r) = &record
            && r.size == meta.len()
            && r.mtime == mtime_ms(&meta)
        {
            return None;
        }
        let bytes = read_bytes(abs)?;
        let hash = *blake3::hash(&bytes).as_bytes();
        match record {
            Some(r) if r.hash == hash => {
                if let Some(rec) = file_record(abs, &bytes) {
                    let _ = self.cache.set_file(
                        rel,
                        &crate::cache::FileRecord {
                            base: r.base,
                            ..rec
                        },
                    );
                }
                None
            }
            // No record: the core never wrote it; the caller adopts it.
            None => {
                if let Some(rec) = file_record(abs, &bytes) {
                    let _ = self.cache.set_file(rel, &rec);
                }
                None
            }
            Some(_) => Some(bytes),
        }
    }

    /// Three-way merge of a note edited outside Inkstead (SYN-02).
    fn merge_note(&self, id: &ItemId, rel: &str, abs: &Path, bytes: Vec<u8>) -> Result<()> {
        let bytes_read = bytes.clone();
        let external = if crate::vault::is_encrypted_path(rel) {
            // An encrypted note (SYN-23) changed with `age`: merged once
            // unlocked; until then the change waits on disk.
            match self.log().vault().decrypt_file(&bytes, abs) {
                Ok(plain) => String::from_utf8(plain).ok(),
                Err(_) => None,
            }
        } else {
            String::from_utf8(bytes).ok()
        };
        let Some(external) = external else {
            return Ok(());
        };
        let base = self.cache.file(rel).and_then(|r| r.base).or_else(|| {
            // An encrypted note: its base is the file as last written or
            // read here, kept encrypted. Without one an outside copy would
            // replace the note, and with it edits not written out yet.
            if !crate::vault::is_encrypted_path(rel) {
                return None;
            }
            let sealed = self.cache.get(&crate::library::sealed_base_key(rel))?;
            let plain = self.log().vault().decrypt_file(&sealed, abs).ok()?;
            String::from_utf8(plain).ok()
        });
        if !self.log().vault().is_unlocked()
            && self.log().protection(&note_doc_id(id), true)? != Protection::Plain
        {
            return Ok(());
        }
        let fresh = Note::open(
            Arc::clone(self.log()),
            note_doc_id(id),
            rel.to_owned(),
            abs.to_path_buf(),
            self.save_hook(),
        )?;
        let internal = fresh.text();
        let edits = match &base {
            Some(base) => crate::merge::three_way(base, &external, &internal),
            None => crate::merge::diff(&internal, &external),
        };
        if crate::vault::is_encrypted_path(rel) {
            // What was just read in is the base from now on.
            let _ = self
                .cache
                .set(&crate::library::sealed_base_key(rel), &bytes_read);
        }
        if edits.is_empty() {
            fresh.save()?;
            return Ok(());
        }
        // The note as it was, and as it is after the change made outside
        // Inkstead, both become versions (ORG-12).
        let doc = note_doc_id(id);
        let _ =
            self.history()
                .checkpoint(&doc, &internal, crate::history::VersionReason::BeforeChange);
        let before = fresh.state_vector();
        fresh.apply_edits(edits, origin::IMPORT)?;
        let update = fresh.encode_since(&before)?;
        fresh.save()?;
        let _ =
            self.history()
                .checkpoint(&doc, &fresh.text(), crate::history::VersionReason::External);
        if let Some(open) = self.open_note_if_live(rel) {
            open.queue_remote(update);
            self.notify(ChangeKind::Document, Some(rel.to_owned()));
        }
        Ok(())
    }

    /// The state vectors of every document of an item and what is inside
    /// it, as stored in `trashedSv`.
    pub(crate) fn trash_state_vectors(&self, tree: &Tree, id: &ItemId) -> Result<String> {
        let mut map = serde_json::Map::new();
        for doc in self.docs_of(tree, id)? {
            let sv = match stored_state_vector(self.log(), &doc) {
                Err(crate::error::Error::Locked) => continue,
                other => other?,
            };
            map.insert(
                doc,
                serde_json::Value::String(b64_encode(&yrs::updates::encoder::Encode::encode_v1(
                    &sv,
                ))),
            );
        }
        Ok(serde_json::Value::Object(map).to_string())
    }

    /// The documents of an item and of everything inside it.
    pub(crate) fn docs_of(&self, tree: &Tree, id: &ItemId) -> Result<Vec<String>> {
        let mut out = Vec::new();
        for item in tree.subtree(id) {
            let Some(entry) = tree.entry(&item) else {
                continue;
            };
            match entry.kind {
                ItemKind::Note | ItemKind::Text => out.push(note_doc_id(&item)),
                ItemKind::Notebook => {
                    if let Some(nb) = entry
                        .notebook
                        .as_deref()
                        .and_then(|n| NotebookId::parse(n).ok())
                    {
                        out.push(book_doc_id(&nb));
                        for page in self.notebook_page_ids(&nb)? {
                            out.push(page_doc_id(&page));
                        }
                    }
                }
                _ => {}
            }
        }
        Ok(out)
    }

    /// The pages of a notebook from its document in the log.
    pub(crate) fn notebook_page_ids(&self, nb: &NotebookId) -> Result<Vec<crate::ids::PageId>> {
        if let Some(open) = self.open_notebook_if_live(nb) {
            return Ok(open.lock().unwrap_or_else(|e| e.into_inner()).page_ids());
        }
        let book_doc = book_doc_id(nb);
        let doc = match crate::crdt::load_plain(self.log(), &book_doc) {
            Ok(Some(doc)) => doc,
            Ok(None) => return Ok(Vec::new()),
            Err(crate::error::Error::Locked) => {
                let mut pages = self.log().notebook_membership(nb, std::iter::empty())?;
                pages.extend(
                    self.log()
                        .vault()
                        .known_notebook_pages()
                        .into_iter()
                        .filter(|(_, owner)| owner == &book_doc)
                        .filter_map(|(page, _)| crate::PageId::parse(&page).ok()),
                );
                pages.sort_unstable();
                pages.dedup();
                return Ok(pages);
            }
            Err(error) => return Err(error),
        };
        let pages = doc.get_or_insert_map("pages");
        let txn = yrs::Transact::transact(&doc);
        Ok(yrs::Map::keys(&pages, &txn)
            .filter_map(|k| crate::ids::PageId::parse(k).ok())
            .collect())
    }

    /// True when a trashed item's documents changed after it was trashed
    /// (ORG-05: edit wins over delete).
    fn edited_since_trash(&self, tree: &Tree, entry: &Entry) -> Result<bool> {
        let stored: serde_json::Map<String, serde_json::Value> = entry
            .trashed_sv
            .as_deref()
            .and_then(|s| serde_json::from_str(s).ok())
            .unwrap_or_default();
        for doc in self.docs_of(tree, &entry.id)? {
            let now = stored_state_vector(self.log(), &doc)?;
            let then = stored
                .get(&doc)
                .and_then(|v| v.as_str())
                .and_then(b64_decode)
                .and_then(|b| {
                    <yrs::StateVector as yrs::updates::decoder::Decode>::decode_v1(&b).ok()
                });
            match then {
                Some(then) => {
                    if is_ahead(&now, &then) {
                        return Ok(true);
                    }
                }
                // A document that did not exist then (a page added later).
                None => {
                    if !stored.is_empty() && now.iter().next().is_some() {
                        return Ok(true);
                    }
                }
            }
        }
        Ok(false)
    }

    /// Reads the folder (when `scan` is set) and then writes the tree.
    /// `touched` lists documents that changed through sync. Callers hold
    /// the tree lock.
    pub(crate) fn reconcile_locked(&self, scan: bool, touched: &HashSet<String>) -> Result<Report> {
        let mut report = Report::default();
        if scan {
            report.merge(self.scan_external_locked()?);
        }
        report.merge(self.apply_tree(touched)?);
        // Whatever arrived plain in an encrypted folder is encrypted now.
        report.tree |= self.seal_strays_locked()?;
        self.after_reconcile(&report);
        Ok(report)
    }

    /// Index, recents and the observer after the tree changed.
    pub(crate) fn after_reconcile(&self, report: &Report) {
        let mut refresh: Vec<&str> = Vec::new();
        for (old, new) in &report.moved {
            self.rename_recents(old, new);
            refresh.push(old);
            refresh.push(new);
        }
        for doc in &report.documents {
            refresh.push(doc);
        }
        if report.tree && refresh.is_empty() {
            refresh.push("");
        }
        if !refresh.is_empty() {
            refresh.sort();
            refresh.dedup();
            self.index_refresh(&refresh);
        }
        if report.tree {
            self.notify(ChangeKind::Tree, None);
        }
        for doc in &report.documents {
            self.notify(ChangeKind::Document, Some(doc.clone()));
        }
    }

    fn trash_root(&self) -> PathBuf {
        self.root().join(INKSTEAD_DIR).join(TRASH_DIR)
    }

    /// Does on disk what the manifest says.
    pub(crate) fn apply_tree(&self, touched: &HashSet<String>) -> Result<Report> {
        let mut report = Report::default();
        // An item became encrypted (here or on another device): what the
        // cache and the index held of it is scrubbed at the end.
        let mut sealed = false;
        let mut tree = self.tree();
        let records: HashMap<ItemId, ItemRecord> = self
            .cache
            .items()?
            .into_iter()
            .filter_map(|r| ItemId::parse(&r.item).ok().map(|id| (id, r)))
            .collect();

        let pending = self.pending_import_items(&tree);
        // Edit wins over delete (ORG-05).
        let mut restored = false;
        for id in tree.trashed.clone() {
            if pending.contains(&id) {
                continue;
            }
            let Some(entry) = tree.entry(&id) else {
                continue;
            };
            let newly = records.get(&id).is_some_and(|r| !r.trashed);
            let docs = self.docs_of(&tree, &id)?;
            if !(newly || docs.iter().any(|d| touched.contains(d))) || entry.trashed_sv.is_none() {
                continue;
            }
            if self.edited_since_trash(&tree, entry)? {
                let parent = entry
                    .original_parent
                    .clone()
                    .or(entry.parent.clone())
                    .filter(|p| tree.path(p).is_some());
                self.manifest
                    .untrash(&id, parent.as_ref(), &self.hlc.now(), origin::RESTORE);
                report.notices.push(format!(
                    "{} was restored because it was edited on another device",
                    entry.name
                ));
                restored = true;
            }
        }
        if restored {
            self.commit_manifest()?;
            tree = self.tree();
        }

        // Where each recorded item is now, kept current as folders move.
        let mut cur: HashMap<ItemId, (String, bool)> = records
            .iter()
            .map(|(id, r)| (id.clone(), (r.path.clone(), r.trashed)))
            .collect();

        // Live records that are no longer live: to the trash, or gone.
        let mut leaving: Vec<(ItemId, String)> = cur
            .iter()
            .filter(|(id, (_, trashed))| !*trashed && tree.path(id).is_none())
            .map(|(id, (p, _))| (id.clone(), p.clone()))
            .collect();
        leaving.sort_by(|a, b| depth(&a.1).cmp(&depth(&b.1)).then_with(|| a.1.cmp(&b.1)));
        let mut gone_paths: Vec<String> = Vec::new();
        for (id, path) in leaving {
            if pending.contains(&id) {
                continue;
            }
            if gone_paths.iter().any(|g| paths::is_within(&path, g)) {
                self.cache.remove_item(id.as_str())?;
                cur.remove(&id);
                continue;
            }
            let abs = paths::fs_path(self.root(), &path);
            let name = paths::name(&path).to_owned();
            self.save_open_notes_within(&path)?;
            if fs::symlink_metadata(&abs).is_ok() {
                let entry = tree.entry(&id).cloned();
                let original = entry
                    .as_ref()
                    .and_then(|e| e.original_parent.clone().or(e.parent.clone()))
                    .and_then(|p| tree.path(&p).map(str::to_owned))
                    .unwrap_or_else(|| paths::parent(&path).to_owned());
                let kind = entry.as_ref().map_or(ItemKind::File, |e| e.kind);
                let trashed_ms = entry
                    .as_ref()
                    .and_then(|e| e.trashed_at)
                    .unwrap_or_else(now_ms);
                let by = entry
                    .as_ref()
                    .and_then(|e| e.trashed_by.clone())
                    .unwrap_or_else(|| self.device_id().to_string());
                let dir = self.trash_root().join(id.as_str());
                fs::create_dir_all(&dir).at(&dir)?;
                self.write_trash_json(id.as_str(), &name, kind, &original, trashed_ms, &by)?;
                fs::rename(&abs, dir.join(&name)).at(&abs)?;
                self.remove_recents(&path);
            }
            if tree.entry(&id).is_some() && tree.trashed.contains(&id) {
                self.cache.set_item(&ItemRecord {
                    item: id.to_string(),
                    path: id.to_string(),
                    kind: records[&id].kind.clone(),
                    trashed: true,
                })?;
                cur.insert(id.clone(), (id.to_string(), true));
            } else {
                self.cache.remove_item(id.as_str())?;
                cur.remove(&id);
            }
            self.cache.remove_files_within(&path)?;
            self.forget_notes_within(&path);
            gone_paths.push(path);
            report.tree = true;
        }

        // Live items: move, restore or create, parents first.
        let mut wanted: Vec<(ItemId, String)> = tree
            .paths
            .iter()
            .map(|(id, p)| (id.clone(), p.clone()))
            .collect();
        wanted.sort_by(|a, b| depth(&a.1).cmp(&depth(&b.1)).then_with(|| a.1.cmp(&b.1)));
        for (id, desired) in wanted {
            if pending.contains(&id) {
                continue;
            }
            let Some(entry) = tree.entry(&id).cloned() else {
                continue;
            };
            match cur.get(&id).cloned() {
                Some((path, false)) if path == desired => {}
                Some((path, false)) => {
                    let from = paths::fs_path(self.root(), &path);
                    if fs::symlink_metadata(&from).is_err() {
                        // Gone meanwhile; written again below next time.
                        // What the cache kept of its files (a note's text,
                        // the merge base) goes with it.
                        self.cache.remove_item(id.as_str())?;
                        self.cache.remove_files_within(&path)?;
                        if crate::vault::is_encrypted_path(&desired) {
                            sealed = true;
                        }
                        cur.remove(&id);
                        continue;
                    }
                    self.move_on_disk_with(&path, &desired, || {
                        self.save_open_notes_within(&path)?;
                        self.make_room(&desired, &mut cur)
                    })?;
                    self.cache.move_items(&path, &desired)?;
                    self.cache.move_files(&path, &desired)?;
                    if !crate::vault::is_encrypted_path(&path)
                        && crate::vault::is_encrypted_path(&desired)
                    {
                        sealed = true;
                    }
                    for (p, trashed) in cur.values_mut() {
                        if !*trashed && let Some(n) = paths::rebase(p, &path, &desired) {
                            *p = n;
                        }
                    }
                    self.follow_move(&path, &desired);
                    report.moved.push((path, desired));
                    report.tree = true;
                }
                Some((trash_id, true)) => {
                    let dir = self.trash_root().join(&trash_id);
                    let inside = fs::read_dir(&dir)
                        .ok()
                        .and_then(|mut e| e.find_map(|x| x.ok()))
                        .map(|e| e.path());
                    if let Some(src) = inside {
                        self.make_room(&desired, &mut cur)?;
                        let to = self.disk_target(&desired);
                        if let Some(parent) = to.parent() {
                            fs::create_dir_all(parent).at(parent)?;
                        }
                        fs::rename(&src, &to).at(&to)?;
                        let _ = fs::remove_dir_all(&dir);
                        let _ = fs::remove_file(self.trash_root().join(format!("{trash_id}.json")));
                        self.record_live(&id, &desired, entry.kind)?;
                        cur.insert(id.clone(), (desired.clone(), false));
                        // The documents may have changed while it was in
                        // the trash (that is often why it came back).
                        if !self.restore_import_edit(&id, &desired, &to)? {
                            self.rewrite_within(&tree, &desired)?;
                        }
                        self.record_subtree(&tree, &id, &desired, &mut cur)?;
                        report.documents.push(desired.clone());
                        report.tree = true;
                    } else {
                        self.cache.remove_item(id.as_str())?;
                        cur.remove(&id);
                        if self.create_item(&entry, &desired)? {
                            self.record_live(&id, &desired, entry.kind)?;
                            cur.insert(id.clone(), (desired.clone(), false));
                            report.tree = true;
                        }
                    }
                }
                None => {
                    let abs = paths::fs_path(self.root(), &desired);
                    let exists = fs::symlink_metadata(&abs).is_ok();
                    if exists {
                        // Already there (moved along with a folder, or
                        // written before the cache knew it).
                        self.record_live(&id, &desired, entry.kind)?;
                        self.record_files(&desired, entry.kind);
                        cur.insert(id.clone(), (desired.clone(), false));
                        continue;
                    }
                    if self.create_item(&entry, &desired)? {
                        self.record_live(&id, &desired, entry.kind)?;
                        cur.insert(id.clone(), (desired.clone(), false));
                        report.documents.push(desired.clone());
                        report.tree = true;
                    }
                }
            }
        }

        // Trash entries that went away (deleted for good elsewhere), and
        // trashed items this device has not written yet.
        for (id, (trash_id, trashed)) in cur.clone() {
            if pending.contains(&id) {
                continue;
            }
            if trashed && tree.entry(&id).is_none() {
                let _ = fs::remove_dir_all(self.trash_root().join(&trash_id));
                let _ = fs::remove_file(self.trash_root().join(format!("{trash_id}.json")));
                self.cache.remove_item(id.as_str())?;
                report.tree = true;
            }
        }
        for id in &tree.trashed {
            if pending.contains(id) {
                continue;
            }
            if cur.contains_key(id) {
                continue;
            }
            let Some(entry) = tree.entry(id) else {
                continue;
            };
            let name = crate::manifest::disk_name(entry.kind, &entry.name);
            let dir = self.trash_root().join(id.as_str());
            if self.write_content(&tree, entry, &dir.join(&name))? {
                let original = entry
                    .original_parent
                    .as_ref()
                    .and_then(|p| tree.path(p).map(str::to_owned))
                    .unwrap_or_default();
                self.write_trash_json(
                    id.as_str(),
                    &name,
                    entry.kind,
                    &original,
                    entry.trashed_at.unwrap_or_else(now_ms),
                    entry.trashed_by.as_deref().unwrap_or(""),
                )?;
                self.cache.set_item(&ItemRecord {
                    item: id.to_string(),
                    path: id.to_string(),
                    kind: entry.kind.as_str().to_owned(),
                    trashed: true,
                })?;
                report.tree = true;
            }
        }
        if !tree.cycle_breaks.is_empty() {
            for id in &tree.cycle_breaks {
                if let Some(e) = tree.entry(id) {
                    report.notices.push(format!(
                        "{} was moved to the top level to undo a circular move",
                        e.name
                    ));
                    self.manifest
                        .set_parent(id, None, &self.hlc.now(), origin::RESTORE);
                }
            }
            self.commit_manifest()?;
        }
        // Encrypted elsewhere while this device is unlocked: its own log
        // still holds that note's earlier edits in the clear, and is
        // sealed now (locked, it is at the next unlock).
        if (sealed || report.tree)
            && self.log().vault().is_unlocked()
            && self
                .log()
                .needs_reseal_except(&self.log().migration_pending())?
        {
            let resealed = self.reseal_log();
            self.index_scrub();
            self.cache.scrub()?;
            resealed?;
            sealed = false;
        }
        if sealed {
            // Deleted rows stay readable in the write-ahead log until a
            // checkpoint.
            self.index_scrub();
            self.cache.scrub()?;
        }
        Ok(report)
    }

    /// Writes the notes and notebooks at and below `path` again from their
    /// documents.
    fn rewrite_within(&self, tree: &Tree, path: &str) -> Result<()> {
        for (id, p) in tree.within(path) {
            let Some(entry) = tree.entry(id) else {
                continue;
            };
            let abs = paths::fs_path(self.root(), p);
            match entry.kind {
                ItemKind::Note | ItemKind::Text
                    if abs.is_file()
                        && !self.log().vault().is_unlocked()
                        && self.log().protection(&note_doc_id(id), true)? != Protection::Plain => {}
                ItemKind::Note | ItemKind::Text if abs.is_file() => {
                    let note = Note::open(
                        Arc::clone(self.log()),
                        note_doc_id(id),
                        p.to_owned(),
                        abs,
                        None,
                    )?;
                    note.save()?;
                }
                ItemKind::Notebook if crate::vault::files::file_exists(&abs.join(BOOK_FILE)) => {
                    let book = Notebook::open(Arc::clone(self.log()), abs)?;
                    book.save()?;
                    book.write_pages()?;
                }
                _ => {}
            }
        }
        Ok(())
    }

    /// Records the items inside a folder that came back with it.
    fn record_subtree(
        &self,
        tree: &Tree,
        id: &ItemId,
        path: &str,
        cur: &mut HashMap<ItemId, (String, bool)>,
    ) -> Result<()> {
        self.record_files(path, tree.entry(id).map_or(ItemKind::File, |e| e.kind));
        for (child, p) in tree.within(path) {
            if child == id {
                continue;
            }
            let abs = paths::fs_path(self.root(), p);
            if fs::symlink_metadata(&abs).is_ok() {
                let kind = tree.entry(child).map_or(ItemKind::File, |e| e.kind);
                self.record_live(child, p, kind)?;
                self.record_files(p, kind);
                cur.insert(child.clone(), (p.to_owned(), false));
            }
        }
        Ok(())
    }

    /// The file system path for an item path whose last part may not
    /// exist yet.
    fn disk_target(&self, rel: &str) -> PathBuf {
        paths::fs_path(self.root(), paths::parent(rel)).join(paths::name(rel))
    }

    /// Moves something in the way of `rel` aside, so a rename that swaps
    /// two names works. An unknown entry gets a hidden name.
    fn make_room(&self, rel: &str, cur: &mut HashMap<ItemId, (String, bool)>) -> Result<()> {
        let target = self.disk_target(rel);
        if fs::symlink_metadata(&target).is_err() {
            return Ok(());
        }
        let occupant = cur
            .iter()
            .find(|(_, (p, t))| !*t && p.to_lowercase() == rel.to_lowercase())
            .map(|(id, _)| id.clone());
        let aside = format!(".{}.{}.inkstead-aside", paths::name(rel), now_ms());
        let aside_rel = paths::join(paths::parent(rel), &aside);
        fs::rename(&target, self.disk_target(&aside_rel)).at(&target)?;
        if let Some(id) = occupant {
            self.cache.move_items(rel, &aside_rel)?;
            self.cache.move_files(rel, &aside_rel)?;
            for (p, trashed) in cur.values_mut() {
                if !*trashed && let Some(n) = paths::rebase(p, rel, &aside_rel) {
                    *p = n;
                }
            }
            let _ = id;
        }
        Ok(())
    }

    /// Renames on disk, creating the target's folder; a change of case goes
    /// through a temporary name for file systems that ignore case.
    pub(crate) fn move_on_disk(&self, from_rel: &str, to_rel: &str) -> Result<()> {
        self.move_on_disk_with(from_rel, to_rel, || Ok(()))
    }

    fn move_on_disk_with(
        &self,
        from_rel: &str,
        to_rel: &str,
        prepare_target: impl FnOnce() -> Result<()>,
    ) -> Result<()> {
        let from = paths::fs_path(self.root(), from_rel);
        // Keep the source in place if its new name would require a key we cannot read.
        if self.encrypted_folders_unknown()
            && !crate::vault::is_encrypted_path(from_rel)
            && crate::vault::is_encrypted_path(to_rel)
            && from.is_file()
            && !crate::vault::looks_like_age(&fs::read(&from).at(&from)?)
        {
            return Err(crate::error::Error::EncryptionSettingUnreadable);
        }
        prepare_target()?;
        let to = self.disk_target(to_rel);
        if let Some(parent) = to.parent() {
            fs::create_dir_all(parent).at(parent)?;
        }
        if from.to_string_lossy().to_lowercase() == to.to_string_lossy().to_lowercase() {
            let tmp = from.with_file_name(format!(".{}.inkstead-tmp", paths::name(from_rel)));
            fs::rename(&from, &tmp).at(&from)?;
            fs::rename(&tmp, &to).at(&to)?;
        } else {
            fs::rename(&from, &to).at(&to)?;
        }
        crate::document::move_companions(&from, &to)?;
        self.switch_note_file(from_rel, to_rel, &to)?;
        let lower = from_rel.to_lowercase();
        if lower.ends_with(".pdf") || lower.ends_with(".epub") {
            // What the core last wrote to `File.pdf.md` goes along, so an
            // edit made to it after the move is still told apart.
            self.cache
                .move_files(&format!("{from_rel}.md"), &format!("{to_rel}.md"))?;
        }
        Ok(())
    }

    /// Open notes and notebooks follow an item that moved.
    pub(crate) fn follow_move(&self, from: &str, to: &str) {
        crate::document::follow_move(self, from, to);
        for (path, note) in self.open_notes_within(from) {
            if let Some(new) = paths::rebase(&path, from, to) {
                if let Some(n) = self.take_open_note(&path) {
                    n.relocate(new.clone(), paths::fs_path(self.root(), &new));
                    self.register_note(&new, &n);
                } else {
                    note.relocate(new.clone(), paths::fs_path(self.root(), &new));
                }
            }
        }
        for book in self.open_notebooks() {
            let book = book.lock().unwrap_or_else(|e| e.into_inner());
            let dir = book.dir();
            let Ok(rest) = dir.strip_prefix(self.root()) else {
                continue;
            };
            let rel: Vec<String> = rest
                .components()
                .map(|c| crate::text::nfc(&c.as_os_str().to_string_lossy()))
                .collect();
            if let Some(new) = paths::rebase(&rel.join("/"), from, to) {
                book.relocate(paths::fs_path(self.root(), &new));
            }
        }
    }

    fn save_open_notes_within(&self, path: &str) -> Result<()> {
        for (_, note) in self.open_notes_within(path) {
            note.save()?;
        }
        Ok(())
    }

    fn forget_notes_within(&self, path: &str) {
        for (p, _) in self.open_notes_within(path) {
            self.forget_note(&p);
        }
    }

    /// Writes a live item that is not on disk yet from its documents.
    fn create_item(&self, entry: &Entry, rel: &str) -> Result<bool> {
        let tree = self.tree();
        let target = self.disk_target(rel);
        let written = self.write_content(&tree, entry, &target)?;
        // A file's record was made as it was written (reading a large one
        // again would hold the tree lock for nothing).
        if written && entry.kind != ItemKind::File {
            self.record_files(rel, entry.kind);
        }
        Ok(written)
    }

    /// Writes an item (and what is inside a folder) at `target` from its
    /// documents. False when the content has not arrived yet.
    fn write_content(&self, tree: &Tree, entry: &Entry, target: &Path) -> Result<bool> {
        match entry.kind {
            ItemKind::Folder => {
                fs::create_dir_all(target).at(target)?;
                // Inside the trash, the folder's content comes along.
                if target.starts_with(self.trash_root()) {
                    for child in tree
                        .entries
                        .values()
                        .filter(|e| e.parent.as_ref() == Some(&entry.id))
                    {
                        let name = crate::manifest::disk_name(child.kind, &child.name);
                        self.write_content(tree, child, &target.join(name))?;
                    }
                }
                Ok(true)
            }
            ItemKind::Note | ItemKind::Text => {
                let doc = note_doc_id(&entry.id);
                if !self.log().has_doc(&doc)? {
                    return Ok(false);
                }
                let vault = self.log().vault();
                if !vault.is_unlocked() && self.log().protection(&doc, true)? != Protection::Plain {
                    // Written at the next unlock.
                    vault.mark_pending(&doc);
                    return Ok(false);
                }
                if let Some(parent) = target.parent() {
                    fs::create_dir_all(parent).at(parent)?;
                }
                let note = Note::open(
                    Arc::clone(self.log()),
                    doc,
                    String::new(),
                    target.to_path_buf(),
                    None,
                )?;
                note.save()?;
                Ok(true)
            }
            ItemKind::Notebook => {
                let Some(nb) = entry
                    .notebook
                    .as_deref()
                    .and_then(|n| NotebookId::parse(n).ok())
                else {
                    return Ok(false);
                };
                Ok(
                    Notebook::materialize(Arc::clone(self.log()), nb, target.to_path_buf())?
                        .is_some(),
                )
            }
            ItemKind::InkBlock => self.write_ink_block(entry.notebook.as_deref(), target),
            ItemKind::File => {
                let Some(blob) = &entry.blob else {
                    return Ok(false);
                };
                if self.put_staged(target, &blob.id)? {
                    return Ok(true);
                }
                let Some(src) = self.blob_file(&blob.id) else {
                    return Ok(false);
                };
                if blob.size > LOCKED_COPY_MAX && !LARGE_COPIES.with(std::cell::Cell::get) {
                    // Copying it would hold the tree lock (and changes from
                    // other devices) for a while: `write_tree` copies it
                    // first and only moves it here.
                    if let Some(engine) = self.sync_engine() {
                        engine.write_tree_soon();
                    }
                    return Ok(false);
                }
                if let Some(parent) = target.parent() {
                    fs::create_dir_all(parent).at(parent)?;
                }
                let bytes = fs::read(&src).at(&src)?;
                crate::util::write_atomic(target, &bytes)?;
                self.log().wrote_file(target, &bytes);
                Ok(true)
            }
        }
    }

    /// Copies arrived files that are to be written into the library next to
    /// their place, without the tree lock: a large file then takes only a
    /// rename while the lock is held, and changes from other devices are
    /// not held up behind the copy. Returns the targets staged.
    pub(crate) fn stage_blobs(&self) -> Vec<PathBuf> {
        let tree = self.tree();
        let mut out = Vec::new();
        for (id, rel) in &tree.paths {
            let Some(entry) = tree.entry(id) else {
                continue;
            };
            if entry.kind != ItemKind::File || rel.ends_with(".md") {
                continue;
            }
            let Some(blob) = &entry.blob else { continue };
            let Some(src) = self.blob_file(&blob.id) else {
                continue;
            };
            let target = self.disk_target(rel);
            // Only into folders that are there already: a folder made here
            // would race with a move of it.
            let Some(dir) = target.parent().filter(|d| d.is_dir()) else {
                continue;
            };
            if fs::symlink_metadata(&target).is_ok()
                || self
                    .staged
                    .lock()
                    .unwrap_or_else(|e| e.into_inner())
                    .contains_key(&target)
            {
                continue;
            }
            let tmp = dir.join(format!(
                ".{}.{}.inkstead-tmp",
                paths::name(rel),
                crate::util::hex(&crate::sync::crypto::random::<4>())
            ));
            match copy_hashed(&src, &tmp) {
                Ok(hash) => {
                    self.staged
                        .lock()
                        .unwrap_or_else(|e| e.into_inner())
                        .insert(
                            target.clone(),
                            Staged {
                                blob: blob.id.clone(),
                                tmp,
                                hash,
                            },
                        );
                    out.push(target);
                }
                Err(_) => {
                    let _ = fs::remove_file(&tmp);
                }
            }
        }
        out
    }

    /// Removes what [`Library::stage_blobs`] staged and nothing used.
    pub(crate) fn drop_staged(&self, targets: &[PathBuf]) {
        let mut staged = self.staged.lock().unwrap_or_else(|e| e.into_inner());
        for t in targets {
            if let Some(s) = staged.remove(t) {
                let _ = fs::remove_file(s.tmp);
            }
        }
    }

    /// Moves a staged copy of blob `blob_id` to `target`. False when there
    /// is none.
    fn put_staged(&self, target: &Path, blob_id: &str) -> Result<bool> {
        let staged = {
            let mut map = self.staged.lock().unwrap_or_else(|e| e.into_inner());
            match map.get(target) {
                Some(s) if s.blob == blob_id => map.remove(target),
                _ => None,
            }
        };
        let Some(staged) = staged else {
            return Ok(false);
        };
        if fs::symlink_metadata(target).is_ok() || fs::rename(&staged.tmp, target).is_err() {
            let _ = fs::remove_file(&staged.tmp);
            return Ok(false);
        }
        if let Some(rel) = self.hub.rel_of(target)
            && let Ok(meta) = fs::metadata(target)
        {
            self.cache.set_file(
                &rel,
                &crate::cache::FileRecord {
                    size: meta.len(),
                    mtime: mtime_ms(&meta),
                    hash: staged.hash,
                    base: None,
                },
            )?;
        }
        Ok(true)
    }

    /// A downloaded blob in the app data folder.
    pub(crate) fn blob_file(&self, blob_id: &str) -> Option<PathBuf> {
        if !crate::sync::blobs::valid_id(blob_id) {
            return None;
        }
        let path = self.data_dir()?.join("blobs").join(blob_id);
        path.is_file().then_some(path)
    }
}

/// Larger files from the blobs folder are not copied into the library while
/// the tree lock is held, except by [`Library::write_tree`] (see
/// [`with_large_copies`]).
pub(crate) const LOCKED_COPY_MAX: u64 = 1 << 20;

thread_local! {
    static LARGE_COPIES: std::cell::Cell<bool> = const { std::cell::Cell::new(false) };
}

/// Runs `f` with large files from the blobs folder copied in place when
/// nothing staged them.
pub(crate) fn with_large_copies<T>(f: impl FnOnce() -> T) -> T {
    let before = LARGE_COPIES.with(|c| c.replace(true));
    let out = f();
    LARGE_COPIES.with(|c| c.set(before));
    out
}

/// A copy of an arrived file next to its place in the library, under a
/// hidden temporary name (see [`Library::stage_blobs`]).
pub(crate) struct Staged {
    blob: String,
    tmp: PathBuf,
    /// BLAKE3 of the content, for the file record.
    hash: [u8; 32],
}

/// Copies `src` to `dst` (flushed to disk) and returns the BLAKE3 of the
/// bytes.
pub(crate) fn copy_hashed(src: &Path, dst: &Path) -> std::io::Result<[u8; 32]> {
    use std::io::{Read, Write};
    let mut from = fs::File::open(src)?;
    let mut to = fs::File::create(dst)?;
    let mut hasher = blake3::Hasher::new();
    let mut buf = vec![0u8; 1 << 20];
    loop {
        let n = from.read(&mut buf)?;
        if n == 0 {
            break;
        }
        hasher.update(&buf[..n]);
        to.write_all(&buf[..n])?;
    }
    to.sync_all()?;
    Ok(*hasher.finalize().as_bytes())
}

fn records_path_id(records: &HashMap<ItemId, ItemRecord>, path: &str) -> Option<ItemId> {
    records
        .iter()
        .find(|(_, r)| !r.trashed && r.path == path)
        .map(|(id, _)| id.clone())
}

/// Stand-ins for files not on the device inside a notebook, as library
/// paths.
fn stand_ins_within(abs: &Path, rel: &str, out: &mut BTreeSet<String>) {
    for entry in fs::read_dir(abs).into_iter().flatten().flatten() {
        let Some(name) = entry.file_name().to_str().map(str::to_owned) else {
            continue;
        };
        let child = paths::join(rel, &name);
        if entry.file_type().is_ok_and(|t| t.is_dir()) {
            stand_ins_within(&entry.path(), &child, out);
        } else if let Some(target) = crate::cloudfolder::placeholder_target(&name) {
            out.insert(paths::join(rel, target));
        }
    }
}

/// Size and modification time of a file, `(0, 0)` for a folder or nothing.
fn fingerprint(abs: &Path) -> (u64, i64) {
    match fs::metadata(abs) {
        Ok(m) if m.is_file() => (m.len(), mtime_ms(&m)),
        Ok(m) => (0, mtime_ms(&m)),
        Err(_) => (0, 0),
    }
}
