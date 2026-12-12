// SPDX-License-Identifier: GPL-3.0-or-later

//! The library as a folder tree (ORG-01, 03, 04, 15): listing and sorting
//! folders, creating folders, notes and notebooks, renaming, moving and
//! importing. Items are addressed by item path (see [`crate::paths`]).

use std::collections::{HashMap, HashSet};
use std::fs;
use std::path::Path;
use std::sync::Arc;

use crate::book::BookFile;
use crate::crdt::origin;
use crate::doc::notebook::{BOOK_FILE, NOTEBOOK_EXTENSION, Notebook};
use crate::error::{Error, IoContext, Result};
use crate::ids::ItemId;
use crate::library::{ChangeKind, Library};
use crate::paths;
use crate::text::{natural_cmp, nfc};
use crate::util::{mtime_ms, safe_file_stem, unique_name};

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash, PartialOrd, Ord)]
pub enum ItemKind {
    Folder,
    /// A handwritten notebook, `<Name>.ink/` with `book.json`.
    Notebook,
    /// A Markdown note, `<Name>.md`.
    Note,
    /// Any other file.
    File,
    /// M6: a plain text file kept as a text document like a note
    /// (`todo.txt`, `calendar.txt`, other `.txt` and `.base` files). The
    /// apps see it as a `File` and open it with `openNote`.
    Text,
    /// A handwriting block (M4, MD-18): a standalone `.inkj` page, written
    /// from the CRDT document `page:<id>` like a notebook page. Hidden in
    /// listings; its `.svg` next to it shows instead. The FFI reports it as
    /// a file.
    InkBlock,
}

impl ItemKind {
    pub fn as_str(&self) -> &'static str {
        match self {
            ItemKind::Folder => "folder",
            ItemKind::Notebook => "notebook",
            ItemKind::Note => "note",
            ItemKind::File => "file",
            ItemKind::Text => "text",
            ItemKind::InkBlock => "inkblock",
        }
    }

    pub fn parse(s: &str) -> Option<Self> {
        match s {
            "folder" => Some(ItemKind::Folder),
            "notebook" => Some(ItemKind::Notebook),
            "note" => Some(ItemKind::Note),
            "file" => Some(ItemKind::File),
            "text" => Some(ItemKind::Text),
            "inkblock" => Some(ItemKind::InkBlock),
            _ => None,
        }
    }
}

/// One entry of a folder listing.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct LibraryItem {
    /// Item path (relative to the library root, `/`, NFC).
    pub path: String,
    /// Display name: the file name without `.md` for notes, the title for
    /// notebooks, the full name for folders and files.
    pub name: String,
    pub kind: ItemKind,
    /// Item path of the folder that holds it (`""` for the root).
    pub parent: String,
    pub modified_ms: i64,
    pub created_ms: i64,
    /// Bytes on disk; for a notebook the files in its folder, for a folder 0.
    pub size: u64,
    /// Visible items inside a folder; 0 for other kinds.
    pub child_count: u32,
    /// The `book.json` id (`b-...`), for notebooks only.
    pub notebook_id: Option<String>,
    /// An encrypted note (`.md.age`) or folder (SYN-23).
    pub encrypted: bool,
    /// M9: a folder's color, a palette name (`crate::looks::FOLDER_COLORS`).
    pub color: Option<String>,
    /// M9: a folder's symbol (`crate::looks::FOLDER_SYMBOLS`).
    pub symbol: Option<String>,
    /// M9: a notebook's cover: `page`, `builtin:<id>` or `image:assets/...`;
    /// `None` for the default. Draw it with `Library::notebook_cover`.
    pub cover: Option<String>,
    /// M9: pinned to the top of its folder and to the home screen.
    pub pinned: bool,
    /// M9: a locked notebook (PAG-25); always `encrypted` too. Ask
    /// `Library::notebook_access` before opening it.
    pub locked: bool,
    /// M9: a locked notebook that may not open now, while titles of locked
    /// notebooks are hidden (the default): show "Locked notebook" instead
    /// of `name`, here and wherever the item is named (Recent, tabs).
    pub title_hidden: bool,
}

/// A note's name without `.md` or `.md.age`.
pub fn note_stem(name: &str) -> &str {
    let lower = name.to_lowercase();
    if lower.ends_with(".md.age") {
        &name[..name.len() - 7]
    } else if lower.ends_with(".md") {
        &name[..name.len() - 3]
    } else {
        name
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum SortField {
    Name,
    Modified,
    Created,
    Size,
    Kind,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub struct SortOrder {
    pub field: SortField,
    pub ascending: bool,
    pub folders_first: bool,
}

impl Default for SortOrder {
    fn default() -> Self {
        SortOrder {
            field: SortField::Name,
            ascending: true,
            folders_first: true,
        }
    }
}

/// Sorts a listing. Names compare naturally ("Lesson 2" before "Lesson
/// 10"); ties fall back to the name, then the path, so the order is stable.
pub fn sort_items(items: &mut [LibraryItem], order: SortOrder) {
    items.sort_by(|a, b| {
        if order.folders_first {
            let fa = a.kind == ItemKind::Folder;
            let fb = b.kind == ItemKind::Folder;
            if fa != fb {
                return fb.cmp(&fa);
            }
        }
        let by_name = || natural_cmp(&a.name, &b.name).then_with(|| a.path.cmp(&b.path));
        let ord = match order.field {
            SortField::Name => by_name(),
            SortField::Modified => a.modified_ms.cmp(&b.modified_ms),
            SortField::Created => a.created_ms.cmp(&b.created_ms),
            SortField::Size => a.size.cmp(&b.size),
            SortField::Kind => a.kind.cmp(&b.kind),
        };
        let ord = if order.ascending { ord } else { ord.reverse() };
        ord.then_with(by_name)
    });
}

fn created_ms(meta: &fs::Metadata) -> i64 {
    meta.created()
        .ok()
        .and_then(|t| t.duration_since(std::time::UNIX_EPOCH).ok())
        .map(|d| d.as_millis() as i64)
        .unwrap_or_else(|| mtime_ms(meta))
}

fn dir_size(dir: &Path) -> u64 {
    let Ok(entries) = fs::read_dir(dir) else {
        return 0;
    };
    entries
        .filter_map(|e| e.ok())
        .map(|e| match e.file_type() {
            Ok(t) if t.is_dir() => dir_size(&e.path()),
            Ok(t) if t.is_file() => e.metadata().map(|m| m.len()).unwrap_or(0),
            _ => 0,
        })
        .sum()
}

/// True for a PDF or EPUB companion (`X.pdf.md`, `X.pdf.ink/`) whose
/// document `X.pdf` sits next to it, or is a library item whose file has
/// not arrived from sync yet. Those belong to the document (M3). Since M5
/// also the recognized text of any file, `X.<ext>.ocr.json`, and the
/// transcript of an audio file, which sync with their file.
fn is_companion(lib: &Library, dir: &Path, rel: &str, name: &str) -> bool {
    if let Some(stem) = name.strip_suffix(crate::recognize::files::OCR_SUFFIX)
        && !stem.is_empty()
    {
        let stem_rel = paths::join(paths::parent(rel), stem);
        return dir.join(stem).is_file() || lib.tree().id_at(&stem_rel).is_some();
    }
    // M5: the transcript of an audio file, `X.vtt` and `X.transcript.json`
    // next to `X.m4a`.
    let audio = crate::speech::sidecar::audio_names_for(name);
    if !audio.is_empty() {
        return audio.iter().any(|a| {
            dir.join(a).is_file()
                || lib
                    .tree()
                    .id_at(&paths::join(paths::parent(rel), a))
                    .is_some()
        });
    }
    let stem = name
        .strip_suffix(".md")
        .or_else(|| name.strip_suffix(".ink"))
        .unwrap_or(name);
    if !((stem.ends_with(".pdf") || stem.ends_with(".epub")) && stem != name) {
        return false;
    }
    if dir.join(stem).is_file() {
        return true;
    }
    let stem_rel = paths::join(paths::parent(rel), stem);
    lib.tree().id_at(&stem_rel).is_some()
}

/// Kind of a directory entry that is visible in the library, or `None`
/// when it is hidden (dot names, `.inksteadignore` matches, symbolic links,
/// companions).
pub(crate) fn classify(
    lib: &Library,
    dir: &Path,
    rel: &str,
    name: &str,
    ft: fs::FileType,
) -> Option<ItemKind> {
    if name.starts_with('.') || ft.is_symlink() {
        return None;
    }
    let is_dir = ft.is_dir();
    if !is_dir && !ft.is_file() {
        return None;
    }
    if lib.ignore().is_ignored(rel, is_dir) || is_companion(lib, dir, rel, name) {
        return None;
    }
    Some(if is_dir {
        if name.ends_with(".ink")
            && crate::vault::files::file_exists(&dir.join(name).join(BOOK_FILE))
        {
            ItemKind::Notebook
        } else {
            ItemKind::Folder
        }
    } else if name.ends_with(".md") || crate::vault::is_encrypted_path(name) {
        ItemKind::Note
    } else if is_text_name(name) && looks_like_text(&dir.join(name)) {
        ItemKind::Text
    } else if name.ends_with(".inkj") {
        ItemKind::InkBlock
    } else {
        ItemKind::File
    })
}

/// The kind of a file that is not on the device yet, by its name alone.
fn classify_absent(lib: &Library, dir: &Path, rel: &str, name: &str) -> Option<ItemKind> {
    if lib.ignore().is_ignored(rel, false) || is_companion(lib, dir, rel, name) {
        return None;
    }
    Some(
        if name.ends_with(".md") || crate::vault::is_encrypted_path(name) {
            ItemKind::Note
        } else if is_text_name(name) {
            ItemKind::Text
        } else if name.ends_with(".inkj") {
            ItemKind::InkBlock
        } else {
            ItemKind::File
        },
    )
}

/// A visible item found while walking the library.
#[derive(Clone, Debug)]
pub(crate) struct Scanned {
    pub path: String,
    pub kind: ItemKind,
    pub size: u64,
    pub mtime: i64,
}

type FolderEntries = Vec<(String, std::path::PathBuf, ItemKind)>;

impl Library {
    /// Lists the visible entries of a folder (one level), unsorted.
    pub(crate) fn read_folder(&self, rel: &str) -> Result<FolderEntries> {
        self.read_folder_checked(rel).map(|(out, _)| out)
    }

    /// Like [`Self::read_folder`], with how many entries couldn't be read (R-14): an entry that errors, a name that
    /// isn't UTF-8, or a type that can't be read. They're left out, and counted.
    pub(crate) fn read_folder_checked(&self, rel: &str) -> Result<(FolderEntries, usize)> {
        let dir = paths::fs_path(self.root(), rel);
        let entries = fs::read_dir(&dir).at(&dir)?.map(|entry| {
            let entry = entry?;
            let ft = entry.file_type()?;
            Ok((entry.file_name(), entry.path(), ft))
        });
        Ok(self.list_entries(rel, &dir, entries))
    }

    /// The listing of `rel` (at `dir`) from its raw entries, and how many couldn't be read.
    pub(crate) fn list_entries(
        &self,
        rel: &str,
        dir: &Path,
        entries: impl Iterator<
            Item = std::io::Result<(std::ffi::OsString, std::path::PathBuf, fs::FileType)>,
        >,
    ) -> (FolderEntries, usize) {
        let mut out = Vec::new();
        let mut stand_ins = Vec::new();
        let mut skipped = 0;
        for entry in entries {
            let Ok((name, path, ft)) = entry else {
                skipped += 1;
                continue;
            };
            let Some(name) = name.to_str().map(nfc) else {
                skipped += 1;
                continue;
            };
            let child = paths::join(rel, &name);
            if let Some(kind) = classify(self, dir, &child, &name, ft) {
                out.push((child, path, kind));
            } else if self.is_cloud_folder()
                && ft.is_file()
                && let Some(target) = crate::cloudfolder::placeholder_target(&name)
            {
                // A file the provider has not brought yet stands for itself.
                let child = paths::join(rel, target);
                if let Some(kind) = classify_absent(self, dir, &child, target) {
                    stand_ins.push((child, path, kind));
                }
            }
        }
        for item in stand_ins {
            if !out.iter().any(|(c, _, _)| *c == item.0) {
                out.push(item);
            }
        }
        (out, skipped)
    }

    fn make_item(&self, rel: &str, abs: &Path, kind: ItemKind) -> Result<LibraryItem> {
        let meta = fs::metadata(abs).at(abs)?;
        let file_name = paths::name(rel).to_owned();
        let mut item = LibraryItem {
            path: rel.to_owned(),
            name: file_name.clone(),
            kind,
            parent: paths::parent(rel).to_owned(),
            modified_ms: mtime_ms(&meta),
            created_ms: created_ms(&meta),
            size: if meta.is_file() { meta.len() } else { 0 },
            child_count: 0,
            notebook_id: None,
            encrypted: false,
            color: None,
            symbol: None,
            cover: None,
            pinned: false,
            locked: false,
            title_hidden: false,
        };
        self.fill_looks(&mut item);
        match kind {
            ItemKind::Note => {
                item.name = note_stem(&file_name).to_owned();
                item.encrypted = crate::vault::is_encrypted_path(&file_name);
            }
            ItemKind::Notebook => {
                let book_path = abs.join(BOOK_FILE);
                if let Ok(book) = fs::read(&book_path)
                    .at(&book_path)
                    .and_then(|b| BookFile::parse(&b, &book_path))
                {
                    item.name = book.title;
                    item.notebook_id = Some(book.id.to_string());
                    if book.created > 0 {
                        item.created_ms = book.created;
                    }
                } else {
                    item.name = file_name
                        .strip_suffix(".ink")
                        .unwrap_or(&file_name)
                        .to_owned();
                    // An encrypted notebook (SYN-23): the id is in the manifest.
                    item.notebook_id = self
                        .tree()
                        .id_at(rel)
                        .and_then(|id| self.tree().entry(id).and_then(|e| e.notebook.clone()));
                }
                item.encrypted = crate::vault::files::has_sealed_book_file(abs);
                item.locked = item
                    .notebook_id
                    .as_deref()
                    .is_some_and(|nb| self.log().vault().is_locked_book(nb));
                item.title_hidden = item
                    .notebook_id
                    .as_deref()
                    .is_some_and(|nb| self.log().vault().hides_title(nb));
                item.size = dir_size(abs);
                let mut newest = 0;
                for entry in fs::read_dir(abs).at(abs)?.filter_map(|e| e.ok()) {
                    let name = entry.file_name();
                    let name = name.to_string_lossy();
                    let name = name
                        .strip_suffix(crate::vault::ENCRYPTED_EXT)
                        .unwrap_or(&name);
                    if (name == BOOK_FILE || name.ends_with(".inkj"))
                        && let Ok(m) = entry.metadata()
                    {
                        newest = newest.max(mtime_ms(&m));
                    }
                }
                if newest > 0 {
                    item.modified_ms = newest;
                }
            }
            ItemKind::Folder => {
                item.child_count = self.read_folder(rel).map(|c| c.len()).unwrap_or(0) as u32;
                if !rel.is_empty()
                    && (self.log().vault().is_set_up() || self.encryption_setting_unreadable())
                {
                    // EN-1: when it can't be told, a folder where encryption may apply shows as encrypted (1042-2).
                    item.encrypted = self
                        .is_encrypted(rel)
                        .unwrap_or_else(|_| self.in_encrypted_folder(rel));
                }
            }
            ItemKind::File | ItemKind::Text => {}
            ItemKind::InkBlock => {}
        }
        Ok(item)
    }

    /// The item at `path`. The root (`""`) is a folder named after the
    /// library.
    pub fn item(&self, path: &str) -> Result<LibraryItem> {
        let rel = paths::normalize(path)?;
        let abs = paths::fs_path(self.root(), &rel);
        if rel.is_empty() {
            let mut item = self.make_item("", &abs, ItemKind::Folder)?;
            item.name = self.name().to_owned();
            return Ok(item);
        }
        let meta =
            fs::symlink_metadata(&abs).map_err(|_| Error::NotFound(format!("item {rel}")))?;
        let dir = abs.parent().unwrap_or(self.root());
        let kind = classify(self, dir, &rel, paths::name(&rel), meta.file_type())
            .ok_or_else(|| Error::NotFound(format!("item {rel}")))?;
        self.make_item(&rel, &abs, kind)
    }

    pub(crate) fn folder_dir(&self, path: &str) -> Result<(String, std::path::PathBuf)> {
        let item = self.item(path)?;
        if item.kind != ItemKind::Folder {
            return Err(Error::InvalidArgument(format!(
                "{} is not a folder",
                item.path
            )));
        }
        let abs = paths::fs_path(self.root(), &item.path);
        Ok((item.path, abs))
    }

    /// The visible items of a folder, sorted, pinned items first (M9).
    /// Hidden entries (names starting with `.`, `.inksteadignore` matches,
    /// symbolic links, PDF and EPUB companions) are left out, and so is a
    /// note's `X.views/` folder while the note is there (AUD-23); it stays
    /// in the tree, so it syncs like any folder.
    pub fn list_folder(&self, path: &str, sort: SortOrder) -> Result<Vec<LibraryItem>> {
        let (rel, _) = self.folder_dir(path)?;
        let mut items = Vec::new();
        for (child, abs, kind) in self.read_folder(&rel)? {
            // Handwriting blocks show as their .svg (M4).
            if kind == ItemKind::InkBlock {
                continue;
            }
            // A note's views (AUD-23) belong to the note while it is there.
            if kind == ItemKind::Folder {
                let parent = paths::parent(&child);
                let owned = crate::ai::views::owners_of(paths::name(&child))
                    .iter()
                    .any(|n| self.tree().id_at(&paths::join(parent, n)).is_some());
                if owned {
                    continue;
                }
            }
            // An entry removed while listing is skipped.
            if let Ok(item) = self.make_item(&child, &abs, kind) {
                items.push(item);
            }
        }
        sort_items(&mut items, sort);
        // Stable, so each group keeps the chosen order.
        items.sort_by_key(|i| !i.pinned);
        Ok(items)
    }

    /// Every visible note, notebook and file in the subtree `rel` (all of
    /// the library for `""`), without descending into notebooks.
    pub(crate) fn walk(&self, rel: &str) -> Result<Vec<Scanned>> {
        self.walk_with(rel, |_, _, kind| kind).map(|(out, _)| out)
    }

    /// Like [`Self::walk`], with the folders that couldn't be read. Recognize incomplete
    /// task sources even after reconciliation has classified them as a folder or file.
    pub(crate) fn walk_checked(&self, rel: &str) -> Result<(Vec<Scanned>, Vec<String>)> {
        let (mut out, unread) = self.walk_with(rel, |path, _, observed| {
            let name = paths::name(path);
            match observed {
                ItemKind::File if crate::tasks::is_todo_file(name) => ItemKind::Text,
                // A provider can bring the directory before any of the notebook's files.
                ItemKind::Folder if name.ends_with(".ink") => ItemKind::Notebook,
                _ => observed,
            }
        })?;
        let tree = self.tree();
        let seen: HashSet<_> = out.iter().map(|entry| entry.path.to_lowercase()).collect();
        for (id, path) in tree.within(rel) {
            let Some(entry) = tree.entry(id) else {
                continue;
            };
            let kind = entry.kind;
            let task_source = matches!(kind, ItemKind::Note | ItemKind::Notebook)
                || (kind == ItemKind::Text && crate::tasks::is_todo_file(paths::name(path)));
            if task_source
                && !seen.contains(&path.to_lowercase())
                && !self.ignore().is_ignored(path, kind == ItemKind::Notebook)
                && !unread.iter().any(|folder| paths::is_within(path, folder))
            {
                let abs = paths::fs_path(self.root(), path);
                // A live manifest entry whose file is unavailable is still a task source.
                if fs::symlink_metadata(&abs).is_err() {
                    out.push(scanned(path, &abs, kind));
                }
            }
        }
        Ok((out, unread))
    }

    fn walk_with(
        &self,
        rel: &str,
        kind_for: impl Fn(&str, &Path, ItemKind) -> ItemKind,
    ) -> Result<(Vec<Scanned>, Vec<String>)> {
        let mut out = Vec::new();
        let mut unread = Vec::new();
        let start = if rel.is_empty() {
            Some(ItemKind::Folder)
        } else {
            let abs = paths::fs_path(self.root(), rel);
            self.item(rel).ok().map(|i| kind_for(rel, &abs, i.kind))
        };
        match start {
            Some(ItemKind::Folder) => {
                self.walk_into_with(rel, &mut out, &mut unread, &|folder| {
                    let (mut entries, skipped) = self.read_folder_checked(folder)?;
                    for (path, abs, kind) in &mut entries {
                        *kind = kind_for(path, abs, *kind);
                    }
                    Ok((entries, skipped))
                })?
            }
            Some(kind) => {
                let abs = paths::fs_path(self.root(), rel);
                out.push(scanned(rel, &abs, kind));
            }
            None => unread.push(rel.to_owned()),
        }
        Ok((out, unread))
    }

    /// Walks the listings from `list` (a test gives one with unreadable entries).
    pub(crate) fn walk_into_with(
        &self,
        rel: &str,
        out: &mut Vec<Scanned>,
        unread: &mut Vec<String>,
        list: &dyn Fn(&str) -> Result<(FolderEntries, usize)>,
    ) -> Result<()> {
        let Ok((children, skipped)) = list(rel) else {
            unread.push(rel.to_owned());
            return Ok(());
        };
        if skipped > 0 {
            // Entries it couldn't read: the folder isn't read in full (R-14).
            unread.push(rel.to_owned());
        }
        for (child, abs, kind) in children {
            if kind == ItemKind::Folder {
                self.walk_into_with(&child, out, unread, list)?;
            } else {
                out.push(scanned(&child, &abs, kind));
            }
        }
        Ok(())
    }

    /// Creates a folder. A taken name gets " (2)", " (3)", ...
    pub fn create_folder(&self, parent: &str, name: &str) -> Result<LibraryItem> {
        let _guard = self.lock_tree();
        let (parent, dir) = self.folder_dir(parent)?;
        let name = unique_name(&dir, &safe_file_stem(name), "")?;
        let abs = dir.join(&name);
        fs::create_dir(&abs).at(&abs)?;
        let rel = paths::join(&parent, &name);
        self.register_new(&rel, ItemKind::Folder, None)?;
        self.notify(ChangeKind::Tree, None);
        self.item(&rel)
    }

    /// Creates a Markdown note `<title>.md` in `parent`, starting with the
    /// line `# <title>`.
    pub fn create_note(&self, parent: &str, title: &str) -> Result<LibraryItem> {
        let _guard = self.lock_tree();
        let (parent, dir) = self.folder_dir(parent)?;
        let title = nfc(title.trim());
        let content = format!("# {title}\n");
        let rel = self.write_new_note(&parent, &dir, &title, content.as_bytes())?;
        self.index_refresh(&[rel.as_str()]);
        self.notify(ChangeKind::Tree, None);
        self.item(&rel)
    }

    /// The new note gets its id before any content is written, including
    /// when its folder already requires encryption.
    fn write_new_note(
        &self,
        parent: &str,
        dir: &Path,
        stem: &str,
        content: &[u8],
    ) -> Result<String> {
        self.write_new_note_with(parent, dir, stem, content, false)
    }

    /// Like [`Library::write_new_note`], encrypting the new note when
    /// `force_encrypt` is true or `parent` is an encrypted folder.
    pub(crate) fn write_new_note_with(
        &self,
        parent: &str,
        dir: &Path,
        stem: &str,
        content: &[u8],
        force_encrypt: bool,
    ) -> Result<String> {
        let log = self.log();
        let encrypt = force_encrypt || self.in_encrypted_folder(parent);
        if encrypt && !log.vault().is_unlocked() {
            return Err(Error::Locked);
        }
        let id = ItemId::generate();
        let doc = crate::doc::note::note_doc_id(&id);
        if encrypt {
            log.vault().add_sealed(id.as_str());
        }
        let suffix = match log.require_document_write(&doc)? {
            crate::crdt::log::Protection::Sealed => {
                crate::vault::marks::mark_sealed(log, &[id.as_str()])?;
                ".md.age"
            }
            _ => ".md",
        };
        let name = unique_name(dir, &safe_file_stem(stem), suffix)?;
        let rel = paths::join(parent, &name);
        let abs = dir.join(name);
        crate::vault::files::write_note(log, &doc, &abs, content)?;
        if self.active_run().is_some() {
            self.stage_import_file(&rel, &abs, blake3::hash(content).as_bytes())?;
        }
        self.register_new_with_id(&rel, ItemKind::Note, &id)?;
        self.adopt_note_file(&id, &rel, true)?;
        self.imported_file(&rel, ItemKind::Note, &id)?;
        Ok(rel)
    }

    /// Creates a notebook (one lined A4 page) in `parent`.
    pub fn create_notebook_in(&self, parent: &str, title: &str) -> Result<LibraryItem> {
        let _guard = self.lock_tree();
        let (parent, dir) = self.folder_dir(parent)?;
        // A notebook in an encrypted folder is encrypted right away, which
        // needs the key and a readable setting.
        let encrypt = self.check_notebook_arrival_locked(&parent)?;
        let title = nfc(title.trim());
        let name = unique_name(
            &dir,
            &safe_file_stem(&title),
            &format!(".{NOTEBOOK_EXTENSION}"),
        )?;
        let rel = paths::join(&parent, &name);
        let notebook = Notebook::create(Arc::clone(self.log()), dir.join(&name), &title)?;
        self.register_new(&rel, ItemKind::Notebook, Some(notebook.id().as_str()))?;
        drop(notebook);
        if encrypt {
            self.seal_arrival_locked(&rel)?;
        }
        self.index_refresh(&[rel.as_str()]);
        self.notify(ChangeKind::Tree, None);
        self.item(&rel)
    }

    /// Renames an item. For a note `new_name` is the name without `.md`, for
    /// a notebook its title (the folder is renamed to match), for a file the
    /// full name (its extension is kept when left out). Links to the item,
    /// and relative links in notes inside it, are updated. Refused when the
    /// name is taken in the folder.
    pub fn rename_item(&self, path: &str, new_name: &str) -> Result<LibraryItem> {
        let _guard = self.lock_tree();
        let item = self.item(path)?;
        if item.path.is_empty() {
            return Err(Error::InvalidArgument(
                "the library root cannot be renamed".into(),
            ));
        }
        let new_name = nfc(new_name.trim());
        let disk_name = match item.kind {
            ItemKind::Note => {
                let stem = note_stem(&new_name);
                let ext = if crate::vault::is_encrypted_path(&item.path) {
                    ".md.age"
                } else {
                    ".md"
                };
                format!("{}{ext}", safe_file_stem(stem))
            }
            ItemKind::Notebook => format!("{}.{NOTEBOOK_EXTENSION}", safe_file_stem(&new_name)),
            ItemKind::Folder => safe_file_stem(&new_name),
            ItemKind::InkBlock => {
                let stem = new_name.strip_suffix(".inkj").unwrap_or(&new_name);
                format!("{}.inkj", safe_file_stem(stem))
            }
            ItemKind::File | ItemKind::Text => {
                let old = paths::name(&item.path);
                let mut name = safe_file_stem(&new_name);
                if let (_, Some(ext)) = paths::split_ext(old)
                    && !name
                        .to_lowercase()
                        .ends_with(&format!(".{}", ext.to_lowercase()))
                {
                    name = format!("{name}.{ext}");
                }
                name
            }
        };
        let parent = item.parent.clone();
        let target = paths::join(&parent, &disk_name);
        if target != item.path {
            let dir = paths::fs_path(self.root(), &parent);
            let taken = fs::read_dir(&dir)
                .at(&dir)?
                .filter_map(|e| e.ok())
                .any(|e| {
                    let n = nfc(&e.file_name().to_string_lossy());
                    n.to_lowercase() == disk_name.to_lowercase() && n != paths::name(&item.path)
                });
            if taken {
                return Err(Error::InvalidArgument(format!(
                    "{disk_name} already exists in this folder"
                )));
            }
            self.relocate(&item, &target, None)?;
            if item.kind == ItemKind::Note {
                self.follow_ink_blocks(&item.path, &target)?;
            }
        }
        if item.kind == ItemKind::Notebook && item.name != new_name {
            let abs = paths::fs_path(self.root(), &target);
            let shared = item
                .notebook_id
                .as_deref()
                .and_then(|id| crate::ids::NotebookId::parse(id).ok())
                .and_then(|id| self.open_notebook_if_live(&id));
            match shared {
                Some(book) => {
                    let book = book.lock().unwrap_or_else(|e| e.into_inner());
                    book.set_title(&new_name);
                    book.save()?;
                }
                None => {
                    let notebook = Notebook::open(Arc::clone(self.log()), abs)?;
                    notebook.set_title(&new_name);
                    notebook.save()?;
                }
            }
            self.index_refresh(&[target.as_str()]);
        }
        self.notify(ChangeKind::Tree, None);
        self.item(&target)
    }

    /// Moves an item into another folder. Refused for the root and for a
    /// folder moved into itself or a folder inside it. A taken name gets
    /// " (2)", " (3)", ... Relative links are updated.
    pub fn move_item(&self, path: &str, new_parent: &str) -> Result<LibraryItem> {
        let _guard = self.lock_tree();
        let item = self.item(path)?;
        if item.path.is_empty() {
            return Err(Error::InvalidArgument(
                "the library root cannot be moved".into(),
            ));
        }
        let (parent, dir) = self.folder_dir(new_parent)?;
        if paths::is_within(&parent, &item.path) {
            return Err(Error::InvalidArgument(format!(
                "{} cannot be moved into itself",
                item.path
            )));
        }
        if parent == item.parent {
            return Ok(item);
        }
        // Into an encrypted folder: encrypted on arrival, which needs the key
        // and, for plain notebooks, a readable setting.
        let seal = self.check_item_arrival_locked(&item, &parent)?;
        let name = paths::name(&item.path);
        let (stem, suffix) = match item.kind {
            ItemKind::Folder => (name.to_owned(), String::new()),
            ItemKind::Notebook => (
                name.strip_suffix(".ink").unwrap_or(name).to_owned(),
                ".ink".to_owned(),
            ),
            _ => match paths::split_ext(name) {
                (stem, Some(ext)) => (stem.to_owned(), format!(".{ext}")),
                (stem, None) => (stem.to_owned(), String::new()),
            },
        };
        let target = paths::join(&parent, &unique_name(&dir, &stem, &suffix)?);
        let parent_id = if parent.is_empty() {
            None
        } else {
            Some(
                self.id_locked(&parent)
                    .ok_or_else(|| Error::NotFound(format!("folder {parent}")))?,
            )
        };
        self.relocate(&item, &target, Some(parent_id))?;
        let target = if seal {
            self.seal_arrival_locked(&target)?
        } else {
            target
        };
        self.notify(ChangeKind::Tree, None);
        self.item(&target)
    }

    /// Moves `item` to the item path `target` on disk and in the manifest
    /// (a new name, and with `parent` a new folder), and brings open notes,
    /// links, the index and the recents along.
    pub(crate) fn relocate(
        &self,
        item: &LibraryItem,
        target: &str,
        parent: Option<Option<ItemId>>,
    ) -> Result<()> {
        let old = item.path.clone();
        let id = self
            .id_locked(&old)
            .ok_or_else(|| Error::NotFound(format!("item {old}")))?;
        let before: Vec<String> = self.walk("")?.into_iter().map(|s| s.path).collect();
        let moved: HashMap<String, String> = before
            .iter()
            .filter_map(|p| paths::rebase(p, &old, target).map(|n| (p.clone(), n)))
            .chain(std::iter::once((old.clone(), target.to_owned())))
            .collect();
        // Unsaved edits of open notes go to disk first, so they move along.
        for (path, note) in self.open_notes_within(&old) {
            if paths::is_within(&path, &old) {
                note.save()?;
            }
        }
        self.move_on_disk(&old, target)?;
        self.manifest
            .set_name(&id, paths::name(target), origin::LOCAL_UI);
        if let Some(parent) = parent {
            self.manifest
                .set_parent(&id, parent.as_ref(), &self.hlc.now(), origin::LOCAL_UI);
        }
        self.commit_manifest()?;
        self.cache.move_items(&old, target)?;
        self.cache.move_files(&old, target)?;
        self.follow_move(&old, target);
        crate::relink::update_links(self, &before, &moved)?;
        self.index_refresh(&[old.as_str(), target]);
        self.rename_recents(&old, target);
        Ok(())
    }

    /// "Add the Welcome notebook again": puts a sample notebook made by
    /// `tools/sample/generate.py` (the `inkstead-sample` JSON the apps
    /// bundle) into `parent` of an open library, with fresh ids and a free
    /// name ("Welcome to Inkstead (2).ink" when the first is taken).
    pub fn add_sample_notebook(&self, parent: &str, sample_json: &str) -> Result<LibraryItem> {
        #[derive(serde::Deserialize)]
        struct Sample {
            format: String,
            folder: String,
            files: std::collections::BTreeMap<String, String>,
        }
        const PLACEHOLDER: &str = "SAMPLEID";
        let sample: Sample = serde_json::from_str(sample_json)
            .map_err(|e| Error::InvalidArgument(format!("not a sample notebook: {e}")))?;
        let stem = sample.folder.strip_suffix(".ink").unwrap_or(&sample.folder);
        if sample.format != "inkstead-sample"
            || stem.is_empty()
            || stem.contains(['/', '\\'])
            || !sample.files.contains_key("book.json")
        {
            return Err(Error::InvalidArgument("not a sample notebook".into()));
        }
        let (parent_path, dir) = self.folder_dir(parent)?;
        let encrypt = self.check_notebook_arrival_locked(&parent_path)?;
        // Sixteen characters of Crockford base 32, as the apps' copies had.
        const DIGITS: &[u8] = b"0123456789ABCDEFGHJKMNPQRSTVWXYZ";
        let id: String = crate::sync::crypto::random::<16>()
            .iter()
            .map(|b| DIGITS[usize::from(*b) % DIGITS.len()] as char)
            .collect();
        let name = crate::util::unique_name(&dir, stem, ".ink")?;
        let target = dir.join(&name);
        let rel = paths::join(&parent_path, &name);
        let book_text = sample.files[BOOK_FILE].replace(PLACEHOLDER, &id);
        let book = BookFile::parse(book_text.as_bytes(), &target.join(BOOK_FILE))?;
        let doc = crate::doc::notebook::book_doc_id(&book.id);
        let log = self.log();
        if encrypt {
            log.vault().add_sealed_book_key(book.id.as_str());
            log.require_document_write(&doc)?;
            crate::vault::marks::mark_sealed(log, &[book.id.as_str()])?;
        }
        let tmp = dir.join(format!(".sample.{id}.inkstead-tmp"));
        let write = || -> Result<()> {
            fs::create_dir_all(&tmp).at(&tmp)?;
            for (file, text) in &sample.files {
                if file.contains(['/', '\\']) || file.starts_with('.') {
                    return Err(Error::InvalidArgument(format!("bad file name {file}")));
                }
                let path = tmp.join(file.replace(PLACEHOLDER, &id));
                let text = text.replace(PLACEHOLDER, &id);
                log.write_document_file(&doc, &path, text.as_bytes())?;
            }
            fs::rename(&tmp, &target).at(&target)
        };
        if let Err(e) = write() {
            let _ = fs::remove_dir_all(&tmp);
            return Err(e);
        }
        self.register_new(&rel, ItemKind::Notebook, Some(book.id.as_str()))?;
        self.item(&rel)
    }

    /// Copies a file into `parent`. `.md`, `.markdown` and `.txt` become
    /// notes (`.md`); other files are copied as they are. A taken name gets
    /// " (2)", " (3)", ...
    pub fn import_file(&self, source_path: &str, parent: &str) -> Result<LibraryItem> {
        self.track_import("file", || self.import_file_inner(source_path, parent))
    }

    fn import_file_inner(&self, source_path: &str, parent: &str) -> Result<LibraryItem> {
        let source = Path::new(source_path);
        let meta = fs::metadata(source).at(source)?;
        if !meta.is_file() {
            return Err(Error::InvalidArgument(format!(
                "{source_path} is not a file"
            )));
        }
        // A large file is copied next to its place before the tree lock is
        // taken, so changes from other devices are not held up behind the
        // copy; under the lock it is only renamed.
        let text_like = |name: &str| {
            let lower = name.to_lowercase();
            [".md", ".markdown", ".txt"]
                .iter()
                .any(|e| lower.ends_with(e))
        };
        let staged = if meta.len() > crate::materialize::LOCKED_COPY_MAX
            && !text_like(&source.file_name().unwrap_or_default().to_string_lossy())
        {
            self.folder_dir(parent).ok().and_then(|(_, dir)| {
                let tmp = dir.join(format!(
                    ".import.{}.inkstead-tmp",
                    crate::util::hex(&crate::sync::crypto::random::<6>())
                ));
                match crate::materialize::copy_hashed(source, &tmp) {
                    Ok(hash) => Some((dir, tmp, hash)),
                    Err(_) => {
                        let _ = fs::remove_file(&tmp);
                        None
                    }
                }
            })
        } else {
            None
        };
        let result = self.import_locked(source, parent, staged.as_ref());
        if let Some((_, tmp, _)) = &staged {
            // Moved into place, or not used.
            let _ = fs::remove_file(tmp);
        }
        result
    }

    fn import_locked(
        &self,
        source: &Path,
        parent: &str,
        staged: Option<&(std::path::PathBuf, std::path::PathBuf, [u8; 32])>,
    ) -> Result<LibraryItem> {
        let _guard = self.lock_tree();
        let (parent, dir) = self.folder_dir(parent)?;
        let file_name = source
            .file_name()
            .map(|n| nfc(&n.to_string_lossy()))
            .unwrap_or_default();
        let (stem, ext) = paths::split_ext(&file_name);
        let ext_lower = ext.map(str::to_lowercase);
        let text_like = matches!(ext_lower.as_deref(), Some("md" | "markdown" | "txt"));
        if let Some((_, tmp, hash)) = staged.filter(|(d, _, _)| *d == dir && !text_like) {
            let suffix = ext.map(|e| format!(".{e}")).unwrap_or_default();
            let name = unique_name(&dir, &safe_file_stem(stem), &suffix)?;
            let abs = dir.join(&name);
            let rel = paths::join(&parent, &name);
            self.stage_import_file(&rel, tmp, hash)?;
            fs::rename(tmp, &abs).at(&abs)?;
            let id = self.register_entry(&rel, ItemKind::File, None)?;
            self.imported_file(&rel, ItemKind::File, &id)?;
            let meta = fs::metadata(&abs).at(&abs)?;
            self.cache.set_file(
                &rel,
                &crate::cache::FileRecord {
                    size: meta.len(),
                    mtime: crate::util::mtime_ms(&meta),
                    hash: *hash,
                    base: None,
                },
            )?;
            self.index_refresh(&[rel.as_str()]);
            self.notify(ChangeKind::Tree, None);
            return self.item(&rel);
        }
        let bytes = fs::read(source).at(source)?;
        let rel = if text_like && std::str::from_utf8(&bytes).is_ok() {
            self.write_new_note(&parent, &dir, stem, &bytes)?
        } else {
            let suffix = ext.map(|ext| format!(".{ext}")).unwrap_or_default();
            let name = unique_name(&dir, &safe_file_stem(stem), &suffix)?;
            let abs = dir.join(&name);
            crate::util::write_atomic(&abs, &bytes)?;
            let rel = paths::join(&parent, &name);
            self.stage_import_file(&rel, &abs, blake3::hash(&bytes).as_bytes())?;
            let id = self.register_new(&rel, ItemKind::File, None)?;
            self.log().wrote_file(&abs, &bytes);
            self.imported_file(&rel, ItemKind::File, &id)?;
            rel
        };
        self.index_refresh(&[rel.as_str()]);
        self.notify(ChangeKind::Tree, None);
        self.item(&rel)
    }
}

/// M6: file names kept as text documents (see [`ItemKind::Text`]).
pub(crate) fn is_text_name(name: &str) -> bool {
    let lower = name.to_lowercase();
    lower.ends_with(".txt") || lower.ends_with(".base")
}

/// M6: a `.txt` that holds binary data (not UTF-8, or with NUL bytes) stays
/// a plain file. Only the start is read.
pub(crate) fn looks_like_text(path: &Path) -> bool {
    use std::io::Read;
    let mut buf = Vec::with_capacity(64 * 1024);
    let Ok(file) = fs::File::open(path) else {
        return true;
    };
    if file.take(64 * 1024).read_to_end(&mut buf).is_err() {
        return true;
    }
    if buf.contains(&0) {
        return false;
    }
    match std::str::from_utf8(&buf) {
        Ok(_) => true,
        // Cut in the middle of a character at the end of the window.
        Err(e) => e.error_len().is_none() && buf.len() == 64 * 1024,
    }
}

impl ItemKind {
    /// M6: true for the kinds whose content is a text document
    /// (`md:<item id>`): notes and text files.
    pub fn is_text_doc(&self) -> bool {
        matches!(self, ItemKind::Note | ItemKind::Text)
    }
}

fn scanned(rel: &str, abs: &Path, kind: ItemKind) -> Scanned {
    let (size, mtime) = if kind == ItemKind::Notebook {
        fs::metadata(abs.join(BOOK_FILE))
            .map(|m| (m.len(), mtime_ms(&m)))
            .unwrap_or((0, 0))
    } else {
        fs::metadata(abs)
            .map(|m| (m.len(), mtime_ms(&m)))
            .unwrap_or((0, 0))
    };
    Scanned {
        path: rel.to_owned(),
        kind,
        size,
        mtime,
    }
}
