// SPDX-License-Identifier: GPL-3.0-or-later

//! Ink written over earlier ink is read on its own (#248).
//!
//! A recognizer given a whole page reads what lies on top of each other as
//! one word: a sum written partly over a word or a drawing comes out as a
//! mix of both, so live math finds no formula. The page is split into
//! passes by when it was written: a stretch of writing (strokes without a
//! pause of [`PAUSE_MS`]) that lies over ink of an earlier stretch goes to
//! a pass of its own, one above the ink it covers. Writing next to earlier
//! ink, or on a page where nothing overlaps, stays in the first pass, so
//! such a page is read in one go, as before.

use super::layout::stroke_words;
use crate::ink::Stroke;

type Box4 = [f64; 4];

/// A pause longer than this between two strokes ends a stretch of writing.
pub const PAUSE_MS: i64 = 2_000;

/// Two words overlap when they share this part of the smaller one's box.
const OVER: f64 = 0.3;

/// Boxes are grown by this much (pt) so that a flat stroke (`-`, `=`) has
/// an area.
const PAD: f64 = 1.0;

fn grown(b: Box4) -> Box4 {
    [b[0] - PAD, b[1] - PAD, b[2] + PAD, b[3] + PAD]
}

fn area(b: &Box4) -> f64 {
    (b[2] - b[0]).max(0.0) * (b[3] - b[1]).max(0.0)
}

fn shared(a: &Box4, b: &Box4) -> f64 {
    area(&[
        a[0].max(b[0]),
        a[1].max(b[1]),
        a[2].min(b[2]),
        a[3].min(b[3]),
    ])
}

fn union(a: Box4, b: Box4) -> Box4 {
    [
        a[0].min(b[0]),
        a[1].min(b[1]),
        a[2].max(b[2]),
        a[3].max(b[3]),
    ]
}

/// Whether `a` lies over `b`: they share at least [`OVER`] of the smaller.
fn over(a: &Box4, b: &Box4) -> bool {
    let smaller = area(a).min(area(b));
    smaller > 0.0 && shared(a, b) >= OVER * smaller
}

/// When the stroke ended, in Unix milliseconds.
fn ended(s: &Stroke) -> i64 {
    s.created + s.points.last().map_or(0, |p| i64::from(p.t))
}

/// Splits `strokes` into the passes a recognizer should read one by one.
/// Returns indexes into `strokes`, each pass in the strokes' order; the
/// first pass holds everything that is not written over earlier ink.
/// Always one pass when nothing overlaps (or for no strokes at all).
pub fn passes(strokes: &[&Stroke]) -> Vec<Vec<usize>> {
    let boxes: Vec<Option<Box4>> = strokes.iter().map(|s| s.bbox().map(grown)).collect();
    let mut by_time: Vec<usize> = (0..strokes.len()).collect();
    by_time.sort_by_key(|&i| (strokes[i].created, i));

    // Stretches of writing, in time order.
    let mut stretches: Vec<Vec<usize>> = Vec::new();
    let mut last_end = i64::MIN;
    for i in by_time {
        let s = strokes[i];
        if stretches.is_empty() || s.created.saturating_sub(last_end) > PAUSE_MS {
            stretches.push(Vec::new());
        }
        last_end = last_end.max(ended(s));
        stretches.last_mut().expect("pushed above").push(i);
    }

    // Each stretch's words, and the pass it goes to.
    let mut pass_of = vec![0usize; strokes.len()];
    let mut placed: Vec<(Box4, usize)> = Vec::new();
    for stretch in stretches {
        let with_box: Vec<usize> = stretch
            .iter()
            .copied()
            .filter(|&i| boxes[i].is_some())
            .collect();
        let sboxes: Vec<Box4> = with_box
            .iter()
            .map(|&i| boxes[i].expect("filtered"))
            .collect();
        let words: Vec<Box4> = stroke_words(&sboxes, false)
            .into_iter()
            .filter_map(|w| w.into_iter().map(|k| sboxes[k]).reduce(union))
            .collect();
        let pass = words
            .iter()
            .flat_map(|w| {
                placed
                    .iter()
                    .filter(move |(p, _)| over(w, p))
                    .map(|(_, n)| n + 1)
            })
            .max()
            .unwrap_or(0);
        for &i in &stretch {
            pass_of[i] = pass;
        }
        placed.extend(words.into_iter().map(|w| (w, pass)));
    }

    let count = pass_of.iter().max().map_or(1, |m| m + 1);
    let mut out: Vec<Vec<usize>> = vec![Vec::new(); count];
    for (i, p) in pass_of.into_iter().enumerate() {
        out[p].push(i);
    }
    out
}
