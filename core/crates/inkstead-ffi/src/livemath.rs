// SPDX-License-Identifier: GPL-3.0-or-later

//! Live math on the page (AUD-21): the page menu's switch and the answers
//! of an open page. The core reads the page's recognized lines; the apps
//! draw the answers, the highlights, the flash and the toast.

use inkstead_core::math::live;

use crate::InksteadError;
use crate::ink::{InkNotebook, InkPage, invalid, lock, page_id};
use crate::math::MathSettings;

/// A part of a line: where to draw a highlight.
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct LiveMathSpan {
    /// `[x0, y0, x1, y1]` in pt.
    pub bbox: Vec<f64>,
    pub strokes: Vec<String>,
}

impl From<live::Span> for LiveMathSpan {
    fn from(s: live::Span) -> Self {
        LiveMathSpan {
            bbox: s.bbox.to_vec(),
            strokes: s.strokes,
        }
    }
}

/// One math line of the page.
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct LiveMathLine {
    /// Index among the page's recognized lines.
    pub line: u32,
    pub text: String,
    /// `[x0, y0, x1, y1]` in pt.
    pub bbox: Vec<f64>,
    pub strokes: Vec<String>,
    /// The variable it declares.
    pub name: Option<String>,
    /// Where that name is written, for the accent-tint highlight.
    pub name_span: Option<LiveMathSpan>,
    /// Ends in `=`: the answer is written after it.
    pub shows_answer: bool,
    /// `ok`, `missing` ("?"), `loop` ("Loop"), `undefined` or `syntax`
    /// ("?").
    pub status: String,
    pub value: Option<f64>,
    /// What to write after the `=`; empty for a declaration that worked.
    pub answer: String,
    /// Where the answer starts, `[x, y]` in pt; the line's height is its
    /// height.
    pub answer_at: Vec<f64>,
    /// Names the page does not declare ("w isn't on this page").
    pub missing: Vec<String>,
    /// Lines that depend on each other, for "Loop".
    pub loop_lines: Vec<u32>,
    /// Other lines declaring the same name; mark both.
    pub duplicates: Vec<u32>,
    /// False for a declaration a lower one replaces.
    pub active: bool,
    /// Names used, for the answer card.
    pub uses: Vec<String>,
    /// The line as LaTeX, for the answer card.
    pub latex: String,
    /// The line with the values filled in, for the answer card.
    pub filled: String,
    /// Why it cannot be read (English), for `syntax`.
    pub detail: String,
}

fn idx(v: Vec<usize>) -> Vec<u32> {
    v.into_iter().map(|i| i as u32).collect()
}

impl From<live::LiveLine> for LiveMathLine {
    fn from(l: live::LiveLine) -> Self {
        LiveMathLine {
            line: l.line as u32,
            text: l.text,
            bbox: l.bbox.to_vec(),
            strokes: l.strokes,
            name: l.name,
            name_span: l.name_span.map(Into::into),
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
}

#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct LiveMathVariable {
    pub name: String,
    pub line: u32,
    pub value: Option<f64>,
}

/// A reading of a page's live math.
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct LiveMathPage {
    /// Live math is on for the page.
    pub on: bool,
    pub lines: Vec<LiveMathLine>,
    pub variables: Vec<LiveMathVariable>,
    /// Names whose value was written anew since the last reading
    /// ("p changed").
    pub changed: Vec<String>,
    /// Lines whose answer changed with them ("3 answers updated"); flash
    /// these and the changed names once.
    pub updated: Vec<u32>,
}

impl From<live::LiveUpdate> for LiveMathPage {
    fn from(u: live::LiveUpdate) -> Self {
        LiveMathPage {
            on: u.on,
            lines: u.page.lines.into_iter().map(Into::into).collect(),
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
}

fn mode(s: &str) -> Result<live::LiveMathMode, InksteadError> {
    live::LiveMathMode::parse(s).ok_or_else(|| invalid(format!("unknown live math mode {s}")))
}

#[uniffi::export]
impl InkNotebook {
    /// The page menu's "Live math" switch for a page: `off`, `page` or
    /// `notebook`.
    pub fn live_math_mode(&self, page_id: String) -> Result<String, InksteadError> {
        let id = self::page_id(&page_id)?;
        Ok(lock(&self.inner).live_math_mode(&id).as_str().to_owned())
    }

    /// Sets the switch from a page's menu: `page` turns it on for this
    /// page, `notebook` for every page without its own value, `off` turns
    /// off what is on.
    pub fn set_live_math_mode(&self, page_id: String, mode: String) -> Result<(), InksteadError> {
        let id = self::page_id(&page_id)?;
        let mode = self::mode(&mode)?;
        Ok(lock(&self.inner).set_live_math_mode(&id, mode)?)
    }
}

#[uniffi::export]
impl InkPage {
    /// Reads the page's live math: call after the page was recognized,
    /// after a correction and when the switch changed. Answers are never
    /// strokes; they also go into the page's SVG export. Compare
    /// `changed` and `updated` with the previous call for the toast.
    pub fn live_math(&self, settings: MathSettings) -> Result<LiveMathPage, InksteadError> {
        let lines = match &self.notebook {
            Some(book) => {
                let (on, dir) = {
                    let book = lock(book);
                    (book.live_math_on(&self.id), book.dir())
                };
                if on {
                    live::read_page_lines(&dir, &self.id)?
                } else {
                    None
                }
            }
            None => None,
        };
        let update = self
            .editor()
            .live_math(lines.as_deref(), &settings.core())?;
        Ok(update.into())
    }
}

#[cfg(test)]
mod tests {
    use crate::open_library;

    use super::*;

    #[test]
    fn switch_and_answers() {
        let dir = tempfile::tempdir().unwrap();
        let lib = open_library(dir.path().to_string_lossy().into_owned()).unwrap();
        let summary = lib.create_notebook("Math".into()).unwrap();
        let book = lib.open_notebook(summary.id).unwrap();
        let page_id = book.pages()[0].id.clone();
        let page = book.open_page(page_id.clone()).unwrap();
        let settings = MathSettings {
            decimals: 4,
            degrees: false,
            separator: ".".into(),
        };
        assert_eq!(book.live_math_mode(page_id.clone()).unwrap(), "off");
        assert!(!page.live_math(settings.clone()).unwrap().on);
        assert!(
            book.set_live_math_mode(page_id.clone(), "both".into())
                .is_err()
        );
        book.set_live_math_mode(page_id.clone(), "notebook".into())
            .unwrap();
        assert_eq!(book.live_math_mode(page_id).unwrap(), "notebook");
        let read = page.live_math(settings).unwrap();
        assert!(read.on);
        assert!(read.lines.is_empty(), "nothing recognized yet");
    }
}
