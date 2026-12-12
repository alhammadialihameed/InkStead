// SPDX-License-Identifier: GPL-3.0-or-later

//! Built-in paper templates (PAG-03).
//!
//! A page stores only the template name (`book.json` `pages[].template`).
//! The apps draw the pattern themselves from the name and the theme's
//! `template-line` color; the core draws the same pattern into the SVG
//! preview. The geometry is fixed here and in
//! `docs/formats/library-format.md`, so every renderer puts the lines in
//! the same place.

use std::fmt::Write;

/// Millimeters to points.
pub const MM: f64 = 72.0 / 25.4;

/// The built-in template names. A page without a template, or with a name
/// that is not in this list, is drawn blank.
pub const BUILTIN: [&str; 4] = ["blank", "lined", "dotted", "grid"];

/// Default template for new pages.
pub const DEFAULT: &str = "lined";

/// Line spacing of `lined`: 7.1 mm.
pub const LINE_SPACING: f64 = 7.1 * MM;
/// Distance from the top of the page to the first ruled line: 3 line
/// spacings.
pub const LINE_TOP: f64 = 3.0 * LINE_SPACING;
/// Distance of the margin line of `lined` from the leading edge: 25 mm.
pub const MARGIN: f64 = 25.0 * MM;
/// Grid and dot spacing of `grid` and `dotted`: 5 mm.
pub const GRID_SPACING: f64 = 5.0 * MM;
/// Stroke width of ruled and grid lines, in pt.
pub const LINE_WIDTH: f64 = 0.5;
/// Dot diameter of `dotted`, in pt.
pub const DOT_DIAMETER: f64 = 1.2;

/// Line color in the SVG preview (the light theme's `template-line`).
pub const SVG_LINE_COLOR: &str = "#BCD0E2";
/// Paper color in the SVG preview (the light theme's `page`).
pub const SVG_PAPER_COLOR: &str = "#FFFFFF";

/// The built-in template names, for template pickers.
pub fn builtin_templates() -> Vec<String> {
    BUILTIN.iter().map(|s| (*s).to_owned()).collect()
}

/// Normalizes a template name: unknown or empty names become `blank`.
pub fn normalize(name: &str) -> &'static str {
    BUILTIN
        .iter()
        .find(|t| **t == name)
        .copied()
        .unwrap_or("blank")
}

/// Positions `start, start + step, ...` strictly inside `0..end`.
fn steps(start: f64, step: f64, end: f64) -> impl Iterator<Item = f64> {
    (0..)
        .map(move |k| start + step * f64::from(k))
        .take_while(move |v| *v < end - 1e-6)
}

fn num(v: f64) -> String {
    let r = (v * 100.0).round() / 100.0;
    if r == r.trunc() {
        format!("{}", r as i64)
    } else {
        format!("{r}")
    }
}

/// A board can report its full extent or a smaller rectangle fitted to ink.
/// Even the latter can contain billions of dots. Limit the work before
/// allocating paths in either renderer (A0 needs about 40,000 dots).
pub(crate) fn pattern_fits(name: &str, width: f64, height: f64) -> bool {
    const MAX_DOTS: f64 = 250_000.0;
    [width, height]
        .into_iter()
        .all(|n| n > 0.0 && n < crate::whiteboard::EXTENT)
        && (name != "dotted" || width * height <= MAX_DOTS * GRID_SPACING * GRID_SPACING)
}

/// SVG elements drawing the template on a page of the given size (pt).
/// `rtl` puts the margin of `lined` on the right.
pub fn svg_pattern(name: &str, width: f64, height: f64, rtl: bool) -> String {
    svg_pattern_colored(name, width, height, rtl, SVG_LINE_COLOR)
}

/// [`svg_pattern`] with the lines in `line` (`#RRGGBB`), for colored paper.
pub fn svg_pattern_colored(name: &str, width: f64, height: f64, rtl: bool, line: &str) -> String {
    if !pattern_fits(name, width, height) {
        return String::new();
    }
    let mut out = String::new();
    match normalize(name) {
        "lined" => {
            let _ = write!(
                out,
                "<g stroke=\"{line}\" stroke-width=\"{}\" fill=\"none\">",
                num(LINE_WIDTH)
            );
            let mut d = String::new();
            for y in steps(LINE_TOP, LINE_SPACING, height) {
                let _ = write!(d, "M0 {}H{}", num(y), num(width));
            }
            let x = if rtl { width - MARGIN } else { MARGIN };
            let _ = write!(d, "M{} 0V{}", num(x), num(height));
            let _ = write!(out, "<path d=\"{d}\"/></g>");
        }
        "grid" => {
            let _ = write!(
                out,
                "<g stroke=\"{line}\" stroke-width=\"{}\" fill=\"none\">",
                num(LINE_WIDTH)
            );
            let mut d = String::new();
            for y in steps(GRID_SPACING, GRID_SPACING, height) {
                let _ = write!(d, "M0 {}H{}", num(y), num(width));
            }
            for x in steps(GRID_SPACING, GRID_SPACING, width) {
                let _ = write!(d, "M{} 0V{}", num(x), num(height));
            }
            let _ = write!(out, "<path d=\"{d}\"/></g>");
        }
        "dotted" => {
            // Zero-length lines with round caps draw the dots compactly.
            let _ = write!(
                out,
                "<g stroke=\"{line}\" stroke-width=\"{}\" stroke-linecap=\"round\" fill=\"none\">",
                num(DOT_DIAMETER)
            );
            let mut d = String::new();
            for y in steps(GRID_SPACING, GRID_SPACING, height) {
                for x in steps(GRID_SPACING, GRID_SPACING, width) {
                    let _ = write!(d, "M{} {}h0", num(x), num(y));
                }
            }
            let _ = write!(out, "<path d=\"{d}\"/></g>");
        }
        _ => {}
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn patterns_skip_unbounded_pages_and_wide_content() {
        let extent = crate::whiteboard::EXTENT;
        for name in ["lined", "grid", "dotted"] {
            for (w, h) in [(extent, extent), (extent, 20.), (20., extent + 1.)] {
                assert!(svg_pattern(name, w, h, false).is_empty());
                assert!(svg_pattern_colored(name, w, h, true, "#FFFFFF").is_empty());
            }
        }
        assert!(svg_pattern("dotted", 900_000., 100., false).is_empty());
        assert_eq!(
            crate::ink::svg::page_svg_on_paper(extent, extent, "dotted", false, None, &[]),
            crate::ink::svg::page_svg_on_paper(extent, extent, "blank", false, None, &[])
        );
    }

    #[test]
    fn ordinary_patterns_keep_their_bytes() {
        for (name, path) in [("lined", "M70.87 0V20"), ("grid", "M0 14.17H20M14.17 0V20")] {
            assert_eq!(
                svg_pattern(name, 20., 20., false),
                format!(
                    r##"<g stroke="#BCD0E2" stroke-width="0.5" fill="none"><path d="{path}"/></g>"##
                )
            );
        }
        assert_eq!(
            svg_pattern("dotted", 20., 20., false),
            r##"<g stroke="#BCD0E2" stroke-width="1.2" stroke-linecap="round" fill="none"><path d="M14.17 14.17h0"/></g>"##
        );
    }

    #[test]
    fn names() {
        assert_eq!(builtin_templates(), ["blank", "lined", "dotted", "grid"]);
        assert_eq!(normalize("grid"), "grid");
        assert_eq!(normalize("t-cornell"), "blank");
    }

    #[test]
    fn lined_geometry() {
        let svg = svg_pattern("lined", 595.28, 841.89, false);
        // First line at 3 x 20.13 pt, margin at 70.87 pt.
        assert!(svg.contains("M0 60.38H595.28"), "{svg}");
        assert!(svg.contains("M70.87 0V841.89"));
        assert!(svg_pattern("lined", 595.28, 841.89, true).contains("M524.41 0V"));
        assert!(svg_pattern("blank", 100.0, 100.0, false).is_empty());
        assert!(svg_pattern("dotted", 100.0, 100.0, false).contains("M14.17 14.17h0"));
    }
}
