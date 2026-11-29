// SPDX-License-Identifier: GPL-3.0-or-later

//! Measuring (PEN-21): lengths, angles, perimeters and areas at paper
//! scale, ruler poses and angle snapping, and labels with Western or
//! Eastern Arabic digits.

pub(crate) type P = (f64, f64);

/// Points per centimeter at paper scale.
pub const PT_PER_CM: f64 = 72.0 / 2.54;

/// A measurement result.
#[derive(Clone, Debug, PartialEq)]
pub struct Measurement {
    /// `length`, `angle`, `area` or `perimeter`.
    pub kind: String,
    /// Centimeters, degrees or square centimeters, after the scale.
    pub value: f64,
    /// Ready to show, for example `10.0 cm` or `20.0 cm²`.
    pub label: String,
}

/// Snaps a ruler angle to 0°, 15°, 30°, 45°, 60°, 90° (and so on around
/// the circle) when it is within 2°, otherwise rounds to 0.1° (PEN-21).
pub fn snap_ruler_angle(deg: f64) -> f64 {
    let d = deg.rem_euclid(360.0);
    let nearest = (d / 15.0).round() * 15.0;
    let out = if (d - nearest).abs() <= 2.0 {
        nearest
    } else {
        (d * 10.0).round() / 10.0
    };
    if out >= 360.0 { out - 360.0 } else { out }
}

pub fn polyline_length(pts: &[P]) -> f64 {
    pts.windows(2)
        .map(|w| (w[1].0 - w[0].0).hypot(w[1].1 - w[0].1))
        .sum()
}

pub fn polygon_area(pts: &[P]) -> f64 {
    let n = pts.len();
    if n < 3 {
        return 0.0;
    }
    ((0..n)
        .map(|i| {
            let (a, b) = (pts[i], pts[(i + 1) % n]);
            a.0 * b.1 - b.0 * a.1
        })
        .sum::<f64>()
        / 2.0)
        .abs()
}

fn one_decimal(v: f64) -> String {
    format!("{:.1}", (v * 10.0).round() / 10.0)
}

/// A length in pt as a measurement; `scale` is the drawing scale (100
/// for 1:100). Long scaled lengths switch to meters.
pub fn length(pt: f64, scale: f64) -> Measurement {
    let cm = pt / PT_PER_CM * scale.max(1e-9);
    let label = if cm >= 100.0 && scale > 1.0 {
        format!("{} m", one_decimal(cm / 100.0))
    } else {
        format!("{} cm", one_decimal(cm))
    };
    Measurement {
        kind: "length".into(),
        value: cm,
        label,
    }
}

/// An area in pt² and its perimeter in pt.
pub fn area(area_pt2: f64, perimeter_pt: f64, scale: f64) -> Measurement {
    let s = scale.max(1e-9);
    let cm2 = area_pt2 / (PT_PER_CM * PT_PER_CM) * s * s;
    let per = perimeter_pt / PT_PER_CM * s;
    Measurement {
        kind: "area".into(),
        value: cm2,
        label: format!("{} cm² · {} cm", one_decimal(cm2), one_decimal(per)),
    }
}

/// The angle between two directions, 0 to 180°.
pub fn angle_between(a: P, b: P) -> Measurement {
    let mut d = ((a.0 * b.1 - a.1 * b.0).atan2(a.0 * b.0 + a.1 * b.1))
        .to_degrees()
        .abs();
    if d > 180.0 {
        d = 360.0 - d;
    }
    Measurement {
        kind: "angle".into(),
        value: d,
        label: format!("{}°", one_decimal(d)),
    }
}

/// Replaces Western digits with Eastern Arabic ones (٠١٢٣٤٥٦٧٨٩) and the
/// decimal point with the Arabic decimal separator.
pub fn eastern_arabic_digits(s: &str) -> String {
    s.chars()
        .map(|c| match c {
            '0'..='9' => char::from_u32(0x0660 + (c as u32 - '0' as u32)).unwrap_or(c),
            '.' => '\u{066B}',
            c => c,
        })
        .collect()
}

/// A ruler, set square or protractor on the page (PEN-21). `x`, `y` is
/// where the measuring edge starts (the zero mark; the centre for the
/// protractor), `angle_deg` the direction of that edge. The body lies on
/// the side of positive local y ("below" the edge at 0°).
#[derive(Clone, Debug, PartialEq)]
pub struct RulerPose {
    /// `ruler`, `setsquare` or `protractor`.
    pub kind: String,
    pub x: f64,
    pub y: f64,
    pub angle_deg: f64,
    pub scale: f64,
}

/// The ruler: 30 cm long, 4 cm wide.
pub const RULER_LENGTH_CM: f64 = 30.0;
pub const RULER_WIDTH_CM: f64 = 4.0;
/// The set square (geodriehoek): a 16 cm long edge, its corner 8 cm away.
pub const SET_SQUARE_CM: f64 = 16.0;
/// The protractor: a half circle with an 8 cm radius.
pub const PROTRACTOR_RADIUS_CM: f64 = 8.0;

/// The edges a pen can draw along: straight edges as segments, and the
/// protractor's arc as center, radius, start angle and sweep (radians).
pub struct Edges {
    pub lines: Vec<(P, P)>,
    pub arcs: Vec<(P, f64, f64, f64)>,
}

/// A point of the tool in local centimetres, on the page.
fn placed(pose: &RulerPose) -> impl Fn(f64, f64) -> P {
    let (s, c) = pose.angle_deg.to_radians().sin_cos();
    let (x, y) = (pose.x, pose.y);
    move |lx: f64, ly: f64| {
        let (lx, ly) = (lx * PT_PER_CM, ly * PT_PER_CM);
        (x + lx * c - ly * s, y + lx * s + ly * c)
    }
}

/// The tool's body in page points, a closed polygon (#168): the apps draw
/// and hit-test exactly this, so the edges a stroke snaps to are the
/// edges on screen. The first two points are the measuring edge (for the
/// protractor: the ends of its straight edge).
pub fn outline(pose: &RulerPose) -> Vec<P> {
    let at = placed(pose);
    match pose.kind.as_str() {
        "setsquare" => vec![
            at(0.0, 0.0),
            at(SET_SQUARE_CM, 0.0),
            at(SET_SQUARE_CM / 2.0, SET_SQUARE_CM / 2.0),
        ],
        "protractor" => {
            let r = PROTRACTOR_RADIUS_CM;
            // The straight edge, then the arc back through positive y.
            let mut body = vec![at(-r, 0.0), at(r, 0.0)];
            body.extend((1..36).map(|i| {
                let a = std::f64::consts::PI * f64::from(i) / 36.0;
                at(r * a.cos(), r * a.sin())
            }));
            body
        }
        _ => vec![
            at(0.0, 0.0),
            at(RULER_LENGTH_CM, 0.0),
            at(RULER_LENGTH_CM, RULER_WIDTH_CM),
            at(0.0, RULER_WIDTH_CM),
        ],
    }
}

/// Whether a page point lies on the tool's body.
pub fn contains(body: &[P], p: P) -> bool {
    let mut inside = false;
    let n = body.len();
    for i in 0..n {
        let (a, b) = (body[i], body[(i + 1) % n]);
        if (a.1 > p.1) != (b.1 > p.1) && p.0 < a.0 + (p.1 - a.1) * (b.0 - a.0) / (b.1 - a.1) {
            inside = !inside;
        }
    }
    inside
}

/// The pose turned to `angle_deg` around the middle of the tool, so it
/// stays under the fingers that turn it.
pub fn turned(pose: &RulerPose, angle_deg: f64) -> RulerPose {
    let body = outline(pose);
    let n = body.len() as f64;
    let m = (
        body.iter().map(|p| p.0).sum::<f64>() / n,
        body.iter().map(|p| p.1).sum::<f64>() / n,
    );
    let d = (angle_deg - pose.angle_deg).to_radians();
    let (s, c) = d.sin_cos();
    let (vx, vy) = (pose.x - m.0, pose.y - m.1);
    RulerPose {
        x: m.0 + vx * c - vy * s,
        y: m.1 + vx * s + vy * c,
        angle_deg,
        ..pose.clone()
    }
}

/// The edges of the body a pen draws along: the ruler's two long edges,
/// the set square's three sides, the protractor's straight edge and arc.
pub fn edges(pose: &RulerPose) -> Edges {
    let at = placed(pose);
    match pose.kind.as_str() {
        "setsquare" => {
            let b = outline(pose);
            Edges {
                lines: vec![(b[0], b[1]), (b[1], b[2]), (b[2], b[0])],
                arcs: Vec::new(),
            }
        }
        "protractor" => {
            let r = PROTRACTOR_RADIUS_CM;
            let a = pose.angle_deg.to_radians();
            Edges {
                lines: vec![(at(-r, 0.0), at(r, 0.0))],
                arcs: vec![((pose.x, pose.y), r * PT_PER_CM, a, std::f64::consts::PI)],
            }
        }
        _ => Edges {
            lines: vec![
                (at(0.0, 0.0), at(RULER_LENGTH_CM, 0.0)),
                (at(0.0, RULER_WIDTH_CM), at(RULER_LENGTH_CM, RULER_WIDTH_CM)),
            ],
            arcs: Vec::new(),
        },
    }
}

/// The nearest point on the segment `a`-`b` and the distance to it.
fn project(p: P, a: P, b: P) -> (P, f64) {
    let (dx, dy) = (b.0 - a.0, b.1 - a.1);
    let len2 = dx * dx + dy * dy;
    if len2 < 1e-12 {
        return (a, (p.0 - a.0).hypot(p.1 - a.1));
    }
    let t = (((p.0 - a.0) * dx + (p.1 - a.1) * dy) / len2).clamp(0.0, 1.0);
    let q = (a.0 + t * dx, a.1 + t * dy);
    (q, (p.0 - q.0).hypot(p.1 - q.1))
}

/// Within this distance of an edge (4 mm) a stroke follows it.
pub const EDGE_SNAP: f64 = 4.0 * 72.0 / 25.4;

/// What a stroke drawn along a tool becomes.
#[derive(Clone, Debug, PartialEq)]
pub enum Ruled {
    /// A straight line from `a` to `b`.
    Line(P, P),
    /// An arc: center, radius, start angle and sweep (degrees).
    Arc(P, f64, f64, f64),
}

impl Ruled {
    /// The ruled stroke's centerline, for drawing it while the pen moves.
    pub fn centerline(&self) -> Vec<P> {
        match *self {
            Ruled::Line(a, b) => vec![a, b],
            Ruled::Arc(c, r, start, sweep) => {
                let n = ((sweep.abs() / 3.0).ceil() as usize).max(2);
                (0..=n)
                    .map(|i| {
                        let a = (start + sweep * i as f64 / n as f64).to_radians();
                        (c.0 + r * a.cos(), c.1 + r * a.sin())
                    })
                    .collect()
            }
        }
    }
}

/// Whether the stroke spans more along the edge `a`-`b` than across it.
fn runs_along(points: &[P], a: P, b: P) -> bool {
    let (dx, dy) = (b.0 - a.0, b.1 - a.1);
    let len = dx.hypot(dy);
    if len < 1e-9 {
        return false;
    }
    let (ux, uy) = (dx / len, dy / len);
    let (mut lo_t, mut hi_t, mut lo_n, mut hi_n) = (f64::MAX, f64::MIN, f64::MAX, f64::MIN);
    for p in points {
        let (px, py) = (p.0 - a.0, p.1 - a.1);
        let t = px * ux + py * uy;
        let n = -px * uy + py * ux;
        lo_t = lo_t.min(t);
        hi_t = hi_t.max(t);
        lo_n = lo_n.min(n);
        hi_n = hi_n.max(n);
    }
    hi_t - lo_t >= hi_n - lo_n
}

/// Snaps a stroke to a tool edge when it starts within 4 mm of that edge
/// and runs along it more than across it (ruler T1: a hand that drifts
/// away while drawing still gets the straight line; a stroke heading away
/// from the edge, like a letter written next to the ruler, stays as
/// drawn). The nearest such edge wins. The line runs along the edge from
/// where the stroke started to where it ended, kept on the edge. An arc
/// (the protractor) still needs most of the stroke near it.
pub fn rule(points: &[P], pose: &RulerPose) -> Option<Ruled> {
    if points.len() < 2 {
        return None;
    }
    let e = edges(pose);
    let near_share = |d: &dyn Fn(P) -> f64| {
        points.iter().filter(|p| d(**p) <= EDGE_SNAP).count() as f64 / points.len() as f64
    };
    let mut best: Option<(f64, Ruled)> = None;
    for (a, b) in &e.lines {
        let (pa, start_d) = project(points[0], *a, *b);
        if start_d <= EDGE_SNAP && runs_along(points, *a, *b) {
            let pb = project(points[points.len() - 1], *a, *b).0;
            if best.as_ref().is_none_or(|(d, _)| start_d < *d) {
                best = Some((start_d, Ruled::Line(pa, pb)));
            }
        }
    }
    for (c, r, from, span) in &e.arcs {
        let ang = |p: P| (p.1 - c.1).atan2(p.0 - c.0);
        // Only the drawn part of the circle guides the pen.
        let on_arc = |p: P| (ang(p) - from).rem_euclid(std::f64::consts::TAU) <= *span;
        let d = |p: P| {
            if on_arc(p) {
                ((p.0 - c.0).hypot(p.1 - c.1) - r).abs()
            } else {
                f64::INFINITY
            }
        };
        if near_share(&d) >= 0.8 {
            let mut sweep = 0.0;
            for w in points.windows(2) {
                let mut s = ang(w[1]) - ang(w[0]);
                while s > std::f64::consts::PI {
                    s -= std::f64::consts::TAU;
                }
                while s < -std::f64::consts::PI {
                    s += std::f64::consts::TAU;
                }
                sweep += s;
            }
            let near: Vec<f64> = points
                .iter()
                .map(|p| d(*p))
                .filter(|d| d.is_finite())
                .collect();
            let mean_d = near.iter().sum::<f64>() / near.len().max(1) as f64;
            if best.as_ref().is_none_or(|(m, _)| mean_d < *m) {
                best = Some((
                    mean_d,
                    Ruled::Arc(*c, *r, ang(points[0]).to_degrees(), sweep.to_degrees()),
                ));
            }
        }
    }
    best.map(|(_, r)| r)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn snapping_and_labels() {
        assert_eq!(snap_ruler_angle(44.0), 45.0);
        assert_eq!(snap_ruler_angle(37.5), 37.5);
        assert_eq!(snap_ruler_angle(-1.5), 0.0);
        assert_eq!(snap_ruler_angle(359.0), 0.0);
        assert_eq!(length(10.0 * PT_PER_CM, 1.0).label, "10.0 cm");
        assert_eq!(length(5.0 * PT_PER_CM, 100.0).label, "5.0 m");
        let a = area(20.0 * PT_PER_CM * PT_PER_CM, 18.0 * PT_PER_CM, 1.0);
        assert_eq!(a.label, "20.0 cm² · 18.0 cm");
        assert_eq!(eastern_arabic_digits("10.5 cm"), "١٠٫٥ cm");
        assert_eq!(angle_between((1.0, 0.0), (0.0, 1.0)).label, "90.0°");
    }

    #[test]
    fn strokes_follow_the_ruler() {
        let pose = RulerPose {
            kind: "ruler".into(),
            x: 100.0,
            y: 100.0,
            angle_deg: 0.0,
            scale: 1.0,
        };
        let wobbly: Vec<P> = (0..=50)
            .map(|i| {
                (
                    110.0 + f64::from(i) * 0.1 * PT_PER_CM * 2.0,
                    100.0 + (f64::from(i) * 0.7).sin() * 3.0,
                )
            })
            .collect();
        match rule(&wobbly, &pose) {
            Some(Ruled::Line(a, b)) => {
                assert_eq!(a.1, 100.0);
                assert_eq!(b.1, 100.0);
                assert!((polyline_length(&[a, b]) - 10.0 * PT_PER_CM).abs() < 1e-6);
            }
            other => panic!("{other:?}"),
        }
        let far: Vec<P> = wobbly.iter().map(|p| (p.0, p.1 + 30.0)).collect();
        assert!(rule(&far, &pose).is_none());
        // Started 3 mm off and drifting away while drawing (the owner's
        // feedback): still the line along the edge, from start to end.
        let drift: Vec<P> = (0..=50)
            .map(|i| {
                let x = 110.0 + f64::from(i) * 0.1 * PT_PER_CM * 2.0;
                (x, 100.0 - 3.0 * 72.0 / 25.4 - f64::from(i) * 0.5)
            })
            .collect();
        match rule(&drift, &pose) {
            Some(Ruled::Line(a, b)) => {
                assert_eq!(a.1, 100.0);
                assert_eq!(b.1, 100.0);
            }
            other => panic!("{other:?}"),
        }
        // Started near the edge but heading away from it, as a letter does:
        // left as drawn.
        let away: Vec<P> = (0..=30)
            .map(|i| (150.0 + f64::from(i) * 0.5, 98.0 - f64::from(i) * 2.0))
            .collect();
        assert!(rule(&away, &pose).is_none());
    }

    /// A hand-drawn stroke along `a`→`b`, `off` pt outside the body, with wobble.
    fn along(a: P, b: P, off: f64) -> Vec<P> {
        let (dx, dy) = (b.0 - a.0, b.1 - a.1);
        let len = dx.hypot(dy);
        let (ux, uy) = (dx / len, dy / len);
        (0..=60)
            .map(|i| {
                let t = 0.1 + 0.8 * f64::from(i) / 60.0;
                let w = off + (f64::from(i) * 0.7).sin() * 2.5;
                (a.0 + dx * t + uy * w, a.1 + dy * t - ux * w)
            })
            .collect()
    }

    fn ruled_line(points: &[P], pose: &RulerPose) -> (P, P) {
        match rule(points, pose) {
            Some(Ruled::Line(a, b)) => (a, b),
            other => panic!("not a line: {other:?}"),
        }
    }

    fn on_line(p: P, a: P, b: P) -> bool {
        let (_, d) = project(p, a, b);
        d < 1e-6
    }

    #[test]
    fn every_edge_of_the_drawn_body_guides_the_pen() {
        // #168: the apps draw the body from `outline`; a stroke along any
        // straight side of it (the ruler's far edge too) becomes a line on
        // that side.
        for kind in ["ruler", "setsquare"] {
            for angle in [0.0, 30.0, 135.0] {
                let pose = RulerPose {
                    kind: kind.into(),
                    x: 200.0,
                    y: 300.0,
                    angle_deg: angle,
                    scale: 1.0,
                };
                let body = outline(&pose);
                let n = body.len();
                let sides: Vec<(P, P)> = (0..n).map(|i| (body[i], body[(i + 1) % n])).collect();
                let long: Vec<&(P, P)> = sides
                    .iter()
                    .filter(|(a, b)| (b.0 - a.0).hypot(b.1 - a.1) > 5.0 * PT_PER_CM)
                    .collect();
                assert!(long.len() >= 2, "{kind}: {body:?}");
                for (a, b) in long {
                    // Outside the body: to the left of a→b when the outline runs clockwise on screen.
                    let stroke = along(*a, *b, -3.0);
                    let stroke = if stroke.iter().all(|p| !contains(&body, *p)) {
                        stroke
                    } else {
                        along(*a, *b, 3.0)
                    };
                    let (p, q) = ruled_line(&stroke, &pose);
                    assert!(
                        on_line(p, *a, *b) && on_line(q, *a, *b),
                        "{kind} {angle}°: {p:?} {q:?} not on {a:?}-{b:?}"
                    );
                }
            }
        }
    }

    #[test]
    fn the_line_turns_with_the_ruler() {
        let flat = RulerPose {
            kind: "ruler".into(),
            x: 100.0,
            y: 100.0,
            angle_deg: 0.0,
            scale: 1.0,
        };
        let turned = RulerPose {
            angle_deg: 30.0,
            ..flat.clone()
        };
        let edge = |pose: &RulerPose| {
            let b = outline(pose);
            (b[0], b[1])
        };
        let (a, b) = edge(&turned);
        let (p, q) = ruled_line(&along(a, b, -2.0), &turned);
        let deg = (q.1 - p.1).atan2(q.0 - p.0).to_degrees();
        assert!((deg - 30.0).abs() < 1e-6, "{deg}");
        // The same stroke with the ruler back at 0° is away from it.
        assert!(rule(&along(a, b, -2.0), &flat).is_none());
        let moved = RulerPose {
            x: 160.0,
            ..turned.clone()
        };
        assert!(rule(&along(a, b, -2.0), &moved).is_none());
    }

    #[test]
    fn strokes_away_from_the_tool_stay_as_drawn() {
        let pose = RulerPose {
            kind: "ruler".into(),
            x: 100.0,
            y: 100.0,
            angle_deg: 0.0,
            scale: 1.0,
        };
        let (a, b) = (outline(&pose)[0], outline(&pose)[1]);
        // Past the end of the ruler, on the line through its edge.
        let past: Vec<P> = along(a, b, -2.0)
            .iter()
            .map(|p| (p.0 + 40.0 * PT_PER_CM, p.1))
            .collect();
        assert!(rule(&past, &pose).is_none());
        // A centimetre away.
        assert!(rule(&along(a, b, -PT_PER_CM), &pose).is_none());
        // Across the ruler.
        let across: Vec<P> = (0..40)
            .map(|i| (300.0, 60.0 + f64::from(i) * 4.0))
            .collect();
        assert!(rule(&across, &pose).is_none());
    }

    #[test]
    fn the_protractor_rules_its_arc() {
        let pose = RulerPose {
            kind: "protractor".into(),
            x: 300.0,
            y: 300.0,
            angle_deg: 0.0,
            scale: 1.0,
        };
        let r = 8.0 * PT_PER_CM;
        // Along the arc on the body side, 2 pt outside.
        let arc: Vec<P> = (0..=40)
            .map(|i| {
                let a = (20.0 + f64::from(i) * 3.0_f64).to_radians();
                (300.0 + (r + 2.0) * a.cos(), 300.0 + (r + 2.0) * a.sin())
            })
            .collect();
        assert!(matches!(rule(&arc, &pose), Some(Ruled::Arc(..))));
        // The same circle on the other side, where there is no protractor.
        let other: Vec<P> = arc.iter().map(|p| (p.0, 600.0 - p.1)).collect();
        assert!(rule(&other, &pose).is_none());
    }

    #[test]
    fn turning_keeps_the_middle_in_place() {
        for kind in ["ruler", "setsquare", "protractor"] {
            let pose = RulerPose {
                kind: kind.into(),
                x: 100.0,
                y: 200.0,
                angle_deg: 10.0,
                scale: 1.0,
            };
            let middle = |p: &RulerPose| {
                let b = outline(p);
                let n = b.len() as f64;
                (
                    b.iter().map(|q| q.0).sum::<f64>() / n,
                    b.iter().map(|q| q.1).sum::<f64>() / n,
                )
            };
            let t = turned(&pose, 55.0);
            assert!((t.angle_deg - 55.0).abs() < 1e-9);
            let (m0, m1) = (middle(&pose), middle(&t));
            assert!(
                (m0.0 - m1.0).abs() < 1e-6 && (m0.1 - m1.1).abs() < 1e-6,
                "{kind}: {m0:?} {m1:?}"
            );
        }
    }
}
