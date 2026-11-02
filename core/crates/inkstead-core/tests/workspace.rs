// SPDX-License-Identifier: GPL-3.0-or-later

use std::path::Path;

use inkstead_core::{
    DeviceId, Library, MAIN_WINDOW, MAX_WINDOWS, OpenOptions, Workspace, WorkspaceTab,
};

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

fn one_tab(path: &str) -> Workspace {
    Workspace {
        tabs: vec![tab(path)],
        ..Default::default()
    }
}

#[test]
fn each_window_keeps_its_own_tabs() {
    let root = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    {
        let lib = open(root.path(), data.path());
        let a = lib.create_note("", "A").unwrap();
        let b = lib.create_note("", "B").unwrap();
        let c = lib.create_note("", "C").unwrap();
        lib.set_workspace(one_tab(&a.path)).unwrap();
        lib.set_window_workspace("w-2", one_tab(&b.path)).unwrap();
        lib.set_window_workspace(
            "w-3",
            Workspace {
                tabs: vec![tab(&c.path), tab(&a.path)],
                active: 1,
                ..Default::default()
            },
        )
        .unwrap();
        // The main window is the plain workspace.
        assert_eq!(
            lib.window_workspace(MAIN_WINDOW).unwrap(),
            lib.workspace().unwrap()
        );
    }
    let lib = open(root.path(), data.path());
    assert_eq!(paths(&lib.workspace().unwrap()), ["A.md"]);
    assert_eq!(paths(&lib.window_workspace("w-2").unwrap()), ["B.md"]);
    let third = lib.window_workspace("w-3").unwrap();
    assert_eq!(paths(&third), ["C.md", "A.md"]);
    assert_eq!(third.active, 1);
    assert_eq!(lib.workspace_windows(), ["w-2", "w-3"]);
    assert_eq!(
        lib.window_workspace("never-saved").unwrap(),
        Workspace::default()
    );
}

#[test]
fn window_tabs_follow_moves_and_drop_deleted_items() {
    let root = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let lib = open(root.path(), data.path());
    lib.create_folder("", "Work").unwrap();
    let a = lib.create_note("", "A").unwrap();
    let b = lib.create_note("", "B").unwrap();
    lib.set_window_workspace(
        "side",
        Workspace {
            tabs: vec![tab(&a.path), tab(&b.path)],
            ..Default::default()
        },
    )
    .unwrap();
    lib.move_item(&a.path, "Work").unwrap();
    lib.trash_item(&b.path).unwrap();
    assert_eq!(paths(&lib.window_workspace("side").unwrap()), ["Work/A.md"]);
}

#[test]
fn closing_a_window_forgets_it() {
    let root = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let lib = open(root.path(), data.path());
    let a = lib.create_note("", "A").unwrap();
    lib.set_workspace(one_tab(&a.path)).unwrap();
    lib.set_window_workspace("w-2", one_tab(&a.path)).unwrap();
    lib.set_window_workspace("w-3", Workspace::default())
        .unwrap();
    // A window showing the library (no tabs) is still a window.
    assert_eq!(lib.workspace_windows(), ["w-2", "w-3"]);
    lib.close_workspace_window("w-2").unwrap();
    assert_eq!(lib.workspace_windows(), ["w-3"]);
    assert_eq!(lib.window_workspace("w-2").unwrap(), Workspace::default());
    // Unknown windows are ignored; the main window only loses its tabs.
    lib.close_workspace_window("gone").unwrap();
    lib.close_workspace_window(MAIN_WINDOW).unwrap();
    assert_eq!(lib.workspace().unwrap(), Workspace::default());
    assert_eq!(lib.workspace_windows(), ["w-3"]);
    // Saving again does not list a window twice.
    lib.set_window_workspace("w-3", one_tab(&a.path)).unwrap();
    assert_eq!(lib.workspace_windows(), ["w-3"]);
}

#[test]
fn window_ids_are_checked() {
    let root = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let lib = open(root.path(), data.path());
    for bad in ["a/b", "a:b", "white space", "../x", &"x".repeat(65)] {
        assert!(lib.window_workspace(bad).is_err(), "{bad}");
        assert!(
            lib.set_window_workspace(bad, Workspace::default()).is_err(),
            "{bad}"
        );
        assert!(lib.close_workspace_window(bad).is_err(), "{bad}");
    }
    assert!(
        lib.window_workspace("5F1C2A9E-77B1-4A35-9E0B-0C1D2E3F4A5B")
            .is_ok()
    );
    assert!(lib.window_workspace("ability_2").is_ok());
}

#[test]
fn the_oldest_windows_are_forgotten_past_the_limit() {
    let root = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let lib = open(root.path(), data.path());
    let a = lib.create_note("", "A").unwrap();
    for i in 0..MAX_WINDOWS + 2 {
        lib.set_window_workspace(&format!("w{i}"), one_tab(&a.path))
            .unwrap();
    }
    let windows = lib.workspace_windows();
    assert_eq!(windows.len(), MAX_WINDOWS);
    assert_eq!(windows[0], "w2");
    assert_eq!(lib.window_workspace("w0").unwrap(), Workspace::default());
    assert_eq!(paths(&lib.window_workspace("w2").unwrap()), ["A.md"]);
}
