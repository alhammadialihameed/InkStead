// SPDX-License-Identifier: GPL-3.0-or-later

//! OneNote sections and packages. The sections in
//! `tests/fixtures/onenote/` were saved by OneNote for Windows and come
//! from the test suites of Apache Tika and onenote.rs (see the README
//! there); the packages are put together here from them, and the
//! password-protected section is built from [MS-ONESTORE].

use std::fs;
use std::io::Write as _;
use std::path::{Path, PathBuf};

use super::import::{ImportIssueKind, ImportSource};
use super::onenote::{InkPage, build};
use crate::import::model::{Dot, Line, Sheet};
use crate::ink::Tool;
use crate::{ItemKind, Library};

fn fixture(name: &str) -> PathBuf {
    Path::new(env!("CARGO_MANIFEST_DIR"))
        .join("tests/fixtures/onenote")
        .join(name)
}

fn read(lib: &Library, path: &str) -> String {
    fs::read_to_string(crate::paths::fs_path(lib.root(), path)).unwrap()
}

/// Copies a fixture to `dir` under `name` (the name decides the reader).
fn copy(dir: &Path, fixture_name: &str, name: &str) -> PathBuf {
    let path = dir.join(name);
    fs::copy(fixture(fixture_name), &path).unwrap();
    path
}

/// A `.onepkg`: a cabinet with the files `(name in the package, bytes)`.
fn package(path: &Path, files: &[(&str, Vec<u8>)], compression: cab::CompressionType) {
    let mut builder = cab::CabinetBuilder::new();
    {
        let folder = builder.add_folder(compression);
        for (name, _) in files {
            folder.add_file(*name);
        }
    }
    let mut writer = builder.build(fs::File::create(path).unwrap()).unwrap();
    while let Some(mut w) = writer.next_file().unwrap() {
        let name = w.file_name().to_owned();
        let bytes = &files.iter().find(|(n, _)| *n == name).unwrap().1;
        w.write_all(bytes).unwrap();
    }
    writer.finish().unwrap();
}

#[test]
fn onenote_files_are_recognized() {
    assert_eq!(
        super::app_export_source("Biologie.one"),
        Some(ImportSource::OneNote)
    );
    assert_eq!(
        super::app_export_source("School.ONEPKG"),
        Some(ImportSource::OneNote)
    );
    assert_eq!(super::app_export_source("Notebook.onetoc2"), None);
}

#[test]
fn a_section_becomes_a_folder_of_notes() {
    let src = tempfile::tempdir().unwrap();
    let path = copy(src.path(), "tables-lists.one", "Lessen.one");
    let dir = tempfile::tempdir().unwrap();
    let lib = Library::open(dir.path()).unwrap();
    let report = lib.import_app_export(&path, "").unwrap();
    assert_eq!(report.source, ImportSource::OneNote);
    assert_eq!(report.folder, "Lessen");
    assert_eq!(report.notes, 2);
    assert_eq!(report.notebooks, 0);
    assert_eq!(report.folders, 0);

    let first = read(&lib, "Lessen/Page 1.md");
    assert!(first.starts_with("---\ncreated: \""), "{first}");
    assert!(first.contains("\nupdated: \""), "{first}");
    assert!(
        first.contains("Text\n\nMore text\n\n**Bold Text**\n\n*Italic Text*"),
        "{first}"
    );
    assert!(first.contains("==Highlighted text=="), "{first}");

    let second = read(&lib, "Lessen/Page sdskgjhsdlf.md");
    assert!(
        second.contains(
            "- Bullet 1\n- Bullet 2\n  - Indented bullet\n    - Indented square\n\
             1. Number 1\n2. Number 2\n   1. Letter a\n      1. Numeral I\n"
        ),
        "{second}"
    );
    // A table with a header row of the table's first row.
    let table = second
        .lines()
        .skip_while(|l| !l.starts_with('|'))
        .take(3)
        .collect::<Vec<_>>();
    assert_eq!(table.len(), 3, "{second}");
    assert_eq!(table[1], "| --- | --- | --- | --- |");
    assert!(second.contains("Comic sans"), "{second}");
    // The notes are in the library and searchable.
    let item = lib.item("Lessen/Page 1.md").unwrap();
    assert_eq!(item.kind, ItemKind::Note);
}

#[test]
fn links_and_tags_are_kept() {
    let src = tempfile::tempdir().unwrap();
    let path = copy(src.path(), "links-tags.one", "Tags.one");
    let dir = tempfile::tempdir().unwrap();
    let lib = Library::open(dir.path()).unwrap();
    let report = lib.import_app_export(&path, "").unwrap();
    assert_eq!(report.unresolved_links, 0, "{:?}", report.issues);
    let note = read(&lib, "Tags/Test Page.md");
    assert!(
        note.contains("dolore [magna](https://example.com) aliquyam erat"),
        "{note}"
    );
    // The field code that holds the address is not text.
    assert!(!note.contains("HYPERLINK"), "{note}");
    assert!(!note.contains('\u{fddf}'), "{note}");
    // To Do tags become task boxes, other tags #tags.
    assert!(note.contains("\n- [ ] ABCDEF\n- [x] ABCDEFG\n"), "{note}");
    assert!(note.contains("\nABCDEFGH #Important\n"), "{note}");
    assert!(note.contains("\n# ABCDEF\n"), "{note}");
    assert!(
        note.contains("**Lorem** ipsum *dolor* sit amet, consetetur ~~sadipscing~~"),
        "{note}"
    );
    // The page has handwriting too: a notebook next to the note, linked
    // at its top.
    assert_eq!(report.notebooks, 1);
    assert!(
        note.contains("---\n\n[[Test Page.ink]]\n\nABCDEF\n"),
        "{note}"
    );
    let item = lib.item("Tags/Test Page.ink").unwrap();
    let id = crate::ids::NotebookId::parse(item.notebook_id.as_deref().unwrap()).unwrap();
    let nb = lib.open_notebook(&id).unwrap();
    let page = &nb.pages()[0];
    let editor = nb.open_editor(&page.id).unwrap();
    assert!(!editor.lock().unwrap().strokes().is_empty());
    // An equation is kept as its text, and so not reported.
    assert!(note.contains("\n*𝑎=𝑏*\n"), "{note}");
    assert!(report.issues.is_empty(), "{:?}", report.issues);
}

#[test]
fn pictures_and_files_become_attachments() {
    let src = tempfile::tempdir().unwrap();
    let dir = tempfile::tempdir().unwrap();
    let lib = Library::open(dir.path()).unwrap();

    let path = copy(src.path(), "picture.one", "Plaatje.one");
    let report = lib.import_app_export(&path, "").unwrap();
    assert_eq!(report.files, 1);
    assert_eq!(report.folders, 0);
    let note = read(&lib, "Plaatje/Page.md");
    assert!(
        note.contains("Image below\n\n![[attachments/Page/image.png]]\n\nImage above\n"),
        "{note}"
    );
    let png = fs::read(dir.path().join("Plaatje/attachments/Page/image.png")).unwrap();
    assert!(png.starts_with(b"\x89PNG"));

    let path = copy(src.path(), "attached-file.one", "Bijlage.one");
    let report = lib.import_app_export(&path, "").unwrap();
    assert_eq!(report.files, 1);
    let note = read(&lib, "Bijlage/Embedded doc sheet.md");
    assert!(
        note.contains(
            "[Dude this is a super cool embedded doc.docx]\
             (attachments/Embedded%20doc%20sheet/Dude%20this%20is%20a%20super%20cool%20embedded%20doc.docx)"
        ),
        "{note}"
    );
    let docx = fs::read(dir.path().join(
        "Bijlage/attachments/Embedded doc sheet/Dude this is a super cool embedded doc.docx",
    ))
    .unwrap();
    assert!(docx.starts_with(b"PK"));
}

#[test]
fn a_package_becomes_a_folder_per_section() {
    let src = tempfile::tempdir().unwrap();
    let pkg = src.path().join("School.onepkg");
    let toc = fs::read(fixture("Open Notebook.onetoc2")).unwrap();
    // The table of contents lists "New Section 1.one" and "New Section 2.one".
    package(
        &pkg,
        &[
            ("Open Notebook.onetoc2", toc),
            (
                "New Section 1.one",
                fs::read(fixture("simple.one")).unwrap(),
            ),
            ("New Section 2.one", build::section(true)),
        ],
        cab::CompressionType::MsZip,
    );
    let dir = tempfile::tempdir().unwrap();
    let lib = Library::open(dir.path()).unwrap();
    let report = lib.import_app_export(&pkg, "").unwrap();
    assert_eq!(report.folder, "School");
    assert_eq!(report.notes, 1);
    assert_eq!(report.folders, 1);
    assert!(read(&lib, "School/New Section 1/So good.md").contains("This is one note 2016\n"));
    // The password-protected section is named, not imported empty.
    assert_eq!(report.issues.len(), 1, "{:?}", report.issues);
    assert_eq!(report.issues[0].kind, ImportIssueKind::Encrypted);
    assert_eq!(report.issues[0].path, "School/New Section 2");
    assert!(!dir.path().join("School/New Section 2").exists());
}

#[test]
fn a_damaged_section_in_a_package_is_reported() {
    let src = tempfile::tempdir().unwrap();
    let pkg = src.path().join("Kapot.onepkg");
    let simple = fs::read(fixture("simple.one")).unwrap();
    package(
        &pkg,
        &[
            (
                "Open Notebook.onetoc2",
                fs::read(fixture("Open Notebook.onetoc2")).unwrap(),
            ),
            ("New Section 1.one", simple.clone()),
            ("New Section 2.one", simple[..4096].to_vec()),
        ],
        cab::CompressionType::None,
    );
    let dir = tempfile::tempdir().unwrap();
    let lib = Library::open(dir.path()).unwrap();
    let report = lib.import_app_export(&pkg, "").unwrap();
    assert_eq!(report.notes, 1);
    let issue = report
        .issues
        .iter()
        .find(|i| i.kind == ImportIssueKind::Unreadable)
        .unwrap_or_else(|| panic!("{:?}", report.issues));
    assert_eq!(issue.path, "Kapot/New Section 2");
    assert!(!issue.detail.is_empty());
}

#[test]
fn files_it_cannot_read_fail_clearly() {
    let src = tempfile::tempdir().unwrap();
    let dir = tempfile::tempdir().unwrap();
    let lib = Library::open(dir.path()).unwrap();
    let message = |path: &Path| lib.import_app_export(path, "").unwrap_err().to_string();

    let locked = src.path().join("Dagboek.one");
    fs::write(&locked, build::section(true)).unwrap();
    assert!(message(&locked).contains("protected with a password"));

    let toc = copy(src.path(), "Open Notebook.onetoc2", "Inhoud.one");
    assert!(message(&toc).contains("table of contents"));

    let cut = src.path().join("Kapot.one");
    fs::write(&cut, &fs::read(fixture("simple.one")).unwrap()[..3000]).unwrap();
    assert!(message(&cut).contains("not a OneNote section"));

    let text = src.path().join("Tekst.one");
    fs::write(&text, "no OneNote here").unwrap();
    assert!(message(&text).contains("not a OneNote section"));

    let pkg = src.path().join("Leeg.onepkg");
    fs::write(&pkg, "not a cabinet").unwrap();
    assert!(message(&pkg).contains("not a OneNote package"));

    let empty = src.path().join("Zonder.onepkg");
    package(
        &empty,
        &[("readme.txt", b"hi".to_vec())],
        cab::CompressionType::None,
    );
    assert!(message(&empty).contains("no notebook"));

    // Nothing was written.
    assert!(
        lib.list_folder("", crate::SortOrder::default())
            .unwrap()
            .is_empty()
    );
}

#[test]
fn handwriting_becomes_a_notebook_next_to_its_note() {
    let dir = tempfile::tempdir().unwrap();
    let lib = Library::open(dir.path()).unwrap();
    let staging = lib.staging().unwrap();
    let top = staging.0.join("in");
    fs::create_dir_all(top.join("Biologie")).unwrap();
    fs::write(top.join("Biologie/Cel.md"), "[[Cel.ink]]\n\nDe celwand.\n").unwrap();
    let line = Line {
        tool: Tool::Ballpoint,
        rgba: [0, 0, 255, 255],
        width: 2.0,
        points: vec![Dot::new(40.0, 40.0), Dot::new(200.0, 90.0)],
    };
    let inks = vec![InkPage {
        folder: "Biologie".into(),
        stem: "Cel".into(),
        sheet: Sheet {
            width: 595.0,
            height: 842.0,
            strokes: vec![line.clone(), line],
            ..Sheet::default()
        },
    }];
    let report = crate::exchange::import::ImportReport::new(ImportSource::OneNote);
    let report = lib
        .finish_app_import(&top, "School", "", report, inks)
        .unwrap();
    assert_eq!(report.notes, 1);
    assert_eq!(report.notebooks, 1);
    assert_eq!(report.unresolved_links, 0, "{:?}", report.issues);
    let item = lib.item("School/Biologie/Cel.ink").unwrap();
    assert_eq!(item.kind, ItemKind::Notebook);
    let id = crate::ids::NotebookId::parse(item.notebook_id.as_deref().unwrap()).unwrap();
    let nb = lib.open_notebook(&id).unwrap();
    let pages = nb.pages();
    assert_eq!(pages.len(), 1);
    let editor = nb.open_editor(&pages[0].id).unwrap();
    let ed = editor.lock().unwrap();
    assert_eq!(ed.strokes().len(), 2);
}

/// Imports every `.one` in the folder `INKSTEAD_ONENOTE_SAMPLES` (real
/// sections that may not be shipped with the code) and prints what came
/// in; with `INKSTEAD_ONENOTE_OUT` the handwriting is drawn there as PNG.
/// `cargo test -- --ignored onenote_samples --nocapture`.
#[test]
#[ignore = "local samples: needs INKSTEAD_ONENOTE_SAMPLES (files not in the repository)"]
fn onenote_samples() {
    let Ok(samples) = std::env::var("INKSTEAD_ONENOTE_SAMPLES") else {
        return;
    };
    let mut files: Vec<_> = fs::read_dir(&samples)
        .unwrap()
        .filter_map(|e| e.ok())
        .map(|e| e.path())
        .filter(|p| p.extension().is_some_and(|e| e == "one" || e == "onepkg"))
        .collect();
    files.sort();
    for file in files {
        let dir = tempfile::tempdir().unwrap();
        let lib = Library::open(dir.path()).unwrap();
        match lib.import_app_export(&file, "") {
            Ok(r) => {
                println!(
                    "{}: {} notes, {} notebooks, {} files, issues {:?}",
                    file.display(),
                    r.notes,
                    r.notebooks,
                    r.files,
                    r.issues
                );
                if let Ok(out) = std::env::var("INKSTEAD_ONENOTE_OUT") {
                    for item in lib.walk(&r.folder).unwrap() {
                        if item.kind == ItemKind::Notebook {
                            let options = crate::exchange::ExportOptions {
                                dpi: 72,
                                ..Default::default()
                            };
                            lib.export_item(
                                &item.path,
                                crate::exchange::ExportFormat::Png,
                                Path::new(&out),
                                &options,
                            )
                            .unwrap();
                        }
                    }
                }
            }
            Err(e) => println!("{}: {e}", file.display()),
        }
    }
}
