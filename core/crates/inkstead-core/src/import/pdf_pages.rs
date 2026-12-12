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
        self.track_import("notebook", || {
            let result = self.convert_pdf_pages(source, parent)?;
            self.seal_strays()?;
            self.notebook_counts(&result)?;
            Ok(result)
        })
    }

    fn convert_pdf_pages(&self, source: &str, parent: &str) -> Result<NotebookImport> {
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
    let bytes = include_bytes!("../../tests/fixtures/documents/text.pdf");
    let file = dir.path().join("Original.pdf");
    std::fs::write(&file, bytes).unwrap();
    let lib = Library::open(dir.path()).unwrap();
    let source = file.to_str().unwrap();
    let result = lib.import_pdf_notebook(source, "").unwrap();
    assert_eq!((result.pages, result.images), (3, 3));
    assert!(result.issues.is_empty());
    assert_eq!(std::fs::read(source).unwrap(), bytes.as_slice());
    let id = crate::NotebookId::parse(result.items[0].notebook_id.as_deref().unwrap()).unwrap();
    let book = lib.open_notebook(&id).unwrap();
    for p in book.pages() {
        let page = book.open_page(&p.id).unwrap();
        assert_eq!(page.objects()[0]["locked"], true);
    }
    drop(book);
    let runs = lib.list_import_runs(0, 10).unwrap();
    assert_eq!(runs.len(), 1);
    let run = &runs[0];
    assert_eq!(run.source, "pdf-notebook");
    assert_eq!((run.notebooks, run.files), (1, 0));
    let report = lib.import_run_report(&run.id).unwrap();
    assert_eq!((report.counts.pages, report.counts.images), (3, 3));
    assert_eq!(lib.undo_import(&run.id).unwrap().moved, 1);
    let trash = lib.list_trash().unwrap();
    assert_eq!(trash.len(), 1);
    assert_eq!(trash[0].kind, crate::tree::ItemKind::Notebook);
    assert!(!dir.path().join(&result.items[0].path).exists());
    assert_eq!(std::fs::read(source).unwrap(), bytes.as_slice());
}
