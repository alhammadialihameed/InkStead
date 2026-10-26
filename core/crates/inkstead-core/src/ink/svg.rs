// SPDX-License-Identifier: GPL-3.0-or-later

//! The SVG preview written next to each page (`<page-id>.svg`, PEN-16): the
//! paper and its template, then one `<path>` per stroke, filled from the
//! outline the core computes. Any browser can show it.

use std::fmt::Write;

use crate::edit::StrokeView;
use crate::template;

fn num(v: f64) -> String {
    let r = (v * 100.0).round() / 100.0;
    if r == r.trunc() {
        format!("{}", r as i64)
    } else {
        format!("{r}")
    }
}

/// Renders a page. `strokes` must be in draw order (see
/// [`crate::edit::PageEditor::strokes`]).
pub fn page_svg(
    width: f64,
    height: f64,
    template_name: &str,
    rtl: bool,
    strokes: &[StrokeView],
) -> String {
    let mut out = String::new();
    let (w, h) = (num(width), num(height));
    let _ = writeln!(
        out,
        "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"{w}pt\" height=\"{h}pt\" viewBox=\"0 0 {w} {h}\">"
    );
    let _ = writeln!(
        out,
        "<rect width=\"{w}\" height=\"{h}\" fill=\"{}\"/>",
        template::SVG_PAPER_COLOR
    );
    let pattern = template::svg_pattern(template_name, width, height, rtl);
    if !pattern.is_empty() {
        out.push_str(&pattern);
        out.push('\n');
    }
    for s in strokes {
        if s.outline.len() < 6 {
            continue;
        }
        let color = s.style.color.as_str();
        let rgb = &color[..7];
        let alpha = u8::from_str_radix(&color[7..9], 16).map_or(1.0, |a| f64::from(a) / 255.0);
        let opacity = alpha * s.opacity;
        let mut d = String::with_capacity(s.outline.len() * 4);
        for (i, p) in s.outline.chunks_exact(2).enumerate() {
            let _ = write!(
                d,
                "{}{} {}",
                if i == 0 { "M" } else { "L" },
                num(f64::from(p[0])),
                num(f64::from(p[1]))
            );
        }
        d.push('Z');
        let _ = write!(out, "<path data-id=\"{}\" fill=\"{rgb}\"", s.id);
        if opacity < 1.0 {
            let _ = write!(out, " fill-opacity=\"{}\"", num(opacity));
        }
        if matches!(s.style.tool, crate::Tool::Highlighter) {
            out.push_str(" style=\"mix-blend-mode:multiply\"");
        }
        let _ = writeln!(out, " d=\"{d}\"/>");
    }
    out.push_str("</svg>\n");
    out
}
