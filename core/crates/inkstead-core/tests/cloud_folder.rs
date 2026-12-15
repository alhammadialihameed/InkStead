// SPDX-License-Identifier: GPL-3.0-or-later

//! M8: a library in a cloud folder. Two devices each have their own copy of
//! the folder; `provider` plays the cloud drive and copies files between
//! them, in whatever order a test needs.

use std::fs;
use std::path::Path;
use std::sync::Arc;
use std::time::Duration;

use inkstead_core::ids::DeviceId;
use inkstead_core::{Library, OpenOptions, SortOrder};

fn open(root: &Path, data: &Path, device: &str, settle_ms: i64) -> Arc<Library> {
    Library::open_shared(
        root,
        OpenOptions {
            device_id: Some(DeviceId::parse(device).unwrap()),
            app_data_dir: Some(data.to_path_buf()),
            cloud_folder: true,
            settle_ms: Some(settle_ms),
        },
    )
    .unwrap()
}

/// Copies every file under `from` that `pick` accepts to `to`, as a
/// provider would, leaving the temporary files of atomic writes behind.
fn provider(from: &Path, to: &Path, pick: &dyn Fn(&str) -> bool) {
    fn walk(base: &Path, dir: &Path, out: &mut Vec<String>) {
        for e in fs::read_dir(dir).unwrap().flatten() {
            let p = e.path();
            if p.is_dir() {
                walk(base, &p, out);
            } else {
                out.push(p.strip_prefix(base).unwrap().to_string_lossy().into_owned());
            }
        }
    }
    let mut files = Vec::new();
    walk(from, from, &mut files);
    for rel in files {
        if rel.ends_with(".inkstead-tmp") || rel.starts_with(".inkstead/local") || !pick(&rel) {
            continue;
        }
        let target = to.join(&rel);
        fs::create_dir_all(target.parent().unwrap()).unwrap();
        let bytes = fs::read(from.join(&rel)).unwrap();
        if fs::read(&target).ok().as_deref() != Some(bytes.as_slice()) {
            fs::write(&target, bytes).unwrap();
        }
    }
}

fn names(lib: &Library) -> Vec<String> {
    lib.list_folder("", SortOrder::default())
        .unwrap()
        .into_iter()
        .map(|i| i.name)
        .collect()
}

const A: &str = "d-01JC0000000000000000000AAA";
const B: &str = "d-01JC0000000000000000000BBB";

#[test]
fn notes_from_another_device_arrive_through_the_log() {
    let (fa, fb) = (tempfile::tempdir().unwrap(), tempfile::tempdir().unwrap());
    let (da, db) = (tempfile::tempdir().unwrap(), tempfile::tempdir().unwrap());
    let a = open(fa.path(), da.path(), A, 0);
    a.create_note("", "Plan").unwrap();
    provider(fa.path(), fb.path(), &|_| true);
    let b = open(fb.path(), db.path(), B, 0);
    assert_eq!(names(&b), ["Plan"]);

    // B writes; the provider brings it all to A.
    let note = b.open_note("Plan.md").unwrap();
    let end = note.text().encode_utf16().count() as u32;
    note.replace(end, 0, "\nfrom B\n").unwrap();
    note.save().unwrap();
    b.create_note("", "Ideas").unwrap();
    provider(fb.path(), fa.path(), &|_| true);
    a.rescan().unwrap();
    assert_eq!(names(&a), ["Ideas", "Plan"]);
    assert_eq!(a.open_note("Plan.md").unwrap().text(), note.text());

    // Both write at once; each sees both edits, once.
    let na = a.open_note("Plan.md").unwrap();
    let end = na.text().encode_utf16().count() as u32;
    na.replace(end, 0, "from A\n").unwrap();
    na.save().unwrap();
    let nb = b.open_note("Plan.md").unwrap();
    nb.replace(0, 0, "top from B\n").unwrap();
    nb.save().unwrap();
    provider(fa.path(), fb.path(), &|r| r.contains(A));
    provider(fb.path(), fa.path(), &|r| r.contains(B));
    a.rescan().unwrap();
    b.rescan().unwrap();
    na.take_remote_edits().unwrap();
    nb.take_remote_edits().unwrap();
    assert_eq!(na.text(), nb.text());
    assert_eq!(na.text().matches("from A").count(), 1);
    assert_eq!(na.text().matches("top from B").count(), 1);
    // No duplicates in the tree.
    assert_eq!(names(&a), ["Ideas", "Plan"]);
}

#[test]
fn a_note_file_that_comes_before_its_log_waits() {
    let (fa, fb) = (tempfile::tempdir().unwrap(), tempfile::tempdir().unwrap());
    let (da, db) = (tempfile::tempdir().unwrap(), tempfile::tempdir().unwrap());
    let a = open(fa.path(), da.path(), A, 300);
    a.create_note("", "Plan").unwrap();
    provider(fa.path(), fb.path(), &|_| true);
    let b = open(fb.path(), db.path(), B, 300);
    let note = b.open_note("Plan.md").unwrap();
    note.replace(0, 0, "line from B\n").unwrap();
    note.save().unwrap();
    let text = note.text();

    // Only the note's file arrives at first.
    provider(fb.path(), fa.path(), &|r| r == "Plan.md");
    let status = a.rescan().unwrap();
    assert_eq!(status.waiting, ["Plan.md"]);
    assert!(
        !a.open_note("Plan.md")
            .unwrap()
            .text()
            .contains("line from B")
    );
    // Then the log; the note takes the text from it, once.
    provider(fb.path(), fa.path(), &|_| true);
    a.rescan().unwrap();
    std::thread::sleep(Duration::from_millis(400));
    let status = a.rescan().unwrap();
    assert!(status.waiting.is_empty(), "{status:?}");
    assert_eq!(a.open_note("Plan.md").unwrap().text(), text);
    assert_eq!(text.matches("line from B").count(), 1);
}

#[test]
fn an_outside_edit_that_is_still_settling_is_kept_when_the_log_brings_another() {
    let (fa, fb) = (tempfile::tempdir().unwrap(), tempfile::tempdir().unwrap());
    let (da, db) = (tempfile::tempdir().unwrap(), tempfile::tempdir().unwrap());
    let a = open(fa.path(), da.path(), A, 300);
    a.create_note("", "Plan").unwrap();
    provider(fa.path(), fb.path(), &|_| true);
    let b = open(fb.path(), db.path(), B, 300);

    // On A, the note is edited in another app; it hasn't settled yet.
    let plan = fa.path().join("Plan.md");
    fs::write(&plan, "# Plan\n\noutside edit on A\n").unwrap();
    // Meanwhile B's change to the same note arrives through its log.
    let note = b.open_note("Plan.md").unwrap();
    let end = note.text().encode_utf16().count() as u32;
    note.replace(end, 0, "\nline from B\n").unwrap();
    note.save().unwrap();
    provider(fb.path(), fa.path(), &|r| r.starts_with(".inkstead/crdt"));
    a.rescan().unwrap();
    assert!(
        fs::read_to_string(&plan)
            .unwrap()
            .contains("outside edit on A"),
        "the outside edit was written over"
    );
    // Once it settles, the note holds both.
    std::thread::sleep(Duration::from_millis(400));
    a.rescan().unwrap();
    let text = fs::read_to_string(&plan).unwrap();
    assert!(text.contains("outside edit on A"), "{text}");
    assert!(text.contains("line from B"), "{text}");
}

#[test]
fn an_open_note_does_not_write_over_an_outside_edit_that_is_settling() {
    let folder = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let a = open(folder.path(), data.path(), A, 300);
    a.create_note("", "Plan").unwrap();
    let note = a.open_note("Plan.md").unwrap();

    // Another app edits the file while the note is open in Inkstead...
    let plan = folder.path().join("Plan.md");
    std::thread::sleep(Duration::from_millis(20));
    fs::write(&plan, "# Plan\n\noutside edit\n").unwrap();
    // The app rescans when the folder changes; the edit waits to settle.
    a.rescan().unwrap();
    // ...and the person types meanwhile.
    let end = note.text().encode_utf16().count() as u32;
    note.replace(end, 0, "\ntyped in Inkstead\n").unwrap();
    note.save().unwrap();
    assert!(
        fs::read_to_string(&plan).unwrap().contains("outside edit"),
        "the outside edit was written over"
    );
    // Once it settles both are in the note and the file.
    std::thread::sleep(Duration::from_millis(400));
    a.rescan().unwrap();
    note.take_remote_edits().unwrap();
    note.save().unwrap();
    let text = fs::read_to_string(&plan).unwrap();
    assert!(text.contains("outside edit"), "{text}");
    assert!(text.contains("typed in Inkstead"), "{text}");
}

/// Every file under `dir` (skipping the decrypted copies in `unlocked/`)
/// whose bytes hold `word`.
fn holding(dir: &Path, word: &str) -> Vec<std::path::PathBuf> {
    let mut out = Vec::new();
    let mut stack = vec![dir.to_path_buf()];
    while let Some(d) = stack.pop() {
        for e in fs::read_dir(&d).unwrap().flatten() {
            let p = e.path();
            if p.is_dir() {
                if e.file_name() != "unlocked" {
                    stack.push(p);
                }
            } else if fs::read(&p)
                .unwrap()
                .windows(word.len())
                .any(|w| w == word.as_bytes())
            {
                out.push(p);
            }
        }
    }
    out
}

#[test]
fn a_device_that_receives_the_encryption_keeps_no_plain_copy() {
    let (fa, fb) = (tempfile::tempdir().unwrap(), tempfile::tempdir().unwrap());
    let (da, db) = (tempfile::tempdir().unwrap(), tempfile::tempdir().unwrap());
    let a = open(fa.path(), da.path(), A, 0);
    a.create_folder("", "Private").unwrap();
    let diary = a.create_note("Private", "Diary").unwrap().path;
    let note = a.open_note(&diary).unwrap();
    note.set_text("# Diary\n\nSaffron lighthouse.\n");
    note.save().unwrap();
    drop(note);
    provider(fa.path(), fb.path(), &|_| true);
    let b = open(fb.path(), db.path(), B, 0);
    assert_eq!(
        b.open_note(&diary).unwrap().text(),
        "# Diary\n\nSaffron lighthouse.\n"
    );

    // A encrypts the folder; the provider brings it to B and removes the
    // plain file there.
    a.set_up_encryption("correct horse battery staple", false)
        .unwrap();
    a.encrypt_item("Private").unwrap();
    assert!(holding(fa.path(), "Saffron lighthouse").is_empty());
    provider(fa.path(), fb.path(), &|_| true);
    // The provider also removes what A removed: the plain note, and A's
    // log segments that the encryption rewrote.
    fs::remove_file(fb.path().join(&diary)).unwrap();
    let a_log = format!(".inkstead/crdt/{A}");
    for e in fs::read_dir(fb.path().join(&a_log)).unwrap().flatten() {
        if !fa.path().join(&a_log).join(e.file_name()).exists() {
            fs::remove_file(e.path()).unwrap();
        }
    }
    b.rescan().unwrap();
    assert!(b.item("Private/Diary.md.age").is_ok());
    let left = holding(db.path(), "Saffron lighthouse");
    assert!(left.is_empty(), "B keeps it readable in {left:?}");
    let left = holding(fb.path(), "Saffron lighthouse");
    assert!(left.is_empty(), "B's library folder: {left:?}");
}

#[test]
fn files_not_on_the_device_are_kept() {
    let folder = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let root = folder.path();
    let a = open(root, data.path(), A, 0);
    a.create_note("", "Plan").unwrap();
    a.create_folder("", "Pictures").unwrap();
    fs::write(root.join("Pictures/Photo.png"), b"\x89PNG fake").unwrap();
    a.rescan().unwrap();

    // The provider takes them off the device and leaves stand-ins.
    fs::rename(root.join("Plan.md"), root.join(".Plan.md.icloud")).unwrap();
    fs::rename(
        root.join("Pictures/Photo.png"),
        root.join("Pictures/.Photo.png.icloud"),
    )
    .unwrap();
    let status = a.rescan().unwrap();
    assert_eq!(status.not_local, ["Pictures/Photo.png", "Plan.md"]);
    assert_eq!(names(&a), ["Pictures", "Plan"]);
    assert!(a.list_trash().unwrap().is_empty());

    // Back on the device: nothing changed.
    fs::rename(root.join(".Plan.md.icloud"), root.join("Plan.md")).unwrap();
    let status = a.rescan().unwrap();
    assert_eq!(status.not_local, ["Pictures/Photo.png"]);
    assert!(a.list_trash().unwrap().is_empty());
}

#[test]
fn outside_changes_settle_first() {
    let folder = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let root = folder.path();
    let a = open(root, data.path(), A, 300);
    a.create_note("", "Plan").unwrap();
    fs::write(root.join("New.md"), "# New\n").unwrap();
    fs::remove_file(root.join("Plan.md")).unwrap();
    let status = a.rescan().unwrap();
    assert_eq!(status.waiting, ["New.md", "Plan.md"]);
    // Not taken yet: nothing in the trash.
    assert!(a.list_trash().unwrap().is_empty());
    std::thread::sleep(Duration::from_millis(400));
    let status = a.rescan().unwrap();
    assert!(status.waiting.is_empty());
    assert_eq!(names(&a), ["New"]);
    assert_eq!(a.list_trash().unwrap().len(), 1);
}

#[test]
fn identical_writes_leave_the_file_alone() {
    let folder = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let a = open(folder.path(), data.path(), A, 0);
    a.create_note("", "Plan").unwrap();
    let path = folder.path().join("Plan.md");
    let before = fs::metadata(&path).unwrap().modified().unwrap();
    std::thread::sleep(Duration::from_millis(20));
    let note = a.open_note("Plan.md").unwrap();
    note.replace(0, 0, "x").unwrap();
    note.replace(0, 1, "").unwrap();
    note.save().unwrap();
    assert_eq!(fs::metadata(&path).unwrap().modified().unwrap(), before);
}

/// Android: the library is a working copy, and the app copies to and
/// from the picked folder as the plan says. Here the "other place" is a
/// plain folder, and the steps are done with file calls.
mod mirror {
    use super::*;
    use inkstead_core::{MirrorAction, MirrorStep, RemoteFile};

    fn list(root: &Path) -> Vec<RemoteFile> {
        fn walk(base: &Path, dir: &Path, out: &mut Vec<RemoteFile>) {
            for e in fs::read_dir(dir).unwrap().flatten() {
                let p = e.path();
                let meta = e.metadata().unwrap();
                let path = p.strip_prefix(base).unwrap().to_string_lossy().into_owned();
                out.push(RemoteFile {
                    path,
                    is_dir: meta.is_dir(),
                    size: if meta.is_dir() { 0 } else { meta.len() },
                    modified_ms: meta
                        .modified()
                        .unwrap()
                        .duration_since(std::time::UNIX_EPOCH)
                        .unwrap()
                        .as_millis() as i64,
                });
                if meta.is_dir() {
                    walk(base, &p, out);
                }
            }
        }
        let mut out = Vec::new();
        walk(root, root, &mut out);
        out
    }

    fn stat(root: &Path, path: &str) -> Option<RemoteFile> {
        list(root).into_iter().find(|f| f.path == path && !f.is_dir)
    }

    /// One mirror run between the working copy and `there`.
    fn run(lib: &Library, there: &Path) -> Vec<MirrorStep> {
        let here = lib.root().to_path_buf();
        let plan = lib.mirror_plan(&list(there), "Tablet").unwrap();
        for step in &plan {
            let (h, t) = (here.join(&step.path), there.join(&step.path));
            match step.action {
                MirrorAction::Pull => {
                    fs::create_dir_all(h.parent().unwrap()).unwrap();
                    fs::copy(&t, &h).unwrap();
                }
                MirrorAction::Push => {
                    fs::create_dir_all(t.parent().unwrap()).unwrap();
                    fs::copy(&h, &t).unwrap();
                }
                MirrorAction::DeleteHere => {
                    let _ = fs::remove_file(&h).or_else(|_| fs::remove_dir_all(&h));
                }
                MirrorAction::DeleteThere => {
                    let _ = fs::remove_file(&t).or_else(|_| fs::remove_dir_all(&t));
                }
                MirrorAction::MakeFolderHere => fs::create_dir_all(&h).unwrap(),
                MirrorAction::MakeFolderThere => fs::create_dir_all(&t).unwrap(),
                MirrorAction::KeepBoth => {
                    let copy = step.copy.as_deref().unwrap();
                    fs::copy(&h, here.join(copy)).unwrap();
                    fs::copy(&h, there.join(copy)).unwrap();
                    fs::copy(&t, &h).unwrap();
                    let pushed = MirrorStep {
                        action: MirrorAction::Push,
                        path: copy.to_owned(),
                        copy: None,
                    };
                    lib.mirror_done(&pushed, stat(there, copy).as_ref())
                        .unwrap();
                }
            }
            lib.mirror_done(step, stat(there, &step.path).as_ref())
                .unwrap();
        }
        lib.rescan().unwrap();
        plan
    }

    #[test]
    fn copies_both_ways_and_keeps_both_on_a_conflict() {
        let there = tempfile::tempdir().unwrap();
        let (wa, da) = (tempfile::tempdir().unwrap(), tempfile::tempdir().unwrap());
        let (wb, db) = (tempfile::tempdir().unwrap(), tempfile::tempdir().unwrap());
        let a = open(wa.path(), da.path(), A, 0);
        a.create_note("", "Plan").unwrap();
        a.create_folder("", "Pictures").unwrap();
        fs::write(wa.path().join("Pictures/Photo.png"), b"one").unwrap();
        a.rescan().unwrap();
        run(&a, there.path());
        assert!(there.path().join("Plan.md").is_file());
        assert!(there.path().join(format!(".inkstead/crdt/{A}")).is_dir());
        assert!(!there.path().join(".inkstead/local").exists());
        // Nothing changed: nothing to do.
        assert!(
            a.mirror_plan(&list(there.path()), "Tablet")
                .unwrap()
                .is_empty()
        );

        // A second device starts from the folder; the library comes along
        // with its id.
        fs::create_dir_all(wb.path().join(".inkstead")).unwrap();
        fs::copy(
            there.path().join(".inkstead/library.json"),
            wb.path().join(".inkstead/library.json"),
        )
        .unwrap();
        let b = open(wb.path(), db.path(), B, 0);
        run(&b, there.path());
        assert_eq!(names(&b), ["Pictures", "Plan"]);
        assert_eq!(b.id(), a.id());

        // B edits the note, both change the picture.
        let note = b.open_note("Plan.md").unwrap();
        note.replace(0, 0, "from B\n").unwrap();
        note.save().unwrap();
        std::thread::sleep(Duration::from_millis(20));
        fs::write(wb.path().join("Pictures/Photo.png"), b"two from B").unwrap();
        fs::write(wa.path().join("Pictures/Photo.png"), b"two from A").unwrap();
        run(&b, there.path());
        let plan = run(&a, there.path());
        let conflict = plan
            .iter()
            .find(|s| s.action == MirrorAction::KeepBoth)
            .expect("a conflict");
        let copy = conflict.copy.clone().unwrap();
        assert!(
            copy.starts_with("Pictures/Photo (conflict Tablet "),
            "{copy}"
        );
        assert_eq!(
            fs::read(wa.path().join("Pictures/Photo.png")).unwrap(),
            b"two from B"
        );
        assert_eq!(fs::read(wa.path().join(&copy)).unwrap(), b"two from A");
        assert_eq!(fs::read(there.path().join(&copy)).unwrap(), b"two from A");
        assert!(
            a.open_note("Plan.md")
                .unwrap()
                .text()
                .starts_with("from B\n")
        );

        // A deletes the folder; B follows.
        a.trash_item("Pictures").unwrap();
        run(&a, there.path());
        assert!(!there.path().join("Pictures").exists());
        run(&b, there.path());
        assert!(!wb.path().join("Pictures").exists());
        assert_eq!(names(&b), ["Plan"]);
    }
}

#[test]
fn a_read_before_rescan_still_separates_concurrent_lines() {
    let (fa, fb) = (tempfile::tempdir().unwrap(), tempfile::tempdir().unwrap());
    let (da, db) = (tempfile::tempdir().unwrap(), tempfile::tempdir().unwrap());
    let a = open(fa.path(), da.path(), A, 0);
    a.create_note("", "Plan").unwrap();
    let note = a.open_note("Plan.md").unwrap();
    note.set_text("# Plan\n");
    note.save().unwrap();
    drop(note);
    provider(fa.path(), fb.path(), &|_| true);
    let b = open(fb.path(), db.path(), B, 0);
    for (lib, text) in [(&a, "from A"), (&b, "from B")] {
        let note = lib.open_note("Plan.md").unwrap();
        note.replace(7, 0, text).unwrap();
        note.save().unwrap();
    }
    let a_log = format!(".inkstead/crdt/{A}/");
    let b_log = format!(".inkstead/crdt/{B}/");
    for _ in 0..2 {
        provider(fa.path(), fb.path(), &|path| path.starts_with(&a_log));
        provider(fb.path(), fa.path(), &|path| path.starts_with(&b_log));
        for lib in [&a, &b] {
            let text = lib.open_note("Plan.md").unwrap().text();
            assert!(
                text.contains("from A") && text.contains("from B"),
                "{text:?}"
            );
            lib.rescan().unwrap();
        }
    }
    let text = a.open_note("Plan.md").unwrap().text();
    assert_eq!(text, b.open_note("Plan.md").unwrap().text());
    assert_eq!(text.lines().count(), 3, "{text:?}");
    assert!(text.lines().any(|line| line == "from A"), "{text:?}");
    assert!(text.lines().any(|line| line == "from B"), "{text:?}");
}

#[test]
fn offline_edits_survive_restart_reconnection_and_replayed_logs() {
    let (fa, fb) = (tempfile::tempdir().unwrap(), tempfile::tempdir().unwrap());
    let (da, db) = (tempfile::tempdir().unwrap(), tempfile::tempdir().unwrap());
    {
        let a = open(fa.path(), da.path(), A, 0);
        a.create_note("", "Plan").unwrap();
        let note = a.open_note("Plan.md").unwrap();
        note.set_text("shared");
        note.save().unwrap();
        provider(fa.path(), fb.path(), &|_| true);
    }
    let replicas = [(fa.path(), da.path(), A), (fb.path(), db.path(), B)];
    for ((root, data, device), (offset, edit)) in
        replicas.into_iter().zip([(0, "first "), (6, " last")])
    {
        let lib = open(root, data, device, 0);
        let note = lib.open_note("Plan.md").unwrap();
        assert_eq!(note.text(), "shared");
        note.replace(offset, 0, edit).unwrap();
        note.save().unwrap();
    }
    for _ in 0..2 {
        provider(fa.path(), fb.path(), &|path| path.contains(A));
        provider(fb.path(), fa.path(), &|path| path.contains(B));
        for (root, data, device) in replicas {
            let lib = open(root, data, device, 0);
            lib.rescan().unwrap();
            assert_eq!(
                lib.open_note("Plan.md").unwrap().text(),
                "first shared last"
            );
            assert_eq!(names(&lib), ["Plan"]);
        }
    }
}
