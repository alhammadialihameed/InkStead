// SPDX-License-Identifier: GPL-3.0-or-later

//! Where the core the apps get looks for PDFium. An integration test,
//! because only the core's own unit tests read `INKSTEAD_PDFIUM`.

#![cfg(feature = "pdfium")]

use std::path::{Path, PathBuf};
use std::process::Command;

use inkstead_core::Library;
use inkstead_core::pdf::set_pdfium_library_path;

/// Set for the process [`the_core_for_apps`] runs in: the folder for its
/// files.
const DIR: &str = "INKSTEAD_PDFIUM_TEST_DIR";
/// Set for it too, when there is one: the real library.
const REAL: &str = "INKSTEAD_PDFIUM_TEST_REAL";

/// PDFium is loaded once per process, so this runs in one of its own, where
/// the variable names a library that isn't there.
#[test]
fn only_the_path_an_app_sets_is_used() {
    if let Some(dir) = std::env::var_os(DIR) {
        the_core_for_apps(Path::new(&dir));
        return;
    }
    let dir = tempfile::tempdir().unwrap();
    let mut test = Command::new(std::env::current_exe().unwrap());
    test.args([
        "only_the_path_an_app_sets_is_used",
        "--exact",
        "--nocapture",
    ])
    .env(DIR, dir.path())
    .env("INKSTEAD_PDFIUM", dir.path().join("from-the-variable"));
    if let Some(real) = std::env::var_os("INKSTEAD_PDFIUM") {
        test.env(REAL, real);
    }
    assert!(test.status().unwrap().success());
}

fn the_core_for_apps(dir: &Path) {
    let lib = Library::open(dir.join("Library")).unwrap();
    let pdf = Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/fixtures/documents/text.pdf");
    let set = dir.join("from-the-app");
    set_pdfium_library_path(Some(set.clone()));
    lib.import_file(pdf.to_str().unwrap(), "").unwrap();
    let error = || lib.open_document("text.pdf").err().map(|e| e.to_string());

    // A path that can't be loaded: an error that names it, and nothing else
    // was tried.
    let e = error().expect("only the set path is tried");
    assert!(e.contains(set.to_str().unwrap()), "{e}");
    for other in ["from-the-variable", "PDFium.framework", "libpdfium"] {
        assert!(!e.contains(other), "{other}: {e}");
    }

    // The real library, set by the app, next to the variable.
    if let Some(real) = std::env::var_os(REAL) {
        set_pdfium_library_path(Some(PathBuf::from(&real)));
        assert_eq!(error(), None, "{real:?}");
        // Once loaded it stays, and is never loaded from elsewhere.
        set_pdfium_library_path(Some(set));
        assert_eq!(error(), None);
    } else {
        eprintln!("SKIPPED: loading PDFium from a set path. INKSTEAD_PDFIUM isn't set.");
    }
}

/// Without a path, the variable isn't one of the places the core looks in.
#[test]
fn the_variable_is_not_read() {
    if let Some(dir) = std::env::var_os(DIR) {
        let lib = Library::open(Path::new(&dir).join("Library")).unwrap();
        let pdf = Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/fixtures/documents/text.pdf");
        lib.import_file(pdf.to_str().unwrap(), "").unwrap();
        match lib.open_document("text.pdf") {
            Err(e) => {
                let e = e.to_string();
                assert!(e.contains("PDFium) could not be loaded"), "{e}");
                assert!(!e.contains("from-the-variable"), "{e}");
            }
            // The variable names no library, so this one came from elsewhere.
            Ok(_) => eprintln!(
                "SKIPPED: that INKSTEAD_PDFIUM isn't read. This computer has its own PDFium, so \
                 there is no error that lists the places."
            ),
        }
        return;
    }
    let dir = tempfile::tempdir().unwrap();
    let status = Command::new(std::env::current_exe().unwrap())
        .args(["the_variable_is_not_read", "--exact", "--nocapture"])
        .env(DIR, dir.path())
        .env("INKSTEAD_PDFIUM", dir.path().join("from-the-variable"))
        .status()
        .unwrap();
    assert!(status.success());
}
