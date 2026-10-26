// SPDX-License-Identifier: GPL-3.0-or-later

//! The Inkstead core: the library on disk, the ink format and the CRDT
//! document model shared by the iPadOS, Android and HarmonyOS apps.
//!
//! A library is a plain folder. Every notebook, page and note is a Yrs
//! document; the readable files (`book.json`, `.inkj`, `.md`) are written
//! from it, and every change is kept in a per-device log under
//! `.inkstead/crdt/`.

pub mod book;
pub mod crdt;
pub mod doc;
pub mod edit;
pub mod error;
pub mod ids;
pub mod ink;
pub mod library;
pub mod order;
pub mod penbox;
pub mod template;
mod util;

pub use book::{BookFile, Direction, Layer, PageEntry};
pub use doc::note::Note;
pub use doc::notebook::{Notebook, PageSummary};
pub use doc::page::Page;
pub use edit::{PageChange, PageEditor, StrokeView};
pub use error::{Error, Result};
pub use ids::{DeviceId, LayerId, NotebookId, ObjectId, PageId, StrokeId};
pub use ink::inkj::InkjFile;
pub use ink::{
    Brush, Color, InkPoint, LineStyle, NewStroke, Orientation, PaperSize, Stroke, StrokeStyle, Tool,
};
pub use library::{Library, LibraryInfo, NotebookKind, NotebookSummary, OpenOptions};
pub use penbox::PenPreset;
pub use template::builtin_templates;

/// Version of this crate.
pub const CORE_VERSION: &str = env!("CARGO_PKG_VERSION");

/// The core version string shown in the apps (Settings, About).
pub fn core_version() -> String {
    CORE_VERSION.to_owned()
}

/// Value written to the `generator` field of `.inkj` files. It names no
/// platform, so all platforms write identical files.
pub fn generator() -> String {
    format!("Inkstead {CORE_VERSION}")
}
