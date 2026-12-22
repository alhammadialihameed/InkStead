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

fn mark_before_settings(d: &Device, book: &Notebook) {
    // A shared log can expose the mark while both the settings and tree refresh lag.
    drop(d.lib.tree());
    marks::mark_sealed(d.lib.log(), &[book.id().as_str()]).unwrap();
    assert!(!d.lib.log().vault().is_set_up());
    assert!(super::super::files::sealed_for(&book.dir().join("audio")).is_none());
}

fn recording_source() -> (tempfile::TempDir, std::path::PathBuf) {
    let source = tempfile::tempdir().unwrap();
    let path = source.path().join("clip.aac");
    std::fs::write(&path, crate::audio::adts::tests::frame(100)).unwrap();
    (source, path)
}

#[test]
fn recording_import_waits_for_settings_after_a_mark() {
    let d = Device::new();
    let book = empty_notebook(&d, "Lab");
    let (_source, path) = recording_source();
    mark_before_settings(&d, &book);

    let result = d
        .lib
        .import_recording(book.id(), &path, "Private recording");
    assert!(!book.audio_dir_on_disk().exists());
    assert!(matches!(result, Err(Error::Locked)));

    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    let recording = d
        .lib
        .import_recording(book.id(), &path, "Private recording")
        .unwrap();
    let audio = book.audio_dir_on_disk().join(recording.file);
    assert!(!audio.exists());
    assert_eq!(
        super::super::files::read_file(&audio).unwrap(),
        std::fs::read(path).unwrap()
    );
}

#[test]
fn recording_deletion_waits_for_settings_and_keeps_the_title_private() {
    let d = Device::new();
    let book = empty_notebook(&d, "Lab");
    let (_source, path) = recording_source();
    let recording = d
        .lib
        .import_recording(book.id(), &path, "Private recording")
        .unwrap();
    let audio = book.audio_dir_on_disk();
    // This device knows the recording from its document, but lacks both files.
    std::fs::remove_file(audio.join(&recording.file)).unwrap();
    std::fs::remove_file(audio.join(format!("{}.json", recording.id))).unwrap();
    let _open_book = d.lib.open_notebook_shared(book.id()).unwrap();
    mark_before_settings(&d, &book);
    let id = format!("a-{}", &recording.id[2..]);
    let trash = d.lib.trash_dir().join(&id);

    assert!(matches!(
        d.lib.delete_recording(book.id(), &recording.id, false),
        Err(Error::Locked)
    ));
    assert!(!trash.exists());

    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    d.lib
        .delete_recording(book.id(), &recording.id, false)
        .unwrap();
    assert!(!d.lib.trash_extra(&id).unwrap().contains_key("title"));
    let meta = trash.join(format!("{}.json", recording.id));
    assert!(!meta.exists());
    let json = super::super::files::read_to_string(&meta).unwrap();
    assert!(json.contains("Private recording"));
}

#[test]
fn recording_restore_waits_for_settings_then_seals_the_trashed_files() {
    let d = Device::new();
    let book = empty_notebook(&d, "Lab");
    let (_source, path) = recording_source();
    let recording = d
        .lib
        .import_recording(book.id(), &path, "Private recording")
        .unwrap();
    let audio = book.audio_dir_on_disk().join(&recording.file);
    let (vtt, _) = crate::speech::sidecar::paths_for(&audio);
    let transcript = b"WEBVTT\n\nPrivate transcript\n";
    std::fs::write(&vtt, transcript).unwrap();
    let trash = d
        .lib
        .delete_recording(book.id(), &recording.id, false)
        .unwrap();
    let _open_book = d.lib.open_notebook_shared(book.id()).unwrap();
    mark_before_settings(&d, &book);

    assert!(matches!(d.lib.restore_trash(&trash.id), Err(Error::Locked)));
    assert!(!audio.exists() && !vtt.exists());
    assert!(
        d.lib
            .trash_dir()
            .join(&trash.id)
            .join(&recording.file)
            .is_file()
    );

    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    d.lib.restore_trash(&trash.id).unwrap();
    assert!(!audio.exists() && !vtt.exists());
    assert_eq!(
        super::super::files::read_file(&audio).unwrap(),
        std::fs::read(path).unwrap()
    );
    assert_eq!(super::super::files::read_file(&vtt).unwrap(), transcript);
}

#[test]
fn speech_sidecars_wait_for_settings_after_a_mark() {
    let d = Device::new();
    let book = empty_notebook(&d, "Lab");
    let dir = book.audio_dir_on_disk();
    std::fs::create_dir(&dir).unwrap();
    let audio = dir.join(format!("{}.m4a", crate::audio::new_id()));
    let (vtt, json) = crate::speech::sidecar::paths_for(&audio);
    let stored = crate::speech::sidecar::Stored {
        duration_ms: 1000,
        done_ms: 1000,
        complete: true,
        ..Default::default()
    };
    mark_before_settings(&d, &book);

    assert!(matches!(
        crate::speech::sidecar::write(&audio, &stored),
        Err(Error::Locked)
    ));
    assert!(!vtt.exists() && !json.exists());

    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    assert!(crate::speech::sidecar::write(&audio, &stored).unwrap());
    for path in [vtt, json] {
        assert!(!path.exists());
        assert!(super::super::files::age_path(&path).is_file());
    }
}

#[test]
fn recording_questions_wait_for_settings_and_survive_a_sealed_transcript_update() {
    let d = Device::new();
    let book = empty_notebook(&d, "Lab");
    let dir = book.audio_dir_on_disk();
    std::fs::create_dir(&dir).unwrap();
    let id = crate::audio::new_id();
    let name = format!("Lab.ink/audio/{id}.vtt");
    let vtt = dir.join(format!("{id}.vtt"));
    let original = "WEBVTT\n\n";
    std::fs::write(&vtt, original).unwrap();
    mark_before_settings(&d, &book);
    let Device { _dir, _data, lib } = d;
    let client = crate::ai::Assistant::new(std::sync::Arc::new(lib));
    let questions = [crate::ai::live::RecordingQuestion {
        question: "Private question".into(),
        answer: "Private answer".into(),
        at_ms: Some(12_000),
    }];

    assert!(client.save_recording_questions(&name, &questions).is_err());
    assert_eq!(std::fs::read_to_string(&vtt).unwrap(), original);

    client.library().set_up_encryption(PASSWORD, false).unwrap();
    let stored = crate::speech::sidecar::Stored::default();
    let audio = dir.join(format!("{id}.m4a"));
    crate::speech::sidecar::write(&audio, &stored).unwrap();
    client.save_recording_questions(&name, &questions).unwrap();
    crate::speech::sidecar::write(&audio, &stored).unwrap();
    assert!(!vtt.exists());
    assert_eq!(client.recording_questions(&name), questions);
}

#[test]
fn notebook_ocr_waits_for_settings_after_a_mark() {
    let d = Device::new();
    let book = empty_notebook(&d, "Lab");
    let src = book.add_asset(b"fixture image", "png").unwrap();
    let path = book.dir().join(format!("{src}{}", recognition::OCR_SUFFIX));
    let file = recognition::OcrFile::new(
        &EngineInfo {
            id: "fixture".into(),
            version: "1".into(),
            input: InputKind::Image,
        },
        &[],
    );
    mark_before_settings(&d, &book);

    assert!(matches!(
        recognition::write_ocr(&path, &file),
        Err(Error::Locked)
    ));
    assert!(!path.exists());

    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    assert!(recognition::write_ocr(&path, &file).unwrap());
    assert!(!path.exists());
    assert_eq!(
        super::super::files::read_file(&path).unwrap(),
        file.to_json().as_bytes()
    );
}

#[test]
fn synced_notebook_blob_waits_for_settings_after_a_mark() {
    let d = Device::new();
    let book = empty_notebook(&d, "Lab");
    let bytes = b"private synced image";
    let name = format!(
        "assets/{}",
        crate::assets::asset_name(bytes, "png").unwrap()
    );
    let dest = book.dir().join(&name);
    let item = d.lib.tree().id_at("Lab.ink").unwrap().clone();
    let blob = crate::manifest::BlobRef {
        id: "ab".repeat(32),
        size: bytes.len() as u64,
    };
    crate::sync::blobs::keep(&d.lib, &blob.id, bytes).unwrap();
    d.lib
        .set_asset_refs(&item, &[(name, blob)], &|| false)
        .unwrap();
    mark_before_settings(&d, &book);

    crate::sync::blobs::place_assets(&d.lib);
    assert!(!super::super::files::file_exists(&dest));

    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    d.lib.log().vault().lock();
    crate::sync::blobs::place_assets(&d.lib);
    assert!(!dest.exists());
    assert!(super::super::files::age_path(&dest).is_file());
    d.lib.unlock_encryption(PASSWORD).unwrap();
    assert_eq!(super::super::files::read_file(&dest).unwrap(), bytes);
}

#[test]
fn synced_notebook_derived_file_waits_for_settings_after_a_mark() {
    let d = Device::new();
    let book = empty_notebook(&d, "Lab");
    let bytes = b"private synced handwriting";
    let name = format!("{}{}", book.pages()[0].id, recognition::TEXT_SUFFIX);
    let dest = book.dir().join(&name);
    let item = d.lib.tree().id_at("Lab.ink").unwrap().clone();
    let blob = crate::manifest::BlobRef {
        id: "cd".repeat(32),
        size: bytes.len() as u64,
    };
    crate::sync::blobs::keep(&d.lib, &blob.id, bytes).unwrap();
    assert!(
        d.lib
            .manifest
            .set_derived(&item, &[(name, blob)], crate::crdt::origin::LOCAL_UI)
    );
    d.lib.commit_manifest().unwrap();
    mark_before_settings(&d, &book);

    crate::sync::derived::place(&d.lib);
    assert!(!super::super::files::file_exists(&dest));

    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    d.lib.log().vault().lock();
    crate::sync::derived::place(&d.lib);
    assert!(!dest.exists());
    assert!(super::super::files::age_path(&dest).is_file());
    d.lib.unlock_encryption(PASSWORD).unwrap();
    assert_eq!(super::super::files::read_file(&dest).unwrap(), bytes);
}

#[test]
fn a_raw_notebook_write_cannot_bypass_protection() {
    let d = Device::new();
    let book = empty_notebook(&d, "Lab");
    mark_before_settings(&d, &book);
    let path = book.dir().join("example.json");

    assert!(matches!(
        crate::util::write_atomic_raw(&path, b"private"),
        Err(Error::Locked)
    ));
    assert!(!path.exists());
}

#[test]
fn rescan_leaves_a_protected_notebooks_evicted_page_in_place() {
    let dir = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let lib = Library::open_with(
        dir.path(),
        OpenOptions {
            app_data_dir: Some(data.path().to_owned()),
            cloud_folder: true,
            ..Default::default()
        },
    )
    .unwrap();
    let item = lib.create_notebook_in("", "Lab").unwrap();
    let book = lib
        .open_notebook(&crate::NotebookId::parse(&item.notebook_id.unwrap()).unwrap())
        .unwrap();
    lib.set_up_encryption(PASSWORD, false).unwrap();
    lib.encrypt_item(&item.path).unwrap();
    let page = book.dir().join(format!("{}.inkj.age", book.pages()[0].id));
    std::fs::remove_file(&page).unwrap();
    let stand_in = page.with_file_name(format!(
        ".{}.icloud",
        page.file_name().unwrap().to_string_lossy()
    ));
    let stub = b"evicted page stand-in";
    std::fs::write(&stand_in, stub).unwrap();
    lib.log().vault().lock();

    lib.rescan().unwrap();

    assert_eq!(std::fs::read(&stand_in).unwrap(), stub);
    assert!(!super::super::files::age_path(&stand_in).exists());
    assert!(!page.exists());
}
