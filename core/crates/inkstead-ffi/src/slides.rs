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

/// Front matter values breaks, h1, h2 and scroll, respectively.
#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum SlideSplit {
    Breaks,
    HeadingOne,
    HeadingTwo,
    Scroll,
}

impl From<SlideSplit> for core::slides::SlideSplit {
    fn from(value: SlideSplit) -> Self {
        match value {
            SlideSplit::Breaks => Self::Breaks,
            SlideSplit::HeadingOne => Self::HeadingOne,
            SlideSplit::HeadingTwo => Self::HeadingTwo,
            SlideSplit::Scroll => Self::Scroll,
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Record)]
pub struct SlideSplitInfo {
    pub selected: SlideSplit,
    pub breaks: u32,
    pub heading_one: u32,
    pub heading_two: u32,
    pub scroll: u32,
}

#[uniffi::export]
pub fn slide_split_info(text: String) -> SlideSplitInfo {
    use core::slides::SlideSplit as S;
    let info = core::slides::slide_split_info(&text);
    SlideSplitInfo {
        selected: match info.selected {
            S::Breaks => SlideSplit::Breaks,
            S::HeadingOne => SlideSplit::HeadingOne,
            S::HeadingTwo => SlideSplit::HeadingTwo,
            S::Scroll => SlideSplit::Scroll,
        },
        breaks: info.breaks,
        heading_one: info.heading_one,
        heading_two: info.heading_two,
        scroll: info.scroll,
    }
}

/// UTF-16 replacement for this snapshot. None preserves unknown or ambiguous YAML.
#[uniffi::export]
pub fn slide_split_patch(text: String, choice: SlideSplit) -> Option<crate::TextEdit> {
    core::slides::slide_split_patch(&text, choice.into())
        .map(|(start, len, text)| crate::TextEdit { start, len, text })
}
