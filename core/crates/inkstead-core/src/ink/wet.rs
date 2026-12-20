// SPDX-License-Identifier: GPL-3.0-or-later

//! Wet ink: the outline of the stroke the pen is drawing, kept up to date
//! per touch event with work that does not grow with the stroke (#190).
//!
//! The outline is exactly [`geometry::outline_local`] of the points so far,
//! plus the points the platform predicts. Most of it can no longer change
//! as the pen moves on: smoothing, speed and the kept centerline points only
//! look back, the pressure median and the joins look one point ahead, and
//! the fountain pen's tapers reach a fixed length from the ends. The parts
//! that are final ("settled") are kept here; each event recomputes only the
//! tail after them.
//!
//! Settled parts go to the app as pieces: closed polygons that never change,
//! drawn once. The rest is the live polygon, which replaces the previous one
//! on every event. Filled with the nonzero rule, the pieces and the live
//! polygon together cover what the whole outline covers; each piece and the
//! live polygon overlap the one before by one centerline point, so no seam
//! shows between them. Draw them in one opaque color and apply the stroke's
//! opacity to the group, so the overlaps don't show either.

use super::geometry::{
    self, Node, P, Sample, Side, Taper, dist, end_cap, end_sides, join, keep, start_cap,
    start_sides,
};
use super::{InkPoint, StrokeStyle};

/// Settled centerline points per piece.
const PIECE: usize = 32;

/// What changed since the last event.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct WetUpdate {
    /// Drop the pieces received so far: the stroke turned out to have
    /// pressure after all, so its settled part changed. Rare.
    pub restart: bool,
    /// A new piece that is final, or empty: draw it and keep it until the
    /// pen lifts.
    pub piece: Vec<P>,
    /// The rest of the stroke, replacing the previous live polygon.
    pub live: Vec<P>,
}

/// The stroke the pen is drawing.
pub struct WetOutline {
    style: StrokeStyle,
    flat: bool,
    alpha: f64,
    formula: u32,
    lag_cap: f64,
    /// Position of the newest point, for merging points at the same spot.
    last_pos: Option<(i32, i32)>,
    // Per sample: the merged sample, its filtered speed and its smoothed
    // position. Only the newest sample can still change (by a merge).
    s: Vec<Sample>,
    speed: Vec<f64>,
    cur: Vec<P>,
    /// Whether any sample has pressure.
    known: bool,
    /// Kept centerline points of every sample but the newest, with their
    /// arc length. They never change, except that the last may still go.
    kept: Vec<(P, usize)>,
    along: Vec<f64>,
    /// Settled nodes: their radius is final.
    nodes: Vec<Node>,
    /// Settled side points.
    lside: Vec<P>,
    rside: Vec<P>,
    /// `(lside.len(), rside.len())` after each node's side points, for the
    /// nodes whose side points are settled.
    marks: Vec<(usize, usize)>,
    /// Where the next piece and the live polygon start: a node and its first
    /// left and right side points. `None` before the first piece; then they
    /// start at the beginning, with the start cap.
    from: Option<(usize, usize, usize)>,
    /// The pieces sent so far are no longer right.
    restart: bool,
    /// Tests: every point so far, to check each node against the whole stroke.
    #[cfg(test)]
    debug_all: Option<Vec<InkPoint>>,
}

/// One side of the outline: the settled points and the tail after them.
struct TailSide<'a> {
    base: &'a [P],
    tail: Vec<P>,
}

impl Side for TailSide<'_> {
    fn tip(&self) -> Option<P> {
        self.tail.last().or(self.base.last()).copied()
    }

    fn add(&mut self, p: P) {
        self.tail.push(p);
    }
}

impl WetOutline {
    pub fn new(style: &StrokeStyle) -> Self {
        WetOutline {
            style: style.clone(),
            flat: geometry::flat_ends(&style.tool),
            alpha: geometry::smoothing_alpha(style),
            formula: style.brush.formula,
            lag_cap: geometry::smoothing_lag_cap(style),
            last_pos: None,
            s: Vec::new(),
            speed: Vec::new(),
            cur: Vec::new(),
            known: false,
            kept: Vec::new(),
            along: Vec::new(),
            nodes: Vec::new(),
            lside: Vec::new(),
            rside: Vec::new(),
            marks: Vec::new(),
            from: None,
            restart: false,
            #[cfg(test)]
            debug_all: None,
        }
    }

    /// Adds the points the pen gave since the last call and returns what
    /// changed. `predicted` points are drawn this once and not kept.
    pub fn add(&mut self, points: &[InkPoint], predicted: &[InkPoint]) -> WetUpdate {
        self.update(points, predicted, None)
    }

    fn push(&mut self, p: &InkPoint) {
        if self.last_pos == Some((p.x, p.y)) {
            if let Some(s) = self.s.last_mut() {
                s.merge(p);
            }
            if !self.known && p.pressure_fraction().is_some() {
                self.unsettle();
            }
            return;
        }
        self.last_pos = Some((p.x, p.y));
        let s = Sample::of(p);
        match (self.s.last(), self.speed.last(), self.cur.last()) {
            (Some(prev), Some(&speed), Some(&cur)) => {
                self.speed.push(geometry::speed_step(speed, prev, &s));
                self.cur.push(geometry::smooth(
                    cur,
                    &s,
                    self.alpha,
                    self.formula,
                    self.lag_cap,
                ));
            }
            _ => {
                self.speed.push(0.0);
                self.cur.push(s.at());
            }
        }
        self.s.push(s);
        if !self.known && s.pressure.is_some() {
            self.unsettle();
        }
        // The sample before the newest one is followed by another now, so
        // its smoothed point is never the last one.
        if self.s.len() >= 2 {
            let i = self.s.len() - 2;
            let before = self.kept.len();
            keep(&mut self.kept, self.cur[i], i, false);
            if self.kept.len() > before {
                let k = self.kept.len() - 1;
                let step = if k == 0 {
                    0.0
                } else {
                    dist(self.kept[k].0, self.kept[k - 1].0)
                };
                let total = self.along.last().copied().unwrap_or(0.0);
                self.along.push(if k == 0 { 0.0 } else { total + step });
            }
        }
    }

    /// The stroke has pressure after all: everything settled depended on
    /// the simulated pressure.
    fn unsettle(&mut self) {
        self.known = true;
        self.nodes.clear();
        self.lside.clear();
        self.rside.clear();
        self.marks.clear();
        self.from = None;
        self.restart = true;
    }

    fn update(
        &mut self,
        points: &[InkPoint],
        predicted: &[InkPoint],
        whole: Option<&mut Vec<P>>,
    ) -> WetUpdate {
        for p in points {
            self.push(p);
        }
        #[cfg(test)]
        if let Some(all) = &mut self.debug_all {
            all.extend_from_slice(points);
        }
        let mut update = WetUpdate {
            restart: std::mem::take(&mut self.restart),
            ..WetUpdate::default()
        };
        if self.s.is_empty() {
            return update;
        }

        // The newest sample and the predicted ones: the samples that can
        // still change.
        let real = self.s.len();
        let base = real - 1;
        let mut ts = vec![self.s[base]];
        let mut tspeed = vec![self.speed[base]];
        let mut tcur = vec![self.cur[base]];
        let mut last_pos = self.last_pos;
        let with_pressure = |s: &[Sample]| s.iter().any(|s| s.pressure.is_some());
        for p in predicted {
            if last_pos == Some((p.x, p.y)) {
                if let Some(s) = ts.last_mut() {
                    s.merge(p);
                }
                continue;
            }
            last_pos = Some((p.x, p.y));
            let s = Sample::of(p);
            let (prev, speed, cur) = (
                ts[ts.len() - 1],
                tspeed[tspeed.len() - 1],
                tcur[tcur.len() - 1],
            );
            tspeed.push(geometry::speed_step(speed, &prev, &s));
            tcur.push(geometry::smooth(
                cur,
                &s,
                self.alpha,
                self.formula,
                self.lag_cap,
            ));
            ts.push(s);
        }
        if !self.known && with_pressure(&ts) {
            // Predicted pressure on a stroke without any: a guess not worth
            // redrawing the settled part for. Draw without the prediction.
            ts.truncate(1);
            ts[0] = self.s[base];
            tspeed.truncate(1);
            tcur.truncate(1);
        }
        let n_samples = base + ts.len();
        let sample = |i: usize| if i < base { &self.s[i] } else { &ts[i - base] };
        let speed = |i: usize| {
            if i < base {
                self.speed[i]
            } else {
                tspeed[i - base]
            }
        };
        let cur = |i: usize| {
            if i < base {
                self.cur[i]
            } else {
                tcur[i - base]
            }
        };
        let known = self.known;
        let pressure = |i: usize| {
            if known {
                if i == 0 || i + 1 == n_samples {
                    sample(i).raw_pressure()
                } else {
                    geometry::median3(
                        sample(i - 1).raw_pressure(),
                        sample(i).raw_pressure(),
                        sample(i + 1).raw_pressure(),
                    )
                }
            } else {
                geometry::simulated_pressure(speed(i))
            }
        };

        // The kept centerline points from two before the first unsettled
        // node on, with the tail's smoothed points and the raw last point.
        let settled = self.nodes.len();
        let first = settled.saturating_sub(2).min(self.kept.len());
        let mut kept: Vec<(P, usize)> = self.kept[first..].to_vec();
        let raw_last = sample(n_samples - 1).at();
        let mut tail: Vec<(P, usize)> = (base..n_samples).map(|i| (cur(i), i)).collect();
        if dist(cur(n_samples - 1), raw_last) > 1e-9 {
            tail.push((raw_last, n_samples - 1));
        }
        let count = tail.len();
        for (j, (p, i)) in tail.into_iter().enumerate() {
            keep(&mut kept, p, i, j + 1 == count);
        }
        let mut along: Vec<f64> = Vec::with_capacity(kept.len());
        for k in 0..kept.len() {
            along.push(if k == 0 {
                self.along.get(first).copied().unwrap_or(0.0)
            } else {
                along[k - 1] + dist(kept[k].0, kept[k - 1].0)
            });
        }
        let n = first + kept.len();
        let total = along.last().copied().unwrap_or(0.0);
        let taper = Taper::new(&self.style, total);
        let roll0 = sample(0).roll;
        let fresh: Vec<Node> = (settled..n)
            .map(|k| {
                let j = k - first;
                let (c, i) = kept[j];
                Node {
                    c,
                    r: geometry::radius(
                        &self.style,
                        sample(i),
                        roll0,
                        pressure(i),
                        speed(i),
                        || geometry::direction_at(&kept, j),
                        along[j],
                        &taper,
                    ),
                }
            })
            .collect();
        let node = |k: usize| {
            if k < settled {
                self.nodes[k]
            } else {
                fresh[k - settled]
            }
        };

        match n {
            0 => return update,
            1 => {
                update.live = geometry::dot(node(0), self.flat);
                if let Some(whole) = whole {
                    *whole = update.live.clone();
                }
                return update;
            }
            _ => {}
        }

        // Side points of the nodes that are not settled yet.
        let joined = self.marks.len();
        let mut l = TailSide {
            base: &self.lside,
            tail: Vec::new(),
        };
        let mut r = TailSide {
            base: &self.rside,
            tail: Vec::new(),
        };
        let mut marks: Vec<(usize, usize)> = Vec::with_capacity(n - joined);
        for k in joined..n {
            if k == 0 {
                start_sides(&mut l, &mut r, node(0), node(1));
            } else if k + 1 < n {
                join(&mut l, &mut r, node(k - 1), node(k), node(k + 1));
            } else {
                end_sides(&mut l, &mut r, node(n - 2), node(n - 1));
            }
            marks.push((l.tail.len(), r.tail.len()));
        }
        let (tl, tr) = (l.tail, r.tail);
        let (first_two, last_two) = ((node(0), node(1)), (node(n - 2), node(n - 1)));

        if let Some(whole) = whole {
            #[cfg(test)]
            if let Some(all) = &self.debug_all {
                let mut all = all.clone();
                all.extend_from_slice(predicted);
                let expected = geometry::nodes(&self.style, &all);
                for (k, &want) in expected.iter().enumerate().take(n) {
                    assert_eq!(
                        node(k),
                        want,
                        "node {k} of {n}, settled {settled}, kept {}",
                        self.kept.len()
                    );
                }
            }
            whole.clear();
            whole.extend_from_slice(&self.lside);
            whole.extend_from_slice(&tl);
            if !self.flat {
                end_cap(whole, last_two.0, last_two.1);
            }
            whole.extend(self.rside.iter().chain(&tr).rev());
            if !self.flat {
                start_cap(whole, first_two.0, first_two.1);
            }
        }

        // Settle the nodes that no later point can change: their neighbors
        // are kept points that stay, their samples can no longer merge or
        // change the pressure median, and they are outside the tapers.
        let stable = self.kept.len().saturating_sub(1);
        let lower_total = if self.kept.len() >= 2 {
            self.along[self.kept.len() - 2]
        } else {
            0.0
        };
        let width = self.style.width;
        let start_fixed = (0.3 * lower_total).min(3.0 * width) == 3.0 * width;
        let mut now_settled = settled;
        while now_settled + 1 < stable {
            let k = now_settled;
            if taper.on {
                let a = self.along[k];
                if !((a >= 3.0 * width || start_fixed) && lower_total - a >= 2.0 * width) {
                    break;
                }
            }
            now_settled += 1;
        }
        self.nodes
            .extend_from_slice(&fresh[..now_settled - settled]);
        // A node's side points need the next node too.
        let now_joined = now_settled.saturating_sub(1).max(joined);
        let (moved_l, moved_r) = if now_joined > joined {
            marks[now_joined - joined - 1]
        } else {
            (0, 0)
        };
        let (lbase, rbase) = (self.lside.len(), self.rside.len());
        for &(ml, mr) in &marks[..now_joined - joined] {
            self.marks.push((lbase + ml, rbase + mr));
        }
        self.lside.extend_from_slice(&tl[..moved_l]);
        self.rside.extend_from_slice(&tr[..moved_r]);
        let (tl, tr) = (&tl[moved_l..], &tr[moved_r..]);

        // A new piece once enough is settled.
        let (start, l0, r0) = self.from.unwrap_or((0, 0, 0));
        if self.marks.len() > start + PIECE {
            let b = self.marks.len() - 1;
            let (l1, r1) = self.marks[b];
            let mut piece = Vec::with_capacity(l1 - l0 + r1 - r0 + 32);
            piece.extend_from_slice(&self.lside[l0..l1]);
            piece.extend(self.rside[r0..r1].iter().rev());
            if self.from.is_none() && !self.flat {
                start_cap(&mut piece, first_two.0, first_two.1);
            }
            update.piece = piece;
            // The next part starts a side point back, so the two overlap
            // and no seam shows, unless the sides fold there.
            let (el, er) = (l1 - 1, r1 - 1);
            let (lside, rside) = (&self.lside, &self.rside);
            let plain = |bl: usize, br: usize| {
                let mut q = vec![lside[bl]];
                if bl < el {
                    q.push(lside[el]);
                }
                q.push(rside[er]);
                if br < er {
                    q.push(rside[br]);
                }
                convex(&q)
            };
            let back = [
                (el.saturating_sub(1), er.saturating_sub(1)),
                (el.saturating_sub(1), er),
                (el, er.saturating_sub(1)),
            ]
            .into_iter()
            .find(|&(bl, br)| bl >= l0 && br >= r0 && (bl, br) != (el, er) && plain(bl, br));
            let (bl, br) = back.unwrap_or((el, er));
            self.from = Some((b, bl, br));
        }

        let (_, l0, r0) = self.from.unwrap_or((0, 0, 0));
        let mut live = Vec::with_capacity(
            self.lside.len() - l0 + tl.len() + self.rside.len() - r0 + tr.len() + 32,
        );
        live.extend_from_slice(&self.lside[l0..]);
        live.extend_from_slice(tl);
        if !self.flat {
            end_cap(&mut live, last_two.0, last_two.1);
        }
        live.extend(self.rside[r0..].iter().chain(tr).rev());
        if self.from.is_none() && !self.flat {
            start_cap(&mut live, first_two.0, first_two.1);
        }
        update.live = live;
        update
    }
}

/// Whether a polygon is convex and turns the way the outline of a straight
/// stroke turns.
fn convex(q: &[P]) -> bool {
    let n = q.len();
    n >= 3
        && (0..n).all(|i| {
            let (a, b, c) = (q[i], q[(i + 1) % n], q[(i + 2) % n]);
            (b.0 - a.0) * (c.1 - b.1) - (b.1 - a.1) * (c.0 - b.0) < 0.0
        })
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::ink::geometry::outline_local;
    use crate::ink::{Brush, Color, Tool};

    fn style(tool: Tool, width: f64, smoothing: u32) -> StrokeStyle {
        let mut s = StrokeStyle::new(tool.clone(), Color::rgba(0, 0, 0, 255), width);
        s.brush = Brush {
            formula: geometry::FORMULA,
            smoothing,
            taper: matches!(tool, Tool::Fountain),
            extra: Default::default(),
        };
        s
    }

    /// A small deterministic random number generator (xorshift).
    struct Rng(u64);

    impl Rng {
        fn next(&mut self) -> f64 {
            self.0 ^= self.0 << 13;
            self.0 ^= self.0 >> 7;
            self.0 ^= self.0 << 17;
            (self.0 >> 11) as f64 / (1u64 << 53) as f64
        }
    }

    /// A wandering stroke with every kind of trouble: repeated positions,
    /// tight turns, standing still, time not moving, pressure spikes.
    fn stroke(rng: &mut Rng, n: usize, pressure: bool, tilt: bool) -> Vec<InkPoint> {
        let (mut x, mut y, mut heading) = (100.0, 100.0, 0.0f64);
        let mut t = 0u32;
        (0..n)
            .map(|_| {
                let roll = rng.next();
                if roll < 0.1 {
                    // Same position again.
                } else if roll < 0.15 {
                    heading += 2.5;
                    x += 0.3 * heading.cos();
                    y += 0.3 * heading.sin();
                } else {
                    heading += (rng.next() - 0.5) * 0.8;
                    let step = rng.next() * 3.0;
                    x += step * heading.cos();
                    y += step * heading.sin();
                }
                if rng.next() > 0.05 {
                    t += 4;
                }
                let mut p = InkPoint::new(x, y, t);
                if pressure {
                    let spike = if rng.next() < 0.05 { 0.5 } else { 0.0 };
                    p = p.with_pressure(0.3 + 0.3 * rng.next() + spike);
                }
                if tilt {
                    p = p
                        .with_altitude(20.0 + 60.0 * rng.next())
                        .with_azimuth(360.0 * rng.next())
                        .with_roll(30.0 * rng.next());
                }
                p
            })
            .collect()
    }

    fn tools() -> Vec<StrokeStyle> {
        vec![
            style(Tool::Ballpoint, 1.4, 25),
            style(Tool::Fountain, 1.6, 30),
            style(Tool::Fountain, 0.4, 0),
            style(Tool::Pencil, 1.0, 15),
            style(Tool::Highlighter, 12.0, 40),
            style(Tool::Calligraphy, 3.0, 20),
            style(Tool::SoftPaint, 6.0, 40),
            style(Tool::Brush, 4.0, 20),
            style(Tool::Tape, 10.0, 0),
            style(Tool::Ballpoint, 2.0, 100),
        ]
    }

    /// Feeds `points` in events of one to four points, with a prediction
    /// of up to three points, and checks every step against the outline of
    /// the whole stroke so far.
    fn check(style: &StrokeStyle, points: &[InkPoint], rng: &mut Rng) -> Vec<WetUpdate> {
        let mut wet = WetOutline::new(style);
        wet.debug_all = Some(Vec::new());
        let mut updates = Vec::new();
        let mut end = 0;
        while end < points.len() {
            let start = end;
            end = (end + 1 + (rng.next() * 4.0) as usize).min(points.len());
            let guess: Vec<InkPoint> = (0..(rng.next() * 4.0) as i32)
                .map(|k| {
                    let last = points[end - 1];
                    InkPoint {
                        x: last.x + 37 * (k + 1),
                        y: last.y - 11 * k,
                        t: last.t + 4 * (k + 1),
                        ..last
                    }
                })
                .collect();
            let mut whole = Vec::new();
            let update = wet.update(&points[start..end], &guess, Some(&mut whole));
            let mut all = points[..end].to_vec();
            all.extend_from_slice(&guess);
            let expected = outline_local(style, &all);
            if whole != expected {
                let at = whole.iter().zip(&expected).position(|(a, b)| a != b);
                panic!(
                    "{:?} {} after {end} points: {} vs {} points, first difference at {at:?}: {:?} vs {:?}",
                    style.tool,
                    style.width,
                    whole.len(),
                    expected.len(),
                    at.map(|i| whole[i]),
                    at.map(|i| expected[i])
                );
            }
            updates.push(update);
        }
        updates
    }

    #[test]
    fn same_outline_as_the_whole_stroke_at_every_event() {
        let mut rng = Rng(0x9E37_79B9_7F4A_7C15);
        for style in tools() {
            for (pressure, tilt) in [(true, true), (false, false), (true, false), (false, true)] {
                for n in [1, 2, 3, 5, 40, 400] {
                    let points = stroke(&mut rng, n, pressure, tilt);
                    check(&style, &points, &mut rng);
                }
            }
        }
    }

    #[test]
    fn pressure_arriving_late_starts_over() {
        let mut rng = Rng(7);
        let style = style(Tool::Fountain, 1.6, 30);
        let mut points = stroke(&mut rng, 300, false, false);
        let late = points[250].with_pressure(0.8);
        points[250] = late;
        let updates = check(&style, &points, &mut rng);
        assert!(updates.iter().any(|u| u.restart));
    }

    fn winding(p: P, poly: &[P]) -> i32 {
        let mut w = 0;
        for i in 0..poly.len() {
            let (a, b) = (poly[i], poly[(i + 1) % poly.len()]);
            let side = (b.0 - a.0) * (p.1 - a.1) - (p.0 - a.0) * (b.1 - a.1);
            if a.1 <= p.1 && b.1 > p.1 && side > 0.0 {
                w += 1;
            } else if a.1 > p.1 && b.1 <= p.1 && side < 0.0 {
                w -= 1;
            }
        }
        w
    }

    #[test]
    fn pieces_and_live_cover_the_outline() {
        let mut rng = Rng(42);
        for style in tools() {
            let points = stroke(&mut rng, 600, true, true);
            let mut wet = WetOutline::new(&style);
            let mut pieces: Vec<Vec<P>> = Vec::new();
            let mut live = Vec::new();
            for chunk in points.chunks(2) {
                let update = wet.add(chunk, &[]);
                if update.restart {
                    pieces.clear();
                }
                if !update.piece.is_empty() {
                    pieces.push(update.piece);
                }
                live = update.live;
            }
            assert!(
                pieces.len() > 3,
                "{:?}: {} pieces",
                style.tool,
                pieces.len()
            );
            let whole = outline_local(&style, &points);
            let (mut lo, mut hi) = ((f64::MAX, f64::MAX), (f64::MIN, f64::MIN));
            for p in &whole {
                lo = (lo.0.min(p.0), lo.1.min(p.1));
                hi = (hi.0.max(p.0), hi.1.max(p.1));
            }
            // No gaps. Where the outline folds over itself (a thin
            // calligraphy nib turning), its two passes can cancel into a
            // pinhole that the pieces fill; that is allowed, rarely.
            let (mut gaps, mut extra) = (0, 0);
            let steps = 300;
            for i in 0..steps {
                for j in 0..steps {
                    let p = (
                        lo.0 + (hi.0 - lo.0) * (i as f64 + 0.37) / steps as f64,
                        lo.1 + (hi.1 - lo.1) * (j as f64 + 0.61) / steps as f64,
                    );
                    let inside = winding(p, &whole) != 0;
                    let covered =
                        winding(p, &live) != 0 || pieces.iter().any(|piece| winding(p, piece) != 0);
                    match (inside, covered) {
                        (true, false) => gaps += 1,
                        (false, true) => extra += 1,
                        _ => {}
                    }
                }
            }
            assert_eq!(gaps, 0, "{:?}", style.tool);
            assert!(
                extra <= 4,
                "{:?}: {extra} points filled outside the outline",
                style.tool
            );
        }
    }

    #[test]
    fn pieces_of_a_smooth_stroke_overlap() {
        for style in tools() {
            let points: Vec<InkPoint> = (0..800)
                .map(|i| {
                    let t = i as f64 * 0.09;
                    InkPoint::new(
                        40.0 + i as f64 * 0.7 + 6.0 * t.cos(),
                        80.0 + 9.0 * t.sin(),
                        i as u32 * 4,
                    )
                    .with_pressure(0.5)
                })
                .collect();
            let mut wet = WetOutline::new(&style);
            let mut pieces: Vec<Vec<P>> = Vec::new();
            for chunk in points.chunks(2) {
                let update = wet.add(chunk, &[]);
                if !update.piece.is_empty() {
                    pieces.push(update.piece);
                }
            }
            assert!(pieces.len() > 5);
            for pair in pieces.windows(2) {
                // The next piece starts with the last two left side points
                // of the one before.
                let at = pair[0].iter().position(|p| *p == pair[1][0]);
                assert!(
                    at.is_some_and(|i| pair[0].get(i + 1) == Some(&pair[1][1])),
                    "{:?}",
                    style.tool
                );
            }
        }
    }

    #[test]
    fn work_per_event_does_not_grow_with_the_stroke() {
        let mut rng = Rng(3);
        for style in tools() {
            let points = stroke(&mut rng, 2000, true, true);
            let mut wet = WetOutline::new(&style);
            let mut sizes = Vec::new();
            for chunk in points.chunks(2) {
                let update = wet.add(chunk, &points[..0]);
                sizes.push(update.live.len() + update.piece.len());
            }
            let early = sizes[50..150].iter().max().unwrap();
            let late = sizes[sizes.len() - 100..].iter().max().unwrap();
            assert!(
                late <= &(early * 2),
                "{:?}: {early} points per event early, {late} late",
                style.tool
            );
        }
    }
}
