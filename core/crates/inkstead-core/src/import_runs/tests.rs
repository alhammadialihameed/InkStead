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

fn interrupt_undo(lib: &Library, run: &str, after: bool) {
    undo::HOOK.set(Some(if after {
        |_, s| assert_ne!(s, "after")
    } else {
        |_, s| assert_ne!(s, "before")
    }));
    let interrupted =
        std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| lib.undo_import(run)));
    undo::HOOK.set(None);
    assert!(interrupted.is_err());
}

#[test]
fn pending_rows_never_block_open_and_can_be_retried() {
    for broken in [
        "missing id",
        "different path",
        "missing vector",
        "offline",
        "io",
    ] {
        let (tmp, lib, run) = one();
        let id = lib.tree().id_at("Page.md").unwrap().clone();
        interrupt_undo(&lib, &run, true);
        let sv: String = lib
            .cache
            .conn()
            .query_row("SELECT sv FROM import_files WHERE run=?1", [&run], |r| {
                r.get(0)
            })
            .unwrap();
        let dir = lib.trash_dir().join(id.as_str());
        let offline = tmp.path().join("offline");
        match broken {
            "missing id" => {
                lib.cache
                    .conn()
                    .execute("UPDATE import_files SET item=NULL", [])
                    .unwrap();
            }
            "different path" => {
                lib.cache
                    .conn()
                    .execute("UPDATE import_files SET name_hash='other'", [])
                    .unwrap();
            }
            "missing vector" => {
                lib.cache
                    .conn()
                    .execute("UPDATE import_files SET sv=NULL", [])
                    .unwrap();
            }
            _ => {
                fs::rename(&dir, &offline).unwrap();
                if broken == "io" {
                    fs::write(&dir, "provider error").unwrap();
                }
            }
        }
        drop(lib);
        let lib = open(&tmp);
        assert_eq!(lib.tree().id_at("Page.md"), Some(&id), "{broken}");
        assert_eq!(
            lib.cache
                .conn()
                .query_row(
                    "SELECT result FROM import_files WHERE run=?1",
                    [&run],
                    |r| r.get::<_, String>(0)
                )
                .unwrap(),
            "moving"
        );
        lib.cache
            .conn()
            .execute(
                "UPDATE import_files SET item=?1,name_hash=?2,sv=?3",
                params![id.as_str(), name_key("Page.md"), sv],
            )
            .unwrap();
        if broken == "io" {
            fs::remove_file(&dir).unwrap();
        }
        if offline.exists() {
            fs::rename(offline, &dir).unwrap();
        }
        lib.undo_import(&run).unwrap();
        assert_eq!(
            lib.import_run_report(&run).unwrap().outcomes.get("moved"),
            Some(&1)
        );
        lib.restore_trash(id.as_str()).unwrap();
        assert_eq!(fs::read(lib.root().join("Page.md")).unwrap(), b"hello");
    }
}

#[test]
fn attachments_read_each_note_once_and_refresh_only_changes() {
    let tmp = tempdir().unwrap();
    let lib = open(&tmp);
    for i in 0..30 {
        lib.create_note("", &format!("Note{i}")).unwrap();
    }
    let src = tmp.path().join("Media");
    fs::create_dir(&src).unwrap();
    fs::write(src.join("Trigger.md"), "trigger").unwrap();
    for i in 0..20 {
        fs::write(src.join(format!("pic{i:02}.png")), [0]).unwrap();
    }
    lib.import_folder(&src, "").unwrap();
    let run = lib.list_import_runs(0, 1).unwrap().pop().unwrap();
    references::READS.set(0);
    assert_eq!(lib.preview_import_undo(&run.id).unwrap().moved, 21);
    assert_eq!(references::READS.get(), 31);
    references::READS.set(0);
    undo::HOOK.set(Some(|p, s| {
        if s == "after" && p.ends_with("Trigger.md") {
            let root = p.parent().unwrap().parent().unwrap();
            fs::write(root.join("Note3.md"), "![[Media/pic18.png]]").unwrap();
            fs::write(root.join("Fresh.md"), "![image](Media/pic19.png)").unwrap();
        }
    }));
    let outcome = lib.undo_import(&run.id).unwrap();
    undo::HOOK.set(None);
    assert_eq!((outcome.moved, outcome.used), (19, 2));
    assert_eq!(references::READS.get(), 33);
}

fn goodnotes() -> (TempDir, Library, String, crate::NotebookId) {
    let tmp = tempdir().unwrap();
    let lib = open(&tmp);
    let src = tmp.path().join("Biology.goodnotes");
    crate::import::tests::goodnotes_paper(&src);
    let imported = lib.import_notebook(src.to_str().unwrap(), "").unwrap();
    let book = crate::NotebookId::parse(imported.items[0].notebook_id.as_deref().unwrap()).unwrap();
    let run = lib.list_import_runs(0, 1).unwrap().pop().unwrap();
    assert_eq!((run.notebooks, run.files), (1, 0));
    (tmp, lib, run.id, book)
}

#[test]
fn notebook_undo_moves_and_restores_the_whole_directory() {
    let (tmp, lib, run, id) = goodnotes();
    let original = lib.root().join("Biology.ink");
    let mut before = Vec::new();
    gather(&original, "", &mut before).unwrap();
    before.sort();
    drop(lib);
    let lib = open(&tmp);
    assert_eq!(lib.preview_import_undo(&run).unwrap().moved, 1);
    assert_eq!(lib.undo_import(&run).unwrap().moved, 1);
    assert!(!original.exists());
    let trash = lib.list_trash().unwrap().pop().unwrap();
    assert_eq!(trash.kind, ItemKind::Notebook);
    lib.restore_trash(&trash.id).unwrap();
    let mut after = Vec::new();
    gather(&original, "", &mut after).unwrap();
    after.sort();
    assert_eq!(before, after);
    assert_eq!(lib.undo_import(&run).unwrap().moved, 0);
    assert_eq!(lib.open_notebook(&id).unwrap().pages().len(), 2);
}

#[test]
fn an_open_notebook_or_orphaned_editor_and_new_ink_stay() {
    let (_tmp, lib, run, id) = goodnotes();
    let book = lib.open_notebook(&id).unwrap();
    assert_eq!(lib.preview_import_undo(&run).unwrap().uncertain, 1);
    let editor = book.open_editor(&book.pages()[0].id).unwrap();
    drop(book);
    let mut ed = editor.lock().unwrap();
    ed.add_stroke(
        crate::StrokeStyle::for_pen(
            crate::Tool::Ballpoint,
            crate::Color::rgba(0, 0, 0, 255),
            1.0,
        ),
        vec![
            crate::InkPoint::new(1., 1., 0),
            crate::InkPoint::new(10., 10., 20),
        ],
    )
    .unwrap();
    assert_eq!(lib.preview_import_undo(&run).unwrap().uncertain, 1);
    ed.save().unwrap();
    drop(ed);
    drop(editor);
    assert_eq!(lib.undo_import(&run).unwrap().changed, 1);
}

#[test]
fn notebook_with_an_added_page_stays() {
    let (_tmp, lib, run, id) = goodnotes();
    lib.open_notebook(&id)
        .unwrap()
        .add_page(crate::ink::PaperSize::A4, crate::ink::Orientation::Portrait)
        .unwrap();
    assert_eq!(lib.undo_import(&run).unwrap().changed, 1);
}

#[test]
fn notebook_with_an_added_recording_stays() {
    let (tmp, lib, run, id) = goodnotes();
    let aac = tmp.path().join("voice.aac");
    fs::write(&aac, include_bytes!("../../tests/fixtures/tone.aac")).unwrap();
    let r = lib.import_recording(&id, &aac, "").unwrap();
    assert_eq!(lib.undo_import(&run).unwrap().changed, 1);
    assert!(lib.root().join("Biology.ink/audio").join(r.file).exists());
}

#[test]
fn automatic_recognition_and_thumbnails_are_derived_but_corrections_stay() {
    use crate::recognize::{EngineInfo, InputKind, files};
    for corrected in [false, true] {
        let (_tmp, lib, run, id) = goodnotes();
        let book = lib.open_notebook(&id).unwrap();
        let page = book.pages()[0].id.clone();
        let svg = book.dir().join(format!("{page}.svg"));
        fs::remove_file(&svg).unwrap();
        book.page_svg(&page).unwrap();
        let path = files::text_path(&book.dir(), &page);
        let ink = book.open_page(&page).unwrap().strokes();
        let hash = files::ink_hash(&ink.iter().collect::<Vec<_>>());
        let mut text = files::TextFile::new(
            &EngineInfo {
                id: "test".into(),
                version: "1".into(),
                input: InputKind::Ink,
            },
            &[],
            hash,
        );
        if corrected {
            text.fixes.push(files::Fix {
                strokes: vec!["s".into()],
                text: "correction".into(),
            });
        }
        files::write_text(&path, &text).unwrap();
        drop(book);
        let outcome = lib.undo_import(&run).unwrap();
        if corrected {
            assert_eq!(outcome.changed, 1)
        } else {
            assert_eq!(outcome.moved, 1);
            let trash = lib.list_trash().unwrap().pop().unwrap();
            lib.restore_trash(&trash.id).unwrap();
            assert!(path.exists());
            assert!(svg.exists());
        }
    }
}

#[test]
fn interrupted_notebook_moves_settle_before_scanning() {
    for after in [false, true] {
        let (tmp, lib, run, id) = goodnotes();
        interrupt_undo(&lib, &run, after);
        drop(lib);
        let lib = open(&tmp);
        lib.undo_import(&run).unwrap();
        if after {
            let trash = lib.list_trash().unwrap().pop().unwrap();
            lib.restore_trash(&trash.id).unwrap();
        }
        assert_eq!(lib.open_notebook(&id).unwrap().pages().len(), 2);
    }
}

#[test]
fn racing_notebook_edits_rollback_without_overwriting_a_new_folder() {
    for occupied in [false, true] {
        let (_tmp, lib, run, _) = goodnotes();
        undo::HOOK.set(Some(if occupied {
            |p, s| match s {
                "before" => fs::write(p.join("extra.dat"), "late").unwrap(),
                "after" => {
                    fs::create_dir(p).unwrap();
                    fs::write(p.join("other.dat"), "other").unwrap();
                }
                _ => (),
            }
        } else {
            |p, s| {
                if s == "before" {
                    fs::write(p.join("extra.dat"), "late").unwrap()
                }
            }
        }));
        let result = lib.undo_import(&run).unwrap();
        undo::HOOK.set(None);
        let dir = if occupied {
            assert_eq!(result.changed_in_trash, 1);
            assert!(lib.root().join("Biology.ink/other.dat").exists());
            let trash = lib.list_trash().unwrap().pop().unwrap();
            lib.root().join(lib.restore_trash(&trash.id).unwrap().path)
        } else {
            assert_eq!(result.changed, 1);
            lib.root().join("Biology.ink")
        };
        assert_eq!(fs::read(dir.join("extra.dat")).unwrap(), b"late");
        assert!(dir.join("book.json").exists());
    }
}

#[test]
fn startup_settles_valid_moves_alongside_incomplete_rows() {
    let (tmp, lib, run) = one();
    lib.cache
        .conn()
        .execute(
            "INSERT INTO import_files(run,name_hash,kind,version,result)
         VALUES(?1,'bad','note',X'00','pending'),(?1,'incomplete','note','','pending')",
            [&run],
        )
        .unwrap();
    interrupt_undo(&lib, &run, true);
    lib.cache
        .conn()
        .execute(
            "UPDATE import_files SET result='moving' WHERE item IS NULL",
            [],
        )
        .unwrap();
    drop(lib);
    let lib = open(&tmp);
    let moved: i64 = lib
        .cache
        .conn()
        .query_row(
            "SELECT count(*) FROM import_files WHERE result='moved'",
            [],
            |r| r.get(0),
        )
        .unwrap();
    assert_eq!(moved, 1);
    let trash = lib.list_trash().unwrap().pop().unwrap();
    lib.restore_trash(&trash.id).unwrap();
    assert!(lib.root().join("Page.md").exists());
}

#[test]
fn replaced_or_modified_notebook_parts_stay() {
    for replace in [false, true] {
        let (tmp, lib, run, _) = goodnotes();
        let path = lib.root().join("Biology.ink/book.json");
        let bytes = fs::read(&path).unwrap();
        if replace {
            fs::rename(&path, tmp.path().join("previous")).unwrap();
            fs::write(&path, &bytes).unwrap();
        } else {
            fs::write(&path, [bytes.as_slice(), b" "].concat()).unwrap();
        }
        assert_eq!(lib.undo_import(&run).unwrap().changed, 1);
        assert!(path.exists());
    }
}
