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
