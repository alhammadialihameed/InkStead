// SPDX-License-Identifier: GPL-3.0-or-later

//! Shapes (PEN-18, PEN-19): the parametric `shape` field of a stroke, the
//! 24 shapes of the shape panel, live adjusting while the pen is held, and
//! recognition of hand-drawn shapes ([`recognize`]).
//!
//! A shape is stored as a normal stroke with a `shape` object. The stroke's
//! points hold the shape's centerline, so a reader that does not know
//! shapes still draws something sensible. The outline of a shape stroke is
//! computed from `shape`, not from the points ([`render`]).
//!
//! Shape fields, all in pt and degrees:
//!
//! | `type` | fields |
//! |---|---|
//! | `line`, `arrow`, `doubleArrow` | `points: [[x1, y1], [x2, y2]]` |
//! | `curvedArrow` | `points: [start, control, end]` (quadratic curve) |
//! | `curve` | `points`: the curve passes through every point; `closed` |
//! | `polyline` | `points`: straight segments from point to point (PEN-33) |
//! | `polygon` | `points`, `closed` (the closed polyline of the panel) |
//! | `arc` | `cx`, `cy`, `r`, `start`, `sweep` |
//! | `pie` | `cx`, `cy`, `r`, `start`, `sweep` (a closed sector, PEN-33) |
//! | `sine` | `points: [start, end]` (the axis), `amp`, `periods` (PEN-33) |
//! | `circle`, `ellipse` | `cx`, `cy`, `rx`, `ry`, `rot` |
//! | every other panel shape | `x`, `y`, `w`, `h`, `rot`, `flip`, and `r` (corner radius of `roundedRectangle` and `callout`), `n` and `inner` (`star`), `tail` (`callout`) |
//!
//! Shapes with corners may carry `radii`, one radius per corner (PEN-33).

pub mod handles;
pub mod recognize;
pub mod render;

use serde_json::{Map, Value, json};

pub(crate) type P = (f64, f64);

/// A shape's fields (its `shape` object).
pub type Params = Map<String, Value>;

/// The shapes of the shape panel, in panel order (PEN-19, PEN-33).
pub const PANEL: [&str; 32] = [
    "line",
    "arrow",
    "doubleArrow",
    "curvedArrow",
    "rectangle",
    "roundedRectangle",
    "square",
    "circle",
    "ellipse",
    "triangle",
    "rightTriangle",
    "diamond",
    "parallelogram",
    "trapezoid",
    "pentagon",
    "hexagon",
    "octagon",
    "star",
    "heart",
    "cloud",
    "cylinder",
    "cube",
    "polyline",
    "polygon",
    "curve",
    "arc",
    "sine",
    "axes",
    "pie",
    "brace",
    "callout",
    "speechBubble",
];

/// The shape panel's groups (PEN-33): "Basic", "Lines and curves" and
/// "Marks", each with its shapes in panel order.
pub const PANEL_GROUPS: [(&str, &[&str]); 3] = [
    (
        "basic",
        &[
            "line",
            "arrow",
            "doubleArrow",
            "curvedArrow",
            "rectangle",
            "roundedRectangle",
            "square",
            "circle",
            "ellipse",
            "triangle",
            "rightTriangle",
            "diamond",
            "parallelogram",
            "trapezoid",
            "pentagon",
            "hexagon",
            "octagon",
            "star",
            "heart",
            "cloud",
            "cylinder",
            "cube",
        ],
    ),
    (
        "lines",
        &["polyline", "polygon", "curve", "arc", "sine", "axes"],
    ),
    ("marks", &["pie", "brace", "callout", "speechBubble"]),
];

/// The shapes added in M12 (PEN-33); the panel marks them as new.
pub const NEW_IN_M12: [&str; 8] = [
    "polyline", "polygon", "curve", "arc", "sine", "pie", "brace", "callout",
];

/// Shapes made point by point (PEN-33): each tap adds a point.
pub fn is_point_kind(kind: &str) -> bool {
    matches!(kind, "polyline" | "polygon" | "curve")
}

/// The core's name for a shape kind. The apps' own spellings are accepted
/// too: kebab case (`double-arrow`, as the iPad app names them) and the
/// panel's labels (`closedPolyline`, `wave`, `braces`).
pub fn canonical_kind(kind: &str) -> String {
    let camel: String = {
        let mut out = String::with_capacity(kind.len());
        let mut up = false;
        for ch in kind.chars() {
            if ch == '-' || ch == '_' || ch == ' ' {
                up = true;
            } else if up {
                out.extend(ch.to_uppercase());
                up = false;
            } else {
                out.push(ch);
            }
        }
        out
    };
    match camel.as_str() {
        "closedPolyline" | "polygonFree" | "freeformPolygon" => "polygon".into(),
        "wave" | "sineWave" => "sine".into(),
        "braces" | "curlyBrace" => "brace".into(),
        _ => camel,
    }
}

/// Shape types that are drawn in a box (`x`, `y`, `w`, `h`, `rot`).
pub fn is_box_kind(kind: &str) -> bool {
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
            | "heart"
            | "cloud"
            | "speechBubble"
            | "cylinder"
            | "cube"
            | "axes"
            | "brace"
            | "callout"
    )
}

/// A recognized or panel shape: its `shape` JSON and its centerline.
#[derive(Clone, Debug, PartialEq)]
pub struct ShapeFit {
    pub kind: String,
    /// The `.inkj` `shape` field as compact JSON (keys sorted).
    pub params: String,
    /// The centerline `x0, y0, x1, y1, ...` to draw while adjusting, in
    /// page coordinates. Closed shapes repeat their first point. Pieces of
    /// a shape with several lines (cube, axes) follow each other.
    pub outline: Vec<f32>,
}

/// Rounds to 1/100 pt, the precision of stored points.
pub(crate) fn r2(v: f64) -> f64 {
    (v * 100.0).round() / 100.0
}

/// Rounds a share (a callout's tail in box fractions) to 1/10000.
pub(crate) fn r4(v: f64) -> f64 {
    (v * 10_000.0).round() / 10_000.0
}

fn pt(p: P) -> Value {
    json!([crate::objects::num(p.0), crate::objects::num(p.1)])
}

pub(crate) fn points_value(points: &[P]) -> Value {
    Value::Array(points.iter().map(|p| pt(*p)).collect())
}

pub(crate) fn read_points(m: &Map<String, Value>) -> Vec<P> {
    m.get("points")
        .and_then(Value::as_array)
        .map(|a| {
            a.iter()
                .filter_map(|p| {
                    let p = p.as_array()?;
                    Some((p.first()?.as_f64()?, p.get(1)?.as_f64()?))
                })
                .collect()
        })
        .unwrap_or_default()
}

pub(crate) fn f(m: &Map<String, Value>, key: &str, default: f64) -> f64 {
    m.get(key)
        .and_then(Value::as_f64)
        .filter(|v| v.is_finite())
        .unwrap_or(default)
}

impl ShapeFit {
    /// Builds a fit from shape parameters.
    pub fn from_params(params: Map<String, Value>) -> ShapeFit {
        let kind = params
            .get("type")
            .and_then(Value::as_str)
            .unwrap_or("curve")
            .to_owned();
        let paths = render::centerlines(&params);
        let mut outline = Vec::new();
        for path in &paths {
            for p in &path.points {
                outline.push(p.0 as f32);
                outline.push(p.1 as f32);
            }
            if path.closed
                && let Some(first) = path.points.first()
            {
                outline.push(first.0 as f32);
                outline.push(first.1 as f32);
            }
        }
        ShapeFit {
            kind,
            params: crate::objects::sorted(Value::Object(params)).to_string(),
            outline,
        }
    }

    pub fn params_map(&self) -> Option<Map<String, Value>> {
        match serde_json::from_str::<Value>(&self.params) {
            Ok(Value::Object(m)) => Some(m),
            _ => None,
        }
    }
}

/// A panel shape drawn corner to corner in `rect` (`x`, `y`, `w`, `h`).
/// Negative sizes (dragging up or left) are allowed.
pub fn panel_shape(kind: &str, rect: (f64, f64, f64, f64)) -> Option<ShapeFit> {
    let kind = canonical_kind(kind);
    let kind = kind.as_str();
    let (x, y, w, h) = rect;
    let (x0, y0) = (x.min(x + w), y.min(y + h));
    let (aw, ah) = (w.abs(), h.abs());
    let at = |fx: f64, fy: f64| -> P { (r2(x0 + fx * aw), r2(y0 + fy * ah)) };
    let params = match kind {
        // Point-by-point shapes drawn by a drag: a zigzag, an irregular
        // polygon and an S curve that fill the box.
        "polyline" => json!({
            "type": kind,
            "points": points_value(&[at(0.0, 1.0), at(0.35, 0.2), at(0.65, 0.8), at(1.0, 0.0)]),
        }),
        "polygon" => json!({
            "type": kind,
            "points": points_value(&[at(0.1, 0.0), at(1.0, 0.25), at(0.8, 1.0), at(0.0, 0.7)]),
            "closed": true,
        }),
        "curve" => json!({
            "type": kind,
            "points": points_value(&[at(0.0, 0.8), at(0.33, 0.1), at(0.66, 0.9), at(1.0, 0.2)]),
        }),
        "arc" => {
            // Through the bottom corners and the top middle.
            return arc_through(at(0.0, 1.0), at(0.5, 0.0), at(1.0, 1.0));
        }
        "sine" => json!({
            "type": kind,
            "points": points_value(&[at(0.0, 0.5), at(1.0, 0.5)]),
            "amp": r2(ah / 2.0),
            "periods": 2,
        }),
        "pie" => {
            let d = aw.min(ah);
            json!({ "type": kind, "cx": r2(x0 + d / 2.0), "cy": r2(y0 + d / 2.0),
                    "r": r2(d / 2.0), "start": -90, "sweep": 270 })
        }
        "callout" => json!({ "type": kind, "x": r2(x0), "y": r2(y0), "w": r2(aw),
            "h": r2(ah * 0.72), "rot": 0, "r": r2((aw.min(ah) * 0.15).min(16.0)),
            "tail": [render::CALLOUT_TAIL.0, r4(1.0 / 0.72)] }),
        "line" | "arrow" | "doubleArrow" => json!({
            "type": kind,
            "points": [[r2(x), r2(y)], [r2(x + w), r2(y + h)]],
        }),
        "curvedArrow" => {
            // The control point bulges to the left of the drag direction.
            let (mx, my) = (x + w / 2.0, y + h / 2.0);
            let (nx, ny) = (h * 0.25, -w * 0.25);
            json!({
                "type": kind,
                "points": [[r2(x), r2(y)], [r2(mx + nx), r2(my + ny)], [r2(x + w), r2(y + h)]],
            })
        }
        "circle" => {
            let d = aw.min(ah);
            json!({ "type": kind, "cx": r2(x0 + d / 2.0), "cy": r2(y0 + d / 2.0),
                    "rx": r2(d / 2.0), "ry": r2(d / 2.0), "rot": 0 })
        }
        "ellipse" => json!({ "type": kind, "cx": r2(x0 + aw / 2.0), "cy": r2(y0 + ah / 2.0),
                             "rx": r2(aw / 2.0), "ry": r2(ah / 2.0), "rot": 0 }),
        "square" => {
            let d = aw.min(ah);
            json!({ "type": kind, "x": r2(x0), "y": r2(y0), "w": r2(d), "h": r2(d), "rot": 0 })
        }
        "roundedRectangle" => json!({ "type": kind, "x": r2(x0), "y": r2(y0), "w": r2(aw),
            "h": r2(ah), "rot": 0, "r": r2((aw.min(ah) * 0.15).min(24.0)) }),
        "star" => json!({ "type": kind, "x": r2(x0), "y": r2(y0), "w": r2(aw), "h": r2(ah),
                          "rot": 0, "n": 5, "inner": 0.45 }),
        k if is_box_kind(k) => json!({ "type": k, "x": r2(x0), "y": r2(y0), "w": r2(aw),
                                       "h": r2(ah), "rot": 0 }),
        _ => return None,
    };
    let Value::Object(m) = params else {
        return None;
    };
    Some(ShapeFit::from_params(m))
}

/// An arc from `a` to `b` through `mid` (PEN-33: start, end and a point
/// on the arc). Three points on a line give no arc.
pub fn arc_through(a: P, mid: P, b: P) -> Option<ShapeFit> {
    let (c, r) = circle_through(a, mid, b)?;
    let ang = |p: P| (p.1 - c.1).atan2(p.0 - c.0);
    let (a0, am, a1) = (ang(a), ang(mid), ang(b));
    // Turn from a to b the way that passes the middle point.
    let ccw = |from: f64, to: f64| (to - from).rem_euclid(std::f64::consts::TAU);
    let sweep = if ccw(a0, am) <= ccw(a0, a1) {
        ccw(a0, a1)
    } else {
        ccw(a0, a1) - std::f64::consts::TAU
    };
    let params = json!({
        "type": "arc", "cx": r2(c.0), "cy": r2(c.1), "r": r2(r),
        "start": r2(a0.to_degrees()), "sweep": r2(sweep.to_degrees()),
    });
    let Value::Object(m) = params else {
        return None;
    };
    Some(ShapeFit::from_params(m))
}

/// The circle through three points, `None` when they lie on a line.
pub(crate) fn circle_through(a: P, b: P, c: P) -> Option<(P, f64)> {
    let d = 2.0 * (a.0 * (b.1 - c.1) + b.0 * (c.1 - a.1) + c.0 * (a.1 - b.1));
    let scale = (b.0 - a.0)
        .hypot(b.1 - a.1)
        .max((c.0 - a.0).hypot(c.1 - a.1));
    if d.abs() < 1e-6 * scale.max(1.0) * scale.max(1.0) {
        return None;
    }
    let sq = |p: P| p.0 * p.0 + p.1 * p.1;
    let ux = (sq(a) * (b.1 - c.1) + sq(b) * (c.1 - a.1) + sq(c) * (a.1 - b.1)) / d;
    let uy = (sq(a) * (c.0 - b.0) + sq(b) * (a.0 - c.0) + sq(c) * (b.0 - a.0)) / d;
    let r = (a.0 - ux).hypot(a.1 - uy);
    (r.is_finite() && r < 1e6).then_some(((ux, uy), r))
}

/// The most points a point-by-point shape keeps (PEN-33 edge cases): more
/// are thinned so the shape stays light.
pub const MAX_SHAPE_POINTS: usize = 500;

/// A point-by-point shape (polyline, closed polyline or curve, PEN-33)
/// from its points. A closed polyline is a `polygon`; a closed curve keeps
/// `closed`. One point makes nothing. Over [`MAX_SHAPE_POINTS`] points the
/// shape is thinned; `thinned` says so, for the one-time message.
#[derive(Clone, Debug, PartialEq)]
pub struct PointShape {
    pub fit: ShapeFit,
    pub thinned: bool,
}

pub fn point_shape(kind: &str, points: &[P], closed: bool) -> Option<PointShape> {
    let kind = canonical_kind(kind);
    let mut pts: Vec<P> = points
        .iter()
        .copied()
        .filter(|p| p.0.is_finite() && p.1.is_finite())
        .collect();
    pts.dedup_by(|a, b| (a.0 - b.0).hypot(a.1 - b.1) < 0.01);
    if pts.len() < 2 {
        return None;
    }
    let thinned = pts.len() > MAX_SHAPE_POINTS;
    if thinned {
        pts = thin(&pts, MAX_SHAPE_POINTS);
    }
    let pts: Vec<P> = pts.into_iter().map(|p| (r2(p.0), r2(p.1))).collect();
    let closed = closed && pts.len() >= 3;
    let params = match kind.as_str() {
        "curve" => json!({ "type": "curve", "points": points_value(&pts), "closed": closed }),
        "polygon" if pts.len() >= 3 => {
            json!({ "type": "polygon", "points": points_value(&pts), "closed": true })
        }
        _ if closed => json!({ "type": "polygon", "points": points_value(&pts), "closed": true }),
        _ => json!({ "type": "polyline", "points": points_value(&pts) }),
    };
    let Value::Object(m) = params else {
        return None;
    };
    Some(PointShape {
        fit: ShapeFit::from_params(m),
        thinned,
    })
}

/// Keeps `max` of `pts`: the points that matter most to the line's shape
/// (Douglas-Peucker with a growing tolerance), the ends always.
fn thin(pts: &[P], max: usize) -> Vec<P> {
    let mut eps = 0.25;
    loop {
        let keep = recognize::simplify_indices(pts, eps);
        if keep.len() <= max || eps > 1e6 {
            let mut out: Vec<P> = keep.iter().map(|&i| pts[i]).collect();
            if out.len() > max {
                // Still too many (a line of identical turns): every k-th.
                let k = out.len().div_ceil(max);
                let last = *out.last().unwrap_or(&pts[0]);
                out = out.into_iter().step_by(k).collect();
                if out.last() != Some(&last) {
                    out.push(last);
                }
            }
            return out;
        }
        eps *= 1.6;
    }
}

/// What a tap does while a point-by-point shape is being made (PEN-33
/// step 1): add a point, close the shape (a tap on the first point, with
/// three points or more) or finish it (a double tap, or a tap on the last
/// point).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum PointTap {
    Add,
    Close,
    Finish,
}

/// How near (pt) a tap must be to the first or last point to hit it: the
/// 44 pt touch target's half width.
pub const POINT_HIT_PT: f64 = 22.0;

pub fn point_tap(points: &[P], tap: P, double_tap: bool) -> PointTap {
    let near = |p: &P| (p.0 - tap.0).hypot(p.1 - tap.1) <= POINT_HIT_PT;
    if double_tap {
        return PointTap::Finish;
    }
    if points.len() >= 3 && points.first().is_some_and(near) {
        return PointTap::Close;
    }
    if points.len() >= 2 && points.last().is_some_and(near) {
        return PointTap::Finish;
    }
    PointTap::Add
}

/// How near (pt) a wave must start to the origin of coordinate axes to be
/// drawn on them.
pub const AXES_SNAP_PT: f64 = 12.0;

/// A wave started on coordinate axes (PEN-33): its start moves to the
/// axes' origin and its axis turns to theirs, keeping its length. `axes`
/// are the `shape` fields of an `axes` shape, `transform` its stroke's.
/// `None` when the wave doesn't start near the origin.
pub fn sine_on_axes(
    sine: &Map<String, Value>,
    axes: &Map<String, Value>,
    transform: Option<&[f64; 6]>,
) -> Option<Map<String, Value>> {
    if sine.get("type").and_then(Value::as_str) != Some("sine")
        || axes.get("type").and_then(Value::as_str) != Some("axes")
    {
        return None;
    }
    let pts = read_points(sine);
    if pts.len() < 2 {
        return None;
    }
    let (a, b) = (pts[0], pts[pts.len() - 1]);
    let xf = transform.copied().unwrap_or(crate::ink::geometry::IDENTITY);
    let (x, y, w, h) = (
        f(axes, "x", 0.0),
        f(axes, "y", 0.0),
        f(axes, "w", 1.0),
        f(axes, "h", 1.0),
    );
    let rot = f(axes, "rot", 0.0).to_radians();
    let flip = axes.get("flip").and_then(Value::as_bool).unwrap_or(false);
    let origin = crate::ink::geometry::apply(&xf, (x + w / 2.0, y + h / 2.0));
    if (a.0 - origin.0).hypot(a.1 - origin.1) > AXES_SNAP_PT {
        return None;
    }
    // The positive x-axis of the axes, on the page.
    let (s, c) = rot.sin_cos();
    let dir = if flip { (-c, -s) } else { (c, s) };
    let tip = crate::ink::geometry::apply(&xf, (origin.0 + dir.0, origin.1 + dir.1));
    let base = crate::ink::geometry::apply(&xf, origin);
    let (dx, dy) = (tip.0 - base.0, tip.1 - base.1);
    let dl = dx.hypot(dy).max(1e-9);
    let len = (b.0 - a.0).hypot(b.1 - a.1);
    let end = (origin.0 + dx / dl * len, origin.1 + dy / dl * len);
    let mut out = sine.clone();
    out.insert(
        "points".into(),
        points_value(&[(r2(origin.0), r2(origin.1)), (r2(end.0), r2(end.1))]),
    );
    Some(out)
}

/// Snaps a direction to 0°, 45°, 90°, ... when it is within 5° (PEN-18).
pub fn snap_angle(from: P, to: P) -> P {
    let (dx, dy) = (to.0 - from.0, to.1 - from.1);
    let len = dx.hypot(dy);
    if len < 1e-9 {
        return to;
    }
    let deg = dy.atan2(dx).to_degrees();
    let snapped = (deg / 45.0).round() * 45.0;
    if (deg - snapped).abs() <= 5.0 {
        let a = snapped.to_radians();
        (from.0 + len * a.cos(), from.1 + len * a.sin())
    } else {
        to
    }
}

/// Adjusts a shape while the pen stays down (PEN-18 step 3): the end point
/// of a line or arrow follows the pen (snapped to 45° steps), other shapes
/// grow or shrink so that their far side reaches the pen.
pub fn adjust_shape(fit: &ShapeFit, x: f64, y: f64) -> ShapeFit {
    let Some(mut m) = fit.params_map() else {
        return fit.clone();
    };
    let kind = fit.kind.as_str();
    let p = (x, y);
    match kind {
        "line" | "arrow" | "doubleArrow" | "curvedArrow" | "curve" | "polyline" | "sine" => {
            let mut pts = read_points(&m);
            if pts.len() >= 2 {
                let last = pts.len() - 1;
                let end = if matches!(kind, "curve" | "curvedArrow" | "polyline") {
                    p
                } else {
                    snap_angle(pts[0], p)
                };
                if kind == "curvedArrow" && pts.len() == 3 {
                    // Keep the bulge relative to the chord.
                    let (a, c, b) = (pts[0], pts[1], pts[2]);
                    let old = (b.0 - a.0, b.1 - a.1);
                    let new = (end.0 - a.0, end.1 - a.1);
                    let ol = old.0.hypot(old.1).max(1e-9);
                    let nl = new.0.hypot(new.1).max(1e-9);
                    let cos = (old.0 * new.0 + old.1 * new.1) / (ol * nl);
                    let sin = (old.0 * new.1 - old.1 * new.0) / (ol * nl);
                    let s = nl / ol;
                    let (dx, dy) = (c.0 - a.0, c.1 - a.1);
                    pts[1] = (
                        a.0 + s * (dx * cos - dy * sin),
                        a.1 + s * (dx * sin + dy * cos),
                    );
                }
                pts[last] = end;
                let pts: Vec<P> = pts.into_iter().map(|q| (r2(q.0), r2(q.1))).collect();
                m.insert("points".into(), points_value(&pts));
            }
        }
        "circle" | "ellipse" => {
            let (cx, cy) = (f(&m, "cx", 0.0), f(&m, "cy", 0.0));
            let (rx, ry) = (f(&m, "rx", 1.0).max(0.01), f(&m, "ry", 1.0).max(0.01));
            let rot = f(&m, "rot", 0.0).to_radians();
            let (dx, dy) = (x - cx, y - cy);
            let (s, c) = (-rot).sin_cos();
            let (lx, ly) = (dx * c - dy * s, dx * s + dy * c);
            let k = ((lx / rx).powi(2) + (ly / ry).powi(2)).sqrt().max(0.01);
            m.insert("rx".into(), json!(r2(rx * k)));
            m.insert("ry".into(), json!(r2(ry * k)));
        }
        "arc" | "pie" => {
            let (cx, cy) = (f(&m, "cx", 0.0), f(&m, "cy", 0.0));
            m.insert("r".into(), json!(r2((x - cx).hypot(y - cy).max(0.5))));
        }
        "polygon" => {
            let pts = read_points(&m);
            if !pts.is_empty() {
                let n = pts.len() as f64;
                let c = (
                    pts.iter().map(|q| q.0).sum::<f64>() / n,
                    pts.iter().map(|q| q.1).sum::<f64>() / n,
                );
                let far = pts
                    .iter()
                    .map(|q| (q.0 - c.0).hypot(q.1 - c.1))
                    .fold(0.0, f64::max)
                    .max(0.01);
                let k = (x - c.0).hypot(y - c.1) / far;
                let pts: Vec<P> = pts
                    .iter()
                    .map(|q| (r2(c.0 + (q.0 - c.0) * k), r2(c.1 + (q.1 - c.1) * k)))
                    .collect();
                m.insert("points".into(), points_value(&pts));
            }
        }
        k if is_box_kind(k) => {
            let (bx, by) = (f(&m, "x", 0.0), f(&m, "y", 0.0));
            let (w, h) = (f(&m, "w", 1.0), f(&m, "h", 1.0));
            let rot = f(&m, "rot", 0.0).to_radians();
            // The top left corner stays; the opposite corner follows the pen
            // (in the shape's own rotated frame).
            let c = (bx + w / 2.0, by + h / 2.0);
            let (s, co) = rot.sin_cos();
            let tl = (
                c.0 + (-w / 2.0) * co - (-h / 2.0) * s,
                c.1 + (-w / 2.0) * s + (-h / 2.0) * co,
            );
            let (dx, dy) = (x - tl.0, y - tl.1);
            let (lw, lh) = (dx * co + dy * s, -dx * s + dy * co);
            let (mut nw, mut nh) = (lw.max(1.0), lh.max(1.0));
            if k == "square" {
                let d = nw.max(nh);
                nw = d;
                nh = d;
            }
            let nc = (
                tl.0 + (nw / 2.0) * co - (nh / 2.0) * s,
                tl.1 + (nw / 2.0) * s + (nh / 2.0) * co,
            );
            m.insert("x".into(), json!(r2(nc.0 - nw / 2.0)));
            m.insert("y".into(), json!(r2(nc.1 - nh / 2.0)));
            m.insert("w".into(), json!(r2(nw)));
            m.insert("h".into(), json!(r2(nh)));
        }
        _ => {}
    }
    ShapeFit::from_params(m)
}

/// Applies an affine transform to shape parameters (mirrored shapes, moves
/// between pages). A transform that skews a box shape or an ellipse is
/// approximated by its scale and rotation.
pub fn transform_params(m: &Map<String, Value>, xf: &[f64; 6]) -> Map<String, Value> {
    let apply = |p: P| crate::ink::geometry::apply(xf, p);
    let mut out = m.clone();
    let kind = m.get("type").and_then(Value::as_str).unwrap_or("");
    let sx = xf[0].hypot(xf[1]);
    let sy = xf[2].hypot(xf[3]);
    let det = xf[0] * xf[3] - xf[1] * xf[2];
    let angle = xf[1].atan2(xf[0]).to_degrees();
    if let Some(radii) = render::read_radii(m) {
        let k = (sx * sy).sqrt();
        out.insert(
            "radii".into(),
            Value::Array(radii.iter().map(|r| json!(r2(r * k))).collect()),
        );
    }
    match kind {
        _ if m.contains_key("points") => {
            let pts: Vec<P> = read_points(m)
                .into_iter()
                .map(|p| {
                    let q = apply(p);
                    (r2(q.0), r2(q.1))
                })
                .collect();
            out.insert("points".into(), points_value(&pts));
            if kind == "sine" {
                // A mirror flips which side the wave starts on.
                let amp = f(m, "amp", 10.0) * (sx * sy).sqrt();
                out.insert("amp".into(), json!(r2(if det < 0.0 { -amp } else { amp })));
            }
        }
        "circle" | "ellipse" | "arc" | "pie" => {
            let c = apply((f(m, "cx", 0.0), f(m, "cy", 0.0)));
            out.insert("cx".into(), json!(r2(c.0)));
            out.insert("cy".into(), json!(r2(c.1)));
            if kind == "arc" || kind == "pie" {
                out.insert("r".into(), json!(r2(f(m, "r", 1.0) * (sx * sy).sqrt())));
                let start = f(m, "start", 0.0).to_radians();
                let (dx, dy) = (start.cos(), start.sin());
                let v = (xf[0] * dx + xf[2] * dy, xf[1] * dx + xf[3] * dy);
                let sweep = f(m, "sweep", 90.0);
                out.insert("start".into(), json!(r2(v.1.atan2(v.0).to_degrees())));
                out.insert(
                    "sweep".into(),
                    json!(r2(if det < 0.0 { -sweep } else { sweep })),
                );
            } else {
                out.insert("rx".into(), json!(r2(f(m, "rx", 1.0) * sx)));
                out.insert("ry".into(), json!(r2(f(m, "ry", 1.0) * sy)));
                let rot = if det < 0.0 {
                    angle - f(m, "rot", 0.0)
                } else {
                    angle + f(m, "rot", 0.0)
                };
                out.insert("rot".into(), json!(r2(rot)));
            }
        }
        k if is_box_kind(k) => {
            let (x, y, w, h) = (
                f(m, "x", 0.0),
                f(m, "y", 0.0),
                f(m, "w", 1.0),
                f(m, "h", 1.0),
            );
            let c = apply((x + w / 2.0, y + h / 2.0));
            let (nw, nh) = (w * sx, h * sy);
            out.insert("x".into(), json!(r2(c.0 - nw / 2.0)));
            out.insert("y".into(), json!(r2(c.1 - nh / 2.0)));
            out.insert("w".into(), json!(r2(nw)));
            out.insert("h".into(), json!(r2(nh)));
            let rot = if det < 0.0 {
                angle - f(m, "rot", 0.0)
            } else {
                angle + f(m, "rot", 0.0)
            };
            out.insert("rot".into(), json!(r2(rot)));
            if det < 0.0 {
                let flip = !m.get("flip").and_then(Value::as_bool).unwrap_or(false);
                out.insert("flip".into(), json!(flip));
            }
        }
        _ => {}
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn every_panel_shape_has_lines() {
        for kind in PANEL {
            let fit = panel_shape(kind, (10.0, 20.0, 120.0, 80.0)).unwrap();
            assert_eq!(fit.kind, kind);
            assert!(fit.outline.len() >= 4, "{kind}");
            let m = fit.params_map().unwrap();
            assert_eq!(m["type"], kind);
        }
        assert!(panel_shape("blob", (0.0, 0.0, 1.0, 1.0)).is_none());
    }

    /// PEN-33 "Done when": one golden test per new shape, shared by every
    /// platform (the apps draw these outlines). Per shape, from the panel
    /// in the box (100, 100, 200 × 120): how many centerline points, the
    /// box around them and the filled area of a 2 pt line (pt²).
    #[test]
    fn golden_new_shapes() {
        let golden: [(&str, usize, [f64; 4], f64); 9] = [
            ("polyline", 4, [100.0, 100.0, 300.0, 220.0], 0.0),
            ("polygon", 4, [100.0, 100.0, 300.0, 220.0], 15780.0),
            ("curve", 73, [100.0, 112.0, 300.0, 208.0], 0.0),
            ("arc", 91, [98.34, 100.0, 301.66, 220.01], 0.0),
            ("sine", 51, [100.0, 100.12, 300.0, 219.88], 0.0),
            ("pie", 73, [100.0, 100.0, 219.99, 219.99], 8476.0),
            ("brace", 35, [100.0, 100.0, 300.0, 220.0], 0.0),
            ("callout", 39, [100.0, 100.0, 300.0, 220.0], 17895.0),
            ("rectangle+radii", 26, [100.0, 100.0, 300.0, 220.0], 23632.0),
        ];
        for (name, n, bbox, area) in golden {
            let mut m = if name == "rectangle+radii" {
                panel_shape("rectangle", (100.0, 100.0, 200.0, 120.0))
            } else {
                panel_shape(name, (100.0, 100.0, 200.0, 120.0))
            }
            .unwrap()
            .params_map()
            .unwrap();
            if name == "rectangle+radii" {
                m.insert("radii".into(), json!([40, 0, 10, 0]));
            }
            let paths = render::centerlines(&m);
            let got_n: usize = paths.iter().map(|p| p.points.len()).sum();
            let all: Vec<P> = paths.iter().flat_map(|p| p.points.clone()).collect();
            let b = [
                all.iter().map(|p| p.0).fold(f64::MAX, f64::min),
                all.iter().map(|p| p.1).fold(f64::MAX, f64::min),
                all.iter().map(|p| p.0).fold(f64::MIN, f64::max),
                all.iter().map(|p| p.1).fold(f64::MIN, f64::max),
            ];
            let (_, fill) = render::outline_of(
                &paths,
                2.0,
                &crate::ink::LineStyle::Solid,
                "none",
                &crate::ink::geometry::IDENTITY,
            );
            assert_eq!(got_n, n, "{name}: points");
            for k in 0..4 {
                assert!((b[k] - bbox[k]).abs() < 0.01, "{name}: box {b:?}");
            }
            assert!(
                (render::polygon_area(&fill) - area).abs() < 1.0,
                "{name}: area {}",
                render::polygon_area(&fill)
            );
        }
    }

    #[test]
    fn the_panel_has_three_groups_and_every_new_shape() {
        let grouped: Vec<&str> = PANEL_GROUPS
            .iter()
            .flat_map(|g| g.1.iter().copied())
            .collect();
        let mut sorted_panel = PANEL.to_vec();
        sorted_panel.sort_unstable();
        let mut sorted_groups = grouped.clone();
        sorted_groups.sort_unstable();
        assert_eq!(sorted_panel, sorted_groups);
        assert_eq!(PANEL_GROUPS.map(|g| g.0), ["basic", "lines", "marks"]);
        for k in NEW_IN_M12 {
            assert!(PANEL.contains(&k), "{k}");
        }
    }

    #[test]
    fn the_apps_spellings_name_the_same_shapes() {
        assert_eq!(canonical_kind("double-arrow"), "doubleArrow");
        assert_eq!(canonical_kind("speech-bubble"), "speechBubble");
        assert_eq!(canonical_kind("closed-polyline"), "polygon");
        assert_eq!(canonical_kind("polygon-free"), "polygon");
        assert_eq!(canonical_kind("wave"), "sine");
        assert_eq!(canonical_kind("braces"), "brace");
        assert_eq!(canonical_kind("rectangle"), "rectangle");
        // The iPad app's names (kebab case) draw the shape, not a blank.
        let fit = panel_shape("rounded-rectangle", (0.0, 0.0, 100.0, 60.0)).unwrap();
        assert_eq!(fit.kind, "roundedRectangle");
        assert!(fit.outline.len() > 8);
    }

    #[test]
    fn a_point_shape_is_made_tap_by_tap() {
        let pts = [(0.0, 0.0), (100.0, 0.0), (100.0, 80.0)];
        // Tapping near the first point with three points closes it.
        assert_eq!(point_tap(&pts, (5.0, 5.0), false), PointTap::Close);
        // Near the last point, or a double tap: finished.
        assert_eq!(point_tap(&pts, (98.0, 82.0), false), PointTap::Finish);
        assert_eq!(point_tap(&pts, (50.0, 50.0), true), PointTap::Finish);
        assert_eq!(point_tap(&pts, (50.0, 50.0), false), PointTap::Add);
        // With two points the first point can't close it yet.
        assert_eq!(point_tap(&pts[..2], (2.0, 0.0), false), PointTap::Add);
        let open = point_shape("polyline", &pts, false).unwrap();
        assert_eq!(open.fit.kind, "polyline");
        assert!(!open.thinned);
        let closed = point_shape("polyline", &pts, true).unwrap();
        assert_eq!(closed.fit.kind, "polygon");
        let curve = point_shape("curve", &pts, true).unwrap();
        assert_eq!(curve.fit.params_map().unwrap()["closed"], true);
        // One point makes nothing (an unfinished polyline of one point).
        assert!(point_shape("polyline", &pts[..1], false).is_none());
        assert!(point_shape("polyline", &[(1.0, 1.0), (1.0, 1.0)], false).is_none());
    }

    #[test]
    fn very_many_points_are_thinned_once() {
        let pts: Vec<P> = (0..2000)
            .map(|i| {
                let t = f64::from(i) / 10.0;
                (t * 5.0, 100.0 + 40.0 * (t * 0.7).sin())
            })
            .collect();
        let s = point_shape("polyline", &pts, false).unwrap();
        assert!(s.thinned);
        let kept = read_points(&s.fit.params_map().unwrap());
        assert!(
            kept.len() <= MAX_SHAPE_POINTS && kept.len() > 20,
            "{}",
            kept.len()
        );
        assert_eq!(kept.first(), Some(&(0.0, 100.0)));
        assert_eq!(kept.last().map(|p| p.0), Some(999.5));
    }

    #[test]
    fn an_arc_through_three_points() {
        let fit = arc_through((0.0, 100.0), (100.0, 0.0), (200.0, 100.0)).unwrap();
        let m = fit.params_map().unwrap();
        assert_eq!(
            (m["cx"].as_f64(), m["cy"].as_f64(), m["r"].as_f64()),
            (Some(100.0), Some(100.0), Some(100.0))
        );
        // Through the top: a half turn from the left, clockwise on screen
        // (positive angles turn from +x towards +y, down the page).
        assert_eq!(m["start"].as_f64(), Some(180.0));
        assert_eq!(m["sweep"].as_f64(), Some(180.0));
        // The other way round passes below.
        let below = arc_through((0.0, 100.0), (100.0, 200.0), (200.0, 100.0)).unwrap();
        assert_eq!(below.params_map().unwrap()["sweep"].as_f64(), Some(-180.0));
        assert!(arc_through((0.0, 0.0), (1.0, 1.0), (2.0, 2.0)).is_none());
    }

    #[test]
    fn braces_callouts_and_waves_draw_what_they_say() {
        // A brace: its point at the left middle, its ends at the right.
        let m = panel_shape("brace", (0.0, 0.0, 20.0, 100.0))
            .unwrap()
            .params_map()
            .unwrap();
        let line = &render::centerlines(&m)[0].points;
        assert_eq!(line.first(), Some(&(20.0, 0.0)));
        assert_eq!(line.last(), Some(&(20.0, 100.0)));
        assert!(line.contains(&(0.0, 50.0)));
        // Flipped it is a closing brace, its point at the right.
        let mut flipped = m.clone();
        flipped.insert("flip".into(), json!(true));
        assert!(
            render::centerlines(&flipped)[0]
                .points
                .contains(&(20.0, 50.0))
        );
        // The callout's tail reaches its tip below the box.
        let c = panel_shape("callout", (0.0, 0.0, 100.0, 100.0))
            .unwrap()
            .params_map()
            .unwrap();
        let body = &render::centerlines(&c)[0].points;
        let lowest = body.iter().map(|p| p.1).fold(f64::MIN, f64::max);
        assert!((lowest - 100.0).abs() < 0.01, "{lowest}");
        // A tail moved to the right leaves the right side.
        let mut right = c.clone();
        right.insert("tail".into(), json!([1.5, 0.5]));
        let body = &render::centerlines(&right)[0].points;
        assert!(body.contains(&(150.0, 36.0)));
        // A wave of two periods crosses its axis at the ends and the middle.
        let w = panel_shape("sine", (0.0, 0.0, 200.0, 60.0))
            .unwrap()
            .params_map()
            .unwrap();
        let wave = &render::centerlines(&w)[0].points;
        assert_eq!(wave.first(), Some(&(0.0, 30.0)));
        let mid = wave[wave.len() / 2];
        assert!(
            (mid.0 - 100.0).abs() < 0.01 && (mid.1 - 30.0).abs() < 0.01,
            "{mid:?}"
        );
        // Mirrored, the wave starts down instead of up.
        let mirrored = transform_params(&w, &[1.0, 0.0, 0.0, -1.0, 0.0, 60.0]);
        assert_eq!(mirrored["amp"].as_f64(), Some(-30.0));
    }

    #[test]
    fn adjust_snaps_lines_and_grows_boxes() {
        let fit = panel_shape("line", (0.0, 0.0, 100.0, 0.0)).unwrap();
        let moved = adjust_shape(&fit, 100.0, 4.0);
        let pts = read_points(&moved.params_map().unwrap());
        assert_eq!(pts[1], (100.08, 0.0));
        let rect = panel_shape("rectangle", (0.0, 0.0, 100.0, 50.0)).unwrap();
        let grown = adjust_shape(&rect, 200.0, 80.0).params_map().unwrap();
        assert_eq!(
            (grown["w"].as_f64(), grown["h"].as_f64()),
            (Some(200.0), Some(80.0))
        );
        let circle = panel_shape("circle", (0.0, 0.0, 100.0, 100.0)).unwrap();
        let c = adjust_shape(&circle, 150.0, 50.0).params_map().unwrap();
        assert_eq!(c["rx"].as_f64(), Some(100.0));
    }
}
