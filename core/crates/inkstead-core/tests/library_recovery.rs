// SPDX-License-Identifier: GPL-3.0-or-later

use std::{fs, path::Path};

use inkstead_core::{
    Color, InkPoint, Library, NewStroke, NotebookId, StrokeStyle, Tool, restore_folder_backup,
};
use tempfile::tempdir;

#[path = "common/pdfium.rs"]
mod pdfium;

fn open(root: &Path, data: &Path) -> Library {
    Library::open_with(
        root,
        inkstead_core::OpenOptions {
            app_data_dir: Some(data.to_owned()),
            ..Default::default()
        },
    )
    .unwrap()
}

fn backup(lib: &Library, folder: &Path) -> String {
    lib.set_backup_folder(folder.to_str().unwrap(), "Copies", true)
        .unwrap();
    lib.back_up_now("").unwrap().name
}

fn restore(folder: &Path, name: &str, target: &Path) -> inkstead_core::Result<String> {
    restore_folder_backup(folder.to_str().unwrap(), name, "", target.to_str().unwrap())
}

fn check_search(lib: &Library) {
    let cache = tempdir().unwrap();
    lib.attach_index(cache.path()).unwrap();
    lib.reindex().unwrap();
    let hits = lib.search("chloroplast", 10).unwrap();
    assert_eq!(hits.len(), 1);
    assert_eq!(hits[0].path, "Cells.md");
}

#[test]
fn restore_and_reopen_without_the_source_or_its_index() {
    let copies = tempdir().unwrap();
    let target = tempdir().unwrap();
    let text = "# Cells\n\nChloroplast – célula\n![[sample.aac]]\n";
    let audio = include_bytes!("fixtures/tone.aac");
    let (old_id, name, book_id, strokes) = {
        let root = tempdir().unwrap();
        let data = tempdir().unwrap();
        let lib = open(root.path(), data.path());
        let input = tempdir().unwrap();
        let file = input.path().join("sample.aac");
        fs::write(&file, audio).unwrap();
        lib.import_file(file.to_str().unwrap(), "").unwrap();
        lib.create_note("", "Cells").unwrap();
        let note = lib.open_note("Cells.md").unwrap();
        note.set_text(text);
        note.save().unwrap();
        let id = NotebookId::parse(&lib.create_notebook("Sketches").unwrap().id).unwrap();
        let book = lib.open_notebook(&id).unwrap();
        let page = book.open_page(&book.pages()[0].id).unwrap();
        page.add_stroke(NewStroke {
            layer: None,
            style: StrokeStyle::new(Tool::Ballpoint, Color::parse("#123456").unwrap(), 1.5),
            points: vec![
                InkPoint::new(1.0, 2.0, 0),
                InkPoint::new(4.0, 8.0, 12).with_pressure(0.5),
            ],
        })
        .unwrap();
        page.save().unwrap();
        check_search(&lib);
        (
            lib.id().to_owned(),
            backup(&lib, copies.path()),
            id,
            page.strokes(),
        )
    };
    restore(copies.path(), &name, target.path()).unwrap();
    let mut restored_id = None;
    for _ in 0..2 {
        let lib = Library::open(target.path()).unwrap();
        assert_ne!(lib.id(), old_id);
        assert_eq!(
            lib.id(),
            restored_id
                .get_or_insert_with(|| lib.id().to_owned())
                .as_str()
        );
        assert_eq!(lib.open_note("Cells.md").unwrap().text(), text);
        assert_eq!(fs::read(target.path().join("sample.aac")).unwrap(), audio);
        let book = lib.open_notebook(&book_id).unwrap();
        assert_eq!(
            book.open_page(&book.pages()[0].id).unwrap().strokes(),
            strokes
        );
        check_search(&lib);
    }
}

#[test]
fn interrupted_save_and_damaged_archive_leave_the_last_commit_recoverable() {
    let root = tempdir().unwrap();
    let copies = tempdir().unwrap();
    let target = tempdir().unwrap();
    let pending = ".Cells.md.inkstead-tmp";
    {
        let data = tempdir().unwrap();
        let lib = open(root.path(), data.path());
        lib.create_note("", "Cells").unwrap();
        let note = lib.open_note("Cells.md").unwrap();
        note.set_text("committed");
        note.save().unwrap();
    }
    fs::write(root.path().join(pending), "part").unwrap();
    let data = tempdir().unwrap();
    let lib = open(root.path(), data.path());
    assert_eq!(lib.open_note("Cells.md").unwrap().text(), "committed");
    let name = backup(&lib, copies.path());
    let path = copies.path().join(&name);
    let original = fs::read(&path).unwrap();
    let mut damaged = original.clone();
    // Keep the central directory readable so extraction starts before the CRC fails.
    let mut zip = zip::ZipArchive::new(std::io::Cursor::new(&original)).unwrap();
    let entry = zip.by_name(".inkstead/library.json").unwrap();
    damaged[entry.data_start().unwrap() as usize] ^= 0xff;
    fs::write(&path, damaged).unwrap();
    assert!(restore(copies.path(), &name, target.path()).is_err());
    assert_eq!(fs::read_dir(target.path()).unwrap().count(), 0);
    assert!(restore(copies.path(), &name, root.path()).is_err());
    assert_eq!(
        fs::read_to_string(root.path().join("Cells.md")).unwrap(),
        "committed"
    );
    fs::write(path, &original).unwrap();
    restore(copies.path(), &name, target.path()).unwrap();
    assert!(!target.path().join(pending).exists());
    let restored = Library::open(target.path()).unwrap();
    assert_eq!(restored.open_note("Cells.md").unwrap().text(), "committed");
}

#[test]
fn restored_pdf_keeps_the_original_bytes_and_editable_highlight() {
    use inkstead_core::{docann::AnnKind, document::DocRect};

    let copies = tempdir().unwrap();
    let target = tempdir().unwrap();
    let pdf = include_bytes!("fixtures/documents/text.pdf");
    let (name, expected) = {
        let root = tempdir().unwrap();
        let data = tempdir().unwrap();
        fs::write(root.path().join("text.pdf"), pdf).unwrap();
        let lib = open(root.path(), data.path());
        let Some(doc) = pdfium::open_pdf(&lib, "text.pdf") else {
            return;
        };
        doc.add_highlight(
            AnnKind::Highlight,
            Some(0),
            &[DocRect {
                x: 72.0,
                y: 100.0,
                width: 100.0,
                height: 12.0,
            }],
            None,
            "The cell".into(),
            "yellow",
            "Review".into(),
        )
        .unwrap();
        let expected = doc.highlights();
        assert_eq!(expected.len(), 1);
        doc.close().unwrap();
        (backup(&lib, copies.path()), expected)
    };
    restore(copies.path(), &name, target.path()).unwrap();
    assert_eq!(fs::read(target.path().join("text.pdf")).unwrap(), pdf);
    let lib = Library::open(target.path()).unwrap();
    let doc = lib.open_document("text.pdf").unwrap();
    assert_eq!(doc.highlights(), expected);
    doc.update_highlight(&expected[0].id, "", "Reviewed")
        .unwrap();
    doc.close().unwrap();
    drop(doc);
    drop(lib);
    let reopened = Library::open(target.path()).unwrap();
    let doc = reopened.open_document("text.pdf").unwrap();
    assert_eq!(doc.highlights()[0].note, "Reviewed");
    doc.close().unwrap();
}
