// SPDX-License-Identifier: GPL-3.0-or-later

//! Backups are never removed or replaced automatically, and a result is
//! counted only for the backup place it was made for. Made-up libraries in
//! temporary folders only.

use std::collections::BTreeMap;
use std::fs;
use std::path::Path;

use inkstead_core::{Library, OpenOptions};

struct Lib {
    lib: std::sync::Arc<Library>,
    _parent: tempfile::TempDir,
    _data: tempfile::TempDir,
}

/// A library in a folder called `name`, with its own app data folder.
fn library(name: &str) -> Lib {
    let parent = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let root = parent.path().join(name);
    fs::create_dir_all(&root).unwrap();
    let lib = Library::open_shared(
        &root,
        OpenOptions {
            app_data_dir: Some(data.path().to_owned()),
            ..Default::default()
        },
    )
    .unwrap();
    lib.set_lan_enabled(false).unwrap();
    lib.create_note("", "Cells").unwrap();
    Lib {
        lib,
        _parent: parent,
        _data: data,
    }
}

fn files(dir: &Path) -> BTreeMap<String, Vec<u8>> {
    fs::read_dir(dir)
        .unwrap()
        .flatten()
        .map(|e| {
            (
                e.file_name().to_string_lossy().into_owned(),
                fs::read(e.path()).unwrap(),
            )
        })
        .collect()
}

#[test]
fn libraries_with_the_same_name_keep_all_their_backups() {
    let a = library("Notes");
    let b = library("Notes");
    assert_eq!(a.lib.name(), b.lib.name());
    let place = tempfile::tempdir().unwrap();
    let folder = place.path().join("Backups");
    fs::create_dir_all(&folder).unwrap();
    // Older backups of "Notes", some encrypted with their key files.
    for d in 1..=28 {
        let stem = format!("Inkstead-{}-2025-03-{d:02}T0300", a.lib.name());
        if d % 2 == 0 {
            fs::write(folder.join(format!("{stem}.zip.age")), [d as u8]).unwrap();
            fs::write(folder.join(format!("{stem}.identity.age")), [d as u8, 1]).unwrap();
            fs::write(folder.join(format!("{stem}.recovery.age")), [d as u8, 2]).unwrap();
        } else {
            fs::write(folder.join(format!("{stem}.zip")), [d as u8]).unwrap();
        }
    }
    let before = files(&folder);
    let folder_s = folder.to_str().unwrap();
    a.lib.set_backup_folder(folder_s, "Backups", true).unwrap();
    b.lib.set_backup_folder(folder_s, "Backups", true).unwrap();

    let made = a.lib.back_up_now("").unwrap();
    let first = fs::read(folder.join(&made.name)).unwrap();
    // The same name in the same minute is refused; a later minute is a new
    // backup. Either way nothing that was there changes.
    match b.lib.back_up_now("") {
        Ok(other) => assert_ne!(other.name, made.name),
        Err(e) => assert!(e.to_string().contains("already there"), "{e}"),
    }
    let after = files(&folder);
    for (name, bytes) in &before {
        assert_eq!(after.get(name), Some(bytes), "{name} changed or went");
    }
    assert_eq!(after.get(&made.name), Some(&first));
}

#[test]
fn a_finished_copy_counts_only_for_the_place_it_was_made_for() {
    let a = library("Notes");
    a.lib
        .set_backup_folder("content://tree/primary%3AFirst", "First", false)
        .unwrap();
    let staging = tempfile::tempdir().unwrap();
    let made = a
        .lib
        .make_backup_in(staging.path().join("one").to_str().unwrap())
        .unwrap();
    // The place changes before the app's copy is done.
    a.lib
        .set_backup_folder("content://tree/primary%3ASecond", "Second", false)
        .unwrap();
    let mut present: Vec<String> = (1..=30)
        .map(|d| format!("Inkstead-{}-2025-03-{d:02}T0300.zip", made.entry.library))
        .collect();
    present.push(made.entry.name.clone());
    let delete = a.lib.finish_backup(&made.entry.name, "", &present).unwrap();
    assert!(delete.is_empty());
    let s = a.lib.backup_settings();
    assert_eq!(s.last_backup_ms, 0);
    assert_eq!(s.folder, "content://tree/primary%3ASecond");

    // A name that isn't the backup just made isn't counted either.
    let made = a
        .lib
        .make_backup_in(staging.path().join("two").to_str().unwrap())
        .unwrap();
    assert!(
        a.lib
            .finish_backup(&present[0], "", &present)
            .unwrap()
            .is_empty()
    );
    assert_eq!(a.lib.backup_settings().last_backup_ms, 0);

    // The backup made for this place counts; nothing is to be deleted.
    let delete = a.lib.finish_backup(&made.entry.name, "", &present).unwrap();
    assert!(delete.is_empty());
    assert!(a.lib.backup_settings().last_backup_ms > 0);
}
