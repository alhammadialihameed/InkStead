// SPDX-License-Identifier: GPL-3.0-or-later
mod annotated;
mod board;
mod marks;
mod overview;
mod pdf_pages;
mod reading;
mod tags;

pub use marks::*;
pub use overview::*;
pub use pdf_pages::*;
pub use reading::*;
pub use tags::*;

#[cfg(test)]
fn library() -> (tempfile::TempDir, std::sync::Arc<crate::InkLibrary>) {
    let dir = tempfile::tempdir().unwrap();
    let lib = crate::open_library(dir.path().to_string_lossy().into_owned()).unwrap();
    (dir, lib)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::InksteadError;
    use std::{
        collections::BTreeMap,
        path::{Path, PathBuf},
        time::SystemTime,
    };

    fn snapshot(root: &Path) -> BTreeMap<PathBuf, (u64, SystemTime)> {
        let mut files = BTreeMap::new();
        for entry in std::fs::read_dir(root).unwrap() {
            let entry = entry.unwrap();
            let meta = entry.metadata().unwrap();
            files.insert(entry.path(), (meta.len(), meta.modified().unwrap()));
            if meta.is_dir() {
                files.extend(snapshot(&entry.path()))
            }
        }
        files
    }

    #[test]
    fn previews_leave_encrypted_files_and_history_untouched() {
        let (dir, lib) = library();
        lib.set_up_encryption("correct horse battery staple".into(), false)
            .unwrap();
        let date = "2026-02-02".to_string();
        let daily = lib.daily_note(date.clone()).unwrap();
        let note = lib.open_note(daily.path.clone()).unwrap();
        note.set_text("#parent".into());
        note.save().unwrap();
        drop(note);
        let path = lib.encrypt_item(daily.path).unwrap().path;
        let before = snapshot(dir.path());
        let preview = || {
            lib.remove_tag_everywhere("parent".into(), false, true)
                .unwrap()
        };
        assert_eq!(preview().matched, 1);
        assert_eq!(lib.day_preview(date.clone()).unwrap().excerpt, "#parent");
        assert_eq!(
            lib.slide_marks(path.clone(), "#parent".into())
                .unwrap()
                .len(),
            1
        );
        lib.base_sources().unwrap();
        assert_eq!(before, snapshot(dir.path()));
        lib.lock_encryption().unwrap();
        let locked = snapshot(dir.path());
        assert_eq!(preview().locked, std::slice::from_ref(&path));
        assert!(matches!(
            lib.day_preview(date),
            Err(InksteadError::Locked { .. })
        ));
        assert!(matches!(
            lib.slide_marks(path, "".into()),
            Err(InksteadError::Locked { .. })
        ));
        assert!(matches!(
            lib.base_sources(),
            Err(InksteadError::Locked { .. })
        ));
        assert_eq!(locked, snapshot(dir.path()));
    }
}
