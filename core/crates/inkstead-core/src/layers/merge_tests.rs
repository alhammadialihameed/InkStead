// SPDX-License-Identifier: GPL-3.0-or-later

//! Two devices edit the same notebook at once: objects, layers and the
//! outline merge field by field, and a delete beats a concurrent rename.

use std::sync::Arc;

use serde_json::json;

use crate::ids::LayerId;
use crate::{Library, NotebookId, OpenOptions};

fn lib() -> (tempfile::TempDir, Arc<Library>) {
    let dir = tempfile::tempdir().unwrap();
    let lib = Library::open_shared(dir.path(), OpenOptions::default()).unwrap();
    (dir, lib)
}

/// Sends every document of `from` to `to`, as a sync round would.
fn sync(from: &Library, to: &Library) {
    let updates: Vec<(String, Vec<u8>)> = from
        .log()
        .doc_ids()
        .unwrap()
        .into_iter()
        .filter_map(|d| {
            let u = crate::crdt::stored_state(from.log(), &d).ok()??;
            Some((d, u))
        })
        .collect();
    to.apply_remote_batch(&updates).unwrap();
}

#[test]
fn concurrent_edits_merge_and_delete_wins() {
    let (_da, a) = lib();
    let (_db, b) = lib();
    let item = a.create_notebook_in("", "Biology").unwrap();
    let id = NotebookId::parse(item.notebook_id.as_deref().unwrap()).unwrap();
    let book_a = a.open_notebook_shared(&id).unwrap();
    let page = book_a.lock().unwrap().pages()[0].id.clone();
    let editor_a = book_a.lock().unwrap().open_editor(&page).unwrap();
    let object = editor_a
        .lock()
        .unwrap()
        .add_object(
            &json!({ "type": "text", "x": 10, "y": 10, "w": 120, "h": 40,
                "md": "Cells", "color": "#000000FF" })
            .to_string(),
        )
        .unwrap();
    let answers = book_a.lock().unwrap().add_layer("Answers", None).unwrap();
    {
        let mut ed = editor_a.lock().unwrap();
        ed.set_active_layer(LayerId::parse(&answers.id).unwrap());
        ed.add_stroke(
            crate::edit::tests::pen(),
            crate::edit::tests::horizontal(80.0),
        )
        .unwrap();
        ed.save().unwrap();
    }
    let (cells, intro) = {
        let book = book_a.lock().unwrap();
        let cells = book.add_outline("Cells", &page, 100.0, None).unwrap();
        let intro = book.add_outline("Intro", &page, 0.0, None).unwrap();
        book.save().unwrap();
        (cells, intro)
    };
    sync(&a, &b);

    let book_b = b.open_notebook_shared(&id).unwrap();
    let editor_b = book_b.lock().unwrap().open_editor(&page).unwrap();
    assert_eq!(editor_b.lock().unwrap().objects().len(), 1);

    // Device A moves the text box, renames the layer, moves an outline
    // item and renames another.
    {
        let mut ed = editor_a.lock().unwrap();
        ed.update_object(&object.id, &json!({ "x": 200 }).to_string())
            .unwrap();
        ed.save().unwrap();
        drop(ed);
        let book = book_a.lock().unwrap();
        let mut renamed = book
            .layer_infos(&page)
            .into_iter()
            .find(|l| l.id == answers.id)
            .unwrap();
        renamed.name = "Solutions".into();
        book.update_layer(&renamed).unwrap();
        let mut moved = cells.clone();
        moved.y = 300.0;
        book.update_outline(&moved).unwrap();
        let mut retitled = intro.clone();
        retitled.title = "Introduction".into();
        book.update_outline(&retitled).unwrap();
    }
    // Device B, at the same time, recolors the box, deletes the layer,
    // renames the moved item and deletes the renamed one.
    {
        let mut ed = editor_b.lock().unwrap();
        ed.update_object(&object.id, &json!({ "color": "#FF0000FF" }).to_string())
            .unwrap();
        ed.save().unwrap();
        drop(ed);
        let book = book_b.lock().unwrap();
        book.delete_layer(&answers.id).unwrap();
        let mut retitled = cells.clone();
        retitled.title = "Cell biology".into();
        book.update_outline(&retitled).unwrap();
        book.delete_outline(&intro.id).unwrap();
    }
    sync(&a, &b);
    sync(&b, &a);

    for (book, editor) in [(&book_a, &editor_a), (&book_b, &editor_b)] {
        // The app takes queued remote changes on its next frame.
        editor.lock().unwrap().take_remote_change().unwrap();
        {
            let ed = editor.lock().unwrap();
            let o = ed.object(&object.id).unwrap();
            assert_eq!(o["x"], json!(200));
            assert_eq!(o["color"], json!("#FF0000FF"));
            assert_eq!(ed.page().stroke_count(), 1);
        }
        // The layer is deleted (delete wins) and keeps the new name and
        // its stroke, ready to restore from "Deleted layers".
        let book = book.lock().unwrap();
        let layer = book
            .layer_infos(&page)
            .into_iter()
            .find(|l| l.id == answers.id)
            .unwrap();
        assert!(layer.deleted_at.is_some());
        assert_eq!(layer.name, "Solutions");
        // Outline: the move and the rename both land; the deleted item
        // stays deleted.
        let outline = book.outline();
        assert_eq!(outline.len(), 1, "{outline:?}");
        assert_eq!(outline[0].title, "Cell biology");
        assert_eq!(outline[0].y, 300.0);
    }
}
