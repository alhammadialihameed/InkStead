// SPDX-License-Identifier: GPL-3.0-or-later

//! Where backups go: the `Inkstead` folder on a WebDAV server, or a folder
//! on the device (the app's iCloud Drive folder, a folder the person
//! picked in Files or a provider's folder). Both hold the same files with
//! the same names, so making, pruning and restoring backups is one code
//! path.

use std::fs;
use std::io::Write as _;
use std::path::{Component, Path, PathBuf};

use super::BACKUP_FOLDER;
use super::webdav::{Dav, already_there};
use crate::error::{Error, IoContext, Result};

pub(crate) enum Place {
    /// The server's `Inkstead` folder.
    Dav(Dav),
    /// The folder itself: backups sit right in it.
    Dir(PathBuf),
}

impl Place {
    /// A folder on the device, which must not be empty.
    pub(crate) fn dir(folder: &str) -> Result<Place> {
        let folder = folder.trim();
        if folder.is_empty() {
            return Err(Error::InvalidArgument("no backup folder is chosen".into()));
        }
        Ok(Place::Dir(PathBuf::from(folder)))
    }

    fn dav_path(name: &str) -> String {
        format!("{BACKUP_FOLDER}/{name}")
    }

    fn file(dir: &Path, name: &str) -> Result<PathBuf> {
        let rel = Path::new(name);
        if name.is_empty() || !rel.components().all(|c| matches!(c, Component::Normal(_))) {
            return Err(Error::InvalidArgument(format!("not a backup: {name}")));
        }
        Ok(dir.join(rel))
    }

    /// Makes the folder when it isn't there.
    pub(crate) async fn prepare(&self) -> Result<()> {
        match self {
            Place::Dav(dav) => dav.mkcol(BACKUP_FOLDER).await,
            Place::Dir(dir) => fs::create_dir_all(dir).map_err(|e| unreachable_folder(dir, &e)),
        }
    }

    /// The files in the folder, by name and size.
    pub(crate) async fn list(&self) -> Result<Vec<(String, u64)>> {
        match self {
            Place::Dav(dav) => Ok(dav
                .list(BACKUP_FOLDER)
                .await?
                .unwrap_or_default()
                .into_iter()
                .filter(|e| !e.is_folder)
                .map(|e| (e.name, e.size))
                .collect()),
            Place::Dir(dir) => {
                let entries = match fs::read_dir(dir) {
                    Ok(entries) => entries,
                    Err(e) if e.kind() == std::io::ErrorKind::NotFound => return Ok(Vec::new()),
                    Err(e) => return Err(unreachable_folder(dir, &e)),
                };
                Ok(entries
                    .flatten()
                    .filter_map(|e| {
                        let meta = e.metadata().ok()?;
                        if !meta.is_file() {
                            return None;
                        }
                        Some((e.file_name().to_str()?.to_owned(), meta.len()))
                    })
                    .collect())
            }
        }
    }

    pub(crate) async fn get(&self, name: &str) -> Result<Option<Vec<u8>>> {
        match self {
            Place::Dav(dav) => dav.get(&Self::dav_path(name)).await,
            Place::Dir(dir) => {
                let path = Self::file(dir, name)?;
                match fs::read(&path) {
                    Ok(bytes) => Ok(Some(bytes)),
                    Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(None),
                    Err(e) => Err(e).at(&path),
                }
            }
        }
    }

    /// Copies the file `name` to `dest`; false when it isn't there.
    pub(crate) async fn get_to_file(&self, name: &str, dest: &Path) -> Result<bool> {
        match self {
            Place::Dav(dav) => dav.get_to_file(&Self::dav_path(name), dest).await,
            Place::Dir(dir) => {
                let path = Self::file(dir, name)?;
                if !path.is_file() {
                    return Ok(false);
                }
                fs::copy(&path, dest).at(&path)?;
                Ok(true)
            }
        }
    }

    /// Writes `bytes` as the new file `name`; a file by that name is never
    /// replaced (the write is refused).
    pub(crate) async fn put(&self, name: &str, bytes: Vec<u8>) -> Result<()> {
        match self {
            Place::Dav(dav) => dav.put_new(&Self::dav_path(name), bytes).await,
            Place::Dir(dir) => {
                let dest = Self::file(dir, name)?;
                let (part, mut out) = new_part(dir, name)?;
                let result = out
                    .write_all(&bytes)
                    .and_then(|_| out.sync_all())
                    .map_err(|e| full_or(&part, e))
                    .and_then(|_| place_new(&part, &dest));
                drop(out);
                // Only this run's own part file.
                let _ = fs::remove_file(&part);
                result
            }
        }
    }

    /// Copies the local file `src` in as the new file `name`; a file by
    /// that name is never replaced (the copy is refused). In a folder the
    /// copy is written under a hidden name first, so a cloud provider never
    /// uploads half a backup.
    pub(crate) async fn put_file(&self, name: &str, src: &Path) -> Result<()> {
        match self {
            Place::Dav(dav) => dav.put_file(&Self::dav_path(name), src).await,
            Place::Dir(dir) => {
                let dest = Self::file(dir, name)?;
                let (part, mut out) = new_part(dir, name)?;
                let result = fs::File::open(src)
                    .and_then(|mut input| std::io::copy(&mut input, &mut out))
                    .and_then(|_| out.sync_all())
                    .map_err(|e| full_or(&part, e))
                    .and_then(|_| place_new(&part, &dest));
                drop(out);
                // Only this run's own part file.
                let _ = fs::remove_file(&part);
                result
            }
        }
    }

    pub(crate) async fn delete(&self, name: &str) -> Result<()> {
        match self {
            Place::Dav(dav) => dav.delete(&Self::dav_path(name)).await,
            Place::Dir(dir) => {
                let path = Self::file(dir, name)?;
                match fs::remove_file(&path) {
                    Ok(()) => Ok(()),
                    Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(()),
                    Err(e) => Err(e).at(&path),
                }
            }
        }
    }
}

/// A new hidden part file for `name`, with a suffix of this run's own, so
/// two backups writing the same name at once never share one.
fn new_part(dir: &Path, name: &str) -> Result<(PathBuf, fs::File)> {
    let suffix = crate::util::hex(&crate::sync::crypto::random::<8>());
    let part = dir.join(format!(".{name}.{suffix}.part"));
    let out = fs::OpenOptions::new()
        .write(true)
        .create_new(true)
        .open(&part)
        .map_err(|e| full_or(&part, e))?;
    Ok((part, out))
}

/// Gives the finished hidden copy `part` the name `dest`, only when
/// nothing is called `dest` yet. A hard link does that in one step; where
/// a folder takes no hard links, the copy goes into a file that must be
/// new. The caller removes `part` afterwards.
fn place_new(part: &Path, dest: &Path) -> Result<()> {
    match fs::hard_link(part, dest) {
        Ok(()) => return Ok(()),
        Err(e) if e.kind() == std::io::ErrorKind::AlreadyExists => return Err(already_there()),
        Err(_) => {}
    }
    let mut out = match fs::OpenOptions::new()
        .write(true)
        .create_new(true)
        .open(dest)
    {
        Ok(f) => f,
        Err(e) if e.kind() == std::io::ErrorKind::AlreadyExists => return Err(already_there()),
        Err(e) => return Err(e).at(dest),
    };
    let copied = fs::File::open(part)
        .and_then(|mut src| std::io::copy(&mut src, &mut out))
        .and_then(|_| out.sync_all());
    if let Err(e) = copied {
        // Only the file this call just made, so no half backup keeps a
        // backup's name.
        drop(out);
        let _ = fs::remove_file(dest);
        return Err(full_or(dest, e));
    }
    Ok(())
}

fn unreachable_folder(dir: &Path, e: &std::io::Error) -> Error {
    Error::Sync(format!(
        "The backup folder can't be reached ({}: {e}).",
        dir.display()
    ))
}

fn full_or(path: &Path, e: std::io::Error) -> Error {
    if e.raw_os_error() == Some(28) {
        Error::Sync("The backup folder is full.".into())
    } else {
        Error::Io {
            path: path.to_owned(),
            source: e,
        }
    }
}
