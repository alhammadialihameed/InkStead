// SPDX-License-Identifier: GPL-3.0-or-later

//! Document tests with the fixtures in `tests/fixtures/documents/`. The
//! PDF tests need the PDFium library: `core/scripts/fetch-pdfium.sh`
//! downloads it and the tests find it through `INKSTEAD_PDFIUM`. Without it
//! they print SKIPPED and pass.

use std::path::{Path, PathBuf};

use super::*;
use crate::ink::{Color, InkPoint, StrokeStyle, Tool};
use crate::tree::SortOrder;

fn fixture(name: &str) -> PathBuf {
    Path::new(env!("CARGO_MANIFEST_DIR"))
        .join("tests/fixtures/documents")
        .join(name)
}

fn engine() -> bool {
    let ok = crate::pdf::pdf_engine_available();
    if !ok {
        eprintln!(
            "SKIPPED: PDFium not found. Run core/scripts/fetch-pdfium.sh and set INKSTEAD_PDFIUM to the library."
        );
    }
    ok
}

fn library_with(files: &[&str]) -> (tempfile::TempDir, Library) {
    let dir = tempfile::tempdir().unwrap();
    let lib = Library::open(dir.path()).unwrap();
    for f in files {
        lib.import_file(&fixture(f).to_string_lossy(), "").unwrap();
    }
    (dir, lib)
}

fn md_of(dir: &Path, name: &str) -> String {
    std::fs::read_to_string(dir.join(format!("{name}.md"))).unwrap()
}

#[test]
fn ids_and_order_keys() {
    let item = ItemId::parse("i-01JBX4Q8RW3KZ5V7N2M4C6T8E0").unwrap();
    assert_eq!(
        ink_notebook_id(&item).as_str(),
        "b-doc-01JBX4Q8RW3KZ5V7N2M4C6T8E0"
    );
    let p = ink_page_id(&item, 11);
    assert_eq!(p.as_str(), "p-doc-01JBX4Q8RW3KZ5V7N2M4C6T8E0-00012");
    assert_eq!(page_of_ink_id(p.as_str()), Some(11));
    let keys: Vec<String> = [0, 1, 61, 62, 3843, 3844, 10_000]
        .iter()
        .map(|n| page_order(*n))
        .collect();
    for k in &keys {
        assert!(crate::order::is_valid_key(k), "{k}");
    }
    let mut sorted = keys.clone();
    sorted.sort();
    assert_eq!(sorted, keys);
    assert!(crate::order::key_between(Some(&keys[0]), Some(&keys[1])).is_ok());
}

#[test]
fn reads_a_pdf() {
    if !engine() {
        return;
    }
    let (_dir, lib) = library_with(&["text.pdf"]);
    let doc = lib.open_document("text.pdf").unwrap();
    assert!(Arc::ptr_eq(&doc, &lib.open_document("text.pdf").unwrap()));
    assert_eq!(doc.kind(), DocKind::Pdf);
    assert_eq!(doc.title(), "Cell biology");
    assert_eq!(doc.page_count(), 3);
    let (w, h) = doc.page_size(0).unwrap();
    assert!((w - 595.28).abs() < 0.5 && (h - 841.89).abs() < 0.5);
    // Page 2 is a landscape media box turned by 90 degrees: the visible page
    // is portrait.
    let (w1, h1) = doc.page_size(1).unwrap();
    assert!((w1 - 595.28).abs() < 0.5 && (h1 - 841.89).abs() < 0.5);
    let outline = doc.outline().unwrap();
    let titles: Vec<(&str, u8, Option<u32>)> = outline
        .iter()
        .map(|o| (o.title.as_str(), o.level, o.page))
        .collect();
    assert_eq!(
        titles,
        vec![
            ("Chapter 1", 0, Some(0)),
            ("Section 1.1", 1, Some(0)),
            ("Chapter 2", 0, Some(1)),
            ("Chapter 3", 0, Some(2)),
        ]
    );
    let lines = doc.page_text(0).unwrap();
    let line = lines
        .iter()
        .find(|l| l.text.contains("smallest unit"))
        .expect("line with the quote");
    assert_eq!(line.text.chars().count(), line.rects.len());
    // Top-left origin: the line is near the top of the page.
    assert!(line.rects[0].y < 150.0 && line.rects[0].x > 60.0);
    assert!(!doc.is_rtl());
    assert!(doc.can_copy());
    assert_eq!(doc.page_label(0), "1");

    let hits = doc.search("CAFE", 10).unwrap();
    assert_eq!(hits.len(), 2, "{hits:?}");
    assert!(hits.iter().all(|h| h.page == Some(1)));
    assert!(
        hits[1].snippet.contains("\u{2}café\u{3}"),
        "{}",
        hits[1].snippet
    );
    let hits = doc.search("cell", 3).unwrap();
    assert_eq!(hits.len(), 3);

    let png = doc.render_page(0, 0.5).unwrap();
    assert_eq!(&png[..8], b"\x89PNG\r\n\x1a\n");
    let tile = doc
        .render_tile(
            0,
            2.0,
            DocRect {
                x: 0.0,
                y: 0.0,
                width: 100.0,
                height: 50.0,
            },
        )
        .unwrap();
    assert_eq!(&tile[..4], b"\x89PNG");
    assert!(doc.render_page(3, 1.0).is_err());
    let thumb = lib.document_thumbnail("text.pdf", 128).unwrap();
    assert_eq!(&thumb[..4], b"\x89PNG");
}

#[test]
fn highlights_round_trip_through_markdown() {
    if !engine() {
        return;
    }
    let (dir, lib) = library_with(&["text.pdf"]);
    let doc = lib.open_document("text.pdf").unwrap();
    assert!(!dir.path().join("text.pdf.md").exists());
    let line = doc
        .page_text(0)
        .unwrap()
        .into_iter()
        .find(|l| l.text.contains("smallest unit"))
        .unwrap();
    let start = line.text.find("smallest").unwrap();
    let first = line.text[..start].chars().count();
    let last = first + "smallest unit".chars().count() - 1;
    let (a, b) = (line.rects[first], line.rects[last]);
    let rect = DocRect {
        x: a.x,
        y: a.y.min(b.y),
        width: b.x + b.width - a.x,
        height: a.height.max(b.height),
    };
    let h = doc
        .add_highlight(
            AnnKind::Highlight,
            Some(0),
            &[rect],
            None,
            String::new(),
            "#FFD60080",
            "First note".into(),
        )
        .unwrap();
    assert_eq!(h.quote, "smallest unit");
    assert_eq!(h.color, "#FFD60080");
    let md = md_of(dir.path(), "text.pdf");
    assert!(md.contains("inkstead-type: pdf-annotations"));
    assert!(md.contains("source-pages: 3"));
    assert!(md.contains("source-sha256: "));
    assert!(md.contains("## Page 1\n"));
    assert!(md.contains(&format!("^{}\n\nFirst note\n", h.id)));
    assert!(
        md.contains("The cell is the \",\"after\":\" of life."),
        "{md}"
    );
    assert!(md.contains("> [!quote|yellow] [[text.pdf#page=1|p. 1]]\n> smallest unit\n"));

    // Edited in another app: the note follows.
    let edited = md.replace("First note", "Changed outside");
    std::fs::write(dir.path().join("text.pdf.md"), edited).unwrap();
    doc.save().unwrap();
    assert_eq!(doc.highlights()[0].note, "Changed outside");

    doc.update_highlight(&h.id, "green", "Again").unwrap();
    let md = md_of(dir.path(), "text.pdf");
    assert!(md.contains("[!quote|green]") && md.contains("Again"));

    // Bookmarks and the reading position (written on close).
    doc.add_bookmark(Some(2), None, "Summary").unwrap();
    doc.set_reading_page(1).unwrap();
    doc.close().unwrap();
    let md = md_of(dir.path(), "text.pdf");
    assert!(md.contains("- [[text.pdf#page=3|p. 3]] Summary"));
    assert!(md.contains("position: 2\nprogress: 67\n"), "{md}");
    assert_eq!(doc.reading_page(), Some(1));

    doc.delete_highlight(&h.id).unwrap();
    assert!(doc.highlights().is_empty());
    assert!(!md_of(dir.path(), "text.pdf").contains("inkstead:anchor"));
    let clean = doc.annotations_markdown();
    assert!(!clean.contains("inkstead-type"));
}

#[test]
fn reopening_reads_the_log_and_the_file() {
    if !engine() {
        return;
    }
    let (dir, lib) = library_with(&["text.pdf"]);
    let id;
    {
        let doc = lib.open_document("text.pdf").unwrap();
        id = doc
            .add_highlight(
                AnnKind::Underline,
                Some(2),
                &[DocRect {
                    x: 72.0,
                    y: 100.0,
                    width: 50.0,
                    height: 12.0,
                }],
                None,
                "Summary".into(),
                "#34C759",
                String::new(),
            )
            .unwrap()
            .id;
        doc.close().unwrap();
    }
    let md = md_of(dir.path(), "text.pdf");
    std::fs::write(
        dir.path().join("text.pdf.md"),
        md.replace(
            &format!("^{id}\n"),
            &format!("^{id}\n\nWritten while closed\n"),
        ),
    )
    .unwrap();
    let doc = lib.open_document("text.pdf").unwrap();
    let h = &doc.highlights()[0];
    assert_eq!(h.note, "Written while closed");
    assert_eq!(h.color, "#34C759FF");
}

fn pen() -> StrokeStyle {
    StrokeStyle::for_pen(Tool::Fountain, Color::parse("#1A1A1A").unwrap(), 2.0)
}

#[test]
fn ink_margin_and_export() {
    if !engine() {
        return;
    }
    let (dir, lib) = library_with(&["text.pdf"]);
    let doc = lib.open_document("text.pdf").unwrap();
    let (book, page) = doc.ink_page(0).unwrap();
    let (_, again) = doc.ink_page(0).unwrap();
    assert_eq!(page, again);
    {
        let nb = lock(&book);
        let summary = nb.page_summary(&page).unwrap();
        assert!((summary.width - 595.28).abs() < 0.5);
        let editor = nb.open_editor(&page).unwrap();
        let mut editor = lock(&editor);
        let points: Vec<InkPoint> = (0..20)
            .map(|i| InkPoint::new(100.0 + f64::from(i) * 5.0, 300.0, i * 8).with_pressure(0.5))
            .collect();
        editor.add_stroke(pen(), points).unwrap();
        editor.save().unwrap();
    }
    doc.set_margin(0, 150.0).unwrap();
    assert_eq!(doc.margin(0), 150.0);
    assert_eq!(doc.margin(1), 0.0);
    doc.add_highlight(
        AnnKind::Highlight,
        Some(0),
        &[DocRect {
            x: 72.0,
            y: 100.0,
            width: 200.0,
            height: 14.0,
        }],
        None,
        String::new(),
        "yellow",
        "note".into(),
    )
    .unwrap();
    doc.save().unwrap();
    let ink_dir = dir.path().join("text.pdf.ink");
    assert!(ink_dir.join("book.json").is_file());
    assert!(ink_dir.join(format!("{page}.inkj")).is_file());
    // Not listed as items of their own.
    let names: Vec<String> = lib
        .list_folder("", SortOrder::default())
        .unwrap()
        .into_iter()
        .map(|i| i.name)
        .collect();
    assert_eq!(names, vec!["text.pdf".to_owned()]);
    let md = md_of(dir.path(), "text.pdf");
    assert!(
        md.contains(&format!("![[text.pdf.ink/{page}.svg]]")),
        "{md}"
    );

    for flatten in [true, false] {
        let out = dir.path().join(format!("export-{flatten}.pdf"));
        doc.export_pdf(&out, flatten).unwrap();
        let pdf = PdfFile::open(&out).unwrap();
        assert_eq!(pdf.page_count(), 3);
        let (w, _) = pdf.page_size(0).unwrap();
        assert!((w - (595.28 + 150.0)).abs() < 1.0, "width {w}");
        assert!(
            pdf.lines(0)
                .unwrap()
                .iter()
                .any(|l| l.text.contains("smallest"))
        );
    }
    assert!(doc.export_pdf(&dir.path().join("text.pdf"), true).is_err());
}

#[test]
fn fills_in_forms() {
    if !engine() {
        return;
    }
    let (dir, lib) = library_with(&["form.pdf"]);
    let doc = lib.open_document("form.pdf").unwrap();
    let fields = doc.form_fields(0).unwrap();
    let mut kinds: Vec<(String, FieldKind)> =
        fields.iter().map(|f| (f.id.clone(), f.kind)).collect();
    kinds.sort_by(|a, b| a.0.cmp(&b.0));
    assert_eq!(
        kinds,
        vec![
            ("agree".to_owned(), FieldKind::Checkbox),
            ("name".to_owned(), FieldKind::Text),
            ("size#large".to_owned(), FieldKind::Radio),
            ("size#small".to_owned(), FieldKind::Radio),
        ]
    );
    let radio = fields.iter().find(|f| f.id == "size#large").unwrap();
    let mut options = radio.options.clone();
    options.sort();
    assert_eq!(options, vec!["large".to_owned(), "small".to_owned()]);
    let name = fields.iter().find(|f| f.id == "name").unwrap();
    assert!(
        name.rect.y < 100.0 && name.rect.width > 150.0,
        "{:?}",
        name.rect
    );

    doc.set_form_value("name", "Mona").unwrap();
    doc.set_form_value("agree", "true").unwrap();
    doc.set_form_value("size#large", "true").unwrap();
    let fields = doc.form_fields(0).unwrap();
    let value = |id: &str| fields.iter().find(|f| f.id == id).unwrap().value.clone();
    assert_eq!(value("name"), "Mona");
    assert_eq!(value("agree"), "true");
    assert_eq!(value("size#small"), "large");
    let form_json = std::fs::read_to_string(dir.path().join("form.pdf.ink/form.json")).unwrap();
    assert!(form_json.contains("\"name\": \"Mona\""), "{form_json}");

    let out = dir.path().join("filled.pdf");
    doc.export_pdf(&out, false).unwrap();
    let filled = PdfFile::open(&out).unwrap();
    let fields = filled.fields(0).unwrap();
    let get = |n: &str| fields.iter().find(|f| f.name == n).unwrap().value.clone();
    assert_eq!(get("name"), "Mona");
    assert_eq!(get("agree"), "true");
    assert_eq!(get("size"), "large");

    let flat = dir.path().join("flat.pdf");
    doc.export_pdf(&flat, true).unwrap();
    let flat = PdfFile::open(&flat).unwrap();
    assert!(flat.fields(0).unwrap().is_empty());
    assert!(
        flat.lines(0)
            .unwrap()
            .iter()
            .any(|l| l.text.contains("Mona"))
    );
}

#[test]
fn respects_copy_restrictions() {
    if !engine() {
        return;
    }
    let (_dir, lib) = library_with(&["locked.pdf"]);
    let doc = lib.open_document("locked.pdf").unwrap();
    assert!(!doc.can_copy());
    assert!(doc.page_text(0).unwrap().is_empty());
    let h = doc
        .add_highlight(
            AnnKind::Highlight,
            Some(0),
            &[DocRect {
                x: 70.0,
                y: 60.0,
                width: 300.0,
                height: 16.0,
            }],
            None,
            String::new(),
            "yellow",
            String::new(),
        )
        .unwrap();
    assert_eq!(h.quote, "");
}

#[test]
fn right_to_left_pdf() {
    if !engine() {
        return;
    }
    let (_dir, lib) = library_with(&["arabic.pdf"]);
    let doc = lib.open_document("arabic.pdf").unwrap();
    assert!(doc.is_rtl());
    let hits = doc.search("خلية", 10).unwrap();
    assert!(!hits.is_empty());
    assert_eq!(hits[0].page, Some(0));
}

#[test]
fn companions_follow_a_rename() {
    if !engine() {
        return;
    }
    let (dir, lib) = library_with(&["text.pdf"]);
    {
        let doc = lib.open_document("text.pdf").unwrap();
        doc.ink_page(0).unwrap();
        doc.add_bookmark(Some(0), None, "Start").unwrap();
        doc.close().unwrap();
    }
    lib.create_folder("", "Biology").unwrap();
    lib.rename_item("text.pdf", "Cells.pdf").unwrap();
    lib.move_item("Cells.pdf", "Biology").unwrap();
    let base = dir.path().join("Biology");
    assert!(base.join("Cells.pdf.md").is_file());
    assert!(base.join("Cells.pdf.ink/book.json").is_file());
    assert!(!dir.path().join("text.pdf.md").exists());
    let doc = lib.open_document("Biology/Cells.pdf").unwrap();
    assert_eq!(doc.bookmarks().len(), 1);
    doc.save().unwrap();
    let md = std::fs::read_to_string(base.join("Cells.pdf.md")).unwrap();
    assert!(md.contains("source: \"[[Cells.pdf]]\""));
}

#[test]
fn reads_an_epub() {
    let (dir, lib) = library_with(&["book.epub"]);
    let doc = lib.open_document("book.epub").unwrap();
    assert_eq!(doc.kind(), DocKind::Epub);
    assert_eq!(doc.title(), "A Small Book");
    assert!(doc.page_count() >= 2);
    let toc = doc.epub_toc().unwrap();
    let entries: Vec<(&str, u8, &str)> = toc
        .iter()
        .map(|t| (t.title.as_str(), t.level, t.href.as_deref().unwrap()))
        .collect();
    assert_eq!(
        entries,
        vec![
            ("The Cell", 0, "OEBPS/text/ch1.xhtml"),
            ("The Membrane", 0, "OEBPS/text/ch2.xhtml"),
            ("Lipids", 1, "OEBPS/text/ch2.xhtml#s1"),
        ]
    );
    let css = doc.epub_resource("OEBPS/style.css").unwrap();
    assert!(String::from_utf8(css).unwrap().contains("serif"));
    assert!(doc.epub_resource("/OEBPS/style.css").is_ok());
    let hits = doc.search("lipids", 10).unwrap();
    assert_eq!(hits.len(), 2, "{hits:?}");
    assert_eq!(hits[0].href.as_deref(), Some("OEBPS/text/ch2.xhtml"));
    assert!(doc.page_size(0).is_err());

    assert!(doc.epub_position().is_none());
    let locator = r#"{"href":"/OEBPS/text/ch2.xhtml","type":"application/xhtml+xml","locations":{"progression":0.5,"totalProgression":0.75,"position":2},"text":{"highlight":"double layer","before":"Lipids form a ","after":"."}}"#;
    doc.set_epub_position(&EpubLocation {
        href: "OEBPS/text/ch2.xhtml".into(),
        cfi: locator.into(),
        progression: 0.75,
    })
    .unwrap();
    let pos = doc.epub_position().unwrap();
    assert_eq!(pos.cfi, locator);
    assert!((pos.progression - 0.75).abs() < 1e-9);

    let h = doc
        .add_highlight(
            AnnKind::Highlight,
            None,
            &[],
            Some(locator.into()),
            String::new(),
            "blue",
            "On lipids".into(),
        )
        .unwrap();
    assert_eq!(h.quote, "double layer");
    assert_eq!(h.cfi.as_deref(), Some(locator));
    assert_eq!(h.page, None);
    // Readium's context runs to whole paragraphs; the anchor keeps 32
    // characters of it on one line.
    let long = r#"{"href":"/OEBPS/text/ch2.xhtml","locations":{"progression":0.6},"text":{"highlight":"membrane","before":"A long first sentence about cells.\n\n  Then the  cell ","after":" keeps its contents together,\nand lets some things in and out."}}"#;
    doc.add_highlight(
        AnnKind::Highlight,
        None,
        &[],
        Some(long.into()),
        String::new(),
        "yellow",
        String::new(),
    )
    .unwrap();
    doc.close().unwrap();
    let md = md_of(dir.path(), "book.epub");
    assert!(
        md.contains(
            "\"before\":\"ence about cells. Then the cell \",\"after\":\" keeps its contents together, an\""
        ),
        "{md}"
    );
    assert!(md.contains("inkstead-type: epub-annotations"));
    assert!(md.contains("## The Membrane\n"), "{md}");
    assert!(
        md.contains("> [!quote|blue] [[book.epub|The Membrane]]\n> double layer\n"),
        "{md}"
    );
    assert!(
        md.contains("\"locator\":{\"href\":\"/OEBPS/text/ch2.xhtml\""),
        "{md}"
    );
    assert!(md.contains("position: 2\nprogress: 75\n"), "{md}");
    assert!(!md.contains("source-pages"));
}

#[test]
fn web_page_to_pdf() {
    if !engine() {
        return;
    }
    let (dir, lib) = library_with(&[]);
    let html = r#"<html><head><title>Cells</title><meta name="author" content="A. Writer"></head>
        <body><article><h1>Cells</h1><p>The cell is the smallest unit of life. Every living thing is made of one or more cells, and all cells come from other cells.</p>
        <p>Cells have a membrane that keeps their contents together and lets some things in and out.</p></article></body></html>"#;
    let item = lib
        .import_web_page("https://example.org/cells", html, "")
        .unwrap();
    assert_eq!(item.path, "Cells.pdf");
    let md = md_of(dir.path(), "Cells.pdf");
    assert!(
        md.contains("source-url: \"https://example.org/cells\""),
        "{md}"
    );
    assert!(md.contains("saved: \"") && md.contains("author: \"A. Writer\""));
    let doc = lib.open_document("Cells.pdf").unwrap();
    assert_eq!(doc.search("membrane", 5).unwrap().len(), 1);
}

/// HarmonyOS: no PDFium in the core; annotations, ink and the Markdown
/// file still work with page sizes from the app.
#[cfg(not(feature = "pdfium"))]
#[test]
fn pdf_without_the_engine() {
    let (dir, lib) = library_with(&["text.pdf"]);
    let doc = lib.open_document("text.pdf").unwrap();
    assert!(doc.page_size(0).is_err());
    assert!(doc.page_text(0).is_err());
    doc.set_page_size(0, 595.0, 842.0);
    let (_book, page) = doc.ink_page(0).unwrap();
    assert!(page.as_str().ends_with("-00001"));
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
        "From PDF Kit".into(),
        "yellow",
        String::new(),
    )
    .unwrap();
    let md = md_of(dir.path(), "text.pdf");
    assert!(
        md.contains("## Page 1\n") && md.contains("> From PDF Kit\n"),
        "{md}"
    );
    assert!(!md.contains("source-pages"));
}
