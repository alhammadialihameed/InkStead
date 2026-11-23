// SPDX-License-Identifier: GPL-3.0-or-later

//! Rotating pages (PAG-28).
//!
//! A page keeps its own coordinates: ink, objects, the template and a PDF
//! background stay where they are in the page. Only how the page is shown
//! turns, a quarter at a time, clockwise. The turn is the page key
//! `rotation` (0, 90, 180 or 270) in `book.json`.
//!
//! [`PageTurn`] gives the apps what they need to show a turned page: its
//! outline as shown (a turned A4 portrait page is landscape) and the two
//! affine transforms between the page and the screen. The apps draw the
//! page through [`PageTurn::to_view`] and send every touch through
//! [`PageTurn::to_page`] before the core sees it, so hit tests, the lasso
//! and the eraser all work in the page's own coordinates.

/// An affine transform `[a, b, c, d, e, f]`: `x' = a x + c y + e`,
/// `y' = b x + d y + f` (the SVG and PDF order).
pub type Matrix = [f64; 6];

/// The rotation key of a page entry in `book.json`.
pub const KEY: &str = "rotation";

/// A rotation in degrees as one of 0, 90, 180 or 270. Other values snap to
/// the nearest quarter turn; anything that is not a number is 0.
pub fn normalize(degrees: f64) -> u32 {
    if !degrees.is_finite() {
        return 0;
    }
    let quarters = (degrees / 90.0).round() as i64;
    (quarters.rem_euclid(4) * 90) as u32
}

/// The rotation after turning `quarters` quarter turns clockwise (negative:
/// counterclockwise) from `rotation`.
pub fn turned(rotation: u32, quarters: i32) -> u32 {
    normalize(f64::from(rotation) + f64::from(quarters) * 90.0)
}

/// How a page of `width` × `height` pt is shown at `rotation`.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct PageTurn {
    /// 0, 90, 180 or 270.
    pub rotation: u32,
    /// The outline as shown: width and height swap at 90 and 270.
    pub width: f64,
    pub height: f64,
    /// From page coordinates to the turned page as shown, origin at its top
    /// left.
    pub to_view: Matrix,
    /// The inverse: from the turned page as shown back to page coordinates.
    pub to_page: Matrix,
}

impl PageTurn {
    pub fn new(rotation: u32, width: f64, height: f64) -> Self {
        let rotation = normalize(f64::from(rotation));
        let (w, h) = (width, height);
        let (to_view, to_page) = match rotation {
            // (x, y) → (h − y, x): the top left corner goes to the top right.
            90 => ([0.0, 1.0, -1.0, 0.0, h, 0.0], [0.0, -1.0, 1.0, 0.0, 0.0, h]),
            180 => ([-1.0, 0.0, 0.0, -1.0, w, h], [-1.0, 0.0, 0.0, -1.0, w, h]),
            // (x, y) → (y, w − x).
            270 => ([0.0, -1.0, 1.0, 0.0, 0.0, w], [0.0, 1.0, -1.0, 0.0, w, 0.0]),
            _ => (IDENTITY, IDENTITY),
        };
        let (width, height) = if rotation.is_multiple_of(180) {
            (w, h)
        } else {
            (h, w)
        };
        PageTurn {
            rotation,
            width,
            height,
            to_view,
            to_page,
        }
    }

    pub fn is_turned(&self) -> bool {
        self.rotation != 0
    }

    /// A point of the page as shown.
    pub fn view_point(&self, p: (f64, f64)) -> (f64, f64) {
        apply(&self.to_view, p)
    }

    /// A point on the page as shown, in page coordinates.
    pub fn page_point(&self, p: (f64, f64)) -> (f64, f64) {
        apply(&self.to_page, p)
    }
}

/// The rotation of a page entry; 0 when it has none.
pub fn rotation_of(entry: &crate::book::PageEntry) -> u32 {
    entry
        .extra
        .get(KEY)
        .and_then(serde_json::Value::as_f64)
        .map_or(0, normalize)
}

pub const IDENTITY: Matrix = [1.0, 0.0, 0.0, 1.0, 0.0, 0.0];

pub fn apply(m: &Matrix, p: (f64, f64)) -> (f64, f64) {
    (
        m[0] * p.0 + m[2] * p.1 + m[4],
        m[1] * p.0 + m[3] * p.1 + m[5],
    )
}

/// Turns a page's SVG preview: the outline swaps at 90 and 270 and the
/// whole drawing goes into one group with the turn. Unturned SVG comes
/// back as it was.
pub fn turn_svg(svg: String, rotation: u32, width: f64, height: f64) -> String {
    let turn = PageTurn::new(rotation, width, height);
    if !turn.is_turned() {
        return svg;
    }
    // The page writer puts the `<svg …>` element on the first line.
    let Some(head_end) = svg.find('\n') else {
        return svg;
    };
    let Some(body_end) = svg.rfind("</svg>") else {
        return svg;
    };
    if body_end <= head_end {
        return svg;
    }
    let body = &svg[head_end + 1..body_end];
    let (w, h) = (fmt(turn.width), fmt(turn.height));
    let m = turn.to_view.map(fmt);
    format!(
        "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"{w}pt\" height=\"{h}pt\" viewBox=\"0 0 {w} {h}\">\n\
         <g transform=\"matrix({} {} {} {} {} {})\">\n{body}</g>\n</svg>\n",
        m[0], m[1], m[2], m[3], m[4], m[5]
    )
}

fn fmt(v: f64) -> String {
    let r = (v * 100.0).round() / 100.0;
    if r == r.trunc() {
        format!("{}", r as i64)
    } else {
        format!("{r}")
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const A4: (f64, f64) = (595.28, 841.89);

    fn close(a: (f64, f64), b: (f64, f64)) -> bool {
        (a.0 - b.0).abs() < 1e-9 && (a.1 - b.1).abs() < 1e-9
    }

    #[test]
    fn rotations_snap_to_quarter_turns() {
        assert_eq!(normalize(0.0), 0);
        assert_eq!(normalize(90.0), 90);
        assert_eq!(normalize(-90.0), 270);
        assert_eq!(normalize(450.0), 90);
        assert_eq!(normalize(100.0), 90);
        assert_eq!(normalize(f64::NAN), 0);
        assert_eq!(turned(0, -1), 270);
        assert_eq!(turned(270, 1), 0);
        assert_eq!(turned(90, 2), 270);
    }

    #[test]
    fn a_turned_a4_portrait_page_is_landscape() {
        let t = PageTurn::new(90, A4.0, A4.1);
        assert_eq!((t.width, t.height), (A4.1, A4.0));
        let t = PageTurn::new(180, A4.0, A4.1);
        assert_eq!((t.width, t.height), A4);
        let t = PageTurn::new(270, A4.0, A4.1);
        assert_eq!((t.width, t.height), (A4.1, A4.0));
    }

    #[test]
    fn turning_right_puts_the_top_left_corner_top_right() {
        let (w, h) = A4;
        let right = PageTurn::new(90, w, h);
        assert!(close(right.view_point((0.0, 0.0)), (h, 0.0)));
        assert!(close(right.view_point((w, h)), (0.0, w)));
        let left = PageTurn::new(270, w, h);
        assert!(close(left.view_point((0.0, 0.0)), (0.0, w)));
        let half = PageTurn::new(180, w, h);
        assert!(close(half.view_point((0.0, 0.0)), (w, h)));
    }

    #[test]
    fn to_page_undoes_to_view() {
        let (w, h) = A4;
        for r in [0, 90, 180, 270] {
            let t = PageTurn::new(r, w, h);
            for p in [(0.0, 0.0), (10.0, 20.0), (w, h), (123.4, 700.5)] {
                let v = t.view_point(p);
                assert!(v.0 >= -1e-9 && v.0 <= t.width + 1e-9, "{r} {p:?}");
                assert!(v.1 >= -1e-9 && v.1 <= t.height + 1e-9, "{r} {p:?}");
                assert!(close(t.page_point(v), p), "{r} {p:?}");
            }
        }
    }

    #[test]
    fn the_svg_preview_turns_and_swaps_its_outline() {
        let svg = "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"100pt\" height=\"200pt\" viewBox=\"0 0 100 200\">\n<rect width=\"100\" height=\"200\" fill=\"#fff\"/>\n</svg>\n".to_owned();
        assert_eq!(turn_svg(svg.clone(), 0, 100.0, 200.0), svg);
        let turned = turn_svg(svg, 90, 100.0, 200.0);
        assert!(turned.contains("width=\"200pt\" height=\"100pt\" viewBox=\"0 0 200 100\""));
        assert!(turned.contains("<g transform=\"matrix(0 1 -1 0 200 0)\">"));
        assert!(turned.contains("<rect width=\"100\" height=\"200\""));
        assert!(turned.trim_end().ends_with("</g>\n</svg>"));
    }
}
