// SPDX-License-Identifier: GPL-3.0-or-later

use super::*;
use crate::library::{Library, OpenOptions};

fn lib() -> (tempfile::TempDir, tempfile::TempDir, Library) {
    let dir = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let lib = Library::open_with(
        dir.path(),
        OpenOptions {
            device_id: None,
            app_data_dir: Some(data.path().to_owned()),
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
    assert_eq!(
        baghdad.id,
        reminder_id(&baghdad.path, "Fixed zone", baghdad.fire_at_ms)
    );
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
    let b_dir = tempfile::tempdir().unwrap();
    let b_data = tempfile::tempdir().unwrap();
    std::fs::create_dir_all(b_dir.path().join(".inkstead")).unwrap();
    std::fs::copy(
        a_dir.path().join(".inkstead/library.json"),
        b_dir.path().join(".inkstead/library.json"),
    )
    .unwrap();
    let b = Library::open_with(
        b_dir.path(),
        OpenOptions {
            device_id: None,
            app_data_dir: Some(b_data.path().to_owned()),
        },
    )
    .unwrap();
    let send = |from: &Library, to: &Library| {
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
    };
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
