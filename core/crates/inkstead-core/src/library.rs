// SPDX-License-Identifier: GPL-3.0-or-later

//! A library: a plain folder of notes and notebooks with a hidden
//! `.inkstead/` folder. The layout is described in
//! `docs/formats/library-format.md`.

use std::collections::{HashMap, HashSet};
use std::fs;
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex, MutexGuard, RwLock, RwLockReadGuard, Weak};

use serde::{Deserialize, Serialize};
use serde_json::{Map, Value};

use crate::book::BookFile;
use crate::cache::{Cache, FileRecord};
use crate::crdt::log::{CrdtLog, LogHooks};
use crate::doc::note::{Note, note_doc_id};
use crate::doc::notebook::{BOOK_FILE, NOTEBOOK_EXTENSION, Notebook};
use crate::error::{Error, IoContext, Result};
use crate::hlc::Hlc;
use crate::ids::{DeviceId, ItemId, NotebookId, PageId, new_library_id};
use crate::ignore::IgnoreRules;
use crate::index::api::IndexSlot;
use crate::manifest::{Manifest, Tree, compute_tree};
use crate::paths;
use crate::penbox::{PenPreset, SettingsSlot};
use crate::tree::ItemKind;
use crate::util::{
    mtime_ms, now_ms, rfc3339_utc, safe_file_stem, to_pretty_json, unique_name, write_atomic,
};

/// The hidden folder in every library.
pub const INKSTEAD_DIR: &str = ".inkstead";
/// Library identity file inside [`INKSTEAD_DIR`].
pub const LIBRARY_FILE: &str = "library.json";
/// Per-device CRDT logs inside [`INKSTEAD_DIR`].
pub const CRDT_DIR: &str = "crdt";
/// State that belongs to this copy of the library, inside [`INKSTEAD_DIR`].
pub const LOCAL_DIR: &str = "local";
/// Device identity file inside [`LOCAL_DIR`].
pub const DEVICE_FILE: &str = "device.json";
/// Version of `library.json` this core writes and the highest it reads.
pub const LIBRARY_FORMAT: u64 = 1;

/// Key of this device's name in the cache.
pub(crate) const DEVICE_NAME_KEY: &str = "device_name";

/// The latest position of another device (SYN-11).
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Handoff {
    pub path: String,
    pub page_id: Option<String>,
    pub device_name: String,
    pub at_ms: i64,
}

/// Contents of `.inkstead/library.json`.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct LibraryInfo {
    /// Library id, a ULID.
    pub id: String,
    pub name: String,
    pub format: u64,
    /// Creation time, RFC 3339 in UTC.
    pub created: String,
    /// Fields this version does not know, kept as they are.
    #[serde(flatten)]
    pub extra: Map<String, Value>,
}

#[derive(Serialize, Deserialize)]
struct DeviceFile {
    device: DeviceId,
}

/// What kind of item a [`NotebookSummary`] describes.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum NotebookKind {
    /// A handwritten notebook, `<Name>.ink/`.
    Ink,
    /// A Markdown note, `<Name>.md`.
    Markdown,
}

impl NotebookKind {
    pub fn as_str(&self) -> &'static str {
        match self {
            NotebookKind::Ink => "ink",
            NotebookKind::Markdown => "markdown",
        }
    }
}

/// One entry of [`Library::list_notebooks`].
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct NotebookSummary {
    /// For notebooks the `book.json` id (`b-...`); for Markdown notes the
    /// path relative to the library root (M0, see [`crate::doc::note`]).
    pub id: String,
    pub title: String,
    pub kind: NotebookKind,
    /// Last change on disk, Unix milliseconds.
    pub modified_ms: i64,
    /// Path relative to the library root, with `/` as separator.
    pub path: String,
}

/// Options for [`Library::open_with`].
#[derive(Clone, Debug, Default)]
pub struct OpenOptions {
    /// The device writing to this library. The apps should keep one id per
    /// installation in app-private storage and pass it here. When `None`,
    /// the id is read from (or created in) `.inkstead/local/device.json`.
    pub device_id: Option<DeviceId>,
    /// The app's private data folder (never in the library). The core keeps
    /// the cache (`libraries/<id>/crdt-cache.sqlite`) and the sync keys
    /// there. Without it the cache lives in memory and sync is not
    /// available.
    pub app_data_dir: Option<PathBuf>,
    /// The folder is synced by a cloud provider or another program (M8,
    /// see [`crate::cloudfolder`]): other devices' log records are read on
    /// [`Library::rescan`], stand-ins for files not on the device count as
    /// the files, and outside changes settle before they are taken.
    pub cloud_folder: bool,
    /// How long outside changes settle in cloud folder mode, in ms;
    /// `None` is [`crate::cloudfolder::SETTLE_MS`]. For tests.
    #[doc(hidden)]
    pub settle_ms: Option<i64>,
}

/// What changed, for the apps' observer.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum ChangeKind {
    /// Folders or items changed: refresh lists.
    Tree,
    /// The content of the item at `path` changed.
    Document,
    /// The sync status changed.
    Status,
    /// Synced settings changed. With path `study`: the review history,
    /// presets, quiz results or the study timer (M7).
    Settings,
    /// Another device has a newer position (continue where you left off).
    Handoff,
    /// Someone else's presence changed: who is here, cursors and pens
    /// (SYN-26). Read [`Library::peers`].
    Presence,
    /// The people of a shared library, its invites or its join requests
    /// changed (SYN-24, SYN-25).
    Members,
}

/// One change reported to the observer.
#[derive(Clone, Debug, PartialEq, Eq, Hash)]
pub struct LibraryChange {
    pub kind: ChangeKind,
    pub path: Option<String>,
}

/// Receives [`LibraryChange`]s. Called on a core thread.
pub type Observer = Arc<dyn Fn(LibraryChange) + Send + Sync>;

/// What the log tells the rest of the library.
pub(crate) struct Hub {
    root: PathBuf,
    cache: Arc<Cache>,
    /// True while sync is set up: local updates go to the outbox.
    pub(crate) outbox_on: std::sync::atomic::AtomicBool,
    /// Wakes the sync engine when the outbox grows.
    pub(crate) outbox_wake: Arc<tokio::sync::Notify>,
    observer: RwLock<Option<Observer>>,
    /// Uses the current protection when preparing an outgoing edit.
    log: Weak<CrdtLog>,
    /// Cloud folder mode: files changed outside settle before they are read.
    cloud: Option<Arc<crate::cloudfolder::CloudFolder>>,
}

impl Hub {
    pub(crate) fn notify(&self, change: LibraryChange) {
        let observer = self
            .observer
            .read()
            .unwrap_or_else(|e| e.into_inner())
            .clone();
        if let Some(observer) = observer {
            observer(change);
        }
    }

    /// The item path of a file inside the library.
    pub(crate) fn rel_of(&self, path: &Path) -> Option<String> {
        let rest = path.strip_prefix(&self.root).ok()?;
        let parts: Vec<String> = rest
            .components()
            .map(|c| crate::text::nfc(&c.as_os_str().to_string_lossy()))
            .collect();
        Some(parts.join("/"))
    }
}

/// The cache key of an encrypted note's merge base: the `.md.age` file as
/// this device last wrote or read it, still encrypted.
pub(crate) fn sealed_base_key(rel: &str) -> String {
    format!("base.sealed:{rel}")
}

/// What the core knows about a file it wrote or checked.
pub(crate) fn file_record(path: &Path, bytes: &[u8]) -> Option<FileRecord> {
    let meta = fs::metadata(path).ok()?;
    let base = path
        .extension()
        .is_some_and(|e| e == "md")
        .then(|| String::from_utf8(bytes.to_vec()).ok())
        .flatten();
    Some(FileRecord {
        size: meta.len(),
        mtime: mtime_ms(&meta),
        hash: *blake3::hash(bytes).as_bytes(),
        base,
    })
}

impl LogHooks for Hub {
    fn local_update(&self, doc_id: &str, update: &[u8]) {
        if self.outbox_on.load(std::sync::atomic::Ordering::SeqCst)
            && let Some(log) = self.log.upgrade()
            && let Ok((wire, body)) =
                log.prepare_update(doc_id, crate::crdt::log::RecordKind::Update, update)
        {
            let _ = self.cache.push_outbox(&wire, &body, now_ms());
            self.outbox_wake.notify_one();
        }
    }

    fn file_written(&self, path: &Path, bytes: &[u8]) {
        let (Some(rel), Some(record)) = (self.rel_of(path), file_record(path, bytes)) else {
            return;
        };
        let _ = self.cache.set_file(&rel, &record);
        crate::document::annotated::remember_marks(&self.cache, path, bytes);
        if crate::vault::is_encrypted_path(&rel) && rel.ends_with(".md.age") {
            // An encrypted note keeps no plain merge base; the file as
            // written (still encrypted) serves as one.
            let _ = self.cache.set(&sealed_base_key(&rel), bytes);
        }
    }

    /// In cloud folder mode, a file the scan saw changed outside, and that
    /// is still settling as it was then, is not written over: an open note
    /// writes it once that change is read in.
    fn may_write(&self, path: &Path) -> bool {
        let Some(cf) = &self.cloud else {
            return true;
        };
        let (Some(rel), Ok(meta)) = (self.rel_of(path), fs::metadata(path)) else {
            return true;
        };
        !cf.waiting(&format!("chg:{rel}"), meta.len(), mtime_ms(&meta))
    }
}

/// An open library. Safe to share between threads: changes to the folder
/// tree are serialized, searches and listings run alongside them.
pub struct Library {
    root: PathBuf,
    info: LibraryInfo,
    log: Arc<CrdtLog>,
    settings: SettingsSlot,
    /// The review history and FSRS presets (M7).
    pub(crate) study: crate::study::history::StudySlot,
    pub(crate) notes_without_bases: Mutex<HashMap<String, (std::time::SystemTime, u64)>>,
    ignore: RwLock<IgnoreRules>,
    pub(crate) index: Arc<IndexSlot>,
    /// Notes the apps have open, so a second open shares the first and a
    /// rename or move can carry them along.
    notes: Mutex<HashMap<String, Weak<Note>>>,
    /// Only sealed log records survive an unavailable recovery directory.
    pub(crate) lock_recovery: Mutex<Vec<(String, Vec<u8>)>>,
    pub(crate) locking_notes: std::sync::atomic::AtomicBool,
    /// Notebooks the apps have open, so updates from other devices reach
    /// them.
    notebooks: Mutex<HashMap<NotebookId, Weak<Mutex<Notebook>>>>,
    tree: Mutex<()>,
    pub(crate) cache: Arc<Cache>,
    pub(crate) manifest: Manifest,
    tree_cache: Mutex<Option<Arc<Tree>>>,
    pub(crate) hlc: Hlc,
    pub(crate) hub: Arc<Hub>,
    /// `<app-data>`, when the app passed one.
    app_data: Option<PathBuf>,
    /// Documents whose readable file is behind (their note or page was open
    /// with updates the app had not taken yet).
    pub(crate) dirty: Mutex<HashSet<String>>,
    pub(crate) sync: crate::sync::SyncSlot,
    /// Arrived files copied next to where they go, before the tree lock is
    /// taken (see `Library::write_tree`), by target path.
    pub(crate) staged: Mutex<HashMap<PathBuf, crate::materialize::Staged>>,
    /// One `write_tree` at a time, so two never copy the same file.
    pub(crate) writing_tree: Mutex<()>,
    /// Held while the contents this device has of library files are looked
    /// at and changed (`sync::files`). Taken before the tree lock.
    pub(crate) files_state: Mutex<()>,
    /// This device's recording (M5, AUD-01).
    pub(crate) recorder: crate::audio::Recorder,
    /// Voice notes, transcription jobs and model downloads (M5, AUD-07 to
    /// AUD-11).
    pub(crate) speech: crate::speech::Speech,
    /// Versions this device saves (ORG-12).
    pub(crate) history: Arc<crate::history::History>,
    /// Cloud folder mode (M8), when the library was opened in it.
    cloud: Option<Arc<crate::cloudfolder::CloudFolder>>,
}

fn lock<T>(m: &Mutex<T>) -> MutexGuard<'_, T> {
    m.lock().unwrap_or_else(|e| e.into_inner())
}

impl Library {
    /// Opens the library at `root`, creating the folder and `.inkstead/` if
    /// needed.
    pub fn open(root: impl AsRef<Path>) -> Result<Self> {
        Self::open_with(root, OpenOptions::default())
    }

    pub fn open_with(root: impl AsRef<Path>, options: OpenOptions) -> Result<Self> {
        let root = root.as_ref().to_owned();
        fs::create_dir_all(&root).at(&root)?;
        let meta = fs::metadata(&root).at(&root)?;
        if !meta.is_dir() {
            return Err(Error::InvalidArgument(format!(
                "{} is not a folder",
                root.display()
            )));
        }
        let hidden = root.join(INKSTEAD_DIR);
        fs::create_dir_all(&hidden).at(&hidden)?;
        let info = read_or_create_info(&root, &hidden)?;
        let device = match options.device_id {
            Some(device) => device,
            None => read_or_create_device(&hidden.join(LOCAL_DIR))?,
        };
        let log = Arc::new(CrdtLog::new(hidden.join(CRDT_DIR), device.clone()));
        let ignore = RwLock::new(IgnoreRules::load(&root));
        if let Some(dir) = &options.app_data_dir
            && paths_overlap(&root, dir)
        {
            return Err(Error::InvalidArgument(
                "the app data folder must be outside the library".into(),
            ));
        }
        let cache = Arc::new(match &options.app_data_dir {
            Some(dir) => Cache::open(&claim_library_data(dir, &info.id, &root)?)?,
            None => Cache::in_memory()?,
        });
        let cloud = options.cloud_folder.then(|| {
            Arc::new(crate::cloudfolder::CloudFolder::new(
                options.settle_ms.unwrap_or(crate::cloudfolder::SETTLE_MS),
            ))
        });
        let hub = Arc::new(Hub {
            root: root.clone(),
            cache: Arc::clone(&cache),
            outbox_on: std::sync::atomic::AtomicBool::new(false),
            outbox_wake: Arc::new(tokio::sync::Notify::new()),
            observer: RwLock::new(None),
            log: Arc::downgrade(&log),
            cloud: cloud.clone(),
        });
        // Updates made while the library opens must reach the outbox too.
        if let Some(dir) = &options.app_data_dir
            && crate::sync::config::SyncConfig::path(&dir.join("libraries").join(&info.id))
                .is_file()
        {
            hub.outbox_on
                .store(true, std::sync::atomic::Ordering::SeqCst);
        }
        log.set_hooks(Arc::clone(&hub) as Arc<dyn LogHooks>);
        let manifest = Manifest::load(&log)?;
        let history = Arc::new(crate::history::History::new(
            Arc::clone(&log),
            Arc::clone(&cache),
            device.to_string(),
        ));
        let lib = Library {
            root,
            info,
            log,
            settings: SettingsSlot::default(),
            study: Default::default(),
            notes_without_bases: Default::default(),
            ignore,
            index: Arc::default(),
            notes: Mutex::default(),
            lock_recovery: Mutex::default(),
            locking_notes: Default::default(),
            notebooks: Mutex::default(),
            tree: Mutex::default(),
            cache,
            manifest,
            tree_cache: Mutex::new(None),
            hlc: Hlc::new(device.as_str()),
            hub,
            app_data: options.app_data_dir,
            dirty: Mutex::default(),
            sync: crate::sync::SyncSlot::default(),
            staged: Mutex::default(),
            writing_tree: Mutex::default(),
            files_state: Mutex::default(),
            recorder: crate::audio::Recorder::default(),
            speech: crate::speech::Speech::default(),
            history,
            cloud,
        };
        crate::vault::files::register(&lib.root, &lib.log);
        lib.log.vault().set_mirror_root(Some(match lib.data_dir() {
            Some(dir) => dir.join("unlocked"),
            None => std::env::temp_dir().join(format!("inkstead-unlocked-{}", lib.info.id)),
        }));
        // Copies left by a crash while unlocked.
        lib.log.vault().clear_mirror();
        lib.load_encryption()?;
        lib.mark_shared_log_read()?;
        lib.startup()?;
        if lib.app_data.is_some() {
            lib.refresh_math_engine();
        }
        Ok(lib)
    }

    /// Fills the manifest from the folder the first time (an M2 library or
    /// a new one), and otherwise reads changes made outside Inkstead.
    fn startup(&self) -> Result<()> {
        let _guard = self.lock_tree();
        // A provider can be offline and an undo record can be incomplete.
        // Neither should prevent access to the rest of the library.
        let _ = self.recover_imports(true);
        if !self.manifest.is_migrated() {
            self.migrate()?;
        } else {
            self.reconcile_locked(true, &HashSet::new())?;
        }
        let _ = self.cache.conn().execute(
            "UPDATE import_files SET kind='unbound' WHERE kind='staged' AND run IN
            (SELECT id FROM import_runs WHERE state='interrupted')",
            [],
        );
        Ok(())
    }

    /// `<app-data>` as the app passed it.
    pub fn app_data_dir(&self) -> Option<&Path> {
        self.app_data.as_deref()
    }

    /// `<app-data>/libraries/<id>/`, when there is an app data folder.
    pub(crate) fn data_dir(&self) -> Option<PathBuf> {
        self.app_data
            .as_ref()
            .map(|d| d.join("libraries").join(&self.info.id))
    }

    /// The folder tree from the manifest.
    pub(crate) fn tree(&self) -> Arc<Tree> {
        let mut slot = lock(&self.tree_cache);
        if let Some(t) = slot.as_ref() {
            return Arc::clone(t);
        }
        let tree = Arc::new(compute_tree(self.manifest.entries()));
        *slot = Some(Arc::clone(&tree));
        if let Ok(folders) = self.folders_for_protection(&tree) {
            let folders = folders.all();
            let paths = folders
                .iter()
                .filter_map(|id| ItemId::parse(id).ok())
                .filter_map(|id| tree.path(&id).map(|path| paths::fs_path(&self.root, path)))
                .collect();
            let protected = Self::protected_folder_items(&tree, &folders);
            let vault = self.log.vault();
            vault.set_encrypted_folders(paths);
            vault.set_sealed(Self::sealed_items(&tree, &protected));
        }
        self.log.vault().set_file_owners(
            tree.entries
                .iter()
                .filter_map(|(id, entry)| {
                    let (path, doc) = match entry.kind {
                        ItemKind::Notebook => (
                            self.notebook_membership_dir(&tree, id, entry)?,
                            format!("book:{}", entry.notebook.as_deref()?),
                        ),
                        ItemKind::Note | ItemKind::Text => (
                            paths::fs_path(&self.root, tree.path(id)?),
                            crate::doc::note::note_doc_id(id),
                        ),
                        _ => return None,
                    };
                    Some((path, doc))
                })
                .collect(),
        );
        self.refresh_sealed_notebooks(&tree);
        tree
    }

    /// Writes manifest changes to the log and forgets the computed tree.
    pub(crate) fn commit_manifest(&self) -> Result<()> {
        *lock(&self.tree_cache) = None;
        self.manifest.flush(&self.log)
    }

    pub(crate) fn forget_tree(&self) {
        *lock(&self.tree_cache) = None;
    }

    /// The manifest id of the live item at `path`, reading the folder for
    /// items it does not know yet (added outside Inkstead).
    pub(crate) fn item_id(&self, path: &str) -> Option<ItemId> {
        if path.is_empty() {
            return None;
        }
        if let Some(id) = self.tree().id_at(path) {
            return Some(id.clone());
        }
        let _guard = self.lock_tree();
        self.id_locked(path)
    }

    /// [`Library::item_id`] for callers that hold the tree lock.
    pub(crate) fn id_locked(&self, path: &str) -> Option<ItemId> {
        if let Some(id) = self.tree().id_at(path) {
            return Some(id.clone());
        }
        if let Ok(report) = self.scan_external_locked() {
            self.after_reconcile(&report);
        }
        self.tree().id_at(path).cloned()
    }

    /// Installs or removes the observer.
    pub fn set_observer(&self, observer: Option<Observer>) {
        *self.hub.observer.write().unwrap_or_else(|e| e.into_inner()) = observer;
    }

    pub(crate) fn notify(&self, kind: ChangeKind, path: Option<String>) {
        self.hub.notify(LibraryChange { kind, path });
    }

    pub(crate) fn log(&self) -> &Arc<CrdtLog> {
        &self.log
    }

    pub(crate) fn cloud(&self) -> Option<&crate::cloudfolder::CloudFolder> {
        self.cloud.as_deref()
    }

    pub(crate) fn ignore(&self) -> RwLockReadGuard<'_, IgnoreRules> {
        self.ignore.read().unwrap_or_else(|e| e.into_inner())
    }

    /// Reads `.inksteadignore` again.
    pub(crate) fn reload_ignore(&self) {
        let rules = IgnoreRules::load(&self.root);
        *self.ignore.write().unwrap_or_else(|e| e.into_inner()) = rules;
    }

    /// Serializes changes to the folder tree.
    pub(crate) fn lock_tree(&self) -> MutexGuard<'_, ()> {
        lock(&self.tree)
    }

    #[cfg(test)]
    pub(crate) fn tree_is_locked(&self) -> bool {
        matches!(
            self.tree.try_lock(),
            Err(std::sync::TryLockError::WouldBlock)
        )
    }

    /// Every open note with its path.
    pub(crate) fn open_notes(&self) -> Vec<(String, Arc<Note>)> {
        let mut notes = lock(&self.notes);
        notes.retain(|_, w| w.strong_count() > 0);
        notes
            .iter()
            .filter_map(|(p, w)| w.upgrade().map(|n| (p.clone(), n)))
            .collect()
    }

    /// The open notebook with this id, if the app has one.
    pub(crate) fn open_notebook_if_live(&self, id: &NotebookId) -> Option<Arc<Mutex<Notebook>>> {
        let mut books = lock(&self.notebooks);
        books.retain(|_, w| w.strong_count() > 0);
        books.get(id).and_then(Weak::upgrade)
    }

    pub(crate) fn open_notebooks(&self) -> Vec<Arc<Mutex<Notebook>>> {
        let mut books = lock(&self.notebooks);
        books.retain(|_, w| w.strong_count() > 0);
        books.values().filter_map(Weak::upgrade).collect()
    }

    pub(crate) fn open_note_if_live(&self, path: &str) -> Option<Arc<Note>> {
        let mut notes = lock(&self.notes);
        notes.retain(|_, w| w.strong_count() > 0);
        notes.get(path).and_then(Weak::upgrade)
    }

    pub(crate) fn take_open_note(&self, path: &str) -> Option<Arc<Note>> {
        lock(&self.notes).remove(path).and_then(|w| w.upgrade())
    }

    pub(crate) fn register_note(&self, path: &str, note: &Arc<Note>) {
        lock(&self.notes).insert(path.to_owned(), Arc::downgrade(note));
    }

    /// Drops the shared copy of a notebook, so the next open loads it again.
    pub(crate) fn forget_notebook(&self, id: &NotebookId) {
        lock(&self.notebooks).remove(id);
    }

    pub(crate) fn forget_note(&self, path: &str) {
        lock(&self.notes).remove(path);
    }

    /// Open notes at or below `path`.
    pub(crate) fn open_notes_within(&self, path: &str) -> Vec<(String, Arc<Note>)> {
        lock(&self.notes)
            .iter()
            .filter(|(p, _)| paths::is_within(p, path))
            .filter_map(|(p, w)| w.upgrade().map(|n| (p.clone(), n)))
            .collect()
    }

    pub fn root(&self) -> &Path {
        &self.root
    }

    pub fn info(&self) -> &LibraryInfo {
        &self.info
    }

    pub fn id(&self) -> &str {
        &self.info.id
    }

    pub fn name(&self) -> &str {
        &self.info.name
    }

    pub fn device_id(&self) -> &DeviceId {
        self.log.device()
    }

    /// Notebooks (`*.ink/` with a readable `book.json`) and Markdown notes
    /// (`*.md`) anywhere in the library, newest first. Hidden entries (names
    /// starting with `.`), PDF and EPUB companions (`*.pdf.ink/`,
    /// `*.pdf.md`, `*.epub.md`) and notebooks whose `book.json` cannot be
    /// read are left out.
    pub fn list_notebooks(&self) -> Result<Vec<NotebookSummary>> {
        let mut out = Vec::new();
        self.walk_notebooks(&self.root, "", &mut out)?;
        out.sort_by(|a, b| {
            b.modified_ms
                .cmp(&a.modified_ms)
                .then_with(|| a.title.cmp(&b.title))
                .then_with(|| a.id.cmp(&b.id))
        });
        Ok(out)
    }

    fn walk_notebooks(&self, dir: &Path, rel: &str, out: &mut Vec<NotebookSummary>) -> Result<()> {
        let mut entries: Vec<_> = fs::read_dir(dir).at(dir)?.filter_map(|e| e.ok()).collect();
        entries.sort_by_key(|e| e.file_name());
        for entry in entries {
            let Some(name) = entry.file_name().to_str().map(str::to_owned) else {
                continue;
            };
            if name.starts_with('.') {
                continue;
            }
            let Ok(file_type) = entry.file_type() else {
                continue;
            };
            let path = entry.path();
            let rel_path = if rel.is_empty() {
                name.clone()
            } else {
                format!("{rel}/{name}")
            };
            if file_type.is_dir() {
                if let Some(stem) = name.strip_suffix(".ink") {
                    if !is_companion(stem)
                        && let Some(summary) = notebook_summary(&path, &rel_path)
                    {
                        out.push(summary);
                    }
                } else {
                    self.walk_notebooks(&path, &rel_path, out)?;
                }
            } else if file_type.is_file()
                && let Some(stem) = name.strip_suffix(".md")
                && !is_companion(stem)
            {
                let modified_ms = entry.metadata().map(|m| mtime_ms(&m)).unwrap_or(0);
                out.push(NotebookSummary {
                    id: rel_path.clone(),
                    title: stem.to_owned(),
                    kind: NotebookKind::Markdown,
                    modified_ms,
                    path: rel_path,
                });
            }
        }
        Ok(())
    }

    /// Creates a notebook with one empty A4 page in the library root. The
    /// folder name is made from the title (`Biology.ink`, `Biology (2).ink`).
    pub fn create_notebook(&self, title: &str) -> Result<NotebookSummary> {
        let title = title.trim();
        let name = unique_name(
            &self.root,
            &safe_file_stem(title),
            &format!(".{NOTEBOOK_EXTENSION}"),
        )?;
        let _guard = self.lock_tree();
        let notebook = Notebook::create(Arc::clone(&self.log), self.root.join(&name), title)?;
        self.register_new(
            &name,
            crate::tree::ItemKind::Notebook,
            Some(notebook.id().as_str()),
        )?;
        self.index_refresh(&[name.as_str()]);
        notebook_summary(&notebook.dir(), &name).ok_or_else(|| {
            Error::NotFound(format!("{} after creating it", notebook.dir().display()))
        })
    }

    /// The pen box presets, in order. A library whose pen box was never
    /// saved returns the six defaults (PEN-09) without writing anything.
    pub fn pen_presets(&self) -> Result<Vec<PenPreset>> {
        Ok(self.settings.get(&self.log)?.pen_presets())
    }

    /// Replaces the pen box (at most 24 presets). Presets with an empty id
    /// get a new one.
    pub fn set_pen_presets(&self, presets: Vec<PenPreset>) -> Result<()> {
        self.settings
            .get(&self.log)?
            .set_pen_presets(&self.log, presets)
    }

    /// A synced setting (SYN-10): a JSON string, or `None` when not set.
    /// The synced settings document.
    pub(crate) fn settings(&self) -> Result<Arc<crate::penbox::Settings>> {
        self.settings.get(&self.log)
    }

    pub fn setting(&self, key: &str) -> Result<Option<String>> {
        Ok(self.settings.get(&self.log)?.value(key))
    }

    /// Sets a synced setting (a JSON string). Other devices get it with the
    /// next sync and their observer hears `Settings`.
    pub fn set_setting(&self, key: &str, value: &str) -> Result<()> {
        self.settings
            .get(&self.log)?
            .set_value(&self.log, key, value)
    }

    /// Removes a synced setting.
    pub(crate) fn remove_setting(&self, key: &str) -> Result<()> {
        self.settings.get(&self.log)?.remove_value(&self.log, key)
    }

    /// The synced eye comfort choices (M9); off until set.
    pub fn eye_comfort(&self) -> Result<crate::display::EyeComfort> {
        Ok(crate::display::EyeComfort::parse(
            self.setting(crate::display::EYE_COMFORT_KEY)?.as_deref(),
        ))
    }

    /// Stores the eye comfort choices in the synced settings, so they
    /// follow the person to their other devices.
    pub fn set_eye_comfort(&self, comfort: &crate::display::EyeComfort) -> Result<()> {
        self.set_setting(crate::display::EYE_COMFORT_KEY, &comfort.to_json())
    }

    /// Where the pen tray sits on this class of device (UI-06), from the
    /// synced settings; `None` until someone moves it on a device of this
    /// class, so an app can carry over a position it kept on its own.
    pub fn toolbar_position(
        &self,
        class: crate::display::DeviceClass,
    ) -> Result<Option<crate::display::ToolbarPosition>> {
        Ok(self
            .setting(&class.toolbar_position_key())?
            .map(|json| crate::display::ToolbarPosition::parse_json(Some(&json))))
    }

    /// Stores where the pen tray sits on this class of device, so every
    /// tablet (or every phone) of the person shows it in the same place.
    pub fn set_toolbar_position(
        &self,
        class: crate::display::DeviceClass,
        position: crate::display::ToolbarPosition,
    ) -> Result<()> {
        self.set_setting(&class.toolbar_position_key(), &position.to_json())
    }

    /// The finger modifier settings (PEN-31) from the synced settings:
    /// the main switch and the second behavior per tool.
    pub fn finger_modifiers(&self) -> Result<crate::ink::modifier::FingerModifierSettings> {
        let settings = self.settings()?;
        Ok(crate::ink::modifier::FingerModifierSettings::from_values(
            |k| settings.value(k),
        ))
    }

    /// Stores the finger modifier settings in the synced settings, so they
    /// follow the person to their other devices.
    pub fn set_finger_modifiers(
        &self,
        modifiers: &crate::ink::modifier::FingerModifierSettings,
    ) -> Result<()> {
        let current = self.finger_modifiers()?;
        let old = current.to_values();
        for (key, value) in modifiers.to_values() {
            if !old.contains(&(key.clone(), value.clone())) {
                self.set_setting(&key, &value)?;
            }
        }
        Ok(())
    }

    /// The gap closing for fill within lines (PEN-32), mm: 2 until set.
    pub fn fill_gap_mm(&self) -> Result<f64> {
        Ok(self
            .setting(crate::ink::fill::GAP_KEY)?
            .and_then(|v| v.parse::<f64>().ok())
            .filter(|v| v.is_finite())
            .map_or(crate::ink::fill::DEFAULT_GAP_MM, |v| {
                v.clamp(0.0, crate::ink::fill::MAX_GAP_MM)
            }))
    }

    /// Stores the gap closing for fill (0 to 5 mm), synced.
    pub fn set_fill_gap_mm(&self, mm: f64) -> Result<()> {
        let mm = if mm.is_finite() {
            mm.clamp(0.0, crate::ink::fill::MAX_GAP_MM)
        } else {
            crate::ink::fill::DEFAULT_GAP_MM
        };
        self.set_setting(
            crate::ink::fill::GAP_KEY,
            &crate::objects::num(mm).to_string(),
        )
    }

    /// Records where this device is (SYN-11): the item open now and the
    /// page in a notebook. Apps call it when an item or page opens.
    pub fn set_position(&self, path: &str, page_id: Option<&str>) -> Result<()> {
        let rel = paths::normalize(path)?;
        let item = self
            .item_id(&rel)
            .map(|i| i.to_string())
            .unwrap_or_default();
        let position = crate::penbox::Position {
            device: self.device_id().to_string(),
            device_name: self.cache.get_str(DEVICE_NAME_KEY).unwrap_or_default(),
            item,
            path: rel,
            page: page_id.map(str::to_owned),
            at_ms: now_ms(),
        };
        self.settings
            .get(&self.log)?
            .set_position(&self.log, &position)
    }

    /// Puts this device's name on its saved position. A position saved
    /// before sync was on has no name, and other devices would offer to
    /// continue "from" nobody.
    pub(crate) fn name_own_position(&self, name: &str) -> Result<()> {
        let settings = self.settings.get(&self.log)?;
        let me = self.device_id().to_string();
        let Some(mut own) = settings.positions().into_iter().find(|p| p.device == me) else {
            return Ok(());
        };
        if own.device_name == name {
            return Ok(());
        }
        own.device_name = name.to_owned();
        settings.set_position(&self.log, &own)
    }

    /// The latest position of another device, when it is newer than this
    /// device's own (continue where you left off, SYN-11). The path is
    /// where the item is now; `None` when it is gone.
    pub fn handoff(&self) -> Result<Option<Handoff>> {
        let positions = self.settings.get(&self.log)?.positions();
        let me = self.device_id().to_string();
        let mine = positions
            .iter()
            .find(|p| p.device == me)
            .map_or(0, |p| p.at_ms);
        let Some(latest) = positions
            .into_iter()
            .filter(|p| p.device != me && p.at_ms > mine)
            .max_by_key(|p| p.at_ms)
        else {
            return Ok(None);
        };
        let tree = self.tree();
        let path = ItemId::parse(&latest.item)
            .ok()
            .and_then(|id| tree.path(&id).map(str::to_owned))
            .or_else(|| tree.id_at(&latest.path).map(|_| latest.path.clone()));
        Ok(path.map(|path| Handoff {
            path,
            page_id: latest.page,
            device_name: latest.device_name,
            at_ms: latest.at_ms,
        }))
    }

    /// An update to the settings document from another device.
    pub(crate) fn apply_settings_update(&self, update: &[u8]) -> Result<()> {
        let settings = self.settings.get(&self.log)?;
        let before = settings.positions();
        settings.apply_logged(update)?;
        self.load_encryption()?;
        if settings.positions() != before {
            self.notify(ChangeKind::Handoff, None);
        }
        self.write_playback_mirror();
        self.notify(ChangeKind::Settings, None);
        Ok(())
    }

    /// The folder of a notebook, by id.
    pub(crate) fn notebook_dir(&self, id: &NotebookId) -> Result<PathBuf> {
        let tree = self.tree();
        let found = tree.paths.iter().find(|(item, _)| {
            tree.entry(item)
                .is_some_and(|e| e.notebook.as_deref() == Some(id.as_str()))
        });
        if let Some((_, path)) = found {
            let dir = paths::fs_path(&self.root, path);
            if crate::vault::files::file_exists(&dir.join(BOOK_FILE)) {
                return Ok(dir);
            }
        }
        let summary = self
            .list_notebooks()?
            .into_iter()
            .find(|s| s.kind == NotebookKind::Ink && s.id == id.as_str())
            .ok_or_else(|| Error::NotFound(format!("notebook {id}")))?;
        Ok(self.root.join(&summary.path))
    }

    /// Resolves a notebook's current library item by its stable id. A sealed notebook is available
    /// only while the vault is open. The caller still uses the normal notebook access check to open it.
    pub fn notebook_item(&self, id: &NotebookId) -> Result<crate::tree::LibraryItem> {
        let dir = self.notebook_dir(id)?;
        let rel = self
            .hub
            .rel_of(&dir)
            .ok_or_else(|| Error::NotFound(format!("notebook {id}")))?;
        let item = self.item(&rel)?;
        if item.notebook_id.as_deref() != Some(id.as_str()) {
            return Err(Error::NotFound(format!("notebook {id}")));
        }
        if item.encrypted && !self.log().vault().is_unlocked() {
            return Err(Error::Locked);
        }
        Ok(item)
    }

    /// Opens a notebook by id. Each call loads its own copy; the apps use
    /// [`Library::open_notebook_shared`], which updates from other devices
    /// reach.
    pub fn open_notebook(&self, id: &NotebookId) -> Result<Notebook> {
        self.check_notebook_open(id)?;
        let mut book = Notebook::open(Arc::clone(&self.log), self.notebook_dir(id)?)?;
        book.recorder = Some(self.recorder.clone());
        book.history = Some(Arc::clone(&self.history));
        Ok(book)
    }

    /// Opens a notebook by id, sharing one instance while it is open.
    /// Updates from other devices are applied to it.
    pub fn open_notebook_shared(&self, id: &NotebookId) -> Result<Arc<Mutex<Notebook>>> {
        self.check_notebook_open(id)?;
        if let Some(book) = self.open_notebook_if_live(id) {
            return Ok(book);
        }
        let notebook = self.open_notebook(id)?;
        // Deleted pages older than 30 days go for good (PAG-08). A failure
        // leaves them for the next time.
        let _ = notebook.purge_deleted_pages(crate::DELETED_PAGE_DAYS);
        let book = Arc::new(Mutex::new(notebook));
        lock(&self.notebooks).insert(id.clone(), Arc::downgrade(&book));
        Ok(book)
    }

    /// Moves pages to the end of another notebook (PAG-08, Move to): they
    /// are copied there with their ink, paper and pictures, then wait in this
    /// notebook's Deleted pages, so [`Library::undo_move_pages`] can put them
    /// back. Returns the copies' ids, in order.
    pub fn move_pages(
        &self,
        from: &NotebookId,
        pages: &[PageId],
        to: &NotebookId,
    ) -> Result<Vec<PageId>> {
        if from == to {
            return Err(Error::InvalidArgument(
                "the pages are in this notebook already".into(),
            ));
        }
        let source = self.open_notebook_shared(from)?;
        let target = self.open_notebook_shared(to)?;
        let source = lock(&source);
        let copies = source.copy_pages_to(pages, &lock(&target))?;
        for id in pages {
            source.delete_page(id)?;
        }
        Ok(copies)
    }

    /// Undoes [`Library::move_pages`]: the pages come back in their places
    /// and the copies go.
    pub fn undo_move_pages(
        &self,
        from: &NotebookId,
        pages: &[PageId],
        to: &NotebookId,
        copies: &[PageId],
    ) -> Result<()> {
        let source = self.open_notebook_shared(from)?;
        let target = self.open_notebook_shared(to)?;
        for id in pages {
            lock(&source).restore_page(id)?;
        }
        lock(&target).remove_pages(copies)
    }

    /// Opens a Markdown note by item path. Opening a note that is already
    /// open returns the same object. When it is renamed or moved through
    /// the library it follows along (see [`Note::relative_path`]).
    pub fn open_note(&self, path: &str) -> Result<Arc<Note>> {
        let rel = paths::normalize(path)?;
        let encrypted = crate::vault::is_encrypted_path(&rel);
        if !rel.ends_with(".md") && !encrypted && !crate::tree::is_text_name(paths::name(&rel)) {
            return Err(Error::InvalidArgument(format!(
                "{path:?} is not a note path"
            )));
        }
        let unavailable = || {
            encrypted
                && (self
                    .locking_notes
                    .load(std::sync::atomic::Ordering::Acquire)
                    || !self.log.vault().is_unlocked())
        };
        let notes = lock(&self.notes);
        if unavailable() {
            return Err(Error::Locked);
        }
        if let Some(note) = notes.get(&rel).and_then(Weak::upgrade) {
            return Ok(note);
        }
        let abs = paths::fs_path(&self.root, &rel);
        if !abs.is_file() {
            return Err(Error::NotFound(format!("note {rel}")));
        }
        drop(notes);
        if !rel.ends_with(".md") && !encrypted && !crate::tree::looks_like_text(&abs) {
            return Err(Error::InvalidArgument(format!(
                "{path:?} holds binary data, not text"
            )));
        }
        let id = self
            .item_id(&rel)
            .ok_or_else(|| Error::NotFound(format!("note {rel}")))?;
        // M6: a text file from before M6 becomes a text document.
        if !rel.ends_with(".md")
            && !encrypted
            && self
                .tree()
                .entry(&id)
                .is_some_and(|e| e.kind == crate::tree::ItemKind::File)
        {
            let _guard = self.lock_tree();
            self.convert_to_text(&id, &rel)?;
        }
        let mut notes = lock(&self.notes);
        // A lock may have taken its snapshot while the notes mutex was released.
        if unavailable() {
            return Err(Error::Locked);
        }
        if let Some(note) = notes.get(&rel).and_then(Weak::upgrade) {
            return Ok(note);
        }
        let note = Arc::new(Note::open(
            Arc::clone(&self.log),
            note_doc_id(&id),
            rel.clone(),
            abs,
            self.save_hook(),
        )?);
        note.set_history(Arc::clone(&self.history));
        // Version history must never keep a note from opening.
        let _ = self.history.opened(&note.doc_id(), &note.text());
        notes.insert(rel, Arc::downgrade(&note));
        Ok(note)
    }

    /// The open note at `rel`, or a fresh unshared copy loaded from the
    /// log. `None` when the path is not a note in the manifest.
    pub(crate) fn load_note(&self, rel: &str) -> Result<Option<Arc<Note>>> {
        if let Some(note) = self.open_note_if_live(rel) {
            return Ok(Some(note));
        }
        let Some(id) = self.tree().id_at(rel).cloned() else {
            return Ok(None);
        };
        Ok(Some(Arc::new(Note::open(
            Arc::clone(&self.log),
            note_doc_id(&id),
            rel.to_owned(),
            paths::fs_path(&self.root, rel),
            self.save_hook(),
        )?)))
    }
}

/// True when one path is inside the other.
/// The file in a library's app data folder that names the library folder it belongs to.
const ROOT_MARKER: &str = "root";

/// The app data folder of library `id` at `root`, kept for that folder: another folder on this
/// device whose library has the same id (a copy of the folder, or a shared `library.json`
/// that names another library's id) is refused while the folder that has it is there, so the
/// two never share a cache, keys or sync settings. A library that moved (its old folder is
/// gone, or holds another library now) takes its data with it.
pub(crate) fn claim_library_data(app_data: &Path, id: &str, root: &Path) -> Result<PathBuf> {
    let dir = crate::ids::library_data_dir(app_data, id)?;
    let canon = |p: &Path| p.canonicalize().unwrap_or_else(|_| p.to_path_buf());
    let here = canon(root);
    let marker = dir.join(ROOT_MARKER);
    if let Ok(text) = fs::read_to_string(&marker) {
        let other = PathBuf::from(text.trim_end_matches('\n'));
        if canon(&other) != here && library_id_at(&other).as_deref() == Some(id) {
            return Err(Error::InvalidArgument(format!(
                "another library on this device already has this library's id: {}",
                other.display()
            )));
        }
    }
    fs::create_dir_all(&dir).at(&dir)?;
    let text = here.to_string_lossy().into_owned();
    if fs::read_to_string(&marker).ok().as_deref() != Some(text.as_str()) {
        crate::util::write_atomic(&marker, text.as_bytes())?;
    }
    Ok(dir)
}

/// The id of the library at `root`, when there is one.
fn library_id_at(root: &Path) -> Option<String> {
    let bytes = fs::read(root.join(INKSTEAD_DIR).join(LIBRARY_FILE)).ok()?;
    serde_json::from_slice::<LibraryInfo>(&bytes)
        .ok()
        .map(|i| i.id)
}

fn paths_overlap(a: &Path, b: &Path) -> bool {
    let canon = |p: &Path| p.canonicalize().unwrap_or_else(|_| p.to_path_buf());
    let (a, b) = (canon(a), canon(b));
    a.starts_with(&b) || b.starts_with(&a)
}

fn is_companion(stem: &str) -> bool {
    stem.ends_with(".pdf") || stem.ends_with(".epub")
}

fn notebook_summary(dir: &Path, rel_path: &str) -> Option<NotebookSummary> {
    let book_path = dir.join(BOOK_FILE);
    let bytes = fs::read(&book_path).ok()?;
    let book = BookFile::parse(&bytes, &book_path).ok()?;
    let mut modified_ms = 0;
    for entry in fs::read_dir(dir).ok()?.filter_map(|e| e.ok()) {
        let name = entry.file_name();
        let name = name.to_string_lossy();
        if (name == BOOK_FILE || name.ends_with(".inkj"))
            && let Ok(meta) = entry.metadata()
        {
            modified_ms = modified_ms.max(mtime_ms(&meta));
        }
    }
    Some(NotebookSummary {
        id: book.id.to_string(),
        title: book.title,
        kind: NotebookKind::Ink,
        modified_ms,
        path: rel_path.to_owned(),
    })
}

fn read_or_create_info(root: &Path, hidden: &Path) -> Result<LibraryInfo> {
    let path = hidden.join(LIBRARY_FILE);
    match fs::read(&path) {
        Ok(bytes) => {
            let info: LibraryInfo =
                serde_json::from_slice(&bytes).map_err(|source| Error::Json {
                    path: path.clone(),
                    source,
                })?;
            if info.format > LIBRARY_FORMAT {
                return Err(Error::NewerVersion {
                    path,
                    version: info.format,
                });
            }
            // The id names this library's folder in the app data; a file
            // from a shared folder must not point it anywhere else.
            if !crate::ids::is_library_id(&info.id) {
                return Err(Error::InvalidArgument(format!(
                    "{} names a library id that can't be used",
                    path.display()
                )));
            }
            Ok(info)
        }
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => {
            let name = root
                .canonicalize()
                .ok()
                .and_then(|p| p.file_name().map(|n| n.to_string_lossy().into_owned()))
                .unwrap_or_else(|| "My notes".to_owned());
            let info = LibraryInfo {
                id: new_library_id(),
                name,
                format: LIBRARY_FORMAT,
                created: rfc3339_utc(now_ms()),
                extra: Map::new(),
            };
            let value = serde_json::to_value(&info).unwrap_or(Value::Null);
            write_atomic(&path, to_pretty_json(&value).as_bytes())?;
            Ok(info)
        }
        Err(e) => Err(e).at(&path),
    }
}

fn read_or_create_device(local: &Path) -> Result<DeviceId> {
    let path = local.join(DEVICE_FILE);
    match fs::read(&path) {
        Ok(bytes) => {
            let file: DeviceFile =
                serde_json::from_slice(&bytes).map_err(|source| Error::Json {
                    path: path.clone(),
                    source,
                })?;
            Ok(file.device)
        }
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => {
            fs::create_dir_all(local).at(local)?;
            let device = DeviceId::generate();
            let value = serde_json::to_value(DeviceFile {
                device: device.clone(),
            })
            .unwrap_or(Value::Null);
            write_atomic(&path, to_pretty_json(&value).as_bytes())?;
            Ok(device)
        }
        Err(e) => Err(e).at(&path),
    }
}
mod reading;
pub use reading::ReadingPosition;
