// SPDX-License-Identifier: GPL-3.0-or-later

//! Page flow (PAG-09): where the pages of a notebook sit below each other,
//! which are near the view and which page the view is on.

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

/// The gap between pages by default, in pt.
#[uniffi::export]
pub fn page_flow_gap() -> f64 {
    cf::PAGE_GAP_PT
}

/// The pages of a notebook below each other.
#[derive(uniffi::Object)]
pub struct PageFlowLayout {
    inner: cf::PageFlow,
}

#[uniffi::export]
impl PageFlowLayout {
    #[uniffi::constructor]
    pub fn new(sizes: Vec<PageFlowSize>, gap: f64) -> Arc<Self> {
        let pairs: Vec<(f64, f64)> = sizes.iter().map(|s| (s.width, s.height)).collect();
        Arc::new(PageFlowLayout {
            inner: cf::PageFlow::new(&pairs, gap),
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

    /// The page the view (from `top`, `height` tall) is on.
    pub fn page_at(&self, top: f64, height: f64) -> u32 {
        self.inner.page_at(top, height) as u32
    }

    /// The pages to draw: those within `margin` of the view.
    pub fn near(&self, top: f64, height: f64, margin: f64) -> PageFlowRange {
        let r = self.inner.near(top, height, margin);
        PageFlowRange {
            start: r.start as u32,
            end: r.end as u32,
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
    }
}
