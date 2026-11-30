// SPDX-License-Identifier: GPL-3.0-or-later

//! Vector PDF export of notebooks (PEN-20): every stroke as its filled
//! outline, objects as vector shapes and text (Inkstead Text, shaped with
//! rustybuzz), pictures as image XObjects, the outline as PDF bookmarks.
//! Pure Rust, so it works where PDFium is off (HarmonyOS).
//!
//! Page coordinates are kept: one pt on the page is one pt in the PDF, so a
//! 10 cm line measures 10 cm when printed at 100 %. A whiteboard page gets
//! the size of its content plus a margin.

use std::collections::{BTreeMap, BTreeSet, HashMap, HashSet};
use std::fmt::Write as _;
use std::io::{Read as _, Write as _};
use std::path::Path;

use serde_json::Value;

use super::font;
use super::shown::{PdfLink, ShownPage, pdf_link, web_address};
use crate::assets::art::TemplateArt;
use crate::doc::notebook::Notebook;
use crate::edit::erase::{StrokeKind, kind_of};
use crate::error::{Error, IoContext, Result};
use crate::ids::{LayerId, PageId};
use crate::ink::svg::Drawable;
use crate::ink::{grain, watercolor};
use crate::objects::{CanvasObject, ObjectKind};
use crate::template;

/// Room around the content of a whiteboard page, pt.
const BOARD_MARGIN: f64 = 36.0;

/// What to export.
#[derive(Clone, Debug)]
pub struct PdfOptions {
    /// Pages in this order; empty for every page.
    pub pages: Vec<PageId>,
    /// Layers to include; empty for the layers visible on each page.
    pub layers: Vec<LayerId>,
    /// Include tape strokes (they cover what is below them).
    pub tape: bool,
    /// Draw the page template (lines, grid, dots, the art of a template);
    /// off, the ink is on white. On by default.
    pub template: bool,
    /// The notebook's outline as PDF bookmarks. On by default.
    pub bookmarks: bool,
    /// Link objects and link cards as clickable PDF links: web and mail
    /// addresses, and links to a page of this export, where they can be
    /// seen on the page. Others have no link in the PDF, so it never names
    /// another note or a file. Off by default, as in every export before
    /// there was a choice.
    pub links: bool,
    /// An invisible text layer from the page's recognized handwriting
    /// (`p-….text.json`), so the PDF can be searched and copied from. A
    /// page has it only when all the ink that was read can be seen in this
    /// export (`pdf/shown.rs`): nothing hidden, covered or on a layer that
    /// is left out. A page that was never recognized, or that changed
    /// since, has none. Off by default.
    pub recognized_text: bool,
}

impl Default for PdfOptions {
    fn default() -> Self {
        PdfOptions {
            pages: Vec::new(),
            layers: Vec::new(),
            tape: false,
            template: true,
            bookmarks: true,
            links: false,
            recognized_text: false,
        }
    }
}

impl PdfOptions {
    /// The export without further choices (`export_pdf` in the apps'
    /// bindings): what it was before there were any, so without links and
    /// hidden text.
    pub fn plain(pages: Vec<PageId>, layers: Vec<LayerId>, tape: bool) -> Self {
        PdfOptions {
            pages,
            layers,
            tape,
            ..Default::default()
        }
    }
}

struct Writer {
    out: Vec<u8>,
    offsets: Vec<usize>,
}

impl Writer {
    fn new() -> Writer {
        let mut out = Vec::new();
        out.extend_from_slice(b"%PDF-1.7\n%\xE2\xE3\xCF\xD3\n");
        Writer {
            out,
            offsets: Vec::new(),
        }
    }

    fn reserve(&mut self) -> usize {
        self.offsets.push(0);
        self.offsets.len()
    }

    fn object(&mut self, id: usize, body: &str) {
        self.offsets[id - 1] = self.out.len();
        let _ = write!(self.out, "{id} 0 obj\n{body}\nendobj\n");
    }

    fn raw_stream(&mut self, id: usize, dict: &str, data: &[u8]) {
        self.offsets[id - 1] = self.out.len();
        let _ = write!(
            self.out,
            "{id} 0 obj\n<< /Length {}{dict} >>\nstream\n",
            data.len()
        );
        self.out.extend_from_slice(data);
        self.out.extend_from_slice(b"\nendstream\nendobj\n");
    }

    fn stream(&mut self, id: usize, dict: &str, data: &[u8]) {
        let mut z = flate2::write::ZlibEncoder::new(Vec::new(), flate2::Compression::default());
        let _ = z.write_all(data);
        let packed = z.finish().unwrap_or_default();
        self.raw_stream(id, &format!(" /Filter /FlateDecode{dict}"), &packed);
    }

    fn finish(mut self, root: usize, info: usize) -> Vec<u8> {
        let xref = self.out.len();
        let _ = write!(
            self.out,
            "xref\n0 {}\n0000000000 65535 f \n",
            self.offsets.len() + 1
        );
        for o in &self.offsets {
            let _ = writeln!(self.out, "{o:010} 00000 n ");
        }
        let _ = write!(
            self.out,
            "trailer\n<< /Size {} /Root {root} 0 R /Info {info} 0 R >>\nstartxref\n{xref}\n%%EOF\n",
            self.offsets.len() + 1
        );
        self.out
    }
}

pub(crate) fn num(v: f64) -> String {
    let s = format!("{v:.3}");
    let s = s.trim_end_matches('0').trim_end_matches('.');
    if s == "-0" || s.is_empty() {
        "0".into()
    } else {
        s.to_owned()
    }
}

/// A PDF literal string of ASCII text (a link address): `(`, `)` and `\\`
/// escaped, anything else outside printable ASCII percent-encoded.
fn pdf_string(s: &str) -> String {
    let mut out = String::from("(");
    for b in s.bytes() {
        match b {
            b'(' | b')' | b'\\' => {
                out.push('\\');
                out.push(b as char);
            }
            0x21..=0x7E => out.push(b as char),
            _ => {
                let _ = write!(out, "%{b:02X}");
            }
        }
    }
    out.push(')');
    out
}

fn utf16_hex(s: &str) -> String {
    let mut out = String::from("<FEFF");
    for u in s.encode_utf16() {
        let _ = write!(out, "{u:04X}");
    }
    out.push('>');
    out
}

/// `#RRGGBBAA` as PDF color components and alpha.
pub(super) fn rgba(color: &str) -> (f64, f64, f64, f64) {
    let hex = color.trim_start_matches('#');
    let c = |i: usize| {
        hex.get(i..i + 2)
            .and_then(|h| u8::from_str_radix(h, 16).ok())
            .map(|v| f64::from(v) / 255.0)
    };
    (
        c(0).unwrap_or(0.0),
        c(2).unwrap_or(0.0),
        c(4).unwrap_or(0.0),
        c(6).unwrap_or(1.0),
    )
}

/// How many opacities the grain is drawn in: the core's grain rounded to
/// eighths, which the eye can't tell from the full range.
const GRAIN_LEVELS: usize = 8;

/// The outline's edges as `(x0, y0, x1, y1)`, ring by ring (a `NaN, NaN`
/// pair starts the next ring), each ring closed.
pub(super) fn edges(flat: &[f32]) -> Vec<(f64, f64, f64, f64)> {
    let mut out = Vec::new();
    let mut ring: Vec<(f64, f64)> = Vec::new();
    let close = |ring: &mut Vec<(f64, f64)>, out: &mut Vec<(f64, f64, f64, f64)>| {
        for i in 0..ring.len() {
            let (a, b) = (ring[i], ring[(i + 1) % ring.len()]);
            out.push((a.0, a.1, b.0, b.1));
        }
        ring.clear();
    };
    for c in flat.chunks_exact(2) {
        if c[0].is_nan() || c[1].is_nan() {
            close(&mut ring, &mut out);
        } else {
            ring.push((f64::from(c[0]), f64::from(c[1])));
        }
    }
    close(&mut ring, &mut out);
    out
}

/// Where a horizontal line at `y` is inside the outline, by the nonzero
/// rule (as the stroke is filled), as `(from_x, to_x)` spans.
fn inside_spans(edges: &[(f64, f64, f64, f64)], y: f64) -> Vec<(f64, f64)> {
    let mut hits: Vec<(f64, i32)> = edges
        .iter()
        .filter_map(|&(x0, y0, x1, y1)| {
            let (lo, hi) = if y0 < y1 { (y0, y1) } else { (y1, y0) };
            if y < lo || y >= hi {
                return None;
            }
            let x = x0 + (y - y0) / (y1 - y0) * (x1 - x0);
            Some((x, if y1 > y0 { 1 } else { -1 }))
        })
        .collect();
    hits.sort_by(|a, b| a.0.total_cmp(&b.0));
    let mut spans = Vec::new();
    let mut winding = 0;
    let mut from = 0.0;
    for (x, dir) in hits {
        let before = winding;
        winding += dir;
        if before == 0 && winding != 0 {
            from = x;
        } else if before != 0 && winding == 0 {
            spans.push((from, x));
        }
    }
    spans
}

/// A circle as four Bézier curves (a path, not yet filled).
fn circle(out: &mut String, x: f64, y: f64, r: f64) {
    const K: f64 = 0.552_284_75;
    let k = r * K;
    let _ = write!(
        out,
        "{} {} m {} {} {} {} {} {} c {} {} {} {} {} {} c {} {} {} {} {} {} c {} {} {} {} {} {} c ",
        num(x + r),
        num(y),
        num(x + r),
        num(y + k),
        num(x + k),
        num(y + r),
        num(x),
        num(y + r),
        num(x - k),
        num(y + r),
        num(x - r),
        num(y + k),
        num(x - r),
        num(y),
        num(x - r),
        num(y - k),
        num(x - k),
        num(y - r),
        num(x),
        num(y - r),
        num(x + k),
        num(y - r),
        num(x + r),
        num(y - k),
        num(x + r),
        num(y),
    );
}

/// A run of grain cells from column `start` to `end` in the row at `y`.
fn grain_rect(out: &mut String, start: i64, end: i64, y: f64, cell: f64) {
    let _ = write!(
        out,
        "{} {} {} {} re ",
        num(start as f64 * cell),
        num(y),
        num((end - start + 1) as f64 * cell),
        num(cell)
    );
}

/// A decoded picture ready for the PDF.
struct Image {
    width: u32,
    height: u32,
    /// `DCTDecode` data, or raw samples to compress.
    jpeg: Option<Vec<u8>>,
    pixels: Vec<u8>,
    gray: bool,
    alpha: Option<Vec<u8>>,
}

/// The content of one page and what it uses.
struct Canvas {
    ops: String,
    alphas: BTreeSet<u16>,
    images: Vec<String>,
}

impl Canvas {
    fn fill_color(&mut self, color: &str, extra_alpha: f64) {
        let (r, g, b, a) = rgba(color);
        let _ = writeln!(self.ops, "{} {} {} rg", num(r), num(g), num(b));
        self.alpha((a * extra_alpha).clamp(0.0, 1.0));
    }

    fn stroke_color(&mut self, color: &str) {
        let (r, g, b, a) = rgba(color);
        let _ = writeln!(self.ops, "{} {} {} RG", num(r), num(g), num(b));
        self.alpha(a);
    }

    fn alpha(&mut self, a: f64) {
        let key = (a * 100.0).round() as u16;
        self.alphas.insert(key);
        let _ = writeln!(self.ops, "/GS{key} gs");
    }

    /// One or more rings; a `NaN, NaN` pair starts the next ring (fills).
    fn polygon(&mut self, flat: &[f32]) {
        let mut first = true;
        for c in flat.chunks_exact(2) {
            if c[0].is_nan() || c[1].is_nan() {
                if !first {
                    self.ops.push_str("h ");
                }
                first = true;
                continue;
            }
            let _ = write!(
                self.ops,
                "{} {} {} ",
                num(f64::from(c[0])),
                num(f64::from(c[1])),
                if first { "m" } else { "l" }
            );
            first = false;
        }
    }

    /// A pencil stroke (pencil T3, `docs/spec/tools/pencil.md`): the outline
    /// as a clip, filled with the stroke's grain cells as squares, the same
    /// cells the apps draw ([`grain::grain_at`]). Cells are grouped in
    /// [`GRAIN_LEVELS`] opacities and joined into runs along each row, and
    /// only the cells under the outline are written.
    fn fill_grain(&mut self, flat: &[f32], bbox: [f64; 4], color: &str, alpha: f64, seed: u32) {
        self.fill_cells(flat, bbox, color, alpha, grain::CELL_PT, |x, y| {
            f64::from(grain::grain_at(seed, x, y))
        });
    }

    /// The outline as a clip, filled with square cells of `cell` pt whose
    /// opacity is `alpha` times `value` at the cell's center (0 to 1,
    /// rounded to [`GRAIN_LEVELS`] steps): the pencil's grain and the
    /// watercolor's paper.
    fn fill_cells(
        &mut self,
        flat: &[f32],
        bbox: [f64; 4],
        color: &str,
        alpha: f64,
        cell: f64,
        value: impl Fn(f64, f64) -> f64,
    ) {
        if flat.len() < 6 {
            return;
        }
        let edges = edges(flat);
        let (x0, y0) = (
            (bbox[0] / cell).floor() as i64,
            (bbox[1] / cell).floor() as i64,
        );
        let (x1, y1) = (
            (bbox[2] / cell).floor() as i64,
            (bbox[3] / cell).floor() as i64,
        );
        let mut levels = vec![String::new(); GRAIN_LEVELS + 1];
        for cy in y0..=y1 {
            let y = cy as f64 * cell;
            // The cells a scanline at the top, middle or bottom of the row
            // crosses inside the outline.
            let mut spans: Vec<(i64, i64)> = Vec::new();
            for sy in [y + cell * 0.02, y + cell * 0.5, y + cell * 0.98] {
                for (a, b) in inside_spans(&edges, sy) {
                    spans.push(((a / cell).floor() as i64, (b / cell).ceil() as i64 - 1));
                }
            }
            spans.sort_unstable();
            let mut run: Option<(i64, i64, usize)> = None;
            let mut last = i64::MIN;
            for (a, b) in spans {
                for cx in a.max(x0).max(last + 1)..=b.min(x1) {
                    last = cx;
                    let g = value((cx as f64 + 0.5) * cell, y + cell * 0.5).clamp(0.0, 1.0);
                    let level = (g * GRAIN_LEVELS as f64).round() as usize;
                    run = match run {
                        Some((start, end, l)) if l == level && end + 1 == cx => {
                            Some((start, cx, l))
                        }
                        other => {
                            if let Some((start, end, l)) = other {
                                grain_rect(&mut levels[l], start, end, y, cell);
                            }
                            Some((cx, cx, level))
                        }
                    };
                }
            }
            if let Some((start, end, l)) = run {
                grain_rect(&mut levels[l], start, end, y, cell);
            }
        }
        let (r, g, b, a) = rgba(color);
        self.ops.push_str("q ");
        self.polygon(flat);
        self.ops.push_str("h W n\n");
        let _ = writeln!(self.ops, "{} {} {} rg", num(r), num(g), num(b));
        for (level, rects) in levels.iter().enumerate().skip(1) {
            if rects.is_empty() {
                continue;
            }
            self.alpha((a * alpha * level as f64 / GRAIN_LEVELS as f64).clamp(0.0, 1.0));
            self.ops.push_str(rects);
            self.ops.push_str("f\n");
        }
        self.ops.push_str("Q\n");
    }

    /// A watercolor stroke (PEN-34): the body filled once, the rim as two
    /// strokes of the outline clipped to it (wide and faint, then narrow),
    /// the pigment pools as discs, and the paper texture as cells that
    /// darken the paint where the tile is high. A PDF has no blur, so the
    /// bleed is left out; every PDF reader shows the rest.
    fn watercolor(&mut self, flat: &[f32], bbox: [f64; 4], paint: &watercolor::Paint) {
        if flat.len() < 6 {
            return;
        }
        if paint.bleed_alpha > 0.0 && paint.bleed_pt > 0.5 {
            // A faint halo: the outline stroked bleed wide, under the body.
            self.ops.push_str("q ");
            self.stroke_alpha_color(&paint.color, paint.bleed_alpha * 0.5);
            self.polygon(flat);
            let _ = writeln!(self.ops, "h {} w 1 j S Q", num(paint.bleed_pt));
        }
        self.fill_polygon(flat, &paint.color, paint.body_alpha);
        self.ops.push_str("q ");
        self.polygon(flat);
        self.ops.push_str("h W n\n");
        if paint.edge_alpha > 0.0 && paint.edge_width_pt > 0.0 {
            for (width, share) in [
                (paint.edge_width_pt * 2.0, 0.45),
                (paint.edge_width_pt, 0.55),
            ] {
                self.stroke_alpha_color(&paint.color, paint.edge_alpha * share);
                self.polygon(flat);
                let _ = writeln!(self.ops, "h {} w 1 j S", num(width));
            }
        }
        for st in paint.stamps.chunks_exact(4) {
            let (x, y, r, a) = (
                f64::from(st[0]),
                f64::from(st[1]),
                f64::from(st[2]),
                f64::from(st[3]),
            );
            // A soft pool: two discs, the inner one twice as strong.
            for (k, share) in [(1.0, 0.5), (0.55, 0.5)] {
                self.fill_color(&paint.color, a * share);
                circle(&mut self.ops, x, y, r * k);
                self.ops.push_str("f\n");
            }
        }
        self.ops.push_str("Q\n");
        if paint.texture_strength > 0.0 {
            let tile = watercolor::tile();
            let strength = paint.texture_strength;
            self.fill_cells(
                flat,
                bbox,
                &paint.color,
                paint.body_alpha * strength,
                watercolor::TILE_CELL_PT,
                |x, y| ((watercolor::tile_at(&tile, x, y) - 0.5) * 2.0).max(0.0),
            );
        }
    }

    fn stroke_alpha_color(&mut self, color: &str, alpha: f64) {
        let (r, g, b, a) = rgba(color);
        self.alpha((a * alpha).clamp(0.0, 1.0));
        let _ = writeln!(self.ops, "{} {} {} RG", num(r), num(g), num(b));
    }

    fn fill_polygon(&mut self, flat: &[f32], color: &str, alpha: f64) {
        if flat.len() < 6 {
            return;
        }
        self.fill_color(color, alpha);
        self.polygon(flat);
        self.ops.push_str("h f\n");
    }

    fn rect(
        &mut self,
        x: f64,
        y: f64,
        w: f64,
        h: f64,
        stroke: Option<(&str, f64)>,
        fill: Option<&str>,
    ) {
        let _ = write!(self.ops, "{} {} {} {} re ", num(x), num(y), num(w), num(h));
        match (stroke, fill) {
            (Some((c, width)), Some(f)) => {
                self.ops.push('\n');
                self.fill_color(f, 1.0);
                self.stroke_color(c);
                let _ = writeln!(self.ops, "{} w B", num(width));
            }
            (Some((c, width)), None) => {
                self.ops.push('\n');
                self.stroke_color(c);
                let _ = writeln!(self.ops, "{} w S", num(width));
            }
            (None, Some(f)) => {
                self.ops.push('\n');
                self.fill_color(f, 1.0);
                self.ops.push_str("f\n");
            }
            (None, None) => self.ops.push_str("n\n"),
        }
    }

    fn line(&mut self, pts: &[(f64, f64)], color: &str, width: f64) {
        if pts.len() < 2 {
            return;
        }
        self.stroke_color(color);
        let _ = write!(self.ops, "{} w 1 J 1 j ", num(width));
        for (i, p) in pts.iter().enumerate() {
            let _ = write!(
                self.ops,
                "{} {} {} ",
                num(p.0),
                num(p.1),
                if i == 0 { "m" } else { "l" }
            );
        }
        self.ops.push_str("S\n");
    }

    fn art(&mut self, art: &TemplateArt) {
        for p in &art.paths {
            if p.fill {
                self.fill_polygon(&p.outline, &p.color, 1.0);
            } else {
                let pts: Vec<(f64, f64)> = p
                    .outline
                    .chunks_exact(2)
                    .map(|c| (f64::from(c[0]), f64::from(c[1])))
                    .collect();
                self.line(&pts, &p.color, 0.5);
            }
        }
    }
}

/// Glyphs used in the whole file, for one font subset.
#[derive(Default)]
struct Glyphs {
    used: BTreeMap<u16, String>,
}

impl Glyphs {
    /// Writes one line of text with its left end at `x` and baseline at
    /// `y` (page coordinates, y down).
    #[allow(clippy::too_many_arguments)]
    fn text(
        &mut self,
        c: &mut Canvas,
        x: f64,
        y: f64,
        size: f64,
        color: &str,
        line: &str,
        rtl: bool,
    ) {
        self.styled_text(c, x, y, size, color, line, rtl, &|_| (false, false));
    }

    /// [`Glyphs::text`] with bold and italic per byte of `line`: bold is
    /// the one font filled and stroked, italic the font slanted, since
    /// the file embeds only the regular face.
    #[allow(clippy::too_many_arguments)]
    fn styled_text(
        &mut self,
        c: &mut Canvas,
        x: f64,
        y: f64,
        size: f64,
        color: &str,
        line: &str,
        rtl: bool,
        style: &dyn Fn(usize) -> (bool, bool),
    ) {
        if line.trim().is_empty() {
            return;
        }
        let upm = font::metrics().units_per_em;
        let scale = size / upm;
        let (glyphs, _) = font::shape_line(line, rtl);
        let styles: Vec<(bool, bool)> = glyphs.iter().map(|g| style(g.at)).collect();
        c.fill_color(color, 1.0);
        if styles.iter().any(|s| s.0) {
            c.stroke_color(color);
            let _ = writeln!(c.ops, "{} w", num(size * 0.035));
        }
        let _ = writeln!(c.ops, "BT /F1 {} Tf", num(size));
        let mut mode = false;
        let mut i = 0;
        while i < glyphs.len() {
            let mut j = i + 1;
            while j < glyphs.len()
                && glyphs[j].run == glyphs[i].run
                && glyphs[j].y == glyphs[i].y
                && styles[j] == styles[i]
            {
                j += 1;
            }
            let seg = &glyphs[i..j];
            let (bold, italic) = styles[i];
            if bold != mode {
                c.ops.push_str(if bold { "2 Tr\n" } else { "0 Tr\n" });
                mode = bold;
            }
            let _ = write!(
                c.ops,
                "1 0 {} -1 {} {} Tm [",
                if italic { "0.2" } else { "0" },
                num(x + f64::from(seg[0].x) * scale),
                num(y - f64::from(seg[0].y) * scale)
            );
            for (k, g) in seg.iter().enumerate() {
                let entry = self.used.entry(g.gid).or_default();
                if entry.is_empty() && !g.text.is_empty() {
                    *entry = if g.rtl && g.text.chars().count() > 1 {
                        g.text.chars().rev().collect()
                    } else {
                        g.text.clone()
                    };
                }
                let _ = write!(c.ops, "<{:04X}>", g.gid);
                if let Some(next) = seg.get(k + 1) {
                    let gap = g.x + i32::from(font::advance(g.gid)) - next.x;
                    if gap != 0 {
                        let _ = write!(c.ops, " {} ", num(f64::from(gap) * 1000.0 / upm));
                    }
                }
            }
            c.ops.push_str("] TJ\n");
            i = j;
        }
        // The render mode is graphics state: leave it as it was.
        if mode {
            c.ops.push_str("0 Tr\n");
        }
        c.ops.push_str("ET\n");
    }

    /// A recognized word as invisible text over its ink (render mode 3),
    /// stretched to the word's box `[x0, y0, x1, y1]` (page pt, y down), so a
    /// viewer finds and copies it where it is written.
    fn hidden_text(&mut self, c: &mut Canvas, bbox: [f64; 4], word: &str) {
        let word = word.trim();
        let (w, h) = (bbox[2] - bbox[0], bbox[3] - bbox[1]);
        if word.is_empty() || w <= 0.0 || h <= 0.0 {
            return;
        }
        let size = h * 0.8;
        let upm = font::metrics().units_per_em;
        let natural = f64::from(font::width(word)) * size / upm;
        let stretch = if natural > 0.0 {
            w / natural * 100.0
        } else {
            100.0
        };
        let rtl = word
            .chars()
            .any(|ch| matches!(ch as u32, 0x0590..=0x08FF | 0xFB1D..=0xFEFC));
        // Render mode and horizontal scaling are graphics and text state:
        // set them around the word and back.
        let _ = writeln!(c.ops, "3 Tr {} Tz", num(stretch));
        self.text(c, bbox[0], bbox[3] - h * 0.2, size, "#000000FF", word, rtl);
        c.ops.push_str("0 Tr 100 Tz\n");
    }

    /// Text wrapped into a box `w` wide, from its top at `y`. Returns the
    /// height used.
    #[allow(clippy::too_many_arguments)]
    fn paragraph(
        &mut self,
        c: &mut Canvas,
        x: f64,
        y: f64,
        w: f64,
        size: f64,
        color: &str,
        text: &str,
        dir: &str,
    ) -> f64 {
        let rich = crate::objects::text::RichText {
            text: text.to_owned(),
            marks: Vec::new(),
        };
        self.rich_paragraph(c, x, y, w, size, color, &rich, dir)
    }

    /// [`Glyphs::paragraph`] keeping the bold and italic of a text box.
    #[allow(clippy::too_many_arguments)]
    fn rich_paragraph(
        &mut self,
        c: &mut Canvas,
        x: f64,
        y: f64,
        w: f64,
        size: f64,
        color: &str,
        rich: &crate::objects::text::RichText,
        dir: &str,
    ) -> f64 {
        let upm = font::metrics().units_per_em;
        let lead = size * 1.3;
        let mut top = y;
        let text = rich.text.as_str();
        for para in text.lines() {
            // Where the paragraph starts in the whole text.
            let base = para.as_ptr() as usize - text.as_ptr() as usize;
            let rtl = match dir {
                "rtl" => true,
                "ltr" => false,
                _ => font::paragraph_rtl(para),
            };
            let mut from = 0;
            for line in wrap(para, size, w.max(size)) {
                let width = f64::from(font::width(&line)) * size / upm;
                let lx = if rtl { x + w - width } else { x };
                // A wrapped line is a piece of the paragraph at or after
                // the end of the one before.
                let at = para[from..].find(line.as_str()).map_or(from, |k| from + k);
                from = (at + line.len()).min(para.len());
                let off = base + at;
                self.styled_text(c, lx, top + size, size, color, &line, rtl, &|b| {
                    rich.style_at(off + b)
                });
                top += lead;
            }
        }
        top - y
    }
}

fn wrap(text: &str, size: f64, width: f64) -> Vec<String> {
    let upm = font::metrics().units_per_em;
    let measure = |s: &str| f64::from(font::width(s)) * size / upm;
    let mut lines = Vec::new();
    let mut cur = String::new();
    for word in text.split(' ') {
        let candidate = if cur.is_empty() {
            word.to_owned()
        } else {
            format!("{cur} {word}")
        };
        if !cur.is_empty() && measure(&candidate) > width {
            lines.push(std::mem::take(&mut cur));
            cur = word.to_owned();
        } else {
            cur = candidate;
        }
    }
    lines.push(cur);
    lines
}

/// The `/ToUnicode` CMap for the glyphs used.
fn to_unicode(map: &BTreeMap<u16, String>) -> String {
    let mut out = String::from(
        "/CIDInit /ProcSet findresource begin\n12 dict begin\nbegincmap\n\
         /CIDSystemInfo << /Registry (Adobe) /Ordering (UCS) /Supplement 0 >> def\n\
         /CMapName /Adobe-Identity-UCS def\n/CMapType 2 def\n\
         1 begincodespacerange\n<0000> <FFFF>\nendcodespacerange\n",
    );
    let entries: Vec<(&u16, &String)> = map.iter().filter(|(_, t)| !t.is_empty()).collect();
    for chunk in entries.chunks(100) {
        let _ = writeln!(out, "{} beginbfchar", chunk.len());
        for (gid, text) in chunk {
            let mut hex = String::new();
            for u in text.encode_utf16() {
                let _ = write!(hex, "{u:04X}");
            }
            let _ = writeln!(out, "<{gid:04X}> <{hex}>");
        }
        out.push_str("endbfchar\n");
    }
    out.push_str("endcmap\nCMapName currentdict /CMap defineresource pop\nend\nend\n");
    out
}

// --- Pictures ---

fn jpeg_info(b: &[u8]) -> Option<(u32, u32, u8)> {
    if !b.starts_with(&[0xFF, 0xD8]) {
        return None;
    }
    let mut i = 2;
    while i + 9 < b.len() {
        if b[i] != 0xFF {
            i += 1;
            continue;
        }
        let marker = b[i + 1];
        let len = usize::from(u16::from_be_bytes([b[i + 2], b[i + 3]]));
        if matches!(marker, 0xC0..=0xC3 | 0xC5..=0xC7 | 0xC9..=0xCB | 0xCD..=0xCF) {
            let h = u32::from(u16::from_be_bytes([b[i + 5], b[i + 6]]));
            let w = u32::from(u16::from_be_bytes([b[i + 7], b[i + 8]]));
            return Some((w, h, b[i + 9]));
        }
        i += 2 + len;
    }
    None
}

/// Decodes an 8-bit, non-interlaced PNG (gray, RGB, palette, with or
/// without alpha).
/// The most pixels a picture on a page is decoded with for the PDF (8192 × 8192): a small file
/// that declares 16384 × 16384 and inflates to it took about 3 GB (inflated rows, pixels and the
/// palette's colors). A bigger picture is left out of the PDF.
const MAX_PNG_PIXELS: u64 = 64 << 20;

/// Whether a picture of `w` × `h` pixels is decoded for the PDF.
fn png_fits(w: u32, h: u32) -> bool {
    w > 0 && h > 0 && u64::from(w) * u64::from(h) <= MAX_PNG_PIXELS
}

fn decode_png(b: &[u8]) -> Option<Image> {
    if !b.starts_with(b"\x89PNG\r\n\x1a\n") {
        return None;
    }
    let mut i = 8;
    let (mut w, mut h, mut depth, mut ctype, mut interlace) = (0u32, 0u32, 0u8, 0u8, 0u8);
    let mut idat = Vec::new();
    let mut palette: Vec<u8> = Vec::new();
    let mut trns: Vec<u8> = Vec::new();
    while i + 8 <= b.len() {
        let len = u32::from_be_bytes(b[i..i + 4].try_into().ok()?) as usize;
        let kind = &b[i + 4..i + 8];
        let data = b.get(i + 8..i + 8 + len)?;
        match kind {
            b"IHDR" => {
                if data.len() < 13 {
                    return None;
                }
                w = u32::from_be_bytes(data[0..4].try_into().ok()?);
                h = u32::from_be_bytes(data[4..8].try_into().ok()?);
                depth = data[8];
                ctype = data[9];
                interlace = data[12];
            }
            b"PLTE" => palette = data.to_vec(),
            b"tRNS" => trns = data.to_vec(),
            b"IDAT" => idat.extend_from_slice(data),
            b"IEND" => break,
            _ => {}
        }
        i += 12 + len;
    }
    if depth != 8 || interlace != 0 || !png_fits(w, h) {
        return None;
    }
    let channels: usize = match ctype {
        0 => 1,
        2 => 3,
        3 => 1,
        4 => 2,
        6 => 4,
        _ => return None,
    };
    let stride = w as usize * channels;
    // Inflated only as far as the picture needs: a small IDAT can inflate
    // to gigabytes.
    let need = (stride + 1) * h as usize;
    let mut raw = Vec::new();
    flate2::read::ZlibDecoder::new(&idat[..])
        .take(need as u64)
        .read_to_end(&mut raw)
        .ok()?;
    if raw.len() < (stride + 1) * h as usize {
        return None;
    }
    let mut px = vec![0u8; stride * h as usize];
    for row in 0..h as usize {
        let filter = raw[row * (stride + 1)];
        let src = &raw[row * (stride + 1) + 1..(row + 1) * (stride + 1)];
        for x in 0..stride {
            let a = if x >= channels {
                px[row * stride + x - channels]
            } else {
                0
            };
            let up = if row > 0 {
                px[(row - 1) * stride + x]
            } else {
                0
            };
            let ul = if row > 0 && x >= channels {
                px[(row - 1) * stride + x - channels]
            } else {
                0
            };
            let v = match filter {
                0 => src[x],
                1 => src[x].wrapping_add(a),
                2 => src[x].wrapping_add(up),
                3 => src[x].wrapping_add(((u16::from(a) + u16::from(up)) / 2) as u8),
                4 => {
                    let p = i16::from(a) + i16::from(up) - i16::from(ul);
                    let (pa, pb, pc) = (
                        (p - i16::from(a)).abs(),
                        (p - i16::from(up)).abs(),
                        (p - i16::from(ul)).abs(),
                    );
                    let pred = if pa <= pb && pa <= pc {
                        a
                    } else if pb <= pc {
                        up
                    } else {
                        ul
                    };
                    src[x].wrapping_add(pred)
                }
                _ => return None,
            };
            px[row * stride + x] = v;
        }
    }
    let n = (w * h) as usize;
    let (pixels, gray, alpha) = match ctype {
        0 => (px, true, None),
        2 => (px, false, None),
        3 => {
            let mut rgb = Vec::with_capacity(n * 3);
            let mut a = Vec::with_capacity(n);
            for &idx in &px {
                let k = usize::from(idx);
                rgb.extend_from_slice(palette.get(k * 3..k * 3 + 3).unwrap_or(&[0, 0, 0]));
                a.push(trns.get(k).copied().unwrap_or(255));
            }
            let has_alpha = a.iter().any(|v| *v != 255);
            (rgb, false, has_alpha.then_some(a))
        }
        4 => {
            let g = px.chunks_exact(2).map(|c| c[0]).collect();
            let a = px.chunks_exact(2).map(|c| c[1]).collect();
            (g, true, Some(a))
        }
        _ => {
            let rgb = px
                .chunks_exact(4)
                .flat_map(|c| [c[0], c[1], c[2]])
                .collect();
            let a = px.chunks_exact(4).map(|c| c[3]).collect();
            (rgb, false, Some(a))
        }
    };
    Some(Image {
        width: w,
        height: h,
        jpeg: None,
        pixels,
        gray,
        alpha,
    })
}

/// The image's `crop`, `[x, y, w, h]` as fractions of the image, when it is a
/// real one (not the whole image, nothing empty or out of range).
fn image_crop(m: &serde_json::Map<String, Value>) -> Option<[f64; 4]> {
    let v: Vec<f64> = m
        .get("crop")?
        .as_array()?
        .iter()
        .filter_map(Value::as_f64)
        .collect();
    let [x, y, w, h] = <[f64; 4]>::try_from(v).ok()?;
    let valid =
        w > 0.0 && h > 0.0 && x >= 0.0 && y >= 0.0 && x + w <= 1.0 + 1e-6 && y + h <= 1.0 + 1e-6;
    let whole =
        x.abs() < 1e-6 && y.abs() < 1e-6 && (w - 1.0).abs() < 1e-6 && (h - 1.0).abs() < 1e-6;
    (valid && !whole).then_some([x, y, w, h])
}

/// Horizontal and vertical flips of an image. The apps write `flipH` and
/// `flipV`; `flip` (a mirror transform in the core) flips horizontally too.
pub(crate) fn image_flips(m: &serde_json::Map<String, Value>) -> (bool, bool) {
    let get = |k: &str| m.get(k).and_then(Value::as_bool).unwrap_or(false);
    (get("flip") != get("flipH"), get("flipV"))
}

fn decode_image(bytes: &[u8]) -> Option<Image> {
    if let Some((w, h, comps)) = jpeg_info(bytes) {
        return Some(Image {
            width: w,
            height: h,
            jpeg: Some(bytes.to_vec()),
            pixels: Vec::new(),
            gray: comps == 1,
            alpha: None,
        });
    }
    decode_png(bytes)
}

// --- Pages ---

struct PageOut {
    width: f64,
    height: f64,
    /// The page's rotation (PAG-28), written as `/Rotate`.
    rotation: u32,
    canvas: Canvas,
    /// Clickable areas in PDF user space `[x0, y0, x1, y1]` and where they go.
    links: Vec<([f64; 4], PdfLink)>,
}

/// A graph object (AUD-19): frame, grid, axes, curves and table points,
/// sampled by the core as on screen.
fn graph_ops(c: &mut Canvas, m: &serde_json::Map<String, Value>, x: f64, y: f64, w: f64, h: f64) {
    use crate::math::graph;
    let settings = crate::math::MathSettings::default();
    let spec = graph::GraphSpec::from_object(m);
    let plot = graph::plot(&spec, w.max(1.0) as u32, h.max(1.0) as u32, &settings);
    let sx = |gx: f64| x + (gx - plot.xmin) / (plot.xmax - plot.xmin) * w;
    let sy = |gy: f64| y + h - (gy - plot.ymin) / (plot.ymax - plot.ymin) * h;
    c.rect(x, y, w, h, Some(("#C8C8C8FF", 0.75)), Some("#FFFFFFFF"));
    for t in &plot.x_ticks {
        c.line(&[(sx(*t), y), (sx(*t), y + h)], "#E3E9E9FF", 0.5);
    }
    for t in &plot.y_ticks {
        c.line(&[(x, sy(*t)), (x + w, sy(*t))], "#E3E9E9FF", 0.5);
    }
    if (plot.xmin..=plot.xmax).contains(&0.0) {
        c.line(&[(sx(0.0), y), (sx(0.0), y + h)], "#4B5B5DFF", 0.75);
    }
    if (plot.ymin..=plot.ymax).contains(&0.0) {
        c.line(&[(x, sy(0.0)), (x + w, sy(0.0))], "#4B5B5DFF", 0.75);
    }
    for curve in &plot.curves {
        let color = format!("{}FF", curve.color.get(..7).unwrap_or("#1F6FEB"));
        match curve.style.as_str() {
            "dashed" => c.ops.push_str("[4 3] 0 d\n"),
            "dotted" => c.ops.push_str("[1 2] 0 d\n"),
            _ => {}
        }
        for seg in graph::clip_to_view(&curve.segments, &plot) {
            let pts: Vec<(f64, f64)> = seg.iter().map(|p| (sx(p[0]), sy(p[1]))).collect();
            c.line(&pts, &color, 1.5);
        }
        c.ops.push_str("[] 0 d\n");
        for p in &curve.points {
            if (plot.xmin..=plot.xmax).contains(&p[0]) && (plot.ymin..=plot.ymax).contains(&p[1]) {
                c.rect(
                    sx(p[0]) - 2.0,
                    sy(p[1]) - 2.0,
                    4.0,
                    4.0,
                    None,
                    Some(color.as_str()),
                );
            }
        }
    }
}

fn draw_template(c: &mut Canvas, name: &str, w: f64, h: f64, rtl: bool) {
    let color = format!("{}FF", template::SVG_LINE_COLOR);
    let steps = |start: f64, step: f64, end: f64| {
        let mut v = Vec::new();
        let mut k = 0.0;
        while start + step * k < end - 1e-6 {
            v.push(start + step * k);
            k += 1.0;
        }
        v
    };
    match template::normalize(name) {
        "lined" => {
            for y in steps(template::LINE_TOP, template::LINE_SPACING, h) {
                c.line(&[(0.0, y), (w, y)], &color, template::LINE_WIDTH);
            }
            let x = if rtl {
                w - template::MARGIN
            } else {
                template::MARGIN
            };
            c.line(&[(x, 0.0), (x, h)], &color, template::LINE_WIDTH);
        }
        "grid" => {
            for y in steps(template::GRID_SPACING, template::GRID_SPACING, h) {
                c.line(&[(0.0, y), (w, y)], &color, template::LINE_WIDTH);
            }
            for x in steps(template::GRID_SPACING, template::GRID_SPACING, w) {
                c.line(&[(x, 0.0), (x, h)], &color, template::LINE_WIDTH);
            }
        }
        "dotted" => {
            let r = template::DOT_DIAMETER / 2.0;
            c.fill_color(&color, 1.0);
            for y in steps(template::GRID_SPACING, template::GRID_SPACING, h) {
                for x in steps(template::GRID_SPACING, template::GRID_SPACING, w) {
                    let _ = write!(
                        c.ops,
                        "{} {} {} {} re ",
                        num(x - r),
                        num(y - r),
                        num(2.0 * r),
                        num(2.0 * r)
                    );
                }
            }
            c.ops.push_str("f\n");
        }
        _ => {}
    }
}

struct Ctx<'a> {
    book: &'a Notebook,
    glyphs: Glyphs,
    images: Vec<Image>,
    image_names: HashMap<String, Option<usize>>,
}

impl Ctx<'_> {
    fn image(&mut self, src: &str) -> Option<usize> {
        if let Some(i) = self.image_names.get(src) {
            return *i;
        }
        let found = self
            .book
            .asset_bytes(src)
            .and_then(|b| decode_image(&b))
            .map(|img| {
                self.images.push(img);
                self.images.len() - 1
            });
        self.image_names.insert(src.to_owned(), found);
        found
    }

    fn object(&mut self, c: &mut Canvas, o: &CanvasObject) {
        let Ok(Value::Object(m)) = serde_json::from_str::<Value>(&o.json) else {
            return;
        };
        let style = m.get("style");
        let sget = |k: &str| style.and_then(|s| s.get(k));
        let color = sget("color")
            .and_then(Value::as_str)
            .unwrap_or("#1A1A1AFF")
            .to_owned();
        let size = sget("size").and_then(Value::as_f64).unwrap_or(14.0);
        let dir = sget("dir")
            .and_then(Value::as_str)
            .unwrap_or("auto")
            .to_owned();
        let h = if o.h < 0.0 {
            crate::objects::rect_of(&m).3
        } else {
            o.h
        };
        // A sticky note exports open (PAG-26): its box is the open note's.
        let (bx, bw, h) = if o.kind == ObjectKind::Sticky {
            let r = crate::objects::sticky::open_rect(&m);
            (r.0, r.2, r.3)
        } else {
            (o.x, o.w, h)
        };
        c.ops.push_str("q\n");
        if o.rot != 0.0 && !matches!(o.kind, ObjectKind::Connector | ObjectKind::Fill) {
            let (cx, cy) = (bx + bw / 2.0, o.y + h / 2.0);
            let (s, k) = o.rot.to_radians().sin_cos();
            let _ = writeln!(
                c.ops,
                "{} {} {} {} {} {} cm",
                num(k),
                num(s),
                num(-s),
                num(k),
                num(cx - k * cx + s * cy),
                num(cy - s * cx - k * cy)
            );
        }
        match o.kind {
            ObjectKind::Video => {
                // The frame and its first image; the video itself stays in the notebook.
                c.rect(o.x, o.y, o.w, h, None, Some("#1A1A1AFF"));
                if let Some(i) = crate::objects::video::poster(&m).and_then(|p| self.image(p)) {
                    let img = &self.images[i];
                    let (iw, ih) = (f64::from(img.width), f64::from(img.height));
                    let s = (o.w / iw).min(h / ih);
                    let (dw, dh) = (iw * s, ih * s);
                    let (x, y) = (o.x + (o.w - dw) / 2.0, o.y + (h - dh) / 2.0);
                    let name = format!("Im{i}");
                    if !c.images.contains(&name) {
                        c.images.push(name.clone());
                    }
                    let _ = writeln!(
                        c.ops,
                        "q {} 0 0 {} {} {} cm /{name} Do Q",
                        num(dw),
                        num(-dh),
                        num(x),
                        num(y + dh)
                    );
                }
                let label =
                    crate::objects::video::duration_label(crate::objects::video::duration(&m));
                self.glyphs.rich_paragraph(
                    c,
                    o.x + o.w - 44.0,
                    o.y + h - 18.0,
                    40.0,
                    10.0,
                    "#FFFFFFFF",
                    &crate::objects::text::rich(&label),
                    "ltr",
                );
            }
            ObjectKind::Sticky => {
                c.rect(
                    bx,
                    o.y,
                    bw,
                    h,
                    None,
                    Some(crate::objects::sticky::color(&m)),
                );
                let md = crate::objects::sticky::text(&m);
                if !md.is_empty() {
                    let pad = crate::objects::sticky::PADDING;
                    let text = crate::objects::text::rich(&md);
                    self.glyphs.rich_paragraph(
                        c,
                        bx + pad,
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
                if let Some(bg) = sget("bg").and_then(Value::as_str) {
                    c.rect(o.x, o.y, o.w, h, None, Some(bg));
                }
                let md = m.get("md").and_then(Value::as_str).unwrap_or("");
                let text = crate::objects::text::rich(md);
                self.glyphs.rich_paragraph(
                    c,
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
                c.rect(o.x, o.y, o.w, h, Some(("#808080FF", 0.75)), None);
                let rows = crate::objects::table::row_ids(&m);
                let cols = crate::objects::table::col_ids(&m);
                for r in &rows {
                    for col in &cols {
                        let Some((cx, cy, cw, ch)) =
                            crate::objects::table::cell_local_rect(&m, r, col)
                        else {
                            continue;
                        };
                        c.rect(o.x + cx, o.y + cy, cw, ch, Some(("#808080FF", 0.5)), None);
                        let t = crate::objects::table::cell_text(
                            &m,
                            &crate::objects::table::cell_key(r, col),
                        );
                        if !t.is_empty() {
                            let text = crate::objects::text::rich(&t);
                            self.glyphs.rich_paragraph(
                                c,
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
                let src = m.get("src").and_then(Value::as_str).unwrap_or("");
                let art = self.book.asset_art(src);
                if let Some(mut art) = art {
                    if let Some(b) = art.bounds() {
                        let (aw, ah) = ((b[2] - b[0]).max(1e-6), (b[3] - b[1]).max(1e-6));
                        let s = (o.w / aw).min(h / ah);
                        let dx = o.x + (o.w - aw * s) / 2.0 - b[0] * s;
                        let dy = o.y + (h - ah * s) / 2.0 - b[1] * s;
                        art.place(s, dx, dy);
                        c.art(&art);
                    }
                } else if let Some(i) = self.image(src) {
                    let img = &self.images[i];
                    let (iw, ih) = (f64::from(img.width), f64::from(img.height));
                    let crop = image_crop(&m);
                    // A crop shows that part of the image stretched to the box; an
                    // image without one is fitted into the box, as before.
                    let (dw, dh, x, y) = match crop {
                        Some([cx, cy, cw, ch]) => {
                            let (fw, fh) = (o.w / cw, h / ch);
                            (fw, fh, o.x - cx * fw, o.y - cy * fh)
                        }
                        None => {
                            let s = (o.w / iw).min(h / ih);
                            let (dw, dh) = (iw * s, ih * s);
                            (dw, dh, o.x + (o.w - dw) / 2.0, o.y + (h - dh) / 2.0)
                        }
                    };
                    // Flips mirror the shown picture around the box centre.
                    let (flip_h, flip_v) = image_flips(&m);
                    let (mut a, mut e) = (dw, x);
                    let (mut d, mut f) = (-dh, y + dh);
                    if flip_h {
                        a = -a;
                        e = 2.0 * o.x + o.w - e;
                    }
                    if flip_v {
                        d = -d;
                        f = 2.0 * o.y + h - f;
                    }
                    let opacity = m.get("opacity").and_then(Value::as_f64).unwrap_or(1.0);
                    c.alpha(opacity.clamp(0.0, 1.0));
                    let name = format!("Im{i}");
                    if !c.images.contains(&name) {
                        c.images.push(name.clone());
                    }
                    let clip = if crop.is_some() {
                        format!("{} {} {} {} re W n ", num(o.x), num(o.y), num(o.w), num(h))
                    } else {
                        String::new()
                    };
                    let _ = writeln!(
                        c.ops,
                        "q {clip}{} 0 0 {} {} {} cm /{name} Do Q",
                        num(a),
                        num(d),
                        num(e),
                        num(f)
                    );
                } else {
                    c.rect(o.x, o.y, o.w, h, None, Some("#E0E0E0FF"));
                }
            }
            ObjectKind::Fill => {
                let (rgb, opacity) = crate::ink::fill::paint_of(&m);
                c.fill_polygon(&o.path, &rgb, opacity);
            }
            ObjectKind::Connector => {
                if o.path.len() >= 6 {
                    c.fill_polygon(&o.path, &color, 1.0);
                }
                if let Some(label) = m
                    .get("label")
                    .and_then(Value::as_str)
                    .filter(|l| !l.is_empty())
                {
                    let line = crate::edit::select::route_points(&o.json);
                    if let Some(p) = line.get(line.len() / 2) {
                        let upm = font::metrics().units_per_em;
                        let w = f64::from(font::width(label)) * 11.0 / upm;
                        let rtl = font::paragraph_rtl(label);
                        self.glyphs.text(
                            c,
                            p.0 - w / 2.0,
                            p.1 - 4.0,
                            11.0,
                            "#1A1A1AFF",
                            label,
                            rtl,
                        );
                    }
                }
            }
            ObjectKind::Checkbox => {
                c.rect(o.x, o.y, o.w, h, Some(("#1A1A1AFF", 1.0)), None);
                if m.get("checked").and_then(Value::as_bool).unwrap_or(false) {
                    c.line(
                        &[
                            (o.x + o.w * 0.2, o.y + h * 0.55),
                            (o.x + o.w * 0.42, o.y + h * 0.78),
                            (o.x + o.w * 0.82, o.y + h * 0.25),
                        ],
                        "#1A1A1AFF",
                        1.5,
                    );
                }
            }
            ObjectKind::Frame => {
                c.ops.push_str("[6 4] 0 d\n");
                c.rect(o.x, o.y, o.w, h, Some(("#9A9A9AFF", 1.0)), None);
                c.ops.push_str("[] 0 d\n");
                if let Some(t) = m.get("title").and_then(Value::as_str) {
                    self.glyphs
                        .paragraph(c, o.x, o.y - 18.0, o.w, 12.0, "#6B6B6BFF", t, &dir);
                }
            }
            ObjectKind::Link | ObjectKind::LinkCard => {
                c.rect(
                    o.x,
                    o.y,
                    o.w,
                    h,
                    Some(("#C8C8C8FF", 0.75)),
                    Some("#F2F2F2FF"),
                );
                // Without a title it shows its address, but only one on the
                // web: any other names a note or a file.
                let title = match m.get("title").or_else(|| m.get("text")) {
                    Some(title) => title.as_str(),
                    None => m.get("link").and_then(Value::as_str).and_then(web_address),
                }
                .unwrap_or("");
                self.glyphs.paragraph(
                    c,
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
                let latex = m.get("latex").and_then(Value::as_str).unwrap_or("");
                let text = crate::math::display_text(latex, &crate::math::MathSettings::default())
                    .unwrap_or_else(|_| latex.to_owned());
                self.glyphs.paragraph(
                    c,
                    o.x + 4.0,
                    o.y + 4.0,
                    o.w - 8.0,
                    size,
                    &color,
                    &text,
                    "ltr",
                );
            }
            ObjectKind::Graph => graph_ops(c, &m, o.x, o.y, o.w, h),
            ObjectKind::Unknown => {
                c.rect(
                    o.x,
                    o.y,
                    o.w,
                    h,
                    Some(("#B0B0B0FF", 0.5)),
                    Some("#EEEEEEFF"),
                );
            }
        }
        c.ops.push_str("Q\n");
    }

    /// Page `id` of an export of `pages`.
    fn page(&mut self, id: &PageId, pages: &[PageId], opts: &PdfOptions) -> Result<PageOut> {
        let summary = self.book.page_summary(id)?;
        let editor = self.book.open_editor(id)?;
        let ed = editor.lock().unwrap_or_else(|e| e.into_inner());
        let wanted: Option<HashSet<String>> =
            (!opts.layers.is_empty()).then(|| opts.layers.iter().map(|l| l.to_string()).collect());
        let layer_ok = |layer: &str| {
            let id = LayerId::parse(layer).unwrap_or_else(|_| LayerId::main());
            let state = ed.layer_state(&id);
            match &wanted {
                Some(set) => set.contains(layer) && !state.deleted,
                None => state.visible && !state.deleted,
            }
        };
        // Folded sticky notes export open, with their ink (PAG-26).
        let views: Vec<_> = ed
            .strokes_unfolded()
            .into_iter()
            .filter(|v| layer_ok(v.layer.as_str()))
            .filter(|v| {
                opts.tape
                    || ed
                        .stroke(&v.id)
                        .is_none_or(|s| kind_of(s) != StrokeKind::Tape)
            })
            .collect();
        let objects: Vec<_> = ed
            .objects()
            .into_iter()
            .filter(|o| layer_ok(&o.layer))
            .collect();
        let board = summary.kind == crate::whiteboard::SIZE;
        let (origin, width, height) = if board {
            let mut b: Option<[f64; 4]> = None;
            let mut grow = |r: [f64; 4]| {
                b = Some(match b {
                    None => r,
                    Some(b) => [
                        b[0].min(r[0]),
                        b[1].min(r[1]),
                        b[2].max(r[2]),
                        b[3].max(r[3]),
                    ],
                });
            };
            for v in &views {
                grow(v.bbox);
            }
            for o in &objects {
                grow(crate::edit::view_bbox(o));
            }
            let b = b.unwrap_or([0.0, 0.0, 595.28, 841.89]);
            (
                (b[0] - BOARD_MARGIN, b[1] - BOARD_MARGIN),
                b[2] - b[0] + 2.0 * BOARD_MARGIN,
                b[3] - b[1] + 2.0 * BOARD_MARGIN,
            )
        } else {
            ((0.0, 0.0), summary.width, summary.height)
        };
        let mut c = Canvas {
            ops: String::new(),
            alphas: BTreeSet::new(),
            images: Vec::new(),
        };
        let _ = writeln!(
            c.ops,
            "1 0 0 -1 {} {} cm",
            num(-origin.0),
            num(height + origin.1)
        );
        if !board {
            c.rect(0.0, 0.0, width, height, None, Some("#FFFFFFFF"));
        }
        let mut art = None;
        if !board && opts.template {
            art = self.book.template_art(id);
            match &art {
                Some(art) => {
                    c.art(art);
                    for t in &art.texts {
                        let upm = font::metrics().units_per_em;
                        let w = f64::from(font::width(&t.text)) * t.size / upm;
                        let left = match (t.align.as_str(), t.rtl) {
                            ("center", _) => t.x - w / 2.0,
                            ("end", false) | ("start", true) => t.x - w,
                            _ => t.x,
                        };
                        let color = if t.weight >= 600 {
                            "#1A1A1AFF"
                        } else {
                            "#4A4A4AFF"
                        };
                        self.glyphs
                            .text(&mut c, left, t.y, t.size, color, &t.text, t.rtl);
                    }
                }
                None => draw_template(&mut c, ed.template(), width, height, ed.is_rtl()),
            }
        }
        let order = ed.draw_order(&views, &objects);
        for d in &order {
            match d {
                Drawable::Stroke(v) => {
                    if let Some(fill) = &v.fill_color {
                        c.fill_polygon(&v.fill_outline, fill, 1.0);
                    }
                    if v.style.tool == crate::ink::Tool::Pencil {
                        let seed = grain::grain_seed(&v.id);
                        c.fill_grain(&v.outline, v.bbox, v.style.color.as_str(), v.opacity, seed);
                    } else if v.style.tool == crate::ink::Tool::Watercolor {
                        // The editor's paint: a scaled stroke paints as wide as it is drawn.
                        let paint = ed
                            .watercolor_paint(&v.id, watercolor::Surface::default())
                            .unwrap_or_else(|| {
                                watercolor::paint(
                                    &v.style,
                                    v.id.as_str(),
                                    &v.outline,
                                    watercolor::Surface::default(),
                                )
                            });
                        c.watercolor(&v.outline, v.bbox, &paint);
                    } else {
                        c.fill_polygon(&v.outline, v.style.color.as_str(), v.opacity);
                    }
                }
                Drawable::Object(o) => self.object(&mut c, o),
            }
        }
        let dir = self.book.dir();
        let size = (!board).then_some((width, height));
        let shown = (opts.recognized_text || opts.links)
            .then(|| ShownPage::new(&ed, &order, art.as_ref(), size));
        if let Some(shown) = shown.as_ref().filter(|_| opts.recognized_text) {
            let path = crate::recognize::files::text_path(&dir, id);
            if let Ok(Some(file)) = crate::recognize::files::read_text(&path) {
                for word in shown.words(&file) {
                    self.glyphs.hidden_text(&mut c, word.bbox, &word.text);
                }
            }
        }
        // Link areas in PDF user space: the page is drawn y down from `origin`.
        let to_pdf = |x: f64, y: f64| (x - origin.0, height + origin.1 - y);
        let links = if let Some(shown) = shown.filter(|_| opts.links) {
            let name = dir.file_stem().unwrap_or_default().to_string_lossy();
            objects
                .iter()
                .filter(|o| matches!(o.kind, ObjectKind::Link | ObjectKind::LinkCard))
                .filter_map(|o| {
                    let target = pdf_link(o.link.as_deref()?, &name, pages)?;
                    let h = if o.h > 0.0 { o.h } else { 24.0 };
                    if !shown.sees_link(&o.id, &[o.x, o.y, o.x + o.w, o.y + h]) {
                        return None;
                    }
                    let (x0, y1) = to_pdf(o.x, o.y);
                    let (x1, y0) = to_pdf(o.x + o.w, o.y + h);
                    Some(([x0, y0, x1, y1], target))
                })
                .collect()
        } else {
            Vec::new()
        };
        Ok(PageOut {
            width,
            height,
            rotation: if board { 0 } else { summary.rotation },
            canvas: c,
            links,
        })
    }
}

/// The objects of the font in a file: the font, its descendant, the
/// descriptor, the subset and the `/ToUnicode` map.
type FontIds = (usize, usize, usize, usize, usize);

/// Writes the bundled font with the glyphs in `used`.
fn write_font(w: &mut Writer, ids: FontIds, used: &BTreeMap<u16, String>) -> Result<()> {
    let (type0, cid, descriptor, file, cmap) = ids;
    let metrics = font::metrics();
    let upm = metrics.units_per_em;
    let gids: BTreeSet<u16> = used.keys().copied().collect();
    let base = format!("INKSTD+{}", font::NAME);
    w.object(
        type0,
        &format!(
            "<< /Type /Font /Subtype /Type0 /BaseFont /{base} /Encoding /Identity-H \
             /DescendantFonts [{cid} 0 R] /ToUnicode {cmap} 0 R >>"
        ),
    );
    let k = 1000.0 / upm;
    let mut widths = String::new();
    for g in &gids {
        let _ = write!(widths, "{g} [{}] ", num(f64::from(font::advance(*g)) * k));
    }
    w.object(
        cid,
        &format!(
            "<< /Type /Font /Subtype /CIDFontType2 /BaseFont /{base} \
             /CIDSystemInfo << /Registry (Adobe) /Ordering (Identity) /Supplement 0 >> \
             /FontDescriptor {descriptor} 0 R /DW 0 /W [{}] /CIDToGIDMap /Identity >>",
            widths.trim_end()
        ),
    );
    let bb = metrics.bbox.map(|v| num(f64::from(v) * k));
    w.object(
        descriptor,
        &format!(
            "<< /Type /FontDescriptor /FontName /{base} /Flags 32 /FontBBox [{}] \
             /ItalicAngle 0 /Ascent {} /Descent {} /CapHeight {} /StemV 80 /FontFile2 {file} 0 R >>",
            bb.join(" "),
            num(f64::from(metrics.ascent) * k),
            num(f64::from(metrics.descent) * k),
            num(f64::from(metrics.cap_height) * k),
        ),
    );
    let font_bytes = font::subset(&gids)
        .ok_or_else(|| Error::InvalidArgument("the bundled font could not be subset".into()))?;
    w.stream(
        file,
        &format!(" /Length1 {}", font_bytes.len()),
        &font_bytes,
    );
    w.stream(cmap, "", to_unicode(used).as_bytes());
    Ok(())
}

/// The recognized words of one page of a PDF, for an export that can be
/// searched: each with its box `[x0, y0, x1, y1]` in visible page points
/// (y down) on a page of `width` by `height`.
#[cfg(feature = "pdfium")]
pub(crate) struct HiddenPage {
    /// The page of the PDF, from 0.
    pub page: u32,
    pub width: f64,
    pub height: f64,
    pub words: Vec<([f64; 4], String)>,
}

/// A PDF with a page per entry of `pages` that holds only its words, as
/// invisible text: the document export draws them over the PDF's own pages.
/// `None` when there is nothing to draw.
#[cfg(feature = "pdfium")]
pub(crate) fn hidden_text_pdf(pages: &[HiddenPage]) -> Result<Option<Vec<u8>>> {
    let mut glyphs = Glyphs::default();
    let mut canvases = Vec::new();
    for page in pages {
        let mut c = Canvas {
            ops: format!("1 0 0 -1 0 {} cm\n", num(page.height)),
            alphas: BTreeSet::new(),
            images: Vec::new(),
        };
        for (bbox, word) in &page.words {
            glyphs.hidden_text(&mut c, *bbox, word);
        }
        canvases.push(c);
    }
    if glyphs.used.is_empty() {
        return Ok(None);
    }
    let mut w = Writer::new();
    let (catalog, pages_id, info) = (w.reserve(), w.reserve(), w.reserve());
    let font = (
        w.reserve(),
        w.reserve(),
        w.reserve(),
        w.reserve(),
        w.reserve(),
    );
    let alphas: BTreeSet<u16> = canvases
        .iter()
        .flat_map(|c| c.alphas.iter().copied())
        .collect();
    let gs_ids: BTreeMap<u16, usize> = alphas.iter().map(|a| (*a, w.reserve())).collect();
    let ids: Vec<(usize, usize)> = pages.iter().map(|_| (w.reserve(), w.reserve())).collect();
    w.object(
        catalog,
        &format!("<< /Type /Catalog /Pages {pages_id} 0 R >>"),
    );
    let kids: Vec<String> = ids.iter().map(|(p, _)| format!("{p} 0 R")).collect();
    w.object(
        pages_id,
        &format!(
            "<< /Type /Pages /Kids [{}] /Count {} >>",
            kids.join(" "),
            ids.len()
        ),
    );
    w.object(info, "<< /Producer (Inkstead) >>");
    write_font(&mut w, font, &glyphs.used)?;
    let mut gs = String::new();
    for (a, id) in &gs_ids {
        let v = num(f64::from(*a) / 100.0);
        w.object(*id, &format!("<< /Type /ExtGState /ca {v} /CA {v} >>"));
        let _ = write!(gs, " /GS{a} {id} 0 R");
    }
    for ((page, c), (id, contents)) in pages.iter().zip(&canvases).zip(&ids) {
        w.object(
            *id,
            &format!(
                "<< /Type /Page /Parent {pages_id} 0 R /MediaBox [0 0 {} {}] /Resources \
                 << /Font << /F1 {} 0 R >> /ExtGState <<{gs} >> >> /Contents {contents} 0 R >>",
                num(page.width),
                num(page.height),
                font.0
            ),
        );
        w.stream(*contents, "", c.ops.as_bytes());
    }
    Ok(Some(w.finish(catalog, info)))
}

/// What an image export takes: one PNG per chosen page (flow 13, Format: Images).
#[derive(Clone, Debug)]
pub struct ImageOptions {
    /// Pages in this order; empty for every page.
    pub pages: Vec<PageId>,
    /// Layers to include; empty for the layers visible on each page.
    pub layers: Vec<LayerId>,
    pub tape: bool,
    pub template: bool,
    /// Dots per inch; 300 when 0.
    pub dpi: u32,
}

impl Default for ImageOptions {
    fn default() -> Self {
        ImageOptions {
            pages: Vec::new(),
            layers: Vec::new(),
            tape: false,
            template: true,
            dpi: 300,
        }
    }
}

impl Notebook {
    /// `wanted` in their order, the live pages among them; every page when
    /// `wanted` is empty. Refused when none is left.
    fn chosen_pages(&self, wanted: &[PageId]) -> Result<Vec<PageId>> {
        let live: Vec<PageId> = self.pages().into_iter().map(|p| p.id).collect();
        let pages: Vec<PageId> = if wanted.is_empty() {
            live
        } else {
            wanted
                .iter()
                .filter(|p| live.contains(p))
                .cloned()
                .collect()
        };
        if pages.is_empty() {
            return Err(Error::InvalidArgument("no pages to export".into()));
        }
        Ok(pages)
    }

    /// One PNG of each chosen page, drawn only for those pages, with the
    /// chosen layers, tape and template.
    pub fn page_pngs_with(&self, opts: &ImageOptions) -> Result<Vec<Vec<u8>>> {
        let dpi = if opts.dpi == 0 {
            300
        } else {
            opts.dpi.clamp(36, 1200)
        };
        // The page SVG is in pt; resvg takes pt as 4/3 px, at 96 px per inch.
        let scale = dpi as f32 / 96.0;
        let dir = self.dir();
        let mut out = Vec::new();
        for (n, id) in self.chosen_pages(&opts.pages)?.iter().enumerate() {
            let editor = self.open_editor(id)?;
            let svg = editor.lock().unwrap_or_else(|e| e.into_inner()).export_svg(
                &opts.layers,
                opts.tape,
                opts.template,
            );
            let png = crate::render::svg_to_png_in(&svg, scale, Some(&dir));
            if png.is_empty() {
                return Err(Error::InvalidArgument(format!(
                    "page {} is too large for a PNG at {dpi} dpi",
                    n + 1
                )));
            }
            out.push(png);
        }
        Ok(out)
    }

    /// Writes [`Notebook::page_pngs_with`] into `dest_dir` as "Title 1.png",
    /// "Title 2.png", … (a taken name gets " (2)") and returns the files.
    pub fn export_pngs(
        &self,
        dest_dir: &Path,
        opts: &ImageOptions,
    ) -> Result<Vec<std::path::PathBuf>> {
        std::fs::create_dir_all(dest_dir).at(dest_dir)?;
        let pngs = self.page_pngs_with(opts)?;
        let stem = crate::util::safe_file_stem(&self.title());
        let width = pngs.len().to_string().len();
        let mut out = Vec::new();
        for (i, png) in pngs.iter().enumerate() {
            let name = format!("{stem} {:0width$}", i + 1);
            let dest = dest_dir.join(crate::util::unique_name(dest_dir, &name, ".png")?);
            crate::util::write_atomic(&dest, png)?;
            out.push(dest);
        }
        Ok(out)
    }

    /// The size in bytes of the PDF these options write, written to memory
    /// only, for "About 12 MB" beside Make.
    pub fn estimate_pdf_size(&self, opts: &PdfOptions) -> Result<u64> {
        Ok(self.pdf_bytes(opts)?.len() as u64)
    }

    /// The size of an image export, estimated from its first page: that
    /// page's PNG times the number of pages.
    pub fn estimate_png_size(&self, opts: &ImageOptions) -> Result<u64> {
        let pages = self.chosen_pages(&opts.pages)?;
        let first = ImageOptions {
            pages: vec![pages[0].clone()],
            ..opts.clone()
        };
        let png = self.page_pngs_with(&first)?;
        Ok(png.first().map_or(0, |p| p.len() as u64) * pages.len() as u64)
    }

    /// Writes a vector PDF of the notebook to `dest`.
    pub fn export_pdf(&self, dest: &Path, opts: &PdfOptions) -> Result<()> {
        let bytes = self.pdf_bytes(opts)?;
        crate::util::write_atomic(dest, &bytes)
    }

    /// The PDF of [`Notebook::export_pdf`] as bytes.
    pub fn pdf_bytes(&self, opts: &PdfOptions) -> Result<Vec<u8>> {
        let pages = self.chosen_pages(&opts.pages)?;
        let mut ctx = Ctx {
            book: self,
            glyphs: Glyphs::default(),
            images: Vec::new(),
            image_names: HashMap::new(),
        };
        let mut outs = Vec::new();
        for p in &pages {
            outs.push(ctx.page(p, &pages, opts)?);
        }

        let mut w = Writer::new();
        let catalog = w.reserve();
        let pages_id = w.reserve();
        let info = w.reserve();
        let has_text = !ctx.glyphs.used.is_empty();
        let font_ids = has_text.then(|| {
            (
                w.reserve(),
                w.reserve(),
                w.reserve(),
                w.reserve(),
                w.reserve(),
            )
        });
        let image_ids: Vec<(usize, Option<usize>)> = ctx
            .images
            .iter()
            .map(|img| (w.reserve(), img.alpha.as_ref().map(|_| w.reserve())))
            .collect();
        let alphas: BTreeSet<u16> = outs
            .iter()
            .flat_map(|o| o.canvas.alphas.iter().copied())
            .collect();
        let gs_ids: BTreeMap<u16, usize> = alphas.iter().map(|a| (*a, w.reserve())).collect();
        let page_ids: Vec<(usize, usize)> =
            outs.iter().map(|_| (w.reserve(), w.reserve())).collect();
        let annot_ids: Vec<Vec<usize>> = outs
            .iter()
            .map(|o| o.links.iter().map(|_| w.reserve()).collect())
            .collect();

        // Outline (bookmarks).
        let items: Vec<crate::outline::OutlineItem> = if opts.bookmarks {
            self.outline()
                .into_iter()
                .filter(|i| pages.iter().any(|p| p.as_str() == i.page_id))
                .collect()
        } else {
            Vec::new()
        };
        let outline_root = (!items.is_empty()).then(|| w.reserve());
        let item_ids: Vec<usize> = items.iter().map(|_| w.reserve()).collect();

        let mut cat = format!("<< /Type /Catalog /Pages {pages_id} 0 R");
        if let Some(root) = outline_root {
            let _ = write!(cat, " /Outlines {root} 0 R /PageMode /UseOutlines");
        }
        cat.push_str(" >>");
        w.object(catalog, &cat);
        let kids: Vec<String> = page_ids.iter().map(|(p, _)| format!("{p} 0 R")).collect();
        w.object(
            pages_id,
            &format!(
                "<< /Type /Pages /Kids [{}] /Count {} >>",
                kids.join(" "),
                page_ids.len()
            ),
        );
        w.object(
            info,
            &format!(
                "<< /Title {} /Producer (Inkstead) /Creator (Inkstead) >>",
                utf16_hex(self.title().trim())
            ),
        );

        if let Some(ids) = font_ids {
            write_font(&mut w, ids, &ctx.glyphs.used)?;
        }

        // Pictures.
        for (img, (id, smask)) in ctx.images.iter().zip(&image_ids) {
            let cs = if img.gray {
                "/DeviceGray"
            } else {
                "/DeviceRGB"
            };
            let mut dict = format!(
                " /Type /XObject /Subtype /Image /Width {} /Height {} /ColorSpace {cs} /BitsPerComponent 8",
                img.width, img.height
            );
            if let Some(m) = smask {
                let _ = write!(dict, " /SMask {m} 0 R");
            }
            match &img.jpeg {
                Some(j) => w.raw_stream(*id, &format!("{dict} /Filter /DCTDecode"), j),
                None => w.stream(*id, &dict, &img.pixels),
            }
            if let (Some(m), Some(a)) = (smask, &img.alpha) {
                w.stream(
                    *m,
                    &format!(
                        " /Type /XObject /Subtype /Image /Width {} /Height {} /ColorSpace /DeviceGray /BitsPerComponent 8",
                        img.width, img.height
                    ),
                    a,
                );
            }
        }
        for (a, id) in &gs_ids {
            let v = num(f64::from(*a) / 100.0);
            w.object(*id, &format!("<< /Type /ExtGState /ca {v} /CA {v} >>"));
        }

        // Pages.
        for (((page, contents), out), annots) in page_ids.iter().zip(&outs).zip(&annot_ids) {
            let mut res = String::from("<<");
            if let Some((type0, ..)) = font_ids {
                let _ = write!(res, " /Font << /F1 {type0} 0 R >>");
            }
            if !out.canvas.alphas.is_empty() {
                res.push_str(" /ExtGState <<");
                for a in &out.canvas.alphas {
                    let _ = write!(res, " /GS{a} {} 0 R", gs_ids[a]);
                }
                res.push_str(" >>");
            }
            if !out.canvas.images.is_empty() {
                res.push_str(" /XObject <<");
                for name in &out.canvas.images {
                    if let Some(i) = name
                        .strip_prefix("Im")
                        .and_then(|n| n.parse::<usize>().ok())
                    {
                        let _ = write!(res, " /{name} {} 0 R", image_ids[i].0);
                    }
                }
                res.push_str(" >>");
            }
            res.push_str(" >>");
            let annot_refs = if annots.is_empty() {
                String::new()
            } else {
                let refs: Vec<String> = annots.iter().map(|a| format!("{a} 0 R")).collect();
                format!(" /Annots [{}]", refs.join(" "))
            };
            w.object(
                *page,
                &format!(
                    "<< /Type /Page /Parent {pages_id} 0 R /MediaBox [0 0 {} {}]{}{annot_refs} /Resources {res} /Contents {contents} 0 R >>",
                    num(out.width),
                    num(out.height),
                    if out.rotation == 0 {
                        String::new()
                    } else {
                        format!(" /Rotate {}", out.rotation)
                    }
                ),
            );
            w.stream(*contents, "", out.canvas.ops.as_bytes());
            for ((rect, target), id) in out.links.iter().zip(annots) {
                let action = match target {
                    PdfLink::Web(address) => {
                        format!("/A << /S /URI /URI {} >>", pdf_string(address))
                    }
                    PdfLink::Page(page) => {
                        // Always there: a link only goes to one of `pages`.
                        let Some(i) = pages.iter().position(|p| p == page) else {
                            continue;
                        };
                        format!(
                            "/Dest [{} 0 R /XYZ 0 {} null]",
                            page_ids[i].0,
                            num(outs[i].height)
                        )
                    }
                };
                w.object(
                    *id,
                    &format!(
                        "<< /Type /Annot /Subtype /Link /Rect [{} {} {} {}] /Border [0 0 0] \
                         {action} >>",
                        num(rect[0]),
                        num(rect[1]),
                        num(rect[2]),
                        num(rect[3])
                    ),
                );
            }
        }

        // Bookmarks: a tree by `parent`, in outline order.
        if let Some(root) = outline_root {
            let index_of = |id: &str| items.iter().position(|i| i.id == id);
            let parent_of =
                |i: usize| -> Option<usize> { items[i].parent.as_deref().and_then(index_of) };
            let children = |p: Option<usize>| -> Vec<usize> {
                (0..items.len()).filter(|i| parent_of(*i) == p).collect()
            };
            fn count(i: usize, kids: &dyn Fn(Option<usize>) -> Vec<usize>) -> usize {
                kids(Some(i)).iter().map(|k| 1 + count(*k, kids)).sum()
            }
            let top = children(None);
            let total: usize = top.iter().map(|t| 1 + count(*t, &children)).sum();
            w.object(
                root,
                &format!(
                    "<< /Type /Outlines /First {} 0 R /Last {} 0 R /Count {total} >>",
                    item_ids[top[0]],
                    item_ids[*top.last().unwrap_or(&top[0])]
                ),
            );
            for (i, item) in items.iter().enumerate() {
                let parent = parent_of(i).map_or(root, |p| item_ids[p]);
                let siblings = children(parent_of(i));
                let pos = siblings.iter().position(|s| *s == i).unwrap_or(0);
                let page_index = pages
                    .iter()
                    .position(|p| p.as_str() == item.page_id)
                    .unwrap_or(0);
                let out = &outs[page_index];
                let top_y = out.height - item.y;
                let mut d = format!(
                    "<< /Title {} /Parent {parent} 0 R /Dest [{} 0 R /XYZ 0 {} null]",
                    utf16_hex(&item.title),
                    page_ids[page_index].0,
                    num(top_y)
                );
                if pos > 0 {
                    let _ = write!(d, " /Prev {} 0 R", item_ids[siblings[pos - 1]]);
                }
                if let Some(next) = siblings.get(pos + 1) {
                    let _ = write!(d, " /Next {} 0 R", item_ids[*next]);
                }
                let kids = children(Some(i));
                if let (Some(first), Some(last)) = (kids.first(), kids.last()) {
                    let _ = write!(
                        d,
                        " /First {} 0 R /Last {} 0 R /Count {}",
                        item_ids[*first],
                        item_ids[*last],
                        count(i, &children)
                    );
                }
                d.push_str(" >>");
                w.object(item_ids[i], &d);
            }
        }
        Ok(w.finish(catalog, info))
    }
}

#[cfg(test)]
pub(crate) mod tests {
    use super::*;

    #[test]
    fn a_picture_is_decoded_up_to_a_pixel_budget() {
        assert!(png_fits(8192, 8192));
        assert!(png_fits(16384, 4096));
        assert!(!png_fits(16384, 4097));
        assert!(!png_fits(16384, 16384));
        assert!(!png_fits(0, 10));
        // A header that declares more than the budget is no picture, before anything is
        // inflated.
        let mut png = b"\x89PNG\r\n\x1a\n".to_vec();
        let mut ihdr = Vec::new();
        ihdr.extend_from_slice(&16384u32.to_be_bytes());
        ihdr.extend_from_slice(&16384u32.to_be_bytes());
        ihdr.extend_from_slice(&[8, 6, 0, 0, 0]);
        png.extend_from_slice(&(ihdr.len() as u32).to_be_bytes());
        png.extend_from_slice(b"IHDR");
        png.extend_from_slice(&ihdr);
        png.extend_from_slice(&[0; 4]);
        png.extend_from_slice(&0u32.to_be_bytes());
        png.extend_from_slice(b"IEND");
        png.extend_from_slice(&[0; 4]);
        assert!(decode_png(&png).is_none());
    }
    use crate::Library;
    use crate::edit::pen::{CommitOptions, PenExtras};
    use crate::ink::{Color, InkPoint, StrokeStyle, Tool};

    /// Every content stream of a PDF, inflated.
    pub(crate) fn contents(pdf: &[u8]) -> Vec<String> {
        let mut out = Vec::new();
        let mut i = 0;
        while let Some(at) = find(&pdf[i..], b"stream\n") {
            let start = i + at + 7;
            // "endstream" of the stream before is not the start of one.
            if i + at >= 3 && &pdf[i + at - 3..i + at] == b"end" {
                i = start;
                continue;
            }
            let Some(end) = find(&pdf[start..], b"\nendstream") else {
                break;
            };
            let data = &pdf[start..start + end];
            let mut s = Vec::new();
            if flate2::read::ZlibDecoder::new(data)
                .read_to_end(&mut s)
                .is_ok()
            {
                out.push(String::from_utf8_lossy(&s).into_owned());
            }
            i = start + end;
        }
        out
    }

    fn find(h: &[u8], n: &[u8]) -> Option<usize> {
        h.windows(n.len()).position(|w| w == n)
    }

    #[test]
    fn image_crop_and_flips_are_read() {
        let m = |j: &str| serde_json::from_str::<serde_json::Map<String, Value>>(j).unwrap();
        assert_eq!(
            image_crop(&m(r#"{"crop":[0.5,0,0.5,1]}"#)),
            Some([0.5, 0.0, 0.5, 1.0])
        );
        assert_eq!(image_crop(&m(r#"{"crop":[0,0,1,1]}"#)), None);
        assert_eq!(image_crop(&m(r#"{"crop":[0.6,0,0.6,1]}"#)), None);
        assert_eq!(
            image_flips(&m(r#"{"flipH":true,"flipV":true}"#)),
            (true, true)
        );
        assert_eq!(
            image_flips(&m(r#"{"flip":true,"flipH":true}"#)),
            (false, false)
        );
        assert_eq!(image_flips(&m(r#"{"flip":true}"#)), (true, false));
    }

    fn grain_canvas() -> Canvas {
        Canvas {
            ops: String::new(),
            alphas: BTreeSet::new(),
            images: Vec::new(),
        }
    }

    /// Pencil T3: the PDF draws the same grain cells as the core's
    /// reference values, in eighths of the stroke's opacity.
    #[test]
    fn the_pdf_grain_is_the_cores_grain() {
        let seed = grain::seed_of("s-test");
        assert_eq!(seed, 0xf529_8b5d);
        let mut c = grain_canvas();
        // A 1 × 1 pt square: four cells.
        c.fill_grain(
            &[0.0, 0.0, 1.0, 0.0, 1.0, 1.0, 0.0, 1.0],
            [0.0, 0.0, 1.0, 1.0],
            "#000000FF",
            1.0,
            seed,
        );
        // The reference cells (0, 0), (0.5, 0) and (0, 0.5) are 0.242,
        // 0.467 and 0.721: 2, 4 and 6 eighths.
        assert!(
            c.ops.starts_with("q 0 0 m 1 0 l 1 1 l 0 1 l h W n"),
            "{}",
            c.ops
        );
        assert!(c.ops.contains("/GS25 gs\n0 0 0.5 0.5 re"), "{}", c.ops);
        assert!(c.ops.contains("/GS50 gs\n0.5 0 0.5 0.5 re"), "{}", c.ops);
        assert!(c.ops.contains("/GS75 gs\n0 0.5 0.5 0.5 re"), "{}", c.ops);
        // No cell right of the square, though its edge touches column 2.
        assert!(!c.ops.contains("1 0 0.5 0.5 re"), "{}", c.ops);
        assert!(c.ops.trim_end().ends_with('Q'));
        // Half the opacity halves every level.
        let mut half = grain_canvas();
        half.fill_grain(
            &[0.0, 0.0, 1.0, 0.0, 1.0, 1.0, 0.0, 1.0],
            [0.0, 0.0, 1.0, 1.0],
            "#000000FF",
            0.5,
            seed,
        );
        assert!(
            half.ops.contains("/GS13 gs\n0 0 0.5 0.5 re"),
            "{}",
            half.ops
        );
    }

    /// Only the cells under the outline are written: a thin diagonal line
    /// has far fewer cells than its box.
    #[test]
    fn the_pdf_grain_follows_the_outline() {
        let seed = grain::seed_of("s-diagonal");
        let mut c = grain_canvas();
        let line = [0.0, 0.0, 2.0, 0.0, 102.0, 100.0, 100.0, 100.0];
        c.fill_grain(&line, [0.0, 0.0, 102.0, 100.0], "#000000FF", 1.0, seed);
        let cells: f64 = c
            .ops
            .split(" re")
            .filter_map(|r| r.split_whitespace().rev().nth(1)?.parse::<f64>().ok())
            .map(|w| w / grain::CELL_PT)
            .sum();
        let in_box = 204.0 * 200.0;
        assert!(cells > 200.0 * 4.0 * 0.8, "{cells} cells");
        assert!(cells < in_box / 20.0, "{cells} of {in_box} cells");
    }

    /// A pencil stroke goes into the PDF with its grain; a ballpoint stroke
    /// is a plain fill.
    #[test]
    fn pencil_strokes_carry_their_grain_into_the_pdf() {
        let dir = tempfile::tempdir().unwrap();
        let lib = Library::open(dir.path()).unwrap();
        let summary = lib.create_notebook("Sketches").unwrap();
        let book = lib
            .open_notebook(&crate::NotebookId::parse(&summary.id).unwrap())
            .unwrap();
        let page = book.pages()[0].id.clone();
        let content = |book: &crate::Notebook| {
            let pdf = book.pdf_bytes(&PdfOptions::default()).unwrap();
            contents(&pdf)
                .into_iter()
                .find(|c| c.contains(" cm"))
                .unwrap()
        };
        {
            let editor = book.open_editor(&page).unwrap();
            let mut ed = editor.lock().unwrap();
            let pen = StrokeStyle::for_pen(Tool::Ballpoint, Color::rgba(0, 0, 0, 255), 2.0);
            ed.add_stroke(pen, crate::edit::tests::horizontal(100.0))
                .unwrap();
            ed.save().unwrap();
        }
        assert!(!content(&book).contains("W n"), "a ballpoint has no grain");
        {
            let editor = book.open_editor(&page).unwrap();
            let mut ed = editor.lock().unwrap();
            let pencil = StrokeStyle::for_pen(Tool::Pencil, Color::rgba(0, 0, 0, 255), 2.0);
            ed.add_stroke(pencil, crate::edit::tests::horizontal(200.0))
                .unwrap();
            ed.save().unwrap();
        }
        let text = content(&book);
        assert!(text.contains("h W n"), "the pencil's outline is a clip");
        assert!(
            text.matches(" re ").count() > 50,
            "the pencil's grain cells"
        );
    }

    /// PEN-34: a watercolor stroke in the PDF has its see-through body,
    /// its rim and pools clipped to the outline, and the paper texture as
    /// cells; with the texture off there are no cells.
    #[test]
    fn a_watercolor_stroke_has_its_rim_pools_and_paper_in_the_pdf() {
        let dir = tempfile::tempdir().unwrap();
        let lib = Library::open(dir.path()).unwrap();
        let summary = lib.create_notebook("Paint").unwrap();
        let book = lib
            .open_notebook(&crate::NotebookId::parse(&summary.id).unwrap())
            .unwrap();
        let page = book.pages()[0].id.clone();
        let content = |book: &crate::Notebook| {
            let pdf = book.pdf_bytes(&PdfOptions::default()).unwrap();
            contents(&pdf)
                .into_iter()
                .find(|c| c.contains(" cm"))
                .unwrap()
        };
        let add = |texture: bool| {
            let editor = book.open_editor(&page).unwrap();
            let mut ed = editor.lock().unwrap();
            let mut style =
                StrokeStyle::for_pen(Tool::Watercolor, Color::rgba(40, 110, 200, 255), 24.0);
            style.brush.extra.insert("texture".into(), texture.into());
            ed.add_stroke(style, crate::edit::tests::horizontal(200.0))
                .unwrap();
            ed.save().unwrap();
        };
        add(false);
        let flat = content(&book);
        assert!(flat.contains("h W n"), "the rim is clipped to the outline");
        assert!(flat.contains(" c "), "the pools are discs");
        assert!(flat.contains("RG"), "the rim is stroked");
        // The page itself draws a rectangle or two; the paper adds many.
        let without = flat.matches(" re ").count();
        assert!(without <= 2, "no paper with the texture off: {without}");
        add(true);
        assert!(
            content(&book).matches(" re ").count() > without + 20,
            "the paper's cells"
        );
    }

    /// PEN-34 T8: a scaled watercolor stroke exports as wide as it is drawn: its bleed and rim
    /// scale with it, as on screen (the editor's paint), not at the pen's width.
    #[test]
    fn a_scaled_watercolor_stroke_exports_its_scaled_paint() {
        let dir = tempfile::tempdir().unwrap();
        let lib = Library::open(dir.path()).unwrap();
        let summary = lib.create_notebook("Paint").unwrap();
        let book = lib
            .open_notebook(&crate::NotebookId::parse(&summary.id).unwrap())
            .unwrap();
        let page = book.pages()[0].id.clone();
        let bleed = |book: &crate::Notebook| -> f64 {
            let pdf = book.pdf_bytes(&PdfOptions::default()).unwrap();
            let c = contents(&pdf)
                .into_iter()
                .find(|c| c.contains(" cm"))
                .unwrap();
            c.lines()
                .filter_map(|l| l.strip_suffix(" w 1 j S Q"))
                .filter_map(|l| l.rsplit(' ').next()?.parse::<f64>().ok())
                .fold(0.0, f64::max)
        };
        let id = {
            let editor = book.open_editor(&page).unwrap();
            let mut ed = editor.lock().unwrap();
            let style =
                StrokeStyle::for_pen(Tool::Watercolor, Color::rgba(40, 110, 200, 255), 24.0);
            let id = ed
                .add_stroke(style, crate::edit::tests::horizontal(200.0))
                .unwrap()
                .id;
            ed.save().unwrap();
            id
        };
        let before = bleed(&book);
        assert!(before > 0.0);
        {
            let editor = book.open_editor(&page).unwrap();
            let mut ed = editor.lock().unwrap();
            ed.transform(&[id], &[2.0, 0.0, 0.0, 2.0, 0.0, 0.0]);
            ed.save().unwrap();
        }
        let after = bleed(&book);
        assert!(
            (after / before - 2.0).abs() < 0.05,
            "bleed {before} → {after}"
        );
    }

    #[test]
    fn a_ten_cm_ruler_line_is_ten_cm_in_the_pdf() {
        let dir = tempfile::tempdir().unwrap();
        let lib = Library::open(dir.path()).unwrap();
        let summary = lib.create_notebook("Geometry").unwrap();
        let book = lib
            .open_notebook(&crate::NotebookId::parse(&summary.id).unwrap())
            .unwrap();
        let page = book.pages()[0].id.clone();
        let cm = crate::measure::PT_PER_CM;
        {
            let editor = book.open_editor(&page).unwrap();
            let mut ed = editor.lock().unwrap();
            let pen = StrokeStyle::for_pen(Tool::Ballpoint, Color::rgba(0, 0, 0, 255), 1.0);
            let pts: Vec<InkPoint> = (0..=50)
                .map(|i| InkPoint::new(100.0 + f64::from(i) * cm * 10.0 / 50.0, 300.5, i * 10))
                .collect();
            let opts = CommitOptions {
                ruler: Some(crate::measure::RulerPose {
                    kind: "ruler".into(),
                    x: 100.0,
                    y: 300.0,
                    angle_deg: 0.0,
                    scale: 1.0,
                }),
                ..Default::default()
            };
            let r = ed
                .commit_stroke(pen, &PenExtras::default(), pts, &opts)
                .unwrap();
            assert_eq!(r.kind, "ruled");
            assert!((r.length_pt - 10.0 * cm).abs() < 0.05, "{}", r.length_pt);
            ed.save().unwrap();
        }
        book.add_outline("Lines", &page, 280.0, None).unwrap();
        let pdf = book.pdf_bytes(&PdfOptions::default()).unwrap();
        let text = String::from_utf8_lossy(&pdf);
        assert!(text.contains("/MediaBox [0 0 595.28 841.89]"));
        assert!(text.contains("/Outlines"));
        let content = contents(&pdf)
            .into_iter()
            .find(|c| c.contains(" cm"))
            .unwrap();
        assert!(content.starts_with("1 0 0 -1 0 841.89 cm"));
        // The line's outline spans 10 cm plus the round caps (the pen
        // width): measured on its x extent.
        let editor = book.open_editor(&page).unwrap();
        let ed = editor.lock().unwrap();
        let v = &ed.strokes()[0];
        let span = v.bbox[2] - v.bbox[0] - v.style.width;
        assert!((span - 10.0 * cm).abs() < 0.2, "{span}");
        let first = format!(
            "{} {} m",
            num(f64::from(v.outline[0])),
            num(f64::from(v.outline[1]))
        );
        assert!(
            content.contains(&first),
            "the outline is written in page units"
        );
    }

    #[test]
    fn text_box_export_keeps_bold_and_italic() {
        let dir = tempfile::tempdir().unwrap();
        let lib = Library::open(dir.path()).unwrap();
        let summary = lib.create_notebook("Styled").unwrap();
        let book = lib
            .open_notebook(&crate::NotebookId::parse(&summary.id).unwrap())
            .unwrap();
        let page = book.pages()[0].id.clone();
        {
            let editor = book.open_editor(&page).unwrap();
            let mut ed = editor.lock().unwrap();
            ed.add_object(
                r#"{"type":"text","x":72,"y":100,"w":300,"md":"Hello **world** and *slant*"}"#,
            )
            .unwrap();
            ed.save().unwrap();
        }
        let all = contents(&book.pdf_bytes(&PdfOptions::default()).unwrap()).join("\n");
        // "world" is filled and stroked, then the mode goes back; "slant"
        // is slanted.
        assert!(all.contains("2 Tr") && all.contains("0 Tr"));
        assert!(all.contains("1 0 0.2 -1 "));
        assert!(all.contains("1 0 0 -1 "));
        // The page's SVG (SVG and PNG export) keeps them too.
        let svg = book.page_svg(&page).unwrap();
        assert!(
            svg.contains("Hello <tspan font-weight=\"bold\">world</tspan> and <tspan font-style=\"italic\">slant</tspan>"),
            "{svg}"
        );
        assert!(!svg.contains("**"));
    }

    /// A notebook with a grid page, a stroke, a link and an outline entry, for the export options.
    fn options_book(
        dir: &Path,
    ) -> (
        Library,
        std::sync::Arc<std::sync::Mutex<Notebook>>,
        PageId,
        PageId,
    ) {
        let lib = Library::open(dir).unwrap();
        let summary = lib.create_notebook("Options").unwrap();
        let shared = lib
            .open_notebook_shared(&crate::NotebookId::parse(&summary.id).unwrap())
            .unwrap();
        let (first, second) = {
            let book = shared.lock().unwrap();
            let first = book.pages()[0].id.clone();
            let second = book.insert_page(1, "grid").unwrap().id;
            let editor = book.open_editor(&second).unwrap();
            {
                let mut ed = editor.lock().unwrap();
                let red = StrokeStyle::for_pen(Tool::Ballpoint, Color::rgba(255, 0, 0, 255), 2.0);
                ed.add_stroke(red, crate::edit::tests::horizontal(100.0))
                    .unwrap();
                ed.add_object(r#"{"type":"link","x":50,"y":400,"w":200,"h":30,"link":"https://inkstead.org/a(b)"}"#)
                    .unwrap();
                ed.save().unwrap();
            }
            book.add_outline("Results", &second, 0.0, None).unwrap();
            (first, second)
        };
        (lib, shared, first, second)
    }

    #[test]
    fn the_pdf_options_choose_template_bookmarks_and_links() {
        let dir = tempfile::tempdir().unwrap();
        let (_lib, shared, _first, second) = options_book(dir.path());
        let book = shared.lock().unwrap();
        let only = |o: PdfOptions| PdfOptions {
            pages: vec![second.clone()],
            ..o
        };
        let linked = || PdfOptions {
            links: true,
            ..Default::default()
        };
        let all = book.pdf_bytes(&only(linked())).unwrap();
        let raw = String::from_utf8_lossy(&all);
        // Bookmarks, on by default, and the link; the address escaped.
        assert!(raw.contains("/Outlines"));
        assert!(raw.contains("/Subtype /Link"));
        assert!(raw.contains("(https://inkstead.org/a\\(b\\))"), "{raw}");
        // Each one off.
        let bare = book
            .pdf_bytes(&only(PdfOptions {
                bookmarks: false,
                template: false,
                ..Default::default()
            }))
            .unwrap();
        let bare_raw = String::from_utf8_lossy(&bare);
        assert!(!bare_raw.contains("/Outlines"));
        assert!(!bare_raw.contains("/Subtype /Link"));
        // Without the grid the page draws less, and keeps its ink.
        let with = contents(&all).join("\n");
        let without = contents(&bare).join("\n");
        assert!(without.len() < with.len());
        assert!(without.contains("1 0 0 rg"));
        // The hidden text is tested in shown.rs.
        // The size estimate is the size of the file.
        assert_eq!(
            book.estimate_pdf_size(&only(linked())).unwrap(),
            all.len() as u64
        );
    }

    #[test]
    fn images_are_made_for_the_chosen_pages_only() {
        let dir = tempfile::tempdir().unwrap();
        let out = tempfile::tempdir().unwrap();
        let (_lib, shared, _first, second) = options_book(dir.path());
        let book = shared.lock().unwrap();
        let opts = ImageOptions {
            pages: vec![second.clone()],
            dpi: 72,
            ..Default::default()
        };
        let files = book.export_pngs(out.path(), &opts).unwrap();
        assert_eq!(files.len(), 1);
        let png = std::fs::read(&files[0]).unwrap();
        assert!(png.starts_with(b"\x89PNG"));
        // Every page: two.
        let both = book
            .page_pngs_with(&ImageOptions {
                dpi: 72,
                ..Default::default()
            })
            .unwrap();
        assert_eq!(both.len(), 2);
        // The estimate for one page is that page's PNG.
        assert_eq!(book.estimate_png_size(&opts).unwrap(), png.len() as u64);
        // A page that isn't there leaves nothing to export.
        let gone = ImageOptions {
            pages: vec![PageId::generate()],
            ..Default::default()
        };
        assert!(book.page_pngs_with(&gone).is_err());
    }

    #[test]
    fn one_layer_export_leaves_out_the_others_and_tape() {
        let dir = tempfile::tempdir().unwrap();
        let lib = Library::open(dir.path()).unwrap();
        let summary = lib.create_notebook("Layers").unwrap();
        let book = lib
            .open_notebook(&crate::NotebookId::parse(&summary.id).unwrap())
            .unwrap();
        let page = book.pages()[0].id.clone();
        let top = book.add_layer("Answers", None).unwrap();
        let editor = book.open_editor(&page).unwrap();
        {
            let mut ed = editor.lock().unwrap();
            let red = StrokeStyle::for_pen(Tool::Ballpoint, Color::rgba(255, 0, 0, 255), 2.0);
            ed.add_stroke(red, crate::edit::tests::horizontal(100.0))
                .unwrap();
            ed.set_active_layer(LayerId::parse(&top.id).unwrap());
            let blue = StrokeStyle::for_pen(Tool::Ballpoint, Color::rgba(0, 0, 255, 255), 2.0);
            ed.add_stroke(blue, crate::edit::tests::horizontal(200.0))
                .unwrap();
            let tape = StrokeStyle::for_pen(Tool::Tape, Color::rgba(0, 255, 0, 255), 20.0);
            ed.add_stroke(tape, crate::edit::tests::horizontal(300.0))
                .unwrap();
            ed.save().unwrap();
        }
        let all = contents(
            &book
                .pdf_bytes(&PdfOptions {
                    tape: true,
                    ..Default::default()
                })
                .unwrap(),
        )
        .join("\n");
        assert!(all.contains("1 0 0 rg") && all.contains("0 0 1 rg") && all.contains("0 1 0 rg"));
        let main_only = contents(
            &book
                .pdf_bytes(&PdfOptions {
                    layers: vec![LayerId::main()],
                    tape: true,
                    ..Default::default()
                })
                .unwrap(),
        )
        .join("\n");
        assert!(main_only.contains("1 0 0 rg"));
        assert!(!main_only.contains("0 0 1 rg"));
        let no_tape = contents(&book.pdf_bytes(&PdfOptions::default()).unwrap()).join("\n");
        assert!(!no_tape.contains("0 1 0 rg"));
    }

    #[test]
    fn decodes_png_with_alpha() {
        // 2 x 1 RGBA, filter 0.
        let raw = [0u8, 255, 0, 0, 255, 0, 0, 255, 128];
        let mut z = flate2::write::ZlibEncoder::new(Vec::new(), flate2::Compression::default());
        z.write_all(&raw).unwrap();
        let idat = z.finish().unwrap();
        let mut png = b"\x89PNG\r\n\x1a\n".to_vec();
        let chunk = |png: &mut Vec<u8>, kind: &[u8], data: &[u8]| {
            png.extend_from_slice(&(data.len() as u32).to_be_bytes());
            png.extend_from_slice(kind);
            png.extend_from_slice(data);
            png.extend_from_slice(&[0, 0, 0, 0]);
        };
        chunk(&mut png, b"IHDR", &[0, 0, 0, 2, 0, 0, 0, 1, 8, 6, 0, 0, 0]);
        chunk(&mut png, b"IDAT", &idat);
        chunk(&mut png, b"IEND", &[]);
        let img = decode_png(&png).unwrap();
        assert_eq!((img.width, img.height), (2, 1));
        assert_eq!(img.pixels, vec![255, 0, 0, 0, 0, 255]);
        assert_eq!(img.alpha, Some(vec![255, 128]));
    }

    #[test]
    fn damaged_pngs_never_panic() {
        let mut png = b"\x89PNG\r\n\x1a\n".to_vec();
        let mut chunk = |kind: &[u8], data: &[u8]| {
            png.extend_from_slice(&(data.len() as u32).to_be_bytes());
            png.extend_from_slice(kind);
            png.extend_from_slice(data);
            png.extend_from_slice(&[0, 0, 0, 0]);
        };
        chunk(b"IHDR", &[0, 0, 0, 2, 0, 0, 0, 2, 8, 3, 0, 0, 0]);
        chunk(b"PLTE", &[255, 0, 0, 0, 0, 255]);
        chunk(b"tRNS", &[255, 128]);
        chunk(
            b"IDAT",
            &crate::import::pdflite::deflate(&[0, 0, 1, 1, 1, 0]),
        );
        chunk(b"IEND", &[]);
        assert!(decode_png(&png).is_some());
        for input in crate::fuzz::inputs(&png, 3000) {
            let _ = decode_png(&input);
        }
    }

    #[test]
    fn a_png_with_a_short_header_is_refused() {
        let mut png = b"\x89PNG\r\n\x1a\n".to_vec();
        png.extend_from_slice(&[0, 0, 0, 0]);
        png.extend_from_slice(b"IHDR");
        png.extend_from_slice(&[0, 0, 0, 0]);
        assert!(decode_png(&png).is_none());
    }
}
