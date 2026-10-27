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

/// A ruler, set square or protractor on the page (PEN-21). `x`, `y` is the
/// zero mark on the measuring edge, `angle_deg` the direction of that edge.
#[derive(Clone, Debug, PartialEq)]
pub struct RulerPose {
    /// `ruler`, `setsquare` or `protractor`.
    pub kind: String,
    pub x: f64,
    pub y: f64,
    pub angle_deg: f64,
    pub scale: f64,
}

/// The edges a pen can draw along: straight edges as segments, and the
/// protractor's arc as `(center, radius)`.
pub struct Edges {
    pub lines: Vec<(P, P)>,
    pub arcs: Vec<(P, f64)>,
}

/// Ruler length 30 cm; set square hypotenuse 16 cm (a geodriehoek);
/// protractor radius 6 cm. The tool lies on the side of positive local y.
pub fn edges(pose: &RulerPose) -> Edges {
    let a = pose.angle_deg.to_radians();
    let (s, c) = a.sin_cos();
    let at = |lx: f64, ly: f64| (pose.x + lx * c - ly * s, pose.y + lx * s + ly * c);
    let cm = PT_PER_CM;
    match pose.kind.as_str() {
        "setsquare" => Edges {
            lines: vec![
                (at(-8.0 * cm, 0.0), at(8.0 * cm, 0.0)),
                (at(-8.0 * cm, 0.0), at(0.0, 8.0 * cm)),
                (at(8.0 * cm, 0.0), at(0.0, 8.0 * cm)),
            ],
            arcs: Vec::new(),
        },
        "protractor" => Edges {
            lines: vec![(at(-6.0 * cm, 0.0), at(6.0 * cm, 0.0))],
            arcs: vec![((pose.x, pose.y), 6.0 * cm)],
        },
        _ => Edges {
            lines: vec![
                (at(0.0, 0.0), at(30.0 * cm, 0.0)),
                (at(0.0, 3.5 * cm), at(30.0 * cm, 3.5 * cm)),
            ],
            arcs: Vec::new(),
        },
    }
}

fn project(p: P, a: P, b: P) -> (P, f64) {
    let (dx, dy) = (b.0 - a.0, b.1 - a.1);
    let len2 = dx * dx + dy * dy;
    if len2 < 1e-12 {
        return (a, (p.0 - a.0).hypot(p.1 - a.1));
    }
    let t = ((p.0 - a.0) * dx + (p.1 - a.1) * dy) / len2;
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

/// Snaps a stroke to the nearest tool edge when most of it lies within
/// 4 mm of that edge.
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
        let share = near_share(&|p| project(p, *a, *b).1);
        if share >= 0.8 {
            let dir = (b.0 - a.0, b.1 - a.1);
            let len = dir.0.hypot(dir.1).max(1e-9);
            let t: Vec<f64> = points
                .iter()
                .map(|p| ((p.0 - a.0) * dir.0 + (p.1 - a.1) * dir.1) / len)
                .collect();
            let t0 = t[0];
            let t1 = t[t.len() - 1];
            let pa = (a.0 + dir.0 / len * t0, a.1 + dir.1 / len * t0);
            let pb = (a.0 + dir.0 / len * t1, a.1 + dir.1 / len * t1);
            let mean_d =
                points.iter().map(|p| project(*p, *a, *b).1).sum::<f64>() / points.len() as f64;
            if best.as_ref().is_none_or(|(d, _)| mean_d < *d) {
                best = Some((mean_d, Ruled::Line(pa, pb)));
            }
        }
    }
    for (c, r) in &e.arcs {
        let d = |p: P| ((p.0 - c.0).hypot(p.1 - c.1) - r).abs();
        if near_share(&d) >= 0.8 {
            let ang = |p: P| (p.1 - c.1).atan2(p.0 - c.0);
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
            let mean_d = points.iter().map(|p| d(*p)).sum::<f64>() / points.len() as f64;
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
    }
}
