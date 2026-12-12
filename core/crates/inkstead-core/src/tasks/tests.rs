// SPDX-License-Identifier: GPL-3.0-or-later

use super::*;
use crate::library::{Library, OpenOptions};

fn lib() -> (tempfile::TempDir, tempfile::TempDir, Library) {
    test_library(false)
}

fn test_library(cloud_folder: bool) -> (tempfile::TempDir, tempfile::TempDir, Library) {
    let dir = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let lib = Library::open_with(
        dir.path(),
        OpenOptions {
            device_id: None,
            app_data_dir: Some(data.path().to_owned()),
            cloud_folder,
            ..Default::default()
        },
    )
    .unwrap();
    (dir, data, lib)
}

fn write(lib: &Library, parent: &str, title: &str, text: &str) -> String {
    let item = lib.create_note(parent, title).unwrap();
    let note = lib.open_note(&item.path).unwrap();
    note.set_text(text);
    note.save().unwrap();
    item.path
}

#[test]
fn markdown_tasks_and_filters() {
    let (_d, _a, lib) = lib();
    lib.create_folder("", "School").unwrap();
    let p = write(
        &lib,
        "School",
        "Plan",
        "# Plan\n- [ ] Read #bio ⏫ 📅 2026-10-25\n- [x] Old ✅ 2026-10-01\n```\n- [ ] in code\n```\n- [ ] Call [due:: 2026-10-20]\n- [ ] Read #bio ⏫ 📅 2026-10-25\n",
    );
    let all = lib.tasks(&TaskFilter::default()).unwrap();
    assert_eq!(all.len(), 3);
    assert_eq!(all[0].text, "Call");
    assert_eq!(all[0].due.as_deref(), Some("2026-10-20"));
    assert_ne!(all[1].id, all[2].id, "repeated text gets its own id");
    let done = lib
        .tasks(&TaskFilter {
            include_done: true,
            ..TaskFilter::default()
        })
        .unwrap();
    assert_eq!(done.len(), 4);
    let bio = lib
        .tasks(&TaskFilter {
            tags: vec!["#bio".into()],
            priorities: vec![2],
            folders: vec!["School".into()],
            ..TaskFilter::default()
        })
        .unwrap();
    assert_eq!(bio.len(), 2);
    assert_eq!(bio[0].path, p);
    let q = lib
        .tasks(&TaskFilter {
            query: "cal".into(),
            ..TaskFilter::default()
        })
        .unwrap();
    assert_eq!(q.len(), 1);
    // Ids stay when other lines change.
    let id = q[0].id.clone();
    let note = lib.open_note(&p).unwrap();
    note.insert(0, "Intro\n").unwrap();
    note.save().unwrap();
    let again = lib.tasks(&TaskFilter::default()).unwrap();
    assert!(again.iter().any(|t| t.id == id && t.line == 7));
}

#[test]
fn completing_and_recurring() {
    let (dir, _a, lib) = lib();
    let p = write(
        &lib,
        "",
        "Habits",
        "- [ ] Water plants 🔁 every week ⏳ 2026-10-24 📅 2026-10-25 (@2026-10-25 09:00)\n- [ ] Plain\n",
    );
    let tasks = lib.tasks(&TaskFilter::default()).unwrap();
    let water = tasks.iter().find(|t| t.text == "Water plants").unwrap();
    let next = lib.set_task_done(&water.id, true).unwrap().unwrap();
    assert_eq!(next.due.as_deref(), Some("2026-11-01"));
    assert_eq!(next.scheduled.as_deref(), Some("2026-10-31"));
    assert_eq!(next.reminder.as_deref(), Some("2026-11-01 09:00"));
    assert!(!next.done);
    let text = std::fs::read_to_string(dir.path().join(&p)).unwrap();
    let today = date_after(0);
    assert_eq!(
        text,
        format!(
            "- [ ] Water plants 🔁 every week ⏳ 2026-10-31 📅 2026-11-01 (@2026-11-01 09:00)\n- [x] Water plants 🔁 every week ⏳ 2026-10-24 📅 2026-10-25 (@2026-10-25 09:00) ✅ {today}\n- [ ] Plain\n"
        )
    );
    let plain = lib
        .tasks(&TaskFilter::default())
        .unwrap()
        .into_iter()
        .find(|t| t.text == "Plain")
        .unwrap();
    assert!(lib.set_task_done(&plain.id, true).unwrap().is_none());
    assert!(lib.set_task_done(&plain.id, false).unwrap().is_none());
    let text = std::fs::read_to_string(dir.path().join(&p)).unwrap();
    assert!(text.ends_with("- [ ] Plain\n"));
    // Fields.
    lib.set_task_fields(
        &plain.id,
        &TaskFields {
            due: Some("2026-12-01".into()),
            priority: 1,
            reminder: Some("2026-12-01 08:30 Europe/Amsterdam".into()),
            ..TaskFields::default()
        },
    )
    .unwrap();
    let text = std::fs::read_to_string(dir.path().join(&p)).unwrap();
    assert!(
        text.ends_with("- [ ] Plain 🔺 📅 2026-12-01 (@2026-12-01 08:30 Europe/Amsterdam)\n"),
        "{text}"
    );
    // Later: the new time goes into the file, in the reminder's zone.
    let until = reminder_time("2026-12-02 10:00 Europe/Amsterdam", "09:00").unwrap();
    lib.snooze_task(&plain.id, until).unwrap();
    let text = std::fs::read_to_string(dir.path().join(&p)).unwrap();
    assert!(
        text.contains("(@2026-12-02 10:00 Europe/Amsterdam)"),
        "{text}"
    );
}

#[test]
fn reminders_are_stable_and_limited() {
    let (_d, _a, lib) = lib();
    let mut text = String::new();
    for i in 0..80 {
        text.push_str(&format!(
            "- [ ] Task {i} (@2030-01-{:02} 09:00 UTC)\n",
            1 + i % 28
        ));
    }
    text.push_str("- [ ] Fixed zone (@2030-03-01 09:00 Asia/Baghdad)\n- [ ] Offset (@2030-03-01 09:00 +01:00)\n- [ ] Past (@2020-01-01 09:00 UTC)\n- [x] Done (@2030-01-01 09:00 UTC)\n");
    write(&lib, "", "Many", &text);
    let from = reminder_time("2026-01-01 00:00 UTC", "09:00").unwrap();
    let r = lib.reminders(from, 64).unwrap();
    assert_eq!(r.len(), 64);
    assert!(r.windows(2).all(|w| w[0].fire_at_ms <= w[1].fire_at_ms));
    assert_eq!(
        r[0].fire_at_ms,
        reminder_time("2030-01-01 09:00 UTC", "").unwrap()
    );
    let again = lib.reminders(from, 64).unwrap();
    assert_eq!(r, again);
    let all = lib.reminders(from, 1000).unwrap();
    assert_eq!(all.len(), 82);
    let baghdad = all.iter().find(|x| x.title == "Fixed zone").unwrap();
    // Baghdad is UTC+3 all year.
    assert_eq!(
        baghdad.fire_at_ms,
        reminder_time("2030-03-01 06:00 UTC", "").unwrap()
    );
    let offset = all.iter().find(|x| x.title == "Offset").unwrap();
    assert_eq!(
        offset.fire_at_ms,
        reminder_time("2030-03-01 08:00 UTC", "").unwrap()
    );
    assert_eq!(baghdad.body, "Many");
    assert!(baghdad.id.starts_with("r2-"));
    assert_eq!(
        baghdad.id,
        reminder_id(lib.id(), &baghdad.task_id, baghdad.fire_at_ms)
    );
    // The id before R-15, for the apps' move: the same formula as before.
    assert_eq!(
        baghdad.legacy_id,
        legacy_reminder_id(&baghdad.path, "Fixed zone", baghdad.fire_at_ms)
    );
    assert!(baghdad.legacy_id.starts_with("r-"));
    assert_eq!(baghdad.library_id, lib.id());
}

/// R-15: the same task in two libraries, or twice in one note at the same time, never shares a reminder id; the same
/// task, library and time keep theirs after a reopen.
#[test]
fn reminder_ids_are_per_library_and_task() {
    let line = "- [ ] Water plants (@2030-01-01 09:00 UTC)\n";
    let (dir, data, a) = lib();
    write(&a, "", "Home", &format!("{line}{line}"));
    let (_d2, _a2, b) = lib();
    write(&b, "", "Home", line);
    let from = reminder_time("2026-01-01 00:00 UTC", "09:00").unwrap();
    let in_a = a.reminders(from, 10).unwrap();
    let in_b = b.reminders(from, 10).unwrap();
    assert_eq!(in_a.len(), 2);
    assert_eq!(in_b.len(), 1);
    // Two identical tasks in one note: two ids (they had one before).
    assert_ne!(in_a[0].id, in_a[1].id);
    assert_eq!(in_a[0].legacy_id, in_a[1].legacy_id);
    // The same task in another library: another id.
    let same_task = in_a.iter().find(|r| r.task_id == in_b[0].task_id).unwrap();
    assert_ne!(same_task.id, in_b[0].id);
    assert_eq!(same_task.legacy_id, in_b[0].legacy_id);
    // A reopen keeps them.
    drop(a);
    let again = Library::open_with(
        dir.path(),
        OpenOptions {
            device_id: None,
            app_data_dir: Some(data.path().to_owned()),
            ..Default::default()
        },
    )
    .unwrap();
    let mut before: Vec<String> = in_a.iter().map(|r| r.id.clone()).collect();
    let mut after: Vec<String> = again
        .reminders(from, 10)
        .unwrap()
        .into_iter()
        .map(|r| r.id)
        .collect();
    before.sort();
    after.sort();
    assert_eq!(before, after);
}

#[test]
fn reminder_task_fits_under_the_enum_variant_size_limit() {
    let size = std::mem::size_of::<ReminderTask>();
    assert!(size <= 200, "ReminderTask takes {size} bytes");
}

/// R-15: a reminder from another library is never acted on in the open one.
#[test]
fn a_reminder_from_another_library_is_not_acted_on() {
    let (_d, _a, lib) = lib();
    write(
        &lib,
        "",
        "Home",
        "- [ ] Water plants (@2030-01-01 09:00 UTC)\n",
    );
    let from = reminder_time("2026-01-01 00:00 UTC", "09:00").unwrap();
    let r = lib.reminders(from, 10).unwrap().remove(0);
    assert!(matches!(
        lib.reminder_task("another-library", &r.task_id).unwrap(),
        ReminderTask::WrongLibrary
    ));
    assert!(matches!(
        lib.reminder_task(&r.library_id, &r.task_id).unwrap(),
        ReminderTask::Found(t) if t.id == r.task_id
    ));
    assert!(matches!(
        lib.reminder_task(&r.library_id, "t-gone").unwrap(),
        ReminderTask::Gone
    ));
    // Nothing was done in the open library.
    assert!(!lib.tasks(&TaskFilter::default()).unwrap()[0].done);
}

#[test]
fn a_task_completed_after_scheduling_is_found_as_done() {
    let (_d, _a, lib) = lib();
    write(
        &lib,
        "",
        "Home",
        "- [ ] Water plants (@2030-01-01 09:00 UTC)\n",
    );
    let reminder = lib.reminders(0, 10).unwrap().remove(0);
    lib.set_task_done(&reminder.task_id, true).unwrap();
    let result = lib
        .reminder_task(&reminder.library_id, &reminder.task_id)
        .unwrap();
    assert!(
        matches!(&result, ReminderTask::Found(task) if task.id == reminder.task_id && task.done),
        "{result:?}"
    );
}

#[test]
fn a_notebook_label_edit_keeps_the_reminder_id() {
    let (_d, _a, lib) = lib();
    let item = lib.create_notebook_in("", "Lab").unwrap();
    let book = lib
        .open_notebook(&crate::NotebookId::parse(item.notebook_id.as_deref().unwrap()).unwrap())
        .unwrap();
    let page = book.page_ids()[0].clone();
    let editor = book.open_editor(&page).unwrap();
    let label = {
        let mut ed = editor.lock().unwrap();
        ed.add_object(
            r#"{"type":"checkbox","x":40,"y":120,"w":14,"h":14,"task":{"reminder":"2030-01-01 09:00 UTC"}}"#,
        )
        .unwrap();
        let label = ed
            .add_object(r#"{"type":"text","x":60,"y":116,"w":150,"md":"Email Sara"}"#)
            .unwrap();
        ed.save().unwrap();
        label
    };
    let from = reminder_time("2026-01-01 00:00 UTC", "").unwrap();
    let before = lib.reminders(from, 10).unwrap().remove(0);
    {
        let mut ed = editor.lock().unwrap();
        ed.update_object(&label.id, r#"{"md":"Email Sam"}"#)
            .unwrap();
        ed.save().unwrap();
    }
    let after = lib.reminders(from, 10).unwrap().remove(0);
    assert_eq!(before.title, "Email Sara");
    assert_eq!(after.title, "Email Sam");
    assert_eq!(before.task_id, after.task_id);
    assert_eq!(before.fire_at_ms, after.fire_at_ms);
    assert_eq!(before.id, after.id);
    assert_ne!(before.legacy_id, after.legacy_id);
}

#[test]
fn changing_the_fire_time_changes_the_reminder_id() {
    let (_d, _a, lib) = lib();
    let (_, before) = notebook_reminder(&lib);
    let new_time = "2030-01-01 10:00 UTC";
    lib.set_task_fields(
        &before.task_id,
        &TaskFields {
            reminder: Some(new_time.into()),
            ..TaskFields::default()
        },
    )
    .unwrap();
    let from = reminder_time("2026-01-01 00:00 UTC", "").unwrap();
    let after = lib.reminders(from, 10).unwrap().remove(0);
    assert_eq!(before.task_id, after.task_id);
    assert_eq!(after.fire_at_ms, reminder_time(new_time, "").unwrap());
    assert_ne!(before.fire_at_ms, after.fire_at_ms);
    assert_ne!(before.id, after.id);
}

#[test]
fn a_reminder_keeps_its_pre_r15_id_for_migration() {
    let (_d, _a, lib) = lib();
    write(
        &lib,
        "",
        "Home",
        "- [ ] Water plants (@2030-01-01 09:00 UTC)\n",
    );
    let from = reminder_time("2026-01-01 00:00 UTC", "").unwrap();
    let reminder = lib.reminders(from, 10).unwrap().remove(0);
    assert_eq!(reminder.legacy_id, "r-7b5146f18b31526968a120b3");
}

#[test]
fn todo_txt_through_the_library() {
    let (dir, _a, lib) = lib();
    std::fs::write(
        dir.path().join("todo.txt"),
        "\u{FEFF}(A) Call Mom +Family\r\nWater plants due:2026-10-20 rec:+1w\r\n",
    )
    .unwrap();
    // A file from before M6: reconcile records it as a text item.
    lib.reindex().ok();
    let tasks = lib.tasks(&TaskFilter::default()).unwrap();
    assert_eq!(tasks.len(), 2);
    let water = tasks.iter().find(|t| t.text.starts_with("Water")).unwrap();
    assert_eq!(water.source, "todotxt");
    assert_eq!(water.recurrence.as_deref(), Some("+1w"));
    let next = lib.set_task_done(&water.id, true).unwrap().unwrap();
    assert_eq!(next.due.as_deref(), Some("2026-10-27"));
    let text = std::fs::read_to_string(dir.path().join("todo.txt")).unwrap();
    let today = date_after(0);
    assert_eq!(
        text,
        format!(
            "\u{FEFF}(A) Call Mom +Family\r\nx {today} Water plants due:2026-10-20 rec:+1w\r\nWater plants due:2026-10-27 rec:+1w\r\n"
        )
    );
    lib.todo_add("todo.txt", "(B) New thing @home").unwrap();
    lib.todo_complete("todo.txt", 0).unwrap();
    assert_eq!(lib.todo_archive("todo.txt", "").unwrap(), 2);
    let text = std::fs::read_to_string(dir.path().join("todo.txt")).unwrap();
    assert_eq!(
        text,
        format!("\u{FEFF}Water plants due:2026-10-27 rec:+1w\r\n(B) {today} New thing @home\r\n")
    );
    let done = std::fs::read_to_string(dir.path().join("done.txt")).unwrap();
    assert!(done.contains("Call Mom +Family pri:A"));
    assert_eq!(lib.item("todo.txt").unwrap().kind, ItemKind::Text);
    // Opened as a note, it is the same text.
    let note = lib.open_note("todo.txt").unwrap();
    assert_eq!(note.text(), text);
}

#[test]
fn calendar_and_agenda() {
    let (dir, _a, lib) = lib();
    lib.calendar_generate_year("calendar.txt", 2026).unwrap();
    lib.calendar_add("calendar.txt", "2026-10-26", "10-12 lecture @B1")
        .unwrap();
    let days = lib
        .calendar_days("calendar.txt", "2026-10-25", "2026-10-31")
        .unwrap();
    assert_eq!(days.len(), 7);
    assert_eq!(days[1].items[0].place.as_deref(), Some("B1"));
    write(
        &lib,
        "",
        "Work",
        "- [ ] Report 📅 2026-10-26 (@2026-10-26 08:00)\n",
    );
    let agenda = lib.agenda("2026-10-25", "2026-10-31").unwrap();
    assert_eq!(agenda.len(), 2);
    assert_eq!(agenda[0].start.as_deref(), Some("08:00"));
    assert_eq!(agenda[1].source, "calendar");
    let text = std::fs::read_to_string(dir.path().join("calendar.txt")).unwrap();
    assert_eq!(text.lines().count(), 365);
    lib.calendar_sort_merge("calendar.txt").unwrap();
}

#[test]
fn checklist_toggle_order() {
    let text = "- [ ] Milk\n- [ ] Eggs\n  - free range\n- [ ] Bread\n- [x] Tea\n\nAfter\n";
    let out = checklist_toggle_text(text, 0, None).unwrap();
    assert_eq!(
        out,
        "- [ ] Eggs\n  - free range\n- [ ] Bread\n- [x] Milk\n- [x] Tea\n\nAfter\n"
    );
    let out = checklist_toggle_text(&out, 0, None).unwrap();
    assert_eq!(
        out,
        "- [ ] Bread\n- [x] Eggs\n  - free range\n- [x] Milk\n- [x] Tea\n\nAfter\n"
    );
    // Unticking moves it back after the open items.
    let out = checklist_toggle_text(&out, 3, None).unwrap();
    assert_eq!(
        out,
        "- [ ] Bread\n- [ ] Milk\n- [x] Eggs\n  - free range\n- [x] Tea\n\nAfter\n"
    );
    let (_d, _a, lib) = lib();
    let item = lib.new_checklist("", "Shopping").unwrap();
    let text = std::fs::read_to_string(_d.path().join(&item.path)).unwrap();
    assert_eq!(text, "---\nchecklist: true\n---\n# Shopping\n\n- [ ] \n");
    lib.checklist_toggle(&item.path, 5).unwrap();
    let text = std::fs::read_to_string(_d.path().join(&item.path)).unwrap();
    assert!(text.ends_with("- [x] \n"));
}

#[test]
fn text_files_sync_between_libraries() {
    let (a_dir, _ad, a) = lib();
    std::fs::write(a_dir.path().join("notes.txt"), "line one\r\n").unwrap();
    std::fs::write(
        a_dir.path().join("Books.base"),
        "views:\n  - type: table\n    name: All\n",
    )
    .unwrap();
    a.reindex().ok();
    let n = a.open_note("notes.txt").unwrap();
    n.insert(n.len_utf16(), "line two\r\n").unwrap();
    n.save().unwrap();
    let (b_dir, _b_data, b) = replica(a_dir.path());
    send(&a, &b);
    assert_eq!(
        std::fs::read_to_string(b_dir.path().join("notes.txt")).unwrap(),
        "line one\r\nline two\r\n"
    );
    assert!(b_dir.path().join("Books.base").is_file());
    // Both edit, then they meet.
    let nb = b.open_note("notes.txt").unwrap();
    nb.insert(0, "from b\r\n").unwrap();
    nb.save().unwrap();
    n.insert(n.len_utf16(), "from a\r\n").unwrap();
    n.save().unwrap();
    drop((n, nb));
    send(&a, &b);
    send(&b, &a);
    for dir in [&a_dir, &b_dir] {
        assert_eq!(
            std::fs::read_to_string(dir.path().join("notes.txt")).unwrap(),
            "from b\r\nline one\r\nline two\r\nfrom a\r\n"
        );
    }
    assert_eq!(b.item("notes.txt").unwrap().kind, ItemKind::Text);
}

#[test]
#[ignore = "timing: run with --release -- --ignored"]
fn five_thousand_tasks_from_a_thousand_files() {
    let (dir, _a, lib) = lib();
    for f in 0..1000 {
        let sub = format!("F{}", f % 20);
        std::fs::create_dir_all(dir.path().join(&sub)).unwrap();
        let mut text = format!("# Note {f}\n\nSome text about things.\n\n");
        for t in 0..5 {
            text.push_str(&format!(
                "- [ ] Task {f}-{t} #tag{} ⏫ 📅 2026-11-{:02}\n",
                t % 3,
                1 + (f + t) % 28
            ));
        }
        std::fs::write(dir.path().join(&sub).join(format!("n{f}.md")), text).unwrap();
    }
    lib.reindex().ok();
    let start = std::time::Instant::now();
    let tasks = lib.tasks(&TaskFilter::default()).unwrap();
    let cold = start.elapsed().as_secs_f64() * 1000.0;
    let start = std::time::Instant::now();
    let again = lib
        .tasks(&TaskFilter {
            tags: vec!["tag1".into()],
            ..TaskFilter::default()
        })
        .unwrap();
    let warm = start.elapsed().as_secs_f64() * 1000.0;
    eprintln!("tasks: 5,000 from 1,000 files: {cold:.1} ms cold, {warm:.1} ms filtered again");
    assert_eq!(tasks.len(), 5000);
    assert!(!again.is_empty());
    assert!(cold < 500.0, "{cold} ms");
}

#[test]
fn notebook_checkboxes_take_the_text_beside_them() {
    let page = br##"{"format":"inkj","version":1,"page":{"id":"p-1","width":595,"height":842},
      "objects":[
        {"type":"checkbox","id":"o-a","x":40,"y":100,"w":14,"h":14,"checked":false,"label":[]},
        {"type":"text","id":"o-t","x":60,"y":96,"w":200,"h":null,"md":"Buy **milk**"},
        {"type":"checkbox","id":"o-b","x":40,"y":140,"w":14,"h":14,"checked":true,"label":[],"task":{"due":"2026-11-02"}},
        {"type":"checkbox","id":"o-c","x":40,"y":180,"w":14,"h":14,"label":["s-9"]},
        {"type":"checkbox","id":"o-d","x":40,"y":400,"w":14,"h":14},
        {"type":"text","id":"o-far","x":400,"y":396,"w":100,"md":"far away"}
      ]}"##;
    let words = br#"{"format":"inkstead-text/1","words":[
        {"text":"call","bbox":[62,138,90,156],"strokes":["s-1"]},
        {"text":"mum","bbox":[95,138,130,156],"strokes":["s-2"]},
        {"text":"elsewhere","bbox":[300,600,360,620],"strokes":["s-3"]},
        {"text":"dentist","bbox":[62,178,110,196],"strokes":["s-9"]}
      ]}"#;
    let tasks = notebook_page_tasks("Plan.ink", "p-1", page, Some("2026-10-27"), Some(words));
    let by = |id: &str| {
        tasks
            .iter()
            .find(|t| t.object_id.as_deref() == Some(id))
            .unwrap()
    };
    // A text box on the line, its Markdown stripped.
    assert_eq!(by("o-a").text, "Buy milk");
    // The page's day is the scheduled date, unless the box has its own.
    assert_eq!(by("o-a").scheduled.as_deref(), Some("2026-10-27"));
    assert_eq!(by("o-a").due, None);
    // Recognized handwriting on the line, in reading order.
    assert_eq!(by("o-b").text, "call mum");
    assert_eq!(by("o-b").due.as_deref(), Some("2026-11-02"));
    assert_eq!(by("o-b").scheduled, None);
    // The strokes the box names as its label.
    assert_eq!(by("o-c").text, "dentist");
    // Nothing near: no title (the apps show "Checkbox").
    assert_eq!(by("o-d").text, "");
    // Without a page day there is no date.
    let plain = notebook_tasks("Plan.ink", "p-1", page);
    assert!(plain.iter().all(|t| t.scheduled.is_none()));
    assert_eq!(plain[0].text, "Buy milk");

    // Right to left: Arabic text to the left of the box.
    let rtl = r##"{"format":"inkj","version":1,"page":{"id":"p-2","width":595,"height":842},
      "objects":[
        {"type":"checkbox","id":"o-r","x":540,"y":100,"w":14,"h":14},
        {"type":"text","id":"o-t","x":330,"y":96,"w":200,"md":"اشترِ الحليب"}
      ]}"##;
    assert_eq!(
        notebook_tasks("A.ink", "p-2", rtl.as_bytes())[0].text,
        "اشترِ الحليب"
    );
    // Two boxes on one line: each gets its own text only.
    let two = br##"{"format":"inkj","version":1,"page":{"id":"p-3","width":595,"height":842},
      "objects":[
        {"type":"checkbox","id":"o-1","x":40,"y":100,"w":14,"h":14},
        {"type":"checkbox","id":"o-2","x":200,"y":100,"w":14,"h":14}
      ]}"##;
    let w2 = br#"{"words":[
        {"text":"one","bbox":[60,98,90,116]},
        {"text":"two","bbox":[220,98,250,116]}]}"#;
    let t2 = notebook_page_tasks("A.ink", "p-3", two, None, Some(w2));
    assert_eq!(t2[0].text, "one");
    assert_eq!(t2[1].text, "two");
}

#[test]
fn checkboxes_on_a_planner_day_show_today() {
    let (_d, _a, lib) = lib();
    let today = date_after(0);
    let item = lib
        .create_planner(
            "",
            &crate::planner::PlannerSpec {
                title: "Week".into(),
                from: today.clone(),
                to: date_after(2),
                pages: vec!["day".into()],
                ..Default::default()
            },
        )
        .unwrap();
    let book = lib
        .open_notebook(&crate::NotebookId::parse(item.notebook_id.as_deref().unwrap()).unwrap())
        .unwrap();
    let page = crate::ids::PageId::parse(&book.planner_page(&today).unwrap()).unwrap();
    {
        let editor = book.open_editor(&page).unwrap();
        let mut ed = editor.lock().unwrap();
        ed.add_object(r#"{"type":"checkbox","x":330,"y":120,"w":14,"h":14}"#)
            .unwrap();
        ed.add_object(r#"{"type":"text","x":350,"y":116,"w":150,"md":"Hand in essay"}"#)
            .unwrap();
        ed.save().unwrap();
    }
    let tasks = lib.tasks(&TaskFilter::default()).unwrap();
    let t = tasks.iter().find(|t| t.source == "notebook").unwrap();
    assert_eq!(t.text, "Hand in essay");
    assert_eq!(t.scheduled.as_deref(), Some(today.as_str()));
    assert_eq!(t.page_id.as_deref(), Some(page.as_str()));
    // Today's agenda (the Today screen) has it.
    let agenda = lib.agenda(&today, &today).unwrap();
    assert!(
        agenda
            .iter()
            .any(|a| a.source == "notebook" && a.title == "Hand in essay"),
        "{agenda:?}"
    );
}

#[test]
fn a_notebook_checkbox_takes_a_date_reminder_repeat_and_priority() {
    let (_d, _a, lib) = lib();
    let item = lib.create_notebook_in("", "Lab").unwrap();
    let book = lib
        .open_notebook(&crate::NotebookId::parse(item.notebook_id.as_deref().unwrap()).unwrap())
        .unwrap();
    let page = book.page_ids()[0].clone();
    {
        let editor = book.open_editor(&page).unwrap();
        let mut ed = editor.lock().unwrap();
        ed.add_object(r#"{"type":"checkbox","x":40,"y":120,"w":14,"h":14}"#)
            .unwrap();
        ed.add_object(r#"{"type":"text","x":60,"y":116,"w":150,"md":"Email Sara"}"#)
            .unwrap();
        ed.save().unwrap();
    }
    drop(book);
    let find = |lib: &Library| {
        lib.tasks(&TaskFilter::default())
            .unwrap()
            .into_iter()
            .find(|t| t.source == "notebook")
            .unwrap()
    };
    let t = find(&lib);
    let fields = TaskFields {
        due: Some("2026-11-20".into()),
        recurrence: Some("every week".into()),
        reminder: Some("2026-11-20 16:00".into()),
        priority: 2,
        ..TaskFields::default()
    };
    lib.set_task_fields(&t.id, &fields).unwrap();
    let t = find(&lib);
    assert_eq!(t.text, "Email Sara");
    assert_eq!(t.due.as_deref(), Some("2026-11-20"));
    assert_eq!(t.recurrence.as_deref(), Some("every week"));
    assert_eq!(t.reminder.as_deref(), Some("2026-11-20 16:00"));
    assert_eq!(t.priority, 2);
    // Clearing takes them off again.
    lib.set_task_fields(&t.id, &TaskFields::default()).unwrap();
    let t = find(&lib);
    assert_eq!(
        (t.due, t.reminder, t.recurrence, t.priority),
        (None, None, None, 0)
    );
}

/// Makes `path` unreadable for this user; false when it stays readable (running as root), and the test can't count.
#[cfg(unix)]
fn make_unreadable(path: &std::path::Path) -> bool {
    use std::os::unix::fs::PermissionsExt;
    std::fs::set_permissions(path, std::fs::Permissions::from_mode(0o000)).unwrap();
    if std::fs::read_dir(path).is_ok() || std::fs::read(path).is_ok() {
        eprintln!(
            "SKIPPED (doesn't count): {} stays readable for this user.",
            path.display()
        );
        let _ = std::fs::set_permissions(path, std::fs::Permissions::from_mode(0o755));
        return false;
    }
    true
}

#[cfg(unix)]
fn make_readable(path: &std::path::Path, mode: u32) {
    use std::os::unix::fs::PermissionsExt;
    std::fs::set_permissions(path, std::fs::Permissions::from_mode(mode)).unwrap();
}

/// R-14: a note that can't be read is reported, next to one that can, and its empty read isn't cached.
#[cfg(unix)]
#[test]
fn a_note_that_cannot_be_read_is_reported_and_never_cached_as_empty() {
    let (dir, _a, lib) = lib();
    let gone = write(
        &lib,
        "",
        "Plans",
        "- [ ] Call the dentist (@2030-01-01 09:00 UTC)\n",
    );
    write(
        &lib,
        "",
        "Other",
        "- [ ] Buy bread (@2030-01-02 09:00 UTC)\n",
    );
    let abs = dir.path().join(&gone);
    if !make_unreadable(&abs) {
        return;
    }
    let from = reminder_time("2026-01-01 00:00 UTC", "09:00").unwrap();
    let list = lib.reminders_checked(from, 64).unwrap();
    make_readable(&abs, 0o644);
    assert_eq!(
        list.unread,
        vec![Unread {
            path: gone.clone(),
            reason: UnreadReason::Unreadable
        }]
    );
    assert_eq!(list.reminders.len(), 1);
    assert_eq!(list.reminders[0].title, "Buy bread");
    // Readable again, with the same time and size: its tasks are back.
    let again = lib.reminders_checked(from, 64).unwrap();
    assert!(again.unread.is_empty());
    assert_eq!(again.reminders.len(), 2);
}

/// R-14: a folder that can't be listed is reported, not left out quietly.
#[cfg(unix)]
#[test]
fn a_folder_that_cannot_be_read_is_reported() {
    let (dir, _a, lib) = lib();
    lib.create_folder("", "School").unwrap();
    write(
        &lib,
        "School",
        "Week",
        "- [ ] Hand in (@2030-01-01 09:00 UTC)\n",
    );
    let abs = dir.path().join("School");
    require_permission_denied(make_unreadable(&abs));
    let list = lib.tasks_checked(&TaskFilter::default());
    make_readable(&abs, 0o755);
    let list = list.unwrap();
    assert_eq!(
        list.unread,
        vec![Unread {
            path: "School".into(),
            reason: UnreadReason::Folder,
        }]
    );
}

#[test]
fn a_missing_filter_root_is_reported_by_the_checked_walk() {
    let (_dir, _data, lib) = lib();
    let (scanned, unread) = lib.walk_checked("Missing").unwrap();
    assert!(scanned.is_empty());
    assert_eq!(unread, vec!["Missing"]);
    assert!(lib.walk("Missing").unwrap().is_empty());

    let list = lib
        .tasks_checked(&TaskFilter {
            folders: vec!["Missing".into()],
            ..TaskFilter::default()
        })
        .unwrap();
    assert!(list.tasks.is_empty());
    assert_eq!(
        list.unread,
        vec![Unread {
            path: "Missing".into(),
            reason: UnreadReason::Folder,
        }]
    );
}

#[cfg(unix)]
#[test]
fn an_unreadable_library_root_covers_every_reminder() {
    let (dir, _data, lib) = lib();
    lib.create_folder("", "School").unwrap();
    let path = write(
        &lib,
        "School",
        "Week",
        "- [ ] Hand in (@2030-01-01 09:00 UTC)\n",
    );
    let reminder = lib.reminders_checked(0, 10).unwrap().reminders.remove(0);
    assert_eq!(reminder.path, path);

    require_permission_denied(make_unreadable(dir.path()));
    let list = lib.reminders_checked(0, 10);
    make_readable(dir.path(), 0o755);
    let list = list.unwrap();
    assert!(list.reminders.is_empty());
    assert_eq!(
        list.unread,
        vec![Unread {
            path: String::new(),
            reason: UnreadReason::Folder,
        }]
    );
    assert!(paths::is_within(&reminder.path, &list.unread[0].path));
}

/// R-14 (REM-12): an encrypted note isn't read here, and counts as protected, not as "no tasks".
#[test]
fn an_encrypted_note_counts_as_protected() {
    let (_d, _a, lib) = lib();
    let path = write(&lib, "", "Diary", "- [ ] Private (@2030-01-01 09:00 UTC)\n");
    lib.set_up_encryption("correct horse battery staple", false)
        .unwrap();
    let sealed = lib.encrypt_item(&path).unwrap();
    let list = lib.tasks_checked(&TaskFilter::default()).unwrap();
    assert!(list.tasks.is_empty());
    assert_eq!(
        list.unread,
        vec![Unread {
            path: sealed.path,
            reason: UnreadReason::Protected
        }]
    );
}

/// R-14: an encrypted notebook isn't read here, and counts as protected.
#[test]
fn an_encrypted_notebook_counts_as_protected() {
    let (_d, _a, lib) = lib();
    let book = lib.create_notebook("Private").unwrap();
    lib.set_up_encryption("correct horse battery staple", false)
        .unwrap();
    lib.encrypt_item(&book.path).unwrap();
    let list = lib.tasks_checked(&TaskFilter::default()).unwrap();
    assert!(
        list.unread
            .iter()
            .any(|u| u.path == book.path && u.reason == UnreadReason::Protected),
        "{:?}",
        list.unread
    );
}

/// R-14: a sealed page next to a plain book file (part way through, or a partial sync) is reported, not skipped.
#[test]
fn a_sealed_page_in_a_plain_notebook_counts_as_protected() {
    let (dir, _a, lib) = lib();
    let book = lib.create_notebook("Lab").unwrap();
    std::fs::write(
        dir.path().join(&book.path).join("p-sealed.inkj.age"),
        b"age-encryption.org/v1 sealed bytes",
    )
    .unwrap();
    let list = lib.tasks_checked(&TaskFilter::default()).unwrap();
    assert_eq!(
        list.unread,
        vec![Unread {
            path: book.path,
            reason: UnreadReason::Protected
        }]
    );
}

/// R-14: a sealed item that isn't a note (here a todo file) counts as protected, by its `.age` name.
#[test]
fn a_sealed_file_counts_as_protected() {
    let (dir, _a, lib) = lib();
    std::fs::write(
        dir.path().join("todo.txt.AGE"),
        b"age-encryption.org/v1 sealed bytes",
    )
    .unwrap();
    let list = lib.tasks_checked(&TaskFilter::default()).unwrap();
    assert!(
        list.unread
            .iter()
            .any(|u| u.path == "todo.txt.AGE" && u.reason == UnreadReason::Protected),
        "{:?}",
        list.unread
    );
}

/// R-14: a notebook whose book file is sealed, with no sealed pages yet, counts as protected, not as partial.
#[test]
fn a_notebook_with_a_sealed_book_file_counts_as_protected() {
    let (dir, _a, lib) = lib();
    let book = lib.create_notebook("Lab").unwrap();
    let folder = dir.path().join(&book.path);
    std::fs::rename(
        folder.join(crate::doc::notebook::BOOK_FILE),
        folder.join(format!("{}.age", crate::doc::notebook::BOOK_FILE)),
    )
    .unwrap();
    let list = lib.tasks_checked(&TaskFilter::default()).unwrap();
    assert!(
        list.unread
            .iter()
            .any(|u| u.path == book.path && u.reason == UnreadReason::Protected),
        "{:?}",
        list.unread
    );
}

/// R-14: entries a folder listing can't read (an entry error, a name that isn't UTF-8) are counted, never dropped
/// quietly.
#[cfg(unix)]
#[test]
fn a_listing_counts_entries_it_cannot_read() {
    use std::os::unix::ffi::OsStringExt;
    let (dir, _a, lib) = lib();
    let plain = dir.path().join("Plan.md");
    std::fs::write(&plain, "- [ ] Water plants").unwrap();
    let ft = std::fs::metadata(&plain).unwrap().file_type();
    let entries = vec![
        Ok((std::ffi::OsString::from("Plan.md"), plain.clone(), ft)),
        Err(std::io::Error::other("an entry that errors")),
        Ok((
            std::ffi::OsString::from_vec(vec![b'x', 0xff, b'.', b'm', b'd']),
            plain.clone(),
            ft,
        )),
    ];
    let (listed, skipped) = lib.list_entries("", dir.path(), entries.into_iter());
    assert_eq!(listed.len(), 1);
    assert_eq!(listed[0].0, "Plan.md");
    assert_eq!(skipped, 2);
    // Nothing skipped in a folder that reads in full.
    let (_, none) = lib.read_folder_checked("").unwrap();
    assert_eq!(none, 0);
    // The walk reports a folder with entries it couldn't read, and still reads the rest of it.
    std::fs::create_dir(dir.path().join("Lab")).unwrap();
    std::fs::write(dir.path().join("Lab/Results.md"), "- [ ] Record results").unwrap();
    let mut out = Vec::new();
    let mut unread = Vec::new();
    lib.walk_into_with("", &mut out, &mut unread, &|folder| {
        let (listed, skipped) = lib.read_folder_checked(folder)?;
        Ok((
            listed,
            if folder == "Lab" {
                skipped + 1
            } else {
                skipped
            },
        ))
    })
    .unwrap();
    assert_eq!(unread, vec!["Lab".to_owned()]);
    assert!(out.iter().any(|s| s.path == "Plan.md"));
    assert!(out.iter().any(|s| s.path == "Lab/Results.md"));
}

/// #1039: a todo file that a cloud provider hasn't brought to this device yet is never written over with an empty
/// one.
#[test]
fn a_todo_file_still_in_the_cloud_is_never_made_again() {
    let (dir, _a, lib) = lib();
    let stand_in = dir.path().join(".todo.txt.icloud");
    std::fs::write(&stand_in, b"provider stand-in").unwrap();
    assert!(lib.todo_add("todo.txt", "Call Mom").is_err());
    assert!(!dir.path().join("todo.txt").exists());
    assert_eq!(std::fs::read(&stand_in).unwrap(), b"provider stand-in");
    // A folder by that name isn't written over either.
    std::fs::create_dir(dir.path().join("Later.txt")).unwrap();
    assert!(lib.todo_add("Later.txt", "Call Mom").is_err());
    assert!(dir.path().join("Later.txt").is_dir());
    // A file that's really not there is made, as before.
    lib.todo_add("errands.txt", "Buy bread").unwrap();
    assert!(
        std::fs::read_to_string(dir.path().join("errands.txt"))
            .unwrap()
            .contains("Buy bread")
    );
}

#[cfg(unix)]
#[test]
fn todo_creation_rejects_symlinks_and_reports_unreadable_parents() {
    use std::os::unix::fs::symlink;

    let (dir, _data, lib) = lib();
    let abs = dir.path().join("todo.txt");
    let target = dir.path().join("missing.txt");
    symlink(&target, &abs).unwrap();
    assert!(matches!(
        lib.todo_add("todo.txt", "Call Mom"),
        Err(Error::InvalidArgument(message)) if message == "not a file: todo.txt"
    ));
    assert_eq!(std::fs::read_link(abs).unwrap(), target);
    assert!(!target.exists());

    lib.create_folder("", "Private").unwrap();
    let parent = dir.path().join("Private");
    require_permission_denied(make_unreadable(&parent));
    let result = lib.todo_add("Private/todo.txt", "Call Mom");
    make_readable(&parent, 0o755);
    assert!(
        matches!(&result,
            Err(Error::Io { path, source }) if *path == parent.join("todo.txt")
                && source.kind() == ErrorKind::PermissionDenied
        ),
        "{result:?}"
    );
    assert!(!parent.join("todo.txt").exists());
}

#[cfg(unix)]
#[test]
fn todo_creation_propagates_stand_in_metadata_errors() {
    let (dir, _data, lib) = lib();
    let name = format!("{}.todo.txt", "x".repeat(246));
    let abs = dir.path().join(&name);
    let stand_in = dir.path().join(crate::cloudfolder::placeholder_name(&name));
    assert_eq!(
        std::fs::symlink_metadata(&abs).unwrap_err().kind(),
        ErrorKind::NotFound
    );
    let error = std::fs::symlink_metadata(&stand_in).unwrap_err();
    assert_ne!(error.kind(), ErrorKind::NotFound);
    let result = lib.ensure_text_item(&name, true);
    assert!(
        matches!(&result,
            Err(Error::Io { path, source }) if *path == stand_in
                && source.raw_os_error() == error.raw_os_error()
        ),
        "{result:?}"
    );
    assert!(!abs.exists());
}

#[test]
fn todo_creation_checks_the_stand_in_under_the_tree_lock() {
    use std::sync::mpsc::{self, RecvTimeoutError};
    use std::time::Duration;

    let (dir, _data, lib) = lib();
    let stand_in = dir.path().join(".todo.txt.icloud");
    std::fs::write(&stand_in, b"provider stand-in").unwrap();
    let guard = lib.lock_tree();
    std::thread::scope(|scope| {
        let (ready, start) = mpsc::channel();
        let (send, receive) = mpsc::channel();
        let lib = &lib;
        scope.spawn(move || {
            ready.send(()).unwrap();
            send.send(lib.ensure_text_item("todo.txt", true)).unwrap();
        });
        start.recv().unwrap();
        let before_unlock = receive.recv_timeout(Duration::from_millis(250));
        drop(guard);
        assert!(matches!(before_unlock, Err(RecvTimeoutError::Timeout)));
        assert!(matches!(
            receive.recv().unwrap(),
            Err(Error::InvalidArgument(message)) if message == "todo.txt isn't on this device yet"
        ));
    });
    assert!(!dir.path().join("todo.txt").exists());
    assert_eq!(std::fs::read(stand_in).unwrap(), b"provider stand-in");
}

fn notebook_reminder(lib: &Library) -> (std::path::PathBuf, Reminder) {
    let item = lib.create_notebook_in("", "Lab").unwrap();
    let book = lib
        .open_notebook(&crate::NotebookId::parse(item.notebook_id.as_deref().unwrap()).unwrap())
        .unwrap();
    let page = book.page_ids()[0].clone();
    {
        let editor = book.open_editor(&page).unwrap();
        let mut ed = editor.lock().unwrap();
        ed.add_object(
            r#"{"type":"checkbox","x":40,"y":120,"w":14,"h":14,"task":{"reminder":"2030-01-01 09:00 UTC"}}"#,
        )
        .unwrap();
        ed.save().unwrap();
    }
    let from = reminder_time("2026-01-01 00:00 UTC", "").unwrap();
    let reminder = lib.reminders(from, 10).unwrap().remove(0);
    (book.page_file(&page), reminder)
}

#[test]
fn a_reminder_on_a_damaged_notebook_page_is_unknown() {
    let (_d, _a, lib) = lib();
    let (page, reminder) = notebook_reminder(&lib);
    // Truncation can leave the checkbox marker intact or remove it.
    for damaged in [r#"{"objects":[{"type":"checkbox""#, r#"{"objects":["#] {
        std::fs::write(&page, damaged).unwrap();
        let list = lib.reminders_checked(0, 10).unwrap();
        assert!(list.reminders.is_empty());
        assert_eq!(
            list.unread,
            vec![Unread {
                path: reminder.path.clone(),
                reason: UnreadReason::Partial,
            }]
        );
        let result = lib
            .reminder_task(&reminder.library_id, &reminder.task_id)
            .unwrap();
        assert!(matches!(result, ReminderTask::Unknown), "{result:?}");
    }
}

#[test]
fn corrupt_book_metadata_keeps_the_notebook_incomplete() {
    let (_dir, _data, lib) = lib();
    let (page, reminder) = notebook_reminder(&lib);
    std::fs::write(
        page.with_file_name(crate::doc::notebook::BOOK_FILE),
        b"{\"pages\":[",
    )
    .unwrap();
    let list = lib.reminders_checked(0, 10).unwrap();
    assert!(list.reminders.is_empty());
    assert_eq!(
        list.unread,
        vec![Unread {
            path: reminder.path,
            reason: UnreadReason::Partial,
        }]
    );
}

#[test]
fn missing_corrupt_offloaded_and_sealed_recognition_are_distinct() {
    let (_dir, _data, lib) = test_library(true);
    let (page, reminder) = notebook_reminder(&lib);
    let page = page.file_stem().unwrap().to_str().unwrap();
    let book = lib.root().join(&reminder.path);
    let name = format!("{page}.text.json");
    let sealed_name = format!("{name}.AGE");
    let words = br#"{"words":[{"text":"Read chapter","bbox":[58,120,110,134]}]}"#;
    let absent = lib.reminders_checked(0, 10).unwrap();
    assert!(absent.unread.is_empty());
    assert_eq!(absent.reminders, vec![reminder.clone()]);

    for (name, bytes, reason) in [
        (name.clone(), &b"{\"words\":["[..], UnreadReason::Partial),
        (
            crate::cloudfolder::placeholder_name(&name),
            &b"provider stand-in"[..],
            UnreadReason::Partial,
        ),
        (
            crate::cloudfolder::placeholder_name(&sealed_name),
            &b"provider stand-in"[..],
            UnreadReason::Protected,
        ),
        (
            sealed_name.clone(),
            &b"sealed bytes"[..],
            UnreadReason::Protected,
        ),
    ] {
        let path = book.join(&name);
        std::fs::write(&path, bytes).unwrap();
        let list = lib.reminders_checked(0, 10).unwrap();
        assert_eq!(
            list.unread,
            vec![Unread {
                path: reminder.path.clone(),
                reason,
            }],
            "{name}"
        );
        std::fs::remove_file(path).unwrap();
    }

    std::fs::write(book.join(&name), words).unwrap();
    let clear = lib.reminders_checked(0, 10).unwrap();
    assert!(clear.unread.is_empty());
    assert_eq!(clear.reminders[0].title, "Read chapter");
    std::fs::write(book.join(&sealed_name), b"sealed bytes").unwrap();
    let protected = lib.reminders_checked(0, 10).unwrap();
    assert_eq!(protected.reminders, vec![reminder]);
    assert_eq!(
        protected.unread,
        vec![Unread {
            path: clear.reminders[0].path.clone(),
            reason: UnreadReason::Protected,
        }]
    );
}

#[test]
fn offloaded_book_and_pages_are_reported_at_the_notebook_path() {
    let (_dir, _data, lib) = test_library(true);
    let (page, reminder) = notebook_reminder(&lib);
    let book = page.with_file_name(crate::doc::notebook::BOOK_FILE);
    let staging = tempfile::tempdir().unwrap();
    for (path, sealed, reason) in [
        (&page, false, UnreadReason::Partial),
        (&page, true, UnreadReason::Protected),
        (&book, false, UnreadReason::Partial),
        (&book, true, UnreadReason::Protected),
    ] {
        let name = path.file_name().unwrap().to_str().unwrap();
        let target = if sealed {
            format!("{name}.AGE")
        } else {
            name.to_owned()
        };
        let stand_in = path.with_file_name(crate::cloudfolder::placeholder_name(&target));
        let staged = staging.path().join(name);
        std::fs::rename(path, &staged).unwrap();
        std::fs::write(&stand_in, b"provider stand-in").unwrap();
        let list = lib.reminders_checked(0, 10).unwrap();
        assert!(list.reminders.is_empty());
        assert_eq!(
            list.unread,
            vec![Unread {
                path: reminder.path.clone(),
                reason,
            }],
            "{target}"
        );
        std::fs::remove_file(stand_in).unwrap();
        std::fs::rename(&staged, path).unwrap();
    }

    // The local book snapshot can predate a page that is already visible as a stand-in.
    let stand_in = crate::cloudfolder::placeholder_name("p-offloaded.inkj");
    std::fs::write(page.with_file_name(stand_in), b"provider stand-in").unwrap();
    let list = lib.reminders_checked(0, 10).unwrap();
    assert_eq!(
        list.unread,
        vec![Unread {
            path: reminder.path.clone(),
            reason: UnreadReason::Partial,
        }]
    );
    assert_eq!(list.reminders, vec![reminder]);
}

#[test]
fn notebook_listing_reports_failures_and_retains_readable_pages() {
    let dir = tempfile::tempdir().unwrap();
    let path = dir.path().join("p-readable.inkj");
    std::fs::write(&path, b"{}").unwrap();
    let ft = std::fs::metadata(&path).unwrap().file_type();
    let listed = notebook_sources(
        Ok([
            Err(io::Error::other("entry could not be read")),
            Ok(("p-readable.inkj".into(), path.clone(), ft)),
        ]
        .into_iter()),
        false,
    );
    assert_eq!(listed.pages, vec![("p-readable".to_owned(), path)]);
    assert_eq!(listed.unread, Some(UnreadReason::Partial));

    let unavailable = notebook_sources(
        Err::<std::iter::Empty<io::Result<NotebookEntry>>, _>(io::Error::other(
            "directory could not be read",
        )),
        false,
    );
    assert!(unavailable.pages.is_empty());
    assert_eq!(unavailable.unread, Some(UnreadReason::Unreadable));
}

#[cfg(unix)]
#[test]
fn a_non_utf8_notebook_entry_is_partial() {
    use std::os::unix::ffi::OsStringExt;

    // Some filesystems reject non-UTF-8 names before they can appear in a listing.
    let dir = tempfile::tempdir().unwrap();
    let path = dir.path().join("p-page.inkj");
    std::fs::write(&path, b"{}").unwrap();
    let ft = std::fs::metadata(&path).unwrap().file_type();
    let name = std::ffi::OsString::from_vec(b"p-\xff.inkj".to_vec());
    let sources = notebook_sources(Ok(std::iter::once(Ok((name, path, ft)))), false);
    assert!(sources.pages.is_empty());
    assert_eq!(sources.unread, Some(UnreadReason::Partial));
}

#[cfg(unix)]
#[test]
fn unreadable_notebook_files_report_partial_and_sealed_sources_take_precedence() {
    let (_dir, _data, lib) = lib();
    let (page, reminder) = notebook_reminder(&lib);
    let book = page.with_file_name(crate::doc::notebook::BOOK_FILE);
    let text = page.with_extension("text.json");
    std::fs::write(&text, b"{\"words\":[]}").unwrap();
    let sealed = page.with_extension("INKJ.AGE");
    for path in [&book, &page, &text] {
        require_permission_denied(make_unreadable(path));
        let report = lib.reminders_checked(0, 10);
        make_readable(path, 0o644);
        assert_eq!(
            report.unwrap().unread,
            vec![Unread {
                path: reminder.path.clone(),
                reason: UnreadReason::Partial,
            }],
            "{}",
            path.display()
        );
    }

    require_permission_denied(make_unreadable(&book));
    std::fs::write(&sealed, b"sealed page").unwrap();
    let protected = lib.reminders_checked(0, 10);
    make_readable(&book, 0o644);
    assert_eq!(
        protected.unwrap().unread,
        vec![Unread {
            path: reminder.path,
            reason: UnreadReason::Protected,
        }]
    );
    // The rank must win in either encounter order.
    for (lower, higher) in [
        (UnreadReason::Partial, UnreadReason::Unreadable),
        (UnreadReason::Unreadable, UnreadReason::Protected),
    ] {
        assert_eq!(worse(Some(lower), higher), Some(higher));
        assert_eq!(worse(Some(higher), lower), Some(higher));
    }
}

#[test]
fn a_reminder_on_a_structurally_invalid_notebook_page_is_unknown() {
    let (_d, _a, lib) = lib();
    let (page, reminder) = notebook_reminder(&lib);
    let original: serde_json::Value =
        serde_json::from_slice(&std::fs::read(&page).unwrap()).unwrap();
    let mut wrong_header = original["page"].clone();
    wrong_header["id"] = crate::PageId::generate().to_string().into();
    for (field, invalid) in [
        ("format", serde_json::json!("another-format")),
        ("version", serde_json::json!(u64::MAX)),
        ("objects", serde_json::json!([false])),
        ("page", wrong_header),
    ] {
        let mut damaged = original.clone();
        damaged[field] = invalid;
        std::fs::write(&page, damaged.to_string()).unwrap();
        let result = lib
            .reminder_task(&reminder.library_id, &reminder.task_id)
            .unwrap();
        assert!(
            matches!(result, ReminderTask::Unknown),
            "{field}: {result:?}"
        );
    }
}

#[test]
fn a_reminder_on_a_page_with_invalid_strokes_is_unknown() {
    let (_d, _a, lib) = lib();
    let (page, reminder) = notebook_reminder(&lib);
    let original: serde_json::Value =
        serde_json::from_slice(&std::fs::read(&page).unwrap()).unwrap();
    let example: serde_json::Value =
        serde_json::from_str(include_str!("../../tests/fixtures/example.inkj")).unwrap();
    for (field, value) in [
        ("encoding", serde_json::json!("unsupported")),
        ("layout", serde_json::json!(["x"])),
        ("pts", serde_json::json!([1, 2])),
        ("pts", serde_json::json!([i64::MAX, 0, 0, 0, 0, 0])),
    ] {
        let mut stroke = example["strokes"][0].clone();
        stroke[field] = value;
        let mut invalid = original.clone();
        invalid["strokes"] = serde_json::json!([stroke]);
        if field == "encoding" {
            invalid["objects"] = serde_json::json!([]);
        }
        std::fs::write(&page, invalid.to_string()).unwrap();
        let result = lib
            .reminder_task(&reminder.library_id, &reminder.task_id)
            .unwrap();
        assert!(
            matches!(result, ReminderTask::Unknown),
            "{field}: {result:?}"
        );
    }
}

#[test]
fn a_reminder_with_a_damaged_checkbox_id_is_unknown() {
    let (_d, _a, lib) = lib();
    let (page, reminder) = notebook_reminder(&lib);
    let original: serde_json::Value =
        serde_json::from_slice(&std::fs::read(&page).unwrap()).unwrap();
    for invalid_id in [
        None,
        Some(serde_json::json!(15)),
        Some(serde_json::json!("p-other")),
    ] {
        let mut invalid = original.clone();
        let checkbox = invalid["objects"][0].as_object_mut().unwrap();
        match invalid_id {
            Some(id) => {
                checkbox.insert("id".into(), id);
            }
            None => {
                checkbox.remove("id");
            }
        }
        std::fs::write(&page, invalid.to_string()).unwrap();
        let result = lib
            .reminder_task(&reminder.library_id, &reminder.task_id)
            .unwrap();
        assert!(matches!(result, ReminderTask::Unknown), "{result:?}");
        let list = lib.reminders_checked(0, 10).unwrap();
        assert!(list.reminders.is_empty(), "{list:?}");
    }
}

#[test]
fn a_reminder_with_a_duplicate_checkbox_id_is_unknown() {
    let (_d, _a, lib) = lib();
    let (page, reminder) = notebook_reminder(&lib);
    let original: serde_json::Value =
        serde_json::from_slice(&std::fs::read(&page).unwrap()).unwrap();
    for kind in ["checkbox", "text"] {
        let mut invalid = original.clone();
        let mut duplicate = invalid["objects"][0].clone();
        duplicate["type"] = serde_json::json!(kind);
        invalid["objects"].as_array_mut().unwrap().push(duplicate);
        std::fs::write(&page, invalid.to_string()).unwrap();
        let result = lib
            .reminder_task(&reminder.library_id, &reminder.task_id)
            .unwrap();
        assert!(
            matches!(result, ReminderTask::Unknown),
            "{kind}: {result:?}"
        );
        let list = lib.reminders_checked(0, 10).unwrap();
        assert!(list.reminders.is_empty(), "{list:?}");
    }
}

#[test]
fn a_reminder_on_a_notebook_checkbox_with_an_escaped_type_is_found() {
    let (_d, _a, lib) = lib();
    let (page, reminder) = notebook_reminder(&lib);
    let original = std::fs::read_to_string(&page).unwrap();
    let escaped = original.replacen(r#""checkbox""#, r#""check\u0062ox""#, 1);
    assert_ne!(original, escaped);
    std::fs::write(&page, escaped).unwrap();
    let result = lib
        .reminder_task(&reminder.library_id, &reminder.task_id)
        .unwrap();
    assert!(
        matches!(&result, ReminderTask::Found(task) if task.id == reminder.task_id),
        "{result:?}"
    );
}

#[test]
fn a_reminder_in_a_notebook_missing_its_book_file_is_unknown() {
    let (_d, _a, lib) = lib();
    let (page, reminder) = notebook_reminder(&lib);
    std::fs::remove_file(page.with_file_name(crate::doc::notebook::BOOK_FILE)).unwrap();
    assert!(page.is_file());
    let result = lib
        .reminder_task(&reminder.library_id, &reminder.task_id)
        .unwrap();
    assert!(matches!(result, ReminderTask::Unknown), "{result:?}");
}

#[test]
fn a_reminder_in_a_registered_todo_file_with_invalid_utf8_is_unknown() {
    let (dir, _a, lib) = lib();
    lib.todo_add("todo.txt", "Water plants").unwrap();
    let path = dir.path().join("todo.txt");
    std::fs::write(&path, "Water plants rem:2030-01-01T09:00\n").unwrap();
    let from = reminder_time("2026-01-01 00:00 UTC", "").unwrap();
    let reminder = lib.reminders(from, 10).unwrap().remove(0);
    assert_eq!(reminder.path, "todo.txt");
    std::fs::write(&path, [0xff]).unwrap();
    let result = lib
        .reminder_task(&reminder.library_id, &reminder.task_id)
        .unwrap();
    assert!(matches!(result, ReminderTask::Unknown), "{result:?}");
}

#[test]
fn incomplete_notebook_and_todo_sources_survive_reopening() {
    let (dir, data, lib) = lib();
    let (page, notebook) = notebook_reminder(&lib);
    lib.todo_add("todo.txt", "Water plants").unwrap();
    let todo_path = dir.path().join("todo.txt");
    std::fs::write(&todo_path, "Water plants rem:2030-01-01T09:00\n").unwrap();
    let todo = lib
        .reminders(0, 10)
        .unwrap()
        .into_iter()
        .find(|r| r.path == "todo.txt")
        .unwrap();
    std::fs::remove_file(page.with_file_name(crate::doc::notebook::BOOK_FILE)).unwrap();
    std::fs::write(todo_path, [0xff]).unwrap();
    drop(lib);

    let reopened = Library::open_with(
        dir.path(),
        OpenOptions {
            app_data_dir: Some(data.path().to_owned()),
            ..OpenOptions::default()
        },
    )
    .unwrap();
    let list = reopened.reminders_checked(0, 10).unwrap();
    assert!(list.reminders.is_empty(), "{list:?}");
    for (reminder, reason) in [
        (notebook, UnreadReason::Partial),
        (todo, UnreadReason::Unreadable),
    ] {
        assert!(list.unread.contains(&Unread {
            path: reminder.path,
            reason,
        }));
        let result = reopened
            .reminder_task(&reminder.library_id, &reminder.task_id)
            .unwrap();
        assert!(matches!(result, ReminderTask::Unknown), "{result:?}");
    }
}

#[test]
fn incomplete_notebook_and_todo_sources_are_seen_before_registration() {
    let (dir, _a, lib) = lib();
    let (page, notebook) = notebook_reminder(&lib);
    let external = dir.path().join("External.ink");
    std::fs::rename(dir.path().join(notebook.path), &external).unwrap();
    let todo = dir.path().join("todo.txt");
    std::fs::write(&todo, "Water plants rem:2030-01-01T09:00\n").unwrap();
    let listed = lib.reminders(0, 10).unwrap();
    assert_eq!(listed.len(), 2);
    assert!(lib.tree().id_at("External.ink").is_none());
    assert!(lib.tree().id_at("todo.txt").is_none());

    std::fs::remove_file(external.join(crate::doc::notebook::BOOK_FILE)).unwrap();
    assert!(external.join(page.file_name().unwrap()).is_file());
    std::fs::write(todo, [0xff]).unwrap();
    let incomplete = lib.reminders_checked(0, 10).unwrap();
    assert!(incomplete.unread.contains(&Unread {
        path: "External.ink".into(),
        reason: UnreadReason::Partial,
    }));
    assert!(incomplete.unread.contains(&Unread {
        path: "todo.txt".into(),
        reason: UnreadReason::Unreadable,
    }));
    for reminder in listed {
        let result = lib
            .reminder_task(&reminder.library_id, &reminder.task_id)
            .unwrap();
        assert!(matches!(result, ReminderTask::Unknown), "{result:?}");
    }
}

#[test]
fn a_notebook_with_its_book_and_pages_away_is_unknown() {
    let (_donor_dir, _donor_data, donor) = lib();
    let (page, _) = notebook_reminder(&donor);
    let (dir, _a, lib) = lib();
    let external = dir.path().join("External.ink");
    std::fs::create_dir(&external).unwrap();
    let book = crate::doc::notebook::BOOK_FILE;
    let page_name = page.file_name().unwrap().to_str().unwrap();
    std::fs::copy(page.with_file_name(book), external.join(book)).unwrap();
    std::fs::copy(&page, external.join(page_name)).unwrap();
    let reminder = lib.reminders(0, 10).unwrap().remove(0);
    assert_eq!(reminder.path, "External.ink");
    assert!(lib.tree().id_at(&reminder.path).is_none());

    let staged = tempfile::tempdir().unwrap();
    for name in [book, page_name] {
        std::fs::rename(external.join(name), staged.path().join(name)).unwrap();
    }
    let list = lib.reminders_checked(0, 10).unwrap();
    assert!(list.reminders.is_empty());
    assert_eq!(
        list.unread,
        vec![Unread {
            path: reminder.path.clone(),
            reason: UnreadReason::Partial,
        }]
    );
    let result = lib
        .reminder_task(&reminder.library_id, &reminder.task_id)
        .unwrap();
    assert!(matches!(result, ReminderTask::Unknown), "{result:?}");

    for name in [book, page_name] {
        std::fs::rename(staged.path().join(name), external.join(name)).unwrap();
    }
    assert_eq!(lib.reminders(0, 10).unwrap(), vec![reminder]);
}

#[test]
fn a_missing_registered_source_is_unknown_until_it_is_trashed() {
    let (dir, _a, lib) = lib();
    let path = write(
        &lib,
        "",
        "Home",
        "- [ ] Water plants (@2030-01-01 09:00 UTC)\n",
    );
    let reminder = lib.reminders(0, 10).unwrap().remove(0);
    let staged = tempfile::tempdir().unwrap();
    let abs = dir.path().join(&path);
    let stash = staged.path().join("Home.md");
    std::fs::rename(&abs, &stash).unwrap();
    let list = lib.reminders_checked(0, 10).unwrap();
    assert!(list.reminders.is_empty());
    assert_eq!(
        list.unread,
        vec![Unread {
            path: path.clone(),
            reason: UnreadReason::Unreadable,
        }]
    );
    let result = lib
        .reminder_task(&reminder.library_id, &reminder.task_id)
        .unwrap();
    assert!(matches!(result, ReminderTask::Unknown), "{result:?}");

    std::fs::rename(stash, abs).unwrap();
    lib.trash_item(&path).unwrap();
    let result = lib
        .reminder_task(&reminder.library_id, &reminder.task_id)
        .unwrap();
    assert!(matches!(result, ReminderTask::Gone), "{result:?}");
}

#[test]
fn a_folder_replacing_a_todo_file_keeps_its_child_reminders() {
    let (dir, _a, lib) = lib();
    lib.todo_add("todo.txt", "Water plants").unwrap();
    let path = dir.path().join("todo.txt");
    std::fs::remove_file(&path).unwrap();
    std::fs::create_dir(&path).unwrap();
    std::fs::write(
        path.join("Home.md"),
        "- [ ] Call Sara (@2030-01-01 09:00 UTC)\n",
    )
    .unwrap();
    let list = lib.reminders_checked(0, 10).unwrap();
    assert!(list.unread.is_empty(), "{list:?}");
    assert_eq!(list.reminders.len(), 1);
    assert_eq!(list.reminders[0].path, "todo.txt/Home.md");
}

#[test]
fn a_reminder_on_a_page_with_both_plain_and_sealed_copies_is_unknown() {
    let (_d, _a, lib) = lib();
    let (page, reminder) = notebook_reminder(&lib);
    lib.set_up_encryption("correct horse battery staple", false)
        .unwrap();
    let plain = std::fs::read(&page).unwrap();
    let sealed = lib.log().vault().encrypt_file(&plain).unwrap();
    std::fs::write(crate::vault::files::age_path(&page), sealed).unwrap();
    assert!(page.is_file());

    let result = lib
        .reminder_task(&reminder.library_id, &reminder.task_id)
        .unwrap();
    assert!(matches!(result, ReminderTask::Unknown), "{result:?}");
    let list = lib.reminders_checked(0, 10).unwrap();
    assert!(list.reminders.is_empty(), "{list:?}");
    assert_eq!(
        list.unread,
        vec![Unread {
            path: reminder.path,
            reason: UnreadReason::Protected,
        }]
    );
}

#[test]
fn a_reminder_on_a_deleted_notebook_page_is_gone() {
    let (_d, _a, lib) = lib();
    let (page, reminder) = notebook_reminder(&lib);
    let item = lib.item(&reminder.path).unwrap();
    let book = lib
        .open_notebook(&crate::NotebookId::parse(item.notebook_id.as_deref().unwrap()).unwrap())
        .unwrap();
    book.delete_page(&book.page_ids()[0]).unwrap();
    assert!(page.is_file());
    let result = lib
        .reminder_task(&reminder.library_id, &reminder.task_id)
        .unwrap();
    assert!(matches!(result, ReminderTask::Gone), "{result:?}");
    let from = reminder_time("2026-01-01 00:00 UTC", "").unwrap();
    let list = lib.reminders_checked(from, 10).unwrap();
    assert!(list.reminders.is_empty() && list.unread.is_empty());
}

#[test]
fn a_reminder_on_an_unlisted_notebook_page_is_unknown() {
    let (_d, _a, lib) = lib();
    let (page, reminder) = notebook_reminder(&lib);
    let book = page.with_file_name(crate::doc::notebook::BOOK_FILE);
    let mut json: serde_json::Value =
        serde_json::from_slice(&std::fs::read(&book).unwrap()).unwrap();
    json["pages"] = serde_json::json!([]);
    std::fs::write(book, json.to_string()).unwrap();
    let result = lib
        .reminder_task(&reminder.library_id, &reminder.task_id)
        .unwrap();
    assert!(matches!(result, ReminderTask::Unknown), "{result:?}");
}

#[test]
fn a_reminder_on_a_missing_notebook_page_is_unknown() {
    let (_d, _a, lib) = lib();
    let (page, reminder) = notebook_reminder(&lib);
    // The page is still listed in book.json.
    std::fs::remove_file(page).unwrap();
    let result = lib
        .reminder_task(&reminder.library_id, &reminder.task_id)
        .unwrap();
    assert!(matches!(result, ReminderTask::Unknown), "{result:?}");
}

fn overwrite_with_same_task_cache_stamp(path: &std::path::Path, bytes: &[u8]) {
    let before = std::fs::metadata(path).unwrap();
    assert_eq!(before.len(), bytes.len() as u64);
    std::fs::write(path, bytes).unwrap();
    std::fs::File::open(path)
        .unwrap()
        .set_modified(before.modified().unwrap())
        .unwrap();
    let after = std::fs::metadata(path).unwrap();
    assert_eq!(
        crate::util::mtime_ms(&before),
        crate::util::mtime_ms(&after)
    );
    assert_eq!(before.len(), after.len());
}

#[cfg(unix)]
fn require_permission_denied(denied: bool) {
    assert!(
        denied,
        "SKIPPED (doesn't count): mode-000 permission assertions require an unprivileged user"
    );
}

#[cfg(unix)]
#[test]
#[should_panic(expected = "SKIPPED (doesn't count)")]
fn an_unavailable_permission_fixture_is_reported_as_skipped() {
    require_permission_denied(false);
}

#[cfg(unix)]
#[test]
fn a_reminder_without_read_permission_is_unknown() {
    let (dir, _a, lib) = lib();
    let path = write(
        &lib,
        "",
        "Plans",
        "- [ ] Call the dentist (@2030-01-01 09:00 UTC)\n",
    );
    let abs = dir.path().join(&path);
    require_permission_denied(make_unreadable(&abs));
    let result = lib.reminder_task(lib.id(), "t-in-the-unread-file");
    make_readable(&abs, 0o644);
    let result = result.unwrap();
    assert!(matches!(result, ReminderTask::Unknown), "{result:?}");
    // Listing the reminder caches its task. Taking away read access leaves the file's time and size alone.
    let from = reminder_time("2026-01-01 00:00 UTC", "").unwrap();
    let reminder = lib.reminders(from, 10).unwrap().remove(0);
    require_permission_denied(make_unreadable(&abs));
    let result = lib.reminder_task(&reminder.library_id, &reminder.task_id);
    make_readable(&abs, 0o644);
    let result = result.unwrap();
    assert!(matches!(result, ReminderTask::Unknown), "{result:?}");
}

#[test]
fn a_reminder_in_an_unreadable_file_is_unknown_not_gone() {
    let (dir, _a, lib) = lib();
    let path = write(
        &lib,
        "",
        "Plans",
        "- [ ] Call the dentist (@2030-01-01 09:00 UTC)\n",
    );
    let abs = dir.path().join(path);
    let reminder = lib.reminders(0, 10).unwrap().remove(0);

    let mut invalid_utf8 = std::fs::read(&abs).unwrap();
    invalid_utf8[0] = 0xff;
    overwrite_with_same_task_cache_stamp(&abs, &invalid_utf8);
    let result = lib
        .reminder_task(&reminder.library_id, &reminder.task_id)
        .unwrap();
    assert!(matches!(result, ReminderTask::Unknown), "{result:?}");
}

#[test]
fn checked_reminders_report_unreadable_notes_even_with_a_warm_cache() {
    let (dir, _a, lib) = lib();
    let path = write(&lib, "", "Diary", "- [ ] Private (@2030-01-01 09:00 UTC)\n");
    let from = reminder_time("2026-01-01 00:00 UTC", "").unwrap();
    let before = lib.reminders_checked(from, 10).unwrap();
    assert_eq!(before.reminders.len(), 1);
    assert!(before.unread.is_empty());

    let abs = dir.path().join(&path);
    let mut invalid_utf8 = std::fs::read(&abs).unwrap();
    invalid_utf8[0] = 0xff;
    overwrite_with_same_task_cache_stamp(&abs, &invalid_utf8);
    let after = lib.reminders_checked(from, 10).unwrap();
    assert!(after.reminders.is_empty());
    assert_eq!(
        after.unread,
        vec![Unread {
            path,
            reason: UnreadReason::Unreadable,
        }]
    );
}

#[test]
fn a_failed_fresh_read_discards_the_cached_tasks() {
    let (dir, _a, lib) = lib();
    let path = write(
        &lib,
        "",
        "Diary",
        "- [ ] Water plants (@2030-01-01 09:00 UTC)\n",
    );
    let reminder = lib.reminders(0, 10).unwrap().remove(0);
    let abs = dir.path().join(path);
    let mut invalid_utf8 = std::fs::read(&abs).unwrap();
    invalid_utf8[0] = 0xff;
    overwrite_with_same_task_cache_stamp(&abs, &invalid_utf8);
    let result = lib
        .reminder_task(&reminder.library_id, &reminder.task_id)
        .unwrap();
    assert!(matches!(result, ReminderTask::Unknown), "{result:?}");

    overwrite_with_same_task_cache_stamp(&abs, b"- [ ] Water garden (@2030-01-01 09:00 UTC)\n");
    let list = lib.tasks_checked(&TaskFilter::default()).unwrap();
    assert!(list.unread.is_empty());
    assert_eq!(list.tasks.len(), 1);
    assert_eq!(list.tasks[0].text, "Water garden");
}

#[test]
fn early_task_read_failures_evict_cached_notes() {
    for protected in [false, true] {
        let (dir, _a, lib) = lib();
        let path = write(
            &lib,
            "",
            "Diary",
            "- [ ] Water plants (@2030-01-01 09:00 UTC)\n",
        );
        let reminder = lib.reminders(0, 10).unwrap().remove(0);
        assert_eq!(reminder.title, "Water plants");
        let abs = dir.path().join(&path);
        let sealed = crate::vault::files::age_path(&abs);
        let stash = tempfile::tempdir().unwrap();
        let staged = stash.path().join(&path);
        if protected {
            std::fs::write(&sealed, b"sealed bytes").unwrap();
        } else {
            std::fs::rename(&abs, &staged).unwrap();
        }

        let list = lib.tasks_checked(&TaskFilter::default()).unwrap();
        assert!(list.tasks.is_empty(), "{list:?}");
        assert!(list.unread.contains(&Unread {
            path,
            reason: if protected {
                UnreadReason::Protected
            } else {
                UnreadReason::Unreadable
            },
        }));

        if protected {
            std::fs::remove_file(sealed).unwrap();
        } else {
            std::fs::rename(staged, &abs).unwrap();
        }
        overwrite_with_same_task_cache_stamp(&abs, b"- [ ] Water garden (@2030-01-01 09:00 UTC)\n");
        let list = lib.tasks_checked(&TaskFilter::default()).unwrap();
        assert!(list.unread.is_empty());
        assert_eq!(list.tasks.len(), 1);
        assert_eq!(list.tasks[0].text, "Water garden");
    }
}

#[test]
fn attachments_are_ignored_even_when_they_are_offloaded() {
    let (dir, _data, lib) = test_library(true);
    let attachments = ["photo.png", "drawing.inkj", "notes.txt"];
    for path in attachments {
        std::fs::write(dir.path().join(path), b"attachment").unwrap();
    }
    let local = lib.tasks_checked(&TaskFilter::default()).unwrap();
    assert_eq!(local, TaskList::default());
    {
        let cached = cache().lock().unwrap();
        for path in attachments {
            assert!(!cached.contains_key(&(lib.id().to_owned(), path.to_owned())));
        }
    }

    for path in attachments {
        let stand_in = crate::cloudfolder::placeholder_name(path);
        std::fs::rename(dir.path().join(path), dir.path().join(stand_in)).unwrap();
    }
    let note = crate::cloudfolder::placeholder_name("Plan.md");
    std::fs::write(dir.path().join(note), b"provider stand-in").unwrap();
    let sealed_file = "other-photo.png.AGE";
    std::fs::write(dir.path().join(sealed_file), b"sealed bytes").unwrap();

    let offloaded = lib.tasks_checked(&TaskFilter::default()).unwrap();
    assert!(offloaded.tasks.is_empty());
    let mut unread = offloaded.unread;
    unread.sort_by(|a, b| a.path.cmp(&b.path));
    assert_eq!(
        unread,
        vec![
            Unread {
                path: "Plan.md".into(),
                reason: UnreadReason::Unreadable,
            },
            Unread {
                path: sealed_file.into(),
                reason: UnreadReason::Protected,
            },
        ]
    );
}

#[test]
fn malformed_todos_are_reported_without_caching_an_empty_read() {
    let (dir, _data, lib) = lib();
    for (name, bytes) in [
        ("todo.txt", &b"\xff"[..]),
        ("work.todo.txt", &b"\0entry"[..]),
    ] {
        std::fs::write(dir.path().join(name), bytes).unwrap();
        assert_eq!(lib.item(name).unwrap().kind, ItemKind::File);
        let report = lib.tasks_checked(&TaskFilter {
            folders: vec![name.into()],
            ..TaskFilter::default()
        });
        assert_eq!(
            report.unwrap(),
            TaskList {
                tasks: Vec::new(),
                unread: vec![Unread {
                    path: name.into(),
                    reason: UnreadReason::Unreadable,
                }],
            }
        );
        assert!(
            !cache()
                .lock()
                .unwrap()
                .contains_key(&(lib.id().into(), name.into()))
        );
    }
}

#[cfg(unix)]
#[test]
fn an_unreadable_todo_is_reported() {
    let (dir, _data, lib) = lib();
    let path = dir.path().join("todo.txt");
    std::fs::write(&path, "Water plants rem:2030-01-01T09:00\n").unwrap();
    require_permission_denied(make_unreadable(&path));
    let report = lib.reminders_checked(0, 10);
    make_readable(&path, 0o644);
    let report = report.unwrap();
    assert!(report.reminders.is_empty());
    assert_eq!(
        report.unread,
        vec![Unread {
            path: "todo.txt".into(),
            reason: UnreadReason::Unreadable,
        }]
    );
}

#[test]
fn a_sealed_note_published_during_the_read_rejects_the_plain_bytes() {
    let dir = tempfile::tempdir().unwrap();
    let path = dir.path().join("Diary.md");
    let plain = b"- [ ] Private (@2030-01-01 09:00 UTC)\n";
    std::fs::write(&path, plain).unwrap();
    let result = read_task_source(&path, false, UnreadReason::Unreadable, || {
        let bytes = std::fs::read(&path)?;
        std::fs::write(crate::vault::files::age_path(&path), b"sealed bytes")?;
        Ok(bytes)
    });
    assert_eq!(result, Err(UnreadReason::Protected));
    let already_sealed = read_task_source(&path, false, UnreadReason::Unreadable, || {
        panic!("a known sealed sibling must prevent reading the plain file")
    });
    assert_eq!(already_sealed, Err(UnreadReason::Protected));
}

#[test]
fn a_sealed_page_observed_in_the_walk_stays_protected_during_the_read() {
    let (_d, _a, lib) = lib();
    let (page, _) = notebook_reminder(&lib);
    let sealed = crate::vault::files::age_path(&page);
    std::fs::write(&sealed, b"sealed bytes").unwrap();
    let sealed_during_walk = sealed.is_file();
    std::fs::remove_file(sealed).unwrap();
    assert!(page.is_file());
    assert_eq!(
        read_notebook_page(&page, false, sealed_during_walk),
        Err(UnreadReason::Protected)
    );
}

#[test]
fn the_task_walk_and_cached_file_read_share_the_tree_lock() {
    let (_d, _a, lib) = lib();
    let path = write(&lib, "", "Diary", "- [ ] Private (@2030-01-01 09:00 UTC)\n");
    let list = lib
        .scan_tasks_with(&TaskFilter::default(), false, || {
            assert!(lib.tree_is_locked(), "task walk ran outside the tree lock");
        })
        .unwrap();
    assert_eq!(list.tasks.len(), 1);
    let cached = lib.file_tasks_with(&path, ItemKind::Note, || {
        assert!(
            lib.tree_is_locked(),
            "cached read ran outside the tree lock"
        );
    });
    assert_eq!(cached.as_slice(), list.tasks.as_slice());
}

#[test]
fn a_reminder_lookup_waits_for_a_note_protection_change() {
    use std::sync::mpsc::{self, RecvTimeoutError};
    use std::time::Duration;

    let (dir, _a, lib) = lib();
    let path = write(&lib, "", "Diary", "- [ ] Private (@2030-01-01 09:00 UTC)\n");
    let reminder = lib.reminders(0, 10).unwrap().remove(0);
    let library = &lib;
    std::thread::scope(|scope| {
        let guard = lib.lock_tree();
        let (started_tx, started_rx) = mpsc::channel();
        let (done_tx, done_rx) = mpsc::channel();
        let reader = scope.spawn(move || {
            started_tx.send(()).unwrap();
            let result = library.reminder_task(&reminder.library_id, &reminder.task_id);
            done_tx.send(()).unwrap();
            result.unwrap()
        });
        started_rx.recv().unwrap();
        let before_publication = done_rx.recv_timeout(Duration::from_millis(500));
        std::fs::write(
            crate::vault::files::age_path(&dir.path().join(path)),
            b"sealed bytes",
        )
        .unwrap();
        drop(guard);
        assert_eq!(before_publication, Err(RecvTimeoutError::Timeout));
        assert!(matches!(reader.join().unwrap(), ReminderTask::Unknown));
    });
}

#[test]
fn a_directory_named_like_a_sealed_note_does_not_hide_the_reminder() {
    let (dir, _a, lib) = lib();
    let path = write(&lib, "", "Diary", "- [ ] Private (@2030-01-01 09:00 UTC)\n");
    let reminder = lib.reminders(0, 10).unwrap().remove(0);
    std::fs::create_dir(crate::vault::files::age_path(&dir.path().join(path))).unwrap();
    let result = lib
        .reminder_task(&reminder.library_id, &reminder.task_id)
        .unwrap();
    assert!(matches!(result, ReminderTask::Found(task) if task.id == reminder.task_id));
    let list = lib.reminders_checked(0, 10).unwrap();
    assert_eq!(list.reminders, vec![reminder]);
    assert!(list.unread.is_empty());
}

#[test]
fn a_reminder_in_a_plain_note_with_a_sealed_counterpart_is_unknown() {
    let (dir, _a, lib) = lib();
    let path = write(&lib, "", "Diary", "- [ ] Private (@2030-01-01 09:00 UTC)\n");
    let abs = dir.path().join(&path);
    let plain = std::fs::read(&abs).unwrap();
    let from = reminder_time("2026-01-01 00:00 UTC", "").unwrap();
    let reminder = lib.reminders(from, 10).unwrap().remove(0);
    lib.set_up_encryption("correct horse battery staple", false)
        .unwrap();
    let sealed = lib.encrypt_item(&path).unwrap();
    // The sealed file is already there when removal of the plain file fails.
    std::fs::write(&abs, plain).unwrap();
    assert!(dir.path().join(sealed.path).is_file());
    let result = lib
        .reminder_task(&reminder.library_id, &reminder.task_id)
        .unwrap();
    assert!(matches!(result, ReminderTask::Unknown), "{result:?}");
}

#[test]
fn a_sealed_sibling_with_a_different_extension_case_suppresses_the_plain_note() {
    let (dir, _a, lib) = lib();
    let path = write(&lib, "", "Diary", "- [ ] Private (@2030-01-01 09:00 UTC)\n");
    let reminder = lib.reminders(0, 10).unwrap().remove(0);
    let counterpart = "Diary.MD.AGE";
    std::fs::write(dir.path().join(counterpart), b"sealed bytes").unwrap();

    let list = lib.reminders_checked(0, 10).unwrap();
    assert!(list.reminders.is_empty(), "{list:?}");
    for path in [path, counterpart.into()] {
        assert!(list.unread.contains(&Unread {
            path,
            reason: UnreadReason::Protected,
        }));
    }
    let result = lib
        .reminder_task(&reminder.library_id, &reminder.task_id)
        .unwrap();
    assert!(matches!(result, ReminderTask::Unknown), "{result:?}");
}

#[test]
fn a_sealed_cloud_stand_in_suppresses_the_plain_note() {
    let dir = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let lib = Library::open_with(
        dir.path(),
        OpenOptions {
            app_data_dir: Some(data.path().to_owned()),
            cloud_folder: true,
            ..OpenOptions::default()
        },
    )
    .unwrap();
    let path = write(&lib, "", "Diary", "- [ ] Private (@2030-01-01 09:00 UTC)\n");
    let reminder = lib.reminders(0, 10).unwrap().remove(0);
    let counterpart = "Diary.md.age";
    let stand_in = crate::cloudfolder::placeholder_name(counterpart);
    std::fs::write(dir.path().join(stand_in), b"provider stand-in").unwrap();

    let list = lib.reminders_checked(0, 10).unwrap();
    assert!(list.reminders.is_empty(), "{list:?}");
    for path in [path, counterpart.into()] {
        assert!(list.unread.contains(&Unread {
            path,
            reason: UnreadReason::Protected,
        }));
    }
    let result = lib
        .reminder_task(&reminder.library_id, &reminder.task_id)
        .unwrap();
    assert!(matches!(result, ReminderTask::Unknown), "{result:?}");
}

#[test]
fn a_reminder_in_a_sealed_note_is_unknown_after_listing() {
    let (dir, _a, lib) = lib();
    let path = write(&lib, "", "Diary", "- [ ] Private (@2030-01-01 09:00 UTC)\n");
    let reminder = lib.reminders(0, 10).unwrap().remove(0);
    lib.set_up_encryption("correct horse battery staple", false)
        .unwrap();
    let sealed = lib.encrypt_item(&path).unwrap();
    assert!(!dir.path().join(path).exists());
    assert!(dir.path().join(&sealed.path).is_file());
    let result = lib
        .reminder_task(&reminder.library_id, &reminder.task_id)
        .unwrap();
    assert!(matches!(result, ReminderTask::Unknown), "{result:?}");
    let list = lib.reminders_checked(0, 10).unwrap();
    assert!(list.reminders.is_empty());
    assert_eq!(
        list.unread,
        vec![Unread {
            path: sealed.path,
            reason: UnreadReason::Protected,
        }]
    );
}

fn armored_note(lib: &Library) -> Vec<u8> {
    use std::io::Write;

    lib.set_up_encryption("correct horse battery staple", false)
        .unwrap();
    let cipher = lib.log().vault().encrypt_file(b"Private").unwrap();
    let mut armor =
        age::armor::ArmoredWriter::wrap_output(Vec::new(), age::armor::Format::AsciiArmor).unwrap();
    armor.write_all(&cipher).unwrap();
    let sealed = armor.finish().unwrap();
    assert!(std::str::from_utf8(&sealed).is_ok());
    sealed
}

#[test]
fn a_sealed_note_replacing_the_plain_file_is_reported_as_protected() {
    let (dir, _a, lib) = lib();
    let sealed = armored_note(&lib);
    let line = "- [ ] Private (@2030-01-01 09:00 UTC)\n";
    let plain = format!("{line:<width$}", width = sealed.len());
    let path = write(&lib, "", "Diary", &plain);
    let from = reminder_time("2026-01-01 00:00 UTC", "").unwrap();
    let reminder = lib.reminders(from, 10).unwrap().remove(0);
    // A replacement can arrive before the .age rename is visible.
    overwrite_with_same_task_cache_stamp(&dir.path().join(&path), &sealed);
    let result = lib
        .reminder_task(&reminder.library_id, &reminder.task_id)
        .unwrap();
    assert!(matches!(result, ReminderTask::Unknown), "{result:?}");
    let list = lib.reminders_checked(from, 10).unwrap();
    assert!(list.reminders.is_empty());
    assert_eq!(
        list.unread,
        vec![Unread {
            path,
            reason: UnreadReason::Protected,
        }]
    );
}

#[test]
fn a_truncated_sealed_replacement_keeps_the_reminder_unknown() {
    let (dir, _a, lib) = lib();
    let path = write(&lib, "", "Diary", "- [ ] Private (@2030-01-01 09:00 UTC)\n");
    let reminder = lib.reminders(0, 10).unwrap().remove(0);
    let sealed = armored_note(&lib);
    let first_line = sealed.iter().position(|&byte| byte == b'\n').unwrap();
    let abs = dir.path().join(&path);
    for truncated in [
        &sealed[..first_line + 13],
        b"age-encryption.org/v1\n-> X25519".as_slice(),
        b"-----BEGIN AGE ENCRYPTED FI".as_slice(),
        b"age-encryption.org/v".as_slice(),
    ] {
        std::fs::write(&abs, truncated).unwrap();
        let list = lib.reminders_checked(0, 10).unwrap();
        assert!(list.reminders.is_empty());
        assert_eq!(
            list.unread,
            vec![Unread {
                path: path.clone(),
                reason: UnreadReason::Unreadable,
            }]
        );
        let result = lib
            .reminder_task(&reminder.library_id, &reminder.task_id)
            .unwrap();
        assert!(matches!(result, ReminderTask::Unknown), "{result:?}");
    }
}

#[test]
fn a_note_that_starts_with_a_sealed_file_marker_can_have_plain_tasks() {
    let (_d, _a, lib) = lib();
    for (title, marker) in [
        ("Diary", "age-encryption.org/v1"),
        ("Plans", "-----BEGIN AGE ENCRYPTED FILE-----"),
    ] {
        write(
            &lib,
            "",
            title,
            &format!("{marker}\n\n- [ ] Water plants (@2030-01-01 09:00 UTC)\n"),
        );
    }
    let list = lib.reminders_checked(0, 10).unwrap();
    assert!(list.unread.is_empty(), "{list:?}");
    assert_eq!(list.reminders.len(), 2);
}

#[test]
fn quiz_choices_are_absent_from_tasks_agenda_and_reminders() {
    let (dir, _a, lib) = lib();
    let text = "---\ntags: [quiz]\n---\n## ATP?\n- [x] Mitochondrion\n- [ ] Golgi apparatus 📅 2030-01-01 (@2030-01-01 09:00 UTC)\n";
    let path = write(&lib, "", "Biology", text);
    let list = lib
        .tasks_checked(&TaskFilter {
            include_done: true,
            ..Default::default()
        })
        .unwrap();
    assert_eq!(list, TaskList::default());
    assert!(lib.agenda("2030-01-01", "2030-01-02").unwrap().is_empty());
    assert!(lib.reminders(0, 10).unwrap().is_empty());
    assert_eq!(
        std::fs::read_to_string(dir.path().join(path)).unwrap(),
        text
    );
}

#[test]
fn mixed_quiz_keeps_real_tasks_and_their_original_ids() {
    let (_d, _a, lib) = lib();
    let path = write(
        &lib,
        "",
        "Review",
        "#Quiz/science\n- [ ] Read\n## Correct?\n* [X] True\n+ [ ] False\n## Later\n- [ ] False\n",
    );
    let tasks = lib.tasks(&TaskFilter::default()).unwrap();
    assert_eq!(tasks.len(), 2);
    assert_eq!(tasks[0].text, "Read");
    assert_eq!(tasks[1].line, 6);
    let id = task_id(&path, "markdown", "False", 1);
    assert_eq!(tasks[1].id, id);
    lib.set_task_fields(
        &id,
        &TaskFields {
            due: Some("2030-01-01".into()),
            ..Default::default()
        },
    )
    .unwrap();
    assert_eq!(lib.agenda("2030-01-01", "2030-01-02").unwrap().len(), 1);
    lib.set_task_done(&id, true).unwrap();
    let text = lib.read_text(&path).unwrap();
    assert!(text.contains("+ [ ] False\n## Later\n- [x] False"));
}

#[test]
fn empty_markdown_checkboxes_do_not_renumber_tasks() {
    let tasks = markdown_tasks(
        "A.md",
        "- [ ] Read\n- [ ]   \n- [ ] Read\n- [x] \n- [ ] 📅 2030-01-01\n",
    );
    assert_eq!(tasks.len(), 2);
    for (i, task) in tasks.iter().enumerate() {
        assert_eq!(task.line, (2 * i) as u32);
        assert_eq!(task.id, task_id("A.md", "markdown", "Read", i));
    }
}

#[test]
fn template_folder_changes_apply_to_cached_tasks_and_id_lookups() {
    let (_d, _a, lib) = lib();
    lib.create_folder("", "Templates").unwrap();
    lib.create_folder("Templates", "Nested").unwrap();
    lib.create_folder("", "Templates2").unwrap();
    let template = write(
        &lib,
        "Templates/Nested",
        "Plan",
        "- [ ] Read\n- [ ] {{cursor}}\n",
    );
    let note = lib
        .create_note_from_template("Templates2", "Monday", &template, &Default::default())
        .unwrap();
    let tasks = lib.tasks(&TaskFilter::default()).unwrap();
    assert_eq!(tasks.len(), 1);
    assert_eq!(tasks[0].path, note.path);
    assert_eq!(tasks[0].text, "Read");
    lib.set_setting("templates.folder", r#""/Templates2/""#)
        .unwrap();
    assert!(matches!(
        lib.set_task_done(&tasks[0].id, true),
        Err(Error::NotFound(_))
    ));
    let changed = lib.tasks(&TaskFilter::default()).unwrap();
    assert_eq!(changed.len(), 2);
    assert!(changed.iter().all(|t| t.path == template));
    lib.set_setting("templates.folder", r#""Templates""#)
        .unwrap();
    assert_eq!(lib.tasks(&TaskFilter::default()).unwrap(), tasks);
}

#[test]
fn the_library_root_as_templates_folder_hides_no_tasks() {
    let (_d, _a, lib) = lib();
    write(&lib, "", "Plan", "- [ ] Read\n");
    for root in [r#""""#, r#""/""#] {
        lib.set_setting("templates.folder", root).unwrap();
        assert_eq!(lib.template_settings().folder, "", "{root}");
        assert_eq!(
            lib.tasks(&TaskFilter::default()).unwrap().len(),
            1,
            "{root}"
        );
    }
}

#[test]
fn quiz_tag_changes_invalidate_cached_choices() {
    let (dir, _a, lib) = lib();
    let text = "---\ntags: [work]\n---\n## Plan\n- [x] Read\n- [ ] Write\n";
    let path = write(&lib, "", "Plan", text);
    let abs = dir.path().join(path);
    let tasks = lib.tasks(&TaskFilter::default()).unwrap();
    assert_eq!(tasks.len(), 1);
    std::fs::write(&abs, text.replace("[work]", "[work, quiz]")).unwrap();
    assert!(lib.tasks(&TaskFilter::default()).unwrap().is_empty());
    std::fs::write(&abs, text).unwrap();
    assert_eq!(lib.tasks(&TaskFilter::default()).unwrap(), tasks);
}

#[test]
fn vault_templates_still_report_unread_sources() {
    let (dir, _a, lib) = lib();
    lib.create_folder("", "Forms").unwrap();
    let path = write(&lib, "Forms", "Plan", "- [ ] Read\n");
    assert_eq!(lib.tasks(&TaskFilter::default()).unwrap().len(), 1);
    let vault = dir.path().join(".obsidian");
    std::fs::create_dir_all(&vault).unwrap();
    std::fs::write(vault.join("templates.json"), r#"{"folder":"Forms"}"#).unwrap();
    assert_eq!(lib.templates().unwrap()[0].path, path);
    assert_eq!(
        lib.tasks_checked(&TaskFilter::default()).unwrap(),
        TaskList::default()
    );

    let abs = dir.path().join(&path);
    std::fs::write(&abs, [0xff]).unwrap();
    assert_eq!(
        lib.tasks_checked(&TaskFilter::default()).unwrap().unread,
        [Unread {
            path: path.clone(),
            reason: UnreadReason::Unreadable
        }]
    );
    std::fs::write(crate::vault::files::age_path(&abs), b"sealed bytes").unwrap();
    assert!(
        lib.tasks_checked(&TaskFilter::default())
            .unwrap()
            .unread
            .contains(&Unread {
                path,
                reason: UnreadReason::Protected
            })
    );
}

#[cfg(unix)]
#[test]
fn unchanged_notes_are_not_read_again_on_a_cache_hit() {
    let (dir, _a, lib) = lib();
    let path = write(&lib, "", "Plan", "- [ ] Read\n");
    let abs = dir.path().join(&path);
    let list = lib.tasks_checked(&TaskFilter::default()).unwrap();
    assert_eq!(list.tasks.len(), 1);
    // Deny reads without changing the file stamp. A fresh reminder scan
    // must still detect the permission change.
    require_permission_denied(make_unreadable(&abs));
    let cached = lib.tasks_checked(&TaskFilter::default());
    let fresh = lib.reminders_checked(0, 10);
    make_readable(&abs, 0o644);
    assert_eq!(cached.unwrap(), list);
    assert_eq!(
        fresh.unwrap().unread,
        [Unread {
            path,
            reason: UnreadReason::Unreadable
        }]
    );
}

#[test]
fn two_thousand_task_rows() {
    let (dir, _data, library) = lib();
    for file in 0..400 {
        let mut text = format!("- [ ] Parent {file}\n");
        for child in 0..4 {
            text.push_str(&format!(
                "  - [ ] Child {file}-{child} #tag 📅 2030-01-01\n"
            ));
        }
        std::fs::write(dir.path().join(format!("{file}.md")), text).unwrap();
    }
    library.reindex().unwrap();
    for phase in ["cold", "warm"] {
        let start = std::time::Instant::now();
        let rows = library.tasks(&TaskFilter::default()).unwrap();
        eprintln!("2000 rows {phase} {:?}", start.elapsed());
        assert_eq!(rows.len(), 2000);
    }
}

#[test]
fn steps_preserve_task_rows_and_count_direct_children_before_filtering() {
    let (_d, _a, lib) = lib();
    let path = write(
        &lib,
        "",
        "Plan",
        "- [ ] Plan\n\t* [x] One\n        + [ ] Detail\n    - ordinary\n    - [ ] Two\n- [ ] Next\n",
    );
    let rows = lib.tasks(&TaskFilter::default()).unwrap();
    assert_eq!(rows.len(), 4);
    let parent = rows.iter().find(|t| t.text == "Plan").unwrap();
    assert_eq!((parent.steps_done, parent.steps_total), (1, 2));
    let steps = lib.task_steps(&path, &parent.id).unwrap().steps;
    assert_eq!(steps[0].text, "One");
    assert!(steps[0].done);
    assert_eq!(steps[1].text, "Two");
    assert_eq!(
        lib.task_steps(&path, &steps[0].id).unwrap().steps[0].text,
        "Detail"
    );
    let filtered = lib
        .tasks(&TaskFilter {
            query: "Plan".into(),
            ..Default::default()
        })
        .unwrap();
    assert_eq!(filtered.as_slice(), std::slice::from_ref(parent));
}

#[test]
fn steps_edit_one_line_in_the_live_note_and_undo() {
    let (_d, _a, lib) = lib();
    let original = "- [ ] 🪴 Plan\r\n\t3) [ ]  First  📅 2030-01-01 [extra:: keep] ^a\r\n\t- ordinary\r\n- [ ] Next";
    let path = write(&lib, "", "Plan", original);
    let note = lib.open_note(&path).unwrap();
    let id = &markdown_tasks(&path, original)[0].id;
    let read = || lib.task_steps(&path, id).unwrap();
    let edit = |action| {
        lib.edit_task_step(&path, id, &read().revision, action)
            .unwrap()
    };
    let first = read().steps.remove(0);
    assert_eq!(first.text, "First");
    edit(StepEdit::Rename {
        id: first.id,
        text: "Second".into(),
    });
    assert_eq!(note.text(), original.replace("First", "Second"));
    assert!(note.undo());
    assert_eq!(note.text(), original);
    let child = read().steps.remove(0).id;
    for done in [true, false] {
        edit(StepEdit::SetDone {
            id: child.clone(),
            done,
        });
        assert_eq!(read().steps[0].id, child);
        assert_eq!(read().steps[0].done, done);
    }
    assert_eq!(note.text(), original);
    edit(StepEdit::Add {
        text: "Last".into(),
    });
    assert_eq!(
        note.text(),
        original.replace("- [ ] Next", "\t3) [ ] Last\r\n- [ ] Next")
    );
    edit(StepEdit::Remove {
        id: read().steps[1].id.clone(),
    });
    assert_eq!(note.text(), original);
}

#[test]
fn steps_reject_stale_disk_and_unsaved_edits() {
    let (dir, _a, lib) = lib();
    let original = "- [ ] Parent\n  - [ ] Step\n";
    let path = write(&lib, "", "Plan", original);
    let id = &markdown_tasks(&path, original)[0].id;
    let note = lib.open_note(&path).unwrap();
    let snapshot = lib.task_steps(&path, id).unwrap();
    let edit = || {
        lib.edit_task_step(
            &path,
            id,
            &snapshot.revision,
            StepEdit::Remove {
                id: snapshot.steps[0].id.clone(),
            },
        )
    };
    note.insert(0, "Other\n").unwrap();
    assert!(matches!(edit(), Err(Error::InvalidArgument(_))));
    assert!(note.undo());
    std::fs::write(dir.path().join(&path), format!("{original}External")).unwrap();
    assert!(matches!(edit(), Err(Error::InvalidArgument(_))));
    assert_eq!(note.text(), original);
    assert!(
        std::fs::read_to_string(dir.path().join(&path))
            .unwrap()
            .ends_with("External")
    );
}

#[test]
fn steps_are_hidden_after_locking_even_with_a_cached_parent() {
    let (_d, _a, lib) = lib();
    let path = write(&lib, "", "Plan", "- [ ] Parent\n  - [x] Private\n");
    let id = &lib.tasks(&TaskFilter::default()).unwrap()[0].id;
    let snapshot = lib.task_steps(&path, id).unwrap();
    lib.set_up_encryption("correct horse battery staple", false)
        .unwrap();
    let sealed = lib.encrypt_item(&path).unwrap();
    lib.lock_encryption().unwrap();
    assert!(lib.tasks(&TaskFilter::default()).unwrap().is_empty());
    for name in [&path, &sealed.path] {
        assert!(matches!(lib.task_steps(name, id), Err(Error::Locked)));
        assert!(matches!(
            lib.edit_task_step(
                name,
                id,
                &snapshot.revision,
                StepEdit::Add { text: "No".into() }
            ),
            Err(Error::Locked)
        ));
    }
}

#[test]
fn steps_stay_with_the_completed_occurrence() {
    let (_d, _a, lib) = lib();
    let path = write(
        &lib,
        "",
        "Plan",
        "- [ ] Parent 🔁 every week 📅 2030-01-01\n  - [ ] Child\n  - [x] Done\n",
    );
    let id = lib
        .tasks(&TaskFilter::default())
        .unwrap()
        .into_iter()
        .find(|t| t.line == 0)
        .unwrap()
        .id;
    let next = lib.set_task_done(&id, true).unwrap().unwrap();
    assert_eq!(next.steps_total, 0);
    let text = lib.current_text(&path).unwrap();
    assert!(text.ends_with("\n  - [ ] Child\n  - [x] Done\n"));
    let rows = markdown_tasks(&path, &text);
    assert!(rows[1].done);
    assert_eq!((rows[1].steps_done, rows[1].steps_total), (1, 2));
}

fn replica(root: &Path) -> (tempfile::TempDir, tempfile::TempDir, Library) {
    let b_dir = tempfile::tempdir().unwrap();
    let b_data = tempfile::tempdir().unwrap();
    std::fs::create_dir_all(b_dir.path().join(".inkstead")).unwrap();
    std::fs::copy(
        root.join(".inkstead/library.json"),
        b_dir.path().join(".inkstead/library.json"),
    )
    .unwrap();
    let b = Library::open_with(
        b_dir.path(),
        OpenOptions {
            device_id: None,
            app_data_dir: Some(b_data.path().to_owned()),
            ..Default::default()
        },
    )
    .unwrap();
    (b_dir, b_data, b)
}

fn send(from: &Library, to: &Library) {
    let ids: Vec<String> = from.log().doc_ids().unwrap().into_iter().collect();
    let updates: Vec<(String, Vec<u8>)> = ids
        .iter()
        .filter_map(|d| {
            crate::crdt::stored_state(from.log(), d)
                .unwrap()
                .map(|s| (d.clone(), s))
        })
        .collect();
    to.apply_remote_batch(&updates).unwrap();
}

#[test]
fn steps_merge_independent_edits_on_two_devices() {
    let (dir, _ad, a) = lib();
    let original = "- [ ] Parent\n  - [ ] First\n  - [ ] Second";
    let path = write(&a, "", "Plan", original);
    let id = &markdown_tasks(&path, original)[0].id;
    let (_bd, _data, b) = replica(dir.path());
    send(&a, &b);
    let left = a.task_steps(&path, id).unwrap();
    let right = b.task_steps(&path, id).unwrap();
    a.edit_task_step(
        &path,
        id,
        &left.revision,
        StepEdit::Rename {
            id: left.steps[0].id.clone(),
            text: "Changed".into(),
        },
    )
    .unwrap();
    b.edit_task_step(
        &path,
        id,
        &right.revision,
        StepEdit::SetDone {
            id: right.steps[1].id.clone(),
            done: true,
        },
    )
    .unwrap();
    send(&a, &b);
    send(&b, &a);
    for device in [&a, &b] {
        assert_eq!(
            device.current_text(&path).unwrap(),
            "- [ ] Parent\n  - [ ] Changed\n  - [x] Second"
        );
    }
}

#[test]
fn steps_cannot_edit_other_parents_or_insert_hidden_lines() {
    let (_d, _a, lib) = lib();
    let original =
        "- [ ] Parent\n  - [ ] Same\n- [ ] Other\n  - [ ] Same\n  ```\n  - [ ] Example\n";
    let path = write(&lib, "", "Plan", original);
    let tasks = markdown_tasks(&path, original);
    assert_eq!(tasks.len(), 4);
    let id = &tasks[2].id;
    let snapshot = lib.task_steps(&path, id).unwrap();
    assert_eq!(snapshot.steps.len(), 1);
    for edit in [
        StepEdit::Remove {
            id: tasks[1].id.clone(),
        },
        StepEdit::Add {
            text: "Hidden".into(),
        },
        StepEdit::Rename {
            id: tasks[3].id.clone(),
            text: "New\n- [ ] Other".into(),
        },
    ] {
        assert!(
            lib.edit_task_step(&path, id, &snapshot.revision, edit)
                .is_err()
        );
    }
    assert_eq!(lib.current_text(&path).unwrap(), original);
}
