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
            ..Default::default()
        },
    )
    .unwrap();
    (dir, data, lib)
}

fn books(dir: &std::path::Path) {
    let b = dir.join("Books");
    std::fs::create_dir_all(&b).unwrap();
    for (name, body) in [
        (
            "Hobbit",
            "---\ntags: [book, fantasy]\nstatus: reading\nauthor: \"[[Tolkien]]\"\npages: 310\nprice: 12\n---\n# Hobbit\n",
        ),
        (
            "Dune",
            "---\ntags: [book]\nstatus: done\npages: 600\nprice: 15\n---\nAbout [[Herbert]].\n",
        ),
        (
            "Emma",
            "---\ntags: [book]\nstatus: todo\npages: 470\n---\n#classic\n",
        ),
        ("Notes", "---\nstatus: reading\n---\nNot a book.\n"),
    ] {
        std::fs::write(b.join(format!("{name}.md")), body).unwrap();
    }
    std::fs::write(
        dir.join("Other.md"),
        "---\ntags: [book]\nstatus: todo\npages: 90\n---\n",
    )
    .unwrap();
}

const BASE: &str = r#"# A comment that stays.
filters:
  and:
    - file.hasTag("book")
formulas:
  ppp: "price / pages * 100"
properties:
  status:
    displayName: Status
  future: { width: 120 }
somethingNew: keep me
views:
  - type: table
    name: Books
    filters: 'file.inFolder("Books")'
    order:
      - file.name
      - status
      - pages
      - formula.ppp
    sort:
      - property: pages
        direction: DESC
  - type: kanban
    name: Board
    groupBy:
      property: status
      direction: ASC
    order: [file.name]
  - type: cards
    name: Cards
    image: cover
    filters:
      or:
        - pages > 500
        - status == "todo"
    order: [file.name]
    sort: [file.name]
"#;

#[test]
fn fixtures_give_the_expected_rows() {
    let (dir, _a, lib) = lib();
    books(dir.path());
    std::fs::write(dir.path().join("Reading.base"), BASE).unwrap();
    lib.reindex().ok();
    let r = lib.base_query("Reading.base", "", 0, 0).unwrap();
    assert_eq!(r.unsupported, None);
    assert_eq!(r.views.len(), 3);
    assert_eq!(r.views[1].kind, "kanban");
    assert_eq!(r.views[1].group_by.as_deref(), Some("status"));
    assert_eq!(r.columns, ["file.name", "status", "pages", "formula.ppp"]);
    assert_eq!(r.titles, ["Name", "Status", "pages", "ppp"]);
    let names: Vec<&str> = r.rows.iter().map(|x| x.cells[0].as_str()).collect();
    assert_eq!(names, ["Dune", "Emma", "Hobbit"]);
    assert_eq!(r.rows[0].cells[3], "2.5");
    assert_eq!(r.rows[1].cells[3], "");
    let board = lib.base_query("Reading.base", "Board", 0, 0).unwrap();
    assert_eq!(board.groups, ["done", "reading", "todo"]);
    let todo: Vec<&str> = board
        .rows
        .iter()
        .filter(|x| x.group == "todo")
        .map(|x| x.cells[0].as_str())
        .collect();
    assert_eq!(todo, ["Emma", "Other"]);
    let cards = lib.base_query("Reading.base", "Cards", 0, 2).unwrap();
    let names: Vec<&str> = cards.rows.iter().map(|x| x.cells[0].as_str()).collect();
    assert_eq!(names, ["Dune", "Emma"]);
    let page2 = lib.base_query("Reading.base", "Cards", 2, 2).unwrap();
    assert_eq!(page2.rows.len(), 1);
    // The base file is never rewritten.
    assert_eq!(
        std::fs::read_to_string(dir.path().join("Reading.base")).unwrap(),
        BASE
    );
    assert!(lib.base_query("Reading.base", "Nope", 0, 0).is_err());
}

#[test]
fn an_emptied_column_stays() {
    let (dir, _a, lib) = lib();
    books(dir.path());
    std::fs::write(dir.path().join("Reading.base"), BASE).unwrap();
    lib.reindex().ok();
    let board = lib.base_query("Reading.base", "Board", 0, 0).unwrap();
    assert_eq!(board.groups, ["done", "reading", "todo"]);
    // Dune, the only "done" card, moves to "reading": "done" stays empty.
    lib.set_note_property("Books/Dune.md", "status", "reading")
        .unwrap();
    let board = lib.base_query("Reading.base", "Board", 0, 0).unwrap();
    assert_eq!(board.groups, ["done", "reading", "todo"]);
    assert!(board.rows.iter().all(|r| r.group != "done"));
    // And back.
    lib.set_note_property("Books/Dune.md", "status", "done")
        .unwrap();
    let board = lib.base_query("Reading.base", "Board", 0, 0).unwrap();
    let done: Vec<&str> = board
        .rows
        .iter()
        .filter(|x| x.group == "done")
        .map(|x| x.cells[0].as_str())
        .collect();
    assert_eq!(done, ["Dune"]);
    // A new value adds its column in order.
    lib.set_note_property("Books/Emma.md", "status", "paused")
        .unwrap();
    let board = lib.base_query("Reading.base", "Board", 0, 0).unwrap();
    assert_eq!(board.groups, ["done", "paused", "reading", "todo"]);
    // A changed base starts again from its cards.
    std::fs::write(
        dir.path().join("Reading.base"),
        BASE.replace("A comment that stays", "Changed"),
    )
    .unwrap();
    lib.set_note_property("Books/Dune.md", "status", "reading")
        .unwrap();
    let board = lib.base_query("Reading.base", "Board", 0, 0).unwrap();
    assert_eq!(board.groups, ["paused", "reading", "todo"]);
}

#[test]
fn unsupported_gives_a_notice_and_no_rows() {
    let (dir, _a, lib) = lib();
    books(dir.path());
    std::fs::write(
        dir.path().join("Odd.base"),
        "filters: 'file.backlinks.length > 2'\nviews:\n  - type: table\n    name: T\n",
    )
    .unwrap();
    let r = lib.base_query("Odd.base", "", 0, 0).unwrap();
    assert!(r.unsupported.as_deref().unwrap().contains("file.backlinks"));
    assert!(r.rows.is_empty());
    std::fs::write(
        dir.path().join("Odd2.base"),
        "views:\n  - type: table\n    name: T\n    order: [file.name]\n    sort:\n      - property: values.map(x)\n",
    )
    .unwrap();
    let r = lib.base_query("Odd2.base", "", 0, 0).unwrap();
    assert!(r.unsupported.is_some());
    assert_eq!(r.views.len(), 1);
}

#[test]
fn blocks_edits_and_new_bases() {
    let (dir, _a, lib) = lib();
    books(dir.path());
    std::fs::write(
        dir.path().join("Home.md"),
        "# Home\n\n```dataview\nTABLE x\n```\n\n```base\nfilters: 'status == \"todo\"'\nviews:\n  - type: list\n    name: Todo\n```\n\n```base\nviews:\n  - type: table\n```\n",
    )
    .unwrap();
    lib.reindex().ok();
    let r = lib.base_query("Home.md#0", "", 0, 0).unwrap();
    assert_eq!(r.views[0].kind, "list");
    assert_eq!(r.rows.len(), 2);
    let all = lib.base_query("Home.md#1", "", 0, 0).unwrap();
    assert_eq!(all.rows.len(), 6);
    // Kanban: moving a card sets the property, only that line changes.
    lib.set_note_property("Books/Emma.md", "status", "done")
        .unwrap();
    let emma = std::fs::read_to_string(dir.path().join("Books/Emma.md")).unwrap();
    assert_eq!(
        emma,
        "---\ntags: [book]\nstatus: done\npages: 470\n---\n#classic\n"
    );
    lib.set_note_property("Books/Emma.md", "status", "")
        .unwrap();
    let emma = std::fs::read_to_string(dir.path().join("Books/Emma.md")).unwrap();
    assert!(!emma.contains("status"));
    lib.set_note_property("Books/Emma.md", "genre", "[\"classic\",\"romance\"]")
        .unwrap();
    let emma = std::fs::read_to_string(dir.path().join("Books/Emma.md")).unwrap();
    assert!(emma.contains("genre:\n  - classic\n  - romance\n"));
    std::fs::write(dir.path().join("Books/Board.base"), BASE).unwrap();
    lib.reindex().ok();
    let made = lib
        .create_note_in_group("Books/Board.base", "Board", "todo", "Ulysses")
        .unwrap();
    assert_eq!(made.path, "Books/Ulysses.md");
    let text = std::fs::read_to_string(dir.path().join("Books/Ulysses.md")).unwrap();
    assert!(text.starts_with("---\nstatus: todo\n---\n"), "{text}");
    let b = lib.new_base("", "Reading list", "Books").unwrap();
    assert_eq!(b.path, "Reading list.base");
    assert_eq!(b.kind, ItemKind::Text);
    let text = std::fs::read_to_string(dir.path().join("Reading list.base")).unwrap();
    assert!(
        text.starts_with("filters:\n  and:\n    - file.inFolder(\"Books\")\n"),
        "{text}"
    );
    let r = lib.base_query("Reading list.base", "", 0, 0).unwrap();
    assert_eq!(r.rows.len(), 5);
}

#[test]
#[ignore = "timing: run with --release -- --ignored"]
fn ten_thousand_notes() {
    let (dir, _a, lib) = lib();
    for i in 0..10_000 {
        let sub = dir.path().join(format!("F{}", i % 50));
        std::fs::create_dir_all(&sub).unwrap();
        std::fs::write(
            sub.join(format!("n{i}.md")),
            format!(
                "---\ntags: [t{}]\nstatus: {}\npages: {}\n---\nBody {i}\n",
                i % 10,
                ["todo", "reading", "done"][i % 3],
                i % 997
            ),
        )
        .unwrap();
    }
    std::fs::write(
        dir.path().join("Big.base"),
        "filters: 'file.hasTag(\"t3\") || pages > 900'\nviews:\n  - type: table\n    name: T\n    filters: 'status != \"done\"'\n    order: [file.name, status, pages]\n    sort:\n      - property: pages\n        direction: DESC\n      - property: file.name\n",
    )
    .unwrap();
    lib.reindex().ok();
    let start = std::time::Instant::now();
    let r = lib.base_query("Big.base", "", 0, 100).unwrap();
    let cold = start.elapsed().as_secs_f64() * 1000.0;
    let start = std::time::Instant::now();
    let again = lib.base_query("Big.base", "", 0, 100).unwrap();
    let warm = start.elapsed().as_secs_f64() * 1000.0;
    eprintln!("bases: 10,000 notes, filtered and sorted: {cold:.1} ms first, {warm:.1} ms after");
    assert_eq!(r.rows.len(), 100);
    assert_eq!(r, again);
    assert!(warm < 300.0, "{warm} ms");
}
