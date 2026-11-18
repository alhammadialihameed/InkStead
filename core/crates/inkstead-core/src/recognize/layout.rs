// SPDX-License-Identifier: GPL-3.0-or-later

//! Lines, reading order and which strokes make up which word.

use unicode_bidi::{Direction, get_base_direction};

use super::{EngineWord, Word};
use crate::ink::Stroke;

type Box4 = [f64; 4];

fn union(a: Box4, b: Box4) -> Box4 {
    [
        a[0].min(b[0]),
        a[1].min(b[1]),
        a[2].max(b[2]),
        a[3].max(b[3]),
    ]
}

fn area(b: &Box4) -> f64 {
    (b[2] - b[0]).max(0.0) * (b[3] - b[1]).max(0.0)
}

fn overlap(a: &Box4, b: &Box4) -> Box4 {
    [
        a[0].max(b[0]),
        a[1].max(b[1]),
        a[2].min(b[2]),
        a[3].min(b[3]),
    ]
}

fn contains(b: &Box4, (x, y): (f64, f64)) -> bool {
    x >= b[0] && x <= b[2] && y >= b[1] && y <= b[3]
}

fn center(b: &Box4) -> (f64, f64) {
    ((b[0] + b[2]) / 2.0, (b[1] + b[3]) / 2.0)
}

/// Whether two vertical ranges share at least half of the smaller one.
fn same_line(a: &Box4, b: &Box4) -> bool {
    let shared = a[3].min(b[3]) - a[1].max(b[1]);
    let smaller = (a[3] - a[1]).min(b[3] - b[1]).max(0.5);
    shared >= smaller / 2.0
}

/// Groups boxes into lines, top to bottom. Returns indexes into `boxes`.
fn lines_of(boxes: &[Box4]) -> Vec<Vec<usize>> {
    let mut order: Vec<usize> = (0..boxes.len()).collect();
    order.sort_by(|&a, &b| center(&boxes[a]).1.total_cmp(&center(&boxes[b]).1));
    let mut lines: Vec<(Box4, Vec<usize>)> = Vec::new();
    for i in order {
        match lines
            .iter_mut()
            .find(|(range, _)| same_line(range, &boxes[i]))
        {
            Some((range, members)) => {
                *range = union(*range, boxes[i]);
                members.push(i);
            }
            None => lines.push((boxes[i], vec![i])),
        }
    }
    lines.sort_by(|a, b| a.0[1].total_cmp(&b.0[1]));
    lines.into_iter().map(|(_, m)| m).collect()
}

fn rtl(text: &str) -> bool {
    get_base_direction(text) == Direction::Rtl
}

/// Whether a line reads right to left: more of its words start right to
/// left than left to right.
fn line_rtl(words: &[&str]) -> bool {
    let (mut r, mut l) = (0, 0);
    for w in words {
        match get_base_direction(*w) {
            Direction::Rtl => r += 1,
            Direction::Ltr => l += 1,
            Direction::Mixed => {}
        }
    }
    r > l
}

/// Splits strokes into words in reading order: lines top to bottom, and
/// within a line at gaps wider than half the line height. Returns indexes
/// into `boxes`.
pub(crate) fn stroke_words(boxes: &[Box4], rtl: bool) -> Vec<Vec<usize>> {
    let mut out = Vec::new();
    for mut line in lines_of(boxes) {
        line.sort_by(|&a, &b| boxes[a][0].total_cmp(&boxes[b][0]));
        let height = line
            .iter()
            .fold([f64::MAX, f64::MAX, f64::MIN, f64::MIN], |acc, &i| {
                union(acc, boxes[i])
            });
        let gap = (height[3] - height[1]) * 0.5;
        let mut words: Vec<Vec<usize>> = Vec::new();
        let mut right = f64::MIN;
        for i in line {
            if words.is_empty() || boxes[i][0] - right > gap {
                words.push(Vec::new());
            }
            right = right.max(boxes[i][2]);
            words.last_mut().expect("pushed above").push(i);
        }
        if rtl {
            words.reverse();
        }
        out.extend(words);
    }
    out
}

/// Line numbers for `boxes`, grouped by vertical overlap.
pub fn line_numbers(boxes: &[Box4]) -> Vec<u32> {
    let mut out = vec![0; boxes.len()];
    for (n, line) in lines_of(boxes).into_iter().enumerate() {
        for i in line {
            out[i] = n as u32;
        }
    }
    out
}

/// Turns engine words, with boxes already in page pt, into result words:
/// strokes assigned, boxes taken from the strokes, lines numbered and words
/// in reading order. With `keep_lines`, the words' `line` decides the
/// grouping into lines; otherwise their boxes on the page do.
pub fn place(found: Vec<EngineWord>, strokes: &[&Stroke], keep_lines: bool) -> Vec<Word> {
    let found: Vec<EngineWord> = found
        .into_iter()
        .filter(|w| !w.text.trim().is_empty())
        .collect();
    if found.is_empty() {
        return Vec::new();
    }
    let sboxes: Vec<(String, Box4)> = strokes
        .iter()
        .filter_map(|s| Some((s.id.as_str().to_owned(), s.bbox()?)))
        .collect();
    let all = sboxes
        .iter()
        .map(|(_, b)| *b)
        .reduce(union)
        .unwrap_or([0.0; 4]);
    let mut members: Vec<Vec<usize>> = vec![Vec::new(); found.len()];

    if found.iter().all(|w| w.bbox.is_some()) {
        for (si, (_, sb)) in sboxes.iter().enumerate() {
            let mut best: Option<(f64, usize)> = None;
            for (wi, w) in found.iter().enumerate() {
                let wb = w.bbox.expect("checked above");
                let score = if area(sb) > 0.0 {
                    area(&overlap(sb, &wb)) / area(sb)
                } else if contains(&wb, center(sb)) {
                    1.0
                } else {
                    0.0
                };
                if score > 0.3 && best.is_none_or(|(s, _)| score > s) {
                    best = Some((score, wi));
                }
            }
            if let Some((_, wi)) = best {
                members[wi].push(si);
            }
        }
    } else {
        // No boxes from the engine: split the strokes into words ourselves
        // and pair them up when the counts agree.
        let texts: Vec<&str> = found.iter().map(|w| w.text.as_str()).collect();
        // Grown by half the pen width, as the ink is seen: a flat stroke
        // (`-`, `=`) has no height of its own and would be a line apart.
        let boxes: Vec<Box4> = strokes
            .iter()
            .filter_map(|s| {
                let b = s.bbox()?;
                let h = (s.style.width / 2.0).max(0.5);
                Some([b[0] - h, b[1] - h, b[2] + h, b[3] + h])
            })
            .collect();
        let groups = stroke_words(&boxes, rtl(&texts.join(" ")));
        if groups.len() == found.len() {
            members = groups;
        }
    }

    let mut words: Vec<Word> = found
        .into_iter()
        .zip(members)
        .map(|(w, m)| {
            let bbox = m
                .iter()
                .map(|&i| sboxes[i].1)
                .reduce(union)
                .or(w.bbox)
                .unwrap_or(all);
            let mut ids: Vec<String> = m.iter().map(|&i| sboxes[i].0.clone()).collect();
            ids.sort();
            Word {
                text: w.text.trim().to_owned(),
                alt: w.alt,
                conf: w.conf,
                bbox,
                line: w.line.unwrap_or(0),
                strokes: ids,
            }
        })
        .collect();
    order(&mut words, keep_lines);
    words
}

/// Puts `words` in reading order and numbers their lines. With
/// `keep_lines`, the line numbers the engine gave decide the grouping;
/// otherwise words are grouped by their boxes.
pub fn order(words: &mut Vec<Word>, keep_lines: bool) {
    let groups: Vec<Vec<usize>> = if keep_lines {
        let mut ids: Vec<u32> = words.iter().map(|w| w.line).collect();
        ids.sort_unstable();
        ids.dedup();
        let mut groups: Vec<Vec<usize>> = ids
            .iter()
            .map(|l| (0..words.len()).filter(|&i| words[i].line == *l).collect())
            .collect();
        let top = |g: &Vec<usize>| g.iter().map(|&i| words[i].bbox[1]).fold(f64::MAX, f64::min);
        groups.sort_by(|a, b| top(a).total_cmp(&top(b)));
        groups
    } else {
        let boxes: Vec<Box4> = words.iter().map(|w| w.bbox).collect();
        lines_of(&boxes)
    };
    let mut out = Vec::with_capacity(words.len());
    for (n, mut g) in groups.into_iter().enumerate() {
        let texts: Vec<&str> = g.iter().map(|&i| words[i].text.as_str()).collect();
        let rtl = line_rtl(&texts);
        g.sort_by(|&a, &b| {
            let (a, b) = (&words[a].bbox, &words[b].bbox);
            if rtl {
                b[2].total_cmp(&a[2])
            } else {
                a[0].total_cmp(&b[0])
            }
        });
        for i in g {
            let mut w = words[i].clone();
            w.line = n as u32;
            w.round();
            out.push(w);
        }
    }
    *words = out;
}
