// SPDX-License-Identifier: GPL-3.0-or-later

//! Page flow (PAG-09, #179): the pages of a notebook below each other,
//! scrolling continuously. Where each page sits, which pages are near the
//! view (only those are drawn) and which page the view is on. Sizes in pt,
//! in the flow's own coordinates (the first page's top left is the origin).

/// The gap between pages by default (PAG-09: 8 pt).
pub const PAGE_GAP_PT: f64 = 8.0;

/// A page in the flow: its top left and size.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct PageSlot {
    pub x: f64,
    pub y: f64,
    pub width: f64,
    pub height: f64,
}

/// The pages of a notebook below each other, each centred on the widest.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct PageFlow {
    slots: Vec<PageSlot>,
    width: f64,
    height: f64,
}

impl PageFlow {
    /// Lays out pages of these sizes (`(width, height)`, pt) with `gap` pt
    /// between them.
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
        }
    }

    pub fn slots(&self) -> &[PageSlot] {
        &self.slots
    }

    /// The width of the widest page.
    pub fn width(&self) -> f64 {
        self.width
    }

    /// From the first page's top to the last page's bottom.
    pub fn height(&self) -> f64 {
        self.height
    }

    /// The page the view is on: the one that holds the middle of a view
    /// from `top` that is `height` tall (in a gap, the page below).
    pub fn page_at(&self, top: f64, height: f64) -> usize {
        let middle = top + height / 2.0;
        self.slots
            .iter()
            .position(|s| middle < s.y + s.height)
            .unwrap_or(self.slots.len().saturating_sub(1))
    }

    /// The pages to draw: those within `margin` of the view (from `top`,
    /// `height` tall); at least the page the view is on.
    pub fn near(&self, top: f64, height: f64, margin: f64) -> std::ops::Range<usize> {
        let (from, to) = (top - margin, top + height + margin);
        let first = self.slots.iter().position(|s| s.y + s.height > from);
        let last = self.slots.iter().rposition(|s| s.y < to);
        match (first, last) {
            (Some(a), Some(b)) if a <= b => a..b + 1,
            _ if self.slots.is_empty() => 0..0,
            _ => {
                let k = self.page_at(top, height);
                k..k + 1
            }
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
}
