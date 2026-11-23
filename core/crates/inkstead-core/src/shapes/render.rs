// SPDX-License-Identifier: GPL-3.0-or-later

//! The geometry of shape strokes: the centerlines of every shape type, and
//! the filled outline of a shape drawn with a uniform width, line style
//! (PEN-08) and arrowheads (PEN-19).
//!
//! The outline is one polygon list filled with the nonzero rule, like a
//! freehand stroke: every piece (a segment, a round join, a cap, a head) is
//! a polygon with the same orientation, and the pieces are joined by paths
//! that go out and come back along the same line, which adds no area.

use std::f64::consts::{PI, TAU};

use serde_json::{Map, Value};

use super::{P, f, is_box_kind, read_points};
use crate::ink::geometry::{self, Transform};
use crate::ink::{LineStyle, Stroke};

/// One line of a shape.
#[derive(Clone, Debug, PartialEq)]
pub struct Path {
    pub points: Vec<P>,
    pub closed: bool,
}

fn open(points: Vec<P>) -> Path {
    Path {
        points,
        closed: false,
    }
}

fn closed(points: Vec<P>) -> Path {
    Path {
        points,
        closed: true,
    }
}

/// Points of an ellipse, `n` of them, starting at angle `a0` (radians).
fn ellipse_points(c: P, rx: f64, ry: f64, a0: f64, sweep: f64, n: usize) -> Vec<P> {
    (0..n)
        .map(|i| {
            let a = a0 + sweep * i as f64 / n as f64;
            (c.0 + rx * a.cos(), c.1 + ry * a.sin())
        })
        .collect()
}

/// How many points a curve of this length needs: about one per 4 pt,
/// between 24 and 180.
fn samples(length: f64) -> usize {
    ((length / 4.0).ceil() as usize).clamp(24, 180)
}

fn ellipse_perimeter(rx: f64, ry: f64) -> f64 {
    let (a, b) = (rx.abs(), ry.abs());
    PI * (3.0 * (a + b) - ((3.0 * a + b) * (a + 3.0 * b)).max(0.0).sqrt())
}

fn quad(a: P, c: P, b: P, n: usize) -> Vec<P> {
    (0..=n)
        .map(|i| {
            let t = i as f64 / n as f64;
            let u = 1.0 - t;
            (
                u * u * a.0 + 2.0 * u * t * c.0 + t * t * b.0,
                u * u * a.1 + 2.0 * u * t * c.1 + t * t * b.1,
            )
        })
        .collect()
}

/// A Catmull-Rom curve through `pts`.
pub(crate) fn catmull_rom(pts: &[P], closed_curve: bool) -> Vec<P> {
    let n = pts.len();
    if n < 3 {
        return pts.to_vec();
    }
    let get = |i: isize| -> P {
        if closed_curve {
            pts[i.rem_euclid(n as isize) as usize]
        } else {
            pts[i.clamp(0, n as isize - 1) as usize]
        }
    };
    let segs = if closed_curve { n } else { n - 1 };
    let mut out = Vec::new();
    for i in 0..segs as isize {
        let (p0, p1, p2, p3) = (get(i - 1), get(i), get(i + 1), get(i + 2));
        let steps = (((p2.0 - p1.0).hypot(p2.1 - p1.1) / 4.0).ceil() as usize).clamp(2, 24);
        for s in 0..steps {
            let t = s as f64 / steps as f64;
            let (t2, t3) = (t * t, t * t * t);
            let c = |a: f64, b: f64, c: f64, d: f64| {
                0.5 * ((2.0 * b)
                    + (-a + c) * t
                    + (2.0 * a - 5.0 * b + 4.0 * c - d) * t2
                    + (-a + 3.0 * b - 3.0 * c + d) * t3)
            };
            out.push((c(p0.0, p1.0, p2.0, p3.0), c(p0.1, p1.1, p2.1, p3.1)));
        }
    }
    if !closed_curve {
        out.push(pts[n - 1]);
    }
    out
}

fn rounded_rect(x: f64, y: f64, w: f64, h: f64, r: f64) -> Vec<P> {
    let r = r.clamp(0.0, w.min(h) / 2.0);
    if r < 0.01 {
        return vec![(x, y), (x + w, y), (x + w, y + h), (x, y + h)];
    }
    let mut out = Vec::new();
    let corners = [
        ((x + w - r, y + r), -PI / 2.0),
        ((x + w - r, y + h - r), 0.0),
        ((x + r, y + h - r), PI / 2.0),
        ((x + r, y + r), PI),
    ];
    for (c, a0) in corners {
        for i in 0..=8 {
            let a = a0 + PI / 2.0 * f64::from(i) / 8.0;
            out.push((c.0 + r * a.cos(), c.1 + r * a.sin()));
        }
    }
    out
}

fn regular(x: f64, y: f64, w: f64, h: f64, n: usize, a0: f64) -> Vec<P> {
    let c = (x + w / 2.0, y + h / 2.0);
    (0..n)
        .map(|i| {
            let a = a0 + TAU * i as f64 / n as f64;
            (c.0 + w / 2.0 * a.cos(), c.1 + h / 2.0 * a.sin())
        })
        .collect()
}

/// Tick spacing for coordinate axes: 1, 2 or 5 times a power of ten, so
/// that ticks are 18 to 45 pt apart.
fn nice_step(length: f64) -> f64 {
    let raw = (length / 8.0).max(1.0);
    let p = 10f64.powf(raw.log10().floor());
    for k in [1.0, 2.0, 5.0, 10.0] {
        if k * p >= raw.clamp(18.0, 45.0) {
            return k * p;
        }
    }
    10.0 * p
}

/// A curly brace `{` (PEN-33) spanning the box's height, its point at the
/// left. `flip` turns it into `}`; `rot` turns it to any side.
fn brace(x: f64, y: f64, w: f64, h: f64) -> Vec<P> {
    let k = (w / 2.0).min(h / 4.0);
    let mx = x + w / 2.0;
    let my = y + h / 2.0;
    let n = 8;
    let mut out = quad((x + w, y), (mx, y), (mx, y + k), n);
    out.extend(quad((mx, my - k), (mx, my), (x, my), n));
    out.extend(quad((x, my), (mx, my), (mx, my + k), n).into_iter().skip(1));
    out.extend(quad((mx, y + h - k), (mx, y + h), (x + w, y + h), n));
    out
}

/// The default tail tip of a callout, in fractions of its box: below the
/// box, a quarter in from the left.
pub const CALLOUT_TAIL: P = (0.25, 1.4);

/// A rounded box with a tail (PEN-33). `tail` is the tip in fractions of
/// the box (`[0, 0]` the top left corner, `[1, 1]` the bottom right), so it
/// turns and scales with the box. The tail leaves the side the tip lies
/// beyond.
fn callout(m: &Map<String, Value>, x: f64, y: f64, w: f64, h: f64) -> Vec<P> {
    let r = f(m, "r", (w.min(h) * 0.2).min(16.0)).clamp(0.0, w.min(h) / 2.0);
    let t = callout_tail(m);
    let tip = (x + t.0 * w, y + t.1 * h);
    // Which side: the one the tip is farthest beyond, measured in box sizes.
    let beyond = [
        (-t.1, 0usize), // top
        (t.0 - 1.0, 1), // right
        (t.1 - 1.0, 2), // bottom
        (-t.0, 3),      // left
    ];
    let side = beyond
        .iter()
        .copied()
        .max_by(|a, b| a.0.total_cmp(&b.0))
        .map_or(2, |b| b.1);
    // The tail's base: a quarter of the side, kept clear of the corners.
    let along_len = if side % 2 == 0 { w } else { h };
    let base = (along_len * 0.25).min(along_len - 2.0 * r).max(0.0) / 2.0;
    let lo = r + base;
    let hi = (along_len - r - base).max(lo);
    let corners = rounded_corners(x, y, w, h, r);
    let mut out = Vec::new();
    for (i, arc) in corners.iter().enumerate() {
        out.extend_from_slice(arc);
        // After corner i comes side (i + 1) % 4: corner 0 is the top right,
        // so the right side follows it.
        let s = (i + 1) % 4;
        if s == side {
            let (b1, b2) = match side {
                0 => {
                    let c = (tip.0 - x).clamp(lo, hi);
                    ((x + c - base, y), (x + c + base, y))
                }
                1 => {
                    let c = (tip.1 - y).clamp(lo, hi);
                    ((x + w, y + c - base), (x + w, y + c + base))
                }
                2 => {
                    let c = (tip.0 - x).clamp(lo, hi);
                    ((x + c + base, y + h), (x + c - base, y + h))
                }
                _ => {
                    let c = (tip.1 - y).clamp(lo, hi);
                    ((x, y + c + base), (x, y + c - base))
                }
            };
            out.extend([b1, tip, b2]);
        }
    }
    out
}

/// How many periods a wave has (`periods`, at least a quarter).
pub(crate) fn sine_periods(m: &Map<String, Value>) -> f64 {
    f(m, "periods", 2.0).clamp(0.25, 200.0)
}

/// A sine wave (PEN-33) along the line from `a` to `b`: `periods` whole
/// waves of amplitude `amp`, positive amplitude first to the left of the
/// direction of travel (up for a wave drawn left to right).
pub(crate) fn sine_points(a: P, b: P, amp: f64, periods: f64) -> Vec<P> {
    let (dx, dy) = (b.0 - a.0, b.1 - a.1);
    let len = dx.hypot(dy);
    if len < 1e-9 {
        return vec![a, b];
    }
    let (ux, uy) = (dx / len, dy / len);
    // Left of the direction in a y-down page.
    let (nx, ny) = (uy, -ux);
    // About 16 points per wave, at least one per 4 pt of the axis.
    let n = ((periods * 16.0).max(len / 4.0).ceil() as usize).clamp(16, 2000);
    (0..=n)
        .map(|i| {
            let t = i as f64 / n as f64;
            let s = amp * (TAU * periods * t).sin();
            (a.0 + dx * t + nx * s, a.1 + dy * t + ny * s)
        })
        .collect()
}

/// The tail tip of a callout in box fractions.
pub(crate) fn callout_tail(m: &Map<String, Value>) -> P {
    m.get("tail")
        .and_then(Value::as_array)
        .and_then(|a| Some((a.first()?.as_f64()?, a.get(1)?.as_f64()?)))
        .filter(|t| t.0.is_finite() && t.1.is_finite())
        .unwrap_or(CALLOUT_TAIL)
}

/// The four corner arcs of a rounded box, clockwise from the top right
/// (top right, bottom right, bottom left, top left). With `r` 0 each arc
/// is the corner itself.
fn rounded_corners(x: f64, y: f64, w: f64, h: f64, r: f64) -> [Vec<P>; 4] {
    let corner = |c: P, a0: f64| -> Vec<P> {
        if r < 0.01 {
            return vec![(c.0 + r * a0.cos(), c.1 + r * a0.sin())];
        }
        (0..=8)
            .map(|i| {
                let a = a0 + PI / 2.0 * f64::from(i) / 8.0;
                (c.0 + r * a.cos(), c.1 + r * a.sin())
            })
            .collect()
    };
    if r < 0.01 {
        return [
            vec![(x + w, y)],
            vec![(x + w, y + h)],
            vec![(x, y + h)],
            vec![(x, y)],
        ];
    }
    [
        corner((x + w - r, y + r), -PI / 2.0),
        corner((x + w - r, y + h - r), 0.0),
        corner((x + r, y + h - r), PI / 2.0),
        corner((x + r, y + r), PI),
    ]
}

/// Shapes whose corners can each be rounded (PEN-33 step 1, "Rounded
/// corners per corner").
pub fn has_corner_radii(kind: &str) -> bool {
    matches!(
        kind,
        "rectangle"
            | "roundedRectangle"
            | "square"
            | "triangle"
            | "rightTriangle"
            | "diamond"
            | "parallelogram"
            | "trapezoid"
            | "pentagon"
            | "hexagon"
            | "octagon"
            | "star"
            | "polygon"
    )
}

/// The `radii` field: one radius per corner in the shape's corner order
/// (a rectangle's is top left, top right, bottom right, bottom left).
pub(crate) fn read_radii(m: &Map<String, Value>) -> Option<Vec<f64>> {
    let a = m.get("radii")?.as_array()?;
    Some(
        a.iter()
            .map(|v| v.as_f64().filter(|r| r.is_finite()).unwrap_or(0.0).max(0.0))
            .collect(),
    )
}

/// One corner of a polygon rounded to radius `r`: where the rounding
/// starts and ends on the two sides, the arc's center, and the radius that
/// fits (a radius too big for the sides is made smaller).
#[derive(Clone, Copy, Debug)]
pub(crate) struct Fillet {
    pub(crate) from: P,
    pub(crate) to: P,
    pub(crate) center: P,
    pub(crate) r: f64,
}

pub(crate) fn fillet(prev: P, corner: P, next: P, r: f64) -> Option<Fillet> {
    let (ax, ay) = (prev.0 - corner.0, prev.1 - corner.1);
    let (bx, by) = (next.0 - corner.0, next.1 - corner.1);
    let (la, lb) = (ax.hypot(ay), bx.hypot(by));
    if la < 1e-9 || lb < 1e-9 || r < 0.01 {
        return None;
    }
    let (ua, ub) = ((ax / la, ay / la), (bx / lb, by / lb));
    let cos = (ua.0 * ub.0 + ua.1 * ub.1).clamp(-1.0, 1.0);
    let theta = cos.acos();
    if !(1e-3..=PI - 1e-3).contains(&theta) {
        return None;
    }
    let half = theta / 2.0;
    // Distance from the corner to where the arc touches each side; at most
    // half of the shorter side, so two rounded corners never overlap.
    let mut t = r / half.tan();
    let max_t = la.min(lb) / 2.0;
    let mut r = r;
    if t > max_t {
        t = max_t;
        r = t * half.tan();
    }
    let bis = (ua.0 + ub.0, ua.1 + ub.1);
    let bl = bis.0.hypot(bis.1).max(1e-12);
    let d = r / half.sin();
    Some(Fillet {
        from: (corner.0 + ua.0 * t, corner.1 + ua.1 * t),
        to: (corner.0 + ub.0 * t, corner.1 + ub.1 * t),
        center: (corner.0 + bis.0 / bl * d, corner.1 + bis.1 / bl * d),
        r,
    })
}

/// A closed polygon with each corner rounded by its radius in `radii`
/// (missing radii are 0).
pub(crate) fn round_corners(poly: &[P], radii: &[f64]) -> Vec<P> {
    let n = poly.len();
    if n < 3 || radii.iter().all(|r| *r < 0.01) {
        return poly.to_vec();
    }
    let mut out = Vec::new();
    for i in 0..n {
        let (prev, c, next) = (poly[(i + n - 1) % n], poly[i], poly[(i + 1) % n]);
        let r = radii.get(i).copied().unwrap_or(0.0);
        match fillet(prev, c, next, r) {
            Some(fl) => {
                let a0 = (fl.from.1 - fl.center.1).atan2(fl.from.0 - fl.center.0);
                let a1 = (fl.to.1 - fl.center.1).atan2(fl.to.0 - fl.center.0);
                let mut sweep = a1 - a0;
                while sweep > PI {
                    sweep -= TAU;
                }
                while sweep < -PI {
                    sweep += TAU;
                }
                let steps = ((fl.r * sweep.abs() / 3.0).ceil() as usize).clamp(3, 16);
                for s in 0..=steps {
                    let a = a0 + sweep * s as f64 / steps as f64;
                    out.push((fl.center.0 + fl.r * a.cos(), fl.center.1 + fl.r * a.sin()));
                }
            }
            None => out.push(c),
        }
    }
    out
}

/// The corners of a shape before rounding, in page coordinates (after
/// `rot` and `flip`), for the corner handles. Empty when the shape has no
/// corners to round.
pub fn sharp_corners(m: &Map<String, Value>) -> Vec<P> {
    let kind = m.get("type").and_then(Value::as_str).unwrap_or("");
    if !has_corner_radii(kind) {
        return Vec::new();
    }
    let mut plain = m.clone();
    plain.remove("radii");
    if kind == "roundedRectangle" {
        plain.insert("type".into(), Value::from("rectangle"));
    }
    centerlines(&plain)
        .into_iter()
        .find(|p| p.closed)
        .map(|p| p.points)
        .unwrap_or_default()
}

/// The shape's lines in an unrotated box, before `rot` and `flip`.
fn box_paths(kind: &str, m: &Map<String, Value>, x: f64, y: f64, w: f64, h: f64) -> Vec<Path> {
    match kind {
        "rectangle" | "square" => {
            vec![closed(vec![(x, y), (x + w, y), (x + w, y + h), (x, y + h)])]
        }
        "roundedRectangle" => vec![closed(rounded_rect(x, y, w, h, f(m, "r", 8.0)))],
        "triangle" => vec![closed(vec![(x + w / 2.0, y), (x + w, y + h), (x, y + h)])],
        "rightTriangle" => vec![closed(vec![(x, y), (x + w, y + h), (x, y + h)])],
        "diamond" => vec![closed(vec![
            (x + w / 2.0, y),
            (x + w, y + h / 2.0),
            (x + w / 2.0, y + h),
            (x, y + h / 2.0),
        ])],
        "parallelogram" => {
            let s = w * 0.25;
            vec![closed(vec![
                (x + s, y),
                (x + w, y),
                (x + w - s, y + h),
                (x, y + h),
            ])]
        }
        "trapezoid" => {
            // `inset`: how far in each top corner is, as a share of the
            // width (a recognized trapezoid keeps its drawn top).
            let s = w * f(m, "inset", 0.2).clamp(0.0, 0.49);
            vec![closed(vec![
                (x + s, y),
                (x + w - s, y),
                (x + w, y + h),
                (x, y + h),
            ])]
        }
        "pentagon" => vec![closed(regular(x, y, w, h, 5, -PI / 2.0))],
        "hexagon" => vec![closed(regular(x, y, w, h, 6, 0.0))],
        "octagon" => vec![closed(regular(x, y, w, h, 8, PI / 8.0))],
        "star" => {
            let n = (f(m, "n", 5.0).round() as usize).clamp(3, 24);
            let inner = f(m, "inner", 0.45).clamp(0.05, 0.95);
            let c = (x + w / 2.0, y + h / 2.0);
            let pts = (0..2 * n)
                .map(|i| {
                    let a = -PI / 2.0 + PI * i as f64 / n as f64;
                    let k = if i % 2 == 0 { 1.0 } else { inner };
                    (c.0 + w / 2.0 * k * a.cos(), c.1 + h / 2.0 * k * a.sin())
                })
                .collect();
            vec![closed(pts)]
        }
        "heart" => {
            let n = samples(ellipse_perimeter(w / 2.0, h / 2.0));
            let pts = (0..n)
                .map(|i| {
                    let t = TAU * i as f64 / n as f64;
                    let hx = 16.0 * t.sin().powi(3);
                    let hy = 13.0 * t.cos()
                        - 5.0 * (2.0 * t).cos()
                        - 2.0 * (3.0 * t).cos()
                        - (4.0 * t).cos();
                    // hx in -16..16, hy in -17..12 (up is positive).
                    (x + (hx + 16.0) / 32.0 * w, y + (12.0 - hy) / 29.0 * h)
                })
                .collect();
            vec![closed(pts)]
        }
        "cloud" => {
            let n = samples(ellipse_perimeter(w / 2.0, h / 2.0) * 1.3);
            let c = (x + w / 2.0, y + h / 2.0);
            let pts = (0..n)
                .map(|i| {
                    let a = TAU * i as f64 / n as f64;
                    let k = 0.86 + 0.14 * (4.0 * a).sin().abs();
                    (c.0 + w / 2.0 * k * a.cos(), c.1 + h / 2.0 * k * a.sin())
                })
                .collect();
            vec![closed(pts)]
        }
        "speechBubble" => {
            let bh = h * 0.78;
            let r = (w.min(bh) * 0.2).min(16.0);
            let mut body = rounded_rect(x, y, w, bh, r);
            // The tail leaves the bottom edge near the left, between the
            // bottom right and bottom left corners.
            let tail = [
                (x + w * 0.38, y + bh),
                (x + w * 0.12, y + h),
                (x + w * 0.22, y + bh),
            ];
            let at = if body.len() == 4 { 3 } else { 18 };
            for (k, p) in tail.into_iter().enumerate() {
                body.insert(at + k, p);
            }
            vec![closed(body)]
        }
        "brace" => vec![open(brace(x, y, w, h))],
        "callout" => vec![closed(callout(m, x, y, w, h))],
        "cylinder" => {
            let e = (h * 0.12).min(w * 0.3);
            let (cx, rx) = (x + w / 2.0, w / 2.0);
            let n = samples(ellipse_perimeter(rx, e)) / 2;
            let mut body = ellipse_points((cx, y + e), rx, e, PI, PI, n);
            body.push((x + w, y + e));
            body.extend(ellipse_points((cx, y + h - e), rx, e, 0.0, PI, n));
            body.push((x, y + h - e));
            let mut front = ellipse_points((cx, y + e), rx, e, 0.0, PI, n);
            front.push((x, y + e));
            vec![closed(body), open(front)]
        }
        "cube" => {
            let d = w.min(h) * 0.25;
            let outline = vec![
                (x, y + d),
                (x + d, y),
                (x + w, y),
                (x + w, y + h - d),
                (x + w - d, y + h),
                (x, y + h),
            ];
            let inner = vec![(x, y + d), (x + w - d, y + d), (x + w - d, y + h)];
            let edge = vec![(x + w - d, y + d), (x + w, y)];
            vec![closed(outline), open(inner), open(edge)]
        }
        "axes" => {
            let (mx, my) = (x + w / 2.0, y + h / 2.0);
            let mut paths = vec![
                open(vec![(x, my), (x + w, my)]),
                open(vec![(mx, y + h), (mx, y)]),
            ];
            let step = nice_step(w.max(h));
            let tick = 3.0;
            let mut k = 1.0;
            while k * step < w / 2.0 - step * 0.5 {
                for s in [-1.0, 1.0] {
                    let tx = mx + s * k * step;
                    paths.push(open(vec![(tx, my - tick), (tx, my + tick)]));
                }
                k += 1.0;
            }
            let mut k = 1.0;
            while k * step < h / 2.0 - step * 0.5 {
                for s in [-1.0, 1.0] {
                    let ty = my + s * k * step;
                    paths.push(open(vec![(mx - tick, ty), (mx + tick, ty)]));
                }
                k += 1.0;
            }
            paths
        }
        _ => Vec::new(),
    }
}

/// The lines of a shape in page coordinates (before the stroke's
/// transform). The first closed path is the area that a fill covers.
pub fn centerlines(m: &Map<String, Value>) -> Vec<Path> {
    let kind = m.get("type").and_then(Value::as_str).unwrap_or("");
    match kind {
        "line" | "arrow" | "doubleArrow" => {
            let pts = read_points(m);
            if pts.len() < 2 {
                return Vec::new();
            }
            vec![open(vec![pts[0], pts[pts.len() - 1]])]
        }
        "curvedArrow" => {
            let pts = read_points(m);
            match pts.len() {
                3 => {
                    let len = (pts[1].0 - pts[0].0).hypot(pts[1].1 - pts[0].1)
                        + (pts[2].0 - pts[1].0).hypot(pts[2].1 - pts[1].1);
                    vec![open(quad(pts[0], pts[1], pts[2], samples(len) / 2))]
                }
                2 => vec![open(pts)],
                _ => Vec::new(),
            }
        }
        "curve" => {
            let pts = read_points(m);
            if pts.len() < 2 {
                return Vec::new();
            }
            let is_closed = m.get("closed").and_then(Value::as_bool).unwrap_or(false);
            let line = catmull_rom(&pts, is_closed);
            vec![Path {
                points: line,
                closed: is_closed,
            }]
        }
        "polygon" => {
            let pts = read_points(m);
            if pts.len() < 2 {
                return Vec::new();
            }
            let is_closed =
                m.get("closed").and_then(Value::as_bool).unwrap_or(true) && pts.len() >= 3;
            let points = match read_radii(m) {
                Some(radii) if is_closed => round_corners(&pts, &radii),
                _ => pts,
            };
            vec![Path {
                points,
                closed: is_closed,
            }]
        }
        "polyline" => {
            let pts = read_points(m);
            if pts.len() < 2 {
                return Vec::new();
            }
            vec![open(pts)]
        }
        "sine" => {
            let pts = read_points(m);
            if pts.len() < 2 {
                return Vec::new();
            }
            vec![open(sine_points(
                pts[0],
                pts[pts.len() - 1],
                f(m, "amp", 10.0),
                sine_periods(m),
            ))]
        }
        "pie" => {
            let c = (f(m, "cx", 0.0), f(m, "cy", 0.0));
            let r = f(m, "r", 1.0).abs();
            let a0 = f(m, "start", -90.0).to_radians();
            let sweep = f(m, "sweep", 270.0).to_radians().clamp(-TAU, TAU);
            let n = samples(r * sweep.abs()).max(8);
            let mut pts = vec![c];
            pts.extend(ellipse_points(c, r, r, a0, sweep, n));
            let end = a0 + sweep;
            pts.push((c.0 + r * end.cos(), c.1 + r * end.sin()));
            vec![closed(pts)]
        }
        "arc" => {
            let c = (f(m, "cx", 0.0), f(m, "cy", 0.0));
            let r = f(m, "r", 1.0).abs();
            let a0 = f(m, "start", 0.0).to_radians();
            let sweep = f(m, "sweep", 90.0).to_radians().clamp(-TAU, TAU);
            let n = samples(r * sweep.abs()).max(8);
            let mut pts = ellipse_points(c, r, r, a0, sweep, n);
            let end = a0 + sweep;
            pts.push((c.0 + r * end.cos(), c.1 + r * end.sin()));
            vec![open(pts)]
        }
        "circle" | "ellipse" => {
            let c = (f(m, "cx", 0.0), f(m, "cy", 0.0));
            let (rx, ry) = (f(m, "rx", 1.0).abs(), f(m, "ry", 1.0).abs());
            let rot = f(m, "rot", 0.0).to_radians();
            let n = samples(ellipse_perimeter(rx, ry));
            let (s, co) = rot.sin_cos();
            let pts = (0..n)
                .map(|i| {
                    let a = TAU * i as f64 / n as f64;
                    let (lx, ly) = (rx * a.cos(), ry * a.sin());
                    (c.0 + lx * co - ly * s, c.1 + lx * s + ly * co)
                })
                .collect();
            vec![closed(pts)]
        }
        k if is_box_kind(k) => {
            let (x, y) = (f(m, "x", 0.0), f(m, "y", 0.0));
            let (w, h) = (f(m, "w", 1.0).abs(), f(m, "h", 1.0).abs());
            let rot = f(m, "rot", 0.0).to_radians();
            let flip = m.get("flip").and_then(Value::as_bool).unwrap_or(false);
            let c = (x + w / 2.0, y + h / 2.0);
            let (s, co) = rot.sin_cos();
            let place = |p: P| -> P {
                let mut dx = p.0 - c.0;
                let dy = p.1 - c.1;
                if flip {
                    dx = -dx;
                }
                (c.0 + dx * co - dy * s, c.1 + dx * s + dy * co)
            };
            let radii = read_radii(m).filter(|_| has_corner_radii(k));
            let paths = match &radii {
                Some(radii) => {
                    let base = if k == "roundedRectangle" {
                        "rectangle"
                    } else {
                        k
                    };
                    box_paths(base, m, x, y, w, h)
                        .into_iter()
                        .map(|p| {
                            if p.closed {
                                closed(round_corners(&p.points, radii))
                            } else {
                                p
                            }
                        })
                        .collect()
                }
                None => box_paths(k, m, x, y, w, h),
            };
            paths
                .into_iter()
                .map(|p| Path {
                    points: p.points.into_iter().map(place).collect(),
                    closed: p.closed,
                })
                .collect()
        }
        _ => Vec::new(),
    }
}

/// Which ends get an arrowhead, and how it looks.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum HeadStyle {
    Closed,
    Open,
    Circle,
}

/// Parses a `heads` value: `none`, `start`, `end` or `both`, optionally
/// followed by `:open`, `:closed` (the default) or `:circle`.
pub fn parse_heads(v: &str) -> (bool, bool, HeadStyle) {
    let (which, style) = v.split_once(':').unwrap_or((v, "closed"));
    let style = match style {
        "open" => HeadStyle::Open,
        "circle" => HeadStyle::Circle,
        _ => HeadStyle::Closed,
    };
    match which {
        "start" => (true, false, style),
        "end" => (false, true, style),
        "both" => (true, true, style),
        _ => (false, false, style),
    }
}

/// The default heads of a shape type.
pub fn default_heads(kind: &str) -> &'static str {
    match kind {
        "arrow" | "curvedArrow" => "end",
        "doubleArrow" => "both",
        "axes" => "end",
        _ => "none",
    }
}

fn signed_area(poly: &[P]) -> f64 {
    let n = poly.len();
    (0..n)
        .map(|i| {
            let (a, b) = (poly[i], poly[(i + 1) % n]);
            a.0 * b.1 - b.0 * a.1
        })
        .sum::<f64>()
        / 2.0
}

fn oriented(mut poly: Vec<P>) -> Vec<P> {
    if signed_area(&poly) < 0.0 {
        poly.reverse();
    }
    poly
}

/// A pie slice at `c` from direction `a0` turning by `turn` (radians).
fn slice(c: P, r: f64, a0: f64, turn: f64) -> Vec<P> {
    let steps = ((turn.abs() / (PI / 12.0)).ceil() as usize).max(1);
    let mut poly = vec![c];
    for i in 0..=steps {
        let a = a0 + turn * i as f64 / steps as f64;
        poly.push((c.0 + r * a.cos(), c.1 + r * a.sin()));
    }
    poly
}

/// Polygons covering a polyline of half width `r`: one quad per segment,
/// round joins, and round or flat caps.
fn polyline_polys(pts: &[P], is_closed: bool, r: f64, round_caps: bool, out: &mut Vec<Vec<P>>) {
    let mut pts: Vec<P> = pts.to_vec();
    pts.dedup_by(|a, b| (a.0 - b.0).abs() < 1e-6 && (a.1 - b.1).abs() < 1e-6);
    if is_closed && pts.len() > 2 && pts.first() == pts.last() {
        pts.pop();
    }
    let n = pts.len();
    if n == 0 {
        return;
    }
    if n == 1 {
        out.push(slice(pts[0], r, 0.0, TAU).split_off(1));
        return;
    }
    let segs = if is_closed && n > 2 { n } else { n - 1 };
    let dir = |i: usize| -> f64 {
        let (a, b) = (pts[i % n], pts[(i + 1) % n]);
        (b.1 - a.1).atan2(b.0 - a.0)
    };
    for i in 0..segs {
        let (a, b) = (pts[i], pts[(i + 1) % n]);
        let d = dir(i);
        let (nx, ny) = (-d.sin() * r, d.cos() * r);
        out.push(oriented(vec![
            (a.0 + nx, a.1 + ny),
            (b.0 + nx, b.1 + ny),
            (b.0 - nx, b.1 - ny),
            (a.0 - nx, a.1 - ny),
        ]));
    }
    // Joins.
    let joins: Vec<usize> = if is_closed && n > 2 {
        (0..n).collect()
    } else {
        (1..n - 1).collect()
    };
    for j in joins {
        let d0 = dir((j + segs - 1) % segs);
        let d1 = dir(j % segs);
        let mut turn = d1 - d0;
        while turn > PI {
            turn -= TAU;
        }
        while turn < -PI {
            turn += TAU;
        }
        if turn.abs() < 0.03 {
            continue;
        }
        // The outer side of the turn.
        let (a0, t) = if turn > 0.0 {
            (d0 - PI / 2.0, turn)
        } else {
            (d0 + PI / 2.0, turn)
        };
        out.push(oriented(slice(pts[j], r, a0, t)));
    }
    if !(is_closed && n > 2) && round_caps {
        let d_start = dir(0);
        let d_end = dir(n - 2);
        out.push(oriented(slice(pts[0], r, d_start + PI / 2.0, PI)));
        out.push(oriented(slice(pts[n - 1], r, d_end - PI / 2.0, PI)));
    }
}

/// Splits a polyline into dashes of `on` pt with gaps of `off` pt.
fn dashes(pts: &[P], is_closed: bool, on: f64, off: f64) -> Vec<Vec<P>> {
    let mut line = pts.to_vec();
    if is_closed && let Some(&first) = pts.first() {
        line.push(first);
    }
    let mut out = Vec::new();
    let mut current: Vec<P> = Vec::new();
    let mut drawing = true;
    let mut left = on;
    if let Some(&first) = line.first() {
        current.push(first);
    }
    for w in line.windows(2) {
        let (mut a, b) = (w[0], w[1]);
        let mut seg = (b.0 - a.0).hypot(b.1 - a.1);
        while seg > 1e-9 {
            if seg < left {
                left -= seg;
                if drawing {
                    current.push(b);
                }
                break;
            }
            let t = left / seg;
            let m = (a.0 + (b.0 - a.0) * t, a.1 + (b.1 - a.1) * t);
            if drawing {
                current.push(m);
                out.push(std::mem::take(&mut current));
            } else {
                current = vec![m];
            }
            drawing = !drawing;
            seg -= left;
            a = m;
            left = if drawing { on } else { off };
        }
    }
    if drawing && current.len() > 1 {
        out.push(current);
    }
    out
}

fn head_polys(tip: P, from: P, width: f64, style: HeadStyle, out: &mut Vec<Vec<P>>) {
    let len = (width * 3.5 + 5.0).max(6.0);
    let d = (tip.1 - from.1).atan2(tip.0 - from.0);
    let back = |angle: f64| {
        (
            tip.0 - len * (d + angle).cos(),
            tip.1 - len * (d + angle).sin(),
        )
    };
    match style {
        HeadStyle::Closed => {
            out.push(oriented(vec![tip, back(0.45), back(-0.45)]));
        }
        HeadStyle::Open => {
            polyline_polys(&[back(0.5), tip, back(-0.5)], false, width / 2.0, true, out);
        }
        HeadStyle::Circle => {
            let r = len * 0.32;
            let c = (tip.0 - r * d.cos(), tip.1 - r * d.sin());
            out.push(oriented(slice(c, r, 0.0, TAU).split_off(1)));
        }
    }
}

/// Joins polygons of equal orientation into one list for the nonzero
/// rule: each one is reached from the first point and left back to it
/// along the same line.
pub(crate) fn join_polys(polys: &[Vec<P>]) -> Vec<P> {
    let mut out: Vec<P> = Vec::new();
    let Some(anchor) = polys.iter().find_map(|p| p.first().copied()) else {
        return out;
    };
    for poly in polys.iter().filter(|p| p.len() >= 3) {
        let start = poly[0];
        if !out.is_empty() {
            out.push(start);
        }
        out.extend_from_slice(poly);
        out.push(start);
        out.push(anchor);
    }
    out
}

fn flat(points: &[P], xf: &Transform) -> Vec<f32> {
    points
        .iter()
        .flat_map(|p| {
            let q = geometry::apply(xf, *p);
            [q.0 as f32, q.1 as f32]
        })
        .collect()
}

/// The filled outline and fill area of shape lines drawn with `width`.
pub fn outline_of(
    paths: &[Path],
    width: f64,
    line_style: &LineStyle,
    heads: &str,
    xf: &Transform,
) -> (Vec<f32>, Vec<f32>) {
    let r = (width / 2.0).max(0.05);
    let mut polys = Vec::new();
    for path in paths {
        match line_style {
            LineStyle::Dashed => {
                let on = (width * 4.0).max(4.0);
                for d in dashes(&path.points, path.closed, on, on * 0.6) {
                    polyline_polys(&d, false, r, false, &mut polys);
                }
            }
            LineStyle::Dotted => {
                let gap = (width * 2.5).max(2.5);
                for d in dashes(&path.points, path.closed, 0.01, gap) {
                    polys.push(oriented(slice(d[0], r, 0.0, TAU).split_off(1)));
                }
            }
            _ => polyline_polys(&path.points, path.closed, r, true, &mut polys),
        }
    }
    let (start, end, style) = parse_heads(heads);
    let open_paths: Vec<&Path> = paths.iter().filter(|p| !p.closed).collect();
    if let Some(first) = open_paths.first()
        && first.points.len() >= 2
    {
        let n = first.points.len();
        let along = |from_end: bool| -> (P, P) {
            // A point about one head length back, for the direction.
            let len = (width * 3.5 + 5.0).max(6.0);
            let seq: Vec<P> = if from_end {
                first.points.iter().rev().copied().collect()
            } else {
                first.points.clone()
            };
            let tip = seq[0];
            let mut back = seq[1];
            for p in &seq[1..] {
                back = *p;
                if (p.0 - tip.0).hypot(p.1 - tip.1) >= len {
                    break;
                }
            }
            (tip, back)
        };
        if start {
            let (tip, back) = along(false);
            head_polys(tip, back, width, style, &mut polys);
        }
        if end && n >= 2 {
            let (tip, back) = along(true);
            head_polys(tip, back, width, style, &mut polys);
        }
        // Axes: the vertical axis has its head too.
        if end && open_paths.len() > 1 && open_paths[1].points.len() == 2 && heads_on_all(paths) {
            let p = &open_paths[1].points;
            head_polys(p[1], p[0], width, style, &mut polys);
        }
    }
    let fill = paths
        .iter()
        .find(|p| p.closed && p.points.len() >= 3)
        .map(|p| flat(&p.points, xf))
        .unwrap_or_default();
    (flat(&join_polys(&polys), xf), fill)
}

/// Axes are the only shape whose first two open lines both carry a head.
fn heads_on_all(paths: &[Path]) -> bool {
    paths.len() > 2 && paths.iter().all(|p| !p.closed)
}

/// The outline and fill area of a shape stroke, or `None` when the stroke
/// is no shape (or a shape this version cannot draw).
pub fn stroke_geometry(stroke: &Stroke) -> Option<(Vec<f32>, Vec<f32>)> {
    let shape = stroke.shape()?;
    let paths = centerlines(shape);
    if paths.is_empty() {
        return None;
    }
    let kind = shape.get("type").and_then(Value::as_str).unwrap_or("");
    let heads = stroke
        .heads()
        .or_else(|| shape.get("heads").and_then(Value::as_str))
        .unwrap_or(default_heads(kind));
    let xf = stroke.transform.unwrap_or(geometry::IDENTITY);
    let (outline, fill) = outline_of(
        &paths,
        stroke.style.width,
        &stroke.style.line_style,
        heads,
        &xf,
    );
    let fill = if stroke.fill().is_some() {
        fill
    } else {
        Vec::new()
    };
    Some((outline, fill))
}

/// The points to store for a shape: its centerline, so a reader without
/// shapes draws something close.
pub fn approximation(m: &Map<String, Value>) -> Vec<P> {
    let mut out = Vec::new();
    for p in centerlines(m) {
        out.extend_from_slice(&p.points);
        if p.closed
            && let Some(&first) = p.points.first()
        {
            out.push(first);
        }
    }
    out
}

/// The four corners of a stroke for anchors (connectors, PAG-21): the
/// rotated box of a box shape or an ellipse, otherwise the box around its
/// outline. Clockwise from the top left.
pub fn stroke_corners(stroke: &Stroke, bbox: [f64; 4]) -> [P; 4] {
    let xf = stroke.transform.unwrap_or(geometry::IDENTITY);
    if let Some(m) = stroke.shape() {
        let kind = m.get("type").and_then(Value::as_str).unwrap_or("");
        let rect = if is_box_kind(kind) {
            Some((
                f(m, "x", 0.0),
                f(m, "y", 0.0),
                f(m, "w", 1.0),
                f(m, "h", 1.0),
                f(m, "rot", 0.0),
            ))
        } else if kind == "circle" || kind == "ellipse" {
            let (rx, ry) = (f(m, "rx", 1.0), f(m, "ry", 1.0));
            Some((
                f(m, "cx", 0.0) - rx,
                f(m, "cy", 0.0) - ry,
                2.0 * rx,
                2.0 * ry,
                f(m, "rot", 0.0),
            ))
        } else {
            None
        };
        if let Some((x, y, w, h, rot)) = rect {
            let c = (x + w / 2.0, y + h / 2.0);
            let (s, co) = rot.to_radians().sin_cos();
            let at = |dx: f64, dy: f64| {
                geometry::apply(&xf, (c.0 + dx * co - dy * s, c.1 + dx * s + dy * co))
            };
            return [
                at(-w / 2.0, -h / 2.0),
                at(w / 2.0, -h / 2.0),
                at(w / 2.0, h / 2.0),
                at(-w / 2.0, h / 2.0),
            ];
        }
    }
    [
        (bbox[0], bbox[1]),
        (bbox[2], bbox[1]),
        (bbox[2], bbox[3]),
        (bbox[0], bbox[3]),
    ]
}

/// Area inside a closed polygon given as a flat list, pt².
pub fn polygon_area(flat: &[f32]) -> f64 {
    let pts: Vec<P> = flat
        .chunks_exact(2)
        .map(|c| (f64::from(c[0]), f64::from(c[1])))
        .collect();
    signed_area(&pts).abs()
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    fn map(v: Value) -> Map<String, Value> {
        match v {
            Value::Object(m) => m,
            _ => unreachable!(),
        }
    }

    #[test]
    fn outline_of_a_line_has_the_line_width() {
        let m = map(json!({"type": "line", "points": [[0, 0], [100, 0]]}));
        let (outline, fill) = outline_of(
            &centerlines(&m),
            2.0,
            &LineStyle::Solid,
            "none",
            &geometry::IDENTITY,
        );
        assert!(fill.is_empty());
        let b = geometry::bbox_of(&outline).unwrap();
        assert!((b[1] + 1.0).abs() < 1e-6 && (b[3] - 1.0).abs() < 1e-6);
        assert!((b[0] + 1.0).abs() < 1e-6 && (b[2] - 101.0).abs() < 1e-6);
    }

    #[test]
    fn filled_rectangle_area() {
        let m = map(json!({"type": "rectangle", "x": 0, "y": 0, "w": 50, "h": 40, "rot": 0}));
        let (_, fill) = outline_of(
            &centerlines(&m),
            1.0,
            &LineStyle::Solid,
            "none",
            &geometry::IDENTITY,
        );
        assert!((polygon_area(&fill) - 2000.0).abs() < 1e-6);
    }

    #[test]
    fn dashes_split_a_line() {
        let d = dashes(&[(0.0, 0.0), (100.0, 0.0)], false, 10.0, 5.0);
        assert_eq!(d.len(), 7);
        assert_eq!(d[0], vec![(0.0, 0.0), (10.0, 0.0)]);
        assert_eq!(d[1][0], (15.0, 0.0));
    }

    #[test]
    fn heads_parse() {
        assert_eq!(parse_heads("both:open"), (true, true, HeadStyle::Open));
        assert_eq!(parse_heads("end"), (false, true, HeadStyle::Closed));
        assert!(!parse_heads("none").0);
    }
}
