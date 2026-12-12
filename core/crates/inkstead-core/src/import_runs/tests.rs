// SPDX-License-Identifier: GPL-3.0-or-later

use super::*;
use crate::OpenOptions;
use tempfile::{TempDir, tempdir};

fn open(tmp: &TempDir) -> Library {
    Library::open_with(
        tmp.path().join("lib"),
        OpenOptions {
            app_data_dir: Some(tmp.path().join("private")),
            ..Default::default()
        },
    )
    .unwrap()
}
fn one() -> (TempDir, Library, String) {
    let tmp = tempdir().unwrap();
    let lib = open(&tmp);
    let p = tmp.path().join("Page.md");
    fs::write(&p, "hello").unwrap();
    lib.import_file(p.to_str().unwrap(), "").unwrap();
    let id = lib.list_import_runs(0, 1).unwrap()[0].id.clone();
    (tmp, lib, id)
}

#[test]
fn restart_move_library_restore_and_repeat() {
    let (tmp, lib, id) = one();
    drop(lib);
    let moved = tmp.path().join("moved");
    fs::rename(tmp.path().join("lib"), &moved).unwrap();
    let lib = Library::open_with(
        &moved,
        OpenOptions {
            app_data_dir: Some(tmp.path().join("private")),
            ..Default::default()
        },
    )
    .unwrap();
    assert_eq!(lib.preview_import_undo(&id).unwrap().moved, 1);
    assert_eq!(lib.undo_import(&id).unwrap().moved, 1);
    let trash = lib.list_trash().unwrap();
    assert_eq!(trash.len(), 1);
    lib.restore_trash(&trash[0].id).unwrap();
    assert_eq!(lib.undo_import(&id).unwrap().moved, 0);
    assert_eq!(fs::read(moved.join("Page.md")).unwrap(), b"hello");
}

#[test]
fn external_change_at_move_rolls_back() {
    let (_tmp, lib, id) = one();
    undo::HOOK.set(Some(|p, s| {
        if s == "before" {
            fs::write(p, "late").unwrap()
        }
    }));
    let r = lib.undo_import(&id).unwrap();
    undo::HOOK.set(None);
    assert_eq!(r.changed, 1);
    assert_eq!(fs::read(lib.root().join("Page.md")).unwrap(), b"late");
    assert!(lib.list_trash().unwrap().is_empty());
}

#[test]
fn occupied_rollback_keeps_both_and_latest_bytes_restore() {
    let (_tmp, lib, id) = one();
    undo::HOOK.set(Some(|p, s| match s {
        "before" => fs::write(p, "late").unwrap(),
        "after" => fs::write(p, "other").unwrap(),
        _ => (),
    }));
    let r = lib.undo_import(&id).unwrap();
    undo::HOOK.set(None);
    assert_eq!(r.changed_in_trash, 1);
    let entry = lib.list_trash().unwrap().pop().unwrap();
    let restored = lib.restore_trash(&entry.id).unwrap();
    assert_eq!(fs::read(lib.root().join(restored.path)).unwrap(), b"late");
    assert_eq!(fs::read(lib.root().join("Page.md")).unwrap(), b"other");
}

#[test]
fn interrupted_moves_settle_before_reconcile() {
    for stage in ["intent", "after"] {
        let (tmp, lib, id) = one();
        undo::HOOK.set(Some(if stage == "intent" {
            |_, s| assert_ne!(s, "intent")
        } else {
            |_, s| assert_ne!(s, "after")
        }));
        assert!(
            std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| lib.undo_import(&id)))
                .is_err()
        );
        undo::HOOK.set(None);
        drop(lib);
        let lib = open(&tmp);
        lib.undo_import(&id).unwrap();
        if stage == "intent" {
            assert_eq!(fs::read(lib.root().join("Page.md")).unwrap(), b"hello")
        } else {
            let entry = lib.list_trash().unwrap().pop().unwrap();
            lib.restore_trash(&entry.id).unwrap();
            assert_eq!(fs::read(lib.root().join("Page.md")).unwrap(), b"hello")
        }
    }
}

#[test]
fn crdt_edit_and_revert_still_changes_version() {
    let (_tmp, lib, id) = one();
    assert_eq!(lib.preview_import_undo(&id).unwrap().moved, 1);
    let n = lib.open_note("Page.md").unwrap();
    n.set_text("other");
    n.save().unwrap();
    n.set_text("hello");
    n.save().unwrap();
    drop(n);
    assert_eq!(lib.undo_import(&id).unwrap().changed, 1);
}
#[test]
fn fresh_references_protect_attachments_and_skip_existing_files() {
    let tmp = tempdir().unwrap();
    let lib = open(&tmp);
    let src = tmp.path().join("Source");
    fs::create_dir(&src).unwrap();
    fs::write(src.join("Page.md"), "![[a.png]]").unwrap();
    fs::write(src.join("a.png"), b"image").unwrap();
    fs::write(src.join("b.png"), b"second").unwrap();
    lib.create_note("", "Page").unwrap();
    lib.import_folder(&src, "").unwrap();
    let id = lib.list_import_runs(0, 1).unwrap()[0].id.clone();
    assert_eq!(lib.preview_import_undo(&id).unwrap().moved, 3);
    fs::write(lib.root().join("Page.md"), "![[Source/a.png]]").unwrap();
    let result = lib.undo_import(&id).unwrap();
    assert_eq!((result.moved, result.used), (2, 1));
    assert!(lib.root().join("Source/a.png").exists());
    assert!(lib.root().join("Page.md").exists());
}
#[test]
fn locked_library_refuses_every_item() {
    let (_tmp, lib, id) = one();
    crate::set_work_factor_for_test(10);
    lib.set_up_encryption("sample long password", false)
        .unwrap();
    lib.lock_encryption().unwrap();
    assert!(matches!(
        lib.undo_import(&id),
        Err(Error::ImportUndoUnavailable)
    ));
    assert!(lib.root().join("Page.md").exists());
}
#[test]
fn complete_manifest_and_private_issue_counts() {
    let tmp = tempdir().unwrap();
    let lib = open(&tmp);
    let src = tmp.path().join("Source");
    fs::create_dir(&src).unwrap();
    for i in 0..203 {
        fs::write(
            src.join(format!("Note{i}.md")),
            format!("[[private-link-{i}]]"),
        )
        .unwrap();
    }
    let r = lib.import_folder(&src, "").unwrap();
    assert_eq!(r.issues.len(), 200);
    let id = lib.list_import_runs(0, 1).unwrap()[0].id.clone();
    let report = lib.import_run_report(&id).unwrap();
    assert_eq!((report.run.notes, report.run.issue_count), (203, 203));
    assert!(!format!("{report:?}").contains("private-link"));
    assert_eq!(lib.preview_import_undo(&id).unwrap().moved, 203);
}
#[test]
fn cancelled_import_keeps_completed_items() {
    let (tmp, lib, _) = one();
    let file = tmp.path().join("Page.md");
    let cancelled: Result<()> = lib.track_import("backup", || {
        lib.import_file(file.to_str().unwrap(), "")?;
        Err(Error::InvalidArgument("cancel".into()))
    });
    assert!(cancelled.is_err());
    drop(lib);
    let lib = open(&tmp);
    let r = lib.list_import_runs(0, 1).unwrap().pop().unwrap();
    assert_eq!(r.state, "interrupted");
    assert_eq!(lib.list_import_runs(1, 1).unwrap().len(), 1);
    assert_eq!(lib.undo_import(&r.id).unwrap().moved, 1);
    assert!(lib.root().join("Page.md").exists());
}
#[test]
fn replacement_and_missing_file_are_never_moved() {
    let (_tmp, lib, id) = one();
    let p = lib.root().join("Page.md");
    fs::rename(&p, p.with_extension("old")).unwrap();
    fs::write(&p, "hello").unwrap();
    assert_eq!(lib.preview_import_undo(&id).unwrap().changed, 1);
    fs::remove_file(p).unwrap();
    assert_eq!(lib.undo_import(&id).unwrap().missing, 1);
}

#[test]
fn crash_after_publishing_before_registration() {
    let tmp = tempdir().unwrap();
    let lib = open(&tmp);
    let staged = tmp.path().join("stage");
    fs::create_dir(&staged).unwrap();
    fs::write(staged.join("new.md"), "body").unwrap();
    assert!(
        std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| {
            let _: Result<()> = lib.track_import("folder", || {
                lib.imported_bundle(&staged, "import", "staged")?;
                fs::rename(&staged, lib.root().join("import")).unwrap();
                panic!("stop before reconcile")
            });
        }))
        .is_err()
    );
    drop(lib);
    let lib = open(&tmp);
    let r = lib.list_import_runs(0, 1).unwrap().pop().unwrap();
    assert_eq!(r.state, "interrupted");
    assert_eq!(lib.undo_import(&r.id).unwrap().moved, 1);
}

#[test]
fn an_open_writer_can_finish_in_trash() {
    use std::io::Write;
    let (_tmp, lib, id) = one();
    let mut writer = fs::OpenOptions::new()
        .append(true)
        .open(lib.root().join("Page.md"))
        .unwrap();
    assert_eq!(lib.undo_import(&id).unwrap().moved, 1);
    writer.write_all(b" world").unwrap();
    drop(writer);
    let entry = lib.list_trash().unwrap().pop().unwrap();
    let restored = lib.restore_trash(&entry.id).unwrap();
    assert_eq!(
        fs::read(lib.root().join(restored.path)).unwrap(),
        b"hello world"
    );
}

#[test]
fn unrelated_unreadable_note_refuses_every_item() {
    let (_tmp, lib, id) = one();
    fs::write(lib.root().join("Elsewhere.md"), [255]).unwrap();
    assert!(matches!(
        lib.undo_import(&id),
        Err(Error::ImportUndoUnavailable)
    ));
    assert!(lib.root().join("Page.md").exists());
    assert!(lib.list_trash().unwrap().is_empty());
}

#[test]
fn cloud_reports_offline_risk_and_copied_library_keeps_files() {
    let (tmp, lib, id) = one();
    drop(lib);
    let moved = tmp.path().join("lib");
    let p = moved.join("Page.md");
    let new = moved.join("new");
    fs::copy(&p, &new).unwrap();
    fs::rename(new, p).unwrap();
    let lib = Library::open_with(
        &moved,
        OpenOptions {
            app_data_dir: Some(tmp.path().join("private")),
            cloud_folder: true,
            ..Default::default()
        },
    )
    .unwrap();
    let preview = lib.preview_import_undo(&id).unwrap();
    assert!(preview.other_devices);
    assert_eq!(preview.changed, 1);
}

#[test]
fn pruning_drops_only_history() {
    let (_tmp, lib, id) = one();
    for _ in 0..100 {
        lib.track_import("folder", || Ok(())).unwrap();
    }
    assert_eq!(lib.list_import_runs(0, 200).unwrap().len(), 100);
    assert!(matches!(
        lib.import_run_report(&id),
        Err(Error::NotFound(_))
    ));
    assert!(lib.root().join("Page.md").exists());
    assert!(lib.list_trash().unwrap().is_empty());
}

#[test]
fn backup_counts_nested_files_once() {
    let tmp = tempdir().unwrap();
    let lib = open(&tmp);
    let src = tmp.path().join("Backup");
    fs::create_dir(&src).unwrap();
    fs::write(src.join("Page.md"), "new").unwrap();
    fs::write(src.join("Ignore.db"), "leave this alone").unwrap();
    fs::write(src.join("photo.png"), [1, 2, 3]).unwrap();
    lib.import_backup(&src, "", &Default::default()).unwrap();
    let runs = lib.list_import_runs(0, 10).unwrap();
    assert_eq!(runs.len(), 1);
    assert_eq!((runs[0].notes, runs[0].files), (1, 1));
    assert_eq!(lib.undo_import(&runs[0].id).unwrap().moved, 2);
    assert!(src.join("Ignore.db").exists());
}

#[test]
fn another_device_cannot_claim_a_run() {
    let (tmp, lib, id) = one();
    drop(lib);
    let lib = Library::open_with(
        tmp.path().join("lib"),
        OpenOptions {
            app_data_dir: Some(tmp.path().join("private")),
            device_id: Some(crate::DeviceId::generate()),
            ..Default::default()
        },
    )
    .unwrap();
    assert_eq!(lib.undo_import(&id).unwrap().uncertain, 1);
    assert!(lib.root().join("Page.md").exists());
}

#[test]
fn document_companions_are_recorded_and_kept() {
    let tmp = tempdir().unwrap();
    let lib = open(&tmp);
    let src = tmp.path().join("Source");
    fs::create_dir(&src).unwrap();
    fs::write(src.join("Test.pdf"), b"%PDF-1.6").unwrap();
    fs::write(src.join("Test.pdf.md"), "secret").unwrap();
    lib.import_folder(&src, "").unwrap();
    let run = lib.list_import_runs(0, 1).unwrap().pop().unwrap();
    assert_eq!(run.files, 2);
    let undo = lib.undo_import(&run.id).unwrap();
    assert_eq!(undo.uncertain, 2);
    assert!(lib.root().join("Source/Test.pdf").is_file());
    assert!(lib.root().join("Source/Test.pdf.md").is_file());
    let report = lib.import_run_report(&run.id).unwrap();
    assert_eq!(report.outcomes.get("uncertain"), Some(&2));
    assert!(!format!("{report:?}").contains("secret"));
}
