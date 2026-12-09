// SPDX-License-Identifier: GPL-3.0-or-later

//! "Already here" (flow 4): the items of the library with the same bytes as
//! a file that is about to be imported.

use std::fs;
use std::path::Path;

use crate::error::{Error, IoContext, Result};
use crate::library::Library;
use crate::paths;
use crate::text::nfc;
use crate::tree::{ItemKind, LibraryItem};
use crate::util::mtime_ms;

/// The BLAKE3 hash of a file, read in parts.
fn hash_file(path: &Path) -> std::io::Result<[u8; 32]> {
    let mut hasher = blake3::Hasher::new();
    std::io::copy(&mut fs::File::open(path)?, &mut hasher)?;
    Ok(*hasher.finalize().as_bytes())
}

impl Library {
    /// The notes and files with exactly the bytes of `source_path`, also
    /// under another name: first those with its name, then by path. Empty
    /// for an empty file.
    ///
    /// The candidates are the files of its size that the core has recorded,
    /// with the hash they had then. That hash counts while the size and
    /// time of the file are the recorded ones; otherwise the file itself is
    /// read. The records are never changed here: the next scan finds changes
    /// made outside Inkstead by comparing files with them.
    pub fn find_same_file(&self, source_path: &str) -> Result<Vec<LibraryItem>> {
        let source = Path::new(source_path);
        let meta = fs::metadata(source).at(source)?;
        if !meta.is_file() {
            return Err(Error::InvalidArgument(format!(
                "{source_path} is not a file"
            )));
        }
        let size = meta.len();
        if size == 0 {
            return Ok(Vec::new());
        }
        let tree = self.tree();
        // Files inside a notebook and beside a document are no items.
        let mut candidates = self.cache.files_of_size(size)?;
        candidates.retain(|path| {
            tree.id_at(path)
                .and_then(|id| tree.entry(id))
                .is_some_and(|e| matches!(e.kind, ItemKind::Note | ItemKind::File | ItemKind::Text))
        });
        if candidates.is_empty() {
            return Ok(Vec::new());
        }
        let wanted = hash_file(source).at(source)?;
        let name = nfc(&source.file_name().unwrap_or_default().to_string_lossy());
        let name = name.to_lowercase();
        candidates
            .sort_by_cached_key(|path| (paths::name(path).to_lowercase() != name, path.clone()));
        let mut found = Vec::new();
        for path in candidates {
            let abs = paths::fs_path(self.root(), &path);
            // A file that went away meanwhile, or isn't on the device.
            let Ok(meta) = fs::metadata(&abs) else {
                continue;
            };
            if meta.len() != size {
                continue;
            }
            let recorded = self
                .cache
                .file(&path)
                .filter(|r| r.size == size && r.mtime == mtime_ms(&meta))
                .map(|r| r.hash);
            let hash = match recorded {
                Some(hash) => hash,
                None => match hash_file(&abs) {
                    Ok(hash) => hash,
                    Err(_) => continue,
                },
            };
            if hash == wanted
                && let Ok(item) = self.item(&path)
            {
                found.push(item);
            }
        }
        Ok(found)
    }
}

#[cfg(test)]
mod tests {
    use std::time::{Duration, SystemTime};

    use super::*;

    struct Setup {
        dir: tempfile::TempDir,
        outside: tempfile::TempDir,
        lib: Library,
    }

    impl Setup {
        fn new() -> Setup {
            let dir = tempfile::tempdir().unwrap();
            let lib = Library::open(dir.path()).unwrap();
            let outside = tempfile::tempdir().unwrap();
            Setup { dir, outside, lib }
        }

        /// A file outside the library.
        fn file(&self, name: &str, bytes: &[u8]) -> String {
            let path = self.outside.path().join(name);
            fs::write(&path, bytes).unwrap();
            path.to_string_lossy().into_owned()
        }

        fn same_as(&self, source: &str) -> Vec<String> {
            let found = self.lib.find_same_file(source).unwrap();
            found.into_iter().map(|i| i.path).collect()
        }
    }

    /// Replaces a file's bytes and gives it a time.
    fn rewrite(path: &Path, bytes: &[u8], time: SystemTime) {
        fs::write(path, bytes).unwrap();
        let file = fs::File::options().write(true).open(path).unwrap();
        file.set_modified(time).unwrap();
    }

    #[test]
    fn the_same_bytes_are_found_under_any_name() {
        let s = Setup::new();
        s.lib.create_folder("", "Physics").unwrap();
        let first = s.file("Mechanics.pdf", b"%PDF the same bytes");
        s.lib.import_file(&first, "Physics").unwrap();
        let other = s.file("Copy.pdf", b"%PDF the same bytes");
        s.lib.import_file(&other, "").unwrap();
        let note = s.file("Waves.md", b"# Waves\n\nThe same note\n");
        s.lib.import_file(&note, "").unwrap();

        // The one with the same name first, in any case.
        let again = s.file("mechanics.PDF", b"%PDF the same bytes");
        assert_eq!(s.same_as(&again), ["Physics/Mechanics.pdf", "Copy.pdf"]);
        let renamed = s.file("Download (1).pdf", b"%PDF the same bytes");
        assert_eq!(s.same_as(&renamed), ["Copy.pdf", "Physics/Mechanics.pdf"]);
        let same_note = s.file("Other.md", b"# Waves\n\nThe same note\n");
        assert_eq!(s.same_as(&same_note), ["Waves.md"]);

        // The same name, and even the same size, with other bytes.
        let changed = s.file("Copy.pdf", b"%PDF the same bytez");
        assert!(s.same_as(&changed).is_empty());
        let longer = s.file("Copy.pdf", b"%PDF the same bytes and more");
        assert!(s.same_as(&longer).is_empty());

        // What is in the trash is not here, and a moved file is.
        s.lib.trash_item("Copy.pdf").unwrap();
        assert_eq!(s.same_as(&renamed), ["Physics/Mechanics.pdf"]);
        s.lib
            .rename_item("Physics/Mechanics.pdf", "Forces")
            .unwrap();
        assert_eq!(s.same_as(&renamed), ["Physics/Forces.pdf"]);
    }

    #[test]
    fn nothing_is_the_same_as_an_empty_file_or_a_folder() {
        let s = Setup::new();
        let empty = s.file("Empty.pdf", b"");
        s.lib.import_file(&empty, "").unwrap();
        assert!(s.same_as(&empty).is_empty());
        let folder = s.outside.path().to_string_lossy().into_owned();
        assert!(s.lib.find_same_file(&folder).is_err());
        assert!(s.lib.find_same_file(&format!("{folder}/gone.pdf")).is_err());
    }

    /// The recorded hash is used while the file has its recorded size and
    /// time. Otherwise the file is read, and the record stays as it is, so
    /// the next scan still sees the change.
    #[test]
    fn the_recorded_hash_is_used_and_never_changed() {
        let s = Setup::new();
        let bytes = b"%PDF the same bytes";
        let source = s.file("Mechanics.pdf", bytes);
        s.lib.import_file(&source, "").unwrap();
        let here = s.dir.path().join("Mechanics.pdf");
        let time = fs::metadata(&here).unwrap().modified().unwrap();
        let record = s.lib.cache.file("Mechanics.pdf").unwrap();
        assert_eq!(record.hash, *blake3::hash(bytes).as_bytes());

        // Other bytes with the recorded size and time: not read again.
        rewrite(&here, b"%PDF the other byte", time);
        assert_eq!(s.same_as(&source), ["Mechanics.pdf"]);

        // With a later time the file is read.
        let later = time + Duration::from_secs(60);
        rewrite(&here, b"%PDF the other byte", later);
        assert!(s.same_as(&source).is_empty());
        rewrite(&here, bytes, later);
        assert_eq!(s.same_as(&source), ["Mechanics.pdf"]);
        assert_eq!(s.lib.cache.file("Mechanics.pdf").unwrap(), record);
    }
}
