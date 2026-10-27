// SPDX-License-Identifier: GPL-3.0-or-later

//! Slides from a note (M6), the same API as the UniFFI bindings.

use inkstead_core as core;
use napi_derive_ohos::napi;
use napi_ohos::Result;

use crate::{InkLibrary, to_js_error};

#[napi(object)]
pub struct Slide {
    pub start: u32,
    pub end: u32,
    pub html: String,
    pub notes: String,
}

#[napi(object)]
pub struct SlideDeck {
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

#[napi]
impl InkLibrary {
    #[napi]
    pub fn slides(&self, note_path: String, text: String) -> Result<SlideDeck> {
        self.with(|lib| {
            lib.slides(&note_path, &text)
                .map(Into::into)
                .map_err(to_js_error)
        })
    }
}
