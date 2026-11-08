// SPDX-License-Identifier: GPL-3.0-or-later

//! Live math and the page: the `liveMath` setting (page entry in
//! `book.json`, or the notebook), the answers of an open page and the
//! answers in its SVG export.

use std::fmt::Write;
use std::path::Path;

use yrs::{Any, Map, Out, Transact};

use super::{LiveChange, LivePage, LiveStatus, PageLine, compute, diff, lines_from_text};
use crate::crdt::origin;
use crate::edit::PageEditor;
use crate::error::{Error, Result};
use crate::ids::PageId;
use crate::math::MathSettings;
use crate::recognize::files;

/// The key in a page entry and at the top of `book.json`.
pub const KEY: &str = "liveMath";

/// The page menu's "Live math" switch (flow 12, A2).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum LiveMathMode {
    Off,
    /// On for this page only (`liveMath: true` in the page entry).
    Page,
    /// On for every page of the notebook that has no value of its own.
    Notebook,
}

impl LiveMathMode {
    /// `off`, `page` or `notebook`.
    pub fn as_str(self) -> &'static str {
        match self {
            LiveMathMode::Off => "off",
            LiveMathMode::Page => "page",
            LiveMathMode::Notebook => "notebook",
        }
    }

    pub fn parse(s: &str) -> Option<Self> {
        match s {
            "off" => Some(LiveMathMode::Off),
            "page" => Some(LiveMathMode::Page),
            "notebook" => Some(LiveMathMode::Notebook),
            _ => None,
        }
    }

    pub fn is_on(self) -> bool {
        self != LiveMathMode::Off
    }
}

/// What a page's own value and the notebook's value make of the switch.
fn mode_of(page: Option<bool>, notebook: bool) -> LiveMathMode {
    match (page, notebook) {
        (Some(true), _) => LiveMathMode::Page,
        (Some(false), _) | (None, false) => LiveMathMode::Off,
        (None, true) => LiveMathMode::Notebook,
    }
}

impl crate::Notebook {
    /// Whether live math is on for the whole notebook.
    pub fn live_math_notebook(&self) -> bool {
        let txn = self.state.doc.transact();
        matches!(self.meta.get(&txn, KEY), Some(Out::Any(Any::Bool(true))))
    }

    /// The page's own value, if it has one.
    pub fn live_math_page(&self, page: &PageId) -> Option<bool> {
        self.all_pages()
            .into_iter()
            .find(|p| &p.id == page)
            .and_then(|p| p.extra.get(KEY).and_then(serde_json::Value::as_bool))
    }

    /// The switch as the page menu shows it.
    pub fn live_math_mode(&self, page: &PageId) -> LiveMathMode {
        mode_of(self.live_math_page(page), self.live_math_notebook())
    }

    /// Whether live math is on for the page.
    pub fn live_math_on(&self, page: &PageId) -> bool {
        self.live_math_mode(page).is_on()
    }

    /// Sets the switch from a page's menu. "This page" stores the page's
    /// own value; "Notebook" turns it on for the notebook and lets the page
    /// follow it; "Off" turns off what is on: the notebook when the page
    /// follows it, otherwise the page.
    pub fn set_live_math_mode(&self, page: &PageId, mode: LiveMathMode) -> Result<()> {
        let notebook = self.live_math_notebook();
        let current = self.live_math_mode(page);
        let (page_value, notebook_value) = match mode {
            LiveMathMode::Page => (Some(true), notebook),
            LiveMathMode::Notebook => (None, true),
            LiveMathMode::Off if current == LiveMathMode::Notebook => (None, false),
            LiveMathMode::Off => (notebook.then_some(false), notebook),
        };
        {
            let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
            let Some(Out::YMap(m)) = self.pages.get(&txn, page.as_str()) else {
                return Err(Error::NotFound(format!("page {page}")));
            };
            match page_value {
                Some(v) => {
                    m.insert(&mut txn, KEY, Any::Bool(v));
                }
                None => {
                    m.remove(&mut txn, KEY);
                }
            }
            if notebook_value {
                self.meta.insert(&mut txn, KEY, Any::Bool(true));
            } else {
                self.meta.remove(&mut txn, KEY);
            }
        }
        self.save()?;
        // Pages that are open keep their answers in the SVG in step.
        for id in self.page_ids() {
            if let Some(editor) = self.cached_editor(&id) {
                let text = if self.live_math_on(&id) {
                    read_page_lines(&self.dir(), &id)?
                } else {
                    None
                };
                let mut ed = editor.lock().unwrap_or_else(|e| e.into_inner());
                let settings = ed.live_math.settings.clone().unwrap_or_default();
                ed.live_math(text.as_deref(), &settings)?;
            }
        }
        Ok(())
    }

    /// The live math of a page: reads its recognized text, works out the
    /// answers and keeps them with the open page (for the SVG and for what
    /// changed since the last call). Off pages give an empty result.
    pub fn live_math(&self, page: &PageId, settings: &MathSettings) -> Result<LiveUpdate> {
        let lines = if self.live_math_on(page) {
            read_page_lines(&self.dir(), page)?
        } else {
            None
        };
        let editor = self.open_editor(page)?;
        let mut ed = editor.lock().unwrap_or_else(|e| e.into_inner());
        ed.live_math(lines.as_deref(), settings)
    }
}

/// The recognized lines of a page, corrections applied; none when it was
/// never recognized. Always `Some`: the caller checks the setting first
/// and passes `None` for a page with live math off.
pub fn read_page_lines(notebook_dir: &Path, page: &PageId) -> Result<Option<Vec<PageLine>>> {
    Ok(files::read_text(&files::text_path(notebook_dir, page))?
        .map(|f| lines_from_text(&f))
        .or(Some(Vec::new())))
}

/// Live math kept with an open page.
#[derive(Clone, Debug, Default)]
pub struct EditorState {
    /// The last result, to tell what changed.
    pub(crate) last: Option<LivePage>,
    /// The settings of the last call, for recomputing after the switch.
    pub(crate) settings: Option<MathSettings>,
    /// The answers as SVG, added to the page's SVG export.
    pub(crate) svg: String,
}

/// A fresh reading of a page's live math.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct LiveUpdate {
    /// Live math is on for the page.
    pub on: bool,
    pub page: LivePage,
    /// What changed since the previous reading of this open page. Empty
    /// the first time.
    pub change: LiveChange,
}

impl PageEditor {
    /// Works out the live math of this page from its recognized `lines`
    /// (`None` when live math is off), remembers it, and rewrites the SVG
    /// preview when the answers in it changed.
    pub fn live_math(
        &mut self,
        lines: Option<&[PageLine]>,
        settings: &MathSettings,
    ) -> Result<LiveUpdate> {
        let page = lines.map(|l| compute(l, settings)).unwrap_or_default();
        let change = match &self.live_math.last {
            Some(old) => diff(old, &page),
            None => LiveChange::default(),
        };
        let svg = if lines.is_some() {
            answers_svg(&page)
        } else {
            String::new()
        };
        self.live_math.last = Some(page.clone());
        self.live_math.settings = Some(settings.clone());
        if svg != self.live_math.svg {
            self.live_math.svg = svg;
            self.write_svg()?;
        }
        Ok(LiveUpdate {
            on: lines.is_some(),
            page,
            change,
        })
    }
}

/// The page's accent blue for answers, and the warning color for `?` and
/// `Loop` (design tokens, light paper).
const ANSWER_COLOR: &str = "#00687a";
const WARNING_COLOR: &str = "#7d4f00";

fn esc(s: &str) -> String {
    s.replace('&', "&amp;")
        .replace('<', "&lt;")
        .replace('>', "&gt;")
        .replace('"', "&quot;")
}

fn num(v: f64) -> String {
    let r = (v * 100.0).round() / 100.0;
    if r == r.trunc() {
        format!("{}", r as i64)
    } else {
        format!("{r}")
    }
}

/// The answers of a page as SVG text, one `<text>` after each `=`, for
/// the page's SVG export. Empty when there is nothing to write.
pub fn answers_svg(page: &LivePage) -> String {
    let mut out = String::new();
    for l in page.answers() {
        let h = l.bbox[3] - l.bbox[1];
        if h <= 0.0 {
            continue;
        }
        let size = (h * 0.8).clamp(6.0, 72.0);
        let color = if l.status == LiveStatus::Ok {
            ANSWER_COLOR
        } else {
            WARNING_COLOR
        };
        let _ = writeln!(
            out,
            "<text data-live-math=\"{}\" x=\"{}\" y=\"{}\" font-size=\"{}\" fill=\"{color}\" direction=\"ltr\">{}</text>",
            l.line,
            num(l.answer_at[0]),
            num(l.bbox[3] - h * 0.2),
            num(size),
            esc(&l.answer)
        );
    }
    if out.is_empty() {
        return out;
    }
    format!("<g font-family=\"sans-serif\">\n{out}</g>\n")
}

/// `svg` with `overlay` added at the end, on top of everything.
pub fn with_overlay(mut svg: String, overlay: &str) -> String {
    if overlay.is_empty() {
        return svg;
    }
    match svg.rfind("</svg>") {
        Some(at) => svg.insert_str(at, overlay),
        None => svg.push_str(overlay),
    }
    svg
}
