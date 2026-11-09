// SPDX-License-Identifier: GPL-3.0-or-later

//! Tidying a page: smart alignment while dragging, align and distribute
//! (PEN-24), straighten and reflow (PEN-25), geometric Restyle (PEN-27),
//! measuring (PEN-21), and the bounds and minimap of a whiteboard
//! (PAG-11).

use std::collections::{HashMap, HashSet};

use crate::error::{Error, Result};
use crate::ids::StrokeId;
use crate::ink::geometry::{self, Transform};
use crate::ink::{InkPoint, Stroke};
use crate::measure::{self, Measurement};
use crate::objects::{self as obj, ObjectJson, ObjectKind};
use crate::smartink::{self, Ink};

use super::{PageChange, PageEditor, Selection, StrokeView};

type P = (f64, f64);

/// Snapping distance while dragging: 2 mm at paper scale.
pub const SNAP_DISTANCE: f64 = 2.0 * 72.0 / 25.4;

/// The result of smart alignment for a drag.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct SnapResult {
    /// The drag after snapping.
    pub dx: f64,
    pub dy: f64,
    /// Guide lines to draw, `x0, y0, x1, y1` each.
    pub guides: Vec<f64>,
    /// The gap when three or more items are now equally spaced.
    pub spacing: Option<f64>,
}

fn translate(dx: f64, dy: f64) -> Transform {
    [1.0, 0.0, 0.0, 1.0, dx, dy]
}

fn invert(m: &Transform) -> Option<Transform> {
    let det = m[0] * m[3] - m[1] * m[2];
    if det.abs() < 1e-12 {
        return None;
    }
    let (a, b, c, d) = (m[3] / det, -m[1] / det, -m[2] / det, m[0] / det);
    Some([a, b, c, d, -(a * m[4] + c * m[5]), -(b * m[4] + d * m[5])])
}

fn feats(lo: f64, hi: f64) -> [f64; 3] {
    [lo, (lo + hi) / 2.0, hi]
}

impl PageEditor {
    /// Moves groups of items, each by its own transform, as one undo step.
    /// Ink anchored to a moved table moves with it.
    pub(crate) fn transform_units(&mut self, units: &[(Selection, Transform)]) -> PageChange {
        if self.is_locked() {
            return PageChange::default();
        }
        let mut before = Vec::new();
        let mut after = Vec::new();
        let mut obj_before = Vec::new();
        let mut obj_after = Vec::new();
        let mut seen: HashSet<String> = HashSet::new();
        for (sel, m) in units {
            if *m == geometry::IDENTITY {
                continue;
            }
            let mut strokes = self.selected_strokes(sel);
            let objects = self.selected_objects(sel);
            let tables: HashSet<String> = objects
                .iter()
                .filter(|o| ObjectKind::of(o) == ObjectKind::Table)
                .filter_map(|o| obj::id_of(o).map(str::to_owned))
                .collect();
            for s in self.anchored_to(&tables) {
                if !strokes.iter().any(|x| x.id == s.id) {
                    strokes.push(s);
                }
            }
            for s in strokes {
                if !seen.insert(s.id.to_string()) {
                    continue;
                }
                let mut moved = s.clone();
                let old = moved.transform.unwrap_or(geometry::IDENTITY);
                moved.transform = Some(geometry::compose(m, &old));
                before.push(s);
                after.push(moved);
            }
            for o in objects {
                let Some(id) = obj::id_of(&o).map(str::to_owned) else {
                    continue;
                };
                if !seen.insert(id) {
                    continue;
                }
                let mut moved = o.clone();
                obj::transform(&mut moved, m);
                obj_before.push(o);
                obj_after.push(moved);
            }
        }
        self.commit_all(before, after, obj_before, obj_after)
    }

    /// The units align and distribute move: each group as one, every
    /// other stroke and object on its own.
    fn units_of(&self, sel: &Selection) -> Vec<(Selection, [f64; 4])> {
        let mut groups: HashMap<String, Selection> = HashMap::new();
        let mut out = Vec::new();
        for id in &sel.strokes {
            let Some(e) = self.entries.get(id) else {
                continue;
            };
            match e.stroke.group() {
                Some(g) => groups
                    .entry(g.to_owned())
                    .or_default()
                    .strokes
                    .push(id.clone()),
                None => out.push(Selection {
                    strokes: vec![id.clone()],
                    ..Selection::default()
                }),
            }
        }
        for id in &sel.objects {
            let Some(o) = self.objects.get(id) else {
                continue;
            };
            match obj::group_of(&o.json) {
                Some(g) => groups
                    .entry(g.to_owned())
                    .or_default()
                    .objects
                    .push(id.clone()),
                None => out.push(Selection {
                    objects: vec![id.clone()],
                    ..Selection::default()
                }),
            }
        }
        let mut keys: Vec<String> = groups.keys().cloned().collect();
        keys.sort();
        for k in keys {
            out.push(groups.remove(&k).unwrap_or_default());
        }
        out.into_iter()
            .filter_map(|u| self.selection_bounds(&u).map(|b| (u, b)))
            .collect()
    }

    /// Aligns the selection (PEN-24): `left`, `center`, `right`, `top`,
    /// `middle` or `bottom`, to the selection's box. One undo step.
    pub fn align(&mut self, sel: &Selection, how: &str) -> Result<PageChange> {
        let units = self.units_of(sel);
        let Some(all) = self.selection_bounds(sel) else {
            return Ok(PageChange::default());
        };
        let moves: Vec<(Selection, Transform)> = units
            .into_iter()
            .map(|(u, b)| {
                let (dx, dy) = match how {
                    "left" => (all[0] - b[0], 0.0),
                    "center" => ((all[0] + all[2]) / 2.0 - (b[0] + b[2]) / 2.0, 0.0),
                    "right" => (all[2] - b[2], 0.0),
                    "top" => (0.0, all[1] - b[1]),
                    "middle" => (0.0, (all[1] + all[3]) / 2.0 - (b[1] + b[3]) / 2.0),
                    "bottom" => (0.0, all[3] - b[3]),
                    _ => (f64::NAN, 0.0),
                };
                (u, translate(dx, dy))
            })
            .collect();
        if moves.iter().any(|(_, m)| m[4].is_nan()) {
            return Err(Error::InvalidArgument(format!("unknown alignment {how:?}")));
        }
        Ok(self.transform_units(&moves))
    }

    /// Spreads the selection evenly: `horizontal` or `vertical`, keeping
    /// the first and last in place. One undo step.
    pub fn distribute(&mut self, sel: &Selection, axis: &str) -> Result<PageChange> {
        let horizontal = match axis {
            "horizontal" => true,
            "vertical" => false,
            _ => return Err(Error::InvalidArgument(format!("unknown axis {axis:?}"))),
        };
        let mut units = self.units_of(sel);
        if units.len() < 3 {
            return Ok(PageChange::default());
        }
        let (lo, hi) = if horizontal { (0, 2) } else { (1, 3) };
        units.sort_by(|a, b| (a.1[lo] + a.1[hi]).total_cmp(&(b.1[lo] + b.1[hi])));
        let total: f64 = units.iter().map(|(_, b)| b[hi] - b[lo]).sum();
        let span = units[units.len() - 1].1[hi] - units[0].1[lo];
        let gap = (span - total) / (units.len() - 1) as f64;
        let mut cursor = units[0].1[lo];
        let mut moves = Vec::new();
        for (u, b) in units {
            let d = cursor - b[lo];
            cursor += b[hi] - b[lo] + gap;
            let m = if horizontal {
                translate(d, 0.0)
            } else {
                translate(0.0, d)
            };
            moves.push((u, m));
        }
        Ok(self.transform_units(&moves))
    }

    /// Smart alignment while dragging (PEN-24): the drag `dx`, `dy`
    /// adjusted so an edge or center meets the page, the template grid
    /// (`grid`) or other items (`objects`) within 2 mm.
    pub fn snap(&self, sel: &Selection, dx: f64, dy: f64, grid: bool, objects: bool) -> SnapResult {
        let mut result = SnapResult {
            dx,
            dy,
            ..SnapResult::default()
        };
        let Some(b0) = self.selection_bounds(sel) else {
            return result;
        };
        let b = [b0[0] + dx, b0[1] + dy, b0[2] + dx, b0[3] + dy];
        let width = self.page().width().unwrap_or(f64::NAN);
        let height = self.page().height().unwrap_or(f64::NAN);
        let mut xs: Vec<(f64, [f64; 2])> = Vec::new();
        let mut ys: Vec<(f64, [f64; 2])> = Vec::new();
        if width.is_finite() {
            let m = crate::template::MARGIN;
            for x in [0.0, width / 2.0, width, m, width - m] {
                xs.push((x, [0.0, height.max(b[3])]));
            }
        }
        if height.is_finite() {
            for y in [0.0, height / 2.0, height] {
                ys.push((y, [0.0, width.max(b[2])]));
            }
        }
        if grid {
            let t = crate::template::normalize(self.template());
            let h = if height.is_finite() {
                height
            } else {
                b[3] + 200.0
            };
            for y in smartink::template_lines(t, h) {
                if (y - b[1]).abs() < 50.0 || (y - b[3]).abs() < 50.0 {
                    ys.push((y, [0.0, if width.is_finite() { width } else { b[2] }]));
                }
            }
            if matches!(t, "grid" | "dotted") {
                let step = crate::template::GRID_SPACING;
                let k0 = (b[0] / step).floor() as i64 - 1;
                let k1 = (b[2] / step).ceil() as i64 + 1;
                for k in k0..=k1 {
                    xs.push((
                        k as f64 * step,
                        [0.0, if height.is_finite() { height } else { b[3] }],
                    ));
                }
            }
        }
        let picked: HashSet<String> = sel
            .strokes
            .iter()
            .map(|s| s.to_string())
            .chain(sel.objects.iter().cloned())
            .collect();
        let mut others: Vec<[f64; 4]> = Vec::new();
        if objects {
            for k in self.keys_near(b, 300.0) {
                let (id, bb) = match &k {
                    super::Key::Stroke(id) => match self.entries.get(id) {
                        Some(e) => (id.to_string(), e.view.bbox),
                        None => continue,
                    },
                    super::Key::Object(id) => match self.objects.get(id) {
                        Some(o) => (id.clone(), super::view_bbox(&o.view)),
                        None => continue,
                    },
                };
                if picked.contains(&id) {
                    continue;
                }
                others.push(bb);
                for x in feats(bb[0], bb[2]) {
                    xs.push((x, [bb[1].min(b[1]), bb[3].max(b[3])]));
                }
                for y in feats(bb[1], bb[3]) {
                    ys.push((y, [bb[0].min(b[0]), bb[2].max(b[2])]));
                }
            }
        }
        let best = |mine: [f64; 3], targets: &[(f64, [f64; 2])]| -> Option<(f64, f64, [f64; 2])> {
            let mut best: Option<(f64, f64, [f64; 2])> = None;
            for m in mine {
                for (t, span) in targets {
                    let d = t - m;
                    if d.abs() <= SNAP_DISTANCE && best.is_none_or(|(bd, _, _)| d.abs() < bd.abs())
                    {
                        best = Some((d, *t, *span));
                    }
                }
            }
            best
        };
        let mut snapped_x = false;
        if let Some((d, x, span)) = best(feats(b[0], b[2]), &xs) {
            result.dx += d;
            result.guides.extend([x, span[0], x, span[1]]);
            snapped_x = true;
        }
        if let Some((d, y, span)) = best(feats(b[1], b[3]), &ys) {
            result.dy += d;
            result.guides.extend([span[0], y, span[1], y]);
        }
        // Equal spacing between neighbors in the same row.
        let nb = [
            b0[0] + result.dx,
            b0[1] + result.dy,
            b0[2] + result.dx,
            b0[3] + result.dy,
        ];
        let same_row = |o: &[f64; 4]| o[1] < nb[3] && o[3] > nb[1];
        let left = others
            .iter()
            .filter(|o| same_row(o) && o[2] <= nb[0] + SNAP_DISTANCE)
            .max_by(|a, b| a[2].total_cmp(&b[2]));
        let right = others
            .iter()
            .filter(|o| same_row(o) && o[0] >= nb[2] - SNAP_DISTANCE)
            .min_by(|a, b| a[0].total_cmp(&b[0]));
        if let (Some(l), Some(r)) = (left, right) {
            let gl = nb[0] - l[2];
            let gr = r[0] - nb[2];
            if (gl - gr).abs() <= 2.0 * SNAP_DISTANCE && gl > 0.0 && gr > 0.0 && !snapped_x {
                let shift = (gr - gl) / 2.0;
                result.dx += shift;
                result.spacing = Some((gl + gr) / 2.0);
            } else if (gl - gr).abs() < 0.01 {
                result.spacing = Some(gl);
            }
        }
        result
    }

    /// Strokes of a selection as Smart Ink sees them, with their ids;
    /// shapes are left out (drawings are not handwriting).
    fn handwriting(&self, sel: &Selection) -> (Vec<StrokeId>, Vec<Ink>) {
        let mut ids = Vec::new();
        let mut items = Vec::new();
        for id in &sel.strokes {
            let Some(e) = self.entries.get(id) else {
                continue;
            };
            if e.stroke.shape().is_some() || !self.editable_layer(&e.stroke.layer) {
                continue;
            }
            ids.push(id.clone());
            items.push(Ink {
                bbox: e.view.bbox,
                points: e.centerline.clone(),
            });
        }
        (ids, items)
    }

    /// Straightens handwriting (PEN-25): each line is rotated level and
    /// moved onto the nearest template line. One undo step.
    pub fn straighten(&mut self, sel: &Selection) -> PageChange {
        let (ids, items) = self.handwriting(sel);
        if items.is_empty() {
            return PageChange::default();
        }
        let angle = smartink::dominant_angle(&items);
        let lines = smartink::segment(&items, angle);
        let h = self.page().height().unwrap_or(f64::INFINITY);
        let template_y = smartink::template_lines(self.template(), h);
        let moves: Vec<(Selection, Transform)> = lines
            .iter()
            .map(|l| {
                let m = smartink::straighten_transform(l, &template_y);
                let strokes = l
                    .words
                    .iter()
                    .flat_map(|w| w.members.iter().map(|&i| ids[i].clone()))
                    .collect();
                (
                    Selection {
                        strokes,
                        ..Selection::default()
                    },
                    m,
                )
            })
            .collect();
        self.transform_units(&moves)
    }

    /// Reflows a handwritten paragraph to `width` (PEN-25): words move,
    /// they are not distorted. `rtl` None decides per selection by the
    /// notebook direction. One undo step.
    pub fn reflow(&mut self, sel: &Selection, width: f64, rtl: Option<bool>) -> PageChange {
        let (ids, items) = self.handwriting(sel);
        if items.is_empty() || !width.is_finite() || width <= 0.0 {
            return PageChange::default();
        }
        let lines = smartink::segment(&items, 0.0);
        let rtl = rtl.unwrap_or(self.is_rtl());
        let moves: Vec<(Selection, Transform)> = smartink::reflow(&lines, width, rtl)
            .into_iter()
            .map(|(w, m)| {
                (
                    Selection {
                        strokes: w.members.iter().map(|&i| ids[i].clone()).collect(),
                        ..Selection::default()
                    },
                    m,
                )
            })
            .collect();
        self.transform_units(&moves)
    }

    /// The strokes Restyle would produce, page coordinates in the stroke's
    /// own frame (`amount` 0 to 1).
    fn restyled(&self, sel: &Selection, amount: f64) -> Vec<Stroke> {
        let (ids, items) = self.handwriting(sel);
        if items.is_empty() {
            return Vec::new();
        }
        let angle = smartink::dominant_angle(&items);
        let lines = smartink::segment(&items, angle);
        let heights: Vec<f64> = lines
            .iter()
            .flat_map(|l| l.words.iter().map(|w| w.bbox[3] - w.bbox[1]))
            .collect();
        let mut sorted = heights.clone();
        sorted.sort_by(f64::total_cmp);
        let target = sorted.get(sorted.len() / 2).copied().unwrap_or(10.0);
        let mut out = Vec::new();
        for l in &lines {
            let mut gaps: Vec<f64> = l
                .words
                .windows(2)
                .map(|w| w[1].bbox[0] - w[0].bbox[2])
                .collect();
            gaps.sort_by(f64::total_cmp);
            let gap = gaps.get(gaps.len() / 2).copied().unwrap_or(0.0);
            let mut shift = 0.0;
            for (k, w) in l.words.iter().enumerate() {
                if k > 0 {
                    let prev = &l.words[k - 1];
                    shift += gap - (w.bbox[0] - prev.bbox[2]);
                }
                let strokes: Vec<Vec<P>> =
                    w.members.iter().map(|&i| items[i].points.clone()).collect();
                let h = w.bbox[3] - w.bbox[1];
                let origin = (w.bbox[0], w.bbox[3]);
                let new =
                    smartink::restyle_word(&strokes, l.angle, origin, h, target, shift, amount);
                for (&i, pts) in w.members.iter().zip(new) {
                    let Some(e) = self.entries.get(&ids[i]) else {
                        continue;
                    };
                    let xf = e.stroke.transform.unwrap_or(geometry::IDENTITY);
                    let Some(inv) = invert(&xf) else { continue };
                    let mut s = e.stroke.clone();
                    let base = self
                        .originals
                        .get(&s.id)
                        .cloned()
                        .unwrap_or_else(|| s.points.clone());
                    s.points = base
                        .iter()
                        .zip(pts)
                        .map(|(o, p)| {
                            let q = geometry::apply(&inv, p);
                            InkPoint {
                                x: (q.0 * 100.0).round() as i32,
                                y: (q.1 * 100.0).round() as i32,
                                ..*o
                            }
                        })
                        .collect();
                    out.push(s);
                }
            }
        }
        out
    }

    /// A preview of Restyle without changing the page (PEN-27).
    pub fn restyle_preview(&self, sel: &Selection, amount: f64) -> Vec<StrokeView> {
        self.restyled(sel, amount)
            .into_iter()
            .map(|s| super::Entry::new(s).view)
            .collect()
    }

    /// Applies Restyle (PEN-27). The points before the first Restyle are
    /// kept while the page is open, for "Restore original". One undo
    /// step.
    pub fn restyle(&mut self, sel: &Selection, amount: f64) -> PageChange {
        let after = self.restyled(sel, amount);
        let mut before = Vec::new();
        for s in &after {
            if let Some(e) = self.entries.get(&s.id) {
                self.originals
                    .entry(s.id.clone())
                    .or_insert_with(|| e.stroke.points.clone());
                before.push(e.stroke.clone());
            }
        }
        self.commit(before, after)
    }

    /// Puts back the points from before Restyle, exactly. One undo step.
    pub fn restore_original(&mut self, sel: &Selection) -> PageChange {
        let mut before = Vec::new();
        let mut after = Vec::new();
        for id in &sel.strokes {
            let (Some(e), Some(orig)) = (self.entries.get(id), self.originals.get(id)) else {
                continue;
            };
            let mut s = e.stroke.clone();
            s.points = orig.clone();
            before.push(e.stroke.clone());
            after.push(s);
        }
        let change = self.commit(before, after);
        for id in &sel.strokes {
            self.originals.remove(id);
        }
        change
    }

    /// Measures strokes (PEN-21): one open line gives its length, two
    /// lines the angle between them, a closed shape its area and
    /// perimeter. `scale` is the drawing scale (1 for 1:1).
    pub fn measure_strokes(&self, ids: &[StrokeId], scale: f64) -> Option<Measurement> {
        let lines: Vec<(Vec<P>, bool)> = ids
            .iter()
            .filter_map(|id| self.entries.get(id))
            .map(|e| {
                let xf = e.stroke.transform.unwrap_or(geometry::IDENTITY);
                match e.stroke.shape() {
                    Some(m) => {
                        let paths = crate::shapes::render::centerlines(m);
                        let closed = paths.first().is_some_and(|p| p.closed);
                        let mut pts: Vec<P> = paths
                            .first()
                            .map(|p| p.points.iter().map(|q| geometry::apply(&xf, *q)).collect())
                            .unwrap_or_default();
                        if closed && let Some(&f) = pts.first() {
                            pts.push(f);
                        }
                        (pts, closed)
                    }
                    None => {
                        let pts = e.centerline.clone();
                        let len = measure::polyline_length(&pts);
                        let closed = pts.len() > 3
                            && (pts[0].0 - pts[pts.len() - 1].0)
                                .hypot(pts[0].1 - pts[pts.len() - 1].1)
                                < 0.1 * len;
                        (pts, closed)
                    }
                }
            })
            .collect();
        match lines.as_slice() {
            [(pts, true)] => {
                let mut ring = pts.clone();
                ring.pop();
                Some(measure::area(
                    measure::polygon_area(&ring),
                    measure::polyline_length(pts),
                    scale,
                ))
            }
            [(pts, false)] => Some(measure::length(measure::polyline_length(pts), scale)),
            [(a, _), (b, _)] if a.len() >= 2 && b.len() >= 2 => {
                let da = (a[a.len() - 1].0 - a[0].0, a[a.len() - 1].1 - a[0].1);
                let db = (b[b.len() - 1].0 - b[0].0, b[b.len() - 1].1 - b[0].1);
                Some(measure::angle_between(da, db))
            }
            _ => None,
        }
    }

    /// The box around everything on the page, or `None` when it is empty.
    pub fn content_bounds(&self) -> Option<[f64; 4]> {
        self.index_envelope()
    }

    /// A small SVG picture of the whole board (PAG-13 minimap, #187): the
    /// ink of the visible layers along its lines in its own colors, at
    /// least 1 % of the board wide so it shows at the minimap's size;
    /// objects as soft boxes and frames as outlines. The view box is the
    /// content box moved to 0, 0. There is no background: the app paints
    /// the page color it uses for the canvas, in either theme.
    pub fn minimap_svg(&self) -> String {
        use std::fmt::Write as _;
        let Some(b) = self.content_bounds() else {
            return "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 1 1\"></svg>\n".into();
        };
        let (w, h) = ((b[2] - b[0]).max(1.0), (b[3] - b[1]).max(1.0));
        let min_width = w.max(h) / 100.0;
        // Points closer than this are one point at the minimap's size.
        let step = min_width / 2.0;
        let shown = |layer: &str| {
            let id =
                crate::ids::LayerId::parse(layer).unwrap_or_else(|_| crate::ids::LayerId::main());
            let l = self.layer_state(&id);
            l.visible && !l.deleted
        };
        let mut out =
            format!("<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 {w:.1} {h:.1}\">");
        let mut entries: Vec<_> = self
            .entries
            .values()
            .filter(|e| shown(e.stroke.layer.as_str()))
            .collect();
        entries.sort_by(|a, b| {
            (a.stroke.z.as_str(), a.stroke.id.as_str())
                .cmp(&(b.stroke.z.as_str(), b.stroke.id.as_str()))
        });
        let mut objects: Vec<_> = self
            .objects
            .values()
            .filter(|o| shown(&o.view.layer))
            .collect();
        objects.sort_by(|a, b| {
            (a.view.z.as_str(), a.view.id.as_str()).cmp(&(b.view.z.as_str(), b.view.id.as_str()))
        });
        for o in &objects {
            let v = &o.view;
            let bb = super::view_bbox(v);
            let (x, y, bw, bh) = (bb[0] - b[0], bb[1] - b[1], bb[2] - bb[0], bb[3] - bb[1]);
            if v.kind == ObjectKind::Frame {
                let _ = write!(
                    out,
                    "<rect x=\"{x:.1}\" y=\"{y:.1}\" width=\"{bw:.1}\" height=\"{bh:.1}\" fill=\"none\" stroke=\"#6B6B6B\" stroke-width=\"{min_width:.1}\"/>"
                );
            } else {
                let _ = write!(
                    out,
                    "<rect x=\"{x:.1}\" y=\"{y:.1}\" width=\"{bw:.1}\" height=\"{bh:.1}\" fill=\"#8A8A8A\" fill-opacity=\"0.35\"/>"
                );
            }
        }
        for e in entries {
            let pts = &e.centerline;
            let Some(&first) = pts.first() else { continue };
            let color = e.stroke.style.color.as_str().get(..7).unwrap_or("#000000");
            let opacity = e.view.opacity
                * e.stroke
                    .style
                    .color
                    .as_str()
                    .get(7..9)
                    .and_then(|a| u8::from_str_radix(a, 16).ok())
                    .map_or(1.0, |a| f64::from(a) / 255.0);
            let width = (e.half_width * 2.0).max(min_width);
            let mut kept = vec![first];
            for &p in &pts[1..] {
                let last = kept[kept.len() - 1];
                if (p.0 - last.0).hypot(p.1 - last.1) >= step {
                    kept.push(p);
                }
            }
            if let Some(&end) = pts.last()
                && kept.len() > 1
                && kept[kept.len() - 1] != end
            {
                kept.push(end);
            }
            if kept.len() == 1 {
                // A dot.
                kept.push(first);
            }
            let mut points = String::new();
            for p in kept {
                let _ = write!(points, "{:.1},{:.1} ", p.0 - b[0], p.1 - b[1]);
            }
            let _ = write!(
                out,
                "<polyline points=\"{}\" fill=\"none\" stroke=\"{color}\" stroke-opacity=\"{opacity:.2}\" stroke-width=\"{width:.1}\"/>",
                points.trim_end()
            );
        }
        out.push_str("</svg>\n");
        out
    }

    fn index_envelope(&self) -> Option<[f64; 4]> {
        if self.entries.is_empty() && self.objects.is_empty() {
            return None;
        }
        let env = self.index.root().envelope();
        let (lo, hi) = (env.lower(), env.upper());
        Some([lo[0], lo[1], hi[0], hi[1]])
    }

    /// Strokes of a selection with their full data, for copy and moves.
    pub(crate) fn strokes_of(&self, ids: &[StrokeId]) -> Vec<Stroke> {
        ids.iter()
            .filter_map(|id| self.entries.get(id).map(|e| e.stroke.clone()))
            .collect()
    }

    pub(crate) fn objects_of(&self, ids: &[String]) -> Vec<ObjectJson> {
        ids.iter()
            .filter_map(|id| self.objects.get(id).map(|o| o.json.clone()))
            .collect()
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::edit::select::SelectKinds;
    use crate::edit::tests::{editor, horizontal, pen};

    #[test]
    fn align_and_distribute() {
        let (_dir, mut ed) = editor();
        let a = ed
            .add_object(r#"{"type":"image","x":10,"y":10,"w":20,"h":20}"#)
            .unwrap();
        let b = ed
            .add_object(r#"{"type":"image","x":50,"y":40,"w":20,"h":20}"#)
            .unwrap();
        let c = ed
            .add_object(r#"{"type":"image","x":200,"y":5,"w":20,"h":20}"#)
            .unwrap();
        let sel = Selection {
            objects: vec![a.id.clone(), b.id.clone(), c.id.clone()],
            ..Selection::default()
        };
        ed.align(&sel, "top").unwrap();
        for id in [&a.id, &b.id, &c.id] {
            assert_eq!(ed.object_view(id).unwrap().y, 5.0);
        }
        ed.distribute(&sel, "horizontal").unwrap();
        assert_eq!(ed.object_view(&b.id).unwrap().x, 105.0);
        assert!(ed.align(&sel, "diagonal").is_err());
    }

    #[test]
    fn snapping_to_objects_and_spacing() {
        let (_dir, mut ed) = editor();
        let a = ed
            .add_object(r#"{"type":"image","x":100,"y":300,"w":40,"h":40}"#)
            .unwrap();
        ed.add_object(r#"{"type":"image","x":300,"y":300,"w":40,"h":40}"#)
            .unwrap();
        let moving = ed
            .add_object(r#"{"type":"image","x":180,"y":500,"w":40,"h":40}"#)
            .unwrap();
        let sel = Selection {
            objects: vec![moving.id.clone()],
            ..Selection::default()
        };
        // Dragging up close to the row: the top edge snaps to y = 300.
        let r = ed.snap(&sel, 22.0, -198.0, false, true);
        assert_eq!(r.dy, -200.0);
        assert!(!r.guides.is_empty());
        // Nearly centered between the two: equal spacing of 60.
        assert_eq!(r.spacing, Some(60.0));
        assert_eq!(r.dx, 20.0);
        let _ = a;
    }

    #[test]
    fn restyle_and_restore_original_exactly() {
        let (_dir, mut ed) = editor();
        let wavy: Vec<InkPoint> = (0..=100)
            .map(|i| {
                InkPoint::new(
                    f64::from(i),
                    10.0 + (f64::from(i) * 0.9).sin() * 2.0 + f64::from(i) * 0.08,
                    i as u32 * 4,
                )
            })
            .collect();
        let s = ed.add_stroke(pen(), wavy).unwrap();
        let t = ed
            .add_stroke(
                pen(),
                horizontal(12.0)
                    .into_iter()
                    .map(|mut p| {
                        p.x += 15000;
                        p
                    })
                    .collect(),
            )
            .unwrap();
        let original = ed.stroke(&s.id).unwrap().points.clone();
        let sel = ed.select_rect([-10.0, -10.0, 400.0, 100.0], true, SelectKinds::default());
        assert_eq!(sel.strokes.len(), 2);
        let preview = ed.restyle_preview(&sel, 0.6);
        assert_eq!(preview.len(), 2);
        assert_eq!(ed.stroke(&s.id).unwrap().points, original);
        ed.restyle(&sel, 0.6);
        assert_ne!(ed.stroke(&s.id).unwrap().points, original);
        ed.restyle(&sel, 1.0);
        ed.restore_original(&sel);
        assert_eq!(ed.stroke(&s.id).unwrap().points, original);
        let _ = t;
    }

    #[test]
    fn content_bounds_and_minimap() {
        let (_dir, mut ed) = editor();
        assert!(ed.content_bounds().is_none());
        ed.add_stroke(pen(), horizontal(10.0)).unwrap();
        ed.add_object(r#"{"type":"frame","x":500,"y":500,"w":100,"h":80,"title":"A"}"#)
            .unwrap();
        let b = ed.content_bounds().unwrap();
        assert!(b[0] < 1.0 && b[2] >= 600.0 && b[3] >= 580.0);
        let svg = ed.minimap_svg();
        assert!(svg.contains("<rect") && svg.contains("<polyline"));
    }

    /// The `stroke-width` values in a minimap.
    fn widths(svg: &str) -> Vec<f64> {
        svg.split("stroke-width=\"")
            .skip(1)
            .filter_map(|r| r.split('"').next()?.parse().ok())
            .collect()
    }

    #[test]
    fn the_minimap_is_a_picture_of_the_ink() {
        // #187: the ink in its own colors (not grey blocks that vanish on a
        // dark panel), thick enough to see at the minimap's size; objects
        // as soft boxes; frames as outlines. No background: the app paints
        // the page color it uses for the canvas.
        let (_dir, mut ed) = editor();
        let blue = crate::ink::StrokeStyle::for_pen(
            crate::ink::Tool::Ballpoint,
            crate::ink::Color::rgba(0x1F, 0x5F, 0xBF, 255),
            1.0,
        );
        let long: Vec<InkPoint> = (0..=100)
            .map(|i| InkPoint::new(f64::from(i) * 100.0, 0.0, i as u32 * 4).with_pressure(0.5))
            .collect();
        ed.add_stroke(blue, long).unwrap();
        ed.add_stroke(pen(), horizontal(8000.0)).unwrap();
        ed.add_object(r#"{"type":"image","src":"assets/x.png","x":0,"y":2000,"w":2500,"h":2500}"#)
            .unwrap();
        ed.add_object(r#"{"type":"frame","x":5000,"y":3000,"w":2000,"h":2000,"title":"A"}"#)
            .unwrap();
        let svg = ed.minimap_svg();
        assert!(svg.contains("stroke=\"#1F5FBF\""), "{svg}");
        assert!(svg.contains("stroke=\"#000000\""), "{svg}");
        assert!(!svg.contains("#1A1A1A"), "{svg}");
        // 10,000 pt wide: a 1 pt line would be a hundredth of a pixel in a
        // 180 pt panel; it is drawn at least 1 % of the board wide.
        let b = ed.content_bounds().unwrap();
        let side = (b[2] - b[0]).max(b[3] - b[1]);
        assert!(
            widths(&svg).iter().all(|w| *w >= side / 100.0 - 0.05),
            "{:?}",
            widths(&svg)
        );
        // The long stroke is one line across, not a dot.
        assert!(svg.contains("<polyline"), "{svg}");
        // The image is a box of its size, the frame an outline.
        assert!(svg.contains("width=\"2500.0\" height=\"2500.0\""), "{svg}");
        assert!(svg.contains("fill=\"none\""), "{svg}");
        // The view box is the content box, from 0.
        assert!(
            svg.contains(&format!(
                "viewBox=\"0 0 {:.1} {:.1}\"",
                b[2] - b[0],
                b[3] - b[1]
            )),
            "{svg}"
        );
    }

    #[test]
    fn the_minimap_stays_small() {
        let (_dir, mut ed) = editor();
        // A long wobbly stroke keeps only the points that matter at this size.
        let wobble: Vec<InkPoint> = (0..=5000)
            .map(|i| {
                InkPoint::new(f64::from(i), (f64::from(i) * 0.3).sin() * 2.0, i as u32)
                    .with_pressure(0.5)
            })
            .collect();
        ed.add_stroke(pen(), wobble).unwrap();
        let svg = ed.minimap_svg();
        assert!(svg.len() < 20_000, "{}", svg.len());
    }
}
