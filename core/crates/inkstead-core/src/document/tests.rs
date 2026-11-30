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

/// DOC-05 on a page with `/Rotate 90` (text.pdf page index 1: media box
/// 841.89 x 595.28, visible 595.28 x 841.89): the margin is on the right of
/// the visible page, and ink drawn there lands there in both export kinds.
#[cfg(feature = "pdfium")]
#[test]
fn margin_on_a_rotated_page() {
    if !engine() {
        return;
    }
    let (dir, lib) = library_with(&["text.pdf"]);
    let doc = lib.open_document("text.pdf").unwrap();
    let (w, h) = doc.page_size(1).unwrap();
    assert!(
        (w - 595.28).abs() < 0.5 && (h - 841.89).abs() < 0.5,
        "{w} x {h}"
    );
    let margin = 120.0;
    let (book, page) = doc.ink_page(1).unwrap();
    {
        let nb = lock(&book);
        let editor = nb.open_editor(&page).unwrap();
        let mut editor = lock(&editor);
        // A thick horizontal stroke in the margin, from x 620 to 700 at
        // y 300, and one on the page near its top left corner.
        for (x0, y) in [(620.0, 300.0), (60.0, 40.0)] {
            let points: Vec<InkPoint> = (0..17)
                .map(|i| InkPoint::new(x0 + f64::from(i) * 5.0, y, i * 8).with_pressure(1.0))
                .collect();
            let style =
                StrokeStyle::for_pen(Tool::Ballpoint, Color::parse("#000000").unwrap(), 6.0);
            editor.add_stroke(style, points).unwrap();
        }
        editor.save().unwrap();
    }
    doc.set_margin(1, margin).unwrap();
    doc.save().unwrap();

    for flatten in [true, false] {
        let out = dir.path().join(format!("rotated-{flatten}.pdf"));
        doc.export_pdf(&out, flatten).unwrap();
        let pdf = PdfFile::open(&out).unwrap();
        let (ew, eh) = pdf.page_size(1).unwrap();
        assert!(
            (ew - (w + margin)).abs() < 0.5 && (eh - h).abs() < 0.5,
            "flatten {flatten}: {ew} x {eh}"
        );
        // The other pages keep their size.
        let (w0, h0) = pdf.page_size(0).unwrap();
        assert!((w0 - 595.28).abs() < 0.5 && (h0 - 841.89).abs() < 0.5);
        // The PDF's own text stays where it was, inside the old page.
        let lines = pdf.lines(1).unwrap();
        let line = lines.iter().find(|l| l.text.contains("membrane")).unwrap();
        let orig = PdfFile::open(&dir.path().join("text.pdf")).unwrap();
        let orig_lines = orig.lines(1).unwrap();
        let orig_line = orig_lines
            .iter()
            .find(|l| l.text.contains("membrane"))
            .unwrap();
        for (a, b) in line.boxes.iter().zip(&orig_line.boxes) {
            for k in 0..4 {
                assert!((a[k] - b[k]).abs() < 0.5, "{a:?} vs {b:?}");
            }
        }
        // Render at 1 px per point and look for the ink.
        let png = pdf.render(1, 1.0, None).unwrap();
        let decoder = png::Decoder::new(std::io::Cursor::new(png));
        let mut reader = decoder.read_info().unwrap();
        let mut buf = vec![0; reader.output_buffer_size().unwrap()];
        let info = reader.next_frame(&mut buf).unwrap();
        let (iw, ih) = (info.width as usize, info.height as usize);
        assert!((iw as f64 - (w + margin)).abs() < 2.0, "image {iw} x {ih}");
        let channels = info.line_size / iw;
        let dark = |x: usize, y: usize| {
            let i = y * info.line_size + x * channels;
            buf[i] < 80 && buf[i + 1] < 80 && buf[i + 2] < 80
        };
        let dark_near =
            |cx: usize, cy: usize| (cx - 2..=cx + 2).any(|x| (cy - 2..=cy + 2).any(|y| dark(x, y)));
        assert!(
            dark_near(660, 300),
            "flatten {flatten}: no ink in the margin"
        );
        assert!(dark_near(100, 40), "flatten {flatten}: no ink on the page");
        // Nothing dark where a wrongly placed margin stroke would be.
        assert!(!dark_near(660, 800) && !dark_near(40, 300));
        // The margin's paper: ruled lines in the template color, in the
        // margin only.
        let bluish = |x: usize, y: usize| {
            let i = y * info.line_size + x * channels;
            u16::from(buf[i + 2]) > u16::from(buf[i]) + 15 && buf[i] > 120
        };
        assert!(
            (0..ih).any(|y| bluish(680, y)),
            "flatten {flatten}: no paper"
        );
        assert!(!(0..ih).any(|y| bluish(500, y)));
    }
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
    // What the core wrote is remembered under the new name.
    assert!(lib.cache.file("Biology/Cells.pdf.md").is_some());
    assert!(lib.cache.file("text.pdf.md").is_none());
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
    // A mark changes kind; it never becomes a note.
    doc.set_highlight_kind(&h.id, AnnKind::Underline).unwrap();
    let kind_of = |id: &str| {
        doc.highlights()
            .into_iter()
            .find(|x| x.id == id)
            .unwrap()
            .kind
    };
    assert_eq!(kind_of(&h.id), AnnKind::Underline);
    doc.set_highlight_kind(&h.id, AnnKind::Strikethrough)
        .unwrap();
    assert_eq!(kind_of(&h.id), AnnKind::Strikethrough);
    assert!(doc.set_highlight_kind(&h.id, AnnKind::Note).is_err());
    assert!(doc.set_highlight_kind("nope", AnnKind::Underline).is_err());
    doc.set_highlight_kind(&h.id, AnnKind::Highlight).unwrap();
    assert_eq!(kind_of(&h.id), AnnKind::Highlight);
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

/// Checks a PDF the core wrote without any PDF library: the cross
/// reference table points at every object, and returns the page count and
/// the text of all streams, inflated.
fn check_pdf_structure(bytes: &[u8]) -> (usize, String) {
    use std::io::Read as _;
    assert!(bytes.starts_with(b"%PDF-1.7\n"));
    let text = String::from_utf8_lossy(bytes);
    let tail_at = bytes.windows(6).rposition(|w| w == b"\nxref\n").unwrap() + 1;
    let tail = std::str::from_utf8(&bytes[tail_at..]).unwrap();
    let sx = tail.rfind("startxref\n").unwrap();
    let xref: usize = tail[sx + 10..].lines().next().unwrap().parse().unwrap();
    assert_eq!(xref, tail_at);
    let mut rows = tail.lines().skip(1);
    let count: usize = rows.next().unwrap()[2..].parse().unwrap();
    assert_eq!(rows.next().unwrap(), "0000000000 65535 f ");
    for id in 1..count {
        let row = rows.next().unwrap();
        assert_eq!(row.len(), 19, "{row:?}");
        let at: usize = row[..10].parse().unwrap();
        let head = format!("{id} 0 obj\n");
        assert_eq!(&bytes[at..at + head.len()], head.as_bytes(), "object {id}");
    }
    assert!(tail.contains(&format!("/Size {count} /Root 1 0 R")));
    let pages = text.matches("/Type /Page ").count();
    assert!(text.contains(&format!("/Count {pages}")));
    let find = |hay: &[u8], needle: &[u8], from: usize| {
        hay[from..]
            .windows(needle.len())
            .position(|w| w == needle)
            .map(|p| p + from)
    };
    let rfind = |hay: &[u8], needle: &[u8], end: usize| {
        hay[..end].windows(needle.len()).rposition(|w| w == needle)
    };
    let mut streams = String::new();
    let mut from = 0;
    while let Some(pos) = find(bytes, b">>\nstream\n", from) {
        let start = pos + 10;
        let dict_start = rfind(bytes, b"<< /Length ", start).unwrap();
        let len: usize = std::str::from_utf8(&bytes[dict_start + 11..dict_start + 30])
            .unwrap_or_else(|e| {
                std::str::from_utf8(&bytes[dict_start + 11..dict_start + 11 + e.valid_up_to()])
                    .unwrap()
            })
            .split(' ')
            .next()
            .unwrap()
            .parse()
            .unwrap();
        let mut out = Vec::new();
        flate2::read::ZlibDecoder::new(&bytes[start..start + len])
            .read_to_end(&mut out)
            .unwrap();
        assert_eq!(&bytes[start + len..start + len + 10], b"\nendstream");
        if !out.starts_with(b"\0\x01\0\0") {
            streams.push_str(&String::from_utf8_lossy(&out));
        }
        from = start + len;
    }
    (pages, streams)
}

#[test]
fn web_page_to_pdf() {
    // A build with the pdfium feature needs the library to open PDFs.
    if cfg!(feature = "pdfium") && !engine() {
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
    let (pages, streams) =
        check_pdf_structure(&std::fs::read(dir.path().join("Cells.pdf")).unwrap());
    assert_eq!(pages, 1);
    assert!(streams.contains("/CIDInit") && streams.contains("] TJ\n"));
    // "m" of "membrane" is in the ToUnicode map.
    assert!(streams.contains("> <006D>"), "{streams}");

    // Arabic, right to left, more than one page.
    let body: String = (0..60)
        .map(|_| "<p>الخلية هي أصغر وحدة في الحياة، وكل الكائنات الحية مكونة من خلايا. Cell 42.</p>")
        .collect();
    let html = format!(
        r#"<html dir="rtl" lang="ar"><head><title>الخلية</title></head><body><article><h1>الخلية</h1>{body}</article></body></html>"#
    );
    let item = lib
        .import_web_page("https://example.org/ar", &html, "")
        .unwrap();
    assert_eq!(item.path, "الخلية.pdf");
    let bytes = std::fs::read(dir.path().join("الخلية.pdf")).unwrap();
    let (pages, streams) = check_pdf_structure(&bytes);
    assert!(pages >= 2, "{pages}");
    // Lam alef as one glyph standing for two characters.
    assert!(streams.contains("> <06270644>"), "{streams}");
    assert!(String::from_utf8_lossy(&bytes).contains("/Encoding /Identity-H"));
    let md = md_of(dir.path(), "الخلية.pdf");
    assert!(
        md.contains("source-url: \"https://example.org/ar\""),
        "{md}"
    );

    if !cfg!(feature = "pdfium") {
        return;
    }
    let doc = lib.open_document("Cells.pdf").unwrap();
    assert_eq!(doc.search("membrane", 5).unwrap().len(), 1);
    assert_eq!(doc.page_count(), 1);
    let doc = lib.open_document("الخلية.pdf").unwrap();
    assert!(doc.page_count() >= 2);
    let lines = doc.page_text(0).unwrap();
    let all: String = lines.iter().map(|l| l.text.clone() + "\n").collect();
    assert!(all.contains("الخلية"), "{all}");
    let hits = doc.search("الحياة", 200).unwrap();
    assert_eq!(hits.len(), 60, "{all}");
    // PDFium reads a left-to-right run inside a right-to-left line back
    // word by word ("42 Cell"), so only the word is searched for.
    assert_eq!(doc.search("Cell", 100).unwrap().len(), 60);
    // Right aligned: the Arabic lines end at the right margin.
    let first = lines.iter().find(|l| l.text.contains("أصغر")).unwrap();
    let right = first
        .rects
        .iter()
        .map(|r| r.x + r.width)
        .fold(0.0, f64::max);
    assert!((right - (595.28 - 56.0)).abs() < 3.0, "{right}");
}

/// DOC-11, the core route: Office files become text PDFs with their
/// origin in the `.pdf.md`, one page per slide or sheet.
#[test]
fn office_files_become_text_pdfs() {
    let dir = tempfile::tempdir().unwrap();
    let lib = Library::open(dir.path()).unwrap();
    let office = |name: &str| {
        Path::new(env!("CARGO_MANIFEST_DIR"))
            .join("tests/fixtures/office")
            .join(name)
            .to_string_lossy()
            .into_owned()
    };
    let err = lib.import_office(&office("password.docx"), "").unwrap_err();
    assert!(
        err.to_string().contains(office::PASSWORD_PROTECTED),
        "{err}"
    );
    assert!(!dir.path().join("password.pdf").exists());
    // A build with the pdfium feature needs the library to open PDFs.
    if cfg!(feature = "pdfium") && !engine() {
        return;
    }
    let item = lib.import_office(&office("word.docx"), "").unwrap();
    assert_eq!(item.path, "word.pdf");
    let md = md_of(dir.path(), "word.pdf");
    assert!(md.contains("source-original: \"word.docx\""), "{md}");
    assert!(md.contains("conversion-method: \"inkstead-text\""), "{md}");
    let bytes = std::fs::read(dir.path().join("word.pdf")).unwrap();
    let (pages, streams) = check_pdf_structure(&bytes);
    assert_eq!(pages, 1);
    assert!(streams.contains("/CIDInit"));
    // The PDF's title is the document's own.
    assert!(String::from_utf8_lossy(&bytes).contains("/Title <FEFF"));

    let item = lib.import_office(&office("slides.pptx"), "").unwrap();
    let (pages, _) = check_pdf_structure(&std::fs::read(dir.path().join(&item.path)).unwrap());
    assert_eq!(pages, 2, "one page per shown slide");
    let item = lib.import_office(&office("sheets.xls"), "").unwrap();
    assert_eq!(item.path, "sheets.pdf");
    // A second file of the same name does not overwrite the first.
    let again = lib.import_office(&office("sheets.xlsx"), "").unwrap();
    assert_ne!(again.path, "sheets.pdf");
    let (pages, _) = check_pdf_structure(&std::fs::read(dir.path().join(&again.path)).unwrap());
    assert_eq!(pages, 2, "one page per shown sheet");

    if !cfg!(feature = "pdfium") {
        return;
    }
    let doc = lib.open_document("word.pdf").unwrap();
    assert_eq!(doc.search("School gate", 5).unwrap().len(), 1);
    assert_eq!(doc.search("Grüße", 5).unwrap().len(), 1);
    let doc = lib.open_document(&again.path).unwrap();
    assert_eq!(doc.page_count(), 2);
    assert_eq!(doc.search("receipts", 5).unwrap().len(), 1);
}

/// DOC-11 and DOC-12 when the app made the PDF itself: the keys go into a
/// new `File.pdf.md`, with or without PDFium.
#[test]
fn document_meta_from_the_app() {
    // A build with the pdfium feature needs the library to open PDFs.
    if cfg!(feature = "pdfium") && !engine() {
        return;
    }
    let (dir, lib) = library_with(&["text.pdf"]);
    assert!(!dir.path().join("text.pdf.md").exists());
    let s = |v: &[&str]| v.iter().map(|x| (*x).to_owned()).collect::<Vec<_>>();
    lib.set_document_meta_lists(
        "text.pdf",
        &s(&["source-original", "conversion-method", "unknown"]),
        &s(&["[[Report.docx]]", "Word on iPadOS", "ignored"]),
    )
    .unwrap();
    let md = md_of(dir.path(), "text.pdf");
    assert!(
        md.starts_with("---\ninkstead-type: pdf-annotations\n"),
        "{md}"
    );
    assert!(
        md.contains("source-original: \"[[Report.docx]]\"\n"),
        "{md}"
    );
    assert!(
        md.contains("conversion-method: \"Word on iPadOS\"\n"),
        "{md}"
    );
    assert!(!md.contains("unknown") && !md.contains("ignored"), "{md}");

    // A full-page web save the app printed: only `saved` is enough to
    // write the file.
    std::fs::copy(fixture("text.pdf"), dir.path().join("Page.pdf")).unwrap();
    lib.set_document_meta_lists("Page.pdf", &s(&["saved"]), &s(&["2026-10-27T10:00:00Z"]))
        .unwrap();
    let md = md_of(dir.path(), "Page.pdf");
    assert!(md.contains("saved: \"2026-10-27T10:00:00Z\"\n"), "{md}");
    lib.set_document_meta_lists(
        "Page.pdf",
        &s(&["source-url", "saved"]),
        &s(&["https://example.org/a", "2026-10-27T11:00:00Z"]),
    )
    .unwrap();
    let md = md_of(dir.path(), "Page.pdf");
    assert!(
        md.contains("source-url: \"https://example.org/a\"\n"),
        "{md}"
    );
    assert!(
        md.contains("saved: \"2026-10-27T11:00:00Z\"\n") && !md.contains("10:00:00Z"),
        "{md}"
    );
    // The values survive reopening.
    drop(lib);
    let lib = Library::open(dir.path()).unwrap();
    let doc = lib.open_document("Page.pdf").unwrap();
    doc.save().unwrap();
    assert!(md_of(dir.path(), "Page.pdf").contains("source-url: \"https://example.org/a\""));

    assert!(matches!(
        lib.set_document_meta_lists("Page.pdf", &s(&["saved"]), &[]),
        Err(Error::InvalidArgument(_))
    ));
    assert!(
        lib.set_document_meta_lists("missing.pdf", &[], &[])
            .is_err()
    );
}

/// A device gets a PDF's annotation, ink and import metadata from sync
/// before the PDF itself (files travel as blobs, apart from the CRDT
/// documents). Applying must not fail, the rest of the batch must land, the
/// companions must not turn into items of their own, and the Markdown file
/// and ink appear once the file arrives.
#[test]
fn annotations_before_their_pdf() {
    if cfg!(feature = "pdfium") && !engine() {
        return;
    }
    use crate::crdt::stored_state;
    use crate::doc::notebook::book_doc_id;
    use crate::doc::page::page_doc_id;

    // Device A: the PDF with metadata, a highlight and ink, and a note.
    let (a_dir, a) = library_with(&["text.pdf"]);
    a.set_document_meta(
        "text.pdf",
        &[("source-url", "https://example.org/".to_owned())],
    )
    .unwrap();
    let doc = a.open_document("text.pdf").unwrap();
    doc.set_page_size(0, 595.28, 841.89);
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
        "my note".into(),
    )
    .unwrap();
    let (book, page) = doc.ink_page(0).unwrap();
    {
        let nb = lock(&book);
        let editor = nb.open_editor(&page).unwrap();
        let mut editor = lock(&editor);
        let points: Vec<InkPoint> = (0..10)
            .map(|i| InkPoint::new(100.0 + f64::from(i) * 5.0, 300.0, i * 8))
            .collect();
        editor.add_stroke(pen(), points).unwrap();
        editor.save().unwrap();
    }
    doc.save().unwrap();
    a.create_note("", "Other").unwrap();
    let note = a.open_note("Other.md").unwrap();
    note.set_text("# Other\nHello\n");
    note.save().unwrap();
    let pdf_id = a.item_id("text.pdf").unwrap();
    let note_id = a.item_id("Other.md").unwrap();
    // The file's blob, as the server pass would record it.
    let bytes = std::fs::read(a_dir.path().join("text.pdf")).unwrap();
    a.set_blob(
        &pdf_id,
        &crate::manifest::BlobRef {
            id: "00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff".into(),
            size: bytes.len() as u64,
        },
    )
    .unwrap();
    let nb_id = ink_notebook_id(&pdf_id);
    let docs = [
        crate::manifest::MANIFEST_DOC.to_owned(),
        ann_doc_id(&pdf_id),
        book_doc_id(&nb_id),
        page_doc_id(&page),
        crate::doc::note::note_doc_id(&note_id),
    ];
    let updates: Vec<(String, Vec<u8>)> = docs
        .iter()
        .map(|d| (d.clone(), stored_state(a.log(), d).unwrap().unwrap()))
        .collect();

    // Device B, with a stale `text.pdf.md` from earlier, as on the iPad.
    let b_dir = tempfile::tempdir().unwrap();
    let b_data = tempfile::tempdir().unwrap();
    let b = Library::open_with(
        b_dir.path(),
        crate::OpenOptions {
            device_id: None,
            app_data_dir: Some(b_data.path().to_owned()),
            ..Default::default()
        },
    )
    .unwrap();
    std::fs::write(b_dir.path().join("text.pdf.md"), "---\nx: 1\n---\n").unwrap();
    b.apply_remote_batch(&updates).unwrap();
    assert_eq!(
        std::fs::read_to_string(b_dir.path().join("Other.md")).unwrap(),
        "# Other\nHello\n"
    );
    assert!(!b_dir.path().join("text.pdf").exists());
    // The companions are not items, even without their PDF.
    b.reindex().unwrap();
    let names: Vec<String> = b
        .list_folder("", SortOrder::default())
        .unwrap()
        .into_iter()
        .map(|i| i.name)
        .collect();
    assert!(
        !names.iter().any(|n| n.starts_with("text.pdf.")),
        "{names:?}"
    );
    // Nor after a scan for changes made outside the app.
    {
        let _guard = b.lock_tree();
        b.reconcile_locked(true, &Default::default()).unwrap();
    }
    assert!(b.tree().id_at("text.pdf.md").is_none());
    assert!(b.tree().id_at("text.pdf").is_some());
    // Applying again (a retry) is fine too.
    b.apply_remote_batch(&updates).unwrap();

    // The blob arrives.
    let blobs = b.data_dir().unwrap().join("blobs");
    std::fs::create_dir_all(&blobs).unwrap();
    std::fs::write(
        blobs.join("00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff"),
        &bytes,
    )
    .unwrap();
    b.write_tree().unwrap();
    assert_eq!(std::fs::read(b_dir.path().join("text.pdf")).unwrap(), bytes);
    let md = md_of(b_dir.path(), "text.pdf");
    assert!(
        md.contains("source-url: \"https://example.org/\"")
            && md.contains("> The cell")
            && md.contains("my note"),
        "{md}"
    );
    let ink = b_dir.path().join("text.pdf.ink");
    assert!(ink.join("book.json").is_file());
    assert!(ink.join(format!("{page}.inkj")).is_file());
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

/// Two devices with the same document: `a` imported it, `b` got it from
/// sync.
fn two_devices(
    name: &str,
) -> (
    tempfile::TempDir,
    Library,
    tempfile::TempDir,
    tempfile::TempDir,
    Library,
) {
    let (a_dir, a) = library_with(&[name]);
    let pdf_id = a.item_id(name).unwrap();
    let bytes = std::fs::read(a_dir.path().join(name)).unwrap();
    a.set_blob(
        &pdf_id,
        &crate::manifest::BlobRef {
            id: "00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff".into(),
            size: bytes.len() as u64,
        },
    )
    .unwrap();
    let b_dir = tempfile::tempdir().unwrap();
    let b_data = tempfile::tempdir().unwrap();
    let b = Library::open_with(
        b_dir.path(),
        crate::OpenOptions {
            device_id: None,
            app_data_dir: Some(b_data.path().to_owned()),
            ..Default::default()
        },
    )
    .unwrap();
    sync_docs(&a, &b, &[crate::manifest::MANIFEST_DOC.to_owned()]);
    let blobs = b.data_dir().unwrap().join("blobs");
    std::fs::create_dir_all(&blobs).unwrap();
    std::fs::write(
        blobs.join("00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff"),
        &bytes,
    )
    .unwrap();
    b.write_tree().unwrap();
    assert!(b_dir.path().join(name).is_file());
    (a_dir, a, b_dir, b_data, b)
}

/// Sends the full state of `docs` from `from` to `to`.
fn sync_docs(from: &Library, to: &Library, docs: &[String]) {
    let updates: Vec<(String, Vec<u8>)> = docs
        .iter()
        .filter_map(|d| {
            crate::crdt::stored_state(from.log(), d)
                .unwrap()
                .map(|s| (d.clone(), s))
        })
        .collect();
    to.apply_remote_batch(&updates).unwrap();
}

fn ann_docs(lib: &Library, name: &str) -> Vec<String> {
    vec![ann_doc_id(&lib.item_id(name).unwrap())]
}

fn a_rect() -> DocRect {
    DocRect {
        x: 72.0,
        y: 100.0,
        width: 100.0,
        height: 12.0,
    }
}

/// The data loss seen on the iPad and the Android tablet: a note added on
/// one device while the other has a `text.pdf.md` written before the note
/// existed. The other device must not read its own older file back as
/// "the user removed the note".
#[test]
fn a_note_survives_a_stale_markdown_file_elsewhere() {
    if cfg!(feature = "pdfium") && !engine() {
        return;
    }
    let (_a_dir, a, b_dir, _b_data, b) = two_devices("text.pdf");
    let docs = ann_docs(&a, "text.pdf");

    // A adds a highlight without a note; it reaches B.
    let a_doc = a.open_document("text.pdf").unwrap();
    let h = a_doc
        .add_highlight(
            AnnKind::Highlight,
            Some(0),
            &[a_rect()],
            None,
            "The cell".into(),
            "yellow",
            String::new(),
        )
        .unwrap();
    a_doc.save().unwrap();
    sync_docs(&a, &b, &docs);

    // B opens the PDF (writes its Markdown file) and closes it again.
    {
        let b_doc = b.open_document("text.pdf").unwrap();
        assert_eq!(b_doc.highlights().len(), 1);
        b_doc.close().unwrap();
    }
    assert!(!md_of(b_dir.path(), "text.pdf").contains("Belangrijk"));

    // A adds the note ("Notitie bewaard").
    a_doc.update_highlight(&h.id, "", "Belangrijk").unwrap();
    a_doc.save().unwrap();
    sync_docs(&a, &b, &docs);
    assert!(
        md_of(b_dir.path(), "text.pdf").contains("Belangrijk"),
        "B's file follows the note"
    );

    // B opens and closes again, and the devices exchange everything.
    {
        let b_doc = b.open_document("text.pdf").unwrap();
        assert_eq!(b_doc.highlights()[0].note, "Belangrijk");
        b_doc.save().unwrap();
        b_doc.close().unwrap();
    }
    sync_docs(&b, &a, &docs);
    sync_docs(&a, &b, &docs);
    a_doc.close().unwrap();
    drop(a_doc);
    let a_doc = a.open_document("text.pdf").unwrap();
    assert_eq!(a_doc.highlights()[0].note, "Belangrijk");
    let b_doc = b.open_document("text.pdf").unwrap();
    assert_eq!(b_doc.highlights()[0].note, "Belangrijk");
}

/// A highlight made on one device before the other device wrote its own
/// (newer) Markdown file must not be deleted as "removed from the file"
/// when it arrives.
#[test]
fn an_older_highlight_survives_a_newer_markdown_file_elsewhere() {
    if cfg!(feature = "pdfium") && !engine() {
        return;
    }
    let (_a_dir, a, b_dir, _b_data, b) = two_devices("text.pdf");
    let docs = ann_docs(&a, "text.pdf");
    let a_doc = a.open_document("text.pdf").unwrap();
    let old = a_doc
        .add_highlight(
            AnnKind::Highlight,
            Some(0),
            &[a_rect()],
            None,
            "Made offline".into(),
            "yellow",
            "From A".into(),
        )
        .unwrap();
    a_doc.close().unwrap();
    // B, not yet in sync, highlights something itself, in a later second
    // (the file's `modified` has whole seconds).
    let wait = 1005 - now_ms().rem_euclid(1000);
    std::thread::sleep(std::time::Duration::from_millis(wait as u64));
    {
        let b_doc = b.open_document("text.pdf").unwrap();
        b_doc
            .add_highlight(
                AnnKind::Underline,
                Some(1),
                &[a_rect()],
                None,
                "Made on B".into(),
                "green",
                String::new(),
            )
            .unwrap();
        b_doc.close().unwrap();
    }
    sync_docs(&a, &b, &docs);
    let md = md_of(b_dir.path(), "text.pdf");
    assert!(md.contains("From A") && md.contains("Made on B"), "{md}");
    sync_docs(&b, &a, &docs);
    for lib in [&a, &b] {
        let doc = lib.open_document("text.pdf").unwrap();
        let hs = doc.highlights();
        assert_eq!(hs.len(), 2, "{hs:?}");
        assert!(hs.iter().any(|h| h.id == old.id && h.note == "From A"));
    }
}

/// An edit made to the Markdown file while the document was closed still
/// counts, next to a remote change to another annotation that arrives
/// before the file is read: each side keeps its own change.
#[test]
fn file_edits_and_remote_edits_merge() {
    if cfg!(feature = "pdfium") && !engine() {
        return;
    }
    let (_a_dir, a, b_dir, _b_data, b) = two_devices("text.pdf");
    let docs = ann_docs(&a, "text.pdf");
    let a_doc = a.open_document("text.pdf").unwrap();
    let mut ids = Vec::new();
    for (page, quote) in [(0, "First"), (1, "Second")] {
        ids.push(
            a_doc
                .add_highlight(
                    AnnKind::Highlight,
                    Some(page),
                    &[a_rect()],
                    None,
                    quote.into(),
                    "yellow",
                    format!("{quote} note"),
                )
                .unwrap()
                .id,
        );
    }
    a_doc.save().unwrap();
    sync_docs(&a, &b, &docs);
    {
        let b_doc = b.open_document("text.pdf").unwrap();
        b_doc.close().unwrap();
    }
    // On B, in another app: the first note changes.
    let path = b_dir.path().join("text.pdf.md");
    let md = std::fs::read_to_string(&path).unwrap();
    std::fs::write(&path, md.replace("First note", "First, edited in Obsidian")).unwrap();
    // On A: the second note changes; it reaches B before B reads the file.
    a_doc
        .update_highlight(&ids[1], "", "Second, from A")
        .unwrap();
    sync_docs(&a, &b, &docs);
    sync_docs(&b, &a, &docs);
    for lib in [&a, &b] {
        let doc = lib.open_document("text.pdf").unwrap();
        let notes: Vec<String> = doc.highlights().into_iter().map(|h| h.note).collect();
        assert_eq!(
            notes,
            vec!["First, edited in Obsidian", "Second, from A"],
            "{}",
            lib.root().display()
        );
    }
    // Removing a unit in the file still deletes its annotation.
    let md = std::fs::read_to_string(&path).unwrap();
    let start = md
        .find(&format!("<!-- inkstead:anchor {{\"id\":\"{}\"", ids[0]))
        .unwrap();
    let end = md[start..].find("## ").map_or(md.len(), |e| e + start);
    std::fs::write(&path, format!("{}{}", &md[..start], &md[end..])).unwrap();
    let doc = b.open_document("text.pdf").unwrap();
    doc.save().unwrap();
    let left: Vec<String> = doc.highlights().into_iter().map(|h| h.id).collect();
    assert_eq!(left, vec![ids[1].clone()]);
}

/// When nothing is remembered about the file (written by an older build,
/// or the cache was rebuilt) a read-back only fills in, never clears or
/// deletes.
#[test]
fn without_a_base_the_file_only_adds() {
    if cfg!(feature = "pdfium") && !engine() {
        return;
    }
    let (dir, lib) = library_with(&["text.pdf"]);
    let ids: Vec<String> = {
        let doc = lib.open_document("text.pdf").unwrap();
        let ids = ["Kept", ""]
            .iter()
            .enumerate()
            .map(|(i, note)| {
                doc.add_highlight(
                    AnnKind::Highlight,
                    Some(i as u32),
                    &[a_rect()],
                    None,
                    format!("Quote {i}"),
                    "yellow",
                    (*note).into(),
                )
                .unwrap()
                .id
            })
            .collect();
        doc.close().unwrap();
        ids
    };
    let path = dir.path().join("text.pdf.md");
    let md = std::fs::read_to_string(&path).unwrap();
    // A stale copy: the first note is gone, the second unit has a note.
    let md = md.replace("\nKept\n", "\n").replace(
        &format!("^{}\n", ids[1]),
        &format!("^{}\n\nAdded\n", ids[1]),
    );
    std::fs::write(&path, md).unwrap();
    lib.cache.remove_files_within("text.pdf.md").unwrap();
    let doc = lib.open_document("text.pdf").unwrap();
    let notes: Vec<String> = doc.highlights().into_iter().map(|h| h.note).collect();
    assert_eq!(notes, vec!["Kept", "Added"]);
}

/// The same for an EPUB's `Book.epub.md`.
#[test]
fn an_epub_note_survives_a_stale_markdown_file_elsewhere() {
    let (_a_dir, a, b_dir, _b_data, b) = two_devices("book.epub");
    let docs = ann_docs(&a, "book.epub");
    let locator = r#"{"href":"/OEBPS/text/ch2.xhtml","locations":{"progression":0.5},"text":{"highlight":"double layer","before":"Lipids form a ","after":"."}}"#;
    let a_doc = a.open_document("book.epub").unwrap();
    let h = a_doc
        .add_highlight(
            AnnKind::Highlight,
            None,
            &[],
            Some(locator.into()),
            String::new(),
            "blue",
            String::new(),
        )
        .unwrap();
    a_doc.save().unwrap();
    sync_docs(&a, &b, &docs);
    {
        let b_doc = b.open_document("book.epub").unwrap();
        b_doc.close().unwrap();
    }
    a_doc.update_highlight(&h.id, "", "Over lipiden").unwrap();
    sync_docs(&a, &b, &docs);
    assert!(md_of(b_dir.path(), "book.epub").contains("Over lipiden"));
    {
        let b_doc = b.open_document("book.epub").unwrap();
        b_doc.close().unwrap();
    }
    sync_docs(&b, &a, &docs);
    for lib in [&a, &b] {
        let doc = lib.open_document("book.epub").unwrap();
        assert_eq!(doc.highlights()[0].note, "Over lipiden");
    }
}

/// Markdown notes have the same risk: a note file written on this device
/// from an older state must never undo a newer edit from another device,
/// and an edit made to the file outside Inkstead merges with one that
/// arrives from sync.
#[test]
fn note_files_never_undo_remote_edits() {
    if cfg!(feature = "pdfium") && !engine() {
        return;
    }
    let (_a_dir, a, b_dir, _b_data, b) = two_devices("text.pdf");
    a.create_note("", "Plan").unwrap();
    let id = a.item_id("Plan.md").unwrap();
    let docs = vec![
        crate::manifest::MANIFEST_DOC.to_owned(),
        crate::doc::note::note_doc_id(&id),
    ];
    let a_note = a.open_note("Plan.md").unwrap();
    a_note.set_text("# Plan\n\nOne\n\nTwo\n\nThree\n");
    a_note.save().unwrap();
    sync_docs(&a, &b, &docs);
    let path = b_dir.path().join("Plan.md");
    assert_eq!(
        std::fs::read_to_string(&path).unwrap(),
        "# Plan\n\nOne\n\nTwo\n\nThree\n"
    );
    // B opens and closes the note; then A edits, and it arrives.
    {
        let b_note = b.open_note("Plan.md").unwrap();
        b_note.save().unwrap();
    }
    a_note.set_text("# Plan\n\nOne\n\nTwo\n\nThree, from A\n");
    a_note.save().unwrap();
    sync_docs(&a, &b, &docs);
    assert!(
        std::fs::read_to_string(&path)
            .unwrap()
            .contains("Three, from A")
    );
    // A scan for outside edits on B changes nothing.
    {
        let _guard = b.lock_tree();
        b.reconcile_locked(true, &Default::default()).unwrap();
    }
    // Edited outside Inkstead on B while A edits another line.
    let text = std::fs::read_to_string(&path).unwrap();
    std::fs::write(&path, text.replace("One", "One, edited outside")).unwrap();
    a_note.set_text("# Plan\n\nOne\n\nTwo, from A\n\nThree, from A\n");
    a_note.save().unwrap();
    sync_docs(&a, &b, &docs);
    sync_docs(&b, &a, &docs);
    let want = "# Plan\n\nOne, edited outside\n\nTwo, from A\n\nThree, from A\n";
    assert_eq!(std::fs::read_to_string(&path).unwrap(), want);
    assert_eq!(b.open_note("Plan.md").unwrap().text(), want);
    drop(a_note);
    assert_eq!(a.open_note("Plan.md").unwrap().text(), want);
}

#[test]
fn your_outline_and_inserted_pages() {
    if !engine() {
        return;
    }
    let (_dir, lib) = library_with(&["text.pdf"]);
    let doc = lib.open_document("text.pdf").unwrap();
    let pages = doc.page_count();
    assert!(pages >= 2);

    // Your outline: headings of your own, kept in page order.
    let later = doc
        .set_own_outline_entry(None, "Results", 1, Some(1), None)
        .unwrap();
    let first = doc
        .set_own_outline_entry(None, "Method", 2, Some(0), None)
        .unwrap();
    let own = doc.own_outline();
    assert_eq!(
        own.iter().map(|e| e.id.as_str()).collect::<Vec<_>>(),
        [first.as_str(), later.as_str()]
    );
    assert_eq!((own[0].title.as_str(), own[0].level), ("Method", 2));
    doc.set_own_outline_entry(Some(&first), "Set-up", 1, Some(0), None)
        .unwrap();
    assert_eq!(doc.own_outline()[0].title, "Set-up");
    assert!(
        doc.set_own_outline_entry(None, "  ", 1, Some(0), None)
            .is_err()
    );
    doc.remove_own_outline_entry(&later).unwrap();
    assert_eq!(doc.own_outline().len(), 1);

    // Insert page after: between PDF pages 0 and 1, in the order made.
    let a = doc.insert_page_after(0, "lined").unwrap();
    let b = doc.insert_page_after(0, "blank").unwrap();
    let order = doc.reading_order();
    assert_eq!(order.len() as u32, pages + 2);
    assert_eq!(order[0].pdf_page, Some(0));
    assert_eq!(order[1].ink_page.as_ref(), Some(&a));
    assert_eq!(order[2].ink_page.as_ref(), Some(&b));
    assert_eq!((order[1].pdf_page, order[3].pdf_page), (None, Some(1)));
    assert!(doc.insert_page_after(pages, "lined").is_err());
    // Its ink opens like a PDF page's, and only for inserted pages.
    let (book, id) = doc.inserted_ink_page(&b).unwrap();
    assert_eq!(id, b);
    assert!(lock(&book).pages().iter().any(|p| p.id == b));
    let (_, pdf0) = doc.ink_page(0).unwrap();
    assert!(
        doc.inserted_ink_page(&pdf0).is_err(),
        "a PDF page's ink is not inserted"
    );
    doc.delete_inserted_page(&a).unwrap();
    assert_eq!(doc.reading_order().len() as u32, pages + 1);
    let (_, pdf_ink) = doc.ink_page(0).unwrap();
    assert!(
        doc.delete_inserted_page(&pdf_ink).is_err(),
        "a PDF page stays"
    );
}

/// The text of every page of a PDF.
#[cfg(feature = "pdfium")]
fn page_texts(path: &Path) -> Vec<String> {
    let pdf = PdfFile::open(path).unwrap();
    (0..pdf.page_count())
        .map(|p| {
            let lines = pdf.lines(p).unwrap();
            lines
                .iter()
                .map(|l| l.text.as_str())
                .collect::<Vec<_>>()
                .join("\n")
        })
        .collect()
}

/// How many annotations of each subtype a page has (`FPDF_ANNOT_*`: 1 a
/// note, 9 a highlight, 15 ink).
#[cfg(feature = "pdfium")]
fn annots(path: &Path, page: u32) -> BTreeMap<i32, usize> {
    use crate::pdf::engine::{Engine, RawDoc};
    let g = Engine::get().unwrap().lock();
    let doc = RawDoc::open(&g, path, None).unwrap();
    let mut out = BTreeMap::new();
    {
        let page = doc.load_page(&g, page, std::ptr::null_mut()).unwrap();
        // SAFETY: valid page handle; each annotation is closed.
        unsafe {
            for i in 0..g.b.FPDFPage_GetAnnotCount(page.page) {
                let annot = g.b.FPDFPage_GetAnnot(page.page, i);
                *out.entry(g.b.FPDFAnnot_GetSubtype(annot)).or_default() += 1;
                g.b.FPDFPage_CloseAnnot(annot);
            }
        }
    }
    doc.close(&g);
    out
}

/// Whether a page has something dark within 2 points of a place on it.
#[cfg(feature = "pdfium")]
fn dark_at(path: &Path, page: u32, x: f64, y: f64) -> bool {
    let png = PdfFile::open(path)
        .unwrap()
        .render(page, 1.0, None)
        .unwrap();
    let mut reader = png::Decoder::new(std::io::Cursor::new(png))
        .read_info()
        .unwrap();
    let mut buf = vec![0; reader.output_buffer_size().unwrap()];
    let info = reader.next_frame(&mut buf).unwrap();
    let channels = info.line_size / info.width as usize;
    let (cx, cy) = (x.round() as usize, y.round() as usize);
    (cx - 2..=cx + 2).any(|x| {
        (cy - 2..=cy + 2).any(|y| {
            let i = y * info.line_size + x * channels;
            buf[i] < 80 && buf[i + 1] < 80 && buf[i + 2] < 80
        })
    })
}

/// A thick black stroke of 80 points to the right of a place.
#[cfg(feature = "pdfium")]
fn draw_stroke(book: &Arc<Mutex<Notebook>>, page: &PageId, x: f64, y: f64) {
    let nb = lock(book);
    let editor = nb.open_editor(page).unwrap();
    let mut editor = lock(&editor);
    let points: Vec<InkPoint> = (0..17)
        .map(|i| InkPoint::new(x + f64::from(i) * 5.0, y, i * 8).with_pressure(1.0))
        .collect();
    let style = StrokeStyle::for_pen(Tool::Ballpoint, Color::parse("#000000").unwrap(), 6.0);
    editor.add_stroke(style, points).unwrap();
    editor.save().unwrap();
}

#[cfg(feature = "pdfium")]
fn note_on(doc: &Document, page: u32, note: &str) {
    let rect = DocRect {
        x: 72.0,
        y: 100.0,
        width: 200.0,
        height: 14.0,
    };
    doc.add_highlight(
        AnnKind::Highlight,
        Some(page),
        &[rect],
        None,
        "The quoted words".into(),
        "yellow",
        note.into(),
    )
    .unwrap();
}

#[cfg(feature = "pdfium")]
#[test]
fn an_export_takes_the_chosen_pages_in_their_order() {
    if !engine() {
        return;
    }
    let (dir, lib) = library_with(&["text.pdf"]);
    let doc = lib.open_document("text.pdf").unwrap();
    let own = page_texts(&dir.path().join("text.pdf"));
    let inserted = doc.insert_page_after(0, "blank").unwrap();
    let (book, _) = doc.inserted_ink_page(&inserted).unwrap();
    draw_stroke(&book, &inserted, 100.0, 300.0);
    let out = dir.path().join("out.pdf");

    // Every page: the inserted one behind the page it was inserted after.
    let mut options = DocumentExportOptions::default();
    doc.export_pdf_with(&out, &options).unwrap();
    let texts = page_texts(&out);
    assert_eq!(texts.len(), 4);
    assert_eq!(
        (&texts[0], &texts[2], &texts[3]),
        (&own[0], &own[1], &own[2])
    );
    assert_eq!(texts[1], "");
    assert!(dark_at(&out, 1, 140.0, 300.0), "the inserted page's ink");
    // Its own pages are in their places, so the PDF keeps its outline.
    assert!(!PdfFile::open(&out).unwrap().outline().unwrap().is_empty());

    // Some pages, in another order; the inserted page comes with its page.
    options.pages = vec![2, 0];
    doc.export_pdf_with(&out, &options).unwrap();
    assert_eq!(
        page_texts(&out),
        [own[2].clone(), own[0].clone(), String::new()]
    );
    options.inserted_pages = false;
    doc.export_pdf_with(&out, &options).unwrap();
    assert_eq!(page_texts(&out), [own[2].clone(), own[0].clone()]);

    // The plain export leaves inserted pages out, as before.
    doc.export_pdf(&out, true).unwrap();
    assert_eq!(page_texts(&out), own);
    options.pages = vec![3];
    assert!(doc.export_pdf_with(&out, &options).is_err());
}

#[cfg(feature = "pdfium")]
#[test]
fn an_export_leaves_out_highlights_or_ink_and_adds_the_notes() {
    if !engine() {
        return;
    }
    let (dir, lib) = library_with(&["text.pdf"]);
    let doc = lib.open_document("text.pdf").unwrap();
    doc.set_language("en");
    let (book, page) = doc.ink_page(0).unwrap();
    draw_stroke(&book, &page, 100.0, 300.0);
    note_on(&doc, 0, "Look this up");
    note_on(&doc, 2, "Ask about this one");
    let out = dir.path().join("out.pdf");
    let count = |options: &DocumentExportOptions| {
        doc.export_pdf_with(&out, options).unwrap();
        let found = annots(&out, 0);
        let of = |kind: i32| found.get(&kind).copied().unwrap_or(0);
        (of(9), of(1), of(15))
    };
    let mut options = DocumentExportOptions::default();
    assert_eq!(count(&options), (1, 1, 1));
    options.highlights = false;
    assert_eq!(count(&options), (0, 0, 1));
    options.ink = false;
    assert_eq!(count(&options), (0, 0, 0));
    assert_eq!(page_texts(&out).len(), 3);

    // The notes at the end, with or without the highlights themselves.
    options.notes_appendix = true;
    doc.export_pdf_with(&out, &options).unwrap();
    let texts = page_texts(&out);
    assert_eq!(texts.len(), 4);
    let label = doc.page_label(0);
    for words in [
        "Notes",
        "The quoted words",
        "Look this up",
        "Ask about this one",
    ] {
        assert!(texts[3].contains(words), "{words}: {}", texts[3]);
    }
    assert!(texts[3].contains(&format!("Page {label}")), "{}", texts[3]);
    // Only those of the chosen pages; a page without notes adds nothing.
    options.pages = vec![2];
    doc.export_pdf_with(&out, &options).unwrap();
    let texts = page_texts(&out);
    assert_eq!(texts.len(), 2);
    assert!(texts[1].contains("Ask about this one") && !texts[1].contains("Look this up"));
    options.pages = vec![1];
    doc.export_pdf_with(&out, &options).unwrap();
    assert_eq!(page_texts(&out).len(), 1);
}

/// On an upright page and on one with `/Rotate 90`.
#[cfg(feature = "pdfium")]
#[test]
fn an_export_fits_its_margins_or_leaves_them_out() {
    if !engine() {
        return;
    }
    let (dir, lib) = library_with(&["text.pdf"]);
    let doc = lib.open_document("text.pdf").unwrap();
    let original = PdfFile::open(&dir.path().join("text.pdf")).unwrap();
    let margin = 120.0;
    for page in [0, 1] {
        let (book, id) = doc.ink_page(page).unwrap();
        draw_stroke(&book, &id, 620.0, 300.0);
        draw_stroke(&book, &id, 60.0, 400.0);
        doc.set_margin(page, margin).unwrap();
    }
    let out = dir.path().join("out.pdf");
    for page in [0, 1] {
        let (w, h) = doc.page_size(page).unwrap();
        // The page and its margin get the page's width, and stay in the
        // middle of its height.
        let s = w / (w + margin);
        let fitted = |x: f64, y: f64| (x * s, y * s + h * (1.0 - s) / 2.0);
        for flatten in [true, false] {
            let mut options = DocumentExportOptions {
                margins: MarginExport::Fit,
                flatten,
                ..Default::default()
            };
            doc.export_pdf_with(&out, &options).unwrap();
            let pdf = PdfFile::open(&out).unwrap();
            let (ew, eh) = pdf.page_size(page).unwrap();
            assert!((ew - w).abs() < 0.5 && (eh - h).abs() < 0.5, "{ew} x {eh}");
            let before = original.lines(page).unwrap()[0].boxes[0];
            let after = pdf.lines(page).unwrap()[0].boxes[0];
            let (x, y) = fitted(before[0], before[1]);
            assert!(
                (after[0] - x).abs() < 1.0 && (after[1] - y).abs() < 1.0,
                "page {page}, flatten {flatten}: {after:?}, not at {x}, {y}"
            );
            for (x, y) in [(660.0, 300.0), (100.0, 400.0)] {
                let (x, y) = fitted(x, y);
                assert!(
                    dark_at(&out, page, x, y),
                    "page {page}, flatten {flatten}: no ink at {x}, {y}"
                );
            }

            // Left out: the page as it was, with the ink that is on it.
            options.margins = MarginExport::LeaveOut;
            doc.export_pdf_with(&out, &options).unwrap();
            let (ew, eh) = PdfFile::open(&out).unwrap().page_size(page).unwrap();
            assert!((ew - w).abs() < 0.5 && (eh - h).abs() < 0.5, "{ew} x {eh}");
            assert!(dark_at(&out, page, 100.0, 400.0));
            if !flatten {
                assert_eq!(annots(&out, page).get(&15), Some(&1));
            }
        }
    }
}

/// Two pages without text, the second with `/Rotate 90`: what a scan is to
/// the text layer. Visible, they are 300 x 400 and 400 x 300.
#[cfg(feature = "pdfium")]
fn blank_pdf() -> Vec<u8> {
    let page = |rotate: &str| {
        format!("<< /Type /Page /Parent 2 0 R /MediaBox [0 0 300 400] /Resources << >>{rotate} >>")
    };
    let objects = [
        "<< /Type /Catalog /Pages 2 0 R >>".to_owned(),
        "<< /Type /Pages /Kids [3 0 R 4 0 R] /Count 2 >>".to_owned(),
        page(""),
        page(" /Rotate 90"),
    ];
    let mut out = "%PDF-1.4\n".to_owned();
    let mut offsets = Vec::new();
    for (i, body) in objects.iter().enumerate() {
        offsets.push(out.len());
        out.push_str(&format!("{} 0 obj\n{body}\nendobj\n", i + 1));
    }
    let xref = out.len();
    out.push_str("xref\n0 5\n0000000000 65535 f \n");
    for o in offsets {
        out.push_str(&format!("{o:010} 00000 n \n"));
    }
    out.push_str(&format!(
        "trailer\n<< /Size 5 /Root 1 0 R >>\nstartxref\n{xref}\n%%EOF\n"
    ));
    out.into_bytes()
}

/// Stores a word as recognized on a page, in pixels at twice its points.
#[cfg(feature = "pdfium")]
fn recognized(file: &Path, page: u32, size: (f64, f64), word: &str, bbox: [f64; 4]) {
    use crate::recognize::files::{OCR_FORMAT, ocr_path, read_ocr, write_ocr};
    use crate::recognize::{OcrFile, OcrPage, Word};
    let path = ocr_path(file);
    let mut ocr = read_ocr(&path).unwrap().unwrap_or_else(|| OcrFile {
        format: OCR_FORMAT.into(),
        engine: "test".into(),
        engine_version: "1".into(),
        lang: Vec::new(),
        pages: Vec::new(),
    });
    ocr.pages.push(OcrPage {
        page,
        unit: "px".into(),
        width: size.0 * 2.0,
        height: size.1 * 2.0,
        image_hash: String::new(),
        engine: None,
        engine_version: None,
        words: vec![Word {
            text: word.into(),
            alt: Vec::new(),
            conf: 1.0,
            bbox: bbox.map(|v| v * 2.0),
            line: 0,
            strokes: Vec::new(),
        }],
    });
    write_ocr(&path, &ocr).unwrap();
}

#[cfg(feature = "pdfium")]
#[test]
fn a_scanned_page_is_searchable_when_asked() {
    if !engine() {
        return;
    }
    let (dir, lib) = library_with(&["text.pdf"]);
    let scan = dir.path().join("scan.pdf");
    let source = tempfile::tempdir().unwrap();
    std::fs::write(source.path().join("scan.pdf"), blank_pdf()).unwrap();
    lib.import_file(&source.path().join("scan.pdf").to_string_lossy(), "")
        .unwrap();
    let bbox = [60.0, 100.0, 160.0, 120.0];
    recognized(&scan, 0, (300.0, 400.0), "pendulum", bbox);
    recognized(&scan, 1, (400.0, 300.0), "gravity", bbox);
    let doc = lib.open_document("scan.pdf").unwrap();
    assert_eq!(doc.page_size(1).unwrap(), (400.0, 300.0));
    let out = dir.path().join("out.pdf");

    let mut options = DocumentExportOptions::default();
    doc.export_pdf_with(&out, &options).unwrap();
    assert_eq!(page_texts(&out), ["", ""]);
    options.searchable_text = true;
    for flatten in [true, false] {
        options.flatten = flatten;
        doc.export_pdf_with(&out, &options).unwrap();
        let pdf = PdfFile::open(&out).unwrap();
        for (page, word) in [(0, "pendulum"), (1, "gravity")] {
            let lines = pdf.lines(page).unwrap();
            let line = lines.iter().find(|l| l.text.contains(word)).unwrap();
            let (first, last) = (line.boxes[0], line.boxes[line.boxes.len() - 1]);
            let middle = (first[1] + first[3]) / 2.0;
            // The word lies over where it was recognized, and is not seen.
            assert!(
                (first[0] - bbox[0]).abs() < 3.0 && (last[2] - bbox[2]).abs() < 3.0,
                "page {page}: {first:?} to {last:?}"
            );
            assert!(
                middle > bbox[1] && middle < bbox[3],
                "page {page}: {first:?}"
            );
            assert!(!dark_at(&out, page, 110.0, 112.0));
        }
    }
    // Tape over a word, unless the export leaves the ink out.
    let (book, page) = doc.ink_page(0).unwrap();
    {
        let nb = lock(&book);
        let editor = nb.open_editor(&page).unwrap();
        let mut editor = lock(&editor);
        let points: Vec<InkPoint> = (0..17)
            .map(|i| InkPoint::new(70.0 + f64::from(i) * 5.0, 110.0, i * 8))
            .collect();
        let tape = StrokeStyle::for_pen(Tool::Tape, Color::parse("#FFD166").unwrap(), 30.0);
        editor.add_stroke(tape, points).unwrap();
        editor.save().unwrap();
    }
    doc.export_pdf_with(&out, &options).unwrap();
    assert_eq!(page_texts(&out), ["", "gravity"]);
    options.ink = false;
    doc.export_pdf_with(&out, &options).unwrap();
    assert_eq!(page_texts(&out), ["pendulum", "gravity"]);
    // Only the chosen pages.
    options.pages = vec![1];
    doc.export_pdf_with(&out, &options).unwrap();
    assert_eq!(page_texts(&out), ["gravity"]);

    // A page with text of its own keeps just that.
    let (w, h) = {
        let text = lib.open_document("text.pdf").unwrap();
        text.page_size(0).unwrap()
    };
    recognized(&dir.path().join("text.pdf"), 0, (w, h), "pendulum", bbox);
    let text = lib.open_document("text.pdf").unwrap();
    options.pages = Vec::new();
    text.export_pdf_with(&out, &options).unwrap();
    assert_eq!(page_texts(&out), page_texts(&dir.path().join("text.pdf")));
}

/// A PDF whose owner doesn't allow changes is only exported as it is, and an
/// export that fails leaves the engine free for the next call.
#[cfg(feature = "pdfium")]
#[test]
fn a_locked_pdf_keeps_its_pages() {
    if !engine() {
        return;
    }
    let (dir, lib) = library_with(&["locked.pdf"]);
    let doc = lib.open_document("locked.pdf").unwrap();
    let out = dir.path().join("out.pdf");
    let chosen = DocumentExportOptions {
        pages: vec![0],
        ..Default::default()
    };
    assert!(doc.export_pdf_with(&out, &chosen).is_err());
    assert!(!out.exists());
    doc.export_pdf_with(&out, &DocumentExportOptions::default())
        .unwrap();
    assert_eq!(PdfFile::open(&out).unwrap().page_count(), doc.page_count());
}
