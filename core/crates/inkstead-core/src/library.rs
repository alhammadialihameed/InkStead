// SPDX-License-Identifier: GPL-3.0-or-later

//! A library: a plain folder of notes and notebooks with a hidden
//! `.inkstead/` folder. The layout is described in
//! `docs/formats/library-format.md`.

use std::collections::HashMap;
use std::fs;
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex, MutexGuard, RwLock, RwLockReadGuard, Weak};

use serde::{Deserialize, Serialize};
use serde_json::{Map, Value};

use crate::book::BookFile;
use crate::crdt::log::CrdtLog;
use crate::doc::note::Note;
use crate::doc::notebook::{BOOK_FILE, NOTEBOOK_EXTENSION, Notebook};
use crate::error::{Error, IoContext, Result};
use crate::ids::{DeviceId, NotebookId, new_library_id};
use crate::ignore::IgnoreRules;
use crate::index::api::IndexSlot;
use crate::paths;
use crate::penbox::{PenPreset, SettingsSlot};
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
}

/// An open library. Safe to share between threads: changes to the folder
/// tree are serialized, searches and listings run alongside them.
pub struct Library {
    root: PathBuf,
    info: LibraryInfo,
    log: Arc<CrdtLog>,
    settings: SettingsSlot,
    ignore: RwLock<IgnoreRules>,
    pub(crate) index: Arc<IndexSlot>,
    /// Notes the apps have open, so a second open shares the first and a
    /// rename or move can carry them along.
    notes: Mutex<HashMap<String, Weak<Note>>>,
    tree: Mutex<()>,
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
        let log = Arc::new(CrdtLog::new(hidden.join(CRDT_DIR), device));
        let ignore = RwLock::new(IgnoreRules::load(&root));
        Ok(Library {
            root,
            info,
            log,
            settings: SettingsSlot::default(),
            ignore,
            index: Arc::default(),
            notes: Mutex::default(),
            tree: Mutex::default(),
        })
    }

    pub(crate) fn log(&self) -> &Arc<CrdtLog> {
        &self.log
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
        let notebook = Notebook::create(Arc::clone(&self.log), self.root.join(&name), title)?;
        notebook_summary(notebook.dir(), &name).ok_or_else(|| {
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

    /// Opens a notebook by id.
    pub fn open_notebook(&self, id: &NotebookId) -> Result<Notebook> {
        let summary = self
            .list_notebooks()?
            .into_iter()
            .find(|s| s.kind == NotebookKind::Ink && s.id == id.as_str())
            .ok_or_else(|| Error::NotFound(format!("notebook {id}")))?;
        Notebook::open(Arc::clone(&self.log), self.root.join(&summary.path))
    }

    /// Opens a Markdown note by item path. Opening a note that is already
    /// open returns the same object. When it is renamed or moved through
    /// the library it follows along (see [`Note::relative_path`]).
    pub fn open_note(&self, path: &str) -> Result<Arc<Note>> {
        let rel = paths::normalize(path)?;
        if !rel.ends_with(".md") {
            return Err(Error::InvalidArgument(format!(
                "{path:?} is not a note path"
            )));
        }
        let mut notes = lock(&self.notes);
        if let Some(note) = notes.get(&rel).and_then(Weak::upgrade) {
            return Ok(note);
        }
        let abs = paths::fs_path(&self.root, &rel);
        if !abs.is_file() {
            return Err(Error::NotFound(format!("note {rel}")));
        }
        let note = Arc::new(Note::open(
            Arc::clone(&self.log),
            rel.clone(),
            abs,
            self.save_hook(),
        )?);
        notes.insert(rel, Arc::downgrade(&note));
        Ok(note)
    }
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
