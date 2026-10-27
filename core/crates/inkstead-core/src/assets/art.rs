// SPDX-License-Identifier: GPL-3.0-or-later

//! Vector art the apps draw without a renderer of their own: computed
//! planner templates, ink stickers (`.inkj` fragments) and SVG stickers
//! (Twemoji). Every path is a closed polygon filled with the nonzero rule;
//! holes and several parts are joined into one polygon by bridges that run
//! there and back, so they cancel out.

use roxmltree::Node;

use crate::edit::Entry;
use crate::error::{Error, Result};
use crate::ink::inkj::InkjFile;

type P = (f64, f64);

/// A filled polygon (`x0, y0, x1, y1, ...`) in `#RRGGBBAA`. `fill` false
/// means a hairline (0.5 pt) along the polygon instead.
#[derive(Clone, Debug, PartialEq)]
pub struct ArtPath {
    pub outline: Vec<f32>,
    pub color: String,
    pub fill: bool,
}

/// A line of text. `align`: `start`, `center` or `end`, relative to the
/// writing direction; `x` is the anchor, `y` the baseline.
#[derive(Clone, Debug, PartialEq)]
pub struct ArtText {
    pub x: f64,
    pub y: f64,
    pub size: f64,
    pub text: String,
    pub weight: u16,
    pub align: String,
    pub rtl: bool,
}

/// A tap target that opens another page (planner links).
#[derive(Clone, Debug, PartialEq)]
pub struct Hotspot {
    pub rect: [f64; 4],
    pub page_id: String,
}

/// The box of one day on a planner page, for calendar events.
#[derive(Clone, Debug, PartialEq)]
pub struct DaySlot {
    pub date: String,
    pub rect: [f64; 4],
}

#[derive(Clone, Debug, Default, PartialEq)]
pub struct TemplateArt {
    pub paths: Vec<ArtPath>,
    pub texts: Vec<ArtText>,
    pub hotspots: Vec<Hotspot>,
    pub slots: Vec<DaySlot>,
}

impl TemplateArt {
    /// Moves and scales everything: `x' = x * s + dx`.
    pub fn place(&mut self, s: f64, dx: f64, dy: f64) {
        for p in &mut self.paths {
            for (i, v) in p.outline.iter_mut().enumerate() {
                let off = if i % 2 == 0 { dx } else { dy };
                *v = (f64::from(*v) * s + off) as f32;
            }
        }
        for t in &mut self.texts {
            t.x = t.x * s + dx;
            t.y = t.y * s + dy;
            t.size *= s;
        }
    }

    /// The box around all paths.
    pub fn bounds(&self) -> Option<[f64; 4]> {
        let mut b: Option<[f64; 4]> = None;
        for p in &self.paths {
            for c in p.outline.chunks_exact(2) {
                let (x, y) = (f64::from(c[0]), f64::from(c[1]));
                b = Some(match b {
                    None => [x, y, x, y],
                    Some(b) => [b[0].min(x), b[1].min(y), b[2].max(x), b[3].max(y)],
                });
            }
        }
        b
    }
}

/// `#RRGGBBAA` with the alpha multiplied by `opacity`.
pub fn with_opacity(color: &str, opacity: f64) -> String {
    let hex = color.trim_start_matches('#');
    let (rgb, a) = match hex.len() {
        8 => (&hex[..6], u8::from_str_radix(&hex[6..], 16).unwrap_or(255)),
        6 => (hex, 255),
        _ => ("000000", 255),
    };
    let a = (f64::from(a) * opacity.clamp(0.0, 1.0)).round() as u8;
    format!("#{}{a:02X}", rgb.to_ascii_uppercase())
}

/// The art of an `.inkj` file or fragment, in its own coordinates.
pub fn art_of_inkj(bytes: &[u8]) -> Result<TemplateArt> {
    let file = InkjFile::parse(bytes, std::path::Path::new("sticker.inkj"))?;
    let mut strokes = file.strokes;
    strokes.sort_by(|a, b| {
        let hl = |s: &crate::ink::Stroke| matches!(s.style.tool, crate::ink::Tool::Highlighter);
        hl(b).cmp(&hl(a)).then(a.z.cmp(&b.z))
    });
    let mut art = TemplateArt::default();
    for s in strokes {
        let v = Entry::new(s).view;
        if let (false, Some(fill)) = (v.fill_outline.is_empty(), &v.fill_color) {
            art.paths.push(ArtPath {
                outline: v.fill_outline.clone(),
                color: with_opacity(fill, 1.0),
                fill: true,
            });
        }
        if !v.outline.is_empty() {
            art.paths.push(ArtPath {
                outline: v.outline,
                color: with_opacity(v.style.color.as_str(), v.opacity),
                fill: true,
            });
        }
    }
    Ok(art)
}

/// The art of a simple SVG (paths, circles, ellipses, rectangles and
/// polygons with fills, groups and `rotate`/`translate`/`scale`
/// transforms), scaled so its view box is `size` pt wide.
pub fn art_of_svg(text: &str, size: f64) -> Result<TemplateArt> {
    let doc = roxmltree::Document::parse(text)
        .map_err(|e| Error::InvalidArgument(format!("not an SVG: {e}")))?;
    let root = doc.root_element();
    let vb: Vec<f64> = root
        .attribute("viewBox")
        .unwrap_or("0 0 36 36")
        .split([' ', ','])
        .filter_map(|s| s.parse().ok())
        .collect();
    let (vx, vy, vw) = match vb.as_slice() {
        [x, y, w, _] if *w > 0.0 => (*x, *y, *w),
        _ => (0.0, 0.0, 36.0),
    };
    let s = size / vw;
    let base = [s, 0.0, 0.0, s, -vx * s, -vy * s];
    let mut art = TemplateArt::default();
    walk(root, &base, "#000000", 1.0, &mut art);
    Ok(art)
}

fn compose(a: &[f64; 6], b: &[f64; 6]) -> [f64; 6] {
    crate::ink::geometry::compose(a, b)
}

fn apply(m: &[f64; 6], p: P) -> P {
    (
        m[0] * p.0 + m[2] * p.1 + m[4],
        m[1] * p.0 + m[3] * p.1 + m[5],
    )
}

fn parse_transform(t: &str) -> [f64; 6] {
    let mut m = crate::ink::geometry::IDENTITY;
    for part in t.split(')') {
        let Some((name, args)) = part.split_once('(') else {
            continue;
        };
        let a: Vec<f64> = args
            .split(|c: char| c == ',' || c.is_whitespace())
            .filter_map(|s| s.parse().ok())
            .collect();
        let step = match (name.trim(), a.as_slice()) {
            ("translate", [x]) => [1.0, 0.0, 0.0, 1.0, *x, 0.0],
            ("translate", [x, y, ..]) => [1.0, 0.0, 0.0, 1.0, *x, *y],
            ("scale", [k]) => [*k, 0.0, 0.0, *k, 0.0, 0.0],
            ("scale", [kx, ky, ..]) => [*kx, 0.0, 0.0, *ky, 0.0, 0.0],
            ("rotate", [deg, rest @ ..]) => {
                let (sin, cos) = deg.to_radians().sin_cos();
                let (cx, cy) = match rest {
                    [cx, cy, ..] => (*cx, *cy),
                    _ => (0.0, 0.0),
                };
                [
                    cos,
                    sin,
                    -sin,
                    cos,
                    cx - cos * cx + sin * cy,
                    cy - sin * cx - cos * cy,
                ]
            }
            ("matrix", [a0, b0, c0, d0, e0, f0]) => [*a0, *b0, *c0, *d0, *e0, *f0],
            _ => crate::ink::geometry::IDENTITY,
        };
        m = compose(&m, &step);
    }
    m
}

fn color_of(fill: &str) -> Option<String> {
    let f = fill.trim();
    if f == "none" {
        return None;
    }
    let hex = f.strip_prefix('#')?;
    let full = match hex.len() {
        3 => hex.chars().flat_map(|c| [c, c]).collect::<String>(),
        6 => hex.to_owned(),
        _ => return None,
    };
    if !full.bytes().all(|b| b.is_ascii_hexdigit()) {
        return None;
    }
    Some(format!("#{}FF", full.to_ascii_uppercase()))
}

fn walk(node: Node, parent: &[f64; 6], fill: &str, opacity: f64, art: &mut TemplateArt) {
    let m = match node.attribute("transform") {
        Some(t) => compose(parent, &parse_transform(t)),
        None => *parent,
    };
    let fill = node.attribute("fill").unwrap_or(fill);
    let opacity = opacity
        * node
            .attribute("opacity")
            .and_then(|o| o.parse::<f64>().ok())
            .unwrap_or(1.0);
    let num = |k: &str| node.attribute(k).and_then(|v| v.parse::<f64>().ok());
    let rings: Vec<Vec<P>> = match node.tag_name().name() {
        "path" => node.attribute("d").map(path_rings).unwrap_or_default(),
        "circle" => {
            let r = num("r").unwrap_or(0.0);
            vec![ellipse(
                num("cx").unwrap_or(0.0),
                num("cy").unwrap_or(0.0),
                r,
                r,
            )]
        }
        "ellipse" => vec![ellipse(
            num("cx").unwrap_or(0.0),
            num("cy").unwrap_or(0.0),
            num("rx").unwrap_or(0.0),
            num("ry").unwrap_or(0.0),
        )],
        "rect" => {
            let (x, y) = (num("x").unwrap_or(0.0), num("y").unwrap_or(0.0));
            let (w, h) = (num("width").unwrap_or(0.0), num("height").unwrap_or(0.0));
            vec![vec![(x, y), (x + w, y), (x + w, y + h), (x, y + h)]]
        }
        "polygon" => {
            let v: Vec<f64> = node
                .attribute("points")
                .unwrap_or("")
                .split(|c: char| c == ',' || c.is_whitespace())
                .filter_map(|s| s.parse().ok())
                .collect();
            vec![v.chunks_exact(2).map(|c| (c[0], c[1])).collect()]
        }
        _ => Vec::new(),
    };
    if let Some(color) = color_of(fill)
        && !rings.is_empty()
    {
        let mut outline = Vec::new();
        let mut start: Option<P> = None;
        for ring in rings.iter().filter(|r| r.len() >= 3) {
            for p in ring.iter().chain(ring.first()) {
                let q = apply(&m, *p);
                outline.push(q.0 as f32);
                outline.push(q.1 as f32);
            }
            match start {
                // Back to the first ring's start, so the bridge cancels.
                Some(s) => {
                    outline.push(s.0 as f32);
                    outline.push(s.1 as f32);
                }
                None => start = Some(apply(&m, ring[0])),
            }
        }
        if outline.len() >= 6 {
            art.paths.push(ArtPath {
                outline,
                color: with_opacity(&color, opacity),
                fill: true,
            });
        }
    }
    for child in node.children().filter(Node::is_element) {
        walk(child, &m, fill, opacity, art);
    }
}

fn ellipse(cx: f64, cy: f64, rx: f64, ry: f64) -> Vec<P> {
    let n = 40;
    (0..n)
        .map(|i| {
            let t = std::f64::consts::TAU * f64::from(i) / f64::from(n);
            (cx + rx * t.cos(), cy + ry * t.sin())
        })
        .collect()
}

/// Reads SVG path data into closed rings, with curves flattened.
pub fn path_rings(d: &str) -> Vec<Vec<P>> {
    let mut tokens = Tokens {
        s: d.as_bytes(),
        i: 0,
    };
    let mut rings: Vec<Vec<P>> = Vec::new();
    let mut ring: Vec<P> = Vec::new();
    let mut cur = (0.0, 0.0);
    let mut start = (0.0, 0.0);
    let mut last_ctrl: Option<P> = None;
    let mut cmd = b'M';
    while let Some(c) = tokens.command_or_number(cmd) {
        cmd = c;
        let rel = cmd.is_ascii_lowercase();
        let off = |p: P, cur: P| if rel { (p.0 + cur.0, p.1 + cur.1) } else { p };
        match cmd.to_ascii_uppercase() {
            b'M' => {
                let Some(p) = tokens.pair() else { break };
                if ring.len() >= 2 {
                    rings.push(std::mem::take(&mut ring));
                }
                ring.clear();
                cur = off(p, cur);
                start = cur;
                ring.push(cur);
                last_ctrl = None;
                // Further pairs are lines.
                cmd = if rel { b'l' } else { b'L' };
            }
            b'L' => {
                let Some(p) = tokens.pair() else { break };
                cur = off(p, cur);
                ring.push(cur);
                last_ctrl = None;
            }
            b'H' => {
                let Some(x) = tokens.number() else { break };
                cur.0 = if rel { cur.0 + x } else { x };
                ring.push(cur);
                last_ctrl = None;
            }
            b'V' => {
                let Some(y) = tokens.number() else { break };
                cur.1 = if rel { cur.1 + y } else { y };
                ring.push(cur);
                last_ctrl = None;
            }
            b'C' => {
                let (Some(a), Some(b), Some(e)) = (tokens.pair(), tokens.pair(), tokens.pair())
                else {
                    break;
                };
                let (a, b, e) = (off(a, cur), off(b, cur), off(e, cur));
                cubic(&mut ring, cur, a, b, e);
                last_ctrl = Some(b);
                cur = e;
            }
            b'S' => {
                let (Some(b), Some(e)) = (tokens.pair(), tokens.pair()) else {
                    break;
                };
                let a = match last_ctrl {
                    Some(c) => (2.0 * cur.0 - c.0, 2.0 * cur.1 - c.1),
                    None => cur,
                };
                let (b, e) = (off(b, cur), off(e, cur));
                cubic(&mut ring, cur, a, b, e);
                last_ctrl = Some(b);
                cur = e;
            }
            b'Q' => {
                let (Some(a), Some(e)) = (tokens.pair(), tokens.pair()) else {
                    break;
                };
                let (a, e) = (off(a, cur), off(e, cur));
                let c1 = (
                    cur.0 + 2.0 / 3.0 * (a.0 - cur.0),
                    cur.1 + 2.0 / 3.0 * (a.1 - cur.1),
                );
                let c2 = (e.0 + 2.0 / 3.0 * (a.0 - e.0), e.1 + 2.0 / 3.0 * (a.1 - e.1));
                cubic(&mut ring, cur, c1, c2, e);
                last_ctrl = None;
                cur = e;
            }
            b'A' => {
                let (Some(rx), Some(ry), Some(rot), Some(large), Some(sweep), Some(e)) = (
                    tokens.number(),
                    tokens.number(),
                    tokens.number(),
                    tokens.flag(),
                    tokens.flag(),
                    tokens.pair(),
                ) else {
                    break;
                };
                let e = off(e, cur);
                arc(&mut ring, cur, rx, ry, rot, large, sweep, e);
                last_ctrl = None;
                cur = e;
            }
            b'Z' => {
                if ring.len() >= 2 {
                    rings.push(std::mem::take(&mut ring));
                }
                cur = start;
                ring.push(cur);
                last_ctrl = None;
                cmd = b'z';
                // `z` takes no numbers; the next token must be a command.
                match tokens.peek_command() {
                    Some(_) => continue,
                    None => break,
                }
            }
            _ => break,
        }
    }
    if ring.len() >= 2 {
        rings.push(ring);
    }
    rings
}

fn cubic(ring: &mut Vec<P>, p0: P, p1: P, p2: P, p3: P) {
    let n = 12;
    for i in 1..=n {
        let t = f64::from(i) / f64::from(n);
        let u = 1.0 - t;
        let (a, b, c, d) = (u * u * u, 3.0 * u * u * t, 3.0 * u * t * t, t * t * t);
        ring.push((
            a * p0.0 + b * p1.0 + c * p2.0 + d * p3.0,
            a * p0.1 + b * p1.1 + c * p2.1 + d * p3.1,
        ));
    }
}

/// An SVG elliptical arc (endpoint form), flattened.
#[allow(clippy::too_many_arguments)]
fn arc(ring: &mut Vec<P>, p0: P, rx: f64, ry: f64, rot: f64, large: bool, sweep: bool, p1: P) {
    let (mut rx, mut ry) = (rx.abs(), ry.abs());
    if rx == 0.0 || ry == 0.0 || p0 == p1 {
        ring.push(p1);
        return;
    }
    let (sin, cos) = rot.to_radians().sin_cos();
    let (dx, dy) = ((p0.0 - p1.0) / 2.0, (p0.1 - p1.1) / 2.0);
    let x1 = cos * dx + sin * dy;
    let y1 = -sin * dx + cos * dy;
    let lambda = (x1 * x1) / (rx * rx) + (y1 * y1) / (ry * ry);
    if lambda > 1.0 {
        rx *= lambda.sqrt();
        ry *= lambda.sqrt();
    }
    let num = rx * rx * ry * ry - rx * rx * y1 * y1 - ry * ry * x1 * x1;
    let den = rx * rx * y1 * y1 + ry * ry * x1 * x1;
    let mut k = (num / den).max(0.0).sqrt();
    if large == sweep {
        k = -k;
    }
    let cx1 = k * rx * y1 / ry;
    let cy1 = -k * ry * x1 / rx;
    let cx = cos * cx1 - sin * cy1 + (p0.0 + p1.0) / 2.0;
    let cy = sin * cx1 + cos * cy1 + (p0.1 + p1.1) / 2.0;
    let angle = |ux: f64, uy: f64| uy.atan2(ux);
    let t0 = angle((x1 - cx1) / rx, (y1 - cy1) / ry);
    let t1 = angle((-x1 - cx1) / rx, (-y1 - cy1) / ry);
    let mut dt = t1 - t0;
    if sweep && dt < 0.0 {
        dt += std::f64::consts::TAU;
    } else if !sweep && dt > 0.0 {
        dt -= std::f64::consts::TAU;
    }
    let n = ((dt.abs() / (std::f64::consts::PI / 12.0)).ceil() as u32).max(2);
    for i in 1..=n {
        let t = t0 + dt * f64::from(i) / f64::from(n);
        let (st, ct) = t.sin_cos();
        ring.push((
            cx + cos * rx * ct - sin * ry * st,
            cy + sin * rx * ct + cos * ry * st,
        ));
    }
}

struct Tokens<'a> {
    s: &'a [u8],
    i: usize,
}

impl Tokens<'_> {
    fn skip(&mut self) {
        while self.i < self.s.len()
            && (self.s[self.i].is_ascii_whitespace() || self.s[self.i] == b',')
        {
            self.i += 1;
        }
    }

    fn peek_command(&mut self) -> Option<u8> {
        self.skip();
        let c = *self.s.get(self.i)?;
        (c.is_ascii_alphabetic() && c != b'e' && c != b'E').then_some(c)
    }

    /// The next command letter, or the current command again when numbers
    /// follow (an implicit repeat).
    fn command_or_number(&mut self, current: u8) -> Option<u8> {
        self.skip();
        let c = *self.s.get(self.i)?;
        if c.is_ascii_alphabetic() {
            self.i += 1;
            Some(c)
        } else if current.eq_ignore_ascii_case(&b'z') {
            None
        } else {
            Some(current)
        }
    }

    fn number(&mut self) -> Option<f64> {
        self.skip();
        let start = self.i;
        let s = self.s;
        let mut i = self.i;
        if i < s.len() && (s[i] == b'-' || s[i] == b'+') {
            i += 1;
        }
        let mut dot = false;
        while i < s.len() && (s[i].is_ascii_digit() || (s[i] == b'.' && !dot)) {
            dot |= s[i] == b'.';
            i += 1;
        }
        if i < s.len() && (s[i] == b'e' || s[i] == b'E') {
            let mut j = i + 1;
            if j < s.len() && (s[j] == b'-' || s[j] == b'+') {
                j += 1;
            }
            if j < s.len() && s[j].is_ascii_digit() {
                i = j;
                while i < s.len() && s[i].is_ascii_digit() {
                    i += 1;
                }
            }
        }
        if i == start {
            return None;
        }
        self.i = i;
        std::str::from_utf8(&s[start..i]).ok()?.parse().ok()
    }

    fn flag(&mut self) -> Option<bool> {
        self.skip();
        let c = *self.s.get(self.i)?;
        if c == b'0' || c == b'1' {
            self.i += 1;
            Some(c == b'1')
        } else {
            None
        }
    }

    fn pair(&mut self) -> Option<P> {
        Some((self.number()?, self.number()?))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reads_compact_path_data() {
        let rings = path_rings("M18 21c-3.623 0-6.027-.422-9-1-.679-.131-2 0-2 2z");
        assert_eq!(rings.len(), 1);
        let first = rings[0][0];
        assert_eq!(first, (18.0, 21.0));
        let r = path_rings("M0 0h10v10H0zm2 2h6v6H2z");
        assert_eq!(r.len(), 2);
        assert_eq!(r[1][0], (2.0, 2.0));
        let a = path_rings("M0 0a5 5 0 1 0 10 0a5 5 0 1 0-10 0z");
        let ring = &a[0];
        let far = ring.iter().map(|p| p.1.abs()).fold(0.0, f64::max);
        assert!((far - 5.0).abs() < 0.1, "{far}");
    }

    #[test]
    fn reads_a_twemoji_face() {
        let svg = r##"<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 36"><circle cx="18" cy="18" r="18" fill="#FFCC4D"/><g fill="#664500"><ellipse cx="12" cy="13.5" rx="2.5" ry="3.5"/></g><path fill="#FFF" transform="rotate(90 18 18)" d="M9 22s3 1 9 1 9-1 9-1-2 4-9 4-9-4-9-4z"/></svg>"##;
        let art = art_of_svg(svg, 72.0).unwrap();
        assert_eq!(art.paths.len(), 3);
        assert_eq!(art.paths[0].color, "#FFCC4DFF");
        assert_eq!(art.paths[1].color, "#664500FF");
        let b = art.bounds().unwrap();
        assert!((b[2] - 72.0).abs() < 0.1 && b[0].abs() < 0.1);
    }

    #[test]
    fn opacity_goes_into_alpha() {
        assert_eq!(with_opacity("#11223380", 0.5), "#11223340");
        assert_eq!(with_opacity("#abcdef", 1.0), "#ABCDEFFF");
    }
}
