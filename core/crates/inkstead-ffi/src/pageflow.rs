// SPDX-License-Identifier: GPL-3.0-or-later

//! Page flow (PAG-09): where the pages of a notebook sit, below each other
//! or side by side (#199), which are near the view, which page the view is
//! on and where a swipe comes to rest.

use std::sync::Arc;

use inkstead_core::pageflow as cf;

/// A page in the flow: top left and size, in pt.
#[derive(Clone, Copy, Debug, PartialEq, uniffi::Record)]
pub struct PageFlowSlot {
    pub x: f64,
    pub y: f64,
    pub width: f64,
    pub height: f64,
}

/// A page's size, in pt.
#[derive(Clone, Copy, Debug, PartialEq, uniffi::Record)]
pub struct PageFlowSize {
    pub width: f64,
    pub height: f64,
}

/// The pages to draw: `start` up to `end`, not included.
#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Record)]
pub struct PageFlowRange {
    pub start: u32,
    pub end: u32,
}

/// Where a swipe in the horizontal page flow comes to rest.
#[derive(Clone, Copy, Debug, PartialEq, uniffi::Record)]
pub struct PageFlowRest {
    pub page: u32,
    /// Where the view starts along the flow, in pt.
    pub start: f64,
}

/// How a notebook's pages follow each other (a notebook setting).
#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum PageFlowDirection {
    Vertical,
    Horizontal,
}

impl From<cf::FlowDirection> for PageFlowDirection {
    fn from(d: cf::FlowDirection) -> Self {
        match d {
            cf::FlowDirection::Vertical => PageFlowDirection::Vertical,
            cf::FlowDirection::Horizontal => PageFlowDirection::Horizontal,
        }
    }
}

impl From<PageFlowDirection> for cf::FlowDirection {
    fn from(d: PageFlowDirection) -> Self {
        match d {
            PageFlowDirection::Vertical => cf::FlowDirection::Vertical,
            PageFlowDirection::Horizontal => cf::FlowDirection::Horizontal,
        }
    }
}

/// The gap between pages by default, in pt.
#[uniffi::export]
pub fn page_flow_gap() -> f64 {
    cf::PAGE_GAP_PT
}

fn pairs(sizes: &[PageFlowSize]) -> Vec<(f64, f64)> {
    sizes.iter().map(|s| (s.width, s.height)).collect()
}

/// The pages of a notebook below each other or side by side.
#[derive(uniffi::Object)]
pub struct PageFlowLayout {
    inner: cf::PageFlow,
}

#[uniffi::export]
impl PageFlowLayout {
    /// Below each other.
    #[uniffi::constructor]
    pub fn new(sizes: Vec<PageFlowSize>, gap: f64) -> Arc<Self> {
        Arc::new(PageFlowLayout {
            inner: cf::PageFlow::new(&pairs(&sizes), gap),
        })
    }

    /// Side by side in reading order (`rtl`: right to left).
    #[uniffi::constructor]
    pub fn row(sizes: Vec<PageFlowSize>, gap: f64, rtl: bool) -> Arc<Self> {
        Arc::new(PageFlowLayout {
            inner: cf::PageFlow::row(&pairs(&sizes), gap, rtl),
        })
    }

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

    pub fn width(&self) -> f64 {
        self.inner.width()
    }

    pub fn height(&self) -> f64 {
        self.inner.height()
    }

    /// The page the view (from `start`, `length` long along the flow) is on.
    pub fn page_at(&self, start: f64, length: f64) -> u32 {
        self.inner.page_at(start, length) as u32
    }

    /// The pages to draw: those within `margin` of the view.
    pub fn near(&self, start: f64, length: f64, margin: f64) -> PageFlowRange {
        let r = self.inner.near(start, length, margin);
        PageFlowRange {
            start: r.start as u32,
            end: r.end as u32,
        }
    }

    /// Where a view `length` long rests on page `page`, starting as close
    /// to `start` as the page allows (centred when it fits).
    pub fn rest(&self, page: u32, start: f64, length: f64) -> f64 {
        self.inner.rest(page as usize, start, length)
    }

    /// Where a swipe comes to rest (`speed` in views per second).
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

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_flow_through_the_binding() {
        let a4 = PageFlowSize {
            width: 595.0,
            height: 842.0,
        };
        let flow = PageFlowLayout::new(vec![a4, a4], page_flow_gap());
        assert_eq!(flow.slots()[1].y, 850.0);
        assert_eq!(flow.page_at(500.0, 1000.0), 1);
        assert_eq!(
            flow.near(0.0, 100.0, 0.0),
            PageFlowRange { start: 0, end: 1 }
        );
        let row = PageFlowLayout::row(vec![a4, a4], page_flow_gap(), true);
        assert_eq!(row.slots()[0].x, 603.0);
        assert_eq!(row.settle(0, 500.0, 0.0, 700.0, -1.0).page, 1);
    }
}
