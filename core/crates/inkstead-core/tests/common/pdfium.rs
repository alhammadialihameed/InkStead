// SPDX-License-Identifier: GPL-3.0-or-later

//! PDFium for the integration tests. The core they are linked with is the
//! one the apps get, which never reads `INKSTEAD_PDFIUM`, so they read it
//! and pass the path on, as an app does.

use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use inkstead_core::Library;
use inkstead_core::document::Document;

/// The path in `INKSTEAD_PDFIUM`. The first call passes it to the core, so
/// call this before anything can open a PDF.
pub fn use_test_library() -> Option<&'static PathBuf> {
    static PATH: OnceLock<Option<PathBuf>> = OnceLock::new();
    PATH.get_or_init(|| {
        let path = std::env::var_os("INKSTEAD_PDFIUM").map(PathBuf::from);
        if path.is_some() {
            inkstead_core::pdf::set_pdfium_library_path(path.clone());
        }
        path
    })
    .as_ref()
}

/// Opens a PDF. When that fails, the test fails if `INKSTEAD_PDFIUM` is
/// set. If it isn't, this says that the PDF checks are skipped, and why.
pub fn open_pdf(lib: &Library, path: &str) -> Option<Arc<Document>> {
    let library = use_test_library();
    match (lib.open_document(path), library) {
        (Ok(doc), _) => Some(doc),
        (Err(e), Some(library)) => panic!(
            "INKSTEAD_PDFIUM is {}, but {path} could not be opened: {e}",
            library.display()
        ),
        (Err(e), None) => {
            eprintln!(
                "SKIPPED: the PDF checks. INKSTEAD_PDFIUM isn't set and {path} could not be \
                 opened: {e}. Run core/scripts/fetch-pdfium.sh and set it to the library."
            );
            None
        }
    }
}
