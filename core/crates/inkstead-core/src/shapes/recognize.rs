// SPDX-License-Identifier: GPL-3.0-or-later

//! Shape recognition (PEN-18): geometric fitting of a hand-drawn stroke.
//! Lines and circles are fitted with least squares, corners are found by
//! simplifying the resampled path, and each candidate is checked against
//! how far the drawn points lie from it. The result depends only on the
//! stored points, so every platform gets the same shape.

use serde_json::{Map, Value, json};

use super::{P, ShapeFit, points_value, r2, snap_angle};
use crate::ink::{InkPoint, StrokeStyle, Tool};

/// Strokes smaller than this (8 mm, in pt) are never shapes: a pause in
/// handwriting must not turn an "o" into a circle.
pub const MIN_SIZE: f64 = 8.0 * 72.0 / 25.4;

const SAMPLES: usize = 64;

/// The shortest segment of a recognized polyline (about 5 mm): the teeth
/// of handwriting are shorter.
const MIN_SEGMENT_PT: f64 = 15.0;

pub(crate) fn path_length(pts: &[P]) -> f64 {
    pts.windows(2)
        .map(|w| (w[1].0 - w[0].0).hypot(w[1].1 - w[0].1))
        .sum()
}

/// `n` points spaced evenly along the path.
pub(crate) fn resample(pts: &[P], n: usize) -> Vec<P> {
    let total = path_length(pts);
    if pts.len() < 2 || total < 1e-9 || n < 2 {
        return pts.to_vec();
    }
    let step = total / (n - 1) as f64;
    let mut out = vec![pts[0]];
    let mut acc = 0.0;
    let mut prev = pts[0];
    let mut i = 1;
    while i < pts.len() && out.len() < n {
        let cur = pts[i];
        let d = (cur.0 - prev.0).hypot(cur.1 - prev.1);
        if d > 1e-12 && acc + d >= step {
            let t = (step - acc) / d;
            let q = (prev.0 + t * (cur.0 - prev.0), prev.1 + t * (cur.1 - prev.1));
            out.push(q);
            prev = q;
            acc = 0.0;
        } else {
            acc += d;
            prev = cur;
            i += 1;
        }
    }
    while out.len() < n {
        out.push(pts[pts.len() - 1]);
    }
    out
}

fn bbox(pts: &[P]) -> [f64; 4] {
    let mut b = [f64::MAX, f64::MAX, f64::MIN, f64::MIN];
    for p in pts {
        b[0] = b[0].min(p.0);
        b[1] = b[1].min(p.1);
        b[2] = b[2].max(p.0);
        b[3] = b[3].max(p.1);
    }
    b
}

fn dist(a: P, b: P) -> f64 {
    (a.0 - b.0).hypot(a.1 - b.1)
}

fn seg_dist(p: P, a: P, b: P) -> f64 {
    crate::ink::geometry::point_segment_distance(p, a, b)
}

/// Largest distance of the points from the line through `a` and `b`.
fn max_line_deviation(pts: &[P], a: P, b: P) -> f64 {
    pts.iter().map(|p| seg_dist(*p, a, b)).fold(0.0, f64::max)
}

/// Douglas-Peucker simplification of an open polyline; returns indices.
fn simplify(pts: &[P], eps: f64) -> Vec<usize> {
    fn rec(pts: &[P], lo: usize, hi: usize, eps: f64, out: &mut Vec<usize>) {
        if hi <= lo + 1 {
            return;
        }
        let (mut best, mut at) = (0.0, lo);
        for i in lo + 1..hi {
            let d = seg_dist(pts[i], pts[lo], pts[hi]);
            if d > best {
                best = d;
                at = i;
            }
        }
        if best > eps {
            rec(pts, lo, at, eps, out);
            out.push(at);
            rec(pts, at, hi, eps, out);
        }
    }
    if pts.len() < 2 {
        return (0..pts.len()).collect();
    }
    let mut out = vec![0];
    rec(pts, 0, pts.len() - 1, eps, &mut out);
    out.push(pts.len() - 1);
    out
}

/// [`simplify`] without recursion, for long point lists (a polyline of
/// thousands of taps): the kept indices in order.
pub(crate) fn simplify_indices(pts: &[P], eps: f64) -> Vec<usize> {
    if pts.len() < 3 {
        return (0..pts.len()).collect();
    }
    let mut keep = vec![false; pts.len()];
    keep[0] = true;
    keep[pts.len() - 1] = true;
    let mut stack = vec![(0, pts.len() - 1)];
    while let Some((lo, hi)) = stack.pop() {
        if hi <= lo + 1 {
            continue;
        }
        let (mut best, mut at) = (0.0, lo);
        for i in lo + 1..hi {
            let d = seg_dist(pts[i], pts[lo], pts[hi]);
            if d > best {
                best = d;
                at = i;
            }
        }
        if best > eps {
            keep[at] = true;
            stack.push((lo, at));
            stack.push((at, hi));
        }
    }
    (0..pts.len()).filter(|&i| keep[i]).collect()
}

/// Turning angles between consecutive segments, radians, signed.
fn turns(pts: &[P]) -> Vec<f64> {
    pts.windows(3)
        .filter_map(|w| {
            let a = (w[1].0 - w[0].0, w[1].1 - w[0].1);
            let b = (w[2].0 - w[1].0, w[2].1 - w[1].1);
            if a.0.hypot(a.1) < 1e-9 || b.0.hypot(b.1) < 1e-9 {
                return None;
            }
            Some((a.0 * b.1 - a.1 * b.0).atan2(a.0 * b.0 + a.1 * b.1))
        })
        .collect()
}

fn map(v: Value) -> Map<String, Value> {
    match v {
        Value::Object(m) => m,
        _ => Map::new(),
    }
}

fn fit(v: Value) -> ShapeFit {
    ShapeFit::from_params(map(v))
}

fn line_fit(pts: &[P], kind: &str) -> ShapeFit {
    let a = pts[0];
    let b = snap_angle(a, pts[pts.len() - 1]);
    fit(json!({
        "type": kind,
        "points": points_value(&[(r2(a.0), r2(a.1)), (r2(b.0), r2(b.1))]),
    }))
}

/// Is the path straight: the chord is nearly as long as the path and no
/// point strays far from it.
fn is_straight(pts: &[P]) -> bool {
    let len = path_length(pts);
    if len < 1e-9 {
        return false;
    }
    let (a, b) = (pts[0], pts[pts.len() - 1]);
    let chord = dist(a, b);
    chord / len > 0.94 && max_line_deviation(pts, a, b) < (0.05 * chord).max(2.0)
}

struct Ellipse {
    c: P,
    rx: f64,
    ry: f64,
    rot: f64,
    /// Mean distance of the points from the ellipse, pt (approximate).
    err: f64,
}

fn fit_ellipse(pts: &[P]) -> Option<Ellipse> {
    let n = pts.len() as f64;
    if n < 8.0 {
        return None;
    }
    let c = (
        pts.iter().map(|p| p.0).sum::<f64>() / n,
        pts.iter().map(|p| p.1).sum::<f64>() / n,
    );
    let (mut sxx, mut syy, mut sxy) = (0.0, 0.0, 0.0);
    for p in pts {
        let (dx, dy) = (p.0 - c.0, p.1 - c.1);
        sxx += dx * dx;
        syy += dy * dy;
        sxy += dx * dy;
    }
    sxx /= n;
    syy /= n;
    sxy /= n;
    let rot = 0.5 * (2.0 * sxy).atan2(sxx - syy);
    let (s, co) = rot.sin_cos();
    let (mut uu, mut vv) = (0.0, 0.0);
    let local: Vec<P> = pts
        .iter()
        .map(|p| {
            let (dx, dy) = (p.0 - c.0, p.1 - c.1);
            (dx * co + dy * s, -dx * s + dy * co)
        })
        .collect();
    for (u, v) in &local {
        uu += u * u;
        vv += v * v;
    }
    let mut rx = (2.0 * uu / n).sqrt();
    let mut ry = (2.0 * vv / n).sqrt();
    if rx < 1e-6 || ry < 1e-6 {
        return None;
    }
    let rho = |u: f64, v: f64, rx: f64, ry: f64| ((u / rx).powi(2) + (v / ry).powi(2)).sqrt();
    let k = local.iter().map(|(u, v)| rho(*u, *v, rx, ry)).sum::<f64>() / n;
    rx *= k;
    ry *= k;
    let mean_r = (rx + ry) / 2.0;
    let err = local
        .iter()
        .map(|(u, v)| (rho(*u, *v, rx, ry) - 1.0).abs())
        .sum::<f64>()
        / n
        * mean_r;
    Some(Ellipse {
        c,
        rx,
        ry,
        rot: rot.to_degrees(),
        err,
    })
}

/// Least-squares circle through the points (Kåsa): center and radius.
fn fit_circle(pts: &[P]) -> Option<(P, f64)> {
    let n = pts.len() as f64;
    let (mx, my) = (
        pts.iter().map(|p| p.0).sum::<f64>() / n,
        pts.iter().map(|p| p.1).sum::<f64>() / n,
    );
    let (mut suu, mut svv, mut suv, mut suuu, mut svvv, mut suvv, mut svuu) =
        (0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0);
    for p in pts {
        let (u, v) = (p.0 - mx, p.1 - my);
        suu += u * u;
        svv += v * v;
        suv += u * v;
        suuu += u * u * u;
        svvv += v * v * v;
        suvv += u * v * v;
        svuu += v * u * u;
    }
    let det = suu * svv - suv * suv;
    if det.abs() < 1e-9 {
        return None;
    }
    let b1 = 0.5 * (suuu + suvv);
    let b2 = 0.5 * (svvv + svuu);
    let uc = (b1 * svv - b2 * suv) / det;
    let vc = (suu * b2 - suv * b1) / det;
    let r = (uc * uc + vc * vc + (suu + svv) / n).sqrt();
    Some(((mx + uc, my + vc), r))
}

/// The corners of a closed loop: simplification started at the point
/// farthest from the center, so the result does not depend on where the
/// pen started.
fn loop_corners(pts: &[P], eps: f64) -> Vec<P> {
    let n = pts.len() as f64;
    let c = (
        pts.iter().map(|p| p.0).sum::<f64>() / n,
        pts.iter().map(|p| p.1).sum::<f64>() / n,
    );
    let start = pts
        .iter()
        .enumerate()
        .max_by(|a, b| dist(*a.1, c).total_cmp(&dist(*b.1, c)))
        .map(|(i, _)| i)
        .unwrap_or(0);
    let mut ring: Vec<P> = pts[start..].iter().chain(&pts[..start]).copied().collect();
    ring.push(ring[0]);
    let idx = simplify(&ring, eps);
    let mut corners: Vec<P> = idx.iter().map(|&i| ring[i]).collect();
    corners.pop();
    // Merge corners that are very close, and drop nearly straight ones.
    let mut changed = true;
    while changed && corners.len() > 3 {
        changed = false;
        let k = corners.len();
        for i in 0..k {
            let (a, b, c2) = (corners[(i + k - 1) % k], corners[i], corners[(i + 1) % k]);
            let v1 = (b.0 - a.0, b.1 - a.1);
            let v2 = (c2.0 - b.0, c2.1 - b.1);
            let ang = (v1.0 * v2.1 - v1.1 * v2.0)
                .atan2(v1.0 * v2.0 + v1.1 * v2.1)
                .abs();
            if ang < 20f64.to_radians() || dist(a, b) < eps * 0.8 {
                corners.remove(i);
                changed = true;
                break;
            }
        }
    }
    corners
}

fn polygon_error(pts: &[P], corners: &[P]) -> f64 {
    let k = corners.len();
    pts.iter()
        .map(|p| {
            (0..k)
                .map(|i| seg_dist(*p, corners[i], corners[(i + 1) % k]))
                .fold(f64::MAX, f64::min)
        })
        .sum::<f64>()
        / pts.len() as f64
}

fn interior_angles(corners: &[P]) -> Vec<f64> {
    let k = corners.len();
    (0..k)
        .map(|i| {
            let (a, b, c) = (corners[(i + k - 1) % k], corners[i], corners[(i + 1) % k]);
            let v1 = (a.0 - b.0, a.1 - b.1);
            let v2 = (c.0 - b.0, c.1 - b.1);
            (v1.0 * v2.1 - v1.1 * v2.0)
                .atan2(v1.0 * v2.0 + v1.1 * v2.1)
                .abs()
                .to_degrees()
        })
        .collect()
}

/// A four-cornered loop as a rectangle, square or diamond, if it is one.
fn quad_fit(pts: &[P], corners: &[P]) -> Option<ShapeFit> {
    let angles = interior_angles(corners);
    let sides: Vec<f64> = (0..4)
        .map(|i| dist(corners[i], corners[(i + 1) % 4]))
        .collect();
    if angles.iter().all(|a| (a - 90.0).abs() < 14.0) {
        // Rectangle: the rotation is the mean edge direction modulo 90°.
        let (mut sx, mut sy) = (0.0, 0.0);
        for i in 0..4 {
            let (a, b) = (corners[i], corners[(i + 1) % 4]);
            let d = (b.1 - a.1).atan2(b.0 - a.0) * 4.0;
            let l = dist(a, b);
            sx += l * d.cos();
            sy += l * d.sin();
        }
        let mut rot = sy.atan2(sx).to_degrees() / 4.0;
        if rot.abs() < 5.0 {
            rot = 0.0;
        }
        let (s, co) = rot.to_radians().sin_cos();
        let local: Vec<P> = pts
            .iter()
            .map(|p| (p.0 * co + p.1 * s, -p.0 * s + p.1 * co))
            .collect();
        let b = bbox(&local);
        let (mut w, mut h) = (b[2] - b[0], b[3] - b[1]);
        let lc = ((b[0] + b[2]) / 2.0, (b[1] + b[3]) / 2.0);
        let mut kind = "rectangle";
        if (w - h).abs() / w.max(h) < 0.1 {
            kind = "square";
            let d = (w + h) / 2.0;
            w = d;
            h = d;
        }
        let c = (lc.0 * co - lc.1 * s, lc.0 * s + lc.1 * co);
        return Some(fit(json!({
            "type": kind, "x": r2(c.0 - w / 2.0), "y": r2(c.1 - h / 2.0),
            "w": r2(w), "h": r2(h), "rot": r2(rot),
        })));
    }
    let mean = sides.iter().sum::<f64>() / 4.0;
    if sides.iter().all(|s| (s - mean).abs() / mean < 0.2) {
        // A diamond: corners at the middle of its box sides.
        let b = bbox(corners);
        return Some(fit(json!({
            "type": "diamond", "x": r2(b[0]), "y": r2(b[1]),
            "w": r2(b[2] - b[0]), "h": r2(b[3] - b[1]), "rot": 0,
        })));
    }
    trapezoid_fit(pts, corners)
}

/// The direction of a side in degrees, modulo 180.
fn side_dir(a: P, b: P) -> f64 {
    (b.1 - a.1).atan2(b.0 - a.0).to_degrees().rem_euclid(180.0)
}

fn dir_diff(a: f64, b: f64) -> f64 {
    let d = (a - b).rem_euclid(180.0);
    d.min(180.0 - d)
}

/// A four-cornered loop with one pair of parallel sides (PEN-33): a
/// trapezoid, its longer parallel side as the base. The panel's trapezoid
/// is symmetric, so the top side is centered over the base with the drawn
/// top's length (`inset` is how far in each top corner is, as a share of
/// the width).
fn trapezoid_fit(pts: &[P], corners: &[P]) -> Option<ShapeFit> {
    let side = |i: usize| (corners[i], corners[(i + 1) % 4]);
    for pair in [(0usize, 2usize), (1, 3)] {
        let (a, b) = (side(pair.0), side(pair.1));
        let (other1, other2) = (side((pair.0 + 1) % 4), side((pair.1 + 1) % 4));
        let parallel = dir_diff(side_dir(a.0, a.1), side_dir(b.0, b.1)) < 9.0;
        let legs_parallel =
            dir_diff(side_dir(other1.0, other1.1), side_dir(other2.0, other2.1)) < 9.0;
        if !parallel || legs_parallel {
            continue;
        }
        let (la, lb) = (dist(a.0, a.1), dist(b.0, b.1));
        let (base, top) = if la >= lb { (a, b) } else { (b, a) };
        if dist(top.0, top.1) > 0.92 * dist(base.0, base.1) {
            continue;
        }
        // The base runs left to right in the shape's frame, the top above it.
        let mid_base = ((base.0.0 + base.1.0) / 2.0, (base.0.1 + base.1.1) / 2.0);
        let mid_top = ((top.0.0 + top.1.0) / 2.0, (top.0.1 + top.1.1) / 2.0);
        let mut ang = (base.1.1 - base.0.1).atan2(base.1.0 - base.0.0);
        // The top must be "up" (negative local y): turn half a turn if not.
        let up = (mid_top.0 - mid_base.0, mid_top.1 - mid_base.1);
        let (s, c) = ang.sin_cos();
        if -up.0 * s + up.1 * c > 0.0 {
            ang += std::f64::consts::PI;
        }
        let mut rot = ang.to_degrees();
        rot = (rot + 180.0).rem_euclid(360.0) - 180.0;
        // Within 5° of upright, on its side or upside down: snapped.
        let quarter = (rot / 90.0).round() * 90.0;
        if (rot - quarter).abs() < 5.0 {
            rot = if quarter == -180.0 { 180.0 } else { quarter };
        }
        let (s, c) = rot.to_radians().sin_cos();
        let local: Vec<P> = pts
            .iter()
            .map(|p| (p.0 * c + p.1 * s, -p.0 * s + p.1 * c))
            .collect();
        let bb = bbox(&local);
        let (w, h) = (bb[2] - bb[0], bb[3] - bb[1]);
        if w < 1.0 || h < 1.0 {
            continue;
        }
        let lc = ((bb[0] + bb[2]) / 2.0, (bb[1] + bb[3]) / 2.0);
        let center = (lc.0 * c - lc.1 * s, lc.0 * s + lc.1 * c);
        // The top's length from the drawn area: a trapezoid of base w and
        // height h with top t covers (w + t) / 2 * h. Robust to where the
        // corners were sampled.
        let n = pts.len();
        let area = ((0..n)
            .map(|i| {
                let (p, q) = (pts[i], pts[(i + 1) % n]);
                p.0 * q.1 - q.0 * p.1
            })
            .sum::<f64>()
            / 2.0)
            .abs();
        let top_len = (2.0 * area / h - w).clamp(0.0, w);
        let inset = ((1.0 - top_len / w) / 2.0).clamp(0.02, 0.48);
        return Some(fit(json!({
            "type": "trapezoid", "x": r2(center.0 - w / 2.0), "y": r2(center.1 - h / 2.0),
            "w": r2(w), "h": r2(h), "rot": r2(rot), "inset": r2(inset),
        })));
    }
    None
}

/// How close a loop must be to the heart (mean distance as a share of the
/// diagonal, measured both ways).
const HEART_ERROR: f64 = 0.03;

/// The heart of the shape panel in the box `b`, as a loop of `n` points.
fn heart_template(b: [f64; 4], n: usize) -> Vec<P> {
    let mut m = Map::new();
    m.insert("type".into(), json!("heart"));
    m.insert("x".into(), json!(b[0]));
    m.insert("y".into(), json!(b[1]));
    m.insert("w".into(), json!(b[2] - b[0]));
    m.insert("h".into(), json!(b[3] - b[1]));
    let pts = super::render::centerlines(&m)
        .into_iter()
        .next()
        .map(|p| p.points)
        .unwrap_or_default();
    let mut ring = pts.clone();
    if let Some(&f0) = pts.first() {
        ring.push(f0);
    }
    resample(&ring, n)
}

/// Mean distance from each point of `a` to the loop `b`.
fn mean_loop_distance(a: &[P], b: &[P]) -> f64 {
    let k = b.len();
    a.iter()
        .map(|p| {
            (0..k)
                .map(|i| seg_dist(*p, b[i], b[(i + 1) % k]))
                .fold(f64::MAX, f64::min)
        })
        .sum::<f64>()
        / a.len().max(1) as f64
}

/// A heart drawn upright (PEN-33): the closed loop lies close to the
/// panel's heart in the same box, both ways round. Returns the fit and
/// how far it is, as a share of the box diagonal.
fn heart_fit(ring: &[P]) -> Option<(ShapeFit, f64)> {
    let b = bbox(ring);
    let (w, h) = (b[2] - b[0], b[3] - b[1]);
    let diag = w.hypot(h);
    if diag < MIN_SIZE || w / h > 1.8 || h / w > 1.8 {
        return None;
    }
    let tpl = heart_template(b, SAMPLES);
    let err = mean_loop_distance(ring, &tpl).max(mean_loop_distance(&tpl, ring)) / diag;
    Some((
        fit(json!({
            "type": "heart", "x": r2(b[0]), "y": r2(b[1]), "w": r2(w), "h": r2(h), "rot": 0,
        })),
        err,
    ))
}

/// An open stroke of three or more straight segments (PEN-33): a
/// polyline through its corners. Each segment must be straight and long
/// enough that a zigzag of handwriting ("www") never qualifies.
fn polyline_fit(pts: &[P], diag: f64) -> Option<ShapeFit> {
    let idx = simplify_indices(pts, 0.03 * diag);
    let corners: Vec<P> = idx.iter().map(|&i| pts[i]).collect();
    if corners.len() < 4 {
        return None;
    }
    let len = path_length(pts);
    for w in idx.windows(2) {
        let (a, b) = (pts[w[0]], pts[w[1]]);
        let seg = dist(a, b);
        if seg < MIN_SEGMENT_PT || seg < 0.08 * len {
            return None;
        }
        // Straight: the drawn points between two corners stay close to
        // the line between them.
        if max_line_deviation(&pts[w[0]..=w[1]], a, b) > 0.018 * diag {
            return None;
        }
    }
    for t in turns(&corners) {
        if t.abs() < 25f64.to_radians() {
            return None;
        }
    }
    let pts_v: Vec<P> = corners.iter().map(|p| (r2(p.0), r2(p.1))).collect();
    Some(fit(
        json!({ "type": "polyline", "points": points_value(&pts_v) }),
    ))
}

fn star_fit(corners: &[P]) -> Option<ShapeFit> {
    let k = corners.len();
    if !k.is_multiple_of(2) || !(10..=16).contains(&k) {
        return None;
    }
    let n = k as f64;
    let c = (
        corners.iter().map(|p| p.0).sum::<f64>() / n,
        corners.iter().map(|p| p.1).sum::<f64>() / n,
    );
    let d: Vec<f64> = corners.iter().map(|p| dist(*p, c)).collect();
    let (even, odd): (Vec<f64>, Vec<f64>) = (
        d.iter().step_by(2).copied().collect(),
        d.iter().skip(1).step_by(2).copied().collect(),
    );
    let (outer, inner) = if even.iter().sum::<f64>() > odd.iter().sum::<f64>() {
        (even, odd)
    } else {
        (odd, even)
    };
    let max_inner = inner.iter().copied().fold(0.0, f64::max);
    let min_outer = outer.iter().copied().fold(f64::MAX, f64::min);
    if max_inner >= min_outer * 0.8 {
        return None;
    }
    let ro = outer.iter().sum::<f64>() / outer.len() as f64;
    let ri = inner.iter().sum::<f64>() / inner.len() as f64;
    Some(fit(json!({
        "type": "star", "x": r2(c.0 - ro), "y": r2(c.1 - ro), "w": r2(2.0 * ro),
        "h": r2(2.0 * ro), "rot": 0, "n": k / 2, "inner": r2(ri / ro),
    })))
}

fn closed_fit(pts: &[P], diag: f64) -> Option<ShapeFit> {
    let ellipse = fit_ellipse(pts);
    let corners = loop_corners(pts, 0.06 * diag);
    let poly_err = if corners.len() >= 3 {
        polygon_error(pts, &corners)
    } else {
        f64::MAX
    };
    let ell_err = ellipse.as_ref().map_or(f64::MAX, |e| e.err);
    let poly_ok = (3..=8).contains(&corners.len()) && poly_err < 0.035 * diag;
    if poly_ok && poly_err < ell_err * 0.75 {
        if corners.len() == 4
            && let Some(q) = quad_fit(pts, &corners)
        {
            return Some(q);
        }
        let pts_v: Vec<P> = corners.iter().map(|p| (r2(p.0), r2(p.1))).collect();
        return Some(fit(json!({
            "type": "polygon", "points": points_value(&pts_v), "closed": true,
        })));
    }
    if let Some(s) = star_fit(&corners)
        && polygon_error(pts, &corners) < 0.035 * diag
    {
        return Some(s);
    }
    let e = ellipse?;
    if e.err > 0.03 * diag {
        return None;
    }
    let (rx, ry) = (e.rx.max(e.ry), e.rx.min(e.ry));
    let rot = if e.rx >= e.ry { e.rot } else { e.rot + 90.0 };
    if (rx - ry) / rx < 0.1 {
        let r = (rx + ry) / 2.0;
        return Some(fit(json!({
            "type": "circle", "cx": r2(e.c.0), "cy": r2(e.c.1), "rx": r2(r), "ry": r2(r), "rot": 0,
        })));
    }
    let mut rot = ((rot + 90.0).rem_euclid(180.0)) - 90.0;
    if rot.abs() < 5.0 {
        rot = 0.0;
    }
    Some(fit(json!({
        "type": "ellipse", "cx": r2(e.c.0), "cy": r2(e.c.1), "rx": r2(rx), "ry": r2(ry),
        "rot": r2(rot),
    })))
}

fn arc_fit(pts: &[P]) -> Option<ShapeFit> {
    let (c, r) = fit_circle(pts)?;
    if !r.is_finite() || r < MIN_SIZE / 2.0 {
        return None;
    }
    let err = pts.iter().map(|p| (dist(*p, c) - r).abs()).sum::<f64>() / pts.len() as f64;
    if err > 0.04 * r {
        return None;
    }
    let angle = |p: P| (p.1 - c.1).atan2(p.0 - c.0);
    let mut sweep = 0.0;
    for w in pts.windows(2) {
        let mut d = angle(w[1]) - angle(w[0]);
        while d > std::f64::consts::PI {
            d -= std::f64::consts::TAU;
        }
        while d < -std::f64::consts::PI {
            d += std::f64::consts::TAU;
        }
        sweep += d;
    }
    let deg = sweep.to_degrees();
    if !(30.0..=330.0).contains(&deg.abs()) {
        return None;
    }
    Some(fit(json!({
        "type": "arc", "cx": r2(c.0), "cy": r2(c.1), "r": r2(r),
        "start": r2(angle(pts[0]).to_degrees()), "sweep": r2(deg),
    })))
}

/// A line drawn and then hooked back at its end: an arrow in one stroke.
fn arrow_fit(pts: &[P]) -> Option<ShapeFit> {
    let start = pts[0];
    let tip = pts
        .iter()
        .enumerate()
        .max_by(|a, b| dist(*a.1, start).total_cmp(&dist(*b.1, start)))
        .map(|(i, _)| i)?;
    if tip < 8 || tip + 4 >= pts.len() {
        return None;
    }
    let shaft = &pts[..=tip];
    if !is_straight(shaft) {
        return None;
    }
    let shaft_len = path_length(shaft);
    let head = &pts[tip..];
    let head_len = path_length(head);
    if head_len < 0.08 * shaft_len || head_len > 0.6 * shaft_len {
        return None;
    }
    let reach = head.iter().map(|p| dist(*p, pts[tip])).fold(0.0, f64::max);
    if reach > 0.35 * shaft_len {
        return None;
    }
    // The hook must point back towards the start.
    let back = head
        .iter()
        .map(|p| dist(*p, start))
        .fold(f64::MAX, f64::min);
    if back > dist(pts[tip], start) - 0.05 * shaft_len {
        return None;
    }
    Some(line_fit(&[start, pts[tip]], "arrow"))
}

/// A smooth open curve with no sharp corners: the line just gets smoother.
fn curve_fit(pts: &[P], diag: f64) -> Option<ShapeFit> {
    let t = turns(pts);
    if t.iter().any(|a| a.abs() > 50f64.to_radians()) {
        return None;
    }
    let total: f64 = t.iter().map(|a| a.abs()).sum();
    if total.to_degrees() > 240.0 {
        return None;
    }
    let idx = simplify(pts, 0.02 * diag);
    let ctrl: Vec<P> = idx.iter().map(|&i| (r2(pts[i].0), r2(pts[i].1))).collect();
    if ctrl.len() < 3 {
        return None;
    }
    Some(fit(
        json!({ "type": "curve", "points": points_value(&ctrl) }),
    ))
}

/// Recognizes a shape in a stroke. `always` is the "Always shapes" mode
/// of the shape tool, where a stroke that is no clean shape still becomes
/// a smooth curve; with a hold gesture an unclear stroke stays as drawn.
pub fn recognize(style: &StrokeStyle, points: &[InkPoint], always: bool) -> Option<ShapeFit> {
    let mut raw: Vec<P> = points.iter().map(|p| (p.x_pt(), p.y_pt())).collect();
    raw.dedup();
    if raw.len() < 2 {
        return None;
    }
    let b = bbox(&raw);
    let diag = (b[2] - b[0]).hypot(b[3] - b[1]);
    if diag < MIN_SIZE {
        return None;
    }
    let pts = resample(&raw, SAMPLES);
    let len = path_length(&pts);
    if is_straight(&pts) {
        return Some(line_fit(&pts, "line"));
    }
    if matches!(style.tool, Tool::Highlighter) {
        return None;
    }
    if let Some(a) = arrow_fit(&pts) {
        return Some(a);
    }
    let gap = dist(pts[0], pts[pts.len() - 1]);
    if gap < 0.15 * len {
        let mut ring = pts.clone();
        ring.pop();
        let ring = resample(
            &ring
                .iter()
                .chain(std::iter::once(&pts[0]))
                .copied()
                .collect::<Vec<_>>(),
            SAMPLES + 1,
        );
        let ring = &ring[..SAMPLES];
        let wrapped: Vec<P> = ring.iter().chain(&ring[..2]).copied().collect();
        let total_turn: f64 = turns(&wrapped).iter().sum::<f64>().abs().to_degrees();
        if total_turn > 250.0 {
            if let Some((heart, err)) = heart_fit(ring)
                && err < HEART_ERROR
            {
                return Some(heart);
            }
            if let Some(f) = closed_fit(ring, diag) {
                return Some(f);
            }
        }
    }
    if let Some(a) = arc_fit(&pts) {
        return Some(a);
    }
    if let Some(p) = polyline_fit(&pts, diag) {
        return Some(p);
    }
    if always {
        return curve_fit(&pts, diag);
    }
    None
}

#[cfg(test)]
pub(crate) mod tests {
    use super::*;
    use crate::ink::Color;

    /// A small deterministic random generator for the fixtures.
    pub(crate) struct Rng(u64);

    impl Rng {
        pub(crate) fn new(seed: u64) -> Self {
            Rng(seed
                .wrapping_mul(6364136223846793005)
                .wrapping_add(1442695040888963407))
        }

        pub(crate) fn next(&mut self) -> f64 {
            self.0 = self
                .0
                .wrapping_mul(6364136223846793005)
                .wrapping_add(1442695040888963407);
            ((self.0 >> 11) as f64) / ((1u64 << 53) as f64)
        }

        pub(crate) fn range(&mut self, a: f64, b: f64) -> f64 {
            a + (b - a) * self.next()
        }
    }

    pub(crate) fn ink(pts: &[P]) -> Vec<InkPoint> {
        pts.iter()
            .enumerate()
            .map(|(i, p)| InkPoint::new(p.0, p.1, i as u32 * 8))
            .collect()
    }

    fn pen() -> StrokeStyle {
        StrokeStyle::for_pen(Tool::Ballpoint, Color::rgba(0, 0, 0, 255), 1.0)
    }

    /// Hand-like noise: a slow wobble plus jitter, and a little overshoot
    /// or gap where a closed shape ends.
    fn wobble(pts: &[P], rng: &mut Rng, amount: f64) -> Vec<P> {
        let phase = rng.range(0.0, 6.0);
        let freq = rng.range(1.5, 3.5);
        let n = pts.len() as f64;
        pts.iter()
            .enumerate()
            .map(|(i, p)| {
                let t = i as f64 / n;
                let w = amount * (phase + freq * std::f64::consts::TAU * t).sin();
                (
                    p.0 + w + rng.range(-amount, amount) * 0.4,
                    p.1 - w * 0.7 + rng.range(-amount, amount) * 0.4,
                )
            })
            .collect()
    }

    fn polyline(corners: &[P], per_edge: usize, closed: bool) -> Vec<P> {
        let k = corners.len();
        let edges = if closed { k } else { k - 1 };
        let mut out = Vec::new();
        for i in 0..edges {
            let (a, b) = (corners[i], corners[(i + 1) % k]);
            for s in 0..per_edge {
                let t = s as f64 / per_edge as f64;
                out.push((a.0 + (b.0 - a.0) * t, a.1 + (b.1 - a.1) * t));
            }
        }
        out.push(if closed { corners[0] } else { corners[k - 1] });
        out
    }

    fn rotate(pts: &[P], c: P, deg: f64) -> Vec<P> {
        let (s, co) = deg.to_radians().sin_cos();
        pts.iter()
            .map(|p| {
                let (dx, dy) = (p.0 - c.0, p.1 - c.1);
                (c.0 + dx * co - dy * s, c.1 + dx * s + dy * co)
            })
            .collect()
    }

    /// 300 synthetic hand-drawn shapes with the kind each must become: the
    /// 200 of PEN-18 and 100 of PEN-33.
    pub(crate) fn shape_fixtures() -> Vec<(&'static str, Vec<P>)> {
        let mut rng = Rng::new(7);
        let mut out = Vec::new();
        for i in 0..200 {
            let size = rng.range(40.0, 220.0);
            let c = (rng.range(150.0, 400.0), rng.range(150.0, 600.0));
            let noise = size * rng.range(0.004, 0.012);
            let (kind, pts): (&str, Vec<P>) = match i % 8 {
                0 => {
                    let a = rng.range(0.0, 360.0f64).to_radians();
                    let p0 = (c.0 - size / 2.0 * a.cos(), c.1 - size / 2.0 * a.sin());
                    let p1 = (c.0 + size / 2.0 * a.cos(), c.1 + size / 2.0 * a.sin());
                    ("line", polyline(&[p0, p1], 40, false))
                }
                1 => {
                    let n = 80;
                    let start = rng.range(0.0, std::f64::consts::TAU);
                    let over = rng.range(-0.08, 0.15);
                    let pts = (0..=n)
                        .map(|k| {
                            let a = start + (std::f64::consts::TAU + over) * k as f64 / n as f64;
                            (c.0 + size / 2.0 * a.cos(), c.1 + size / 2.0 * a.sin())
                        })
                        .collect();
                    ("circle", pts)
                }
                2 => {
                    let n = 80;
                    let rot = rng.range(0.0, 180.0f64).to_radians();
                    let (rx, ry) = (size / 2.0, size / 2.0 * rng.range(0.35, 0.7));
                    let pts = (0..=n)
                        .map(|k| {
                            let a = std::f64::consts::TAU * k as f64 / n as f64;
                            let (u, v) = (rx * a.cos(), ry * a.sin());
                            (
                                c.0 + u * rot.cos() - v * rot.sin(),
                                c.1 + u * rot.sin() + v * rot.cos(),
                            )
                        })
                        .collect();
                    ("ellipse", pts)
                }
                3 => {
                    let (w, h) = (size, size * rng.range(0.4, 0.75));
                    let corners = [
                        (c.0 - w / 2.0, c.1 - h / 2.0),
                        (c.0 + w / 2.0, c.1 - h / 2.0),
                        (c.0 + w / 2.0, c.1 + h / 2.0),
                        (c.0 - w / 2.0, c.1 + h / 2.0),
                    ];
                    let rot = rng.range(-3.0, 3.0);
                    ("rectangle", rotate(&polyline(&corners, 20, true), c, rot))
                }
                4 => {
                    let s = size / 2.0;
                    let corners = [
                        (c.0 - s, c.1 - s),
                        (c.0 + s, c.1 - s),
                        (c.0 + s, c.1 + s),
                        (c.0 - s, c.1 + s),
                    ];
                    ("square", polyline(&corners, 20, true))
                }
                5 => {
                    let s = size / 2.0;
                    let corners = [
                        (c.0, c.1 - s),
                        (c.0 + s * 0.9, c.1 + s * 0.6),
                        (c.0 - s * 0.9, c.1 + s * 0.6),
                    ];
                    ("polygon", polyline(&corners, 25, true))
                }
                6 => {
                    let a = rng.range(0.0, 360.0f64).to_radians();
                    let p0 = (c.0 - size / 2.0 * a.cos(), c.1 - size / 2.0 * a.sin());
                    let tip = (c.0 + size / 2.0 * a.cos(), c.1 + size / 2.0 * a.sin());
                    let hl = size * 0.18;
                    let h1 = (tip.0 - hl * (a + 0.5).cos(), tip.1 - hl * (a + 0.5).sin());
                    let mut pts = polyline(&[p0, tip], 40, false);
                    pts.extend(polyline(&[tip, h1], 8, false).into_iter().skip(1));
                    ("arrow", pts)
                }
                _ => {
                    let r = size / 2.0;
                    let start = rng.range(0.0, std::f64::consts::TAU);
                    let sweep = rng.range(1.2, 3.6);
                    let pts = (0..=60)
                        .map(|k| {
                            let a = start + sweep * f64::from(k) / 60.0;
                            (c.0 + r * a.cos(), c.1 + r * a.sin())
                        })
                        .collect();
                    ("arc", pts)
                }
            };
            out.push((kind, wobble(&pts, &mut rng, noise)));
        }
        // PEN-33: 100 more, with polylines, hearts and trapezoids.
        for i in 0..100 {
            let size = rng.range(60.0, 220.0);
            let c = (rng.range(150.0, 400.0), rng.range(150.0, 600.0));
            let noise = size * rng.range(0.004, 0.010);
            let (kind, pts): (&str, Vec<P>) = match i % 3 {
                0 => {
                    // Three or four segments, each turning 40° to 140°.
                    let segs = 3 + (i / 3) % 2;
                    let mut dir = rng.range(0.0, std::f64::consts::TAU);
                    let mut p = (c.0 - size / 2.0, c.1);
                    let mut corners = vec![p];
                    // Turning left and right in turn, like a graph or a
                    // zigzag, so it doesn't come back to where it started.
                    let side = if rng.next() < 0.5 { 1.0 } else { -1.0 };
                    for k in 0..segs {
                        let l = size * rng.range(0.45, 0.8);
                        p = (p.0 + l * dir.cos(), p.1 + l * dir.sin());
                        corners.push(p);
                        let turn = rng.range(40.0, 140.0f64).to_radians();
                        dir += if k % 2 == 0 {
                            side * turn
                        } else {
                            -side * turn
                        };
                    }
                    ("polyline", polyline(&corners, 18, false))
                }
                1 => {
                    let (w, h) = (size, size * rng.range(0.85, 1.05));
                    let over = rng.range(-0.02, 0.06);
                    let n = 90;
                    let pts = (0..=n)
                        .map(|k| {
                            let t = (std::f64::consts::TAU + over) * f64::from(k) / f64::from(n);
                            let hx = 16.0 * t.sin().powi(3);
                            let hy = 13.0 * t.cos()
                                - 5.0 * (2.0 * t).cos()
                                - 2.0 * (3.0 * t).cos()
                                - (4.0 * t).cos();
                            (c.0 + hx / 32.0 * w, c.1 - (hy + 2.5) / 29.0 * h)
                        })
                        .collect();
                    ("heart", pts)
                }
                _ => {
                    let (w, h) = (size, size * rng.range(0.4, 0.7));
                    let inset = w * rng.range(0.15, 0.3);
                    let corners = [
                        (c.0 - w / 2.0, c.1 + h / 2.0),
                        (c.0 + w / 2.0, c.1 + h / 2.0),
                        (c.0 + w / 2.0 - inset, c.1 - h / 2.0),
                        (c.0 - w / 2.0 + inset, c.1 - h / 2.0),
                    ];
                    let rot = rng.range(-3.0, 3.0);
                    ("trapezoid", rotate(&polyline(&corners, 20, true), c, rot))
                }
            };
            out.push((kind, wobble(&pts, &mut rng, noise)));
        }
        out
    }

    /// 300 synthetic handwritten words: cursive Latin (Dutch and English
    /// letter shapes) and Arabic (right to left, teeth, bowls and dots
    /// joined in one stroke).
    pub(crate) fn word_fixtures() -> Vec<Vec<P>> {
        let mut rng = Rng::new(11);
        let mut out = Vec::new();
        for i in 0..300 {
            let x_height = rng.range(6.0, 10.0);
            let letters = 3 + (rng.next() * 6.0) as usize;
            let mut pts: Vec<P> = Vec::new();
            let arabic = i % 3 == 2;
            let dir = if arabic { -1.0 } else { 1.0 };
            let mut x = 200.0;
            let base = rng.range(100.0, 700.0);
            for _ in 0..letters {
                let w = x_height * rng.range(0.7, 1.2);
                let kind = (rng.next() * 6.0) as usize;
                let steps = 14;
                for s in 0..=steps {
                    let t = f64::from(s) / f64::from(steps);
                    let (dx, dy) = match (arabic, kind) {
                        // Latin: arch (n, m), cup (u), loop (l, e), o, i, tall loop.
                        (false, 0) => (t, -(std::f64::consts::PI * t).sin()),
                        (false, 1) => (t, -1.0 + (std::f64::consts::PI * t).sin()),
                        (false, 2) => {
                            let a = std::f64::consts::TAU * t;
                            (t + 0.35 * a.sin(), -0.5 + 0.5 * a.cos() - 0.5 * t)
                        }
                        (false, 3) => {
                            let a = std::f64::consts::TAU * t + 1.2;
                            (0.5 + 0.45 * a.cos() + 0.5 * t, -0.5 - 0.5 * a.sin())
                        }
                        (false, 4) => (t, if t < 0.5 { -2.0 * t } else { -2.0 * (1.0 - t) }),
                        (false, _) => {
                            let a = std::f64::consts::TAU * t;
                            (t + 0.3 * a.sin(), -1.2 + 1.2 * a.cos() - 0.2)
                        }
                        // Arabic: teeth, bowls below the line, loops.
                        (true, 0 | 1) => (t, if t < 0.5 { -1.6 * t } else { -1.6 * (1.0 - t) }),
                        (true, 2) => (t, 0.6 * (std::f64::consts::PI * t).sin()),
                        (true, 3) => {
                            let a = std::f64::consts::TAU * t;
                            (t + 0.3 * a.sin(), -0.4 + 0.4 * a.cos())
                        }
                        (true, 4) => (t, -2.2 * (std::f64::consts::PI * t).sin().powi(4)),
                        (true, _) => (t, 0.2 * (std::f64::consts::TAU * t).sin()),
                    };
                    pts.push((
                        x + dir * dx * w + rng.range(-0.3, 0.3),
                        base + dy * x_height + rng.range(-0.3, 0.3),
                    ));
                }
                x += dir * w;
            }
            out.push(pts);
        }
        out
    }

    fn kind_matches(expected: &str, got: &ShapeFit) -> bool {
        match expected {
            "polygon" => got.kind == "polygon",
            "circle" => got.kind == "circle",
            "ellipse" => got.kind == "ellipse" || got.kind == "circle",
            "rectangle" => got.kind == "rectangle" || got.kind == "square",
            other => got.kind == other,
        }
    }

    #[test]
    fn recognizes_shapes_and_leaves_words() {
        let shapes = shape_fixtures();
        assert_eq!(shapes.len(), 300);
        let mut ok = 0;
        let mut misses = Vec::new();
        for (kind, pts) in &shapes {
            match recognize(&pen(), &ink(pts), false) {
                Some(f) if kind_matches(kind, &f) => ok += 1,
                other => misses.push((*kind, other.map(|f| f.kind))),
            }
        }
        // PEN-33 "Done when": 90 % of the 300.
        assert!(ok >= 270, "{ok} of 300 recognized; misses: {misses:?}");
        let words = word_fixtures();
        assert_eq!(words.len(), 300);
        for (i, w) in words.iter().enumerate() {
            let got = recognize(&pen(), &ink(w), false);
            assert!(got.is_none(), "word {i} became {:?}", got.map(|f| f.kind));
        }
    }

    /// Hold to shape (#196): each of the five shapes is recognized on its
    /// own, not only on average.
    #[test]
    fn each_of_the_five_shapes_is_recognized() {
        let shapes = shape_fixtures();
        for (kind, name) in [
            ("line", "straight line"),
            ("ellipse", "circle or ellipse"),
            ("rectangle", "rectangle"),
            ("polygon", "triangle"),
            ("arrow", "arrow"),
        ] {
            let tries: Vec<&Vec<P>> = shapes
                .iter()
                .filter(|(k, _)| {
                    *k == kind
                        || (kind == "ellipse" && *k == "circle")
                        || (kind == "rectangle" && *k == "square")
                })
                .map(|(_, pts)| pts)
                .collect();
            assert!(!tries.is_empty(), "{name}");
            let ok = tries
                .iter()
                .filter(|pts| {
                    recognize(&pen(), &ink(pts), false).is_some_and(|f| kind_matches(kind, &f))
                })
                .count();
            assert!(
                ok * 10 >= tries.len() * 8,
                "{name}: {ok} of {} recognized",
                tries.len()
            );
        }
    }

    /// PEN-33 step 2: arcs, polylines, hearts and trapezoids are each
    /// recognized on their own, at least 9 times in 10.
    #[test]
    fn arcs_polylines_hearts_and_trapezoids_are_recognized() {
        let shapes = shape_fixtures();
        for kind in ["arc", "polyline", "heart", "trapezoid"] {
            let tries: Vec<&Vec<P>> = shapes
                .iter()
                .filter(|(k, _)| *k == kind)
                .map(|(_, pts)| pts)
                .collect();
            let got: Vec<Option<String>> = tries
                .iter()
                .map(|pts| recognize(&pen(), &ink(pts), false).map(|f| f.kind))
                .collect();
            let ok = got.iter().filter(|g| g.as_deref() == Some(kind)).count();
            assert!(
                ok * 10 >= tries.len() * 9,
                "{kind}: {ok} of {} recognized: {got:?}",
                tries.len()
            );
        }
    }

    #[test]
    fn a_zigzag_of_handwriting_is_no_polyline() {
        // "www" and Arabic teeth: straight strokes, but each far shorter
        // than a drawn segment.
        let teeth: Vec<P> = (0..12)
            .map(|i| {
                (
                    100.0 + 5.0 * f64::from(i),
                    if i % 2 == 0 { 200.0 } else { 190.0 },
                )
            })
            .collect();
        let pts = polyline(&teeth, 6, false);
        assert!(recognize(&pen(), &ink(&pts), false).is_none());
    }

    #[test]
    fn a_trapezoid_keeps_its_top_and_lies_on_its_base() {
        let corners = [
            (100.0, 300.0),
            (300.0, 300.0),
            (250.0, 200.0),
            (150.0, 200.0),
        ];
        let f = recognize(&pen(), &ink(&polyline(&corners, 20, true)), false).unwrap();
        assert_eq!(f.kind, "trapezoid", "{}", f.params);
        let m = f.params_map().unwrap();
        assert_eq!(m["rot"].as_f64(), Some(0.0));
        let inset = m["inset"].as_f64().unwrap();
        assert!((inset - 0.25).abs() < 0.015, "inset {inset}");
        let (w, h) = (m["w"].as_f64().unwrap(), m["h"].as_f64().unwrap());
        assert!(
            (w - 200.0).abs() < 2.5 && (h - 100.0).abs() < 2.5,
            "{w} x {h}"
        );
        // Upside down (the long side on top): turned half a turn.
        let flipped: Vec<P> = corners.iter().map(|p| (p.0, 500.0 - p.1)).collect();
        let f = recognize(&pen(), &ink(&polyline(&flipped, 20, true)), false).unwrap();
        assert_eq!(f.kind, "trapezoid");
        assert_eq!(f.params_map().unwrap()["rot"].as_f64(), Some(180.0));
    }

    #[test]
    fn same_points_same_shape() {
        let shapes = shape_fixtures();
        for (_, pts) in shapes.iter().take(40) {
            let a = recognize(&pen(), &ink(pts), true);
            let b = recognize(&pen(), &ink(pts), true);
            assert_eq!(a, b);
        }
    }

    #[test]
    fn small_strokes_and_highlighter() {
        let tiny = [(0.0, 0.0), (5.0, 5.0), (10.0, 0.0)];
        assert!(recognize(&pen(), &ink(&tiny), true).is_none());
        let hl = StrokeStyle::for_pen(Tool::Highlighter, Color::rgba(255, 225, 77, 255), 14.0);
        let circle: Vec<P> = (0..=60)
            .map(|k| {
                let a = std::f64::consts::TAU * f64::from(k) / 60.0;
                (100.0 + 50.0 * a.cos(), 100.0 + 50.0 * a.sin())
            })
            .collect();
        assert!(recognize(&hl, &ink(&circle), false).is_none());
        assert_eq!(
            recognize(&pen(), &ink(&circle), false).unwrap().kind,
            "circle"
        );
        let line = [(0.0, 0.0), (50.0, 1.0), (100.0, 2.0)];
        let f = recognize(&hl, &ink(&line), false).unwrap();
        assert_eq!(f.kind, "line");
        // Within 5° of horizontal: snapped flat.
        assert!(f.params.contains("[100.02,0]"), "{}", f.params);
    }
}
