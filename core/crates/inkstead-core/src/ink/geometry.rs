// SPDX-License-Identifier: GPL-3.0-or-later

//! Stroke geometry: the filled outline of a stroke, and the hit tests used
//! by the erasers and the lasso.
//!
//! The outline is computed here, not on the platforms, so a page looks the
//! same on every device. It depends only on the stored integer points and
//! the stroke style, never on the viewing device. Platforms fill the
//! returned polygon with the nonzero winding rule.
//!
//! Formula 1 (`brush.formula`):
//!
//! 1. Consecutive points at the same position are merged.
//! 2. Pressure spikes are damped with a three-point median. A stroke without
//!    pressure gets a pressure simulated from speed (slow is slightly
//!    thicker).
//! 3. Positions are smoothed with an exponential filter whose strength comes
//!    from `brush.smoothing` (0 to 100). The last raw point is kept, so the
//!    stroke always ends exactly at the pen tip.
//! 4. Each point gets a radius from the pen (PEN-07): ballpoint 85 to 115 %
//!    of the base width, fountain 40 to 160 % with up to 15 % thinning when
//!    fast, a nib that narrows when the line runs along the pen's lean and
//!    tapered ends, pencil 70 to 110 % widening up to 4x when tilted below
//!    30 degrees altitude, highlighter constant.
//! 5. The two sides are offset by the radius, with round joins on the outer
//!    side of sharp turns and round caps (flat caps for the highlighter).
//!    Points on the inner side of a tight turn that would run backwards are
//!    dropped, so the polygon does not fold over itself into a hole.
//!
//! The outline is computed from the untransformed points and then mapped
//! through the stroke's transform, so a lasso scale also scales the width.

use super::{InkPoint, StrokeStyle, Tool};

/// The formula this module implements. New strokes are stored with it.
pub const FORMULA: u32 = 1;

type P = (f64, f64);

/// Affine transform `[a, b, c, d, e, f]`: `x' = a*x + c*y + e`,
/// `y' = b*x + d*y + f`, the layout of the `.inkj` `transform` field.
pub type Transform = [f64; 6];

pub const IDENTITY: Transform = [1.0, 0.0, 0.0, 1.0, 0.0, 0.0];

/// Applies `m` to a point.
pub fn apply(m: &Transform, (x, y): P) -> P {
    (m[0] * x + m[2] * y + m[4], m[1] * x + m[3] * y + m[5])
}

/// The transform that applies `first`, then `then`.
pub fn compose(then: &Transform, first: &Transform) -> Transform {
    let [a2, b2, c2, d2, e2, f2] = *then;
    let [a1, b1, c1, d1, e1, f1] = *first;
    [
        a2 * a1 + c2 * b1,
        b2 * a1 + d2 * b1,
        a2 * c1 + c2 * d1,
        b2 * c1 + d2 * d1,
        a2 * e1 + c2 * f1 + e2,
        b2 * e1 + d2 * f1 + f2,
    ]
}

/// How strongly a transform scales lengths on average (the square root of
/// the absolute determinant).
pub fn scale_of(m: &Transform) -> f64 {
    (m[0] * m[3] - m[1] * m[2]).abs().sqrt()
}

/// Opacity of a tool on top of the color's alpha and the stroke's own
/// `opacity`: highlighter 0.35, pencil 0.9, everything else 1.
pub fn tool_opacity(tool: &Tool) -> f64 {
    match tool {
        Tool::Highlighter => 0.35,
        Tool::Pencil => 0.9,
        Tool::SoftPaint => 0.6,
        _ => 1.0,
    }
}

/// Default smoothing per pen (PEN-07).
pub fn default_smoothing(tool: &Tool) -> u32 {
    match tool {
        Tool::Ballpoint => 25,
        Tool::Fountain => 30,
        Tool::Pencil => 15,
        Tool::Highlighter => 40,
        Tool::Calligraphy => 20,
        Tool::SoftPaint => 40,
        Tool::Brush => 20,
        Tool::Tape => 0,
        Tool::Other(_) => 25,
    }
}

/// The largest factor a pen applies to its base width. Used to grow
/// bounding boxes before precise tests.
pub fn max_width_factor(tool: &Tool) -> f64 {
    match tool {
        Tool::Fountain => 1.6,
        Tool::Pencil => 4.4,
        Tool::Highlighter | Tool::Tape => 1.0,
        Tool::Calligraphy => 1.1,
        Tool::SoftPaint => 1.3,
        Tool::Brush => 1.8,
        _ => 1.15,
    }
}

/// True for pens drawn with flat ends (no round caps): highlighter and
/// tape.
pub fn flat_ends(tool: &Tool) -> bool {
    matches!(tool, Tool::Highlighter | Tool::Tape)
}

#[derive(Clone, Copy)]
struct Sample {
    x: f64,
    y: f64,
    pressure: Option<f64>,
    altitude: Option<f64>,
    azimuth: Option<f64>,
    roll: Option<f64>,
    t: f64,
}

/// Speed (pt per ms) above which a pen counts as fast.
const FAST: f64 = 0.8;

fn samples(points: &[InkPoint]) -> Vec<Sample> {
    let mut out: Vec<Sample> = Vec::with_capacity(points.len());
    let mut last: Option<(i32, i32)> = None;
    for p in points {
        if last == Some((p.x, p.y)) {
            // Same position: keep the newest pressure and angles.
            if let Some(s) = out.last_mut() {
                s.pressure = p.pressure_fraction().or(s.pressure);
                s.altitude = p.altitude_degrees().or(s.altitude);
                s.azimuth = p.azimuth_degrees().or(s.azimuth);
                s.roll = p.roll_degrees().or(s.roll);
            }
            continue;
        }
        last = Some((p.x, p.y));
        out.push(Sample {
            x: p.x_pt(),
            y: p.y_pt(),
            pressure: p.pressure_fraction(),
            altitude: p.altitude_degrees(),
            azimuth: p.azimuth_degrees(),
            roll: p.roll_degrees(),
            t: f64::from(p.t),
        });
    }
    out
}

fn median3(a: f64, b: f64, c: f64) -> f64 {
    a.max(b).min(a.min(b).max(c))
}

/// Pressure per sample in 0..=1, damped or simulated.
fn pressures(s: &[Sample]) -> Vec<f64> {
    let known = s.iter().any(|p| p.pressure.is_some());
    if known {
        let raw: Vec<f64> = s.iter().map(|p| p.pressure.unwrap_or(0.5)).collect();
        (0..raw.len())
            .map(|i| {
                if i == 0 || i + 1 == raw.len() {
                    raw[i]
                } else {
                    median3(raw[i - 1], raw[i], raw[i + 1])
                }
            })
            .collect()
    } else {
        let mut out = Vec::with_capacity(s.len());
        let mut speed = 0.0;
        for i in 0..s.len() {
            if i > 0 {
                let dt = s[i].t - s[i - 1].t;
                if dt > 0.0 {
                    let v = dist((s[i].x, s[i].y), (s[i - 1].x, s[i - 1].y)) / dt;
                    speed += 0.3 * (v - speed);
                }
            }
            out.push(0.62 - 0.24 * (speed / FAST).min(1.0));
        }
        out
    }
}

fn speeds(s: &[Sample]) -> Vec<f64> {
    let mut out = Vec::with_capacity(s.len());
    let mut speed = 0.0;
    for i in 0..s.len() {
        if i > 0 {
            let dt = s[i].t - s[i - 1].t;
            if dt > 0.0 {
                let v = dist((s[i].x, s[i].y), (s[i - 1].x, s[i - 1].y)) / dt;
                speed += 0.3 * (v - speed);
            }
        }
        out.push(speed);
    }
    out
}

fn dist(a: P, b: P) -> f64 {
    (a.0 - b.0).hypot(a.1 - b.1)
}

fn smoothstep(x: f64) -> f64 {
    let x = x.clamp(0.0, 1.0);
    x * x * (3.0 - 2.0 * x)
}

/// A centerline point ready for offsetting.
#[derive(Clone, Copy)]
struct Node {
    c: P,
    r: f64,
}

fn nodes(style: &StrokeStyle, points: &[InkPoint]) -> Vec<Node> {
    let s = samples(points);
    if s.is_empty() {
        return Vec::new();
    }
    let pressure = pressures(&s);
    let speed = speeds(&s);
    let base = style.width.max(0.01) / 2.0;
    let tool = &style.tool;

    // Exponential smoothing of positions; the raw last point is kept.
    let alpha = 1.0 - 0.8 * f64::from(style.brush.smoothing.min(100)) / 100.0;
    let mut smoothed: Vec<(P, usize)> = Vec::with_capacity(s.len() + 1);
    let mut cur = (s[0].x, s[0].y);
    smoothed.push((cur, 0));
    for (i, p) in s.iter().enumerate().skip(1) {
        cur = (cur.0 + alpha * (p.x - cur.0), cur.1 + alpha * (p.y - cur.1));
        smoothed.push((cur, i));
    }
    let last = s.len() - 1;
    let raw_last = (s[last].x, s[last].y);
    if dist(cur, raw_last) > 1e-9 {
        smoothed.push((raw_last, last));
    }

    // Drop points too close to the previous one; they only add noise to the
    // direction. The last point always stays.
    let min_step = 0.05;
    let mut kept: Vec<(P, usize)> = Vec::with_capacity(smoothed.len());
    for (k, &(p, i)) in smoothed.iter().enumerate() {
        let is_last = k + 1 == smoothed.len();
        match kept.last() {
            Some(&(q, _)) if dist(p, q) < min_step => {
                if is_last {
                    if kept.len() > 1 {
                        kept.pop();
                    }
                    if kept.last().is_none_or(|&(q, _)| dist(p, q) > 1e-9) {
                        kept.push((p, i));
                    }
                }
            }
            _ => kept.push((p, i)),
        }
    }

    // Arc length, for tapers.
    let mut along = Vec::with_capacity(kept.len());
    let mut total = 0.0;
    for k in 0..kept.len() {
        if k > 0 {
            total += dist(kept[k].0, kept[k - 1].0);
        }
        along.push(total);
    }

    let taper = matches!(tool, Tool::Fountain) && style.brush.taper;
    let start_len = (0.3 * total).min(3.0 * style.width);
    let end_len = (0.2 * total).min(2.0 * style.width);

    let mut out = Vec::with_capacity(kept.len());
    for (k, &(c, i)) in kept.iter().enumerate() {
        let p = pressure[i];
        let factor = match tool {
            Tool::Fountain => {
                let mut f = 0.4 + 1.2 * p;
                f *= 1.0 - 0.15 * (speed[i] / FAST).min(1.0);
                if let (Some(alt), Some(azi)) = (s[i].altitude, s[i].azimuth) {
                    // The nib is narrower when the line runs along the
                    // direction the pen leans.
                    let lean = ((90.0 - alt) / 60.0).clamp(0.0, 1.0);
                    let dir = direction_at(&kept, k);
                    if let Some(dir) = dir {
                        let along_lean = (dir - azi.to_radians()).cos().abs();
                        f *= 1.0 - 0.3 * lean * along_lean;
                    }
                }
                if taper && total > 0.0 {
                    let a = along[k];
                    let ts = if start_len > 0.0 {
                        smoothstep(a / start_len)
                    } else {
                        1.0
                    };
                    let te = if end_len > 0.0 {
                        smoothstep((total - a) / end_len)
                    } else {
                        1.0
                    };
                    f *= 0.3 + 0.7 * ts.min(te);
                }
                f
            }
            Tool::Pencil => {
                let mut f = 0.7 + 0.4 * p;
                if let Some(alt) = s[i].altitude
                    && alt < 30.0
                {
                    f *= 1.0 + 3.0 * (30.0 - alt) / 30.0;
                }
                f
            }
            Tool::Highlighter | Tool::Tape => 1.0,
            Tool::Calligraphy => {
                // A flat nib: thick across the nib, thin along it. Barrel
                // roll (Apple Pencil Pro) turns the nib from where the
                // stroke started.
                let roll = match (s[i].roll, s[0].roll) {
                    (Some(r), Some(r0)) => r - r0,
                    _ => 0.0,
                };
                let nib = (style.brush.nib_angle() + roll).to_radians();
                let thin = 1.0 / style.brush.ratio();
                let across = direction_at(&kept, k).map_or(1.0, |d| (d - nib).sin().abs());
                (thin + (1.0 - thin) * across) * (0.9 + 0.2 * p)
            }
            Tool::SoftPaint => 0.9 + 0.4 * p,
            Tool::Brush => {
                let f = 0.3 + 1.5 * p;
                f * (1.0 - 0.35 * (speed[i] / FAST).min(1.0))
            }
            _ => 0.85 + 0.3 * p,
        };
        out.push(Node {
            c,
            r: (base * factor).max(0.05),
        });
    }
    out
}

/// Direction (radians) of the centerline at node `k`.
fn direction_at(kept: &[(P, usize)], k: usize) -> Option<f64> {
    let a = kept[k.saturating_sub(1)].0;
    let b = kept[(k + 1).min(kept.len() - 1)].0;
    let (dx, dy) = (b.0 - a.0, b.1 - a.1);
    (dx != 0.0 || dy != 0.0).then(|| dy.atan2(dx))
}

/// Angle step for arcs of radius `r`, so the chord stays within 0.02 pt of
/// the circle.
fn arc_step(r: f64) -> f64 {
    let x = (1.0 - 0.02 / r.max(0.03)).clamp(-1.0, 1.0);
    (2.0 * x.acos()).clamp(0.15, 0.8)
}

/// Appends the arc around `c` with radius `r` from angle `from`, turning by
/// `sweep` radians. The start point is included, the end point too.
fn arc(out: &mut Vec<P>, c: P, r: f64, from: f64, sweep: f64) {
    let n = ((sweep.abs() / arc_step(r)).ceil() as usize).max(1);
    for j in 0..=n {
        let a = from + sweep * (j as f64) / (n as f64);
        out.push((c.0 + r * a.cos(), c.1 + r * a.sin()));
    }
}

fn normalize(v: P) -> Option<P> {
    let len = v.0.hypot(v.1);
    (len > 1e-12).then(|| (v.0 / len, v.1 / len))
}

/// Left normal of a direction (rotated a quarter turn counterclockwise in
/// math orientation).
fn left(d: P) -> P {
    (-d.1, d.0)
}

/// Pushes `q` on a side unless it would move against the travel direction
/// `travel` (which happens on the inner side of a turn tighter than the
/// radius).
fn push_forward(side: &mut Vec<P>, q: P, travel: P) {
    if let Some(&last) = side.last()
        && (q.0 - last.0) * travel.0 + (q.1 - last.1) * travel.1 < 0.0
    {
        return;
    }
    side.push(q);
}

/// The outline of a stroke in its own (untransformed) coordinates, as a
/// closed polygon of points in pt.
pub fn outline_local(style: &StrokeStyle, points: &[InkPoint]) -> Vec<(f64, f64)> {
    let nodes = nodes(style, points);
    let flat = flat_ends(&style.tool);
    match nodes.len() {
        0 => Vec::new(),
        1 => dot(nodes[0], flat),
        _ => offset(&nodes, flat),
    }
}

fn dot(n: Node, flat: bool) -> Vec<P> {
    if flat {
        let r = n.r;
        let (x, y) = n.c;
        vec![
            (x - r, y - r),
            (x + r, y - r),
            (x + r, y + r),
            (x - r, y + r),
        ]
    } else {
        let mut out = Vec::new();
        arc(&mut out, n.c, n.r, 0.0, std::f64::consts::TAU);
        out.pop();
        out
    }
}

fn offset(nodes: &[Node], flat: bool) -> Vec<P> {
    use std::f64::consts::PI;
    let n = nodes.len();
    let dirs: Vec<P> = (0..n - 1)
        .map(|i| {
            let (a, b) = (nodes[i].c, nodes[i + 1].c);
            normalize((b.0 - a.0, b.1 - a.1)).unwrap_or((1.0, 0.0))
        })
        .collect();

    let mut lside: Vec<P> = Vec::with_capacity(n + 8);
    let mut rside: Vec<P> = Vec::with_capacity(n + 8);

    let first = nodes[0];
    let nl = left(dirs[0]);
    lside.push((first.c.0 + nl.0 * first.r, first.c.1 + nl.1 * first.r));
    rside.push((first.c.0 - nl.0 * first.r, first.c.1 - nl.1 * first.r));

    for i in 1..n - 1 {
        let Node { c, r } = nodes[i];
        let (din, dout) = (dirs[i - 1], dirs[i]);
        let travel = (c.0 - nodes[i - 1].c.0, c.1 - nodes[i - 1].c.1);
        let cross = din.0 * dout.1 - din.1 * dout.0;
        let dotp = din.0 * dout.0 + din.1 * dout.1;
        let turn = cross.atan2(dotp);
        let (nin, nout) = (left(din), left(dout));
        let bis = normalize((nin.0 + nout.0, nin.1 + nout.1)).unwrap_or(nin);
        if turn.abs() < 0.3 {
            // Gentle bend: one point per side on the bisector, with a miter
            // length so the width stays the same.
            let m = r / (turn / 2.0).cos();
            push_forward(&mut lside, (c.0 + bis.0 * m, c.1 + bis.1 * m), travel);
            push_forward(&mut rside, (c.0 - bis.0 * m, c.1 - bis.1 * m), travel);
        } else if turn > 0.0 {
            // Turning left: the right side is outside and gets a round join.
            push_forward(&mut lside, (c.0 + bis.0 * r, c.1 + bis.1 * r), travel);
            let from = (-nin.1).atan2(-nin.0);
            arc(&mut rside, c, r, from, turn);
        } else {
            let from = nin.1.atan2(nin.0);
            arc(&mut lside, c, r, from, turn);
            push_forward(&mut rside, (c.0 - bis.0 * r, c.1 - bis.1 * r), travel);
        }
    }

    let last = nodes[n - 1];
    let nl = left(dirs[n - 2]);
    let travel = (last.c.0 - nodes[n - 2].c.0, last.c.1 - nodes[n - 2].c.1);
    push_forward(
        &mut lside,
        (last.c.0 + nl.0 * last.r, last.c.1 + nl.1 * last.r),
        travel,
    );
    push_forward(
        &mut rside,
        (last.c.0 - nl.0 * last.r, last.c.1 - nl.1 * last.r),
        travel,
    );

    let mut out = Vec::with_capacity(lside.len() + rside.len() + 32);
    out.extend_from_slice(&lside);
    if !flat {
        // End cap: from the left side around the front to the right side.
        let from = nl.1.atan2(nl.0);
        let mut cap = Vec::new();
        arc(&mut cap, last.c, last.r, from, -PI);
        out.extend_from_slice(&cap[1..cap.len() - 1]);
    }
    out.extend(rside.iter().rev());
    if !flat {
        let nl0 = left(dirs[0]);
        let from = (-nl0.1).atan2(-nl0.0);
        let mut cap = Vec::new();
        arc(&mut cap, first.c, first.r, from, -PI);
        out.extend_from_slice(&cap[1..cap.len() - 1]);
    }
    out
}

/// The outline of a stroke in page coordinates, flattened as
/// `x0, y0, x1, y1, ...` (f32, pt). `transform` is applied after the
/// outline is built.
pub fn outline(
    style: &StrokeStyle,
    points: &[InkPoint],
    transform: Option<&Transform>,
) -> Vec<f32> {
    let local = outline_local(style, points);
    let mut out = Vec::with_capacity(local.len() * 2);
    for p in local {
        let (x, y) = match transform {
            Some(m) => apply(m, p),
            None => p,
        };
        out.push(x as f32);
        out.push(y as f32);
    }
    out
}

/// Bounding box `[min_x, min_y, max_x, max_y]` of a flattened outline.
pub fn bbox_of(flat: &[f32]) -> Option<[f64; 4]> {
    let mut it = flat.chunks_exact(2);
    let first = it.next()?;
    let mut b = [
        f64::from(first[0]),
        f64::from(first[1]),
        f64::from(first[0]),
        f64::from(first[1]),
    ];
    for p in it {
        let (x, y) = (f64::from(p[0]), f64::from(p[1]));
        b[0] = b[0].min(x);
        b[1] = b[1].min(y);
        b[2] = b[2].max(x);
        b[3] = b[3].max(y);
    }
    Some(b)
}

// Hit testing ---------------------------------------------------------------

/// Distance from `p` to the segment `a`-`b`.
pub fn point_segment_distance(p: P, a: P, b: P) -> f64 {
    let (dx, dy) = (b.0 - a.0, b.1 - a.1);
    let len2 = dx * dx + dy * dy;
    if len2 == 0.0 {
        return dist(p, a);
    }
    let t = (((p.0 - a.0) * dx + (p.1 - a.1) * dy) / len2).clamp(0.0, 1.0);
    dist(p, (a.0 + t * dx, a.1 + t * dy))
}

fn segments_intersect(a: P, b: P, c: P, d: P) -> bool {
    let orient = |p: P, q: P, r: P| (q.0 - p.0) * (r.1 - p.1) - (q.1 - p.1) * (r.0 - p.0);
    let (o1, o2) = (orient(a, b, c), orient(a, b, d));
    let (o3, o4) = (orient(c, d, a), orient(c, d, b));
    o1 * o2 < 0.0 && o3 * o4 < 0.0
}

/// Distance between the segments `a`-`b` and `c`-`d`.
pub fn segment_distance(a: P, b: P, c: P, d: P) -> f64 {
    if segments_intersect(a, b, c, d) {
        return 0.0;
    }
    point_segment_distance(a, c, d)
        .min(point_segment_distance(b, c, d))
        .min(point_segment_distance(c, a, b))
        .min(point_segment_distance(d, a, b))
}

/// Distance from `p` to a polyline (a single point counts as a polyline).
pub fn polyline_distance(p: P, line: &[P]) -> f64 {
    match line.len() {
        0 => f64::INFINITY,
        1 => dist(p, line[0]),
        _ => line
            .windows(2)
            .map(|w| point_segment_distance(p, w[0], w[1]))
            .fold(f64::INFINITY, f64::min),
    }
}

/// Smallest distance between two polylines.
pub fn polylines_distance(a: &[P], b: &[P]) -> f64 {
    if a.len() < 2 {
        return a
            .first()
            .map_or(f64::INFINITY, |&p| polyline_distance(p, b));
    }
    if b.len() < 2 {
        return b
            .first()
            .map_or(f64::INFINITY, |&p| polyline_distance(p, a));
    }
    let mut best = f64::INFINITY;
    for s in a.windows(2) {
        for t in b.windows(2) {
            best = best.min(segment_distance(s[0], s[1], t[0], t[1]));
            if best == 0.0 {
                return 0.0;
            }
        }
    }
    best
}

/// Even-odd point in polygon test.
pub fn point_in_polygon(p: P, poly: &[P]) -> bool {
    let mut inside = false;
    let n = poly.len();
    if n < 3 {
        return false;
    }
    let mut j = n - 1;
    for i in 0..n {
        let (a, b) = (poly[i], poly[j]);
        if (a.1 > p.1) != (b.1 > p.1) {
            let x = a.0 + (p.1 - a.1) * (b.0 - a.0) / (b.1 - a.1);
            if p.0 < x {
                inside = !inside;
            }
        }
        j = i;
    }
    inside
}

/// The interval of `t` in 0..=1 where the point `a + t (b - a)` is closer
/// than `radius` to the segment (or point) `c`-`d`, if any. The distance is
/// convex along the segment, so the set is one interval.
pub fn segment_cut(a: P, b: P, c: P, d: P, radius: f64) -> Option<(f64, f64)> {
    let f = |t: f64| point_segment_distance((a.0 + t * (b.0 - a.0), a.1 + t * (b.1 - a.1)), c, d);
    // Minimum by ternary search (f is convex).
    let (mut lo, mut hi) = (0.0, 1.0);
    for _ in 0..40 {
        let m1 = lo + (hi - lo) / 3.0;
        let m2 = hi - (hi - lo) / 3.0;
        if f(m1) <= f(m2) {
            hi = m2;
        } else {
            lo = m1;
        }
    }
    let tmin = (lo + hi) / 2.0;
    if f(tmin) >= radius {
        return None;
    }
    let crossing = |mut inside: f64, mut outside: f64| {
        for _ in 0..40 {
            let m = (inside + outside) / 2.0;
            if f(m) < radius {
                inside = m;
            } else {
                outside = m;
            }
        }
        (inside + outside) / 2.0
    };
    let t0 = if f(0.0) < radius {
        0.0
    } else {
        crossing(tmin, 0.0)
    };
    let t1 = if f(1.0) < radius {
        1.0
    } else {
        crossing(tmin, 1.0)
    };
    Some((t0, t1))
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::ink::{Brush, Color};

    fn style(tool: Tool, width: f64) -> StrokeStyle {
        let mut s = StrokeStyle::new(tool.clone(), Color::rgba(0, 0, 0, 255), width);
        s.brush = Brush {
            formula: FORMULA,
            smoothing: default_smoothing(&tool),
            taper: matches!(tool, Tool::Fountain),
            extra: Default::default(),
        };
        s
    }

    fn line(n: usize) -> Vec<InkPoint> {
        (0..n)
            .map(|i| {
                InkPoint::new(
                    10.0 + i as f64 * 0.5,
                    20.0 + (i as f64 * 0.05).sin() * 10.0,
                    i as u32 * 4,
                )
                .with_pressure(0.5)
                .with_altitude(60.0)
                .with_azimuth(45.0)
            })
            .collect()
    }

    fn area(poly: &[P]) -> f64 {
        let n = poly.len();
        (0..n)
            .map(|i| {
                let (a, b) = (poly[i], poly[(i + 1) % n]);
                a.0 * b.1 - b.0 * a.1
            })
            .sum::<f64>()
            / 2.0
    }

    #[test]
    fn straight_ballpoint_has_the_base_width() {
        let pts: Vec<InkPoint> = (0..=100)
            .map(|i| InkPoint::new(f64::from(i), 50.0, i as u32 * 4).with_pressure(0.5))
            .collect();
        let s = style(Tool::Ballpoint, 2.0);
        let poly = outline_local(&s, &pts);
        let ys: Vec<f64> = poly.iter().map(|p| p.1).collect();
        let (min, max) = ys
            .iter()
            .fold((f64::MAX, f64::MIN), |(a, b), &y| (a.min(y), b.max(y)));
        assert!((max - min - 2.0).abs() < 0.01, "width {}", max - min);
        // Area of a 100 x 2 capsule.
        let expected = 100.0 * 2.0 + std::f64::consts::PI;
        assert!((area(&poly).abs() - expected).abs() < 1.0);
    }

    #[test]
    fn pressure_changes_width_per_pen() {
        let pts = |p: f64| -> Vec<InkPoint> {
            (0..=40)
                .map(|i| InkPoint::new(f64::from(i), 0.0, i as u32 * 8).with_pressure(p))
                .collect()
        };
        let width = |tool: Tool, p: f64| {
            let poly = outline_local(&style(tool, 2.0), &pts(p));
            // Width in the middle of the line.
            let mid: Vec<f64> = poly
                .iter()
                .filter(|q| (q.0 - 20.0).abs() < 1.0)
                .map(|q| q.1)
                .collect();
            mid.iter().cloned().fold(f64::MIN, f64::max)
                - mid.iter().cloned().fold(f64::MAX, f64::min)
        };
        let (b0, b1) = (width(Tool::Ballpoint, 0.0), width(Tool::Ballpoint, 1.0));
        assert!(
            (b0 - 1.7).abs() < 0.02 && (b1 - 2.3).abs() < 0.02,
            "{b0} {b1}"
        );
        let (f0, f1) = (width(Tool::Fountain, 0.0), width(Tool::Fountain, 1.0));
        assert!(f0 < 0.85 && f1 > 2.5, "{f0} {f1}");
        let (h0, h1) = (width(Tool::Highlighter, 0.0), width(Tool::Highlighter, 1.0));
        assert!((h0 - 2.0).abs() < 0.01 && (h1 - 2.0).abs() < 0.01);
    }

    #[test]
    fn tilted_pencil_is_wider() {
        let pts = |alt: f64| -> Vec<InkPoint> {
            (0..=40)
                .map(|i| {
                    InkPoint::new(f64::from(i), 0.0, i as u32 * 8)
                        .with_pressure(0.5)
                        .with_altitude(alt)
                })
                .collect()
        };
        let a = area(&outline_local(&style(Tool::Pencil, 1.0), &pts(80.0))).abs();
        let b = area(&outline_local(&style(Tool::Pencil, 1.0), &pts(10.0))).abs();
        assert!(b > 2.5 * a, "{a} {b}");
    }

    #[test]
    fn single_points_and_duplicates() {
        let p = InkPoint::new(5.0, 5.0, 0).with_pressure(0.5);
        let poly = outline_local(&style(Tool::Ballpoint, 2.0), &[p, p, p]);
        assert!(poly.len() > 8);
        assert!((area(&poly).abs() - std::f64::consts::PI).abs() < 0.15);
        let square = outline_local(&style(Tool::Highlighter, 4.0), &[p]);
        assert_eq!(square.len(), 4);
        assert!(outline_local(&style(Tool::Ballpoint, 2.0), &[]).is_empty());
    }

    #[test]
    fn no_pressure_is_simulated_from_speed() {
        let slow: Vec<InkPoint> = (0..=40)
            .map(|i| InkPoint::new(f64::from(i) * 0.1, 0.0, i as u32 * 8))
            .collect();
        let fast: Vec<InkPoint> = (0..=40)
            .map(|i| InkPoint::new(f64::from(i) * 4.0, 0.0, i as u32 * 4))
            .collect();
        let w = |pts: &[InkPoint]| {
            let poly = outline_local(&style(Tool::Ballpoint, 2.0), pts);
            let mid = pts[pts.len() / 2].x_pt();
            poly.iter()
                .filter(|q| (q.0 - mid).abs() < 0.05)
                .map(|q| q.1)
                .fold(f64::MIN, f64::max)
        };
        assert!(w(&slow) > w(&fast));
    }

    #[test]
    fn tight_loops_have_no_backwards_inner_side() {
        // A small circle drawn with a wide pen: the inner side would fold.
        let pts: Vec<InkPoint> = (0..=64)
            .map(|i| {
                let a = f64::from(i) / 64.0 * std::f64::consts::TAU;
                InkPoint::new(50.0 + 2.0 * a.cos(), 50.0 + 2.0 * a.sin(), i as u32 * 4)
                    .with_pressure(0.5)
            })
            .collect();
        let s = style(Tool::Highlighter, 10.0);
        let poly = outline_local(&s, &pts);
        // The center is covered (nonzero winding is not zero there).
        let winding = winding_number((50.0, 50.0), &poly);
        assert_ne!(winding, 0);
    }

    fn winding_number(p: P, poly: &[P]) -> i32 {
        let mut w = 0;
        let n = poly.len();
        for i in 0..n {
            let (a, b) = (poly[i], poly[(i + 1) % n]);
            let cross = (b.0 - a.0) * (p.1 - a.1) - (p.0 - a.0) * (b.1 - a.1);
            if a.1 <= p.1 {
                if b.1 > p.1 && cross > 0.0 {
                    w += 1;
                }
            } else if b.1 <= p.1 && cross < 0.0 {
                w -= 1;
            }
        }
        w
    }

    #[test]
    fn same_points_give_the_same_outline() {
        let pts = line(300);
        let s = style(Tool::Fountain, 2.0);
        assert_eq!(outline(&s, &pts, None), outline(&s, &pts, None));
    }

    #[test]
    fn transform_moves_and_scales_the_outline() {
        let pts = line(50);
        let s = style(Tool::Ballpoint, 2.0);
        let plain = outline(&s, &pts, None);
        let moved = outline(&s, &pts, Some(&[2.0, 0.0, 0.0, 2.0, 10.0, 5.0]));
        assert_eq!(plain.len(), moved.len());
        for (a, b) in plain.chunks(2).zip(moved.chunks(2)) {
            assert!((a[0] * 2.0 + 10.0 - b[0]).abs() < 1e-3);
            assert!((a[1] * 2.0 + 5.0 - b[1]).abs() < 1e-3);
        }
        let m = compose(
            &[1.0, 0.0, 0.0, 1.0, 5.0, 0.0],
            &[2.0, 0.0, 0.0, 2.0, 0.0, 0.0],
        );
        assert_eq!(apply(&m, (1.0, 1.0)), (7.0, 2.0));
        assert_eq!(scale_of(&m), 2.0);
    }

    #[test]
    fn thousand_points_are_fast() {
        let pts = line(1000);
        let s = style(Tool::Fountain, 2.0);
        let start = std::time::Instant::now();
        let runs = 20;
        for _ in 0..runs {
            std::hint::black_box(outline(&s, &pts, None));
        }
        let per_run = start.elapsed() / runs;
        // The target is under 1 ms in release builds; debug builds are
        // several times slower, so the test only guards against blowups.
        assert!(per_run.as_millis() < 30, "{per_run:?}");
    }

    #[test]
    fn hit_tests() {
        assert_eq!(
            point_segment_distance((0.0, 1.0), (-1.0, 0.0), (1.0, 0.0)),
            1.0
        );
        assert_eq!(
            segment_distance((0.0, -1.0), (0.0, 1.0), (-1.0, 0.0), (1.0, 0.0)),
            0.0
        );
        let square = [(0.0, 0.0), (10.0, 0.0), (10.0, 10.0), (0.0, 10.0)];
        assert!(point_in_polygon((5.0, 5.0), &square));
        assert!(!point_in_polygon((15.0, 5.0), &square));
        let (t0, t1) = segment_cut((0.0, 0.0), (10.0, 0.0), (5.0, 0.0), (5.0, 0.0), 1.0).unwrap();
        assert!((t0 - 0.4).abs() < 1e-6 && (t1 - 0.6).abs() < 1e-6);
        assert!(segment_cut((0.0, 0.0), (10.0, 0.0), (5.0, 3.0), (5.0, 3.0), 1.0).is_none());
    }
}
