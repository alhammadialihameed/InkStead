// SPDX-License-Identifier: GPL-3.0-or-later

//! The handles of a shape (PEN-33): the points of a polyline or curve, the
//! radius and sweep of an arc, the angle of a pie, a wave's amplitude,
//! wavelength and periods, a callout's tail and the radius of each corner.
//! The apps draw the handles where the core puts them and send drags back;
//! the core returns the changed shape, so every platform edits alike.
//!
//! Handle positions are in the shape's own coordinates (its `shape`
//! fields), before the stroke's `transform`.

use std::f64::consts::PI;

use serde_json::{Map, Value, json};

use super::render::{self, callout_tail, fillet, read_radii, sharp_corners, sine_periods};
use super::{P, ShapeFit, f, is_box_kind, points_value, r2, r4, read_points};

/// How far inside a corner its radius handle sits when the corner is
/// sharp, in pt: clear of the corner itself, where the selection box has
/// its own handles.
pub const CORNER_INSET_PT: f64 = 14.0;

/// A pie's angle snaps to 5 % steps (PEN-33).
pub const PIE_STEP_PERCENT: f64 = 5.0;

/// One handle: its id (`p0`, `p1`, … for points, `c0`, … for corners,
/// otherwise `start`, `end`, `radius`, `angle`, `amp`, `wavelength`,
/// `tail`) and where it is drawn.
#[derive(Clone, Debug, PartialEq)]
pub struct Handle {
    pub id: String,
    pub x: f64,
    pub y: f64,
}

/// What a drag shows next to the pen (PEN-33): nothing, a pie's share in
/// percent ("62 % · 38 %"), a corner's radius in pt ("Corner 40") or a
/// wave's periods.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum HandleValue {
    None,
    Percent,
    CornerRadius,
    Periods,
}

impl HandleValue {
    pub fn as_str(self) -> &'static str {
        match self {
            HandleValue::None => "none",
            HandleValue::Percent => "percent",
            HandleValue::CornerRadius => "cornerRadius",
            HandleValue::Periods => "periods",
        }
    }
}

/// The shape after a handle moved, with the value to show while dragging.
#[derive(Clone, Debug, PartialEq)]
pub struct HandleDrag {
    pub fit: ShapeFit,
    pub value_kind: HandleValue,
    pub value: f64,
}

fn kind_of(m: &Map<String, Value>) -> &str {
    m.get("type").and_then(Value::as_str).unwrap_or("")
}

fn handle(id: impl Into<String>, p: P) -> Handle {
    Handle {
        id: id.into(),
        x: p.0,
        y: p.1,
    }
}

fn polar(c: P, r: f64, deg: f64) -> P {
    let a = deg.to_radians();
    (c.0 + r * a.cos(), c.1 + r * a.sin())
}

/// Where a wave's handles are: the first crest, the end of the first
/// wave on the axis, and the end.
fn sine_frame(m: &Map<String, Value>) -> Option<(P, P, f64, f64, P, P)> {
    let pts = read_points(m);
    if pts.len() < 2 {
        return None;
    }
    let (a, b) = (pts[0], pts[pts.len() - 1]);
    let len = (b.0 - a.0).hypot(b.1 - a.1);
    if len < 1e-9 {
        return None;
    }
    let u = ((b.0 - a.0) / len, (b.1 - a.1) / len);
    let n = (u.1, -u.0);
    Some((a, b, len, sine_periods(m), u, n))
}

/// The corner radius handles' positions: on each corner's bisector, at the
/// middle of its rounding, pulled in by [`CORNER_INSET_PT`].
fn corner_handles(m: &Map<String, Value>) -> Vec<Handle> {
    let corners = sharp_corners(m);
    let n = corners.len();
    if n < 3 {
        return Vec::new();
    }
    let radii = read_radii(m).unwrap_or_else(|| initial_radii(m, n));
    (0..n)
        .filter_map(|i| {
            let (prev, c, next) = (corners[(i + n - 1) % n], corners[i], corners[(i + 1) % n]);
            let (bis, half) = bisector(prev, c, next)?;
            let r = radii.get(i).copied().unwrap_or(0.0);
            let r = fillet(prev, c, next, r).map_or(0.0, |fl| fl.r);
            let d = r * (1.0 / half.sin() - 1.0) + CORNER_INSET_PT;
            Some(handle(format!("c{i}"), (c.0 + bis.0 * d, c.1 + bis.1 * d)))
        })
        .collect()
}

/// A rounded rectangle without `radii` keeps its one radius `r` on every
/// corner until a corner is dragged.
fn initial_radii(m: &Map<String, Value>, n: usize) -> Vec<f64> {
    let r = if kind_of(m) == "roundedRectangle" {
        f(m, "r", 0.0)
    } else {
        0.0
    };
    vec![r; n]
}

/// The inward unit bisector at corner `c` and half its angle.
fn bisector(prev: P, c: P, next: P) -> Option<(P, f64)> {
    let (ax, ay) = (prev.0 - c.0, prev.1 - c.1);
    let (bx, by) = (next.0 - c.0, next.1 - c.1);
    let (la, lb) = (ax.hypot(ay), bx.hypot(by));
    if la < 1e-9 || lb < 1e-9 {
        return None;
    }
    let (ua, ub) = ((ax / la, ay / la), (bx / lb, by / lb));
    let theta = (ua.0 * ub.0 + ua.1 * ub.1).clamp(-1.0, 1.0).acos();
    if !(1e-3..PI - 1e-3).contains(&theta) {
        return None;
    }
    let bis = (ua.0 + ub.0, ua.1 + ub.1);
    let l = bis.0.hypot(bis.1);
    Some(((bis.0 / l, bis.1 / l), theta / 2.0))
}

/// Marks the `shape` JSON of a stroke whose transform is more than a move: its handles would be in
/// the wrong place, so it has none.
pub const TRANSFORMED: &str = "transformed";

/// Whether a transform only moves (no turn, mirror or scale).
pub fn is_translation(t: &[f64; 6]) -> bool {
    const EPS: f64 = 1e-6;
    (t[0] - 1.0).abs() < EPS && t[1].abs() < EPS && t[2].abs() < EPS && (t[3] - 1.0).abs() < EPS
}

fn transformed(m: &Map<String, Value>) -> bool {
    m.get(TRANSFORMED).and_then(Value::as_bool) == Some(true)
}

/// Every handle of a shape, in a fixed order; none for a turned, mirrored or scaled one.
pub fn handles(m: &Map<String, Value>) -> Vec<Handle> {
    if transformed(m) {
        return Vec::new();
    }
    let kind = kind_of(m);
    let mut out = Vec::new();
    match kind {
        "polyline" | "polygon" | "curve" => {
            for (i, p) in read_points(m).into_iter().enumerate() {
                out.push(handle(format!("p{i}"), p));
            }
        }
        "arc" => {
            let c = (f(m, "cx", 0.0), f(m, "cy", 0.0));
            let r = f(m, "r", 1.0).abs();
            let (start, sweep) = (f(m, "start", 0.0), f(m, "sweep", 90.0));
            out.push(handle("start", polar(c, r, start)));
            out.push(handle("end", polar(c, r, start + sweep)));
            out.push(handle("radius", polar(c, r, start + sweep / 2.0)));
        }
        "pie" => {
            let c = (f(m, "cx", 0.0), f(m, "cy", 0.0));
            let r = f(m, "r", 1.0).abs();
            let (start, sweep) = (f(m, "start", -90.0), f(m, "sweep", 270.0));
            out.push(handle("angle", polar(c, r, start + sweep)));
            out.push(handle("radius", polar(c, r, start + sweep / 2.0)));
        }
        "sine" => {
            if let Some((a, b, len, periods, u, n)) = sine_frame(m) {
                let amp = f(m, "amp", 10.0);
                let wl = len / periods;
                let crest = (
                    a.0 + u.0 * wl / 4.0 + n.0 * amp,
                    a.1 + u.1 * wl / 4.0 + n.1 * amp,
                );
                out.push(handle("amp", crest));
                out.push(handle("wavelength", (a.0 + u.0 * wl, a.1 + u.1 * wl)));
                out.push(handle("end", b));
            }
        }
        "callout" => {
            if let Some(tip) = box_point(m, callout_tail(m)) {
                out.push(handle("tail", tip));
            }
        }
        _ => {}
    }
    if render::has_corner_radii(kind) {
        out.extend(corner_handles(m));
    }
    out
}

/// The handle within `r` pt of a point, the nearest one first.
pub fn handle_at(m: &Map<String, Value>, x: f64, y: f64, r: f64) -> Option<String> {
    handles(m)
        .into_iter()
        .map(|h| ((h.x - x).hypot(h.y - y), h.id))
        .filter(|(d, _)| *d <= r)
        .min_by(|a, b| a.0.total_cmp(&b.0))
        .map(|(_, id)| id)
}

/// The box of a box shape: `x`, `y`, `w`, `h`, the rotation (radians) and
/// whether it is mirrored.
fn box_frame(m: &Map<String, Value>) -> Option<(f64, f64, f64, f64, f64, bool)> {
    if !is_box_kind(kind_of(m)) {
        return None;
    }
    Some((
        f(m, "x", 0.0),
        f(m, "y", 0.0),
        f(m, "w", 1.0).abs().max(0.01),
        f(m, "h", 1.0).abs().max(0.01),
        f(m, "rot", 0.0).to_radians(),
        m.get("flip").and_then(Value::as_bool).unwrap_or(false),
    ))
}

/// A point given in box fractions, on the page.
fn box_point(m: &Map<String, Value>, t: P) -> Option<P> {
    let (x, y, w, h, rot, flip) = box_frame(m)?;
    let c = (x + w / 2.0, y + h / 2.0);
    let mut dx = x + t.0 * w - c.0;
    let dy = y + t.1 * h - c.1;
    if flip {
        dx = -dx;
    }
    let (s, co) = rot.sin_cos();
    Some((c.0 + dx * co - dy * s, c.1 + dx * s + dy * co))
}

/// A page point in box fractions (the inverse of [`box_point`]).
fn box_fraction(m: &Map<String, Value>, p: P) -> Option<P> {
    let (x, y, w, h, rot, flip) = box_frame(m)?;
    let c = (x + w / 2.0, y + h / 2.0);
    let (s, co) = (-rot).sin_cos();
    let (dx, dy) = (p.0 - c.0, p.1 - c.1);
    let mut lx = dx * co - dy * s;
    let ly = dx * s + dy * co;
    if flip {
        lx = -lx;
    }
    Some(((lx + w / 2.0) / w, (ly + h / 2.0) / h))
}

fn deg_of(c: P, p: P) -> f64 {
    (p.1 - c.1).atan2(p.0 - c.0).to_degrees()
}

/// Moves handle `id` to `(x, y)`. `all` is the held finger (PEN-31) on a
/// corner: every corner takes the same radius. `None` for a handle the
/// shape doesn't have.
pub fn drag(m: &Map<String, Value>, id: &str, x: f64, y: f64, all: bool) -> Option<HandleDrag> {
    if transformed(m) {
        return None;
    }
    let kind = kind_of(m);
    let mut out = m.clone();
    let p = (x, y);
    let mut value_kind = HandleValue::None;
    let mut value = 0.0;
    if let Some(i) = id.strip_prefix('p') {
        let i: usize = i.parse().ok()?;
        let mut pts = read_points(m);
        if !matches!(kind, "polyline" | "polygon" | "curve") || i >= pts.len() {
            return None;
        }
        pts[i] = (r2(x), r2(y));
        out.insert("points".into(), points_value(&pts));
    } else if let Some(i) = id.strip_prefix('c') {
        let i: usize = i.parse().ok()?;
        let corners = sharp_corners(m);
        let n = corners.len();
        if i >= n {
            return None;
        }
        let (prev, c, next) = (corners[(i + n - 1) % n], corners[i], corners[(i + 1) % n]);
        let (bis, half) = bisector(prev, c, next)?;
        let along = (p.0 - c.0) * bis.0 + (p.1 - c.1) * bis.1 - CORNER_INSET_PT;
        let mut r = (along.max(0.0) / (1.0 / half.sin() - 1.0).max(1e-6)).round();
        // No larger than the corner can take.
        if let Some(fl) = fillet(prev, c, next, r) {
            r = fl.r.floor().min(r);
        }
        let mut radii = read_radii(m).unwrap_or_else(|| initial_radii(m, n));
        radii.resize(n, 0.0);
        if all {
            radii = vec![r; n];
        } else {
            radii[i] = r;
        }
        out.insert(
            "radii".into(),
            Value::Array(radii.iter().map(|v| json!(r2(*v))).collect()),
        );
        value_kind = HandleValue::CornerRadius;
        value = r;
    } else {
        match (kind, id) {
            ("arc", "start" | "end") => {
                let c = (f(m, "cx", 0.0), f(m, "cy", 0.0));
                let (start, sweep) = (f(m, "start", 0.0), f(m, "sweep", 90.0));
                let a = deg_of(c, p);
                let (new_start, new_sweep) = if id == "end" {
                    (start, turn_towards(start, a, sweep))
                } else {
                    let end = start + sweep;
                    let s = turn_towards(end, a, -sweep);
                    (end + s, -s)
                };
                out.insert("start".into(), json!(r2(new_start)));
                out.insert("sweep".into(), json!(r2(new_sweep)));
            }
            ("arc" | "pie", "radius") => {
                let c = (f(m, "cx", 0.0), f(m, "cy", 0.0));
                out.insert("r".into(), json!(r2((x - c.0).hypot(y - c.1).max(1.0))));
            }
            ("pie", "angle") => {
                let c = (f(m, "cx", 0.0), f(m, "cy", 0.0));
                let start = f(m, "start", -90.0);
                let sweep = f(m, "sweep", 270.0);
                let dir = if sweep < 0.0 { -1.0 } else { 1.0 };
                // The share turned from the start in the pie's direction,
                // 0 to 100 %, snapped to 5 %.
                let turned = (dir * (deg_of(c, p) - start)).rem_euclid(360.0);
                let mut pct = (turned / 3.6 / PIE_STEP_PERCENT).round() * PIE_STEP_PERCENT;
                if pct <= 0.0 {
                    // Past the start: a full pie when the old one was over
                    // half, an empty sliver's minimum otherwise.
                    pct = if sweep.abs() > 180.0 {
                        100.0
                    } else {
                        PIE_STEP_PERCENT
                    };
                }
                out.insert("sweep".into(), json!(r2(dir * pct * 3.6)));
                value_kind = HandleValue::Percent;
                value = pct;
            }
            ("sine", "amp" | "wavelength" | "end") => {
                let (a, _b, len, periods, u, n) = sine_frame(m)?;
                let (dx, dy) = (x - a.0, y - a.1);
                match id {
                    "amp" => {
                        out.insert("amp".into(), json!(r2(dx * n.0 + dy * n.1)));
                    }
                    "wavelength" => {
                        // The waves keep their count; the axis grows.
                        let wl = (dx * u.0 + dy * u.1).max(2.0);
                        let end = (a.0 + u.0 * wl * periods, a.1 + u.1 * wl * periods);
                        out.insert(
                            "points".into(),
                            points_value(&[(r2(a.0), r2(a.1)), (r2(end.0), r2(end.1))]),
                        );
                    }
                    _ => {
                        // The waves keep their length; the end adds or
                        // drops quarter waves and turns the axis.
                        let wl = len / periods;
                        let reach = dx.hypot(dy).max(wl / 4.0);
                        let new_periods = ((reach / wl) * 4.0).round().max(1.0) / 4.0;
                        let dir = (dx / dx.hypot(dy).max(1e-9), dy / dx.hypot(dy).max(1e-9));
                        let l = wl * new_periods;
                        let end = (a.0 + dir.0 * l, a.1 + dir.1 * l);
                        out.insert(
                            "points".into(),
                            points_value(&[(r2(a.0), r2(a.1)), (r2(end.0), r2(end.1))]),
                        );
                        out.insert("periods".into(), json!(new_periods));
                        value_kind = HandleValue::Periods;
                        value = new_periods;
                    }
                }
            }
            ("callout", "tail") => {
                let t = box_fraction(m, p)?;
                // As fine as panel_shape writes it, so a dragged tail lands where the finger is.
                out.insert("tail".into(), json!([r4(t.0), r4(t.1)]));
            }
            _ => return None,
        }
    }
    Some(HandleDrag {
        fit: ShapeFit::from_params(out),
        value_kind,
        value,
    })
}

/// The sweep from `from` (degrees) to angle `to`, turning the same way as
/// `old` and never more than a whole turn.
fn turn_towards(from: f64, to: f64, old: f64) -> f64 {
    let ccw = (to - from).rem_euclid(360.0);
    let s = if old >= 0.0 { ccw } else { ccw - 360.0 };
    if s.abs() < 1.0 {
        // On the start: keep the old direction's full turn small, not zero.
        return if old >= 0.0 { 1.0 } else { -1.0 };
    }
    s.clamp(-360.0, 360.0)
}

/// The share of a pie in percent (for the label when it is selected).
pub fn pie_percent(m: &Map<String, Value>) -> f64 {
    (f(m, "sweep", 270.0).abs() / 360.0 * 100.0).clamp(0.0, 100.0)
}

#[cfg(test)]
mod tests {
    use super::super::panel_shape;
    use super::*;

    fn params(kind: &str) -> Map<String, Value> {
        panel_shape(kind, (100.0, 100.0, 200.0, 120.0))
            .unwrap()
            .params_map()
            .unwrap()
    }

    fn handle_of(m: &Map<String, Value>, id: &str) -> Handle {
        handles(m).into_iter().find(|h| h.id == id).unwrap()
    }

    #[test]
    fn point_shapes_have_a_handle_per_point_and_move_it() {
        for kind in ["polyline", "polygon", "curve"] {
            let m = params(kind);
            let n = read_points(&m).len();
            let hs = handles(&m);
            assert_eq!(
                hs.iter().filter(|h| h.id.starts_with('p')).count(),
                n,
                "{kind}"
            );
            let d = drag(&m, "p1", 150.0, 50.0, false).unwrap();
            let moved = read_points(&d.fit.params_map().unwrap());
            assert_eq!(moved[1], (150.0, 50.0), "{kind}");
            assert!(drag(&m, &format!("p{n}"), 0.0, 0.0, false).is_none());
        }
    }

    #[test]
    fn arc_handles_change_the_sweep_and_the_radius() {
        let m = params("arc");
        let c = (f(&m, "cx", 0.0), f(&m, "cy", 0.0));
        let r = f(&m, "r", 0.0);
        // The end handle moved a quarter turn on: the sweep follows.
        let end = handle_of(&m, "end");
        assert!(((end.x - c.0).hypot(end.y - c.1) - r).abs() < 0.05);
        let out = drag(&m, "radius", c.0, c.1 - 2.0 * r, false).unwrap();
        let o = out.fit.params_map().unwrap();
        assert!((f(&o, "r", 0.0) - 2.0 * r).abs() < 0.05);
        assert_eq!(f(&o, "sweep", 0.0), f(&m, "sweep", 0.0));
        let start = f(&m, "start", 0.0);
        let target = polar(c, r, start + 90.0);
        let s = drag(&m, "end", target.0, target.1, false).unwrap();
        let sweep = f(&s.fit.params_map().unwrap(), "sweep", 0.0);
        assert!((sweep.abs() - 90.0).abs() < 0.1, "sweep {sweep}");
    }

    #[test]
    fn the_pie_angle_snaps_to_five_percent_and_shows_it() {
        let m = params("pie");
        let c = (f(&m, "cx", 0.0), f(&m, "cy", 0.0));
        let r = f(&m, "r", 0.0);
        // 62 % of the way round from the top: snapped to 60 %.
        let p = polar(c, r, -90.0 + 0.62 * 360.0);
        let d = drag(&m, "angle", p.0, p.1, false).unwrap();
        assert_eq!(d.value_kind, HandleValue::Percent);
        assert_eq!(d.value, 60.0);
        let o = d.fit.params_map().unwrap();
        assert_eq!(f(&o, "sweep", 0.0), 216.0);
        assert_eq!(pie_percent(&o), 60.0);
        // 63 % snaps to 65 %.
        let p = polar(c, r, -90.0 + 0.63 * 360.0);
        assert_eq!(drag(&m, "angle", p.0, p.1, false).unwrap().value, 65.0);
    }

    #[test]
    fn wave_handles_set_amplitude_wavelength_and_periods() {
        let m = params("sine");
        let periods = sine_periods(&m);
        assert_eq!(periods, 2.0);
        let amp = handle_of(&m, "amp");
        // The crest is a quarter wave in, one amplitude up.
        assert_eq!((amp.x, amp.y), (125.0, 100.0));
        let a = drag(&m, "amp", 125.0, 130.0, false).unwrap();
        assert_eq!(f(&a.fit.params_map().unwrap(), "amp", 0.0), 30.0);
        // A longer first wave keeps two waves: the axis grows.
        let w = drag(&m, "wavelength", 250.0, 160.0, false).unwrap();
        let pts = read_points(&w.fit.params_map().unwrap());
        assert_eq!(pts[1], (400.0, 160.0));
        // The end adds quarter waves of the same length.
        let e = drag(&m, "end", 375.0, 160.0, false).unwrap();
        assert_eq!(e.value_kind, HandleValue::Periods);
        assert_eq!(e.value, 2.75);
    }

    #[test]
    fn the_callout_tail_tip_follows_the_handle_and_turns_with_the_box() {
        let mut m = params("callout");
        let tip = handle_of(&m, "tail");
        let d = drag(&m, "tail", tip.x + 40.0, tip.y + 10.0, false).unwrap();
        let moved = handle_of(&d.fit.params_map().unwrap(), "tail");
        assert!((moved.x - tip.x - 40.0).abs() < 0.5 && (moved.y - tip.y - 10.0).abs() < 0.5);
        // Turned a quarter: the tip turns with the box, and dragging it back
        // gives the same fractions.
        m.insert("rot".into(), json!(90));
        let turned = handle_of(&m, "tail");
        let back = drag(&m, "tail", turned.x, turned.y, false).unwrap();
        let t = callout_tail(&back.fit.params_map().unwrap());
        let t0 = callout_tail(&m);
        assert!((t.0 - t0.0).abs() < 0.01 && (t.1 - t0.1).abs() < 0.01);
    }

    /// A dragged callout tail lands where the finger is, not on the nearest 1 % of the box.
    #[test]
    fn a_dragged_callout_tail_lands_where_the_finger_is() {
        let m = params("callout");
        let tip = handle_of(&m, "tail");
        let (x, y) = (tip.x + 3.3, tip.y + 1.7);
        let d = drag(&m, "tail", x, y, false).unwrap();
        let moved = handle_of(&d.fit.params_map().unwrap(), "tail");
        assert!(
            (moved.x - x).abs() < 0.05 && (moved.y - y).abs() < 0.05,
            "{moved:?} for ({x}, {y})"
        );
    }

    #[test]
    fn each_corner_takes_its_own_radius_and_a_held_finger_sets_all() {
        let m = params("rectangle");
        let hs: Vec<Handle> = handles(&m)
            .into_iter()
            .filter(|h| h.id.starts_with('c'))
            .collect();
        assert_eq!(hs.len(), 4);
        // The top left handle sits on the diagonal, inset from the corner.
        let tl = &hs[0];
        assert!((tl.x - 100.0 - CORNER_INSET_PT / 2f64.sqrt()).abs() < 0.01);
        // Dragged in along the diagonal: radius 40 on that corner only.
        let k = 1.0 / (PI / 4.0).sin() - 1.0;
        let along = 40.0 * k + CORNER_INSET_PT;
        let p = (100.0 + along / 2f64.sqrt(), 100.0 + along / 2f64.sqrt());
        let d = drag(&m, "c0", p.0, p.1, false).unwrap();
        assert_eq!(d.value_kind, HandleValue::CornerRadius);
        assert_eq!(d.value, 40.0);
        let o = d.fit.params_map().unwrap();
        assert_eq!(read_radii(&o).unwrap(), vec![40.0, 0.0, 0.0, 0.0]);
        // The handle moved to the middle of the rounding.
        let moved = handle_of(&o, "c0");
        assert!((moved.x - p.0).abs() < 0.6, "{moved:?} {p:?}");
        // With the held finger every corner gets it.
        let all = drag(
            &m,
            "c2",
            300.0 - along / 2f64.sqrt(),
            220.0 - along / 2f64.sqrt(),
            true,
        )
        .unwrap();
        assert_eq!(
            read_radii(&all.fit.params_map().unwrap()).unwrap(),
            vec![40.0; 4]
        );
        // A radius bigger than the corner can take is made to fit.
        let huge = drag(&m, "c0", 300.0, 220.0, false).unwrap();
        assert!(huge.value <= 60.0, "{}", huge.value);
    }

    #[test]
    fn triangles_stars_and_polygons_have_corner_handles_too() {
        for (kind, n) in [
            ("triangle", 3),
            ("star", 10),
            ("pentagon", 5),
            ("polygon", 4),
        ] {
            let m = params(kind);
            let c = handles(&m).iter().filter(|h| h.id.starts_with('c')).count();
            assert_eq!(c, n, "{kind}");
        }
        assert!(handles(&params("circle")).is_empty());
        assert!(handle_at(&params("circle"), 0.0, 0.0, 10.0).is_none());
    }

    #[test]
    fn handle_at_finds_the_nearest() {
        let m = params("polyline");
        let h = handle_of(&m, "p2");
        assert_eq!(handle_at(&m, h.x + 5.0, h.y, 22.0).as_deref(), Some("p2"));
        assert_eq!(handle_at(&m, h.x + 50.0, h.y + 50.0, 22.0), None);
    }
}
