// SPDX-License-Identifier: GPL-3.0-or-later
use super::{
    model::{Background, Book, Sheet},
    *,
};
use crate::error::IoContext;

/// Uses exactly the same recognition and resource limits as import_pdf_export.
pub fn pdf_has_recoverable_ink(source: &str) -> Result<bool> {
    let path = Path::new(source);
    let bytes = std::fs::read(path).at(path)?;
    Ok(pdfink::recover(bytes, "").is_some())
}

impl Library {
    /// Raster copies at up to 144 dpi. The source stays untouched. Text,
    /// links, forms, vectors and annotations become pixels in the notebook.
    pub fn import_pdf_notebook(&self, source: &str, parent: &str) -> Result<NotebookImport> {
        let path = Path::new(source);
        let pdf = crate::pdf::PdfFile::open(path)?;
        if !pdf.permissions().copy {
            return Err(Error::InvalidArgument("PDF does not allow copying".into()));
        }
        if pdf.page_count() == 0 {
            return Err(Error::InvalidArgument("no PDF pages available".into()));
        }
        let title = path
            .file_stem()
            .unwrap_or_default()
            .to_string_lossy()
            .into_owned();
        let mut book = Book {
            title,
            ..Default::default()
        };
        // Finish rendering before creating anything. Bound both the decoded page
        // and the accumulated compressed backgrounds on memory-constrained devices.
        let mut budget = 128 * 1024 * 1024usize;
        for page in 0..pdf.page_count() {
            let (width, height) = pdf.page_size(page)?;
            let scale = (4096. / width.max(height)).min(2.);
            let bytes = pdf.render(page, scale, None)?;
            budget = budget
                .checked_sub(bytes.len())
                .ok_or_else(|| Error::InvalidArgument("PDF backgrounds exceed 128 MiB".into()))?;
            book.pages.push(Sheet {
                width,
                height,
                background: Background::Image { bytes },
                ..Default::default()
            });
        }
        let mut result = write::write(self, book, parent, NotebookFormat::PdfExport)?;
        result.format = "pdf-notebook".into();
        Ok(result)
    }
}

#[test]
fn detect_export_without_library() {
    let dir = tempfile::tempdir().unwrap();
    let file = dir.path().join("test.pdf");
    for (content, expected) in [
        ("", false),
        (
            "1 0 0 RG 2 w 1 J 100 100 m 120 140 140 140 160 100 c S",
            true,
        ),
    ] {
        std::fs::write(&file, pdflite::tests_support::build_pdf(&[content], None)).unwrap();
        assert_eq!(
            pdf_has_recoverable_ink(file.to_str().unwrap()).unwrap(),
            expected
        );
    }
    assert_eq!(std::fs::read_dir(dir.path()).unwrap().count(), 1);
}

#[test]
fn convert_each_page() {
    if !crate::pdf::pdf_engine_available() {
        crate::pdf::skip_without_pdfium("PDF conversion");
        return;
    }
    let dir = tempfile::tempdir().unwrap();
    let lib = Library::open(dir.path()).unwrap();
    let source = concat!(
        env!("CARGO_MANIFEST_DIR"),
        "/tests/fixtures/documents/text.pdf"
    );
    let bytes = std::fs::read(source).unwrap();
    let result = lib.import_pdf_notebook(source, "").unwrap();
    assert_eq!((result.pages, result.images), (3, 3));
    assert!(result.issues.is_empty());
    assert_eq!(std::fs::read(source).unwrap(), bytes);
    let id = crate::NotebookId::parse(result.items[0].notebook_id.as_deref().unwrap()).unwrap();
    let book = lib.open_notebook(&id).unwrap();
    for p in book.pages() {
        let page = book.open_page(&p.id).unwrap();
        assert_eq!(page.objects()[0]["locked"], true);
    }
}
