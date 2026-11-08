// SPDX-License-Identifier: GPL-3.0-or-later

use super::*;
use crate::{Library, NotebookId};

fn book() -> (tempfile::TempDir, Library, Notebook) {
    let dir = tempfile::tempdir().unwrap();
    let lib = Library::open(dir.path()).unwrap();
    let summary = lib.create_notebook("Paper").unwrap();
    let book = lib
        .open_notebook(&NotebookId::parse(&summary.id).unwrap())
        .unwrap();
    (dir, lib, book)
}

fn paper(template: &str, size: &str, orientation: Orientation, color: &str) -> Paper {
    Paper {
        template: template.into(),
        size: size.into(),
        orientation,
        color: color.into(),
    }
}

#[test]
fn colors_normalize_and_tell_dark_paper() {
    assert_eq!(normalize_color("").unwrap(), None);
    assert_eq!(normalize_color("white").unwrap(), None);
    assert_eq!(normalize_color("#ffffff").unwrap(), None);
    assert_eq!(
        normalize_color("Cream").unwrap().as_deref(),
        Some("#FBF6EAFF")
    );
    assert_eq!(
        normalize_color("#eef1f1").unwrap().as_deref(),
        Some("#EEF1F1FF")
    );
    assert!(normalize_color("teal").is_err());
    assert!(normalize_color("#12345").is_err());
    assert_eq!(color_name("#1E2526FF"), Some("dark"));
    assert_eq!(color_name(""), Some("white"));
    assert_eq!(color_name("#123456"), None);
    assert!(is_dark("dark"));
    assert!(!is_dark("cream"));
    assert!(!is_dark(""));
    assert_eq!(line_color("dark"), DARK_LINE_COLOR);
    assert_eq!(line_color("gray"), template::SVG_LINE_COLOR);
}

#[test]
fn a_page_gets_size_orientation_and_color_and_keeps_them() {
    let (_dir, lib, book) = book();
    let added = book
        .insert_page_with(
            1,
            &paper("dotted", "Letter", Orientation::Landscape, "cream"),
        )
        .unwrap();
    assert_eq!((added.width, added.height), (792.0, 612.0));
    assert_eq!(added.template, "dotted");
    let p = book.page_paper(&added.id).unwrap();
    assert_eq!(
        p,
        paper("dotted", "Letter", Orientation::Landscape, "#FBF6EAFF")
    );
    let svg = book.page_svg(&added.id).unwrap();
    assert!(svg.contains("fill=\"#FBF6EA\""), "{svg}");
    let json = std::fs::read_to_string(book.dir().join("book.json")).unwrap();
    assert!(json.contains("\"paperColor\": \"#FBF6EAFF\""), "{json}");
    assert!(json.contains("\"size\": \"Letter\""));

    // Read back from book.json in a fresh library.
    let id = book.id().clone();
    drop(book);
    drop(lib);
    let lib = Library::open(_dir.path()).unwrap();
    let book = lib.open_notebook(&id).unwrap();
    assert_eq!(book.page_papers()[1].1.color, "#FBF6EAFF");
    assert!(
        book.insert_page_with(0, &paper("lined", "B5", Orientation::Portrait, ""))
            .is_err()
    );
    assert!(
        book.insert_page_with(0, &paper("lined", "A4", Orientation::Portrait, "pink"))
            .is_err()
    );
}

#[test]
fn change_paper_keeps_the_ink_and_dark_paper_gets_light_lines() {
    let (_dir, _lib, book) = book();
    let id = book.pages()[0].id.clone();
    book.set_page_paper(&id, "grid", "dark").unwrap();
    let p = book.page_paper(&id).unwrap();
    assert_eq!(
        (p.template.as_str(), p.color.as_str()),
        ("grid", "#1E2526FF")
    );
    let svg = book.page_svg(&id).unwrap();
    assert!(svg.contains("fill=\"#1E2526\""));
    assert!(svg.contains(&format!("stroke=\"{DARK_LINE_COLOR}\"")));
    book.set_page_paper(&id, "lined", "white").unwrap();
    assert_eq!(book.page_paper(&id).unwrap().color, "");
    assert!(book.page_svg(&id).unwrap().contains("fill=\"#FFFFFF\""));
}

#[test]
fn use_for_new_pages_sets_the_paper_a_new_page_gets() {
    let (_dir, _lib, book) = book();
    // Without defaults: the page before.
    let first = book.pages()[0].id.clone();
    book.set_page_paper(&first, "grid", "gray").unwrap();
    assert_eq!(
        book.new_page_paper(1),
        paper("grid", "A4", Orientation::Portrait, "#EEF1F1FF")
    );
    assert_eq!(book.page_defaults(), None);
    let chosen = paper("dotted", "A5", Orientation::Portrait, "cream");
    book.set_page_defaults(Some(&chosen)).unwrap();
    let defaults = book.page_defaults().unwrap();
    assert_eq!(
        defaults,
        paper("dotted", "A5", Orientation::Portrait, "#FBF6EAFF")
    );
    assert_eq!(book.new_page_paper(1), defaults);
    let json = std::fs::read_to_string(book.dir().join("book.json")).unwrap();
    assert!(json.contains("\"defaults\": {"), "{json}");
    book.set_page_defaults(None).unwrap();
    assert_eq!(book.page_defaults(), None);
    assert!(
        !std::fs::read_to_string(book.dir().join("book.json"))
            .unwrap()
            .contains("\"defaults\"")
    );
}

#[test]
fn duplicate_keeps_the_color() {
    let (_dir, _lib, book) = book();
    let id = book.pages()[0].id.clone();
    book.set_page_paper(&id, "lined", "cream").unwrap();
    let copy = book.duplicate_page(&id).unwrap();
    assert_eq!(book.page_paper(&copy.id).unwrap().color, "#FBF6EAFF");
    assert!(
        book.page_svg(&copy.id)
            .unwrap()
            .contains("fill=\"#FBF6EA\"")
    );
}

#[test]
fn direction_moves_the_margin() {
    let (_dir, _lib, book) = book();
    let id = book.pages()[0].id.clone();
    assert!(book.page_svg(&id).unwrap().contains("M70.87 0V"));
    book.set_direction(Direction::Rtl).unwrap();
    assert_eq!(book.direction(), Direction::Rtl);
    assert!(book.page_svg(&id).unwrap().contains("M524.41 0V"));
    let json = std::fs::read_to_string(book.dir().join("book.json")).unwrap();
    assert!(json.contains("\"direction\": \"rtl\""));
}

#[test]
fn endless_pages_grow_under_the_ink_and_trim_back() {
    use crate::ink::{Color, InkPoint, StrokeStyle, Tool};
    let (_dir, _lib, book) = book();
    let page = book
        .insert_page_with(1, &paper("lined", ENDLESS, Orientation::Landscape, ""))
        .unwrap();
    assert_eq!((page.width, page.height), (595.28, 841.89));
    assert_eq!(
        book.page_paper(&page.id).unwrap().orientation,
        Orientation::Portrait
    );
    // Nothing near the foot: no change.
    assert_eq!(book.fit_endless_page(&page.id, false).unwrap(), None);
    let editor = book.open_editor(&page.id).unwrap();
    let style = StrokeStyle::for_pen(Tool::Ballpoint, Color::rgba(0, 0, 0, 255), 1.0);
    let line = |y: f64| vec![InkPoint::new(100.0, y, 0), InkPoint::new(200.0, y, 10)];
    editor
        .lock()
        .unwrap()
        .add_stroke(style.clone(), line(800.0))
        .unwrap();
    let grown = book.fit_endless_page(&page.id, false).unwrap().unwrap();
    assert_eq!(grown.height, 1262.84);
    assert_eq!(editor.lock().unwrap().page().height(), Some(grown.height));
    // Writing a little lower stays inside the room.
    editor
        .lock()
        .unwrap()
        .add_stroke(style, line(830.0))
        .unwrap();
    assert_eq!(book.fit_endless_page(&page.id, false).unwrap(), None);
    // Erase it all, then leave the page: back to A4.
    let ids: Vec<_> = editor
        .lock()
        .unwrap()
        .strokes()
        .into_iter()
        .map(|s| s.id)
        .collect();
    editor.lock().unwrap().delete(&ids);
    let trimmed = book.fit_endless_page(&page.id, true).unwrap().unwrap();
    assert_eq!(trimmed.height, 841.89);
    // Other pages are left alone.
    let first = book.pages()[0].id.clone();
    assert_eq!(book.fit_endless_page(&first, true).unwrap(), None);
    let json = std::fs::read_to_string(book.dir().join("book.json")).unwrap();
    assert!(json.contains("\"size\": \"endless-v\""));
}
