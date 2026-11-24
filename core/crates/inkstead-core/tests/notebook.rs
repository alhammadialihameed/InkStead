// SPDX-License-Identifier: GPL-3.0-or-later

//! M1: pages of a notebook (add, move, duplicate, delete, templates,
//! bookmarks), editing through a page editor, SVG previews and the pen box.

use std::fs;

use inkstead_core::{
    Color, InkPoint, Library, Notebook, NotebookId, PageId, StrokeStyle, Tool, book::Direction,
    edit::svg_path,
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
fn deleted_pages_come_back_in_their_place_for_30_days() {
    let (_dir, lib, book) = open_book();
    let first = ids(&book)[0].clone();
    let second = book.insert_page(1, "grid").unwrap().id;
    let third = book.insert_page(2, "dotted").unwrap().id;
    let editor = book.open_editor(&second).unwrap();
    editor
        .lock()
        .unwrap()
        .add_stroke(pen(), line(100.0))
        .unwrap();
    editor.lock().unwrap().save().unwrap();
    drop(editor);

    book.delete_page(&second).unwrap();
    assert_eq!(ids(&book), vec![first.clone(), third.clone()]);
    let deleted = book.deleted_pages();
    assert_eq!(deleted.len(), 1);
    assert_eq!(
        (deleted[0].page.id.clone(), deleted[0].page.index),
        (second.clone(), 1)
    );
    assert_eq!(deleted[0].page.template, "grid");
    assert_eq!(deleted[0].days_left, 30);
    assert!(
        book.page_svg(&second).unwrap().contains("<path"),
        "thumbnail of a deleted page"
    );

    // Restore puts it back between its old neighbours, with its ink.
    let back = book.restore_page(&second).unwrap();
    assert_eq!(back.index, 1);
    assert_eq!(
        ids(&book),
        vec![first.clone(), second.clone(), third.clone()]
    );
    assert!(book.deleted_pages().is_empty());
    assert_eq!(
        book.open_editor(&second)
            .unwrap()
            .lock()
            .unwrap()
            .strokes()
            .len(),
        1
    );
    assert!(
        book.restore_page(&second).is_err(),
        "only deleted pages are restored"
    );

    // After 29 days a page still comes back; after 30 it is gone for good.
    let day = 86_400_000;
    book.delete_page(&second).unwrap();
    book.delete_page(&third).unwrap();
    let now = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .unwrap()
        .as_millis() as i64;
    book.set_page_deleted_at_for_test(&second, now - 29 * day);
    book.set_page_deleted_at_for_test(&third, now - 30 * day - 1);
    let left: Vec<_> = book.deleted_pages().iter().map(|d| d.days_left).collect();
    assert_eq!(left, vec![1, 0]);
    assert_eq!(book.purge_deleted_pages(30).unwrap(), 1);
    assert!(!book.dir().join(format!("{third}.inkj")).exists());
    assert!(
        !fs::read_to_string(book.dir().join("book.json"))
            .unwrap()
            .contains(third.as_str())
    );
    assert_eq!(book.restore_page(&second).unwrap().index, 1);

    // Opening through the library purges too.
    book.delete_page(&second).unwrap();
    book.set_page_deleted_at_for_test(&second, now - 31 * day);
    book.save().unwrap();
    let id = book.id().clone();
    drop(book);
    let again = lib.open_notebook_shared(&id).unwrap();
    assert!(again.lock().unwrap().deleted_pages().is_empty());
}

#[test]
fn undoing_the_delete_of_the_last_page_drops_its_empty_stand_in() {
    let (_dir, _lib, book) = open_book();
    let only = ids(&book)[0].clone();
    book.delete_page(&only).unwrap();
    let stand_in = ids(&book);
    assert_eq!(stand_in.len(), 1);
    assert_ne!(stand_in[0], only);
    book.restore_page(&only).unwrap();
    assert_eq!(ids(&book), vec![only.clone()]);
    assert!(!book.dir().join(format!("{}.inkj", stand_in[0])).exists());

    // Something written on the stand-in keeps it.
    book.delete_page(&only).unwrap();
    let stand_in = ids(&book)[0].clone();
    let editor = book.open_editor(&stand_in).unwrap();
    editor
        .lock()
        .unwrap()
        .add_stroke(pen(), line(100.0))
        .unwrap();
    book.restore_page(&only).unwrap();
    assert_eq!(ids(&book).len(), 2);
}

#[test]
fn move_pages_to_another_notebook_and_undo() {
    let (_dir, lib, book) = open_book();
    let from = book.id().clone();
    let first = ids(&book)[0].clone();
    let second = book.insert_page(1, "grid").unwrap().id;
    let editor = book.open_editor(&second).unwrap();
    editor
        .lock()
        .unwrap()
        .add_stroke(pen(), line(100.0))
        .unwrap();
    editor.lock().unwrap().save().unwrap();
    drop(editor);
    book.set_bookmark(&second, true).unwrap();
    drop(book);
    let to = NotebookId::parse(&lib.create_notebook("Lab reports").unwrap().id).unwrap();
    assert!(
        lib.move_pages(&from, std::slice::from_ref(&second), &from)
            .is_err(),
        "not into itself"
    );

    let copies = lib
        .move_pages(&from, std::slice::from_ref(&second), &to)
        .unwrap();
    assert_eq!(copies.len(), 1);
    let source = lib.open_notebook_shared(&from).unwrap();
    let target = lib.open_notebook_shared(&to).unwrap();
    assert_eq!(ids(&source.lock().unwrap()), vec![first.clone()]);
    assert_eq!(
        source.lock().unwrap().deleted_pages().len(),
        1,
        "the moved page waits in Deleted pages"
    );
    {
        let target = target.lock().unwrap();
        let pages = target.page_summaries();
        assert_eq!(pages.len(), 2, "the copy goes after the target's own page");
        let copy = &pages[1];
        assert_eq!(
            (copy.id.clone(), copy.template.as_str(), copy.bookmarked),
            (copies[0].clone(), "grid", true)
        );
        let strokes = target
            .open_editor(&copy.id)
            .unwrap()
            .lock()
            .unwrap()
            .strokes();
        assert_eq!(strokes.len(), 1, "the ink comes along");
    }

    lib.undo_move_pages(&from, std::slice::from_ref(&second), &to, &copies)
        .unwrap();
    assert_eq!(ids(&source.lock().unwrap()), vec![first, second]);
    assert_eq!(target.lock().unwrap().page_summaries().len(), 1);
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

// PAG-28: rotating pages.

#[test]
fn a_page_turns_a_quarter_at_a_time_and_keeps_its_ink() {
    let (dir, lib, book) = open_book();
    let id = ids(&book)[0].clone();
    let editor = book.open_editor(&id).unwrap();
    let stroke = editor
        .lock()
        .unwrap()
        .add_stroke(pen(), line(100.0))
        .unwrap();
    editor.lock().unwrap().save().unwrap();

    let turned = book.rotate_pages(std::slice::from_ref(&id), 1).unwrap();
    assert_eq!(turned.len(), 1);
    assert_eq!(turned[0].rotation, 90);
    // The page keeps its own size and coordinates; only the view turns.
    assert_eq!((turned[0].width, turned[0].height), (595.28, 841.89));
    let turn = inkstead_core::turn::PageTurn::new(90, 595.28, 841.89);
    assert_eq!(
        (turn.width, turn.height),
        (841.89, 595.28),
        "A4 portrait shows as landscape"
    );
    let ed = editor.lock().unwrap();
    assert_eq!(ed.strokes()[0].id, stroke.id);
    assert_eq!(
        ed.strokes()[0].bbox,
        stroke.bbox,
        "the ink stays where it is"
    );
    drop(ed);

    // The preview turns with the page, template lines and all.
    let svg = fs::read_to_string(svg_path(&book.dir().join(format!("{id}.inkj")))).unwrap();
    assert!(svg.contains("viewBox=\"0 0 841.89 595.28\""), "{svg}");
    assert!(svg.contains("<g transform=\"matrix(0 1 -1 0 841.89 0)\">"));
    let book_json = fs::read_to_string(book.dir().join("book.json")).unwrap();
    assert!(book_json.contains("\"rotation\": 90"), "{book_json}");

    // Left twice from 90 is 270; turning back the way it came undoes it.
    assert_eq!(
        book.rotate_pages(std::slice::from_ref(&id), -2).unwrap()[0].rotation,
        270
    );
    assert_eq!(
        book.rotate_pages(std::slice::from_ref(&id), 2).unwrap()[0].rotation,
        90
    );

    // A reopen reads the same turn back.
    drop(editor);
    drop(book);
    let book = lib
        .open_notebook(&NotebookId::parse(&lib.list_notebooks().unwrap()[0].id).unwrap())
        .unwrap();
    assert_eq!(book.page_summary(&id).unwrap().rotation, 90);
    let svg = book.page_svg(&id).unwrap();
    assert!(svg.contains("viewBox=\"0 0 841.89 595.28\""));

    // Back to 0 leaves no key behind.
    book.rotate_pages(std::slice::from_ref(&id), -1).unwrap();
    assert_eq!(book.page_summary(&id).unwrap().rotation, 0);
    let book_json = fs::read_to_string(book.dir().join("book.json")).unwrap();
    assert!(!book_json.contains("\"rotation\""));
    let svg = book.page_svg(&id).unwrap();
    assert!(svg.contains("viewBox=\"0 0 595.28 841.89\"") && !svg.contains("<g transform"));
    drop(dir);
}

#[test]
fn several_pages_turn_together_each_from_its_own_rotation() {
    let (_dir, _lib, book) = open_book();
    let first = ids(&book)[0].clone();
    let second = book.insert_page(1, "grid").unwrap().id;
    let third = book.insert_page(2, "dotted").unwrap().id;
    book.rotate_pages(std::slice::from_ref(&second), 1).unwrap();
    let turned = book
        .rotate_pages(&[first.clone(), second.clone()], 1)
        .unwrap();
    assert_eq!(
        turned.iter().map(|p| p.rotation).collect::<Vec<_>>(),
        vec![90, 180]
    );
    assert_eq!(
        book.page_summary(&third).unwrap().rotation,
        0,
        "unselected pages stay"
    );
    // A whole turn changes nothing.
    book.rotate_pages(std::slice::from_ref(&first), 4).unwrap();
    assert_eq!(book.page_summary(&first).unwrap().rotation, 90);
    // A duplicate keeps the turn.
    let copy = book.duplicate_page(&second).unwrap();
    assert_eq!(copy.rotation, 180);
}

#[test]
fn a_rotated_page_exports_with_rotate_and_syncs_as_one_change() {
    use inkstead_core::pdf::notebook::PdfOptions;
    let (_dir, lib, book) = open_book();
    let id = ids(&book)[0].clone();
    let other = lib
        .open_notebook(&NotebookId::parse(&lib.list_notebooks().unwrap()[0].id).unwrap())
        .unwrap();
    let before = other.state_vector();
    book.rotate_pages(std::slice::from_ref(&id), -1).unwrap();
    let pdf = book.pdf_bytes(&PdfOptions::default()).unwrap();
    let text = String::from_utf8_lossy(&pdf);
    assert!(
        text.contains("/MediaBox [0 0 595.28 841.89] /Rotate 270"),
        "the page keeps its box and turns"
    );

    other
        .apply_update(&book.encode_since(&before).unwrap())
        .unwrap();
    assert_eq!(other.page_summary(&id).unwrap().rotation, 270);
}

#[test]
fn a_page_turned_on_another_device_turns_its_open_editor_and_preview() {
    let (_dir, lib, book) = open_book();
    let first = ids(&book)[0].clone();
    let second = book.insert_page(1, "lined").unwrap().id;
    let other = lib
        .open_notebook(&NotebookId::parse(&lib.list_notebooks().unwrap()[0].id).unwrap())
        .unwrap();
    let open_there = other.open_editor(&first).unwrap();
    assert_eq!(open_there.lock().unwrap().rotation(), 0);
    let before = other.state_vector();
    book.rotate_pages(&[first.clone(), second.clone()], 1)
        .unwrap();
    // The previews are gone on the other device's side (they are its own files there).
    let preview = |id: &PageId| svg_path(&other.dir().join(format!("{id}.inkj")));
    fs::remove_file(preview(&first)).unwrap();
    fs::remove_file(preview(&second)).unwrap();

    other
        .apply_update(&book.encode_since(&before).unwrap())
        .unwrap();
    assert_eq!(
        open_there.lock().unwrap().rotation(),
        90,
        "the open editor takes the turn"
    );
    for id in [&first, &second] {
        let svg = fs::read_to_string(preview(id)).expect("the preview is written again");
        assert!(svg.contains("viewBox=\"0 0 841.89 595.28\""), "{svg}");
    }
}

#[test]
fn changing_the_direction_keeps_turned_previews_turned() {
    let (_dir, _lib, book) = open_book();
    let id = ids(&book)[0].clone();
    book.rotate_pages(std::slice::from_ref(&id), 1).unwrap();
    let preview = svg_path(&book.dir().join(format!("{id}.inkj")));
    assert!(
        fs::read_to_string(&preview)
            .unwrap()
            .contains("viewBox=\"0 0 841.89 595.28\"")
    );
    // The lined page is not open: its preview is rewritten for the margin side.
    book.set_direction(Direction::Rtl).unwrap();
    let svg = fs::read_to_string(&preview).unwrap();
    assert!(
        svg.contains("viewBox=\"0 0 841.89 595.28\""),
        "the rewritten preview is still turned: {svg}"
    );
}
