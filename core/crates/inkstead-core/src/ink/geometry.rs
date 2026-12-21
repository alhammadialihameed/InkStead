// SPDX-License-Identifier: GPL-3.0-or-later

//! Stroke geometry: the filled outline of a stroke, and the hit tests used
//! by the erasers and the lasso.
//!
//! The outline is computed here, not on the platforms, so a page looks the
//! same on every device. It depends only on the stored integer points and
//! the stroke style, never on the viewing device. Platforms fill the
//! returned polygon with the nonzero winding rule.
//!
//! Formula 1 (`brush.formula == 1`, legacy) and Formula 2 (`brush.formula == 2`):
//!
//! 1. Consecutive points at the same position are merged.
//! 2. Pressure spikes are damped with a three-point median. A stroke without
//!    pressure gets a pressure simulated from speed (slow is slightly
//!    thicker).
//! 3. Positions are smoothed with a causal exponential filter whose strength
//!    comes from `brush.smoothing` (0 to 100). Formula 1 uses a fixed
//!    per-sample factor; Formula 2 bounds the lag smoothly by step length so
//!    moderate and high smoothing still damp jitter while fast tight turns
//!    stay on the recorded samples. The last raw point is kept, so the stroke
//!    always ends exactly at the pen tip.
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

/// Legacy formula preserved verbatim for existing strokes (`brush.formula <= 1`).
pub const FORMULA_LEGACY: u32 = 1;

/// The formula this module implements for new strokes.
pub const FORMULA: u32 = 2;

pub(crate) type P = (f64, f64);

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
        // The body of a watercolor stroke (PEN-34); the full look is drawn
        // from `ink::watercolor::paint`.
        Tool::Watercolor => 0.36,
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
        Tool::Watercolor => 35,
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
        Tool::Watercolor => 3.3,
        _ => 1.15,
    }
}

/// True for pens drawn with flat ends (no round caps): highlighter and
/// tape.
pub fn flat_ends(tool: &Tool) -> bool {
    matches!(tool, Tool::Highlighter | Tool::Tape)
}

#[derive(Clone, Copy)]
pub(crate) struct Sample {
    pub(crate) x: f64,
    pub(crate) y: f64,
    pub(crate) pressure: Option<f64>,
    pub(crate) altitude: Option<f64>,
    pub(crate) azimuth: Option<f64>,
    pub(crate) roll: Option<f64>,
    pub(crate) t: f64,
}

impl Sample {
    pub(crate) fn of(p: &InkPoint) -> Self {
        Sample {
            x: p.x_pt(),
            y: p.y_pt(),
            pressure: p.pressure_fraction(),
            altitude: p.altitude_degrees(),
            azimuth: p.azimuth_degrees(),
            roll: p.roll_degrees(),
            t: f64::from(p.t),
        }
    }

    /// A point at the same position: keep the newest pressure and angles.
    pub(crate) fn merge(&mut self, p: &InkPoint) {
        self.pressure = p.pressure_fraction().or(self.pressure);
        self.altitude = p.altitude_degrees().or(self.altitude);
        self.azimuth = p.azimuth_degrees().or(self.azimuth);
        self.roll = p.roll_degrees().or(self.roll);
    }

    pub(crate) fn at(&self) -> P {
        (self.x, self.y)
    }

    /// The pressure that counts when the stroke has pressure.
    pub(crate) fn raw_pressure(&self) -> f64 {
        self.pressure.unwrap_or(0.5)
    }
}

/// Speed (pt per ms) above which a pen counts as fast.
const FAST: f64 = 0.8;

/// Points closer than this to the previous kept point are dropped; they only
/// add noise to the direction.
const MIN_STEP: f64 = 0.05;

fn samples(points: &[InkPoint]) -> Vec<Sample> {
    let mut out: Vec<Sample> = Vec::with_capacity(points.len());
    let mut last: Option<(i32, i32)> = None;
    for p in points {
        if last == Some((p.x, p.y)) {
            // Same position: keep the newest pressure and angles.
            if let Some(s) = out.last_mut() {
                s.merge(p);
            }
            continue;
        }
        last = Some((p.x, p.y));
        out.push(Sample::of(p));
    }
    out
}

pub(crate) fn median3(a: f64, b: f64, c: f64) -> f64 {
    a.max(b).min(a.min(b).max(c))
}

/// One step of the speed filter, from sample `a` to the next sample `b`.
pub(crate) fn speed_step(speed: f64, a: &Sample, b: &Sample) -> f64 {
    let dt = b.t - a.t;
    if dt > 0.0 {
        let v = dist((b.x, b.y), (a.x, a.y)) / dt;
        speed + 0.3 * (v - speed)
    } else {
        speed
    }
}

/// The pressure of a stroke without pressure, from its speed: slow is
/// slightly thicker.
pub(crate) fn simulated_pressure(speed: f64) -> f64 {
    0.62 - 0.24 * (speed / FAST).min(1.0)
}

/// Pressure per sample in 0..=1, damped or simulated.
fn pressures(s: &[Sample]) -> Vec<f64> {
    let known = s.iter().any(|p| p.pressure.is_some());
    if known {
        let raw: Vec<f64> = s.iter().map(Sample::raw_pressure).collect();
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
        speeds(s).into_iter().map(simulated_pressure).collect()
    }
}

fn speeds(s: &[Sample]) -> Vec<f64> {
    let mut out = Vec::with_capacity(s.len());
    let mut speed = 0.0;
    for i in 0..s.len() {
        if i > 0 {
            speed = speed_step(speed, &s[i - 1], &s[i]);
        }
        out.push(speed);
    }
    out
}

pub(crate) fn dist(a: P, b: P) -> f64 {
    (a.0 - b.0).hypot(a.1 - b.1)
}

fn smoothstep(x: f64) -> f64 {
    let x = x.clamp(0.0, 1.0);
    x * x * (3.0 - 2.0 * x)
}

/// How far each smoothed position moves toward the next sample.
pub(crate) fn smoothing_alpha(style: &StrokeStyle) -> f64 {
    1.0 - 0.8 * f64::from(style.brush.smoothing.min(100)) / 100.0
}

/// Asymptotic lag cap (pt) for Formula 2 smoothing. Small and moderate steps
/// keep meaningful jitter damping across all smoothing levels, while large
/// fast steps saturate below this lag so tight loops and corners stay faithful
/// to the recorded stylus samples.
const SMOOTH_MAX_LAG_PT: f64 = 0.50;

pub(crate) fn smoothing_lag_cap(style: &StrokeStyle) -> f64 {
    // Leave room for pressure and taper to narrow the visible radius.
    SMOOTH_MAX_LAG_PT.min(style.width.max(0.01) / 4.0)
}

/// One step of causal exponential smoothing of positions.
///
/// Formula 1 (`formula <= 1`) uses a fixed per-sample alpha to preserve legacy
/// stroke outlines bit-for-bit. Formula 2 (`formula >= 2`) applies a smooth
/// rational lag saturation so fast turns do not shrink or lag off-path while
/// moderate and high smoothing still damp jitter.
pub(crate) fn smooth(cur: P, p: &Sample, alpha: f64, formula: u32, lag_cap: f64) -> P {
    if alpha >= 1.0 {
        return p.at();
    }
    let dx = p.x - cur.0;
    let dy = p.y - cur.1;
    let eff = if formula <= FORMULA_LEGACY {
        alpha
    } else {
        let step = dx.hypot(dy);
        let one_minus_alpha = 1.0 - alpha;
        let raw_lag = one_minus_alpha * step;
        1.0 - one_minus_alpha / (1.0 + raw_lag / lag_cap)
    };
    (cur.0 + eff * dx, cur.1 + eff * dy)
}

/// Adds a smoothed point `p` (of sample `i`) to the kept centerline points,
/// unless it is too close to the previous one. The last point always stays.
pub(crate) fn keep(kept: &mut Vec<(P, usize)>, p: P, i: usize, is_last: bool) {
    match kept.last() {
        Some(&(q, _)) if dist(p, q) < MIN_STEP => {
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

/// A centerline point ready for offsetting.
#[derive(Clone, Copy, PartialEq, Debug)]
pub(crate) struct Node {
    pub(crate) c: P,
    pub(crate) r: f64,
}

/// The tapered ends of a fountain pen stroke of length `total`.
pub(crate) struct Taper {
    pub(crate) on: bool,
    pub(crate) total: f64,
    start_len: f64,
    end_len: f64,
}

impl Taper {
    pub(crate) fn new(style: &StrokeStyle, total: f64) -> Self {
        Taper {
            on: matches!(style.tool, Tool::Fountain) && style.brush.taper,
            total,
            start_len: (0.3 * total).min(3.0 * style.width),
            end_len: (0.2 * total).min(2.0 * style.width),
        }
    }
}

/// The radius of the centerline point at arc length `along`, made from
/// sample `s` (the stroke's first sample has roll `roll0`) with pressure `p`
/// and speed `speed`; `dir` gives the direction of the centerline there.
#[allow(clippy::too_many_arguments)]
pub(crate) fn radius(
    style: &StrokeStyle,
    s: &Sample,
    roll0: Option<f64>,
    p: f64,
    speed: f64,
    dir: impl Fn() -> Option<f64>,
    along: f64,
    taper: &Taper,
) -> f64 {
    let base = style.width.max(0.01) / 2.0;
    let factor = match &style.tool {
        Tool::Fountain => {
            let mut f = 0.4 + 1.2 * p;
            f *= 1.0 - 0.15 * (speed / FAST).min(1.0);
            if let (Some(alt), Some(azi)) = (s.altitude, s.azimuth) {
                // The nib is narrower when the line runs along the
                // direction the pen leans.
                let lean = ((90.0 - alt) / 60.0).clamp(0.0, 1.0);
                if let Some(dir) = dir() {
                    let along_lean = (dir - azi.to_radians()).cos().abs();
                    f *= 1.0 - 0.3 * lean * along_lean;
                }
            }
            if taper.on && taper.total > 0.0 {
                let ts = if taper.start_len > 0.0 {
                    smoothstep(along / taper.start_len)
                } else {
                    1.0
                };
                let te = if taper.end_len > 0.0 {
                    smoothstep((taper.total - along) / taper.end_len)
                } else {
                    1.0
                };
                f *= 0.3 + 0.7 * ts.min(te);
            }
            f
        }
        Tool::Pencil => {
            let mut f = 0.7 + 0.4 * p;
            if let Some(alt) = s.altitude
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
            let roll = match (s.roll, roll0) {
                (Some(r), Some(r0)) => r - r0,
                _ => 0.0,
            };
            let nib = (style.brush.nib_angle() + roll).to_radians();
            let thin = 1.0 / style.brush.ratio();
            let across = dir().map_or(1.0, |d| (d - nib).sin().abs());
            (thin + (1.0 - thin) * across) * (0.9 + 0.2 * p)
        }
        Tool::SoftPaint => 0.9 + 0.4 * p,
        Tool::Watercolor => {
            // Pressure makes the paint wetter: wider, and more so the wetter
            // the brush (PEN-34 step 3). Tilt lays the brush on its side.
            let wet = super::watercolor::wetness(&style.brush);
            let mut f = (0.75 + 0.5 * p) * (1.0 + 0.3 * wet * p);
            if let Some(alt) = s.altitude
                && alt < 40.0
            {
                f *= 1.0 + 1.0 * (40.0 - alt) / 40.0;
            }
            f
        }
        Tool::Brush => {
            let f = 0.3 + 1.5 * p;
            f * (1.0 - 0.35 * (speed / FAST).min(1.0))
        }
        _ => 0.85 + 0.3 * p,
    };
    (base * factor).max(0.05)
}

pub(crate) fn nodes(style: &StrokeStyle, points: &[InkPoint]) -> Vec<Node> {
    let s = samples(points);
    if s.is_empty() {
        return Vec::new();
    }
    let pressure = pressures(&s);
    let speed = speeds(&s);

    // Exponential smoothing of positions; the raw last point is kept.
    let alpha = smoothing_alpha(style);
    let formula = style.brush.formula;
    let lag_cap = smoothing_lag_cap(style);
    let mut smoothed: Vec<(P, usize)> = Vec::with_capacity(s.len() + 1);
    let mut cur = s[0].at();
    smoothed.push((cur, 0));
    for (i, p) in s.iter().enumerate().skip(1) {
        cur = smooth(cur, p, alpha, formula, lag_cap);
        smoothed.push((cur, i));
    }
    let last = s.len() - 1;
    let raw_last = s[last].at();
    if dist(cur, raw_last) > 1e-9 {
        smoothed.push((raw_last, last));
    }

    let mut kept: Vec<(P, usize)> = Vec::with_capacity(smoothed.len());
    for (k, &(p, i)) in smoothed.iter().enumerate() {
        keep(&mut kept, p, i, k + 1 == smoothed.len());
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
    let taper = Taper::new(style, total);

    kept.iter()
        .enumerate()
        .map(|(k, &(c, i))| Node {
            c,
            r: radius(
                style,
                &s[i],
                s[0].roll,
                pressure[i],
                speed[i],
                || direction_at(&kept, k),
                along[k],
                &taper,
            ),
        })
        .collect()
}

/// Direction (radians) of the centerline at node `k`.
pub(crate) fn direction_at(kept: &[(P, usize)], k: usize) -> Option<f64> {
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

/// One side of an outline being built: the points so far.
pub(crate) trait Side {
    fn tip(&self) -> Option<P>;
    fn add(&mut self, p: P);
}

impl Side for Vec<P> {
    fn tip(&self) -> Option<P> {
        self.last().copied()
    }

    fn add(&mut self, p: P) {
        self.push(p);
    }
}

/// Appends the arc around `c` with radius `r` from angle `from`, turning by
/// `sweep` radians. The start point is included, the end point too.
fn arc(out: &mut impl Side, c: P, r: f64, from: f64, sweep: f64) {
    let n = ((sweep.abs() / arc_step(r)).ceil() as usize).max(1);
    for j in 0..=n {
        let a = from + sweep * (j as f64) / (n as f64);
        out.add((c.0 + r * a.cos(), c.1 + r * a.sin()));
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
fn push_forward(side: &mut impl Side, q: P, travel: P) {
    if let Some(last) = side.tip()
        && (q.0 - last.0) * travel.0 + (q.1 - last.1) * travel.1 < 0.0
    {
        return;
    }
    side.add(q);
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

pub(crate) fn dot(n: Node, flat: bool) -> Vec<P> {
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

/// The direction from node `a` to node `b`.
fn heading(a: Node, b: Node) -> P {
    normalize((b.c.0 - a.c.0, b.c.1 - a.c.1)).unwrap_or((1.0, 0.0))
}

/// The first point of each side, at the stroke's first node.
pub(crate) fn start_sides(l: &mut impl Side, r: &mut impl Side, first: Node, second: Node) {
    let nl = left(heading(first, second));
    l.add((first.c.0 + nl.0 * first.r, first.c.1 + nl.1 * first.r));
    r.add((first.c.0 - nl.0 * first.r, first.c.1 - nl.1 * first.r));
}

/// The side points at a node between two others.
pub(crate) fn join(l: &mut impl Side, r: &mut impl Side, prev: Node, node: Node, next: Node) {
    let Node { c, r: radius } = node;
    let (din, dout) = (heading(prev, node), heading(node, next));
    let travel = (c.0 - prev.c.0, c.1 - prev.c.1);
    let cross = din.0 * dout.1 - din.1 * dout.0;
    let dotp = din.0 * dout.0 + din.1 * dout.1;
    let turn = cross.atan2(dotp);
    let (nin, nout) = (left(din), left(dout));
    let bis = normalize((nin.0 + nout.0, nin.1 + nout.1)).unwrap_or(nin);
    if turn.abs() < 0.3 {
        // Gentle bend: one point per side on the bisector, with a miter
        // length so the width stays the same.
        let m = radius / (turn / 2.0).cos();
        push_forward(l, (c.0 + bis.0 * m, c.1 + bis.1 * m), travel);
        push_forward(r, (c.0 - bis.0 * m, c.1 - bis.1 * m), travel);
    } else if turn > 0.0 {
        // Turning left: the right side is outside and gets a round join.
        push_forward(l, (c.0 + bis.0 * radius, c.1 + bis.1 * radius), travel);
        let from = (-nin.1).atan2(-nin.0);
        arc(r, c, radius, from, turn);
    } else {
        let from = nin.1.atan2(nin.0);
        arc(l, c, radius, from, turn);
        push_forward(r, (c.0 - bis.0 * radius, c.1 - bis.1 * radius), travel);
    }
}

/// The last point of each side, at the stroke's last node.
pub(crate) fn end_sides(l: &mut impl Side, r: &mut impl Side, prev: Node, last: Node) {
    let nl = left(heading(prev, last));
    let travel = (last.c.0 - prev.c.0, last.c.1 - prev.c.1);
    push_forward(
        l,
        (last.c.0 + nl.0 * last.r, last.c.1 + nl.1 * last.r),
        travel,
    );
    push_forward(
        r,
        (last.c.0 - nl.0 * last.r, last.c.1 - nl.1 * last.r),
        travel,
    );
}

/// The round end cap: from the left side around the front to the right
/// side, without the side points themselves.
pub(crate) fn end_cap(out: &mut Vec<P>, prev: Node, last: Node) {
    let nl = left(heading(prev, last));
    let from = nl.1.atan2(nl.0);
    let mut cap = Vec::new();
    arc(&mut cap, last.c, last.r, from, -std::f64::consts::PI);
    out.extend_from_slice(&cap[1..cap.len() - 1]);
}

/// The round start cap: from the right side around the back to the left
/// side, without the side points themselves.
pub(crate) fn start_cap(out: &mut Vec<P>, first: Node, second: Node) {
    let nl0 = left(heading(first, second));
    let from = (-nl0.1).atan2(-nl0.0);
    let mut cap = Vec::new();
    arc(&mut cap, first.c, first.r, from, -std::f64::consts::PI);
    out.extend_from_slice(&cap[1..cap.len() - 1]);
}

fn offset(nodes: &[Node], flat: bool) -> Vec<P> {
    let n = nodes.len();
    let mut lside: Vec<P> = Vec::with_capacity(n + 8);
    let mut rside: Vec<P> = Vec::with_capacity(n + 8);
    start_sides(&mut lside, &mut rside, nodes[0], nodes[1]);
    for i in 1..n - 1 {
        join(&mut lside, &mut rside, nodes[i - 1], nodes[i], nodes[i + 1]);
    }
    end_sides(&mut lside, &mut rside, nodes[n - 2], nodes[n - 1]);

    let mut out = Vec::with_capacity(lside.len() + rside.len() + 32);
    out.extend_from_slice(&lside);
    if !flat {
        end_cap(&mut out, nodes[n - 2], nodes[n - 1]);
    }
    out.extend(rside.iter().rev());
    if !flat {
        start_cap(&mut out, nodes[0], nodes[1]);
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

pub(crate) fn segments_intersect(a: P, b: P, c: P, d: P) -> bool {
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

    #[test]
    fn fast_tight_turns_follow_recorded_samples() {
        // Synthetic cursive loops, sharp zigzags, and a word-like curve written fast
        // (200 ms at 60 Hz and 120 Hz): distance-normalized smoothing keeps every
        // recorded sample inside the committed outline and preserves stroke height,
        // while sub-point jitter on slow strokes is still damped.
        let sample = |dur_ms: u32, dt_ms: u32, f: fn(f64) -> P| -> Vec<InkPoint> {
            let steps = (dur_ms / dt_ms).max(2);
            (0..=steps)
                .map(|i| {
                    let u = f64::from(i) / f64::from(steps);
                    let (x, y) = f(u);
                    InkPoint::new(x, y, i * dt_ms).with_pressure(0.5)
                })
                .collect()
        };
        let loops: fn(f64) -> P = |u| {
            let theta = u * 4.0 * std::f64::consts::TAU;
            (
                50.0 + u * 60.0 - 5.0 * theta.sin(),
                100.0 - 7.0 * theta.cos(),
            )
        };
        let zigzag: fn(f64) -> P = |u| {
            let s = u * 8.0;
            let idx = (s.floor() as i32).min(7);
            let frac = s - f64::from(idx);
            let y = if idx % 2 == 0 {
                100.0 + 12.0 * frac
            } else {
                112.0 - 12.0 * frac
            };
            (50.0 + u * 48.0, y)
        };
        let word: fn(f64) -> P = |u| {
            let t = u * 6.0 * std::f64::consts::PI;
            (
                50.0 + u * 70.0 + 3.0 * (2.0 * t).sin(),
                100.0 + 6.0 * t.sin() + 3.0 * (3.0 * t).cos(),
            )
        };

        let mut high_smoothing = style(Tool::Ballpoint, 1.4);
        high_smoothing.brush.smoothing = 60;
        let styles = [
            style(Tool::Ballpoint, 0.28),
            style(Tool::Fountain, 0.8),
            style(Tool::Ballpoint, 1.4),
            style(Tool::Fountain, 1.6),
            high_smoothing,
        ];

        for s in &styles {
            for (name, dt, curve) in [
                ("loops_120hz", 8, loops),
                ("loops_60hz", 16, loops),
                ("zigzag_120hz", 8, zigzag),
                ("zigzag_60hz", 16, zigzag),
                ("word_120hz", 8, word),
            ] {
                let pts = sample(200, dt, curve);
                let poly = outline_local(s, &pts);
                for p in &pts {
                    let pt = (p.x_pt(), p.y_pt());
                    assert_ne!(
                        winding_number(pt, &poly),
                        0,
                        "{:?}/{name} missed recorded sample {pt:?}",
                        s.tool
                    );
                }
                let ns = nodes(s, &pts);
                let raw_min = pts.iter().map(|p| p.y_pt()).fold(f64::INFINITY, f64::min);
                let raw_max = pts
                    .iter()
                    .map(|p| p.y_pt())
                    .fold(f64::NEG_INFINITY, f64::max);
                let node_min = ns.iter().map(|n| n.c.1).fold(f64::INFINITY, f64::min);
                let node_max = ns.iter().map(|n| n.c.1).fold(f64::NEG_INFINITY, f64::max);
                let raw_h = raw_max - raw_min;
                let node_h = node_max - node_min;
                let shrink = (raw_h - node_h) / raw_h;
                assert!(
                    shrink < 0.08,
                    "{:?}/{name} centerline shrank by {:.1}% (raw_h={raw_h:.2}, node_h={node_h:.2})",
                    s.tool,
                    shrink * 100.0
                );
            }
        }

        // Slow sub-point jitter is still smoothed when smoothing > 0.
        let jittery: Vec<InkPoint> = (0..=40)
            .map(|i| {
                let y = if i % 2 == 0 { 0.3 } else { -0.3 };
                InkPoint::new(f64::from(i) * 0.4, y, i as u32 * 8).with_pressure(0.5)
            })
            .collect();
        let mut raw_style = style(Tool::Ballpoint, 1.4);
        raw_style.brush.smoothing = 0;
        let raw_nodes = nodes(&raw_style, &jittery);
        let smooth_nodes = nodes(&style(Tool::Ballpoint, 1.4), &jittery);
        let max_dev = |ns: &[Node]| {
            ns[1..ns.len() - 1]
                .iter()
                .map(|n| n.c.1.abs())
                .fold(0.0_f64, f64::max)
        };
        assert!(max_dev(&smooth_nodes) < max_dev(&raw_nodes));
    }

    #[test]
    fn legacy_formula_one_is_preserved_and_formula_two_round_trips() {
        let zigzag: Vec<InkPoint> = (0..=16)
            .map(|i| {
                let x = 50.0 + f64::from(i) * 4.0;
                let y = if i % 2 == 0 { 100.0 } else { 112.0 };
                InkPoint::new(x, y, i as u32 * 8).with_pressure(0.5)
            })
            .collect();

        // Formula 1 (explicit or omitted in an older .inkj file) keeps the exact
        // fixed-alpha exponential lag.
        let mut legacy = StrokeStyle::for_pen(Tool::Ballpoint, Color::rgba(0, 0, 0, 255), 1.4);
        legacy.brush.formula = FORMULA_LEGACY;
        let legacy_json = r##"{"tool":"ballpoint","brush":{"smoothing":25,"taper":false},"color":"#000000FF","width":1.4}"##;
        let parsed_legacy: StrokeStyle = serde_json::from_str(legacy_json).unwrap();
        assert_eq!(parsed_legacy.brush.formula, FORMULA_LEGACY);
        assert_eq!(
            outline(&legacy, &zigzag, None),
            outline(&parsed_legacy, &zigzag, None)
        );

        // Manually verify Formula 1 node positions match the legacy fixed-alpha EMA.
        let alpha = smoothing_alpha(&legacy);
        let legacy_nodes = nodes(&legacy, &zigzag);
        let mut expected_cur = (zigzag[0].x_pt(), zigzag[0].y_pt());
        for (idx, p) in zigzag.iter().enumerate().skip(1) {
            expected_cur = (
                expected_cur.0 + alpha * (p.x_pt() - expected_cur.0),
                expected_cur.1 + alpha * (p.y_pt() - expected_cur.1),
            );
            assert!(
                dist(legacy_nodes[idx].c, expected_cur) < 1e-9,
                "Formula 1 node {idx} diverged from legacy EMA"
            );
        }

        // New strokes carry Formula 2, round-trip through JSON with formula=2,
        // and stay closer to the recorded fast turns than Formula 1.
        let current = StrokeStyle::for_pen(Tool::Ballpoint, Color::rgba(0, 0, 0, 255), 1.4);
        assert_eq!(current.brush.formula, FORMULA);
        assert_eq!(FORMULA, 2);
        let serialized = serde_json::to_string(&current).unwrap();
        let parsed_current: StrokeStyle = serde_json::from_str(&serialized).unwrap();
        assert_eq!(parsed_current.brush.formula, FORMULA);
        assert_eq!(
            outline(&current, &zigzag, None),
            outline(&parsed_current, &zigzag, None)
        );
        let y_extent = |s: &StrokeStyle| {
            let poly = outline_local(s, &zigzag);
            let min_y = poly.iter().map(|q| q.1).fold(f64::INFINITY, f64::min);
            let max_y = poly.iter().map(|q| q.1).fold(f64::NEG_INFINITY, f64::max);
            max_y - min_y
        };
        assert!(
            y_extent(&current) > y_extent(&legacy),
            "Formula 2 should preserve more vertical extent on fast zigzags than Formula 1"
        );
    }

    #[test]
    fn formula_two_reduces_jitter_across_presets_and_speeds() {
        // Test slow (0.4 pt/step) and moderate (2.0 pt/step) hand-tremor strokes.
        for (label, step_x, amp_y) in [("slow", 0.4, 0.35), ("moderate", 2.0, 0.6)] {
            let pts: Vec<InkPoint> = (0..=40)
                .map(|i| {
                    let y = if i % 2 == 0 { amp_y } else { -amp_y };
                    InkPoint::new(f64::from(i) * step_x, y, i as u32 * 8).with_pressure(0.5)
                })
                .collect();
            let max_dev = |smoothing: u32, tool: Tool| {
                let mut s = StrokeStyle::for_pen(tool, Color::rgba(0, 0, 0, 255), 1.6);
                s.brush.smoothing = smoothing;
                let ns = nodes(&s, &pts);
                ns[2..ns.len() - 2]
                    .iter()
                    .map(|n| n.c.1.abs())
                    .fold(0.0_f64, f64::max)
            };
            let raw = max_dev(0, Tool::Ballpoint);
            let sm25 = max_dev(25, Tool::Ballpoint);
            let sm30 = max_dev(30, Tool::Fountain);
            let sm40 = max_dev(40, Tool::Highlighter);
            let sm60 = max_dev(60, Tool::Ballpoint);
            assert!(
                sm60 < sm40 && sm40 < sm30 && sm30 < sm25 && sm25 < raw,
                "{label}: expected strict jitter reduction with smoothing: raw={raw:.3} sm25={sm25:.3} sm30={sm30:.3} sm40={sm40:.3} sm60={sm60:.3}"
            );
        }
    }

    #[test]
    fn wet_and_committed_outlines_match_for_formula_one_and_two() {
        use super::super::wet::WetOutline;
        let pts: Vec<InkPoint> = (0..=32)
            .map(|i| {
                let u = f64::from(i) / 32.0;
                let theta = u * 3.0 * std::f64::consts::TAU;
                InkPoint::new(
                    50.0 + u * 50.0 - 4.0 * theta.sin(),
                    100.0 - 6.0 * theta.cos(),
                    i as u32 * 8,
                )
                .with_pressure(0.5)
            })
            .collect();
        for formula in [FORMULA_LEGACY, FORMULA] {
            for tool in [Tool::Ballpoint, Tool::Fountain, Tool::Pencil] {
                let mut s = StrokeStyle::for_pen(tool.clone(), Color::rgba(0, 0, 0, 255), 1.6);
                s.brush.formula = formula;
                let mut wet = WetOutline::new(&s);
                let mut pieces = Vec::new();
                let mut live = Vec::new();
                for chunk in pts.chunks(2) {
                    let u = wet.add(chunk, &[]);
                    if u.restart {
                        pieces.clear();
                    }
                    if !u.piece.is_empty() {
                        pieces.push(u.piece);
                    }
                    live = u.live;
                }
                let committed = outline_local(&s, &pts);
                // Every recorded sample covered by committed is covered by wet (pieces + live).
                for p in &pts {
                    let q = (p.x_pt(), p.y_pt());
                    let in_committed = winding_number(q, &committed) != 0;
                    let in_wet = pieces.iter().any(|poly| winding_number(q, poly) != 0)
                        || winding_number(q, &live) != 0;
                    assert_eq!(
                        in_wet, in_committed,
                        "formula={formula} tool={tool:?} wet/committed mismatch at {q:?}"
                    );
                }
            }
        }
    }
}
