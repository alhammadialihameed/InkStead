// SPDX-License-Identifier: GPL-3.0-or-later

use super::*;
use crate::OpenOptions;

const PASSWORD: &str = "correct horse battery staple";

struct Device {
    _dir: tempfile::TempDir,
    _data: tempfile::TempDir,
    lib: Library,
}

fn device() -> Device {
    let dir = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let lib = Library::open_with(
        dir.path(),
        OpenOptions {
            device_id: None,
            app_data_dir: Some(data.path().to_owned()),
            ..Default::default()
        },
    )
    .unwrap();
    Device {
        _dir: dir,
        _data: data,
        lib,
    }
}

fn note(lib: &Library, parent: &str, title: &str, text: &str) -> String {
    let item = lib.create_note(parent, title).unwrap();
    let n = lib.open_note(&item.path).unwrap();
    n.set_text(text);
    n.save().unwrap();
    item.path
}

fn titles(lib: &Library) -> Vec<String> {
    lib.system_search_items()
        .unwrap()
        .into_iter()
        .map(|i| i.title)
        .collect()
}

#[test]
fn ids_name_the_library_and_the_path() {
    let id = system_search_id("lib-1", "Biology/Cells.md");
    assert_eq!(id, "lib-1:Biology/Cells.md");
    assert_eq!(
        system_search_path(&id, "lib-1").as_deref(),
        Some("Biology/Cells.md")
    );
    assert_eq!(system_search_path(&id, "lib-2"), None);
    assert_eq!(system_search_path("lib-1:", "lib-1"), None);
}

#[test]
fn titles_of_notes_and_notebooks_and_nothing_else() {
    let d = device();
    let lib = &d.lib;
    lib.create_folder("", "Biology").unwrap();
    let cells = note(lib, "Biology", "Cells", "# Cells\n\nMitochondria.\n");
    lib.create_notebook_in("Biology", "Lab").unwrap();
    std::fs::write(lib.root().join("Biology/photo.png"), b"png").unwrap();

    let items = lib.system_search_items().unwrap();
    let names: Vec<&str> = items.iter().map(|i| i.title.as_str()).collect();
    assert_eq!(names, ["Cells", "Lab"], "{items:?}");
    let first = &items[0];
    assert_eq!(first.path, cells);
    assert_eq!(first.id, system_search_id(lib.id(), &cells));
    assert!(!first.notebook && items[1].notebook);
    // Titles only: the note's text is nowhere in the entry.
    assert!(!format!("{items:?}").contains("Mitochondria"));
    assert_eq!(lib.system_search_item(&cells).as_ref(), Some(first));
    assert_eq!(lib.system_search_item("Biology/photo.png"), None);
    assert_eq!(lib.system_search_item("Gone.md"), None);
}

#[test]
fn the_setting_turns_it_off_per_library() {
    let d = device();
    let lib = &d.lib;
    let path = note(lib, "", "Cells", "# Cells\n");
    assert!(lib.system_search_on());
    lib.set_system_search_on(false).unwrap();
    assert!(lib.system_search_items().unwrap().is_empty());
    assert_eq!(lib.system_search_item(&path), None);
    lib.set_system_search_on(true).unwrap();
    assert_eq!(titles(lib), ["Cells"]);
}

#[test]
fn encrypted_and_locked_items_are_never_listed() {
    let d = device();
    let lib = &d.lib;
    let open = note(lib, "", "Shopping", "# Shopping\n");
    lib.create_folder("", "Private").unwrap();
    let diary = note(lib, "Private", "Diary", "# Diary\n\nSecret.\n");
    let alone = note(lib, "", "Health", "# Health\n");
    let book = lib.create_notebook_in("", "Sketches").unwrap().path;
    let later = lib.create_notebook_in("", "Journal").unwrap().path;
    assert_eq!(titles(lib).len(), 5);

    lib.set_up_encryption(PASSWORD, false).unwrap();
    lib.encrypt_item("Private").unwrap();
    let health = lib.encrypt_item(&alone).unwrap().path;
    lib.lock_notebook(&book).unwrap();
    lib.encrypt_item(&later).unwrap();
    // A note made in the encrypted folder later is encrypted too.
    let new = lib.create_note("Private", "Plans").unwrap().path;

    // While the library is unlocked as much as after it locks again.
    for _ in 0..2 {
        let items = lib.system_search_items().unwrap();
        assert_eq!(
            items.iter().map(|i| i.path.as_str()).collect::<Vec<_>>(),
            [open.as_str()],
            "{items:?}"
        );
        for hidden in [&diary, &health, &book, &later, &new, &"Private".to_owned()] {
            assert_eq!(lib.system_search_item(hidden), None, "{hidden}");
        }
        let all = format!("{items:?}");
        for word in ["Diary", "Health", "Sketches", "Journal", "Plans", "Private"] {
            assert!(!all.contains(word), "{word} in {all}");
        }
        lib.lock_encryption().unwrap();
    }
}

#[test]
fn a_notes_views_are_not_listed() {
    let d = device();
    let lib = &d.lib;
    note(lib, "", "Cells", "# Cells\n");
    lib.create_folder("", "Cells.views").unwrap();
    note(lib, "Cells.views", "Summary", "# Summary\n");
    assert_eq!(titles(lib), ["Cells"]);
    assert_eq!(lib.system_search_item("Cells.views/Summary.md"), None);
}
