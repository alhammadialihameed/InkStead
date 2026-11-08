// SPDX-License-Identifier: GPL-3.0-or-later

//! Paper options (PAG-02, PAG-03, PAG-04; flow 2, Templates A1): the
//! color, size and orientation of a new page, the notebook's paper for new
//! pages ("Use for new pages"), endless pages and the notebook's reading
//! direction.
//!
//! In `book.json`:
//!
//! - a page entry carries `paperColor` (`#RRGGBBAA`) when its paper is not
//!   white; it has its own key in the CRDT, so a color and a template
//!   changed on two devices merge;
//! - an endless page has the size `endless-v`, A4's width, and its current
//!   height as `width`/`height` (as a page that grew by Insert space);
//! - the top-level `defaults` holds the notebook's paper for new pages:
//!   `{ "template", "size", "orientation", "paperColor" }`. Without it a new
//!   page takes the paper of the page before it.

use serde_json::{Value, json};
use yrs::{Any, Map, Out, Transact};

use crate::book::{Direction, PageEntry};
use crate::crdt::origin;
use crate::doc::any_string;
use crate::doc::notebook::{Notebook, PageSummary};
use crate::error::{Error, Result};
use crate::ids::PageId;
use crate::ink::{Orientation, PaperSize};
use crate::template;
use crate::util::any_to_json;

/// The page entry key of a page's paper color.
pub const PAPER_COLOR_KEY: &str = "paperColor";
/// The top-level `book.json` key of the paper for new pages.
pub const DEFAULTS_KEY: &str = "defaults";
/// The size name of an endless page: A4's width, a height that grows.
pub const ENDLESS: &str = "endless-v";
/// The sizes the Add page sheet offers, in its order.
pub const SIZES: [&str; 4] = ["A4", "Letter", "A5", ENDLESS];

/// The paper colors of the Add page sheet (flow 2, Templates A1), white
/// first. White is the default and is not stored.
pub const PAPER_COLORS: [(&str, &str); 4] = [
    ("white", "#FFFFFFFF"),
    ("cream", "#FBF6EAFF"),
    ("gray", "#EEF1F1FF"),
    ("dark", "#1E2526FF"),
];

/// Template lines on dark paper: a light tint of the paper.
pub const DARK_LINE_COLOR: &str = "#46575A";

/// Room an endless page keeps under its lowest content: half an A4 page.
pub const ENDLESS_ROOM: f64 = 841.89 / 2.0;
/// An endless page is never shorter than an A4 page.
const ENDLESS_MIN: f64 = 841.89;
const ENDLESS_WIDTH: f64 = 595.28;

/// The paper of a page, or the paper a new page gets.
#[derive(Clone, Debug, PartialEq)]
pub struct Paper {
    /// Built-in template name (`blank`, `lined`, `dotted`, `grid`).
    pub template: String,
    /// `A4`, `A5`, `Letter` or `endless-v`.
    pub size: String,
    pub orientation: Orientation,
    /// `#RRGGBBAA`; empty for white.
    pub color: String,
}

impl Default for Paper {
    fn default() -> Self {
        Paper {
            template: template::DEFAULT.to_owned(),
            size: "A4".to_owned(),
            orientation: Orientation::Portrait,
            color: String::new(),
        }
    }
}

impl Paper {
    /// Checks and normalizes the fields: a known size, a known template
    /// (unknown ones become `blank`), and the color as `#RRGGBBAA` (empty
    /// for white).
    pub fn normalized(&self) -> Result<Paper> {
        if !SIZES.contains(&self.size.as_str()) {
            return Err(Error::InvalidArgument(format!(
                "unknown paper size {:?}",
                self.size
            )));
        }
        Ok(Paper {
            template: template::normalize(&self.template).to_owned(),
            size: self.size.clone(),
            // An endless page is always A4 wide.
            orientation: if self.size == ENDLESS {
                Orientation::Portrait
            } else {
                self.orientation
            },
            color: normalize_color(&self.color)?.unwrap_or_default(),
        })
    }

    pub fn is_endless(&self) -> bool {
        self.size == ENDLESS
    }

    fn to_json(&self) -> Value {
        let mut v = json!({
            "template": self.template,
            "size": self.size,
            "orientation": self.orientation.as_str(),
        });
        if !self.color.is_empty() {
            v[PAPER_COLOR_KEY] = json!(self.color);
        }
        v
    }

    fn from_json(v: &Value) -> Option<Paper> {
        let s = |k: &str| v.get(k).and_then(Value::as_str).map(str::to_owned);
        Paper {
            template: s("template").unwrap_or_else(|| template::DEFAULT.to_owned()),
            size: s("size").unwrap_or_else(|| "A4".to_owned()),
            orientation: match s("orientation").as_deref() {
                Some("landscape") => Orientation::Landscape,
                _ => Orientation::Portrait,
            },
            color: s(PAPER_COLOR_KEY).unwrap_or_default(),
        }
        .normalized()
        .ok()
    }
}

/// A color as `#RRGGBBAA`: a name from [`PAPER_COLORS`], `#RRGGBB` or
/// `#RRGGBBAA`. White and an empty string give `None` (white paper).
pub fn normalize_color(color: &str) -> Result<Option<String>> {
    let c = color.trim();
    if c.is_empty() {
        return Ok(None);
    }
    let hex = match PAPER_COLORS
        .iter()
        .find(|(name, _)| name.eq_ignore_ascii_case(c))
    {
        Some((_, hex)) => (*hex).to_owned(),
        None => {
            let digits = c.strip_prefix('#').unwrap_or(c);
            let ok = (digits.len() == 6 || digits.len() == 8)
                && digits.chars().all(|ch| ch.is_ascii_hexdigit());
            if !ok {
                return Err(Error::InvalidArgument(format!("not a paper color: {c:?}")));
            }
            let mut hex = format!("#{}", digits.to_ascii_uppercase());
            if hex.len() == 7 {
                hex.push_str("FF");
            }
            hex
        }
    };
    Ok((hex != PAPER_COLORS[0].1).then_some(hex))
}

/// The name of a preset paper color (`white` for an empty color), or
/// `None` for another color.
pub fn color_name(color: &str) -> Option<&'static str> {
    let hex = normalize_color(color).ok()?;
    let hex = hex.as_deref().unwrap_or(PAPER_COLORS[0].1);
    PAPER_COLORS
        .iter()
        .find(|(_, h)| *h == hex)
        .map(|(name, _)| *name)
}

/// Whether a paper color is dark (relative luminance under 0.25), so its
/// lines and ink need light tones.
pub fn is_dark(color: &str) -> bool {
    let Ok(Some(hex)) = normalize_color(color) else {
        return false;
    };
    let channel = |i: usize| {
        let v = f64::from(u8::from_str_radix(&hex[i..i + 2], 16).unwrap_or(255)) / 255.0;
        if v <= 0.040_45 {
            v / 12.92
        } else {
            ((v + 0.055) / 1.055).powf(2.4)
        }
    };
    0.2126 * channel(1) + 0.7152 * channel(3) + 0.0722 * channel(5) < 0.25
}

/// The template line color (`#RRGGBB`) on a paper of `color`.
pub fn line_color(color: &str) -> &'static str {
    if is_dark(color) {
        DARK_LINE_COLOR
    } else {
        template::SVG_LINE_COLOR
    }
}

/// The paper color stored with a page entry, `None` for white.
pub(crate) fn color_of(entry: &PageEntry) -> Option<String> {
    entry
        .extra
        .get(PAPER_COLOR_KEY)
        .and_then(Value::as_str)
        .and_then(|c| normalize_color(c).ok().flatten())
}

/// The paper of a page entry.
pub(crate) fn paper_of(entry: &PageEntry) -> Paper {
    Paper {
        template: template::normalize(entry.template.as_deref().unwrap_or("")).to_owned(),
        size: if entry.size == ENDLESS || PaperSize::from_name(&entry.size).is_some() {
            entry.size.clone()
        } else {
            "A4".to_owned()
        },
        orientation: entry.orientation,
        color: color_of(entry).unwrap_or_default(),
    }
}

/// Width and height of a new page of `paper`, in pt.
pub(crate) fn dimensions(paper: &Paper) -> (f64, f64) {
    if paper.is_endless() {
        return (ENDLESS_WIDTH, ENDLESS_MIN);
    }
    PaperSize::from_name(&paper.size)
        .unwrap_or(PaperSize::A4)
        .dimensions(paper.orientation)
}

impl Notebook {
    /// The paper of a page.
    pub fn page_paper(&self, id: &PageId) -> Result<Paper> {
        let (_, entry) = self.live_entry(id)?;
        Ok(paper_of(&entry))
    }

    /// The paper of every page that is not deleted, in order.
    pub fn page_papers(&self) -> Vec<(PageId, Paper)> {
        self.pages()
            .into_iter()
            .map(|e| (e.id.clone(), paper_of(&e)))
            .collect()
    }

    /// The notebook's paper for new pages, when "Use for new pages" set
    /// one.
    pub fn page_defaults(&self) -> Option<Paper> {
        let txn = self.state.doc.transact();
        match self.meta.get(&txn, DEFAULTS_KEY) {
            Some(Out::Any(any @ Any::Map(_))) => Paper::from_json(&any_to_json(&any)),
            _ => None,
        }
    }

    /// Sets (or with `None` clears) the notebook's paper for new pages.
    pub fn set_page_defaults(&self, paper: Option<&Paper>) -> Result<()> {
        let paper = paper.map(Paper::normalized).transpose()?;
        {
            let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
            match &paper {
                Some(p) => {
                    self.meta.insert(
                        &mut txn,
                        DEFAULTS_KEY,
                        crate::util::json_to_any(&p.to_json()),
                    );
                }
                None => {
                    self.meta.remove(&mut txn, DEFAULTS_KEY);
                }
            }
        }
        self.save()
    }

    /// The paper a page added at position `at` gets with one tap: the
    /// notebook's paper for new pages, or else the paper of the page
    /// before it (after it, at the start).
    pub fn new_page_paper(&self, at: usize) -> Paper {
        if let Some(p) = self.page_defaults() {
            return p;
        }
        let live = self.pages();
        let at = at.min(live.len());
        at.checked_sub(1)
            .and_then(|i| live.get(i))
            .or_else(|| live.get(at))
            .map(paper_of)
            .unwrap_or_default()
    }

    /// Inserts a page of `paper` at position `at` (clamped to the end) and
    /// saves the notebook.
    pub fn insert_page_with(&self, at: usize, paper: &Paper) -> Result<PageSummary> {
        let paper = paper.normalized()?;
        let id = self.insert_paper_entry(at, &paper)?;
        self.save()?;
        self.page_summary(&id)
    }

    /// Changes the template and the color of a page ("Change paper"); the
    /// ink stays where it is. Rewrites its SVG preview.
    pub fn set_page_paper(&self, id: &PageId, template_name: &str, color: &str) -> Result<()> {
        let color = normalize_color(color)?;
        self.live_entry(id)?;
        {
            let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
            if let Some(Out::YMap(m)) = self.pages.get(&txn, id.as_str()) {
                match &color {
                    Some(c) => {
                        m.insert(&mut txn, PAPER_COLOR_KEY, any_string(c));
                    }
                    None => {
                        m.remove(&mut txn, PAPER_COLOR_KEY);
                    }
                }
            }
        }
        if let Some(editor) = self.cached_editor(id) {
            editor
                .lock()
                .unwrap_or_else(|e| e.into_inner())
                .set_paper_color(color);
        }
        // Saves the notebook and writes the preview with the new color.
        self.set_template(id, template_name)
    }

    /// Changes the reading direction (the margin side of lined paper and
    /// the paging direction) and rewrites the previews of lined pages.
    pub fn set_direction(&self, direction: Direction) -> Result<()> {
        if self.direction() == direction {
            return Ok(());
        }
        {
            let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
            self.meta
                .insert(&mut txn, "direction", any_string(direction.as_str()));
        }
        self.save()?;
        let rtl = direction == Direction::Rtl;
        for entry in self.pages() {
            match self.cached_editor(&entry.id) {
                Some(editor) => {
                    let mut ed = editor.lock().unwrap_or_else(|e| e.into_inner());
                    ed.set_rtl(rtl);
                    ed.write_svg()?;
                }
                None if entry.template.as_deref() == Some("lined") => {
                    self.page_editor_for(&entry)?.write_svg()?;
                }
                None => {}
            }
        }
        Ok(())
    }

    /// Fits an endless page to its content: it grows so there is always
    /// half an A4 page of room under the lowest ink, and with `trim`
    /// (leaving the page) it shrinks back to that, never under A4. Returns
    /// the page's new summary when its height changed; `None` for other
    /// pages and when nothing changed.
    pub fn fit_endless_page(&self, id: &PageId, trim: bool) -> Result<Option<PageSummary>> {
        let (_, entry) = self.live_entry(id)?;
        if entry.size != ENDLESS {
            return Ok(None);
        }
        let editor = self.open_editor(id)?;
        let (height, bottom) = {
            let ed = editor.lock().unwrap_or_else(|e| e.into_inner());
            (
                ed.page().height().unwrap_or(ENDLESS_MIN),
                ed.content_bottom(),
            )
        };
        let want = (bottom.unwrap_or(0.0) + ENDLESS_ROOM).max(ENDLESS_MIN);
        let grow = want > height + 0.5;
        let shrink = trim && want < height - 0.5;
        if !grow && !shrink {
            return Ok(None);
        }
        // Grow in whole steps of the room, so the page doesn't change on
        // every stroke near its foot.
        let new_h = if grow {
            let steps = ((want - height) / ENDLESS_ROOM).ceil().max(1.0);
            ((height + steps * ENDLESS_ROOM) * 100.0).round() / 100.0
        } else {
            (want * 100.0).round() / 100.0
        };
        {
            let ed = editor.lock().unwrap_or_else(|e| e.into_inner());
            ed.page().set_size(Some(ENDLESS_WIDTH), Some(new_h));
        }
        self.set_page_extra(id, "width", Some(json!(ENDLESS_WIDTH)))?;
        self.set_page_extra(id, "height", Some(json!(new_h)))?;
        self.save()?;
        editor.lock().unwrap_or_else(|e| e.into_inner()).save()?;
        self.page_summary(id).map(Some)
    }
}

#[cfg(test)]
mod tests;
