// SPDX-License-Identifier: GPL-3.0-or-later
mod tags;
pub use tags::*;

#[cfg(test)]
fn library() -> (tempfile::TempDir, std::sync::Arc<crate::InkLibrary>) {
    let dir = tempfile::tempdir().unwrap();
    let lib = crate::open_library(dir.path().to_string_lossy().into_owned()).unwrap();
    (dir, lib)
}
mod annotated;
mod board;
mod pdf_pages;
pub use pdf_pages::*;
mod reading;
pub use reading::*;
mod overview;
pub use overview::*;
mod marks;
pub use marks::*;
