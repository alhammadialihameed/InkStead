// SPDX-License-Identifier: GPL-3.0-or-later

//! Rendered formulas and diagrams, cached by key in app-private storage
//! (`<app-data>/libraries/<id>/render/`), never in the library: the cache
//! is not synced and can always be rebuilt. Without an app data folder it
//! lives in memory. Old entries are removed once the folder holds more
//! than [`MAX_ENTRIES`].

use std::collections::HashMap;
use std::fs;
use std::path::PathBuf;
use std::sync::{Mutex, OnceLock};

use super::valid_key;
use crate::error::{Error, Result};
use crate::library::Library;

/// Entries kept per library before the oldest go.
pub const MAX_ENTRIES: usize = 20_000;
/// Largest value stored (a big diagram as SVG).
pub const MAX_VALUE: usize = 8 * 1024 * 1024;

type MemCache = HashMap<String, HashMap<String, String>>;

fn memory() -> &'static Mutex<MemCache> {
    static MEM: OnceLock<Mutex<MemCache>> = OnceLock::new();
    MEM.get_or_init(Mutex::default)
}

impl Library {
    fn render_dir(&self) -> Option<PathBuf> {
        self.data_dir().map(|d| d.join("render"))
    }

    /// A cached render result (KaTeX HTML or Mermaid SVG) by key.
    pub fn render_cache_get(&self, key: &str) -> Option<String> {
        if !valid_key(key) {
            return None;
        }
        match self.render_dir() {
            Some(dir) => fs::read_to_string(dir.join(key)).ok(),
            None => memory()
                .lock()
                .unwrap_or_else(|e| e.into_inner())
                .get(self.id())
                .and_then(|m| m.get(key).cloned()),
        }
    }

    /// Stores a render result under `key` (from `render_key` or a reading
    /// view's `data-key`).
    pub fn render_cache_put(&self, key: &str, value: &str) -> Result<()> {
        if !valid_key(key) {
            return Err(Error::InvalidArgument(format!(
                "{key:?} is not a cache key"
            )));
        }
        if value.len() > MAX_VALUE {
            return Err(Error::InvalidArgument(
                "the render result is too large".into(),
            ));
        }
        match self.render_dir() {
            Some(dir) => {
                fs::create_dir_all(&dir).map_err(|source| Error::Io {
                    path: dir.clone(),
                    source,
                })?;
                crate::util::write_atomic(&dir.join(key), value.as_bytes())?;
                trim(&dir);
            }
            None => {
                let mut mem = memory().lock().unwrap_or_else(|e| e.into_inner());
                let map = mem.entry(self.id().to_owned()).or_default();
                if map.len() >= MAX_ENTRIES {
                    map.clear();
                }
                map.insert(key.to_owned(), value.to_owned());
            }
        }
        Ok(())
    }

    /// Removes every cached render of this library.
    pub fn render_cache_clear(&self) -> Result<()> {
        match self.render_dir() {
            Some(dir) => {
                if dir.is_dir() {
                    fs::remove_dir_all(&dir).map_err(|source| Error::Io { path: dir, source })?;
                }
            }
            None => {
                memory()
                    .lock()
                    .unwrap_or_else(|e| e.into_inner())
                    .remove(self.id());
            }
        }
        Ok(())
    }
}

/// Keeps the folder under [`MAX_ENTRIES`], oldest first. Checked on every
/// hundredth write only.
fn trim(dir: &std::path::Path) {
    static WRITES: std::sync::atomic::AtomicUsize = std::sync::atomic::AtomicUsize::new(0);
    if !WRITES
        .fetch_add(1, std::sync::atomic::Ordering::Relaxed)
        .is_multiple_of(100)
    {
        return;
    }
    let Ok(entries) = fs::read_dir(dir) else {
        return;
    };
    let mut files: Vec<(std::time::SystemTime, PathBuf)> = entries
        .filter_map(|e| e.ok())
        .filter_map(|e| {
            let m = e.metadata().ok()?;
            Some((m.modified().ok()?, e.path()))
        })
        .collect();
    if files.len() <= MAX_ENTRIES {
        return;
    }
    files.sort();
    let extra = files.len() - MAX_ENTRIES;
    for (_, path) in files.into_iter().take(extra) {
        let _ = fs::remove_file(path);
    }
}

#[cfg(test)]
mod tests {
    use crate::library::{Library, OpenOptions};

    #[test]
    fn cache_in_app_data_and_memory() {
        let root = tempfile::tempdir().unwrap();
        let data = tempfile::tempdir().unwrap();
        let lib = Library::open_with(
            root.path(),
            OpenOptions {
                app_data_dir: Some(data.path().to_path_buf()),
                ..OpenOptions::default()
            },
        )
        .unwrap();
        assert_eq!(lib.render_cache_get("m1"), None);
        lib.render_cache_put("m1", "<span>x</span>").unwrap();
        assert_eq!(
            lib.render_cache_get("m1").as_deref(),
            Some("<span>x</span>")
        );
        assert!(lib.render_cache_put("../x", "y").is_err());
        assert!(
            data.path()
                .join("libraries")
                .join(lib.id())
                .join("render/m1")
                .is_file()
        );
        // Nothing in the library folder.
        assert!(!root.path().join(".inkstead/cache").exists());
        lib.render_cache_clear().unwrap();
        assert_eq!(lib.render_cache_get("m1"), None);

        let other = tempfile::tempdir().unwrap();
        let mem = Library::open(other.path()).unwrap();
        mem.render_cache_put("d2", "<svg/>").unwrap();
        assert_eq!(mem.render_cache_get("d2").as_deref(), Some("<svg/>"));
    }
}
