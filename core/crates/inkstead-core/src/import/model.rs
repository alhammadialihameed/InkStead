// SPDX-License-Identifier: GPL-3.0-or-later

//! What a reader makes of a notebook from another app, before it is
//! written into the library. Coordinates are pt from the top left of the
//! page, y down, the same space as `.inkj`.

use std::collections::BTreeMap;

use crate::ink::Tool;

/// A whole notebook as read from the file.
#[derive(Clone, Debug, Default)]
pub struct Book {
    pub title: String,
    pub pages: Vec<Sheet>,
    /// Background documents by the reader's key, with their bytes.
    pub pdfs: BTreeMap<String, Vec<u8>>,
    /// What the reader could not take over.
    pub issues: Issues,
}

/// One page.
#[derive(Clone, Debug, Default)]
pub struct Sheet {
    pub width: f64,
    pub height: f64,
    pub background: Background,
    pub strokes: Vec<Line>,
    pub images: Vec<Picture>,
    pub texts: Vec<TextBox>,
}

#[derive(Clone, Debug, PartialEq)]
pub enum Background {
    /// Paper with an Inkstead template name (`blank`, `lined`, `dotted`,
    /// `grid`).
    Template(&'static str),
    /// Page `page` (from 0) of the document `key` in [`Book::pdfs`].
    Pdf { key: String, page: u32 },
    /// A picture that fills the page, such as a scanned page.
    Image { bytes: Vec<u8> },
}

impl Default for Background {
    fn default() -> Self {
        Background::Template("blank")
    }
}

/// One stroke.
#[derive(Clone, Debug)]
pub struct Line {
    pub tool: Tool,
    /// sRGB, 0 to 255 each.
    pub rgba: [u8; 4],
    /// Base width in pt.
    pub width: f64,
    pub points: Vec<Dot>,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Dot {
    pub x: f64,
    pub y: f64,
    /// 0 to 1, when the source has it.
    pub pressure: Option<f64>,
}

impl Dot {
    pub fn new(x: f64, y: f64) -> Self {
        Dot {
            x,
            y,
            pressure: None,
        }
    }
}

/// An image placed on the page.
#[derive(Clone, Debug)]
pub struct Picture {
    pub bytes: Vec<u8>,
    pub x: f64,
    pub y: f64,
    pub w: f64,
    pub h: f64,
    /// Degrees, clockwise.
    pub rot: f64,
}

/// A typed text box.
#[derive(Clone, Debug)]
pub struct TextBox {
    pub text: String,
    pub x: f64,
    pub y: f64,
    pub w: f64,
    /// pt, when known.
    pub size: Option<f64>,
    pub rgba: Option<[u8; 4]>,
}

/// Counts of what was left out, keyed by a stable code the apps turn into
/// words (see [`crate::import::ImportIssue`]), with the pages (from 1)
/// where it happened.
#[derive(Clone, Debug, Default)]
pub struct Issues(pub BTreeMap<&'static str, (u32, Vec<u32>)>);

impl Issues {
    /// Records one occurrence of `code` on `page` (from 1; 0 for the
    /// notebook as a whole).
    pub fn add(&mut self, code: &'static str, page: u32) {
        let e = self.0.entry(code).or_default();
        e.0 += 1;
        if page > 0 && !e.1.contains(&page) {
            e.1.push(page);
        }
    }
}
