// SPDX-License-Identifier: GPL-3.0-or-later

//! Slides from a note (M6): split on `---` lines, speaker notes taken out.

use inkstead_core as core;

use crate::{InkLibrary, InksteadError};

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct Slide {
    /// UTF-16 range of the slide's source.
    pub start: u32,
    pub end: u32,
    /// The slide's reading view (HTML fragment).
    pub html: String,
    pub notes: String,
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct SlideDeck {
    /// `16:9`, `4:3`, ...
    pub aspect: String,
    pub theme: String,
    pub rtl: bool,
    pub slides: Vec<Slide>,
}

impl From<core::slides::SlideDeck> for SlideDeck {
    fn from(d: core::slides::SlideDeck) -> Self {
        SlideDeck {
            aspect: d.aspect,
            theme: d.theme,
            rtl: d.rtl,
            slides: d
                .slides
                .into_iter()
                .map(|s| Slide {
                    start: s.start,
                    end: s.end,
                    html: s.html,
                    notes: s.notes,
                })
                .collect(),
        }
    }
}

#[uniffi::export]
impl InkLibrary {
    /// The slides of a note's text (the editor's current text).
    pub fn slides(&self, note_path: String, text: String) -> Result<SlideDeck, InksteadError> {
        self.with(|lib| Ok(lib.slides(&note_path, &text)?.into()))
    }
}
