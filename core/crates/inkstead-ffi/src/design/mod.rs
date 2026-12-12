// SPDX-License-Identifier: GPL-3.0-or-later
mod annotated;
mod board;
mod overview;
mod pdf_pages;
mod reading;
mod recordings;
mod tags;

pub use overview::*;
pub use pdf_pages::*;
pub use reading::*;
pub use recordings::*;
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
        lib.calendar_add("calendar.txt".into(), date.clone(), "09:00 Seminar".into())
            .unwrap();
        let visible = lib
            .new_base(String::new(), "Public".into(), String::new())
            .unwrap();
        std::fs::write(dir.path().join("broken.md"), [0xff]).unwrap();
        let before = snapshot(dir.path());
        let preview = || {
            lib.remove_tag_everywhere("parent".into(), false, true)
                .unwrap()
        };
        assert_eq!(preview().matched, 1);
        assert_eq!(lib.day_preview(date.clone()).unwrap().excerpt, "#parent");
        let all = lib.base_sources().unwrap();
        assert_eq!((all.skipped_locked, all.skipped_unreadable), (0, 1));
        assert_eq!(before, snapshot(dir.path()));
        lib.lock_encryption().unwrap();
        let locked = snapshot(dir.path());
        assert_eq!(preview().locked, std::slice::from_ref(&path));
        let day = lib.day_preview(date).unwrap();
        assert!(day.locked && day.note_path.is_none() && day.excerpt.is_empty());
        assert_eq!((day.events, day.agenda.len()), (1, 1));
        let all = lib.base_sources().unwrap();
        assert_eq!((all.skipped_locked, all.skipped_unreadable), (1, 1));
        assert_eq!(all.sources.len(), 1);
        assert_eq!(all.sources[0].source, visible.path);
        assert_eq!(locked, snapshot(dir.path()));
    }
}

#[test]
fn trash_lock_tracks_the_vault_for_single_items_and_mixed_folders() {
    let (_dir, lib) = library();
    let password = "correct horse battery staple".to_owned();
    lib.set_up_encryption(password.clone(), false).unwrap();
    let folder = lib.create_folder(String::new(), "Mixed".into()).unwrap();
    lib.create_note(folder.path.clone(), "Plain".into())
        .unwrap();
    let child = lib
        .create_note(folder.path.clone(), "Protected".into())
        .unwrap();
    lib.encrypt_item(child.path).unwrap();
    let book = lib
        .create_notebook_in(String::new(), "Book".into())
        .unwrap();
    lib.encrypt_item(book.path.clone()).unwrap();
    let note = lib.create_note(String::new(), "Diary".into()).unwrap();
    let sealed = lib.encrypt_item(note.path).unwrap();
    let plain = lib.create_note(String::new(), "Public".into()).unwrap();
    let public_id = lib.trash_item(plain.path).unwrap().id;
    for path in [folder.path, book.path, sealed.path] {
        assert!(!lib.trash_item(path).unwrap().locked);
    }
    let check = |closed| {
        let entries = lib.list_trash().unwrap();
        assert_eq!(entries.len(), 4);
        for entry in entries {
            assert_eq!(entry.locked, closed && entry.id != public_id);
        }
    };
    check(false);
    lib.lock_encryption().unwrap();
    check(true);
    lib.unlock_encryption(password).unwrap();
    check(false);
}
