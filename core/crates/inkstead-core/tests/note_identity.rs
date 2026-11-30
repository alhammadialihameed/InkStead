// SPDX-License-Identifier: GPL-3.0-or-later

//! A note that is open saves only as itself (CG-1): never over another
//! note's file, and never as a stray file where it used to be. What was
//! typed stays in the handle, so an app can keep it.

use std::fs;
use std::path::Path;
use std::sync::Arc;

use inkstead_core::{DeviceId, Error, Library, Note, OpenOptions};

const OTHER: &str = "The other note's text";
const TYPED: &str = "typed after it was gone ";

fn open(root: &Path) -> Library {
    Library::open_with(
        root,
        OpenOptions {
            device_id: Some(DeviceId::parse("d-01JTESTDEVICENOTEIDENT0001").unwrap()),
            app_data_dir: None,
            ..Default::default()
        },
    )
    .unwrap()
}

fn file(root: &Path, path: &str) -> Option<String> {
    fs::read_to_string(root.join(path)).ok()
}

/// A saved note `Plan.md` that an app has open.
fn open_note(lib: &Library) -> Arc<Note> {
    let path = lib.create_note("", "Plan").unwrap().path;
    assert_eq!(path, "Plan.md");
    let note = lib.open_note(&path).unwrap();
    note.set_text("The first note's text");
    note.save().unwrap();
    note
}

/// Types in a handle whose note is gone, and saves it as an app would.
fn type_and_save(note: &Note) -> inkstead_core::Result<()> {
    note.replace(0, 0, TYPED).unwrap();
    note.save()
}

#[test]
fn a_trashed_notes_handle_never_writes_over_the_note_that_has_its_name_now() {
    let dir = tempfile::tempdir().unwrap();
    let lib = open(dir.path());
    let old = open_note(&lib);
    lib.trash_item("Plan.md").unwrap();
    assert_eq!(lib.create_note("", "Plan").unwrap().path, "Plan.md");
    let other = lib.open_note("Plan.md").unwrap();
    assert!(!Arc::ptr_eq(&old, &other));
    assert_ne!(old.doc_id(), other.doc_id());
    other.set_text(OTHER);
    other.save().unwrap();

    let saved = type_and_save(&old);
    assert_eq!(file(dir.path(), "Plan.md").as_deref(), Some(OTHER));
    assert!(matches!(saved, Err(Error::NotFound(_))), "{saved:?}");
    // What was typed is still there for the app to keep.
    assert!(old.text().starts_with(TYPED));

    // Also after the next start, and in the other note itself.
    assert_eq!(other.text(), OTHER);
    drop((old, other, lib));
    let lib = open(dir.path());
    assert_eq!(lib.open_note("Plan.md").unwrap().text(), OTHER);
    assert_eq!(file(dir.path(), "Plan.md").as_deref(), Some(OTHER));
}

#[test]
fn a_trashed_notes_handle_makes_no_stray_file() {
    let dir = tempfile::tempdir().unwrap();
    let lib = open(dir.path());
    let old = open_note(&lib);
    lib.trash_item("Plan.md").unwrap();
    assert_eq!(file(dir.path(), "Plan.md"), None);

    let saved = type_and_save(&old);
    assert_eq!(file(dir.path(), "Plan.md"), None);
    assert!(matches!(saved, Err(Error::NotFound(_))), "{saved:?}");
    assert!(old.text().starts_with(TYPED));
    // Nor does it come back as a new note.
    drop((old, lib));
    assert!(open(dir.path()).open_note("Plan.md").is_err());
}

#[test]
fn a_note_trashed_with_its_folder_makes_no_folder_again() {
    let dir = tempfile::tempdir().unwrap();
    let lib = open(dir.path());
    lib.create_folder("", "Course").unwrap();
    let path = lib.create_note("Course", "Plan").unwrap().path;
    let old = lib.open_note(&path).unwrap();
    lib.trash_item("Course").unwrap();

    let saved = type_and_save(&old);
    assert!(!dir.path().join("Course").exists());
    assert!(matches!(saved, Err(Error::NotFound(_))), "{saved:?}");
}

#[test]
fn control_an_open_note_still_saves_also_where_it_was_moved_to() {
    let dir = tempfile::tempdir().unwrap();
    let lib = open(dir.path());
    let note = open_note(&lib);
    type_and_save(&note).unwrap();
    assert!(file(dir.path(), "Plan.md").unwrap().starts_with(TYPED));

    // Renamed, then moved, and another note gets its old name.
    lib.rename_item("Plan.md", "Later").unwrap();
    lib.create_folder("", "Course").unwrap();
    lib.move_item("Later.md", "Course").unwrap();
    assert_eq!(lib.create_note("", "Plan").unwrap().path, "Plan.md");
    let other = lib.open_note("Plan.md").unwrap();
    other.set_text(OTHER);
    other.save().unwrap();

    note.set_text("in its new place");
    note.save().unwrap();
    assert_eq!(
        file(dir.path(), "Course/Later.md").as_deref(),
        Some("in its new place")
    );
    assert_eq!(file(dir.path(), "Plan.md").as_deref(), Some(OTHER));
}

#[test]
fn control_a_restored_note_opens_and_saves_again() {
    let dir = tempfile::tempdir().unwrap();
    let lib = open(dir.path());
    drop(open_note(&lib));
    let trashed = lib.trash_item("Plan.md").unwrap();
    let path = lib.restore_trash(&trashed.id).unwrap().path;
    let note = lib.open_note(&path).unwrap();
    type_and_save(&note).unwrap();
    assert!(file(dir.path(), &path).unwrap().starts_with(TYPED));
}
