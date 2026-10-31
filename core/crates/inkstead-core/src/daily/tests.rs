// SPDX-License-Identifier: GPL-3.0-or-later

use super::*;
use crate::library::{Library, OpenOptions};

fn open(dir: &std::path::Path, data: &std::path::Path) -> Library {
    Library::open_with(
        dir,
        OpenOptions {
            device_id: None,
            app_data_dir: Some(data.to_owned()),
            ..Default::default()
        },
    )
    .unwrap()
}

/// Sends the full state of every document of `from` to `to`.
fn sync_all(from: &Library, to: &Library) {
    let mut ids: Vec<String> = from.log().doc_ids().unwrap().into_iter().collect();
    ids.sort();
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
fn derived_ids_are_stable() {
    let a = derived_id("01JBX4Q8RW3KZ5V7N2M4C6T8E0", "Daily notes/2026-10-25.md");
    let b = derived_id("01JBX4Q8RW3KZ5V7N2M4C6T8E0", "Daily notes/2026-10-25.md");
    let c = derived_id("01JBX4Q8RW3KZ5V7N2M4C6T8E0", "Daily notes/2026-10-26.md");
    assert_eq!(a, b);
    assert_ne!(a, c);
    assert_eq!(a.as_str().len(), 28);
    assert_eq!(initial_update("x\n"), initial_update("x\n"));
}

#[test]
fn creates_from_the_template() {
    let dir = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let lib = open(dir.path(), data.path());
    lib.create_folder("", "Templates").unwrap();
    let t = lib.create_note("Templates", "Daily").unwrap();
    let note = lib.open_note(&t.path).unwrap();
    note.set_text(
        "# {{date:dddd D MMMM YYYY}}\n\n[[{{yesterday}}]] | [[{{tomorrow}}]]\n{{time}}\n",
    );
    note.save().unwrap();
    drop(note);
    lib.set_setting("daily.template", "\"Templates/Daily\"")
        .unwrap();
    let item = lib.daily_note("2026-10-25").unwrap();
    assert_eq!(item.path, "Daily notes/2026-10-25.md");
    let text = std::fs::read_to_string(dir.path().join(&item.path)).unwrap();
    assert_eq!(
        text,
        "# Sunday 25 October 2026\n\n[[2026-10-24]] | [[2026-10-26]]\n00:00\n"
    );
    // Opening again gives the same note, untouched.
    let note = lib.open_note(&item.path).unwrap();
    note.insert(note.len_utf16(), "More\n").unwrap();
    note.save().unwrap();
    assert_eq!(lib.daily_note("2026-10-25").unwrap().path, item.path);
    assert!(note.text().ends_with("More\n"));
    // Other days, months and steps.
    lib.daily_note("2026-10-27").unwrap();
    lib.daily_note("2026-11-02").unwrap();
    assert_eq!(
        lib.daily_note_dates("2026-10").unwrap(),
        ["2026-10-25", "2026-10-27"]
    );
    let next = lib.adjacent_daily(&item.path, 1).unwrap().unwrap();
    assert_eq!(next.name, "2026-10-27");
    let two = lib.adjacent_daily(&item.path, 2).unwrap().unwrap();
    assert_eq!(two.name, "2026-11-02");
    assert!(lib.adjacent_daily(&item.path, -1).unwrap().is_none());
    // Today exists after asking for it.
    let today = lib.daily_note("").unwrap();
    assert!(today.path.starts_with("Daily notes/"));
    // A nested format makes folders.
    lib.set_setting("daily.format", "\"YYYY/MM/YYYY-MM-DD\"")
        .unwrap();
    let nested = lib.daily_note("2027-01-05").unwrap();
    assert_eq!(nested.path, "Daily notes/2027/01/2027-01-05.md");
    assert_eq!(
        lib.tree().id_at("Daily notes/2027").cloned(),
        Some(derived_id(lib.id(), "Daily notes/2027"))
    );
}

#[test]
fn two_devices_create_the_same_day_offline() {
    let a_dir = tempfile::tempdir().unwrap();
    let a_data = tempfile::tempdir().unwrap();
    let a = open(a_dir.path(), a_data.path());
    a.create_folder("", "Templates").unwrap();
    let t = a.create_note("Templates", "Day").unwrap();
    let note = a.open_note(&t.path).unwrap();
    note.set_text("---\ntags: [daily]\n---\n# {{title}}\n\n## Tasks\n");
    note.save().unwrap();
    drop(note);
    a.set_setting("daily.template", "\"Templates/Day.md\"")
        .unwrap();

    // Device B: the same library, synced once.
    let b_dir = tempfile::tempdir().unwrap();
    let b_data = tempfile::tempdir().unwrap();
    std::fs::create_dir_all(b_dir.path().join(".inkstead")).unwrap();
    std::fs::copy(
        a_dir.path().join(".inkstead/library.json"),
        b_dir.path().join(".inkstead/library.json"),
    )
    .unwrap();
    let b = open(b_dir.path(), b_data.path());
    assert_eq!(a.id(), b.id());
    assert_ne!(a.device_id(), b.device_id());
    sync_all(&a, &b);
    assert!(b_dir.path().join("Templates/Day.md").is_file());

    // Both open the same day offline and type a line.
    for (lib, line) in [(&a, "- from the iPad\n"), (&b, "- from the phone\n")] {
        let item = lib.daily_note("2026-10-25").unwrap();
        let note = lib.open_note(&item.path).unwrap();
        note.insert(note.len_utf16(), line).unwrap();
        note.save().unwrap();
    }

    // They meet.
    sync_all(&a, &b);
    sync_all(&b, &a);
    for (lib, dir) in [(&a, &a_dir), (&b, &b_dir)] {
        let note = lib.open_note("Daily notes/2026-10-25.md").unwrap();
        let text = note.text();
        assert_eq!(text.matches("## Tasks").count(), 1, "{text}");
        assert_eq!(text.matches("tags: [daily]").count(), 1, "{text}");
        assert!(text.contains("- from the iPad\n"), "{text}");
        assert!(text.contains("- from the phone\n"), "{text}");
        assert!(
            text.starts_with("---\ntags: [daily]\n---\n# 2026-10-25\n"),
            "{text}"
        );
        note.save().unwrap();
        let disk = std::fs::read_to_string(dir.path().join("Daily notes/2026-10-25.md")).unwrap();
        assert_eq!(disk, text);
        let names: Vec<String> = lib
            .list_folder("Daily notes", Default::default())
            .unwrap()
            .into_iter()
            .map(|i| i.name)
            .collect();
        assert_eq!(names, ["2026-10-25"]);
        let roots: Vec<String> = lib
            .list_folder("", Default::default())
            .unwrap()
            .into_iter()
            .map(|i| i.name)
            .collect();
        assert_eq!(roots, ["Daily notes", "Templates"]);
    }
}

#[test]
fn lines_typed_offline_on_two_devices_stay_lines() {
    let a_dir = tempfile::tempdir().unwrap();
    let a_data = tempfile::tempdir().unwrap();
    let a = open(a_dir.path(), a_data.path());
    a.create_folder("", "Templates").unwrap();
    let t = a.create_note("Templates", "Day").unwrap();
    let note = a.open_note(&t.path).unwrap();
    note.set_text("# {{title}}\n\n## Tasks\n");
    note.save().unwrap();
    drop(note);
    a.set_setting("daily.template", "\"Templates/Day.md\"")
        .unwrap();
    let b_dir = tempfile::tempdir().unwrap();
    let b_data = tempfile::tempdir().unwrap();
    std::fs::create_dir_all(b_dir.path().join(".inkstead")).unwrap();
    std::fs::copy(
        a_dir.path().join(".inkstead/library.json"),
        b_dir.path().join(".inkstead/library.json"),
    )
    .unwrap();
    let b = open(b_dir.path(), b_data.path());
    sync_all(&a, &b);

    // Each types a line without pressing return at the end.
    for (lib, line) in [(&a, "- from the iPad"), (&b, "- from the phone")] {
        let item = lib.daily_note("2026-10-25").unwrap();
        let note = lib.open_note(&item.path).unwrap();
        note.insert(note.len_utf16(), line).unwrap();
        note.save().unwrap();
    }
    // They meet; the repair one of them makes goes to the other.
    sync_all(&a, &b);
    sync_all(&b, &a);
    sync_all(&a, &b);
    let mut texts = Vec::new();
    for (lib, dir) in [(&a, &a_dir), (&b, &b_dir)] {
        let note = lib.open_note("Daily notes/2026-10-25.md").unwrap();
        let text = note.text();
        let lines: Vec<&str> = text.lines().collect();
        assert_eq!(lines.len(), 5, "{text:?}");
        assert!(lines.contains(&"- from the iPad"), "{text:?}");
        assert!(lines.contains(&"- from the phone"), "{text:?}");
        assert!(
            text.starts_with("# 2026-10-25\n\n## Tasks\n- from the "),
            "{text:?}"
        );
        let disk = std::fs::read_to_string(dir.path().join("Daily notes/2026-10-25.md")).unwrap();
        assert_eq!(disk, text);
        texts.push(text);
    }
    assert_eq!(texts[0], texts[1]);
}

#[test]
fn vault_daily_settings() {
    let dir = tempfile::tempdir().unwrap();
    let o = dir.path().join(".obsidian");
    std::fs::create_dir_all(&o).unwrap();
    std::fs::write(
        o.join("daily-notes.json"),
        r#"{"folder":"Journal","format":"YYYY/MM-MMMM/YYYY-MM-DD dddd","template":"Meta/Daily"}"#,
    )
    .unwrap();
    std::fs::create_dir_all(dir.path().join("Meta")).unwrap();
    std::fs::write(dir.path().join("Meta/Daily.md"), "Day {{date:D}}\n").unwrap();
    let before = std::fs::read(o.join("daily-notes.json")).unwrap();
    let data = tempfile::tempdir().unwrap();
    let lib = open(dir.path(), data.path());
    let item = lib.daily_note("2026-10-25").unwrap();
    assert_eq!(item.path, "Journal/2026/10-October/2026-10-25 Sunday.md");
    assert_eq!(
        std::fs::read_to_string(dir.path().join(&item.path)).unwrap(),
        "Day 25\n"
    );
    assert_eq!(lib.daily_note_dates("2026-10").unwrap(), ["2026-10-25"]);
    assert_eq!(std::fs::read(o.join("daily-notes.json")).unwrap(), before);
}
