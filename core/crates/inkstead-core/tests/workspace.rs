// SPDX-License-Identifier: GPL-3.0-or-later

use std::path::Path;

use inkstead_core::{DeviceId, Library, OpenOptions, Workspace, WorkspaceTab};

fn open(root: &Path, data: &Path) -> Library {
    Library::open_with(
        root,
        OpenOptions {
            device_id: Some(DeviceId::parse("d-01JTESTDEVICEWORKSPACE0001").unwrap()),
            app_data_dir: Some(data.to_path_buf()),
            ..Default::default()
        },
    )
    .unwrap()
}

fn tab(path: &str) -> WorkspaceTab {
    WorkspaceTab {
        path: path.to_owned(),
        page: None,
    }
}

fn paths(w: &Workspace) -> Vec<String> {
    w.tabs.iter().map(|t| t.path.clone()).collect()
}

#[test]
fn a_new_library_has_no_tabs() {
    let root = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let lib = open(root.path(), data.path());
    assert_eq!(lib.workspace().unwrap(), Workspace::default());
}

#[test]
fn tabs_survive_a_restart() {
    let root = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    {
        let lib = open(root.path(), data.path());
        let plan = lib.create_note("", "Plan").unwrap();
        let book = lib.create_notebook_in("", "Sketches").unwrap();
        let saved = lib
            .set_workspace(Workspace {
                tabs: vec![
                    tab(&plan.path),
                    WorkspaceTab {
                        path: book.path.clone(),
                        page: Some("p-2".into()),
                    },
                ],
                active: 1,
                split: Some(0),
                split_ratio: 0.35,
                pip: None,
            })
            .unwrap();
        assert_eq!(saved.active, 1);
    }
    let lib = open(root.path(), data.path());
    let w = lib.workspace().unwrap();
    assert_eq!(paths(&w), ["Plan.md", "Sketches.ink"]);
    assert_eq!(w.tabs[1].page.as_deref(), Some("p-2"));
    assert_eq!((w.active, w.split, w.pip), (1, Some(0), None));
    assert!((w.split_ratio - 0.35).abs() < 1e-6);
}

#[test]
fn tabs_follow_renames_and_moves_and_drop_deleted_items() {
    let root = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let lib = open(root.path(), data.path());
    lib.create_folder("", "Work").unwrap();
    let a = lib.create_note("", "A").unwrap();
    let b = lib.create_note("", "B").unwrap();
    let c = lib.create_note("", "C").unwrap();
    lib.set_workspace(Workspace {
        tabs: vec![tab(&a.path), tab(&b.path), tab(&c.path)],
        active: 2,
        split: None,
        split_ratio: 0.5,
        pip: Some(0),
    })
    .unwrap();

    lib.rename_item(&a.path, "Alpha").unwrap();
    lib.move_item(&b.path, "Work").unwrap();
    lib.trash_item(&c.path).unwrap();

    let w = lib.workspace().unwrap();
    assert_eq!(paths(&w), ["Alpha.md", "Work/B.md"]);
    // The active tab was deleted: the first tab is in front, and the
    // floating one cannot also be in front.
    assert_eq!((w.active, w.split, w.pip), (0, None, None));
}

#[test]
fn folders_and_bad_paths_are_not_tabs() {
    let root = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let lib = open(root.path(), data.path());
    lib.create_folder("", "Work").unwrap();
    let note = lib.create_note("Work", "Plan").unwrap();
    lib.set_workspace(Workspace {
        tabs: vec![
            tab("Work"),
            tab(&note.path),
            tab("../outside.md"),
            tab("Gone.md"),
        ],
        active: 1,
        ..Default::default()
    })
    .unwrap();
    let w = lib.workspace().unwrap();
    assert_eq!(paths(&w), ["Work/Plan.md"]);
    assert_eq!(w.active, 0);
}
