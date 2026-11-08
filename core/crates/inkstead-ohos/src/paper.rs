// SPDX-License-Identifier: GPL-3.0-or-later

//! Paper options (flow 2, Templates A1), the notebook settings' reading
//! direction and paper for new pages, endless pages, and headings found in
//! the handwriting (flow 2, Pages A4).

// napi exports are only called from ArkTS.
#![cfg_attr(test, allow(dead_code))]

use inkstead_core as core;
use inkstead_core::paper;

use napi_derive_ohos::napi;
use napi_ohos::Result;

use crate::ink::{InkNotebook, PageSummary, invalid, lock, page_id};
use crate::to_js_error;

/// The paper of a page, or the paper a new page gets.
#[napi(object)]
#[derive(Clone, Debug, PartialEq)]
pub struct PagePaper {
    /// `blank`, `lined`, `dotted` or `grid`.
    pub template: String,
    /// `A4`, `Letter`, `A5` or `endless-v`.
    pub size: String,
    /// `portrait` or `landscape`.
    pub orientation: String,
    /// `#RRGGBBAA`, empty for white. A preset name (`cream`) is accepted.
    pub color: String,
}

impl From<paper::Paper> for PagePaper {
    fn from(p: paper::Paper) -> Self {
        PagePaper {
            template: p.template,
            size: p.size,
            orientation: p.orientation.as_str().to_owned(),
            color: p.color,
        }
    }
}

impl PagePaper {
    fn to_core(&self) -> Result<paper::Paper> {
        let orientation = match self.orientation.as_str() {
            "portrait" | "" => core::ink::Orientation::Portrait,
            "landscape" => core::ink::Orientation::Landscape,
            other => return Err(invalid(format!("unknown orientation {other}"))),
        };
        Ok(paper::Paper {
            template: self.template.clone(),
            size: self.size.clone(),
            orientation,
            color: self.color.clone(),
        })
    }
}

/// A page's paper with the page.
#[napi(object)]
#[derive(Clone, Debug, PartialEq)]
pub struct PaperOfPage {
    pub page_id: String,
    pub paper: PagePaper,
}

/// A paper color of the Add page sheet.
#[napi(object)]
#[derive(Clone, Debug, PartialEq)]
pub struct PaperColorPreset {
    /// `white`, `cream`, `gray` or `dark`.
    pub name: String,
    /// `#RRGGBBAA`.
    pub color: String,
}

/// A heading found in the handwriting.
#[napi(object)]
#[derive(Clone, Debug, PartialEq)]
pub struct HandwritingHeading {
    pub page_id: String,
    pub page_index: u32,
    /// Top of the line, pt from the top of the page.
    pub y: f64,
    pub title: String,
    /// 0 for the largest headings, 1 for the others.
    pub level: u32,
}

/// The paper colors of the Add page sheet, white first.
#[napi]
pub fn paper_colors() -> Vec<PaperColorPreset> {
    paper::PAPER_COLORS
        .iter()
        .map(|(name, color)| PaperColorPreset {
            name: (*name).to_owned(),
            color: (*color).to_owned(),
        })
        .collect()
}

/// Whether a paper color is dark: its template lines and ink take light
/// tones.
#[napi]
pub fn paper_is_dark(color: String) -> bool {
    paper::is_dark(&color)
}

/// The template line color (`#RRGGBB`) on a paper of `color`.
#[napi]
pub fn paper_line_color(color: String) -> String {
    paper::line_color(&color).to_owned()
}

#[napi]
impl InkNotebook {
    #[napi]
    pub fn page_paper(&self, page_id: String) -> Result<PagePaper> {
        let id = self::page_id(&page_id)?;
        Ok(lock(&self.inner)
            .page_paper(&id)
            .map_err(to_js_error)?
            .into())
    }

    /// The paper of every page, in page order.
    #[napi]
    pub fn page_papers(&self) -> Vec<PaperOfPage> {
        lock(&self.inner)
            .page_papers()
            .into_iter()
            .map(|(id, p)| PaperOfPage {
                page_id: id.to_string(),
                paper: p.into(),
            })
            .collect()
    }

    /// The notebook's paper for new pages ("Use for new pages"), if set.
    #[napi]
    pub fn page_defaults(&self) -> Option<PagePaper> {
        lock(&self.inner).page_defaults().map(Into::into)
    }

    /// Sets or (with `None`) clears the notebook's paper for new pages.
    #[napi]
    pub fn set_page_defaults(&self, paper: Option<PagePaper>) -> Result<()> {
        let paper = paper.map(|p| p.to_core()).transpose()?;
        lock(&self.inner)
            .set_page_defaults(paper.as_ref())
            .map_err(to_js_error)
    }

    /// The paper a page added at `at` gets with one tap.
    #[napi]
    pub fn new_page_paper(&self, at: u32) -> PagePaper {
        lock(&self.inner).new_page_paper(at as usize).into()
    }

    /// Inserts a page of `paper` at position `at` (past the end appends).
    #[napi]
    pub fn add_page_with(&self, at: u32, paper: PagePaper) -> Result<PageSummary> {
        let paper = paper.to_core()?;
        Ok(lock(&self.inner)
            .insert_page_with(at as usize, &paper)
            .map_err(to_js_error)?
            .into())
    }

    /// "Change paper": the template and the color of a page.
    #[napi]
    pub fn set_page_paper(&self, page_id: String, template: String, color: String) -> Result<()> {
        let id = self::page_id(&page_id)?;
        lock(&self.inner)
            .set_page_paper(&id, &template, &color)
            .map_err(to_js_error)
    }

    /// `ltr` or `rtl`.
    #[napi]
    pub fn direction(&self) -> String {
        lock(&self.inner).direction().as_str().to_owned()
    }

    #[napi]
    pub fn set_direction(&self, direction: String) -> Result<()> {
        let d = match direction.as_str() {
            "ltr" => core::Direction::Ltr,
            "rtl" => core::Direction::Rtl,
            other => return Err(invalid(format!("unknown direction {other}"))),
        };
        lock(&self.inner).set_direction(d).map_err(to_js_error)
    }

    /// Fits an endless page to its ink (call after each stroke, and with
    /// `trim` when leaving the page). The new summary when it changed.
    #[napi]
    pub fn fit_endless_page(&self, page_id: String, trim: bool) -> Result<Option<PageSummary>> {
        let id = self::page_id(&page_id)?;
        Ok(lock(&self.inner)
            .fit_endless_page(&id, trim)
            .map_err(to_js_error)?
            .map(Into::into))
    }

    /// Headings found in the pages' recognized handwriting.
    #[napi]
    pub fn handwriting_headings(&self) -> Vec<HandwritingHeading> {
        lock(&self.inner)
            .handwriting_headings()
            .into_iter()
            .map(|h| HandwritingHeading {
                page_id: h.page_id.to_string(),
                page_index: h.page_index,
                y: h.y,
                title: h.title,
                level: h.level,
            })
            .collect()
    }
}
