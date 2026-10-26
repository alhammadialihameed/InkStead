// SPDX-License-Identifier: GPL-3.0-or-later

//! M1: pages of a notebook (add, move, duplicate, delete, templates,
//! bookmarks), editing through a page editor, SVG previews and the pen box.

use std::fs;

use inkstead_core::{
    Color, InkPoint, Library, Notebook, NotebookId, PageId, StrokeStyle, Tool, edit::svg_path,
};

fn open_book() -> (tempfile::TempDir, Library, Notebook) {
    let dir = tempfile::tempdir().unwrap();
    let lib = Library::open(dir.path()).unwrap();
    let summary = lib.create_notebook("Physics").unwrap();
    let book = lib
        .open_notebook(&NotebookId::parse(&summary.id).unwrap())
        .unwrap();
    (dir, lib, book)
}

fn line(y: f64) -> Vec<InkPoint> {
    (0..30)
        .map(|i| InkPoint::new(20.0 + f64::from(i) * 2.0, y, i * 8).with_pressure(0.5))
        .collect()
}

fn pen() -> StrokeStyle {
    StrokeStyle::for_pen(Tool::Fountain, Color::parse("#1A1A1A").unwrap(), 2.0)
}

fn ids(book: &Notebook) -> Vec<PageId> {
    book.page_summaries().into_iter().map(|p| p.id).collect()
}

#[test]
fn new_notebook_has_one_lined_a4_page_with_a_preview() {
    let (_dir, _lib, book) = open_book();
    let pages = book.page_summaries();
    assert_eq!(pages.len(), 1);
    let p = &pages[0];
    assert_eq!(
        (p.index, p.template.as_str(), p.bookmarked),
        (0, "lined", false)
    );
    assert_eq!((p.width, p.height), (595.28, 841.89));
    assert!(p.modified_ms > 0);
    let svg = book.page_svg(&p.id).unwrap();
    assert!(svg.contains("viewBox=\"0 0 595.28 841.89\""));
    let book_json = fs::read_to_string(book.dir().join("book.json")).unwrap();
    assert!(book_json.contains("\"template\": \"lined\""));
}

#[test]
fn add_move_duplicate_and_delete_pages() {
    let (_dir, _lib, book) = open_book();
    let first = ids(&book)[0].clone();
    let grid = book.insert_page(1, "grid").unwrap();
    let dotted = book.insert_page(0, "dotted").unwrap();
    assert_eq!(
        ids(&book),
        vec![dotted.id.clone(), first.clone(), grid.id.clone()]
    );
    assert_eq!(book.page_summary(&grid.id).unwrap().index, 2);

    book.move_page(0, 2).unwrap();
    assert_eq!(
        ids(&book),
        vec![first.clone(), grid.id.clone(), dotted.id.clone()]
    );
    book.move_page(2, 0).unwrap();
    assert_eq!(
        ids(&book),
        vec![dotted.id.clone(), first.clone(), grid.id.clone()]
    );
    assert!(book.move_page(3, 0).is_err());

    // Write on the first page through an editor, then duplicate it while
    // the editor still holds unsaved changes.
    let editor = book.open_editor(&first).unwrap();
    let view = editor
        .lock()
        .unwrap()
        .add_stroke(pen(), line(100.0))
        .unwrap();
    let copy = book.duplicate_page(&first).unwrap();
    assert_eq!(copy.index, 2);
    assert_eq!(copy.template, "lined");
    let copied = book.open_editor(&copy.id).unwrap();
    let copied_strokes = copied.lock().unwrap().strokes();
    assert_eq!(copied_strokes.len(), 1);
    assert_ne!(copied_strokes[0].id, view.id);
    assert_eq!(copied_strokes[0].outline, view.outline);

    book.delete_page(&dotted.id).unwrap();
    assert_eq!(
        ids(&book),
        vec![first.clone(), copy.id.clone(), grid.id.clone()]
    );
    // The entry and file stay, marked as deleted.
    let book_json = fs::read_to_string(book.dir().join("book.json")).unwrap();
    assert!(book_json.contains("\"deletedAt\""));
    assert!(book.dir().join(format!("{}.inkj", dotted.id)).exists());
    assert!(book.page_summary(&dotted.id).is_err());

    // Deleting every page leaves one empty page.
    for id in ids(&book) {
        book.delete_page(&id).unwrap();
    }
    let left = book.page_summaries();
    assert_eq!(left.len(), 1);
    assert_eq!(left[0].template, "grid");
}

#[test]
fn templates_and_bookmarks() {
    let (dir, lib, book) = open_book();
    let id = ids(&book)[0].clone();
    book.set_bookmark(&id, true).unwrap();
    book.set_template(&id, "grid").unwrap();
    let p = book.page_summary(&id).unwrap();
    assert!(p.bookmarked);
    assert_eq!(p.template, "grid");
    let svg = fs::read_to_string(svg_path(&book.dir().join(format!("{id}.inkj")))).unwrap();
    assert!(svg.contains("M0 14.17H595.28"), "grid lines in the preview");
    let book_json = fs::read_to_string(book.dir().join("book.json")).unwrap();
    assert!(book_json.contains("\"bookmark\": {}"));

    // Reopening reads the same state back from the log.
    drop(book);
    let summary = &lib.list_notebooks().unwrap()[0];
    let book = lib
        .open_notebook(&NotebookId::parse(&summary.id).unwrap())
        .unwrap();
    let p = book.page_summary(&id).unwrap();
    assert!(p.bookmarked);
    assert_eq!(p.template, "grid");
    book.set_bookmark(&id, false).unwrap();
    assert!(!book.page_summary(&id).unwrap().bookmarked);
    // Unknown template names are kept in the file but shown blank.
    book.set_template(&id, "t-cornell").unwrap();
    assert_eq!(book.page_summary(&id).unwrap().template, "blank");
    drop(dir);
}

#[test]
fn editor_is_shared_and_saves_page_and_preview() {
    let (_dir, lib, book) = open_book();
    let id = ids(&book)[0].clone();
    let a = book.open_editor(&id).unwrap();
    let b = book.open_editor(&id).unwrap();
    assert!(std::sync::Arc::ptr_eq(&a, &b));
    let view = a.lock().unwrap().add_stroke(pen(), line(200.0)).unwrap();
    a.lock().unwrap().save().unwrap();
    let svg = book.page_svg(&id).unwrap();
    assert!(svg.contains(view.id.as_str()));
    drop((a, b, book));

    let summary = &lib.list_notebooks().unwrap()[0];
    let book = lib
        .open_notebook(&NotebookId::parse(&summary.id).unwrap())
        .unwrap();
    let editor = book.open_editor(&id).unwrap();
    let strokes = editor.lock().unwrap().strokes();
    assert_eq!(strokes, vec![view]);
}

#[test]
fn pen_box_defaults_and_changes() {
    let (dir, lib, _book) = open_book();
    let defaults = lib.pen_presets().unwrap();
    assert_eq!(defaults.len(), 6);
    assert_eq!(defaults[0].style.tool, Tool::Ballpoint);
    assert_eq!(defaults[0].style.width, 1.42);
    assert_eq!(defaults[5].style.tool, Tool::Highlighter);
    assert_eq!(defaults[5].style.color.as_str(), "#FFE14DFF");

    let mut presets = defaults.clone();
    presets.reverse();
    presets.truncate(3);
    let mut new = presets[0].clone();
    new.id = String::new();
    new.name = "Green".into();
    new.style.color = Color::parse("#2A9D4B").unwrap();
    presets.push(new);
    lib.set_pen_presets(presets.clone()).unwrap();
    let saved = lib.pen_presets().unwrap();
    assert_eq!(saved.len(), 4);
    assert_eq!(saved[0].id, "pen-highlighter-yellow");
    assert!(saved[3].id.starts_with("pen-") && saved[3].id.len() > 20);
    assert_eq!(saved[3].name, "Green");

    // Saved in the log: a new session sees them.
    drop(lib);
    let lib = Library::open(dir.path()).unwrap();
    assert_eq!(lib.pen_presets().unwrap(), saved);
    lib.set_pen_presets(Vec::new()).unwrap();
    assert!(lib.pen_presets().unwrap().is_empty());
    assert!(lib.set_pen_presets(vec![saved[0].clone(); 25]).is_err());
    assert!(
        lib.set_pen_presets(vec![saved[0].clone(), saved[0].clone()])
            .is_err()
    );
}
