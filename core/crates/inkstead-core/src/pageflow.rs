// SPDX-License-Identifier: GPL-3.0-or-later

//! Page flow (PAG-09, #179): how a notebook's pages follow each other.
//! Vertical (the default): below each other, scrolling continuously.
//! Horizontal (#199): side by side, one page at a time, like a book; in a
//! right-to-left notebook the next page is on the left. Where each page
//! sits, which pages are near the view (only those are drawn), which page
//! the view is on and where a swipe comes to rest. Sizes in pt, in the
//! flow's own coordinates (the top left of the whole flow is the origin).

use serde_json::json;

use crate::doc::notebook::Notebook;
use crate::error::Result;

/// How a notebook's pages follow each other, a notebook setting that syncs
/// (`view.layout` in `book.json`: `"paged"` for horizontal; missing, or a
/// layout this version does not know, reads as vertical).
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum FlowDirection {
    #[default]
    Vertical,
    Horizontal,
}

impl Notebook {
    pub fn page_flow(&self) -> FlowDirection {
        match self
            .view_setting("layout")
            .as_ref()
            .and_then(serde_json::Value::as_str)
        {
            Some("paged") => FlowDirection::Horizontal,
            _ => FlowDirection::Vertical,
        }
    }

    pub fn set_page_flow(&self, flow: FlowDirection) -> Result<()> {
        let layout = (flow == FlowDirection::Horizontal).then(|| json!("paged"));
        self.set_view_setting("layout", layout)
    }
}

/// The gap between pages by default (PAG-09: 8 pt).
pub const PAGE_GAP_PT: f64 = 8.0;

/// The speed (views per second along the flow) from which a swipe that
/// pulls past a page's edge turns the page, however short it is.
pub const FLICK_VIEWS_PER_S: f64 = 0.3;

/// Where a swipe in the horizontal page flow comes to rest: on `page`,
/// with the view from `start` along the flow.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct PageRest {
    pub page: usize,
    pub start: f64,
}

/// A page in the flow: its top left and size.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct PageSlot {
    pub x: f64,
    pub y: f64,
    pub width: f64,
    pub height: f64,
}

/// The pages of a notebook in a column or a row.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct PageFlow {
    slots: Vec<PageSlot>,
    width: f64,
    height: f64,
    /// Side by side (horizontal page flow).
    row: bool,
}

impl PageFlow {
    /// Pages of these sizes (`(width, height)`, pt) below each other with
    /// `gap` pt between them, each centred on the widest.
    pub fn new(sizes: &[(f64, f64)], gap: f64) -> Self {
        let width = sizes.iter().map(|s| s.0).fold(0.0, f64::max);
        let mut y = 0.0;
        let mut slots = Vec::with_capacity(sizes.len());
        for (k, &(w, h)) in sizes.iter().enumerate() {
            if k > 0 {
                y += gap;
            }
            slots.push(PageSlot {
                x: (width - w) / 2.0,
                y,
                width: w,
                height: h,
            });
            y += h;
        }
        PageFlow {
            slots,
            width,
            height: y,
            row: false,
        }
    }

    /// Pages side by side in reading order, left to right or (`rtl`) right
    /// to left, `gap` pt apart and each centred on the tallest.
    pub fn row(sizes: &[(f64, f64)], gap: f64, rtl: bool) -> Self {
        let height = sizes.iter().map(|s| s.1).fold(0.0, f64::max);
        let mut x = 0.0;
        let mut slots = Vec::with_capacity(sizes.len());
        for (k, &(w, h)) in sizes.iter().enumerate() {
            if k > 0 {
                x += gap;
            }
            slots.push(PageSlot {
                x,
                y: (height - h) / 2.0,
                width: w,
                height: h,
            });
            x += w;
        }
        if rtl {
            for s in &mut slots {
                s.x = x - s.x - s.width;
            }
        }
        PageFlow {
            slots,
            width: x,
            height,
            row: true,
        }
    }

    pub fn slots(&self) -> &[PageSlot] {
        &self.slots
    }

    /// The flow's width: the widest page, or the whole row.
    pub fn width(&self) -> f64 {
        self.width
    }

    /// The flow's height: the whole column, or the tallest page.
    pub fn height(&self) -> f64 {
        self.height
    }

    /// Page `k` along the flow: from its top or left to its bottom or right.
    fn span(&self, k: usize) -> (f64, f64) {
        let s = &self.slots[k];
        if self.row {
            (s.x, s.x + s.width)
        } else {
            (s.y, s.y + s.height)
        }
    }

    /// Whether the next page lies at smaller coordinates (a right-to-left row).
    fn backwards(&self) -> bool {
        self.slots.len() > 1 && self.slots[1].x < self.slots[0].x
    }

    /// The page the view is on: the one that holds the middle of a view
    /// from `start` that is `length` long along the flow (top and height
    /// below each other, left and width side by side). In a gap: the next page.
    pub fn page_at(&self, start: f64, length: f64) -> usize {
        let middle = start + length / 2.0;
        let last = self.slots.len().saturating_sub(1);
        let found = if self.backwards() {
            (0..self.slots.len()).position(|k| middle > self.span(k).0)
        } else {
            (0..self.slots.len()).position(|k| middle < self.span(k).1)
        };
        found.unwrap_or(last)
    }

    /// The pages to draw: those within `margin` of the view (from `start`,
    /// `length` long along the flow); at least the page the view is on.
    pub fn near(&self, start: f64, length: f64, margin: f64) -> std::ops::Range<usize> {
        let (from, to) = (start - margin, start + length + margin);
        let close = |&k: &usize| {
            let (lo, hi) = self.span(k);
            hi > from && lo < to
        };
        let first = (0..self.slots.len()).find(close);
        let last = (0..self.slots.len()).rev().find(close);
        match (first, last) {
            (Some(a), Some(b)) => a..b + 1,
            _ if self.slots.is_empty() => 0..0,
            _ => {
                let k = self.page_at(start, length);
                k..k + 1
            }
        }
    }

    /// Where a swipe that lifts with the view at `start` comes to rest; the
    /// view was on page `from`, is `length` long, would glide on to
    /// `projected`, and moves at `speed` views per second (positive: towards
    /// larger coordinates). One page at a time: the swipe turns the page when
    /// the view's middle passed the page's edge, or when it flicks while
    /// pulled past that edge; flicking back keeps the page. A page that fits
    /// rests centred; a larger one anywhere inside it, from its near edge
    /// when the swipe turned to it.
    pub fn settle(
        &self,
        from: usize,
        start: f64,
        projected: f64,
        length: f64,
        speed: f64,
    ) -> PageRest {
        let Some(last) = self.slots.len().checked_sub(1) else {
            return PageRest { page: 0, start };
        };
        let from = from.min(last);
        let (lo, hi) = self.span(from);
        let (rest_lo, rest_hi) = (
            self.rest(from, f64::NEG_INFINITY, length),
            self.rest(from, f64::INFINITY, length),
        );
        let middle = start + length / 2.0;
        let pulled = length * 0.01;
        let forward = speed > -FLICK_VIEWS_PER_S
            && (middle > hi || (speed >= FLICK_VIEWS_PER_S && start > rest_hi + pulled));
        let back = speed < FLICK_VIEWS_PER_S
            && (middle < lo || (speed <= -FLICK_VIEWS_PER_S && start < rest_lo - pulled));
        // In a right-to-left row the page at larger coordinates comes before.
        let step: isize = match (forward, back, self.backwards()) {
            (true, false, false) | (false, true, true) => 1,
            (true, false, true) | (false, true, false) => -1,
            _ => 0,
        };
        let page = from.saturating_add_signed(step).min(last);
        let at = if page == from { projected } else { start };
        PageRest {
            page,
            start: self.rest(page, at, length),
        }
    }

    /// Where a view `length` long rests on page `k` (its start along the
    /// flow): centred when the page fits, else as close to `start` as the
    /// page allows.
    pub fn rest(&self, k: usize, start: f64, length: f64) -> f64 {
        let Some(k) = (!self.slots.is_empty()).then(|| k.min(self.slots.len() - 1)) else {
            return start;
        };
        let (lo, hi) = self.span(k);
        if hi - lo <= length {
            (lo + hi - length) / 2.0
        } else {
            start.clamp(lo, hi - length)
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const A4: (f64, f64) = (595.0, 842.0);

    #[test]
    fn pages_sit_below_each_other_centred_with_a_gap() {
        let flow = PageFlow::new(&[A4, (842.0, 595.0), A4], PAGE_GAP_PT);
        assert_eq!(flow.width(), 842.0);
        assert_eq!(
            flow.slots(),
            &[
                PageSlot {
                    x: 123.5,
                    y: 0.0,
                    width: 595.0,
                    height: 842.0
                },
                PageSlot {
                    x: 0.0,
                    y: 850.0,
                    width: 842.0,
                    height: 595.0
                },
                PageSlot {
                    x: 123.5,
                    y: 1453.0,
                    width: 595.0,
                    height: 842.0
                },
            ]
        );
        assert_eq!(flow.height(), 2295.0);
    }

    fn twenty_pages() -> PageFlow {
        PageFlow::new(&[A4; 20], PAGE_GAP_PT)
    }

    #[test]
    fn the_view_is_on_the_page_that_holds_its_middle() {
        let flow = twenty_pages();
        // The view (top, height) in flow points.
        assert_eq!(flow.page_at(0.0, 1000.0), 0);
        // Its middle is on the second page.
        assert_eq!(flow.page_at(500.0, 1000.0), 1);
        // In the gap: the page below.
        assert_eq!(flow.page_at(346.0, 1000.0), 1);
        // Past the ends: the first or last page.
        assert_eq!(flow.page_at(-5000.0, 1000.0), 0);
        assert_eq!(flow.page_at(1.0e9, 1000.0), 19);
        assert_eq!(PageFlow::default().page_at(0.0, 100.0), 0);
    }

    #[test]
    fn only_pages_near_the_view_are_drawn() {
        let flow = twenty_pages();
        // A view on page 6 (and a bit of 7); one view height around it counts.
        let top = 6.0 * 850.0 + 400.0;
        assert_eq!(flow.near(top, 1000.0, 1000.0), 5..9);
        assert_eq!(flow.near(-200.0, 1000.0, 1000.0), 0..3);
        assert_eq!(flow.near(1.0e9, 1000.0, 1000.0), 19..20);
    }

    // Horizontal page flow (#199): one page at a time, side by side.

    #[test]
    fn horizontal_pages_sit_side_by_side_in_reading_order() {
        let ltr = PageFlow::row(&[A4, (842.0, 595.0), A4], PAGE_GAP_PT, false);
        let xs: Vec<f64> = ltr.slots().iter().map(|s| s.x).collect();
        let ys: Vec<f64> = ltr.slots().iter().map(|s| s.y).collect();
        assert_eq!(xs, [0.0, 603.0, 1453.0]);
        // Centred on the tallest page.
        assert_eq!(ys, [0.0, 123.5, 0.0]);
        assert_eq!((ltr.width(), ltr.height()), (2048.0, 842.0));
        // A right-to-left notebook starts on the right.
        let rtl = PageFlow::row(&[A4, (842.0, 595.0), A4], PAGE_GAP_PT, true);
        let xs: Vec<f64> = rtl.slots().iter().map(|s| s.x).collect();
        assert_eq!(xs, [1453.0, 603.0, 0.0]);
        assert_eq!(rtl.width(), 2048.0);
    }

    #[test]
    fn across_a_row_the_view_is_on_the_page_that_holds_its_middle() {
        let ltr = PageFlow::row(&[A4; 5], PAGE_GAP_PT, false);
        // The view (left, width) in flow points.
        assert_eq!(ltr.page_at(0.0, 595.0), 0);
        assert_eq!(ltr.page_at(603.0, 595.0), 1);
        // In the gap: the next page.
        assert_eq!(ltr.page_at(300.0, 600.0), 1);
        assert_eq!(ltr.page_at(1.0e9, 600.0), 4);
        assert_eq!(ltr.near(603.0, 595.0, 300.0), 0..3);

        let rtl = PageFlow::row(&[A4; 5], PAGE_GAP_PT, true);
        // Page 0 is on the right, at x 2412.
        assert_eq!(rtl.page_at(2412.0, 595.0), 0);
        assert_eq!(rtl.page_at(1809.0, 595.0), 1);
        // In the gap: the next page, on the left.
        assert_eq!(rtl.page_at(2110.0, 600.0), 1);
        assert_eq!(rtl.page_at(1.0e9, 600.0), 0);
        assert_eq!(rtl.page_at(-1.0e9, 600.0), 4);
        assert_eq!(rtl.near(1809.0, 595.0, 300.0), 0..3);
    }

    /// Five A4 pages side by side, viewed 700 pt wide: a page fits, and
    /// rests centred (page 1 at x 603 rests from 550.5).
    fn row_of_five(rtl: bool) -> PageFlow {
        PageFlow::row(&[A4; 5], PAGE_GAP_PT, rtl)
    }

    fn rest(page: usize, start: f64) -> PageRest {
        PageRest { page, start }
    }

    #[test]
    fn a_swipe_turns_the_page_when_it_passes_halfway_or_flicks() {
        let flow = row_of_five(false);
        // (from, start, projected start, view length, speed in views/s)
        // Past halfway: the next page, centred.
        assert_eq!(flow.settle(1, 950.5, 950.5, 700.0, 0.0), rest(2, 1153.5));
        // A short slow drag springs back.
        assert_eq!(flow.settle(1, 650.5, 655.0, 700.0, 0.05), rest(1, 550.5));
        // A short flick turns.
        assert_eq!(flow.settle(1, 610.5, 900.0, 700.0, 0.8), rest(2, 1153.5));
        // Flicking back keeps the page, even past halfway.
        assert_eq!(flow.settle(1, 950.5, 700.0, 700.0, -0.8), rest(1, 550.5));
        // Backwards.
        assert_eq!(flow.settle(1, 490.5, 200.0, 700.0, -0.8), rest(0, -52.5));
        // Nothing past either end.
        assert_eq!(flow.settle(4, 2419.5, 2600.0, 700.0, 0.8), rest(4, 2359.5));
        assert_eq!(flow.settle(0, -112.5, -300.0, 700.0, -0.8), rest(0, -52.5));
    }

    #[test]
    fn zoomed_in_a_swipe_scrolls_the_page_until_it_passes_the_edge() {
        let flow = row_of_five(false);
        // A 300 pt view on page 1 (603 to 1198) rests anywhere from 603 to 898.
        // A flick inside the page glides to its edge, not over it.
        assert_eq!(flow.settle(1, 700.0, 1000.0, 300.0, 0.8), rest(1, 898.0));
        assert_eq!(flow.settle(1, 700.0, 720.0, 300.0, 0.1), rest(1, 720.0));
        // Pulled past the edge and flicked: the next page, from its near edge.
        assert_eq!(flow.settle(1, 938.0, 1300.0, 300.0, 0.8), rest(2, 1206.0));
        // Pulled a little past the edge and let go: back to the edge.
        assert_eq!(flow.settle(1, 938.0, 940.0, 300.0, 0.05), rest(1, 898.0));
        // Opening a page from elsewhere: its left edge, or centred when it fits.
        assert_eq!(flow.rest(3, f64::NEG_INFINITY, 300.0), 1809.0);
        assert_eq!(flow.rest(3, 0.0, 700.0), 1756.5);
    }

    #[test]
    fn in_a_right_to_left_notebook_the_next_page_is_on_the_left() {
        let flow = row_of_five(true);
        // Page 1 is at x 1809 and rests from 1756.5; page 2 is to its left.
        assert_eq!(flow.settle(1, 1696.5, 1400.0, 700.0, -0.8), rest(2, 1153.5));
        assert_eq!(flow.settle(1, 1816.5, 2100.0, 700.0, 0.8), rest(0, 2359.5));
        assert_eq!(flow.settle(0, 2419.5, 2600.0, 700.0, 0.8), rest(0, 2359.5));
    }
}
