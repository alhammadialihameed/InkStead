// SPDX-License-Identifier: GPL-3.0-or-later

//! Protection at the point where a library file is written or placed.
//!
//! The registered library and the destination identify the document. For
//! notebook content, the decision covers the book and any owning page. Sealed
//! files use the existing age representation. Internal state, private working
//! copies and proven folder conversions have their own formats and callers.

use std::fs;
use std::io;
use std::path::{Path, PathBuf};
use std::sync::{Arc, RwLock, Weak};

use super::{ENCRYPTED_EXT, Vault};
use crate::crdt::log::{CrdtLog, Protection};
use crate::doc::notebook::{BOOK_FILE, NOTEBOOK_EXTENSION, book_doc_id};
use crate::error::{Error, IoContext, Result};

static LIBRARY_LOGS: RwLock<Vec<(PathBuf, Weak<CrdtLog>)>> = RwLock::new(Vec::new());

/// Lets the file helpers find the owning library's log and vault from a path.
pub(crate) fn register(root: &Path, log: &Arc<CrdtLog>) {
    let mut list = LIBRARY_LOGS.write().unwrap_or_else(|e| e.into_inner());
    list.retain(|(r, log)| log.strong_count() > 0 && r != root);
    list.push((root.to_owned(), Arc::downgrade(log)));
}

fn library_for(path: &Path) -> Option<(PathBuf, Arc<CrdtLog>)> {
    let list = LIBRARY_LOGS.read().unwrap_or_else(|e| e.into_inner());
    list.iter()
        .filter(|(root, _)| path.starts_with(root))
        .filter_map(|(root, log)| Some((root, log.upgrade()?)))
        .max_by_key(|(root, _)| root.as_os_str().len())
        .map(|(root, log)| (root.clone(), log))
}

/// Internal state has its own formats and protection rules. Trashed notebook
/// folders are content even though they are below the internal directory.
fn internal_path(path: &Path, root: &Path) -> bool {
    path.strip_prefix(root).is_ok_and(|rel| {
        rel.starts_with(crate::library::INKSTEAD_DIR)
            && !rel
                .starts_with(Path::new(crate::library::INKSTEAD_DIR).join(crate::trash::TRASH_DIR))
    })
}

fn notebook_dir<'a>(path: &'a Path, root: &Path) -> Option<&'a Path> {
    path.ancestors()
        .skip(1)
        .take_while(|dir| *dir != root)
        .find(|dir| dir.extension().is_some_and(|ext| ext == NOTEBOOK_EXTENSION))
}

fn book_owner(vault: &Vault, dir: &Path) -> Option<String> {
    let file = dir.join(BOOK_FILE);
    // A replacement may have a different id from the last tree's entry.
    fs::read(&file)
        .ok()
        .and_then(|bytes| crate::book::BookFile::parse(&bytes, &file).ok())
        .map(|book| book_doc_id(&book.id))
        .or_else(|| vault.file_owner(dir))
}

fn page_owner(path: &Path, dir: &Path) -> Option<String> {
    let (stem, extension) = path.strip_prefix(dir).ok()?.to_str()?.split_once('.')?;
    if !matches!(extension, "inkj" | "svg" | "text.json") {
        return None;
    }
    let id = crate::PageId::parse(stem).ok()?;
    Some(crate::doc::page::page_doc_id(&id))
}

/// Resolves the destination before a byte is written. Pages are checked with
/// their enclosing book, including during creation and relocation.
fn with_destination<T>(
    path: &Path,
    document: Option<(&CrdtLog, &str)>,
    write: impl FnOnce(Option<&Vault>, Protection, bool) -> Result<T>,
) -> Result<T> {
    let library = library_for(path);
    let Some(log) = document
        .map(|(log, _)| log)
        .or_else(|| library.as_ref().map(|(_, log)| log.as_ref()))
    else {
        return write(None, Protection::Plain, false);
    };
    let root = library.as_ref().map_or_else(
        || {
            log.root()
                .parent()
                .and_then(Path::parent)
                .unwrap_or(log.root())
        },
        |(root, _)| root.as_path(),
    );
    let vault = log.vault();
    let dir = (!internal_path(path, root))
        .then(|| notebook_dir(path, root))
        .flatten();
    let supplied = document.map(|(_, doc)| doc);
    let owner = if let Some(dir) = dir {
        let book = book_owner(vault, dir)
            .or_else(|| {
                supplied
                    .filter(|doc| doc.starts_with("book:"))
                    .map(str::to_owned)
            })
            .or_else(|| supplied.and_then(|doc| vault.notebook_of_page(doc)));
        if library.is_some() && book.is_none() {
            return Err(Error::Locked);
        }
        book
    } else {
        vault.file_owner(path)
    };
    let page = dir.and_then(|dir| page_owner(path, dir));
    let docs: Vec<_> = supplied
        .into_iter()
        .chain(owner.as_deref())
        .chain(page.as_deref())
        .collect();
    if docs.is_empty() {
        return write(Some(vault), Protection::Plain, false);
    }
    log.with_file_protection(&docs, |protection| {
        let protection = match protection {
            Protection::Plain if dir.is_some_and(sealed_book_on_disk) => {
                // A sealed book file may arrive before its settings and marks.
                // Keep its siblings held until there is a decision or a proven opening.
                return Err(Error::Locked);
            }
            Protection::Pending => return Err(Error::Locked),
            Protection::Sealed
                if !vault.is_set_up() || (document.is_some() && !vault.is_unlocked()) =>
            {
                return Err(Error::Locked);
            }
            protection => protection,
        };
        let result = write(Some(vault), protection, dir.is_some())?;
        if protection == Protection::Sealed
            && let Some(dir) = dir
        {
            vault.add_sealed_dir(dir);
        }
        Ok(result)
    })
}

fn write_content(
    vault: Option<&Vault>,
    protection: Protection,
    path: &Path,
    bytes: &[u8],
    private: bool,
) -> Result<bool> {
    match protection {
        Protection::Plain => persist(path, bytes, private),
        Protection::Sealed => {
            write_sealed_if_changed(vault.ok_or(Error::Locked)?, path, bytes, private)
        }
        Protection::Pending => Err(Error::Locked),
    }
}

pub(crate) fn write(path: &Path, bytes: &[u8], private: bool) -> Result<bool> {
    with_destination(path, None, |vault, protection, in_notebook| {
        // Encrypted Markdown already has its final extension. Its existing
        // ciphertext writers use that format while note saves supply clear text.
        if !in_notebook && vault.is_some() && super::is_encrypted_path(&path.to_string_lossy()) {
            if !super::looks_like_age(bytes) {
                return Err(Error::Locked);
            }
            return persist(path, bytes, private);
        }
        // A live Markdown note changes its path through the manifest.
        if protection == Protection::Sealed && !in_notebook {
            return Err(Error::Locked);
        }
        write_content(vault, protection, path, bytes, private)
    })
}

pub(crate) fn write_document(
    log: &CrdtLog,
    doc: &str,
    path: &Path,
    bytes: &[u8],
) -> Result<(Protection, bool)> {
    with_destination(path, Some((log, doc)), |vault, protection, _| {
        let changed = write_content(vault, protection, path, bytes, false)?;
        Ok((protection, changed))
    })
}

/// Writes a Markdown note using its existing manifest path.
pub(crate) fn write_note(
    log: &CrdtLog,
    doc: &str,
    path: &Path,
    bytes: &[u8],
) -> Result<Option<Vec<u8>>> {
    with_destination(path, Some((log, doc)), |vault, protection, in_notebook| {
        if in_notebook {
            write_content(vault, protection, path, bytes, false)?;
            return Ok(None);
        }
        if super::is_encrypted_path(&path.to_string_lossy()) {
            let vault = vault.ok_or(Error::Locked)?;
            if let Ok(existing) = fs::read(path)
                && vault
                    .decrypt_file(&existing, path)
                    .is_ok_and(|plain| plain == bytes)
            {
                return Ok(None);
            }
            let sealed = vault.encrypt_file(bytes)?;
            persist(path, &sealed, false)?;
            return Ok(Some(sealed));
        }
        if protection != Protection::Plain {
            // The manifest owns the transition from .md to .md.age.
            return Err(Error::Locked);
        }
        persist(path, bytes, false)?;
        Ok(Some(bytes.to_vec()))
    })
}

/// Publishes an existing recording or restores it from the trash. The
/// source is retained until the caller can commit the recording metadata.
pub(crate) fn copy_document_file(
    log: &CrdtLog,
    doc: &str,
    source: &Path,
    path: &Path,
) -> Result<PathBuf> {
    place_document_file(log, doc, source, path, false)
}

pub(crate) fn move_document_file(
    log: &CrdtLog,
    doc: &str,
    source: &Path,
    path: &Path,
) -> Result<()> {
    place_document_file(log, doc, source, path, true).map(drop)
}

fn place_document_file(
    log: &CrdtLog,
    doc: &str,
    source: &Path,
    path: &Path,
    remove_source: bool,
) -> Result<PathBuf> {
    with_destination(path, Some((log, doc)), |vault, protection, _| {
        let encrypted = source
            .as_os_str()
            .to_string_lossy()
            .ends_with(ENCRYPTED_EXT);
        if protection == Protection::Plain && !encrypted {
            if remove_source {
                match fs::rename(source, path) {
                    Ok(()) => return Ok(path.to_owned()),
                    Err(error) if error.kind() == io::ErrorKind::CrossesDevices => {}
                    Err(error) => return Err(error).at(path),
                }
            }
            let mut input = fs::File::open(source).at(source)?;
            commit(path, false, |output| io::copy(&mut input, output).map(drop))?;
            if remove_source {
                remove_if_present(source)?;
            }
            return Ok(path.to_owned());
        }
        let bytes = fs::read(source).at(source)?;
        let bytes = if encrypted {
            vault.ok_or(Error::Locked)?.decrypt_file(&bytes, source)?
        } else {
            bytes
        };
        write_content(vault, protection, path, &bytes, false)?;
        if remove_source {
            remove_if_present(source)?;
        }
        Ok(if protection == Protection::Sealed {
            age_path(path)
        } else {
            path.to_owned()
        })
    })
}

/// Used by explicitly formatted internal state and by private work outside a library.
pub(crate) fn write_unmanaged(path: &Path, bytes: &[u8]) -> Result<()> {
    if let Some((root, _)) = library_for(path)
        && (!internal_path(path, &root) || notebook_dir(path, &root).is_some())
    {
        return Err(Error::Locked);
    }
    persist(path, bytes, false).map(drop)
}

fn vault_for(path: &Path) -> Option<Arc<Vault>> {
    library_for(path).map(|(_, log)| Arc::clone(log.vault()))
}

/// The vault of the library `path` is in, when `path` lies inside an
/// encrypted notebook.
pub(crate) fn sealed_for(path: &Path) -> Option<Arc<Vault>> {
    vault_for(path).filter(|v| v.in_sealed_dir(path))
}

/// `path` with `.age` added.
pub(crate) fn age_path(path: &Path) -> PathBuf {
    let mut name = path.as_os_str().to_owned();
    name.push(ENCRYPTED_EXT);
    PathBuf::from(name)
}

fn remove_if_present(path: &Path) -> Result<()> {
    match fs::remove_file(path) {
        Ok(()) => Ok(()),
        Err(e) if e.kind() == io::ErrorKind::NotFound => Ok(()),
        Err(e) => Err(e).at(path),
    }
}

/// Writes the encrypted form before removing a former plain copy.
fn write_sealed(vault: &Vault, path: &Path, bytes: &[u8], private: bool) -> Result<()> {
    let sealed = vault.encrypt_file(bytes)?;
    persist(&age_path(path), &sealed, private)?;
    remove_if_present(path)
}

fn write_sealed_if_changed(
    vault: &Vault,
    path: &Path,
    bytes: &[u8],
    private: bool,
) -> Result<bool> {
    let target = age_path(path);
    if let Ok(existing) = fs::read(&target)
        && vault
            .decrypt_file(&existing, &target)
            .is_ok_and(|plain| plain == bytes)
        && !path.exists()
    {
        return Ok(false);
    }
    write_sealed(vault, path, bytes, private)?;
    Ok(true)
}

fn persist(path: &Path, bytes: &[u8], private: bool) -> Result<bool> {
    if fs::metadata(path).is_ok_and(|m| m.is_file() && m.len() == bytes.len() as u64)
        && fs::read(path).is_ok_and(|existing| existing == bytes)
    {
        return Ok(false);
    }
    use std::io::Write;

    commit(path, private, |file| file.write_all(bytes)).map(|()| true)
}

fn commit(
    path: &Path,
    private: bool,
    fill: impl FnOnce(&mut fs::File) -> io::Result<()>,
) -> Result<()> {
    let dir = path.parent().unwrap_or(Path::new("."));
    let name = path
        .file_name()
        .map(|n| n.to_string_lossy().into_owned())
        .unwrap_or_default();
    // A name of its own for each write: two writers of one file at once
    // (two threads, two processes) never share, and so never mix or lose,
    // a temporary file.
    static NEXT: std::sync::atomic::AtomicU64 = std::sync::atomic::AtomicU64::new(0);
    let n = NEXT.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
    let tmp = dir.join(format!(".{name}.{}-{n}.inkstead-tmp", std::process::id()));
    let written = (|| {
        let mut options = fs::OpenOptions::new();
        options.write(true).create_new(true);
        #[cfg(unix)]
        if private {
            use std::os::unix::fs::OpenOptionsExt;
            options.mode(0o600);
        }
        #[cfg(not(unix))]
        let _ = private;
        let mut file = options.open(&tmp).at(&tmp)?;
        fill(&mut file).at(&tmp)?;
        file.sync_all().at(&tmp)?;
        drop(file);
        fs::rename(&tmp, path).at(path)
    })();
    if written.is_err() {
        let _ = fs::remove_file(&tmp);
    }
    written
}

/// Reads a file, decrypting `<path>.age` when only that is there. Reading
/// an encrypted file while the library is locked fails with `Locked`.
pub(crate) fn read_file(path: &Path) -> Result<Vec<u8>> {
    match fs::read(path) {
        Ok(bytes) => return Ok(bytes),
        Err(e) if e.kind() != io::ErrorKind::NotFound => return Err(e).at(path),
        Err(_) => {}
    }
    let sealed_path = age_path(path);
    let bytes = match fs::read(&sealed_path) {
        Ok(b) => b,
        Err(_) => {
            return Err(Error::Io {
                path: path.to_owned(),
                source: io::Error::from(io::ErrorKind::NotFound),
            });
        }
    };
    let vault = vault_for(path).ok_or(Error::Locked)?;
    vault.decrypt_file(&bytes, &sealed_path)
}

/// [`std::fs::read`] that also reads `<path>.age`, decrypted. A file that
/// can't be opened (locked, damaged) gives an error of kind `Other`.
pub(crate) fn read(path: &Path) -> io::Result<Vec<u8>> {
    match fs::read(path) {
        Err(e) if e.kind() == io::ErrorKind::NotFound && age_path(path).is_file() => {
            read_file(path).map_err(|e| io::Error::other(e.to_string()))
        }
        other => other,
    }
}

/// [`std::fs::read_to_string`] that also reads `<path>.age`.
pub(crate) fn read_to_string(path: &Path) -> io::Result<String> {
    let bytes = read(path)?;
    String::from_utf8(bytes).map_err(|e| io::Error::new(io::ErrorKind::InvalidData, e))
}

/// True when `path` or `<path>.age` is a file.
pub(crate) fn file_exists(path: &Path) -> bool {
    path.is_file() || age_path(path).is_file()
}

/// Removes `path` and `<path>.age`.
pub(crate) fn remove_file(path: &Path) -> Result<()> {
    remove_if_present(path)?;
    remove_if_present(&age_path(path))
}

/// Every file below `dir` except temporary files and cloud stand-ins.
pub(crate) fn files_below(dir: &Path) -> Vec<PathBuf> {
    let mut out = Vec::new();
    let mut stack = vec![dir.to_owned()];
    while let Some(d) = stack.pop() {
        let Ok(entries) = fs::read_dir(&d) else {
            continue;
        };
        for e in entries.flatten() {
            let name = e.file_name();
            let name = name.to_string_lossy();
            if name.ends_with(".inkstead-tmp") || crate::cloudfolder::is_placeholder_name(&name) {
                continue;
            }
            let p = e.path();
            if p.is_dir() {
                stack.push(p);
            } else {
                out.push(p);
            }
        }
    }
    out.sort();
    out
}

/// Encrypts every plain file in a notebook folder. Needs only the
/// recipient.
pub(crate) fn seal_folder(vault: &Vault, dir: &Path) -> Result<bool> {
    let mut changed = false;
    for path in plain_files_below(dir) {
        let bytes = fs::read(&path).at(&path)?;
        write_sealed(vault, &path, &bytes, false)?;
        changed = true;
    }
    Ok(changed)
}

pub(crate) fn plain_files_below(dir: &Path) -> impl Iterator<Item = PathBuf> {
    files_below(dir)
        .into_iter()
        .filter(|path| !path.to_string_lossy().ends_with(ENCRYPTED_EXT))
}

/// Decrypts every `.age` file in a notebook folder. Needs the keys.
pub(crate) fn open_folder(vault: &Vault, dir: &Path) -> Result<()> {
    for path in files_below(dir) {
        let Some(plain_name) = path.to_str().and_then(|p| p.strip_suffix(ENCRYPTED_EXT)) else {
            continue;
        };
        let plain_path = PathBuf::from(plain_name);
        let bytes = fs::read(&path).at(&path)?;
        let plain = vault.decrypt_file(&bytes, &path)?;
        persist(&plain_path, &plain, false)?;
        remove_if_present(&path)?;
    }
    Ok(())
}

pub(super) fn sealed_book_on_disk(dir: &Path) -> bool {
    has_sealed_book_file(dir)
        || dir
            .join(format!(".{BOOK_FILE}{ENCRYPTED_EXT}.icloud"))
            .is_file()
}

/// Whether the book file is encrypted. Other files may still need sealing.
pub(crate) fn has_sealed_book_file(dir: &Path) -> bool {
    age_path(&dir.join(crate::doc::notebook::BOOK_FILE)).is_file()
}

impl Vault {
    /// A decrypted copy of `path` (whose file is `<path>.age`) in the
    /// app's private storage, for the apps to show or play. The copies are
    /// removed when the library locks.
    pub(crate) fn mirror(&self, path: &Path) -> Result<PathBuf> {
        let root = self.mirror_root().ok_or(Error::Locked)?;
        let key = blake3::hash(path.as_os_str().as_encoded_bytes());
        let dir = root.join(&key.to_hex()[..16]);
        let name = path.file_name().unwrap_or_default();
        let target = dir.join(name);
        let sealed_path = age_path(path);
        let bytes = fs::read(&sealed_path).at(&sealed_path)?;
        let plain = self.decrypt_file(&bytes, &sealed_path)?;
        fs::create_dir_all(&dir).at(&dir)?;
        persist(&target, &plain, false)?;
        Ok(target)
    }

    /// Where [`Self::mirror_dir`] mirrors `dir`, without making or filling it.
    pub(crate) fn mirror_path(&self, dir: &Path) -> Option<PathBuf> {
        let root = self.mirror_root()?;
        let key = blake3::hash(dir.as_os_str().as_encoded_bytes());
        Some(root.join(&key.to_hex()[..16]))
    }

    /// A folder in the app's private storage that mirrors `dir` decrypted:
    /// for recordings, which the apps read and write by folder.
    pub(crate) fn mirror_dir(&self, dir: &Path) -> Result<PathBuf> {
        let target = self.mirror_path(dir).ok_or(Error::Locked)?;
        fs::create_dir_all(&target).at(&target)?;
        if let Ok(entries) = fs::read_dir(dir) {
            for e in entries.flatten() {
                let p = e.path();
                let Some(plain) = p.to_str().and_then(|s| s.strip_suffix(ENCRYPTED_EXT)) else {
                    continue;
                };
                let plain = Path::new(plain);
                let out = target.join(plain.file_name().unwrap_or_default());
                if !out.exists() {
                    let bytes = fs::read(&p).at(&p)?;
                    let clear = self.decrypt_file(&bytes, &p)?;
                    persist(&out, &clear, false)?;
                }
            }
        }
        Ok(target)
    }

    /// Removes every decrypted copy, but not a recording into an encrypted
    /// notebook that never stopped (its chunks and journal, left by a crash
    /// or a lock): `repair_recordings` saves it, encrypted, once unlocked.
    pub(crate) fn clear_mirror(&self) {
        let Some(root) = self.mirror_root() else {
            return;
        };
        let Ok(dirs) = fs::read_dir(&root) else {
            return;
        };
        for dir in dirs.flatten() {
            let path = dir.path();
            if !path.is_dir() {
                let _ = fs::remove_file(&path);
                continue;
            }
            let mut kept = false;
            for file in fs::read_dir(&path).into_iter().flatten().flatten() {
                let name = file.file_name().to_string_lossy().into_owned();
                if name.ends_with(".aac.part") || name.ends_with(".part.json") {
                    kept = true;
                } else {
                    let _ = fs::remove_file(file.path());
                }
            }
            if !kept {
                let _ = fs::remove_dir_all(&path);
            }
        }
        let _ = fs::remove_dir(&root);
    }
}
