// SPDX-License-Identifier: GPL-3.0-or-later

//! The selective eraser (PEN-11): erase only pen ink, highlights, shapes,
//! tape, one color or the active layer, with the whole-stroke and precise
//! erasers of PEN-10, and "erase all of this kind on this page".
//!
//! Erasers never touch strokes on hidden, locked or deleted layers.

use crate::ids::LayerId;
use crate::ink::{Stroke, Tool, fields};

use super::{Entry, PageChange, PageEditor, cut, points_bbox};

type P = (f64, f64);

/// What an eraser may touch. With every kind off, all kinds pass.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct EraseFilter {
    pub ink: bool,
    pub highlights: bool,
    pub shapes: bool,
    pub tape: bool,
    /// `#RRGGBB` or `#RRGGBBAA`; colors within ΔE 5 count as the same.
    pub color: Option<String>,
    pub layer: Option<LayerId>,
}

/// The kind of a stroke for the filters and the lasso.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum StrokeKind {
    Ink,
    Highlight,
    Shape,
    Tape,
}

pub fn kind_of(s: &Stroke) -> StrokeKind {
    match s.style.tool {
        Tool::Tape => StrokeKind::Tape,
        Tool::Highlighter => StrokeKind::Highlight,
        _ if s.shape().is_some() => StrokeKind::Shape,
        _ => StrokeKind::Ink,
    }
}

fn srgb_to_lab(hex: &str) -> Option<[f64; 3]> {
    let h = hex.strip_prefix('#')?;
    if h.len() < 6 {
        return None;
    }
    let c = |i: usize| -> Option<f64> {
        let v = f64::from(u8::from_str_radix(h.get(i..i + 2)?, 16).ok()?) / 255.0;
        Some(if v <= 0.04045 {
            v / 12.92
        } else {
            ((v + 0.055) / 1.055).powf(2.4)
        })
    };
    let (r, g, b) = (c(0)?, c(2)?, c(4)?);
    let x = (0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.95047;
    let y = 0.2126 * r + 0.7152 * g + 0.0722 * b;
    let z = (0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.08883;
    let f = |t: f64| {
        if t > 0.008856 {
            t.cbrt()
        } else {
            7.787 * t + 16.0 / 116.0
        }
    };
    let (fx, fy, fz) = (f(x), f(y), f(z));
    Some([116.0 * fy - 16.0, 500.0 * (fx - fy), 200.0 * (fy - fz)])
}

/// CIE76 color difference between two `#RRGGBB(AA)` colors.
pub fn delta_e(a: &str, b: &str) -> Option<f64> {
    let (x, y) = (srgb_to_lab(a)?, srgb_to_lab(b)?);
    Some(((x[0] - y[0]).powi(2) + (x[1] - y[1]).powi(2) + (x[2] - y[2]).powi(2)).sqrt())
}

impl EraseFilter {
    /// True when the filter lets the eraser touch `s`.
    pub fn matches(&self, s: &Stroke) -> bool {
        let any_kind = self.ink || self.highlights || self.shapes || self.tape;
        if any_kind {
            let ok = match kind_of(s) {
                StrokeKind::Ink => self.ink,
                StrokeKind::Highlight => self.highlights,
                StrokeKind::Shape => self.shapes,
                StrokeKind::Tape => self.tape,
            };
            if !ok {
                return false;
            }
        }
        if let Some(c) = &self.color
            && delta_e(c, s.style.color.as_str()).is_none_or(|d| d > 5.0)
        {
            return false;
        }
        if let Some(l) = &self.layer
            && &s.layer != l
        {
            return false;
        }
        true
    }
}

impl PageEditor {
    fn erasable(&self, e: &Entry, filter: &EraseFilter) -> bool {
        self.editable_layer(&e.stroke.layer) && filter.matches(&e.stroke)
    }

    /// Whole-stroke eraser with a filter. One undo step.
    pub fn erase_strokes_filtered(
        &mut self,
        path: &[P],
        radius: f64,
        filter: &EraseFilter,
    ) -> PageChange {
        let Some(bbox) = points_bbox(path) else {
            return PageChange::default();
        };
        let radius = radius.max(0.0);
        let hit: Vec<Stroke> = self
            .near(bbox, radius)
            .into_iter()
            .filter(|e| self.erasable(e, filter))
            .filter(|e| {
                crate::ink::geometry::polylines_distance(&e.centerline, path)
                    <= radius + e.half_width
            })
            .map(|e| e.stroke.clone())
            .collect();
        let fills = self.fills_hit(path, radius, filter);
        self.commit_all(hit, Vec::new(), fills, Vec::new())
    }

    /// Precise eraser with a filter. A filled shape that is cut loses its
    /// fill and becomes an open line. One undo step.
    pub fn erase_partial_filtered(
        &mut self,
        path: &[P],
        radius: f64,
        filter: &EraseFilter,
    ) -> PageChange {
        let Some(bbox) = points_bbox(path) else {
            return PageChange::default();
        };
        let radius = radius.max(0.0);
        let mut before = Vec::new();
        let mut after = Vec::new();
        for e in self.near(bbox, radius) {
            if !self.erasable(e, filter) {
                continue;
            }
            let Some(pieces) = cut(&e.stroke.points, &e.centerline, path, radius) else {
                continue;
            };
            before.push(e.stroke.clone());
            for points in pieces {
                let mut piece = e.stroke.clone();
                piece.id = crate::ids::StrokeId::generate();
                piece.points = points;
                piece.extra.remove(fields::SHAPE);
                piece.extra.remove(fields::FILL);
                piece.extra.insert(
                    fields::FROM.to_owned(),
                    serde_json::Value::String(e.stroke.id.to_string()),
                );
                after.push(piece);
            }
        }
        let (fills_before, fills_after) = self.fills_cut(path, radius, filter);
        self.commit_all(before, after, fills_before, fills_after)
    }

    fn matching(&self, filter: &EraseFilter) -> Vec<Stroke> {
        self.entries
            .values()
            .filter(|e| self.erasable(e, filter))
            .map(|e| e.stroke.clone())
            .collect()
    }

    /// Erases every stroke on this page that passes the filter ("Erase all
    /// of this kind"). One undo step.
    pub fn erase_all(&mut self, filter: &EraseFilter) -> PageChange {
        let hit = self.matching(filter);
        self.commit(hit, Vec::new())
    }

    /// How many strokes "Erase all" would remove.
    pub fn count_matching(&self, filter: &EraseFilter) -> u32 {
        self.entries
            .values()
            .filter(|e| self.erasable(e, filter))
            .count() as u32
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::edit::tests::{editor, horizontal, pen};
    use crate::ink::{Color, StrokeStyle};

    #[test]
    fn highlights_filter_leaves_ink() {
        let (_dir, mut ed) = editor();
        let ink = ed.add_stroke(pen(), horizontal(10.0)).unwrap();
        let hl = ed
            .add_stroke(
                StrokeStyle::for_pen(Tool::Highlighter, Color::rgba(255, 225, 77, 255), 14.0),
                horizontal(10.0),
            )
            .unwrap();
        let only_hl = EraseFilter {
            highlights: true,
            ..EraseFilter::default()
        };
        assert_eq!(ed.count_matching(&only_hl), 1);
        let change = ed.erase_partial_filtered(&[(50.0, 0.0), (50.0, 20.0)], 4.0, &only_hl);
        assert_eq!(change.removed, vec![hl.id.clone()]);
        assert!(ed.stroke(&ink.id).is_some());
        // The whole-stroke eraser takes the left piece of the highlight.
        let change = ed.erase_strokes_filtered(&[(10.0, 10.0)], 4.0, &only_hl);
        assert_eq!(change.removed.len(), 1);
        assert_eq!(ed.strokes().len(), 2);
        assert!(ed.stroke(&ink.id).is_some());
    }

    #[test]
    fn color_filter_uses_delta_e() {
        assert!(delta_e("#1A1A1AFF", "#1B1A1A").unwrap() < 1.0);
        assert!(delta_e("#FF0000", "#0000FF").unwrap() > 50.0);
        let (_dir, mut ed) = editor();
        let red = StrokeStyle::for_pen(Tool::Ballpoint, Color::rgba(220, 30, 30, 255), 1.0);
        ed.add_stroke(red, horizontal(10.0)).unwrap();
        ed.add_stroke(pen(), horizontal(30.0)).unwrap();
        let near_red = EraseFilter {
            color: Some("#DA1F1F".into()),
            ..EraseFilter::default()
        };
        assert_eq!(ed.count_matching(&near_red), 1);
        let change = ed.erase_all(&near_red);
        assert_eq!(change.removed.len(), 1);
        assert_eq!(ed.strokes().len(), 1);
        ed.undo();
        assert_eq!(ed.strokes().len(), 2);
    }

    #[test]
    #[ignore = "release timing test: cargo test --release -- --ignored"]
    fn erase_all_on_5000_strokes_is_fast() {
        let (_dir, mut ed) = editor();
        let strokes: Vec<Stroke> = (0..5000)
            .map(|i| {
                let pts = (0..20)
                    .map(|k| crate::ink::InkPoint::new(f64::from(k), f64::from(i % 800), k as u32))
                    .collect();
                let mut s = ed.new_stroke(&LayerId::main(), format!("a{i}"), pen(), pts);
                if i % 2 == 0 {
                    s.style.tool = Tool::Highlighter;
                }
                s
            })
            .collect();
        ed.commit(Vec::new(), strokes);
        let filter = EraseFilter {
            highlights: true,
            ..EraseFilter::default()
        };
        let t = std::time::Instant::now();
        let change = ed.erase_all(&filter);
        let ms = t.elapsed().as_millis();
        eprintln!("erase all 2,500 of 5,000 strokes: {ms} ms");
        assert_eq!(change.removed.len(), 2500);
        assert!(ms < 200, "{ms} ms");
    }
}
