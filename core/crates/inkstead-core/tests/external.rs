// SPDX-License-Identifier: GPL-3.0-or-later

//! SYN-02: changes made outside the app (another editor, the Files app, a
//! file sync tool) reach the manifest and the documents, without sync.

use std::fs;
use std::path::Path;
use std::sync::{Arc, Mutex};

use inkstead_core::{ChangeKind, Library, LibraryChange, OpenOptions, SortOrder};

fn open(root: &Path, data: &Path) -> Arc<Library> {
    Library::open_shared(
        root,
        OpenOptions {
            device_id: None,
            app_data_dir: Some(data.to_path_buf()),
            ..Default::default()
        },
    )
    .unwrap()
}

fn names(lib: &Library, folder: &str) -> Vec<String> {
    lib.list_folder(folder, SortOrder::default())
        .unwrap()
        .into_iter()
        .map(|i| i.name)
        .collect()
}

#[test]
fn edits_renames_and_deletes_outside_the_app() {
    let dir = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let root = dir.path();
    let lib = open(root, data.path());
    let seen: Arc<Mutex<Vec<LibraryChange>>> = Arc::default();
    let sink = Arc::clone(&seen);
    lib.set_observer(Some(Arc::new(move |c| sink.lock().unwrap().push(c))));

    lib.create_folder("", "Folder").unwrap();
    let a = lib.create_note("", "Alpha").unwrap();
    let b = lib.create_note("", "Beta").unwrap();
    lib.create_note("", "Gamma").unwrap();
    let note = lib.open_note(&a.path).unwrap();
    note.replace(
        note.text().encode_utf16().count() as u32,
        0,
        "\nfirst line\n",
    )
    .unwrap();
    note.save().unwrap();
    let beta = lib.open_note(&b.path).unwrap();

    // An edit outside merges into the open note, which hears it as edits.
    fs::write(
        root.join("Alpha.md"),
        "# Alpha\n\nfirst line\nadded outside\n",
    )
    .unwrap();
    seen.lock().unwrap().clear();
    lib.resume().unwrap();
    let edits = note.take_remote_edits().unwrap();
    assert!(!edits.is_empty());
    assert_eq!(note.text(), "# Alpha\n\nfirst line\nadded outside\n");
    assert!(
        seen.lock()
            .unwrap()
            .iter()
            .any(|c| c.kind == ChangeKind::Document && c.path.as_deref() == Some("Alpha.md"))
    );

    // A rename and move outside keeps the item: the open note follows.
    fs::rename(root.join("Beta.md"), root.join("Folder/Bravo.md")).unwrap();
    lib.resume().unwrap();
    assert_eq!(names(&lib, ""), ["Folder", "Alpha", "Gamma"]);
    assert_eq!(names(&lib, "Folder"), ["Bravo"]);
    assert_eq!(beta.relative_path(), "Folder/Bravo.md");

    // A delete outside removes the item; a new file outside is added.
    fs::remove_file(root.join("Gamma.md")).unwrap();
    fs::write(root.join("Folder/New.md"), "# New\n").unwrap();
    lib.resume().unwrap();
    assert_eq!(names(&lib, ""), ["Folder", "Alpha"]);
    assert_eq!(names(&lib, "Folder"), ["Bravo", "New"]);
    assert!(
        seen.lock()
            .unwrap()
            .iter()
            .any(|c| c.kind == ChangeKind::Tree)
    );

    // Changes while the app is closed are picked up when it opens.
    drop((note, beta));
    lib.set_observer(None);
    drop(lib);
    fs::write(root.join("Alpha.md"), "# Alpha\n\nchanged while closed\n").unwrap();
    fs::rename(root.join("Folder/New.md"), root.join("Newer.md")).unwrap();
    let lib = open(root, data.path());
    assert_eq!(names(&lib, ""), ["Folder", "Alpha", "Newer"]);
    let note = lib.open_note("Alpha.md").unwrap();
    assert_eq!(note.text(), "# Alpha\n\nchanged while closed\n");
}
