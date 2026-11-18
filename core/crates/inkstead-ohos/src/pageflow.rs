// SPDX-License-Identifier: GPL-3.0-or-later

//! Page flow (PAG-09, #203) for ArkTS: where a notebook's pages sit, below
//! each other or side by side, which are near the view, which page the view
//! is on and where a swipe comes to rest. Sizes in pt.

use inkstead_core::pageflow as cf;
use napi_derive_ohos::napi;

/// A page's place or size: top left and size, in pt.
#[napi(object)]
pub struct PageFlowSlot {
    pub x: f64,
    pub y: f64,
    pub width: f64,
    pub height: f64,
}

/// The pages to draw: `start` up to `end`, not included.
#[napi(object)]
pub struct PageFlowRange {
    pub start: u32,
    pub end: u32,
}

/// Where a swipe in the horizontal page flow comes to rest.
#[napi(object)]
pub struct PageFlowRest {
    pub page: u32,
    /// Where the view starts along the flow, in pt.
    pub start: f64,
}

/// The gap between pages by default, in pt.
#[napi]
#[cfg_attr(test, allow(dead_code))] // N-API registers it; test builds leave that out.
pub fn page_flow_gap() -> f64 {
    cf::PAGE_GAP_PT
}

#[cfg_attr(test, allow(dead_code))] // N-API registers it; test builds leave that out.
fn pairs(sizes: &[PageFlowSlot]) -> Vec<(f64, f64)> {
    sizes.iter().map(|s| (s.width, s.height)).collect()
}

/// The pages of a notebook below each other or side by side.
#[napi]
pub struct PageFlowLayout {
    inner: cf::PageFlow,
}

/// Below each other; only `width` and `height` of the sizes are read.
#[napi]
#[cfg_attr(test, allow(dead_code))] // N-API registers it; test builds leave that out.
pub fn new_page_flow(sizes: Vec<PageFlowSlot>, gap: f64) -> PageFlowLayout {
    PageFlowLayout {
        inner: cf::PageFlow::new(&pairs(&sizes), gap),
    }
}

/// Side by side in reading order (`rtl`: right to left).
#[napi]
#[cfg_attr(test, allow(dead_code))] // N-API registers it; test builds leave that out.
pub fn new_page_flow_row(sizes: Vec<PageFlowSlot>, gap: f64, rtl: bool) -> PageFlowLayout {
    PageFlowLayout {
        inner: cf::PageFlow::row(&pairs(&sizes), gap, rtl),
    }
}

#[napi]
impl PageFlowLayout {
    #[napi]
    pub fn slots(&self) -> Vec<PageFlowSlot> {
        self.inner
            .slots()
            .iter()
            .map(|s| PageFlowSlot {
                x: s.x,
                y: s.y,
                width: s.width,
                height: s.height,
            })
            .collect()
    }

    #[napi]
    pub fn width(&self) -> f64 {
        self.inner.width()
    }

    #[napi]
    pub fn height(&self) -> f64 {
        self.inner.height()
    }

    /// The page the view (from `start`, `length` long along the flow) is on.
    #[napi]
    pub fn page_at(&self, start: f64, length: f64) -> u32 {
        self.inner.page_at(start, length) as u32
    }

    /// The pages to draw: those within `margin` of the view.
    #[napi]
    pub fn near(&self, start: f64, length: f64, margin: f64) -> PageFlowRange {
        let r = self.inner.near(start, length, margin);
        PageFlowRange {
            start: r.start as u32,
            end: r.end as u32,
        }
    }

    /// Where a view `length` long rests on page `page`.
    #[napi]
    pub fn rest(&self, page: u32, start: f64, length: f64) -> f64 {
        self.inner.rest(page as usize, start, length)
    }

    /// Where a swipe comes to rest (`speed` in views per second).
    #[napi]
    pub fn settle(
        &self,
        from: u32,
        start: f64,
        projected: f64,
        length: f64,
        speed: f64,
    ) -> PageFlowRest {
        let rest = self
            .inner
            .settle(from as usize, start, projected, length, speed);
        PageFlowRest {
            page: rest.page as u32,
            start: rest.start,
        }
    }
}
