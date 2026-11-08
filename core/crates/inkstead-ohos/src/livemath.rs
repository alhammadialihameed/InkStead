// SPDX-License-Identifier: GPL-3.0-or-later

//! Live math on the page (AUD-21), the same calls as the UniFFI bindings:
//! the page menu's switch and the answers of an open page.

// The calls are made only from ArkTS.
#![cfg_attr(test, allow(dead_code))]

use inkstead_core::math::live;
use napi_derive_ohos::napi;
use napi_ohos::Result;

use crate::ink::{InkNotebook, InkPage, invalid, lock, page_id};
use crate::math::MathSettings;
use crate::to_js_error;

/// A part of a line: where to draw a highlight.
#[napi(object)]
pub struct LiveMathSpan {
    /// `[x0, y0, x1, y1]` in pt.
    pub bbox: Vec<f64>,
    pub strokes: Vec<String>,
}

/// One math line of the page.
#[napi(object)]
pub struct LiveMathLine {
    pub line: u32,
    pub text: String,
    pub bbox: Vec<f64>,
    pub strokes: Vec<String>,
    pub name: Option<String>,
    pub name_span: Option<LiveMathSpan>,
    pub shows_answer: bool,
    /// `ok`, `missing`, `loop`, `undefined` or `syntax`.
    pub status: String,
    pub value: Option<f64>,
    pub answer: String,
    /// `[x, y]` in pt.
    pub answer_at: Vec<f64>,
    pub missing: Vec<String>,
    pub loop_lines: Vec<u32>,
    pub duplicates: Vec<u32>,
    pub active: bool,
    pub uses: Vec<String>,
    pub latex: String,
    pub filled: String,
    pub detail: String,
}

#[napi(object)]
pub struct LiveMathVariable {
    pub name: String,
    pub line: u32,
    pub value: Option<f64>,
}

#[napi(object)]
pub struct LiveMathPage {
    pub on: bool,
    pub lines: Vec<LiveMathLine>,
    pub variables: Vec<LiveMathVariable>,
    pub changed: Vec<String>,
    pub updated: Vec<u32>,
}

fn idx(v: Vec<usize>) -> Vec<u32> {
    v.into_iter().map(|i| i as u32).collect()
}

fn line_of(l: live::LiveLine) -> LiveMathLine {
    LiveMathLine {
        line: l.line as u32,
        text: l.text,
        bbox: l.bbox.to_vec(),
        strokes: l.strokes,
        name: l.name,
        name_span: l.name_span.map(|s| LiveMathSpan {
            bbox: s.bbox.to_vec(),
            strokes: s.strokes,
        }),
        shows_answer: l.shows_answer,
        status: l.status.code().to_owned(),
        value: l.value,
        answer: l.answer,
        answer_at: l.answer_at.to_vec(),
        missing: l.missing,
        loop_lines: idx(l.loop_lines),
        duplicates: idx(l.duplicates),
        active: l.active,
        uses: l.uses,
        latex: l.latex,
        filled: l.filled,
        detail: l.detail,
    }
}

fn page_of(u: live::LiveUpdate) -> LiveMathPage {
    LiveMathPage {
        on: u.on,
        lines: u.page.lines.into_iter().map(line_of).collect(),
        variables: u
            .page
            .variables
            .into_iter()
            .map(|v| LiveMathVariable {
                name: v.name,
                line: v.line as u32,
                value: v.value,
            })
            .collect(),
        changed: u.change.changed,
        updated: idx(u.change.updated),
    }
}

#[napi]
impl InkNotebook {
    /// `off`, `page` or `notebook`.
    #[napi]
    pub fn live_math_mode(&self, page_id: String) -> Result<String> {
        let id = self::page_id(&page_id)?;
        Ok(lock(&self.inner).live_math_mode(&id).as_str().to_owned())
    }

    #[napi]
    pub fn set_live_math_mode(&self, page_id: String, mode: String) -> Result<()> {
        let id = self::page_id(&page_id)?;
        let mode = live::LiveMathMode::parse(&mode)
            .ok_or_else(|| invalid(format!("unknown live math mode {mode}")))?;
        lock(&self.inner)
            .set_live_math_mode(&id, mode)
            .map_err(to_js_error)
    }
}

#[napi]
impl InkPage {
    /// Reads the page's live math, after recognition, a correction or a
    /// change of the switch.
    #[napi]
    pub fn live_math(&self, settings: MathSettings) -> Result<LiveMathPage> {
        let lines = match &self.notebook {
            Some(book) => {
                let (on, dir) = {
                    let book = lock(book);
                    (book.live_math_on(&self.id), book.dir())
                };
                if on {
                    live::read_page_lines(&dir, &self.id).map_err(to_js_error)?
                } else {
                    None
                }
            }
            None => None,
        };
        let update = lock(&self.editor)
            .live_math(lines.as_deref(), &settings.core())
            .map_err(to_js_error)?;
        Ok(page_of(update))
    }
}
