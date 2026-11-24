// SPDX-License-Identifier: GPL-3.0-or-later

//! Circle to lasso (PEN-35, `docs/spec/tools/lasso.md` T11 to T14): with a
//! pen, pencil or highlighter, a loop drawn around ink or objects and held
//! still at its end (the hold of hold to shape, PEN-18) selects what it
//! holds instead of becoming ink. The core decides from the stroke the app
//! already has (ADR 0001); the app only shows the selection.

use crate::ink::Tool;
use crate::shapes::recognize::MIN_SIZE;

use super::select::SelectKinds;
use super::{PageEditor, Selection, points_bbox};

type P = (f64, f64);

/// A loop closes when it ends within 8 mm of where it started.
pub const CLOSE_PT: f64 = 8.0 * 72.0 / 25.4;

/// A loop must turn at least this far round (degrees): a hook or a wave
/// that happens to end near its start is no loop.
pub const MIN_TURN_DEG: f64 = 270.0;

/// The tools that circle to lasso works with: the writing pens and the
/// highlighter (not in "Fill within lines", where filling moves in loops).
pub fn tool_allows(tool: &Tool, fill_mode: bool) -> bool {
    match tool {
        Tool::Highlighter => !fill_mode,
        Tool::Ballpoint
        | Tool::Fountain
        | Tool::Pencil
        | Tool::Calligraphy
        | Tool::SoftPaint
        | Tool::Brush
        | Tool::Watercolor => true,
        Tool::Tape | Tool::Other(_) => false,
    }
}

/// Whether a stroke is a closed loop (PEN-35 step 2): at least 8 mm
/// across, its ends within [`CLOSE_PT`], turning at least
/// [`MIN_TURN_DEG`] on its way round.
pub fn is_loop(points: &[P]) -> bool {
    let mut pts: Vec<P> = points
        .iter()
        .copied()
        .filter(|p| p.0.is_finite() && p.1.is_finite())
        .collect();
    pts.dedup_by(|a, b| (a.0 - b.0).hypot(a.1 - b.1) < 0.5);
    if pts.len() < 8 {
        return false;
    }
    let Some(b) = points_bbox(&pts) else {
        return false;
    };
    // "8 mm across" both ways: a narrow loop, or a small one whose diagonal is 8 mm, is no circle.
    let across = (b[2] - b[0]).min(b[3] - b[1]);
    let diag = (b[2] - b[0]).hypot(b[3] - b[1]);
    let (first, last) = (pts[0], pts[pts.len() - 1]);
    let gap = (last.0 - first.0).hypot(last.1 - first.1);
    if across < MIN_SIZE || gap > CLOSE_PT || gap > diag * 0.5 {
        return false;
    }
    // Turning measured over segments of at least 2 pt, so jitter at the
    // pen's slow start and end doesn't count.
    let mut kept = vec![pts[0]];
    for p in &pts[1..] {
        let q = kept[kept.len() - 1];
        if (p.0 - q.0).hypot(p.1 - q.1) >= 2.0 {
            kept.push(*p);
        }
    }
    let turn: f64 = kept
        .windows(3)
        .map(|w| {
            let a = (w[1].0 - w[0].0, w[1].1 - w[0].1);
            let c = (w[2].0 - w[1].0, w[2].1 - w[1].1);
            (a.0 * c.1 - a.1 * c.0).atan2(a.0 * c.0 + a.1 * c.1)
        })
        .sum();
    turn.abs().to_degrees() >= MIN_TURN_DEG
}

impl PageEditor {
    /// Circle to lasso (PEN-35): when `points` (the held stroke, page
    /// coordinates) are a closed loop drawn with a tool that allows it and
    /// hold ink or objects, what they hold, by the lasso's own rule
    /// (`mostly`, `kinds`). `None` otherwise: then hold to shape applies as
    /// before.
    pub fn circle_to_lasso(
        &self,
        tool: &Tool,
        fill_mode: bool,
        points: &[P],
        mostly: bool,
        kinds: SelectKinds,
    ) -> Option<Selection> {
        if !tool_allows(tool, fill_mode) || !is_loop(points) {
            return None;
        }
        let picked = self.select(points, mostly, kinds);
        (!picked.is_empty()).then_some(picked)
    }
}

#[cfg(test)]
mod tests {
    /// A loop around `(cx, cy)` of `w` × `h` pt, closed.
    fn ellipse(cx: f64, cy: f64, w: f64, h: f64) -> Vec<P> {
        (0..=80)
            .map(|k| {
                let a = std::f64::consts::TAU * f64::from(k) / 80.0;
                (cx + w / 2.0 * a.cos(), cy + h / 2.0 * a.sin())
            })
            .collect()
    }

    /// PEN-35 T12: "at least 8 mm across" means across both ways, not along the diagonal.
    #[test]
    fn a_loop_is_eight_millimetres_across_both_ways() {
        let mm = 72.0 / 25.4;
        assert!(is_loop(&ellipse(100.0, 100.0, 9.0 * mm, 9.0 * mm)));
        // 6 mm round: its box's diagonal is 8.5 mm, yet it is no circle.
        assert!(!is_loop(&ellipse(100.0, 100.0, 6.0 * mm, 6.0 * mm)));
        // A long, flat loop under a word.
        assert!(!is_loop(&ellipse(100.0, 100.0, 40.0 * mm, 5.0 * mm)));
    }

    use super::*;
    use crate::edit::tests::{editor, pen};
    use crate::ink::InkPoint;
    use crate::shapes::recognize::tests::Rng;

    /// A hand-drawn loop around `c`: an ellipse with a wobble, ending
    /// `gap` pt short of (or past) where it started.
    fn hand_loop(rng: &mut Rng, c: P, rx: f64, ry: f64, gap: f64) -> Vec<P> {
        let n = 90;
        let start = rng.range(0.0, std::f64::consts::TAU);
        let r = rx.max(ry);
        let extra = gap / r;
        let phase = rng.range(0.0, 6.0);
        (0..=n)
            .map(|k| {
                let t = f64::from(k) / f64::from(n);
                let a = start + (std::f64::consts::TAU - extra) * t;
                let w = 1.0 + 0.05 * (phase + 3.0 * std::f64::consts::TAU * t).sin();
                (
                    c.0 + rx * w * a.cos() + rng.range(-0.8, 0.8),
                    c.1 + ry * w * a.sin() + rng.range(-0.8, 0.8),
                )
            })
            .collect()
    }

    /// A word of handwriting at `(x, y)`: a few loops 30 pt wide.
    fn word(x: f64, y: f64) -> Vec<InkPoint> {
        (0..=60)
            .map(|i| {
                let t = f64::from(i) / 60.0;
                InkPoint::new(
                    x + 30.0 * t + 3.0 * (t * 18.0).sin(),
                    y - 5.0 * (t * 18.0).cos(),
                    i as u32 * 8,
                )
                .with_pressure(0.5)
            })
            .collect()
    }

    #[test]
    fn only_closed_loops_that_turn_round_count() {
        let mut rng = Rng::new(3);
        assert!(is_loop(&hand_loop(
            &mut rng,
            (200.0, 200.0),
            60.0,
            40.0,
            5.0
        )));
        // A loop left open by more than 8 mm is a curve, not a loop.
        assert!(!is_loop(&hand_loop(
            &mut rng,
            (200.0, 200.0),
            60.0,
            40.0,
            40.0
        )));
        // An "o" of handwriting is too small.
        assert!(!is_loop(&hand_loop(
            &mut rng,
            (200.0, 200.0),
            6.0,
            6.0,
            1.0
        )));
        // A hook that comes back along itself turns little.
        let hook: Vec<P> = (0..40)
            .map(|i| (100.0 + f64::from(i), 100.0))
            .chain((0..40).map(|i| (139.0 - f64::from(i), 104.0)))
            .collect();
        assert!(!is_loop(&hook));
    }

    #[test]
    fn the_tools_it_works_with() {
        assert!(tool_allows(&Tool::Ballpoint, false));
        assert!(tool_allows(&Tool::Pencil, false));
        assert!(tool_allows(&Tool::Watercolor, false));
        assert!(tool_allows(&Tool::Highlighter, false));
        // "Fill within lines" moves in loops: off there.
        assert!(!tool_allows(&Tool::Highlighter, true));
        assert!(!tool_allows(&Tool::Tape, false));
    }

    /// PEN-35 "Done when": 95 % of loops around ink become selections and
    /// no empty loop does.
    #[test]
    fn loops_around_ink_select_it_and_empty_loops_never_do() {
        let (_dir, mut ed) = editor();
        let mut rng = Rng::new(35);
        // Words in a grid, 150 pt apart.
        let mut centers = Vec::new();
        for row in 0..5 {
            for col in 0..4 {
                let (x, y) = (
                    80.0 + 150.0 * f64::from(col),
                    100.0 + 150.0 * f64::from(row),
                );
                ed.add_stroke(pen(), word(x, y)).unwrap();
                centers.push((x + 15.0, y));
            }
        }
        let kinds = SelectKinds::default();
        let mut picked = 0;
        let tries = 100;
        for i in 0..tries {
            let c = centers[i % centers.len()];
            let (rx, ry) = (rng.range(24.0, 45.0), rng.range(14.0, 40.0));
            let gap = rng.range(-6.0, CLOSE_PT - 2.0);
            let pts = hand_loop(&mut rng, c, rx, ry, gap);
            if ed
                .circle_to_lasso(&Tool::Ballpoint, false, &pts, true, kinds)
                .is_some_and(|s| s.strokes.len() == 1)
            {
                picked += 1;
            }
        }
        assert!(
            picked * 100 >= tries * 95,
            "{picked} of {tries} loops selected"
        );
        // Empty loops between the words: nothing, every time.
        for i in 0..100 {
            let c = (
                155.0 + 150.0 * f64::from(i % 3),
                175.0 + 150.0 * f64::from(i % 4),
            );
            let (rx, ry) = (rng.range(15.0, 30.0), rng.range(15.0, 30.0));
            let pts = hand_loop(&mut rng, c, rx, ry, 3.0);
            assert!(
                ed.circle_to_lasso(&Tool::Ballpoint, false, &pts, true, kinds)
                    .is_none(),
                "empty loop {i} selected something"
            );
        }
    }

    #[test]
    fn a_loop_around_part_of_a_word_follows_the_lasso_rule() {
        let (_dir, mut ed) = editor();
        let id = ed.add_stroke(pen(), word(100.0, 100.0)).unwrap().id.clone();
        let mut rng = Rng::new(9);
        // Around the left fifth only: less than half inside, not selected.
        let small = hand_loop(&mut rng, (103.0, 100.0), 9.0, 14.0, 2.0);
        assert!(
            ed.circle_to_lasso(&Tool::Pencil, false, &small, true, SelectKinds::default())
                .is_none()
        );
        // Around the whole word: selected.
        let all = hand_loop(&mut rng, (115.0, 100.0), 30.0, 20.0, 2.0);
        let s = ed
            .circle_to_lasso(&Tool::Pencil, false, &all, true, SelectKinds::default())
            .unwrap();
        assert_eq!(s.strokes, vec![id]);
        // The same loop with the highlighter filling: nothing.
        assert!(
            ed.circle_to_lasso(&Tool::Highlighter, true, &all, true, SelectKinds::default())
                .is_none()
        );
    }
}
