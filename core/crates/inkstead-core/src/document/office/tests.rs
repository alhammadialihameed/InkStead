// SPDX-License-Identifier: GPL-3.0-or-later

//! Office import tests with the files in `tests/fixtures/office/` (made by
//! `make_fixtures.py` there, and by macOS `textutil`).

use std::path::Path;

use super::*;

fn read(name: &str) -> Result<OfficeText> {
    let path = Path::new(env!("CARGO_MANIFEST_DIR"))
        .join("tests/fixtures/office")
        .join(name);
    read_office(&std::fs::read(path).unwrap())
}

fn kinds(text: &OfficeText) -> Vec<(BlockKind, &str)> {
    text.blocks
        .iter()
        .map(|b| (b.kind, b.text.as_str()))
        .collect()
}

fn message(r: Result<OfficeText>) -> String {
    r.unwrap_err().to_string()
}

#[test]
fn word_document_with_styles() {
    let doc = read("word.docx").unwrap();
    assert_eq!(doc.title.as_deref(), Some("Field trip"));
    assert_eq!(
        kinds(&doc),
        vec![
            // Style ids are localized; the names are not.
            (BlockKind::Heading(1), "Field trip plan"),
            // Deleted text and the field code are left out, the field
            // result is kept.
            (BlockKind::Paragraph, "We visit the river on Friday.1"),
            // Inherited from "heading 1" through basedOn.
            (BlockKind::Heading(1), "What to bring"),
            (BlockKind::ListItem, "Boots"),
            (BlockKind::ListItem, "Lunch"),
            (BlockKind::Quote, "Small steps every day."),
            (BlockKind::Cells, "Time\tPlace"),
            (BlockKind::Cells, "09:00\tSchool gate (north side)"),
            // The text box once, not again from its fallback copy.
            (BlockKind::Paragraph, "Boxed note"),
            (BlockKind::Paragraph, "الخلية هي أصغر وحدة في الحياة"),
            (BlockKind::Paragraph, "Café für Grüße"),
        ]
    );
}

#[test]
fn word_document_from_textutil() {
    let doc = read("word-textutil.docx").unwrap();
    let blocks = kinds(&doc);
    // Bold, large paragraphs stand for headings when there are no styles.
    assert_eq!(blocks[0], (BlockKind::Heading(1), "Field trip plan"));
    assert!(blocks.contains(&(BlockKind::Paragraph, "We visit the river on Friday.")));
    assert!(
        blocks
            .iter()
            .any(|(k, t)| matches!(k, BlockKind::Heading(_)) && *t == "What to bring")
    );
    assert!(blocks.iter().any(|(_, t)| t.contains("Boots")));
    // textutil writes the table's cells as plain paragraphs.
    assert!(blocks.contains(&(BlockKind::Paragraph, "School gate")));
    assert!(blocks.iter().any(|(_, t)| t.contains("Café für Grüße")));
}

#[test]
fn word_97_document() {
    let doc = read("word-textutil.doc").unwrap();
    let blocks = kinds(&doc);
    assert!(
        blocks.contains(&(BlockKind::Paragraph, "Field trip plan")),
        "{blocks:?}"
    );
    assert!(blocks.contains(&(BlockKind::Paragraph, "We visit the river on Friday.")));
    assert!(blocks.iter().any(|(_, t)| t.contains("Boots")));
    assert!(
        blocks.iter().any(|(_, t)| t.contains("Café für Grüße")),
        "{blocks:?}"
    );
    assert!(
        blocks
            .iter()
            .any(|(k, t)| *k == BlockKind::Cells && t.contains("School gate")),
        "{blocks:?}"
    );
}

#[test]
fn workbook_sheets_in_order() {
    let book = read("sheets.xlsx").unwrap();
    assert_eq!(
        kinds(&book),
        vec![
            (BlockKind::Heading(1), "Budget"),
            (BlockKind::Cells, "Item\tPrice\tBought"),
            // Rich text runs joined; a custom date format.
            (BlockKind::Cells, "Apples\t2.5\t2023-03-15"),
            // The phonetic guide is left out; a built-in date with a time.
            (BlockKind::Cells, "漢字\t\t2023-03-16 12:00"),
            (BlockKind::Cells, "Share\t25%\tTRUE"),
            (BlockKind::Cells, "Total\t5\t"),
            // The hidden sheet is skipped.
            (BlockKind::PageBreak, ""),
            (BlockKind::Heading(1), "Notes"),
            (BlockKind::Cells, "Remember the receipts"),
        ]
    );
}

#[test]
fn excel_97_workbook() {
    let book = read("sheets.xls").unwrap();
    assert_eq!(
        kinds(&book),
        vec![
            (BlockKind::Heading(1), "Budget"),
            (BlockKind::Cells, "Item\tPrice\tBought"),
            // A 16-bit shared string; a date from the FORMAT record.
            (BlockKind::Cells, "Émile\t2.5\t2023-03-15"),
            // A shared string continued in a CONTINUE record.
            (BlockKind::Cells, "Bananas from the island\t3\t"),
            (BlockKind::Cells, "\t7\t12.34"),
            // A string formula, a number formula and a boolean.
            (BlockKind::Cells, "Total\t5\tTRUE"),
            (BlockKind::Cells, "Note\t\t"),
        ]
    );
}

#[test]
fn presentation_slides() {
    let deck = read("slides.pptx").unwrap();
    assert_eq!(deck.title, None);
    assert_eq!(
        kinds(&deck),
        vec![
            (BlockKind::Meta, "1 / 3"),
            (BlockKind::Heading(1), "Quarterly review"),
            (BlockKind::ListItem, "Sales up"),
            (BlockKind::ListItem, "Costs down"),
            (BlockKind::Paragraph, "Grouped remark"),
            (BlockKind::Cells, "Region\tGrowth"),
            (BlockKind::Cells, "North\t12%"),
            (BlockKind::Quote, "Mention the new office."),
            // Slide 2 is hidden.
            (BlockKind::PageBreak, ""),
            (BlockKind::Meta, "3 / 3"),
            (BlockKind::Heading(1), "Next steps"),
            (BlockKind::Heading(2), "Hire two people"),
        ]
    );
}

#[test]
fn powerpoint_97_slides() {
    let deck = read("slides.ppt").unwrap();
    assert_eq!(
        kinds(&deck),
        vec![
            (BlockKind::Meta, "1 / 2"),
            (BlockKind::Heading(1), "Quarterly review"),
            (BlockKind::ListItem, "Sales up"),
            (BlockKind::ListItem, "Costs down"),
            (BlockKind::Paragraph, "Footnote box: Ünïcødé"),
            (BlockKind::PageBreak, ""),
            (BlockKind::Meta, "2 / 2"),
            (BlockKind::Heading(1), "Next steps"),
            (BlockKind::Heading(2), "Hire two people"),
        ]
    );
}

#[test]
fn files_that_cannot_be_converted() {
    assert!(message(read("password.docx")).contains(PASSWORD_PROTECTED));
    assert!(message(read("open-document.odt")).contains(NOT_SUPPORTED));
    assert!(message(read("not-office.docx")).contains(DAMAGED));
    // A zip that is not a package at all.
    let mut zip = zip::ZipWriter::new(std::io::Cursor::new(Vec::new()));
    zip.start_file("a.txt", zip::write::SimpleFileOptions::default())
        .unwrap();
    let bytes = zip.finish().unwrap().into_inner();
    assert!(
        read_office(&bytes)
            .unwrap_err()
            .to_string()
            .contains(NOT_SUPPORTED)
    );
    // A Word file without any text.
    let empty = read_office(&docx_with_body("<w:p/>"));
    assert!(message(empty).contains(NO_TEXT));
    // Cut short: the zip directory is missing.
    let whole = std::fs::read(
        Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/fixtures/office/word.docx"),
    )
    .unwrap();
    assert!(message(read_office(&whole[..whole.len() / 2])).contains(DAMAGED));
    let cfb = std::fs::read(
        Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/fixtures/office/sheets.xls"),
    )
    .unwrap();
    assert!(read_office(&cfb[..700]).is_err());
}

fn docx_with_body(body: &str) -> Vec<u8> {
    use std::io::Write as _;
    let mut zip = zip::ZipWriter::new(std::io::Cursor::new(Vec::new()));
    let opts = zip::write::SimpleFileOptions::default();
    zip.start_file("word/document.xml", opts).unwrap();
    write!(
        zip,
        r#"<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body>{body}</w:body></w:document>"#
    )
    .unwrap();
    zip.finish().unwrap().into_inner()
}

#[test]
fn numbers_and_dates_as_text() {
    assert_eq!(number_text(3.0), "3");
    assert_eq!(number_text(-0.5), "-0.5");
    assert_eq!(number_text(1.0 / 3.0), "0.3333333333");
    assert_eq!(number_text(1234.5678), "1234.5678");
    assert_eq!(date_text(1.0, false), "1900-01-01");
    assert_eq!(date_text(61.0, false), "1900-03-01");
    assert_eq!(date_text(0.0, true), "1904-01-01");
    assert_eq!(date_text(0.75, false), "18:00");
    assert!(is_date_format("dd/mm/yyyy"));
    assert!(is_date_format("[h]:mm"));
    assert!(is_date_format("[$-409]mmm d"));
    assert!(!is_date_format("0.00"));
    assert!(!is_date_format("[Red]0.00"));
    assert!(!is_date_format("\"days\" 0"));
    assert!(!is_date_format("General"));
}

#[test]
fn format_from_name() {
    assert_eq!(OfficeFormat::of_name("Plan.DOCX"), Some(OfficeFormat::Docx));
    assert_eq!(OfficeFormat::of_name("a.b.xlsm"), Some(OfficeFormat::Xlsx));
    assert_eq!(OfficeFormat::of_name("deck.pps"), Some(OfficeFormat::Ppt));
    assert_eq!(OfficeFormat::of_name("notes.odt"), None);
    assert_eq!(OfficeFormat::of_name("docx"), None);
}
