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
//! | `curve` | `points`: the curve passes through every point |
//! | `polygon` | `points`, `closed` |
//! | `arc` | `cx`, `cy`, `r`, `start`, `sweep` |
//! | `circle`, `ellipse` | `cx`, `cy`, `rx`, `ry`, `rot` |
//! | every other panel shape | `x`, `y`, `w`, `h`, `rot`, and `r` (corner radius of `roundedRectangle`), `n` and `inner` (`star`) |

pub mod recognize;
pub mod render;

use serde_json::{Map, Value, json};

pub(crate) type P = (f64, f64);

/// The shapes of the shape panel, in panel order (PEN-19).
pub const PANEL: [&str; 24] = [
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
    "speechBubble",
    "cylinder",
    "cube",
    "axes",
];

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
    let (x, y, w, h) = rect;
    let (x0, y0) = (x.min(x + w), y.min(y + h));
    let (aw, ah) = (w.abs(), h.abs());
    let params = match kind {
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
        "line" | "arrow" | "doubleArrow" | "curvedArrow" | "curve" => {
            let mut pts = read_points(&m);
            if pts.len() >= 2 {
                let last = pts.len() - 1;
                let end = if kind == "curve" || kind == "curvedArrow" {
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
        "arc" => {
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
        }
        "circle" | "ellipse" | "arc" => {
            let c = apply((f(m, "cx", 0.0), f(m, "cy", 0.0)));
            out.insert("cx".into(), json!(r2(c.0)));
            out.insert("cy".into(), json!(r2(c.1)));
            if kind == "arc" {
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
