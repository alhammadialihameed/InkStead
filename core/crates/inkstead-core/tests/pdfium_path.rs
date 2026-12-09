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
                // The core really looked, in this platform's usual places.
                assert!(e.contains(platform_library_name()), "{e}");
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

/// Set for the processes [`a_real_library_in_the_variable_is_not_loaded`]
/// starts: whether the app sets the path, or only the variable names it.
const MODE: &str = "INKSTEAD_PDFIUM_TEST_MODE";

/// The variable names the real library, and the app sets no path: the core
/// still doesn't load it. A library that doesn't exist (as above) can't show
/// that, because it would fail either way.
///
/// The control runs first, in a process of its own: the same file, set by
/// the app, opens the PDF. Without it, a broken library in the variable would
/// make this pass too.
#[test]
fn a_real_library_in_the_variable_is_not_loaded() {
    if let Some(mode) = std::env::var_os(MODE) {
        let real = PathBuf::from(std::env::var_os("INKSTEAD_PDFIUM").unwrap());
        let dir = tempfile::tempdir().unwrap();
        let lib = Library::open(dir.path().join("Library")).unwrap();
        let pdf = Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/fixtures/documents/text.pdf");
        lib.import_file(pdf.to_str().unwrap(), "").unwrap();
        if mode == "app" {
            set_pdfium_library_path(Some(real.clone()));
            if let Err(e) = lib.open_document("text.pdf") {
                panic!(
                    "the control: {} set by the app doesn't open the PDF: {e}",
                    real.display()
                );
            }
            return;
        }
        match lib.open_document("text.pdf") {
            Err(e) => {
                let e = e.to_string();
                assert!(e.contains("PDFium) could not be loaded"), "{e}");
                assert!(!e.contains(real.to_str().unwrap()), "{e}");
                // It tried this platform's usual places instead, and only those.
                assert!(e.contains(platform_library_name()), "{e}");
            }
            // The control loaded this file, so if this one opens, PDFium came
            // from somewhere this process can't tell apart from the variable.
            Ok(_) => eprintln!(
                "SKIPPED (doesn't count): that a real library in INKSTEAD_PDFIUM isn't loaded. \
                 This computer has its own PDFium in a place the core looks in, so run it where \
                 there isn't one."
            ),
        }
        return;
    }
    let Some(real) = std::env::var_os("INKSTEAD_PDFIUM") else {
        eprintln!(
            "SKIPPED (doesn't count): that a real library in INKSTEAD_PDFIUM isn't loaded. \
             INKSTEAD_PDFIUM isn't set."
        );
        return;
    };
    assert!(
        Path::new(&real).is_file(),
        "INKSTEAD_PDFIUM must name the real library: {real:?}"
    );
    for mode in ["app", "variable"] {
        let dir = tempfile::tempdir().unwrap();
        let mut test = Command::new(std::env::current_exe().unwrap());
        test.args([
            "a_real_library_in_the_variable_is_not_loaded",
            "--exact",
            "--nocapture",
        ])
        .env(MODE, mode)
        .env("INKSTEAD_PDFIUM", &real)
        // A library by name can be found next to where it runs, or through
        // these, which a test run may set for PDFium's own folder.
        .current_dir(dir.path());
        for search in [
            "LD_LIBRARY_PATH",
            "DYLD_LIBRARY_PATH",
            "DYLD_FALLBACK_LIBRARY_PATH",
        ] {
            test.env_remove(search);
        }
        assert!(test.status().unwrap().success(), "{mode}");
    }
}

/// The name the core loads PDFium by on this platform, when no path is set.
fn platform_library_name() -> &'static str {
    if cfg!(target_os = "windows") {
        "pdfium.dll"
    } else if cfg!(target_vendor = "apple") {
        "libpdfium.dylib"
    } else {
        "libpdfium.so"
    }
}
