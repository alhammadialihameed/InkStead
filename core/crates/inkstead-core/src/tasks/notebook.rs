// SPDX-License-Identifier: GPL-3.0-or-later

//! The title and date of a notebook checkbox (LRN-01 step 10): the text
//! on the same line next to the box, from a text box or from the page's
//! recognized handwriting (`<page>.text.json`, AUD-12), and the day of the
//! page when it is a planner day page (`plannerDate` `YYYY-MM-DD`).

use serde_json::Value;

use crate::objects::{ObjectKind, rect_of, text};

/// How far from the box the text may start, pt.
const MAX_GAP: f64 = 120.0;

/// A box on the page: left, top, right, bottom.
type Rect = [f64; 4];

fn rect(obj: &serde_json::Map<String, Value>) -> Rect {
    // The spec's example writes `bbox`; the core writes `x`, `y`, `w`, `h`.
    if obj.get("x").is_none()
        && let Some(b) = obj.get("bbox").and_then(Value::as_array)
    {
        let n = |i: usize| b.get(i).and_then(Value::as_f64).unwrap_or(0.0);
        return [n(0), n(1), n(2), n(3)];
    }
    let (x, y, w, h) = rect_of(obj);
    [x, y, x + w, y + h]
}

/// True when `r` sits on the line of the box `cb`: its vertical span
/// holds the middle of the box.
fn same_line(cb: &Rect, r: &Rect) -> bool {
    let mid = (cb[1] + cb[3]) / 2.0;
    let pad = ((cb[3] - cb[1]) * 0.5).max(4.0);
    r[1] - pad <= mid && mid <= r[3] + pad
}

/// The gap from the box to `r` on the reading side (right, or left for
/// right-to-left), or `None` when `r` is not beside the box.
fn gap(cb: &Rect, r: &Rect, rtl: bool) -> Option<f64> {
    let g = if rtl { cb[0] - r[2] } else { r[0] - cb[2] };
    (g > -((cb[2] - cb[0]) * 0.5).max(2.0) && g <= MAX_GAP).then_some(g.max(0.0))
}

/// One recognized word of the page.
struct Word {
    text: String,
    rect: Rect,
    strokes: Vec<String>,
}

fn words(json: &[u8]) -> Vec<Word> {
    let Ok(v) = serde_json::from_slice::<Value>(json) else {
        return Vec::new();
    };
    v.get("words")
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
        .filter_map(|w| {
            let text = w.get("text")?.as_str()?.trim().to_owned();
            let b = w.get("bbox")?.as_array()?;
            let n = |i: usize| b.get(i).and_then(Value::as_f64);
            let strokes = w
                .get("strokes")
                .and_then(Value::as_array)
                .map(|a| {
                    a.iter()
                        .filter_map(Value::as_str)
                        .map(str::to_owned)
                        .collect()
                })
                .unwrap_or_default();
            (!text.is_empty()).then_some(Word {
                text,
                rect: [n(0)?, n(1)?, n(2)?, n(3)?],
                strokes,
            })
        })
        .collect()
}

/// The text of a text box on the line of the box: the line of a
/// multi-line box at the height of the checkbox.
fn text_box_line(obj: &serde_json::Map<String, Value>, r: &Rect, cb: &Rect) -> String {
    let plain = text::plain(obj.get("md").and_then(Value::as_str).unwrap_or(""));
    let lines: Vec<&str> = plain.lines().filter(|l| !l.trim().is_empty()).collect();
    if lines.len() <= 1 {
        return lines
            .first()
            .map(|l| l.trim().to_owned())
            .unwrap_or_default();
    }
    let size = obj
        .get("style")
        .and_then(|s| s.get("size"))
        .and_then(Value::as_f64)
        .unwrap_or(14.0);
    let mid = (cb[1] + cb[3]) / 2.0;
    let i = (((mid - r[1] - 4.0) / (size * 1.3)).max(0.0) as usize).min(lines.len() - 1);
    lines[i].trim().to_owned()
}

/// The text next to checkbox `cb` among the page's objects and recognized
/// words; empty when there is none.
pub(super) fn label_of(
    cb: &serde_json::Map<String, Value>,
    objects: &[&serde_json::Map<String, Value>],
    recognized: Option<&[u8]>,
) -> String {
    let at = rect(cb);
    let words = recognized.map(words).unwrap_or_default();
    // Strokes the box names as its label come first.
    let label: Vec<&str> = cb
        .get("label")
        .and_then(Value::as_array)
        .map(|a| a.iter().filter_map(Value::as_str).collect())
        .unwrap_or_default();
    if !label.is_empty() {
        let mut named: Vec<&Word> = words
            .iter()
            .filter(|w| w.strokes.iter().any(|s| label.contains(&s.as_str())))
            .collect();
        if !named.is_empty() {
            let rtl = named.iter().any(|w| rtl_text(&w.text));
            named.sort_by(|a, b| a.rect[0].total_cmp(&b.rect[0]));
            if rtl {
                named.reverse();
            }
            return join(named.iter().map(|w| w.text.as_str()));
        }
    }
    // Other checkboxes on the line end this one's text.
    let others: Vec<Rect> = objects
        .iter()
        .filter(|o| ObjectKind::of(o) == ObjectKind::Checkbox && o.get("id") != cb.get("id"))
        .map(|o| rect(o))
        .filter(|r| same_line(&at, r))
        .collect();
    let mut best: Option<(f64, String)> = None;
    for rtl in [false, true] {
        let stop = others
            .iter()
            .map(|r| if rtl { at[0] - r[2] } else { r[0] - at[2] })
            .filter(|g| *g > 0.0)
            .fold(f64::INFINITY, f64::min);
        let mut consider = |g: f64, t: String| {
            if !t.is_empty() && g < stop && best.as_ref().is_none_or(|(bg, _)| g < *bg) {
                best = Some((g, t));
            }
        };
        for o in objects {
            if ObjectKind::of(o) != ObjectKind::Text {
                continue;
            }
            let r = rect(o);
            if !same_line(&at, &r) {
                continue;
            }
            if let Some(g) = gap(&at, &r, rtl) {
                let t = text_box_line(o, &r, &at);
                if rtl == rtl_text(&t) || !rtl {
                    consider(g, t);
                }
            }
        }
        // Recognized words on the line, from the box up to the next box.
        let mut row: Vec<(f64, &Word)> = words
            .iter()
            .filter(|w| same_line(&at, &w.rect))
            .filter_map(|w| {
                let d = if rtl {
                    at[0] - w.rect[2]
                } else {
                    w.rect[0] - at[2]
                };
                (d > -2.0 && d < stop).then_some((d, w))
            })
            .collect();
        row.sort_by(|a, b| a.0.total_cmp(&b.0));
        if let Some((first, _)) = row.first().copied()
            && first <= MAX_GAP
            && (!rtl || row.iter().any(|(_, w)| rtl_text(&w.text)))
        {
            // Words follow each other with gaps under the gap limit.
            let mut kept = vec![row[0].1];
            for pair in row.windows(2) {
                let (a, b) = (pair[0].1, pair[1].1);
                let space = if rtl {
                    a.rect[0] - b.rect[2]
                } else {
                    b.rect[0] - a.rect[2]
                };
                if space > MAX_GAP {
                    break;
                }
                kept.push(b);
            }
            consider(first.max(0.0), join(kept.iter().map(|w| w.text.as_str())));
        }
        if best.is_some() {
            break;
        }
    }
    best.map(|(_, t)| t).unwrap_or_default()
}

fn join<'a>(words: impl Iterator<Item = &'a str>) -> String {
    words.collect::<Vec<_>>().join(" ")
}

fn rtl_text(s: &str) -> bool {
    s.chars()
        .find(|c| c.is_alphabetic())
        .is_some_and(|c| matches!(c as u32, 0x0590..=0x08FF | 0xFB1D..=0xFDFF | 0xFE70..=0xFEFF))
}

/// The day of a page from `book.json`: its `plannerDate` when that is a
/// day (`YYYY-MM-DD`), by page id.
pub(super) fn page_days(book_json: &[u8]) -> std::collections::HashMap<String, String> {
    let Ok(v) = serde_json::from_slice::<Value>(book_json) else {
        return Default::default();
    };
    v.get("pages")
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
        .filter_map(|p| {
            let id = p.get("id")?.as_str()?;
            let date = p.get("plannerDate")?.as_str()?.trim();
            chrono::NaiveDate::parse_from_str(date, "%Y-%m-%d").ok()?;
            Some((id.to_owned(), date.to_owned()))
        })
        .collect()
}
