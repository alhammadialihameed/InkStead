// SPDX-License-Identifier: GPL-3.0-or-later

//! The SVG preview written next to each page (`<page-id>.svg`, PEN-16): the
//! paper and its template, then one `<path>` per stroke, filled from the
//! outline the core computes. Any browser can show it.

use std::fmt::Write;

use crate::edit::StrokeView;
use crate::objects::CanvasObject;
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
    let items: Vec<Drawable> = strokes.iter().map(Drawable::Stroke).collect();
    page_svg_items(width, height, template_name, rtl, &items)
}

/// One thing on a page, for the preview: strokes and objects share one
/// draw order since M4 (PAG-19).
pub enum Drawable<'a> {
    Stroke(&'a StrokeView),
    Object(&'a CanvasObject),
}

/// Renders a page with strokes and objects, in the given draw order. A
/// page without objects and fills renders exactly as [`page_svg`] did in
/// M1.
pub fn page_svg_items(
    width: f64,
    height: f64,
    template_name: &str,
    rtl: bool,
    items: &[Drawable],
) -> String {
    page_svg_on_paper(width, height, template_name, rtl, None, items)
}

/// [`page_svg_items`] on a colored paper (`#RRGGBBAA`, `None` for white).
/// Dark paper gets light template lines.
pub fn page_svg_on_paper(
    width: f64,
    height: f64,
    template_name: &str,
    rtl: bool,
    paper_color: Option<&str>,
    items: &[Drawable],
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
        paper_color.map_or(template::SVG_PAPER_COLOR, |c| split_color(c).0)
    );
    let line = paper_color.map_or(template::SVG_LINE_COLOR, crate::paper::line_color);
    let pattern = template::svg_pattern_colored(template_name, width, height, rtl, line);
    if !pattern.is_empty() {
        out.push_str(&pattern);
        out.push('\n');
    }
    for item in items {
        match item {
            Drawable::Stroke(s) => write_stroke(&mut out, s),
            Drawable::Object(o) => write_object(&mut out, o),
        }
    }
    out.push_str("</svg>\n");
    out
}

/// `#RRGGBB` and opacity of a `#RRGGBBAA` color.
fn split_color(color: &str) -> (&str, f64) {
    let rgb = color.get(..7).unwrap_or("#000000");
    let alpha = color
        .get(7..9)
        .and_then(|a| u8::from_str_radix(a, 16).ok())
        .map_or(1.0, |a| f64::from(a) / 255.0);
    (rgb, alpha)
}

fn path_data(flat: &[f32]) -> String {
    let mut d = String::with_capacity(flat.len() * 4);
    for (i, p) in flat.chunks_exact(2).enumerate() {
        let _ = write!(
            d,
            "{}{} {}",
            if i == 0 { "M" } else { "L" },
            num(f64::from(p[0])),
            num(f64::from(p[1]))
        );
    }
    d.push('Z');
    d
}

pub(crate) fn write_stroke(out: &mut String, s: &StrokeView) {
    if let Some(fill) = &s.fill_color
        && s.fill_outline.len() >= 6
    {
        let (rgb, alpha) = split_color(fill);
        let _ = write!(out, "<path data-id=\"{}\" fill=\"{rgb}\"", s.id);
        if alpha < 1.0 {
            let _ = write!(out, " fill-opacity=\"{}\"", num(alpha));
        }
        let _ = writeln!(out, " d=\"{}\"/>", path_data(&s.fill_outline));
    }
    if s.outline.len() < 6 {
        return;
    }
    let (rgb, alpha) = split_color(s.style.color.as_str());
    let opacity = alpha * s.opacity;
    let d = path_data(&s.outline);
    let _ = write!(out, "<path data-id=\"{}\" fill=\"{rgb}\"", s.id);
    if opacity < 1.0 {
        let _ = write!(out, " fill-opacity=\"{}\"", num(opacity));
    }
    if matches!(s.style.tool, crate::Tool::Highlighter) {
        out.push_str(" style=\"mix-blend-mode:multiply\"");
    }
    let _ = writeln!(out, " d=\"{d}\"/>");
}

/// Escapes text for SVG content and attributes.
pub(crate) fn escape(s: &str) -> String {
    let mut out = String::with_capacity(s.len());
    for c in s.chars() {
        match c {
            '&' => out.push_str("&amp;"),
            '<' => out.push_str("&lt;"),
            '>' => out.push_str("&gt;"),
            '"' => out.push_str("&quot;"),
            c if (c as u32) < 0x20 && c != '\n' && c != '\t' => {}
            c => out.push(c),
        }
    }
    out
}

/// Whether a paragraph reads right to left: its first strong character
/// does (the Unicode bidi paragraph level). Without one (digits, an empty
/// line) it reads as `previous`.
fn paragraph_rtl(line: &str, previous: bool) -> bool {
    match unicode_bidi::get_base_direction(line) {
        unicode_bidi::Direction::Rtl => true,
        unicode_bidi::Direction::Ltr => false,
        unicode_bidi::Direction::Mixed => previous,
    }
}

/// True when the text starts with a right-to-left letter.
pub(crate) fn starts_rtl(text: &str) -> bool {
    text.chars()
        .find(|c| c.is_alphabetic())
        .is_some_and(|c| matches!(c as u32, 0x0590..=0x08FF | 0xFB1D..=0xFEFC))
}

#[allow(clippy::too_many_arguments)]
fn write_lines(
    out: &mut String,
    x: f64,
    y: f64,
    w: f64,
    size: f64,
    color: &str,
    text: &str,
    dir: &str,
) {
    let rich = crate::objects::text::RichText {
        text: text.to_owned(),
        marks: Vec::new(),
    };
    write_rich(out, x, y, w, size, color, &rich, dir);
}

/// Lines of text with bold and italic stretches as nested `<tspan>`s.
#[allow(clippy::too_many_arguments)]
fn write_rich(
    out: &mut String,
    x: f64,
    y: f64,
    w: f64,
    size: f64,
    color: &str,
    rich: &crate::objects::text::RichText,
    dir: &str,
) {
    let text = rich.text.as_str();
    // A box set to one direction keeps it; otherwise each paragraph takes
    // its own from its first strong character (text T6), as in the PDF.
    let fixed = match dir {
        "rtl" => Some(true),
        "ltr" => Some(false),
        _ => None,
    };
    let rtl = fixed.unwrap_or_else(|| starts_rtl(text));
    let (rgb, alpha) = split_color(color);
    let (ax, anchor) = if rtl { (x + w, "end") } else { (x, "start") };
    let _ = write!(
        out,
        "<text x=\"{}\" y=\"{}\" font-size=\"{}\" fill=\"{rgb}\" text-anchor=\"{anchor}\"",
        num(ax),
        num(y + size),
        num(size)
    );
    if alpha < 1.0 {
        let _ = write!(out, " fill-opacity=\"{}\"", num(alpha));
    }
    if rtl {
        out.push_str(" direction=\"rtl\"");
    }
    out.push('>');
    let mut at = 0;
    // The lines as `str::lines` gives them, with their offsets kept.
    let body = text.strip_suffix('\n').unwrap_or(text);
    let lines = if text.is_empty() {
        Vec::new()
    } else {
        body.split('\n').collect()
    };
    let mut previous = rtl;
    for (i, line) in lines.into_iter().enumerate() {
        let dy = if i == 0 { 0.0 } else { size * 1.3 };
        let line_rtl = fixed.unwrap_or_else(|| paragraph_rtl(line, previous));
        previous = line_rtl;
        if line_rtl == rtl {
            let _ = write!(out, "<tspan x=\"{}\" dy=\"{}\">", num(ax), num(dy));
        } else {
            let (lx, anchor, d) = if line_rtl {
                (x + w, "end", "rtl")
            } else {
                (x, "start", "ltr")
            };
            let _ = write!(
                out,
                "<tspan x=\"{}\" dy=\"{}\" text-anchor=\"{anchor}\" direction=\"{d}\">",
                num(lx),
                num(dy)
            );
        }
        // Runs of one style within the line.
        let mut run = String::new();
        let mut style = (false, false);
        let flush = |out: &mut String, run: &mut String, style: (bool, bool)| {
            if run.is_empty() {
                return;
            }
            let t = escape(run.trim_end_matches('\r'));
            match style {
                (false, false) => out.push_str(&t),
                (b, it) => {
                    out.push_str("<tspan");
                    if b {
                        out.push_str(" font-weight=\"bold\"");
                    }
                    if it {
                        out.push_str(" font-style=\"italic\"");
                    }
                    let _ = write!(out, ">{t}</tspan>");
                }
            }
            run.clear();
        };
        for (k, c) in line.char_indices() {
            let st = rich.style_at(at + k);
            if st != style {
                flush(out, &mut run, style);
                style = st;
            }
            run.push(c);
        }
        flush(out, &mut run, style);
        out.push_str("</tspan>");
        at += line.len() + 1;
    }
    out.push_str("</text>");
}

pub(crate) fn write_object(out: &mut String, o: &CanvasObject) {
    use crate::objects::ObjectKind;
    let Ok(serde_json::Value::Object(m)) = serde_json::from_str::<serde_json::Value>(&o.json)
    else {
        return;
    };
    let style = m.get("style");
    let sget = |k: &str| style.and_then(|s| s.get(k));
    let color = sget("color")
        .and_then(|v| v.as_str())
        .unwrap_or("#1A1A1AFF")
        .to_owned();
    let size = sget("size").and_then(|v| v.as_f64()).unwrap_or(14.0);
    let dir = sget("dir")
        .and_then(|v| v.as_str())
        .unwrap_or("auto")
        .to_owned();
    let h = if o.h < 0.0 {
        crate::objects::rect_of(&m).3
    } else {
        o.h
    };
    // A sticky note shows open in the preview (PAG-26).
    let (bw, h) = if o.kind == ObjectKind::Sticky {
        let r = crate::objects::sticky::open_rect(&m);
        (r.2, r.3)
    } else {
        (o.w, h)
    };
    let _ = write!(out, "<g data-id=\"{}\"", escape(&o.id));
    if o.rot != 0.0 && !matches!(o.kind, ObjectKind::Connector | ObjectKind::Fill) {
        let _ = write!(
            out,
            " transform=\"rotate({} {} {})\"",
            num(o.rot),
            num(o.x + bw / 2.0),
            num(o.y + h / 2.0)
        );
    }
    out.push('>');
    match o.kind {
        ObjectKind::Video => {
            let _ = write!(
                out,
                "<rect x=\"{}\" y=\"{}\" width=\"{}\" height=\"{}\" rx=\"6\" fill=\"#1A1A1A\"/>",
                num(o.x),
                num(o.y),
                num(o.w),
                num(h)
            );
            if let Some(poster) = crate::objects::video::poster(&m) {
                let _ = write!(
                    out,
                    "<image href=\"{}\" x=\"{}\" y=\"{}\" width=\"{}\" height=\"{}\" preserveAspectRatio=\"xMidYMid meet\"/>",
                    escape(poster),
                    num(o.x),
                    num(o.y),
                    num(o.w),
                    num(h)
                );
            }
            let side = (o.w.min(h) * 0.4).min(56.0);
            let (cx, cy) = (o.x + o.w / 2.0, o.y + h / 2.0);
            let _ = write!(
                out,
                "<circle cx=\"{}\" cy=\"{}\" r=\"{}\" fill=\"#000000\" fill-opacity=\"0.63\"/><path d=\"M{} {}L{} {}L{} {}Z\" fill=\"#FFFFFF\"/>",
                num(cx),
                num(cy),
                num(side / 2.0),
                num(cx - side * 0.1),
                num(cy - side * 0.2),
                num(cx + side * 0.22),
                num(cy),
                num(cx - side * 0.1),
                num(cy + side * 0.2)
            );
            let label = crate::objects::video::duration_label(crate::objects::video::duration(&m));
            let _ = write!(
                out,
                "<text x=\"{}\" y=\"{}\" font-size=\"11\" fill=\"#FFFFFF\" text-anchor=\"end\">{}</text>",
                num(o.x + o.w - 10.0),
                num(o.y + h - 10.0),
                escape(&label)
            );
        }
        ObjectKind::Sticky => {
            let (rgb, _) = split_color(crate::objects::sticky::color(&m));
            let _ = write!(
                out,
                "<rect x=\"{}\" y=\"{}\" width=\"{}\" height=\"{}\" fill=\"{rgb}\"/>",
                num(o.x),
                num(o.y),
                num(bw),
                num(h)
            );
            let md = crate::objects::sticky::text(&m);
            if !md.is_empty() {
                let pad = crate::objects::sticky::PADDING;
                let text = crate::objects::text::rich(&md);
                write_rich(
                    out,
                    o.x + pad,
                    o.y + pad,
                    bw - 2.0 * pad,
                    crate::objects::sticky::TEXT_SIZE,
                    "#1A1A1AFF",
                    &text,
                    "auto",
                );
            }
        }
        ObjectKind::Text => {
            if let Some(bg) = sget("bg").and_then(|v| v.as_str()) {
                let (rgb, a) = split_color(bg);
                let _ = write!(
                    out,
                    "<rect x=\"{}\" y=\"{}\" width=\"{}\" height=\"{}\" fill=\"{rgb}\" fill-opacity=\"{}\"/>",
                    num(o.x),
                    num(o.y),
                    num(o.w),
                    num(h),
                    num(a)
                );
            }
            let md = m.get("md").and_then(|v| v.as_str()).unwrap_or("");
            let text = crate::objects::text::rich(md);
            write_rich(
                out,
                o.x + 4.0,
                o.y + 4.0,
                o.w - 8.0,
                size,
                &color,
                &text,
                &dir,
            );
        }
        ObjectKind::Table => {
            let rows = crate::objects::table::row_ids(&m);
            let cols = crate::objects::table::col_ids(&m);
            let _ = write!(
                out,
                "<rect x=\"{}\" y=\"{}\" width=\"{}\" height=\"{}\" fill=\"none\" stroke=\"#808080\" stroke-width=\"0.75\"/>",
                num(o.x),
                num(o.y),
                num(o.w),
                num(h)
            );
            for r in &rows {
                for c in &cols {
                    let Some((cx, cy, cw, ch)) = crate::objects::table::cell_local_rect(&m, r, c)
                    else {
                        continue;
                    };
                    let _ = write!(
                        out,
                        "<rect x=\"{}\" y=\"{}\" width=\"{}\" height=\"{}\" fill=\"none\" stroke=\"#808080\" stroke-width=\"0.5\"/>",
                        num(o.x + cx),
                        num(o.y + cy),
                        num(cw),
                        num(ch)
                    );
                    let t = crate::objects::table::cell_text(
                        &m,
                        &crate::objects::table::cell_key(r, c),
                    );
                    if !t.is_empty() {
                        let text = crate::objects::text::rich(&t);
                        write_rich(
                            out,
                            o.x + cx + 3.0,
                            o.y + cy + 2.0,
                            cw - 6.0,
                            size.min(12.0),
                            &color,
                            &text,
                            &dir,
                        );
                    }
                }
            }
        }
        ObjectKind::Image | ObjectKind::Sticker => {
            if let Some(src) = m.get("src").and_then(|v| v.as_str()) {
                let _ = write!(
                    out,
                    "<image href=\"{}\" x=\"{}\" y=\"{}\" width=\"{}\" height=\"{}\" preserveAspectRatio=\"xMidYMid meet\"/>",
                    escape(src),
                    num(o.x),
                    num(o.y),
                    num(o.w),
                    num(h)
                );
            }
        }
        ObjectKind::Connector => {
            if o.path.len() >= 6 {
                let (rgb, a) = split_color(&color);
                let _ = write!(out, "<path fill=\"{rgb}\"");
                if a < 1.0 {
                    let _ = write!(out, " fill-opacity=\"{}\"", num(a));
                }
                let _ = write!(out, " d=\"{}\"/>", path_data(&o.path));
            }
            if let Some(label) = m
                .get("label")
                .and_then(|v| v.as_str())
                .filter(|l| !l.is_empty())
            {
                let line = crate::edit::select::route_points(&o.json);
                if let Some(p) = line.get(line.len() / 2) {
                    let _ = write!(
                        out,
                        "<text x=\"{}\" y=\"{}\" font-size=\"11\" text-anchor=\"middle\" fill=\"#1A1A1A\">{}</text>",
                        num(p.0),
                        num(p.1 - 4.0),
                        escape(label)
                    );
                }
            }
        }
        ObjectKind::Checkbox => {
            let _ = write!(
                out,
                "<rect x=\"{}\" y=\"{}\" width=\"{}\" height=\"{}\" rx=\"2\" fill=\"none\" stroke=\"#1A1A1A\" stroke-width=\"1\"/>",
                num(o.x),
                num(o.y),
                num(o.w),
                num(h)
            );
            if m.get("checked").and_then(|v| v.as_bool()).unwrap_or(false) {
                let _ = write!(
                    out,
                    "<path d=\"M{} {}L{} {}L{} {}\" fill=\"none\" stroke=\"#1A1A1A\" stroke-width=\"1.5\"/>",
                    num(o.x + o.w * 0.2),
                    num(o.y + h * 0.55),
                    num(o.x + o.w * 0.42),
                    num(o.y + h * 0.78),
                    num(o.x + o.w * 0.82),
                    num(o.y + h * 0.25)
                );
            }
        }
        ObjectKind::Frame => {
            let _ = write!(
                out,
                "<rect x=\"{}\" y=\"{}\" width=\"{}\" height=\"{}\" fill=\"none\" stroke=\"#9A9A9A\" stroke-width=\"1\" stroke-dasharray=\"6 4\"/>",
                num(o.x),
                num(o.y),
                num(o.w),
                num(h)
            );
            if let Some(t) = m.get("title").and_then(|v| v.as_str()) {
                write_lines(out, o.x, o.y - 18.0, o.w, 12.0, "#6B6B6BFF", t, &dir);
            }
        }
        ObjectKind::Link | ObjectKind::LinkCard => {
            let _ = write!(
                out,
                "<rect x=\"{}\" y=\"{}\" width=\"{}\" height=\"{}\" rx=\"6\" fill=\"#F2F2F2\" stroke=\"#C8C8C8\" stroke-width=\"0.75\"/>",
                num(o.x),
                num(o.y),
                num(o.w),
                num(h)
            );
            let title = m
                .get("title")
                .or_else(|| m.get("link"))
                .and_then(|v| v.as_str())
                .unwrap_or("");
            write_lines(
                out,
                o.x + 6.0,
                o.y + 4.0,
                o.w - 12.0,
                11.0,
                "#1A1A1AFF",
                title,
                &dir,
            );
        }
        ObjectKind::Math => {
            let latex = m.get("latex").and_then(|v| v.as_str()).unwrap_or("");
            let text = crate::math::display_text(latex, &crate::math::MathSettings::default())
                .unwrap_or_else(|_| latex.to_owned());
            write_lines(
                out,
                o.x + 4.0,
                o.y + 4.0,
                o.w - 8.0,
                size,
                &color,
                &text,
                "ltr",
            );
        }
        ObjectKind::Graph => {
            let spec = crate::math::graph::GraphSpec::from_object(&m);
            let settings = crate::math::MathSettings::default();
            out.push_str(&crate::math::graph::svg(&spec, o.x, o.y, o.w, h, &settings));
        }
        ObjectKind::Fill => {
            let rings = crate::ink::fill::rings_from_flat(&o.path);
            if !rings.is_empty() {
                let (rgb, opacity) = crate::ink::fill::paint_of(&m);
                let mut d = String::new();
                for ring in rings.iter().filter(|r| r.len() >= 3) {
                    for (i, p) in ring.iter().enumerate() {
                        let _ = write!(
                            d,
                            "{}{} {}",
                            if i == 0 { "M" } else { "L" },
                            num(p.0),
                            num(p.1)
                        );
                    }
                    d.push('Z');
                }
                let _ = write!(out, "<path fill=\"{rgb}\"");
                if opacity < 1.0 {
                    let _ = write!(out, " fill-opacity=\"{}\"", num(opacity));
                }
                let _ = write!(out, " d=\"{d}\"/>");
            }
        }
        ObjectKind::Unknown => {}
    }
    out.push_str("</g>\n");
}

/// A number as the preview writes it (1/100 pt, integers without a
/// fraction).
pub(crate) fn num_pub(v: f64) -> String {
    num(v)
}
