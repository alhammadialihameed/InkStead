// SPDX-License-Identifier: GPL-3.0-or-later

//! Files inside an encrypted notebook (SYN-23). Every file in the folder
//! `X.ink/` is kept as `<name>.age`, encrypted to the library's recipient.
//!
//! The core writes notebook files through `util::write_atomic` and
//! `util::write_if_changed`; both come here for a path inside an encrypted
//! notebook. Reads that need the content (the editor, images, recordings,
//! sync) use [`read_file`]. Code that only scans the folder for search,
//! tasks or links reads the plain names, finds nothing, and so leaves an
//! encrypted notebook out.
//!
//! Each open library registers its vault with its root, so these helpers
//! find the keys from a path alone.

use std::fs;
use std::io;
use std::path::{Path, PathBuf};
use std::sync::{Arc, RwLock, Weak};

use super::{ENCRYPTED_EXT, Vault};
use crate::crdt::log::CrdtLog;
use crate::error::{Error, IoContext, Result};

static LIBRARY_LOGS: RwLock<Vec<(PathBuf, Weak<CrdtLog>)>> = RwLock::new(Vec::new());

/// Lets the file helpers find the owning library's log and vault from a path.
pub(crate) fn register(root: &Path, log: &Arc<CrdtLog>) {
    let mut list = LIBRARY_LOGS.write().unwrap_or_else(|e| e.into_inner());
    list.retain(|(r, log)| log.strong_count() > 0 && r != root);
    list.push((root.to_owned(), Arc::downgrade(log)));
}

pub(crate) fn log_for(path: &Path) -> Option<Arc<CrdtLog>> {
    let list = LIBRARY_LOGS.read().unwrap_or_else(|e| e.into_inner());
    list.iter()
        .filter(|(root, _)| path.starts_with(root))
        .max_by_key(|(root, _)| root.as_os_str().len())
        .and_then(|(_, log)| log.upgrade())
}

fn vault_for(path: &Path) -> Option<Arc<Vault>> {
    log_for(path).map(|log| Arc::clone(log.vault()))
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

/// Writes a file of an encrypted notebook as `<path>.age` and removes a
/// plain `<path>` left from before.
pub(crate) fn write_sealed(vault: &Vault, path: &Path, bytes: &[u8]) -> Result<()> {
    let sealed = vault.encrypt_file(bytes)?;
    let target = age_path(path);
    crate::util::write_atomic_raw(&target, &sealed)?;
    remove_if_present(path)
}

/// Like `write_if_changed` for a file of an encrypted notebook: the text
/// on disk is compared after decrypting it, since age output is random.
pub(crate) fn write_sealed_if_changed(vault: &Vault, path: &Path, bytes: &[u8]) -> Result<bool> {
    let target = age_path(path);
    if let Ok(existing) = fs::read(&target)
        && vault
            .decrypt_file(&existing, &target)
            .is_ok_and(|plain| plain == bytes)
        && !path.exists()
    {
        return Ok(false);
    }
    write_sealed(vault, path, bytes)?;
    Ok(true)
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

/// Every file below `dir`, temporary files left out.
pub(crate) fn files_below(dir: &Path) -> Vec<PathBuf> {
    let mut out = Vec::new();
    let mut stack = vec![dir.to_owned()];
    while let Some(d) = stack.pop() {
        let Ok(entries) = fs::read_dir(&d) else {
            continue;
        };
        for e in entries.flatten() {
            let p = e.path();
            if p.is_dir() {
                stack.push(p);
            } else if !e.file_name().to_string_lossy().ends_with(".inkstead-tmp") {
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
        write_sealed(vault, &path, &bytes)?;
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
        crate::util::write_atomic_raw(&plain_path, &plain)?;
        remove_if_present(&path)?;
    }
    Ok(())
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
        crate::util::write_if_changed_raw(&target, &plain)?;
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
                    crate::util::write_atomic_raw(&out, &clear)?;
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
