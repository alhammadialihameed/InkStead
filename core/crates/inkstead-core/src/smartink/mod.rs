// SPDX-License-Identifier: GPL-3.0-or-later

//! Smart Ink (PEN-12, PEN-25, PEN-27): scribble detection, lines and words
//! found from the gaps between strokes, straightening onto the template,
//! reflowing a paragraph and the geometric Restyle. No handwriting
//! recognition: everything works on stroke geometry, so any script works,
//! and Arabic reflows right to left.

use crate::ink::InkPoint;
use crate::ink::geometry::{self, Transform};

pub(crate) type P = (f64, f64);

/// A stroke as Smart Ink sees it: its box and centerline in page
/// coordinates.
#[derive(Clone, Debug)]
pub struct Ink {
    pub bbox: [f64; 4],
    pub points: Vec<P>,
}

/// A word: strokes whose boxes are closer than a word gap.
#[derive(Clone, Debug, PartialEq)]
pub struct Word {
    /// Indices into the input list.
    pub members: Vec<usize>,
    pub bbox: [f64; 4],
}

/// A line of handwriting, words in left to right order.
#[derive(Clone, Debug, PartialEq)]
pub struct Line {
    pub words: Vec<Word>,
    pub bbox: [f64; 4],
    /// Writing angle, radians (clockwise on the page is positive).
    pub angle: f64,
    /// A point on the baseline (its left end).
    pub origin: P,
}

fn union(a: [f64; 4], b: [f64; 4]) -> [f64; 4] {
    [
        a[0].min(b[0]),
        a[1].min(b[1]),
        a[2].max(b[2]),
        a[3].max(b[3]),
    ]
}

fn median(mut v: Vec<f64>) -> Option<f64> {
    if v.is_empty() {
        return None;
    }
    v.sort_by(f64::total_cmp);
    Some(v[v.len() / 2])
}

fn rot(p: P, a: f64) -> P {
    let (s, c) = a.sin_cos();
    (p.0 * c - p.1 * s, p.0 * s + p.1 * c)
}

fn bbox_of(points: &[P]) -> [f64; 4] {
    let mut b = [f64::MAX, f64::MAX, f64::MIN, f64::MIN];
    for p in points {
        b = union(b, [p.0, p.1, p.0, p.1]);
    }
    b
}

/// The dominant writing angle of a set of points: the rotation that makes
/// the horizontal projection sharpest (rows of writing line up), searched
/// in 0.25° steps within ±20°.
pub fn dominant_angle(items: &[Ink]) -> f64 {
    let pts: Vec<P> = items
        .iter()
        .flat_map(|i| i.points.iter().copied())
        .collect();
    if pts.len() < 3 {
        return 0.0;
    }
    let heights: Vec<f64> = items.iter().map(|i| i.bbox[3] - i.bbox[1]).collect();
    let bin = (median(heights).unwrap_or(10.0) / 4.0).max(1.0);
    let mut best = (f64::MIN, 0.0);
    for k in -80i32..=80 {
        let a = f64::from(k) * 0.25f64.to_radians();
        let mut hist = std::collections::HashMap::<i64, f64>::new();
        for p in &pts {
            let y = rot(*p, -a).1;
            *hist.entry((y / bin).floor() as i64).or_default() += 1.0;
        }
        let score: f64 = hist.values().map(|v| v * v).sum();
        // Prefer the smaller angle on a tie, so straight text stays put.
        let score = score - f64::from(k.abs()) * 1e-9;
        if score > best.0 {
            best = (score, a);
        }
    }
    best.1
}

/// Splits strokes into lines and words. `angle` is the writing angle
/// (see [`dominant_angle`]); lines are found in the rotated frame.
pub fn segment(items: &[Ink], angle: f64) -> Vec<Line> {
    if items.is_empty() {
        return Vec::new();
    }
    // Boxes in the frame where writing is horizontal.
    let boxes: Vec<[f64; 4]> = items
        .iter()
        .map(|i| {
            let pts: Vec<P> = i.points.iter().map(|p| rot(*p, -angle)).collect();
            if pts.is_empty() {
                i.bbox
            } else {
                bbox_of(&pts)
            }
        })
        .collect();
    let h_med = median(boxes.iter().map(|b| (b[3] - b[1]).max(1.0)).collect()).unwrap_or(10.0);
    let mut order: Vec<usize> = (0..items.len()).collect();
    order.sort_by(|&a, &b| {
        let ca = (boxes[a][1] + boxes[a][3]) / 2.0;
        let cb = (boxes[b][1] + boxes[b][3]) / 2.0;
        ca.total_cmp(&cb).then(a.cmp(&b))
    });
    // Lines: a stroke joins the line whose vertical band holds its center.
    let mut lines: Vec<(Vec<usize>, f64, f64)> = Vec::new();
    for i in order {
        let b = boxes[i];
        let c = (b[1] + b[3]) / 2.0;
        let found = lines
            .iter_mut()
            .find(|(_, top, bottom)| c >= *top - 0.15 * h_med && c <= *bottom + 0.15 * h_med);
        match found {
            Some(line) => {
                // Small marks (dots, accents) do not stretch the band.
                if b[3] - b[1] > 0.4 * h_med {
                    line.1 = line.1.min(c - 0.3 * h_med);
                    line.2 = line.2.max(c + 0.3 * h_med);
                }
                line.0.push(i);
            }
            None => lines.push((vec![i], c - 0.5 * h_med, c + 0.5 * h_med)),
        }
    }
    let mut out = Vec::new();
    for (members, _, _) in lines {
        let mut members = members;
        members.sort_by(|&a, &b| boxes[a][0].total_cmp(&boxes[b][0]).then(a.cmp(&b)));
        let line_h = median(
            members
                .iter()
                .map(|&i| (boxes[i][3] - boxes[i][1]).max(1.0))
                .collect(),
        )
        .unwrap_or(h_med);
        let gap = (0.4 * line_h).max(3.0);
        let mut words: Vec<(Vec<usize>, [f64; 4])> = Vec::new();
        for i in members {
            match words.last_mut() {
                Some((m, b)) if boxes[i][0] - b[2] < gap => {
                    m.push(i);
                    *b = union(*b, boxes[i]);
                }
                _ => words.push((vec![i], boxes[i])),
            }
        }
        let words: Vec<Word> = words
            .into_iter()
            .map(|(members, _)| {
                let bbox = members
                    .iter()
                    .map(|&i| items[i].bbox)
                    .reduce(union)
                    .unwrap_or([0.0; 4]);
                Word { members, bbox }
            })
            .collect();
        let all: Vec<usize> = words.iter().flat_map(|w| w.members.clone()).collect();
        let (line_angle, origin) = baseline(items, &all, angle);
        let bbox = words
            .iter()
            .map(|w| w.bbox)
            .reduce(union)
            .unwrap_or([0.0; 4]);
        out.push(Line {
            words,
            bbox,
            angle: line_angle,
            origin,
        });
    }
    out
}

/// The baseline of a line: in the rotated frame, the line through the
/// lower edge of the writing (the 80th percentile of each slice), fitted
/// with least squares. Returns the angle and the left end in page
/// coordinates.
pub fn baseline(items: &[Ink], members: &[usize], angle: f64) -> (f64, P) {
    let pts: Vec<P> = members
        .iter()
        .flat_map(|&i| items[i].points.iter().map(|p| rot(*p, -angle)))
        .collect();
    if pts.len() < 2 {
        let p = pts.first().copied().unwrap_or((0.0, 0.0));
        return (angle, rot(p, angle));
    }
    let b = bbox_of(&pts);
    let width = (b[2] - b[0]).max(1e-6);
    let bins = ((width / 6.0).ceil() as usize).clamp(2, 64);
    let mut slices: Vec<Vec<f64>> = vec![Vec::new(); bins];
    for p in &pts {
        let k = (((p.0 - b[0]) / width * bins as f64) as usize).min(bins - 1);
        slices[k].push(p.1);
    }
    let mut xs = Vec::new();
    let mut ys = Vec::new();
    for (k, mut s) in slices.into_iter().enumerate() {
        if s.len() < 2 {
            continue;
        }
        s.sort_by(f64::total_cmp);
        let y = s[((s.len() - 1) as f64 * 0.8).round() as usize];
        xs.push(b[0] + (k as f64 + 0.5) * width / bins as f64);
        ys.push(y);
    }
    if xs.len() < 2 {
        return (angle, rot((b[0], b[3]), angle));
    }
    let n = xs.len() as f64;
    let mx = xs.iter().sum::<f64>() / n;
    let my = ys.iter().sum::<f64>() / n;
    let sxx: f64 = xs.iter().map(|x| (x - mx).powi(2)).sum();
    let sxy: f64 = xs.iter().zip(&ys).map(|(x, y)| (x - mx) * (y - my)).sum();
    let slope = if sxx > 1e-9 { sxy / sxx } else { 0.0 };
    let local_origin = (b[0], my + slope * (b[0] - mx));
    (angle + slope.atan(), rot(local_origin, angle))
}

/// Template line positions (y, pt) a baseline can snap to.
pub fn template_lines(template: &str, height: f64) -> Vec<f64> {
    use crate::template::{GRID_SPACING, LINE_SPACING, LINE_TOP};
    let (start, step) = match crate::template::normalize(template) {
        "lined" => (LINE_TOP, LINE_SPACING),
        "grid" | "dotted" => (GRID_SPACING, GRID_SPACING),
        _ => return Vec::new(),
    };
    let end = if height.is_finite() { height } else { 1e6 };
    let mut out = Vec::new();
    let mut y = start;
    while y < end - 1e-6 {
        out.push(y);
        y += step;
    }
    out
}

/// The transform that straightens a line: rotate it level about its
/// baseline origin, then move the baseline onto the nearest template line
/// (or keep its height on a blank page).
pub fn straighten_transform(line: &Line, lines_y: &[f64]) -> Transform {
    let o = line.origin;
    let a = -line.angle;
    let (s, c) = a.sin_cos();
    // Rotation about o: p' = R (p - o) + o.
    let mut m: Transform = [
        c,
        s,
        -s,
        c,
        o.0 - c * o.0 + s * o.1,
        o.1 - s * o.0 - c * o.1,
    ];
    if let Some(target) = lines_y
        .iter()
        .copied()
        .min_by(|a, b| (a - o.1).abs().total_cmp(&(b - o.1).abs()))
        && (target - o.1).abs() < 0.6 * crate::template::LINE_SPACING
    {
        m[5] += target - o.1;
    }
    m
}

/// Where each word goes when a paragraph is reflowed to `width`: a
/// translation per word, in reading order. Lines keep their spacing, words
/// keep their size and the median gap between them. With `rtl` words run
/// from the right edge.
pub fn reflow(lines: &[Line], width: f64, rtl: bool) -> Vec<(Word, Transform)> {
    let words: Vec<&Word> = lines
        .iter()
        .flat_map(|l| {
            let mut w: Vec<&Word> = l.words.iter().collect();
            if rtl {
                w.reverse();
            }
            w
        })
        .collect();
    if words.is_empty() {
        return Vec::new();
    }
    let area = lines
        .iter()
        .map(|l| l.bbox)
        .reduce(union)
        .unwrap_or([0.0; 4]);
    let mut gaps = Vec::new();
    for l in lines {
        for w in l.words.windows(2) {
            gaps.push((w[1].bbox[0] - w[0].bbox[2]).max(0.0));
        }
    }
    let heights: Vec<f64> = words.iter().map(|w| w.bbox[3] - w.bbox[1]).collect();
    let gap = median(gaps)
        .unwrap_or(0.5 * median(heights.clone()).unwrap_or(10.0))
        .max(2.0);
    let mut pitches = Vec::new();
    for w in lines.windows(2) {
        pitches.push(w[1].origin.1 - w[0].origin.1);
    }
    let tallest = heights.iter().copied().fold(0.0, f64::max);
    let pitch = median(pitches).unwrap_or(0.0).max(tallest + 2.0);
    let width = width.max(
        words
            .iter()
            .map(|w| w.bbox[2] - w.bbox[0])
            .fold(0.0, f64::max),
    );
    let base0 = lines[0].origin.1;
    let (left, right) = (area[0], area[0] + width);
    let start_right = if rtl { area[2] } else { right };
    let line_left = if rtl { start_right - width } else { left };
    let mut out = Vec::new();
    let mut row = 0.0;
    let mut cursor = if rtl { start_right } else { line_left };
    let mut in_row = 0;
    // Each word's baseline: the baseline of the line it came from.
    let word_base = |w: &Word| -> f64 {
        lines
            .iter()
            .find(|l| l.words.contains(w))
            .map(|l| l.origin.1)
            .unwrap_or(w.bbox[3])
    };
    for w in words {
        let ww = w.bbox[2] - w.bbox[0];
        let fits = if rtl {
            cursor - ww >= line_left - 1e-6
        } else {
            cursor + ww <= line_left + width + 1e-6
        };
        if in_row > 0 && !fits {
            row += 1.0;
            cursor = if rtl { start_right } else { line_left };
            in_row = 0;
        }
        let new_left = if rtl { cursor - ww } else { cursor };
        let dx = new_left - w.bbox[0];
        let dy = base0 + row * pitch - word_base(w);
        out.push((w.clone(), [1.0, 0.0, 0.0, 1.0, dx, dy]));
        cursor = if rtl {
            new_left - gap
        } else {
            new_left + ww + gap
        };
        in_row += 1;
    }
    out
}

/// Is this stroke a scribble (PEN-12): at least four direction changes
/// back and forth over the same stretch, within 800 ms, in a narrow
/// zigzag. Whether it covers ink is checked by the caller.
pub fn is_scribble(points: &[InkPoint]) -> bool {
    let pts: Vec<P> = points.iter().map(|p| (p.x_pt(), p.y_pt())).collect();
    if pts.len() < 10 {
        return false;
    }
    let n = pts.len() as f64;
    let c = (
        pts.iter().map(|p| p.0).sum::<f64>() / n,
        pts.iter().map(|p| p.1).sum::<f64>() / n,
    );
    let (mut sxx, mut syy, mut sxy) = (0.0, 0.0, 0.0);
    for p in &pts {
        let (dx, dy) = (p.0 - c.0, p.1 - c.1);
        sxx += dx * dx;
        syy += dy * dy;
        sxy += dx * dy;
    }
    let a = 0.5 * (2.0 * sxy).atan2(sxx - syy);
    let u = (a.cos(), a.sin());
    let v = (-u.1, u.0);
    let s: Vec<f64> = pts.iter().map(|p| p.0 * u.0 + p.1 * u.1).collect();
    let t: Vec<f64> = pts.iter().map(|p| p.0 * v.0 + p.1 * v.1).collect();
    let (smin, smax) = s
        .iter()
        .fold((f64::MAX, f64::MIN), |(lo, hi), x| (lo.min(*x), hi.max(*x)));
    let extent = smax - smin;
    if extent < 6.0 {
        return false;
    }
    // Direction changes along the main axis, with hysteresis.
    let hyst = 0.3 * extent;
    let mut legs: Vec<(usize, usize)> = Vec::new();
    let mut dir = 0.0;
    let mut start = 0;
    let mut ext_i = 0;
    for i in 1..s.len() {
        if dir == 0.0 {
            if (s[i] - s[0]).abs() > hyst {
                dir = (s[i] - s[0]).signum();
                ext_i = i;
            }
            continue;
        }
        if (s[i] - s[ext_i]) * dir > 0.0 {
            ext_i = i;
        } else if (s[ext_i] - s[i]) * dir > hyst {
            legs.push((start, ext_i));
            start = ext_i;
            ext_i = i;
            dir = -dir;
        }
    }
    legs.push((start, ext_i));
    let reversals = legs.len().saturating_sub(1);
    if reversals < 4 {
        return false;
    }
    // Back and forth over the same stretch: legs span most of the extent.
    let spans: Vec<f64> = legs.iter().map(|&(a, b)| (s[b] - s[a]).abs()).collect();
    if median(spans.clone()).unwrap_or(0.0) < 0.55 * extent {
        return false;
    }
    // Narrow: little sideways travel per leg compared with its length.
    let (tmin, tmax) = t
        .iter()
        .fold((f64::MAX, f64::MIN), |(lo, hi), x| (lo.min(*x), hi.max(*x)));
    let per_leg = (tmax - tmin) / legs.len() as f64;
    if per_leg > 0.35 * median(spans).unwrap_or(0.0) {
        return false;
    }
    // Four direction changes within 800 ms (when times are known).
    let times: Vec<i32> = legs.iter().map(|&(_, b)| points[b].t).collect();
    if times.windows(2).any(|w| w[1] > w[0]) {
        let quick = times.windows(4).any(|w| w[3] - w[0] <= 800);
        if !quick {
            return false;
        }
    }
    true
}

/// The convex hull of points (monotone chain), counterclockwise.
pub fn convex_hull(points: &[P]) -> Vec<P> {
    let mut pts = points.to_vec();
    pts.sort_by(|a, b| a.0.total_cmp(&b.0).then(a.1.total_cmp(&b.1)));
    pts.dedup();
    if pts.len() < 3 {
        return pts;
    }
    let cross = |o: P, a: P, b: P| (a.0 - o.0) * (b.1 - o.1) - (a.1 - o.1) * (b.0 - o.0);
    let mut lower: Vec<P> = Vec::new();
    for p in &pts {
        while lower.len() >= 2 && cross(lower[lower.len() - 2], lower[lower.len() - 1], *p) <= 0.0 {
            lower.pop();
        }
        lower.push(*p);
    }
    let mut upper: Vec<P> = Vec::new();
    for p in pts.iter().rev() {
        while upper.len() >= 2 && cross(upper[upper.len() - 2], upper[upper.len() - 1], *p) <= 0.0 {
            upper.pop();
        }
        upper.push(*p);
    }
    lower.pop();
    upper.pop();
    lower.extend(upper);
    lower
}

/// Share of a polyline's length inside a polygon.
pub fn share_inside(line: &[P], poly: &[P]) -> f64 {
    if line.len() < 2 {
        return if line
            .first()
            .is_some_and(|p| geometry::point_in_polygon(*p, poly))
        {
            1.0
        } else {
            0.0
        };
    }
    let mut total = 0.0;
    let mut inside = 0.0;
    for w in line.windows(2) {
        let l = (w[1].0 - w[0].0).hypot(w[1].1 - w[0].1);
        total += l;
        // Long segments are checked in pieces of about 2 pt.
        let k = ((l / 2.0).ceil() as usize).clamp(1, 256);
        for j in 0..k {
            let t = (j as f64 + 0.5) / k as f64;
            let m = (
                w[0].0 + (w[1].0 - w[0].0) * t,
                w[0].1 + (w[1].1 - w[0].1) * t,
            );
            if geometry::point_in_polygon(m, poly) {
                inside += l / k as f64;
            }
        }
    }
    if total < 1e-9 { 0.0 } else { inside / total }
}

/// Geometric Restyle of one word (PEN-27): `amount` in 0..=1 of the way to
/// a level baseline, the target letter height, and smooth lines. Returns
/// the new points of each stroke, page coordinates.
pub fn restyle_word(
    strokes: &[Vec<P>],
    angle: f64,
    origin: P,
    height: f64,
    target_height: f64,
    dx: f64,
    amount: f64,
) -> Vec<Vec<P>> {
    let a = amount.clamp(0.0, 1.0);
    let turn = -angle * a;
    let scale = 1.0 + a * (target_height / height.max(1e-6) - 1.0);
    strokes
        .iter()
        .map(|pts| {
            let n = pts.len();
            let smooth: Vec<P> = (0..n)
                .map(|i| {
                    if i == 0 || i + 1 == n {
                        return pts[i];
                    }
                    let lo = i.saturating_sub(2);
                    let hi = (i + 2).min(n - 1);
                    let k = (hi - lo + 1) as f64;
                    let avg = (
                        pts[lo..=hi].iter().map(|p| p.0).sum::<f64>() / k,
                        pts[lo..=hi].iter().map(|p| p.1).sum::<f64>() / k,
                    );
                    (
                        pts[i].0 + a * 0.6 * (avg.0 - pts[i].0),
                        pts[i].1 + a * 0.6 * (avg.1 - pts[i].1),
                    )
                })
                .collect();
            smooth
                .into_iter()
                .map(|p| {
                    let r = rot((p.0 - origin.0, p.1 - origin.1), turn);
                    (origin.0 + r.0 * scale + dx * a, origin.1 + r.1 * scale)
                })
                .collect()
        })
        .collect()
}

#[cfg(test)]
pub(crate) mod tests {
    use super::*;
    use crate::shapes::recognize::tests::{Rng, ink, word_fixtures};

    /// A line of synthetic handwriting with its baseline at y = 0 before
    /// rotation: one stroke per word.
    pub(crate) fn written_line(
        rng: &mut Rng,
        words: usize,
        origin: P,
        angle_deg: f64,
        rtl: bool,
    ) -> Vec<Vec<P>> {
        let a = angle_deg.to_radians();
        let mut x = 0.0;
        let mut out = Vec::new();
        for _ in 0..words {
            let letters = 2 + (rng.next() * 5.0) as usize;
            let mut pts = Vec::new();
            for _ in 0..letters {
                for s in 0..=10 {
                    let t = f64::from(s) / 10.0;
                    let y = -8.0 * (std::f64::consts::PI * t).sin().abs();
                    pts.push((x + t * 6.0, y));
                }
                x += 6.0;
            }
            x += rng.range(6.0, 10.0);
            out.push(pts);
        }
        let total = x;
        out.into_iter()
            .map(|pts| {
                pts.into_iter()
                    .map(|p| {
                        let px = if rtl { total - p.0 } else { p.0 };
                        let r = rot((px, p.1), a);
                        (origin.0 + r.0, origin.1 + r.1)
                    })
                    .collect()
            })
            .collect()
    }

    fn inks(strokes: &[Vec<P>]) -> Vec<Ink> {
        strokes
            .iter()
            .map(|p| Ink {
                bbox: bbox_of(p),
                points: p.clone(),
            })
            .collect()
    }

    #[test]
    fn straighten_levels_within_half_a_degree() {
        let mut rng = Rng::new(3);
        for angle in [-7.0, -3.0, 2.5, 6.0] {
            let strokes = written_line(&mut rng, 6, (80.0, 200.0), angle, false);
            let items = inks(&strokes);
            let a = dominant_angle(&items);
            let lines = segment(&items, a);
            assert_eq!(lines.len(), 1, "angle {angle}");
            assert_eq!(lines[0].words.len(), 6);
            let m = straighten_transform(&lines[0], &[]);
            // The true baseline points (y = 0 before rotation) end up level.
            let base: Vec<P> = strokes
                .iter()
                .flat_map(|s| s.iter().step_by(11).map(|p| geometry::apply(&m, *p)))
                .collect();
            let first = base[0];
            let last = base[base.len() - 1];
            let got = (last.1 - first.1).atan2(last.0 - first.0).to_degrees();
            assert!(got.abs() < 0.5, "angle {angle}: left {got}°");
        }
    }

    #[test]
    fn reflow_never_overlaps() {
        let mut rng = Rng::new(5);
        for rtl in [false, true] {
            let mut strokes = Vec::new();
            for l in 0..3 {
                strokes.extend(written_line(
                    &mut rng,
                    5,
                    (60.0, 120.0 + 30.0 * f64::from(l)),
                    0.0,
                    rtl,
                ));
            }
            let items = inks(&strokes);
            let lines = segment(&items, 0.0);
            assert_eq!(lines.len(), 3);
            for width in [120.0, 200.0, 400.0] {
                let placed = reflow(&lines, width, rtl);
                assert_eq!(placed.len(), 15);
                let boxes: Vec<[f64; 4]> = placed
                    .iter()
                    .map(|(w, m)| {
                        [
                            w.bbox[0] + m[4],
                            w.bbox[1] + m[5],
                            w.bbox[2] + m[4],
                            w.bbox[3] + m[5],
                        ]
                    })
                    .collect();
                for i in 0..boxes.len() {
                    for j in i + 1..boxes.len() {
                        let (a, b) = (boxes[i], boxes[j]);
                        let overlap = a[0] < b[2] - 1e-6
                            && b[0] < a[2] - 1e-6
                            && a[1] < b[3] - 1e-6
                            && b[1] < a[3] - 1e-6;
                        assert!(!overlap, "rtl {rtl} width {width}: {a:?} {b:?}");
                    }
                }
            }
        }
    }

    fn zigzag(n: usize, span: f64, step: f64, ms: u32) -> Vec<InkPoint> {
        let mut pts = Vec::new();
        for leg in 0..n {
            for k in 0..=10u32 {
                let t = f64::from(k) / 10.0;
                let x = if leg % 2 == 0 {
                    t * span
                } else {
                    span - t * span
                };
                let y = leg as f64 * step + t * step;
                let i = leg as u32 * 11 + k;
                pts.push(InkPoint::new(100.0 + x, 100.0 + y, i * ms));
            }
        }
        pts
    }

    #[test]
    fn scribbles_and_words() {
        assert!(is_scribble(&zigzag(7, 60.0, 1.5, 8)));
        // Too slow: 7 legs over several seconds.
        assert!(!is_scribble(&zigzag(7, 60.0, 1.5, 60)));
        // Too few changes.
        assert!(!is_scribble(&zigzag(3, 60.0, 1.5, 8)));
        // Not narrow: legs far apart, like a big "w" or "m".
        assert!(!is_scribble(&zigzag(6, 20.0, 20.0, 8)));
        for (i, w) in word_fixtures().iter().enumerate() {
            assert!(!is_scribble(&ink(w)), "word {i} looked like a scribble");
        }
    }

    #[test]
    fn hull_and_share() {
        let hull = convex_hull(&[
            (0.0, 0.0),
            (10.0, 0.0),
            (10.0, 10.0),
            (0.0, 10.0),
            (5.0, 5.0),
        ]);
        assert_eq!(hull.len(), 4);
        assert!((share_inside(&[(-10.0, 5.0), (10.0, 5.0)], &hull) - 0.5).abs() < 0.01);
    }
}
