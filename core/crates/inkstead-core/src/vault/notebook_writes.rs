// SPDX-License-Identifier: GPL-3.0-or-later

use super::*;
use crate::doc::notebook::Notebook;
use crate::recognize::{EngineInfo, InputKind, TextFile, Word, files as recognition};

fn mark_notebook(d: &Device, book: &Notebook) {
    let marker = Device::new();
    marks::mark_sealed(marker.lib.log(), &[book.id().as_str()]).unwrap();
    let mark = crate::crdt::stored_state(marker.lib.log(), marks::MARKS_DOC)
        .unwrap()
        .unwrap();
    d.lib
        .apply_remote_batch(&[(marks::MARKS_DOC.to_owned(), mark)])
        .unwrap();
    assert!(!d.lib.log().vault().notebooks().contains(book.id().as_str()));
}

fn empty_notebook(d: &Device, title: &str) -> Notebook {
    let item = d.lib.create_notebook_in("", title).unwrap();
    let id = crate::NotebookId::parse(&item.notebook_id.unwrap()).unwrap();
    d.lib.open_notebook(&id).unwrap()
}

#[test]
fn a_mark_protects_new_assets_and_survives_tree_rebuilds() {
    let d = Device::new();
    let book = empty_notebook(&d, "Lab");
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    mark_notebook(&d, &book);

    let bytes = b"private picture before notebook settings";
    let path = book
        .dir()
        .join("assets")
        .join(crate::assets::asset_name(bytes, "png").unwrap());
    assert!(super::super::files::sealed_for(&path).is_some());
    let src = book.add_asset(bytes, "png").unwrap();
    assert!(!path.exists());
    assert_eq!(book.asset_bytes(&src).unwrap(), bytes);
    assert!(book.asset_path(&src).unwrap().exists());
    d.lib.create_folder("", "Rebuild tree").unwrap();
    assert!(super::super::files::sealed_for(&path).is_some());
    assert_eq!(
        std::fs::read(book.asset_path(&src).unwrap()).unwrap(),
        bytes
    );
}

#[test]
fn a_mark_blocks_assets_and_page_copies_before_creating_an_assets_folder() {
    let (d, id, src) = with_notebook();
    let source = d.lib.open_notebook(&id).unwrap();
    let page = source.pages()[0].id.clone();
    {
        let editor = source.open_editor(&page).unwrap();
        let mut editor = editor.lock().unwrap();
        editor
            .add_object(
                &serde_json::json!({
                    "type": "image", "src": src, "x": 1, "y": 2, "w": 20, "h": 30
                })
                .to_string(),
            )
            .unwrap();
        editor.save().unwrap();
    }
    let target = empty_notebook(&d, "Target");
    mark_notebook(&d, &target);

    assert!(matches!(
        target.add_asset(b"private picture", "png"),
        Err(Error::Locked)
    ));
    assert!(matches!(
        source.copy_pages_to(&[page], &target),
        Err(Error::Locked)
    ));
    assert!(!target.dir().join("assets").exists());
}

#[test]
fn a_mark_protects_handwriting_without_a_tree_refresh() {
    let (d, id, _) = with_notebook();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    let book = d.lib.open_notebook(&id).unwrap();
    let path = recognition::text_path(&book.dir(), &book.pages()[0].id);
    // A shared log can expose this mark before metadata processing refreshes the tree.
    marks::mark_sealed(d.lib.log(), &[id.as_str()]).unwrap();
    let engine = EngineInfo {
        id: "fixture".into(),
        version: "1".into(),
        input: InputKind::Ink,
    };
    let mut file = TextFile::new(&engine, &[], "ink".into());
    file.words.push(Word {
        text: "private handwriting before notebook settings".into(),
        alt: Vec::new(),
        conf: 1.0,
        bbox: [0.0, 0.0, 1.0, 1.0],
        line: 0,
        strokes: Vec::new(),
    });
    assert!(recognition::write_text(&path, &file).unwrap());
    assert!(!path.exists());
    assert_eq!(recognition::read_text(&path).unwrap(), Some(file.clone()));
    assert!(!recognition::write_text(&path, &file).unwrap());

    let src = book
        .add_asset(b"private asset without a refreshed tree", "png")
        .unwrap();
    let asset = book.dir().join(src);
    assert!(!asset.exists());
    assert!(super::super::files::age_path(&asset).is_file());
}

#[test]
fn a_mark_routes_recording_chunks_and_journal_to_private_storage() {
    let d = Device::new();
    let book = empty_notebook(&d, "Lab");
    mark_notebook(&d, &book);
    let audio = book.dir().join("audio");
    assert!(matches!(
        d.lib
            .start_recording(book.id(), "Private recording", 64_000, None),
        Err(Error::Locked)
    ));
    assert!(!audio.exists());

    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    let start = d
        .lib
        .start_recording(book.id(), "Private recording", 64_000, None)
        .unwrap();
    assert!(d.lib.recording_sealed());
    assert!(!start.chunk_path.starts_with(d.root()));
    assert!(
        start
            .chunk_path
            .with_file_name(format!("{}.part.json", start.id))
            .is_file()
    );
    assert!(!audio.exists());
    d.lib.cancel_recording().unwrap();
}

#[test]
fn a_mark_protects_audio_when_a_running_recording_stops() {
    let d = Device::new();
    let book = empty_notebook(&d, "Lab");
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    let start = d
        .lib
        .start_recording(book.id(), "Private recording", 64_000, None)
        .unwrap();
    std::fs::write(&start.chunk_path, crate::audio::adts::tests::frame(100)).unwrap();
    marks::mark_sealed(d.lib.log(), &[book.id().as_str()]).unwrap();
    let finished = d.lib.stop_recording().unwrap();
    let audio = book.dir().join("audio").join(&finished.recording.file);
    assert!(!audio.exists());
    assert!(super::super::files::age_path(&audio).is_file());
    assert!(!start.chunk_path.exists());
}

#[test]
fn a_mark_protects_repaired_audio_and_recording_metadata() {
    let d = Device::new();
    let book = empty_notebook(&d, "Lab");
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    let start = d
        .lib
        .start_recording(book.id(), "Private recording", 64_000, None)
        .unwrap();
    let audio = book.dir().join("audio");
    let mirror = d.lib.log().vault().mirror_dir(&audio).unwrap();
    let chunk = mirror.join(start.chunk_path.file_name().unwrap());
    let name = format!("{}.part.json", start.id);
    std::fs::copy(audio.join(&name), mirror.join(name)).unwrap();
    d.lib.cancel_recording().unwrap();
    std::fs::write(&chunk, crate::audio::adts::tests::frame(100)).unwrap();
    marks::mark_sealed(d.lib.log(), &[book.id().as_str()]).unwrap();

    let repaired = d.lib.repair_recordings().unwrap();
    assert_eq!(repaired.len(), 1);
    assert_eq!(repaired[0].recording.title, "Private recording");
    for name in [&repaired[0].recording.file, &format!("{}.json", start.id)] {
        let path = audio.join(name);
        assert!(!path.exists());
        assert!(super::super::files::age_path(&path).is_file());
    }
}

#[test]
fn a_mark_protects_recording_metadata_written_on_its_own() {
    let d = Device::new();
    let book = empty_notebook(&d, "Lab");
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    let start = d
        .lib
        .start_recording(book.id(), "Private recording", 64_000, None)
        .unwrap();
    std::fs::write(&start.chunk_path, crate::audio::adts::tests::frame(100)).unwrap();
    d.lib.stop_recording().unwrap();
    let book = d.lib.open_notebook(book.id()).unwrap();
    let path = book.dir().join("audio").join(format!("{}.json", start.id));
    assert!(path.is_file());
    marks::mark_sealed(d.lib.log(), &[book.id().as_str()]).unwrap();
    book.write_recordings().unwrap();
    assert!(!path.exists());
    assert!(super::super::files::age_path(&path).is_file());
}

#[test]
fn locking_closes_editors_protected_by_marks_alone() {
    let (d, id, _) = with_notebook();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    let book = d.lib.open_notebook_shared(&id).unwrap();
    d.lib.create_note("", "Private note").unwrap();
    let note = d.lib.open_note("Private note.md").unwrap();
    let note_id = d.lib.item_id("Private note.md").unwrap();
    marks::mark_sealed(d.lib.log(), &[id.as_str(), note_id.as_str()]).unwrap();

    d.lib.lock_encryption().unwrap();
    assert!(d.lib.open_notebooks().is_empty());
    assert!(d.lib.open_notes().is_empty());
    drop((book, note));
}
