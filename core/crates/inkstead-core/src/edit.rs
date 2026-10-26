// SPDX-License-Identifier: GPL-3.0-or-later

//! Editing an open page: adding strokes, the erasers (PEN-10), the lasso
//! (PEN-13) and undo and redo (PEN-14).
//!
//! A [`PageEditor`] keeps every stroke of the page with its outline in
//! memory, so the apps get ready-to-draw polygons and hit tests do not
//! decode the CRDT. Every edit is one transaction in the page document and
//! one undo step. A step remembers the strokes before and after, so undo
//! and redo replay it as a diff ([`Page::apply_diff`]); only fields that
//! changed are written, which keeps edits from other devices on the same
//! strokes intact.

use std::collections::HashMap;

use crate::doc::page::Page;
use crate::error::{Error, Result};
use crate::ids::{LayerId, StrokeId};
use crate::ink::geometry::{self, Transform};
use crate::ink::{InkPoint, Stroke, StrokeStyle, Tool, svg};
use crate::util::{now_ms, write_if_changed};

type P = (f64, f64);

/// History above this size (estimated) drops the oldest steps (PEN-14).
const HISTORY_LIMIT: usize = 64 * 1024 * 1024;

/// Share of a stroke's points that must lie inside a lasso (PEN-13
/// "mostly inside").
const LASSO_SHARE: f64 = 0.6;

/// A stroke ready to draw.
#[derive(Clone, Debug, PartialEq)]
pub struct StrokeView {
    pub id: StrokeId,
    pub style: StrokeStyle,
    /// `[min_x, min_y, max_x, max_y]` of the outline, pt.
    pub bbox: [f64; 4],
    /// Closed polygon `x0, y0, x1, y1, ...` in page coordinates (pt), to be
    /// filled with the nonzero rule.
    pub outline: Vec<f32>,
    /// Opacity on top of the color's alpha: the tool's opacity times the
    /// stroke's `opacity`.
    pub opacity: f64,
}

/// What the app has to redraw after an edit, an undo or a redo. Remove the
/// `removed` ids first, then draw `added`: a changed stroke appears in both.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct PageChange {
    pub added: Vec<StrokeView>,
    pub removed: Vec<StrokeId>,
}

impl PageChange {
    pub fn is_empty(&self) -> bool {
        self.added.is_empty() && self.removed.is_empty()
    }
}

struct Entry {
    stroke: Stroke,
    view: StrokeView,
    /// The sampled points after the transform, page coordinates.
    centerline: Vec<P>,
    /// Half the base width after the transform, pt.
    half_width: f64,
}

impl Entry {
    fn new(stroke: Stroke) -> Self {
        let outline = geometry::outline(&stroke.style, &stroke.points, stroke.transform.as_ref());
        let bbox = geometry::bbox_of(&outline).unwrap_or([0.0; 4]);
        let xf = stroke.transform.unwrap_or(geometry::IDENTITY);
        let centerline = stroke
            .points
            .iter()
            .map(|p| geometry::apply(&xf, (p.x_pt(), p.y_pt())))
            .collect();
        let half_width = stroke.style.width / 2.0 * geometry::scale_of(&xf);
        let opacity =
            geometry::tool_opacity(&stroke.style.tool) * stroke.style.opacity.unwrap_or(1.0);
        let view = StrokeView {
            id: stroke.id.clone(),
            style: stroke.style.clone(),
            bbox,
            outline,
            opacity: opacity.clamp(0.0, 1.0),
        };
        Entry {
            stroke,
            view,
            centerline,
            half_width,
        }
    }
}

struct Step {
    before: Vec<Stroke>,
    after: Vec<Stroke>,
    bytes: usize,
}

fn stroke_bytes(s: &Stroke) -> usize {
    s.points.len() * std::mem::size_of::<InkPoint>() + 256
}

/// Draw order: highlights first (PEN-07: always under the ink), then by
/// layer, `z` and id.
fn draw_order(a: &Stroke, b: &Stroke) -> std::cmp::Ordering {
    let hl = |s: &Stroke| !matches!(s.style.tool, Tool::Highlighter);
    hl(a)
        .cmp(&hl(b))
        .then_with(|| a.layer.cmp(&b.layer))
        .then_with(|| a.z.cmp(&b.z))
        .then_with(|| a.id.cmp(&b.id))
}

/// An open page being edited.
pub struct PageEditor {
    page: Page,
    template: String,
    rtl: bool,
    entries: HashMap<StrokeId, Entry>,
    undo: Vec<Step>,
    redo: Vec<Step>,
    history_bytes: usize,
    /// Updates from other devices waiting for
    /// [`PageEditor::take_remote_change`].
    queued: Vec<Vec<u8>>,
}

impl PageEditor {
    /// Wraps an open page. `template` is the page's template name and `rtl`
    /// the notebook's reading direction; both are used for the SVG preview.
    pub fn new(page: Page, template: &str, rtl: bool) -> Self {
        let mut editor = PageEditor {
            page,
            template: template.to_owned(),
            rtl,
            entries: HashMap::new(),
            undo: Vec::new(),
            redo: Vec::new(),
            history_bytes: 0,
            queued: Vec::new(),
        };
        editor.reload();
        editor
    }

    pub fn page(&self) -> &Page {
        &self.page
    }

    pub fn template(&self) -> &str {
        &self.template
    }

    pub fn set_template(&mut self, template: &str) {
        self.template = template.to_owned();
    }

    /// Rebuilds the stroke cache from the document, for example after
    /// updates from another device were applied. Undo history is kept.
    pub fn reload(&mut self) {
        self.entries = self
            .page
            .strokes()
            .into_iter()
            .map(|s| (s.id.clone(), Entry::new(s)))
            .collect();
    }

    fn sorted(&self) -> Vec<&Entry> {
        let mut list: Vec<&Entry> = self.entries.values().collect();
        list.sort_by(|a, b| draw_order(&a.stroke, &b.stroke));
        list
    }

    /// Keeps an update from another device (already in the log) until the
    /// app takes it with [`PageEditor::take_remote_change`].
    pub(crate) fn queue_remote(&mut self, update: Vec<u8>) {
        self.queued.push(update);
    }

    pub fn has_remote_change(&self) -> bool {
        !self.queued.is_empty()
    }

    /// Applies the updates from other devices received since the last call
    /// and returns what to redraw. Undo history stays; steps that touch
    /// strokes changed meanwhile only change what is still there.
    pub fn take_remote_change(&mut self) -> Result<PageChange> {
        if self.queued.is_empty() {
            return Ok(PageChange::default());
        }
        for update in std::mem::take(&mut self.queued) {
            self.page.apply_logged(&update)?;
        }
        let before: HashMap<StrokeId, Stroke> = self
            .entries
            .iter()
            .map(|(id, e)| (id.clone(), e.stroke.clone()))
            .collect();
        self.reload();
        let mut change = PageChange::default();
        for (id, old) in &before {
            match self.entries.get(id) {
                Some(e) if &e.stroke == old => {}
                _ => change.removed.push(id.clone()),
            }
        }
        let mut added: Vec<&Entry> = self
            .entries
            .values()
            .filter(|e| before.get(&e.stroke.id) != Some(&e.stroke))
            .collect();
        added.sort_by(|a, b| draw_order(&a.stroke, &b.stroke));
        change.added = added.into_iter().map(|e| e.view.clone()).collect();
        change.removed.sort();
        Ok(change)
    }

    /// Every stroke, in draw order.
    pub fn strokes(&self) -> Vec<StrokeView> {
        self.sorted().into_iter().map(|e| e.view.clone()).collect()
    }

    pub fn stroke(&self, id: &StrokeId) -> Option<&Stroke> {
        self.entries.get(id).map(|e| &e.stroke)
    }

    /// Adds a committed stroke on top of the main layer. One undo step.
    pub fn add_stroke(&mut self, style: StrokeStyle, points: Vec<InkPoint>) -> Result<StrokeView> {
        if points.is_empty() {
            return Err(Error::InvalidArgument(
                "a stroke needs at least one point".into(),
            ));
        }
        if !(style.width.is_finite() && style.width > 0.0) {
            return Err(Error::InvalidArgument(
                "stroke width must be positive".into(),
            ));
        }
        let layer = LayerId::main();
        let top = self
            .entries
            .values()
            .filter(|e| e.stroke.layer == layer && crate::order::is_valid_key(&e.stroke.z))
            .map(|e| e.stroke.z.as_str())
            .max();
        let z = crate::order::key_after(top).map_err(|e| Error::InvalidArgument(e.to_string()))?;
        let stroke = Stroke {
            id: StrokeId::generate(),
            layer,
            z,
            style,
            created: now_ms(),
            author: self.page.author(),
            transform: None,
            points,
            extra: serde_json::Map::new(),
        };
        let id = stroke.id.clone();
        self.commit(Vec::new(), vec![stroke]);
        Ok(self.entries[&id].view.clone())
    }

    /// Strokes whose box comes within `margin` of `bbox`.
    fn near(&self, bbox: [f64; 4], margin: f64) -> Vec<&Entry> {
        self.sorted()
            .into_iter()
            .filter(|e| {
                let b = e.view.bbox;
                b[0] <= bbox[2] + margin
                    && b[2] >= bbox[0] - margin
                    && b[1] <= bbox[3] + margin
                    && b[3] >= bbox[1] - margin
            })
            .collect()
    }

    /// Whole-stroke eraser: removes every stroke the eraser path (with
    /// radius `radius`, pt) touches. One undo step.
    pub fn erase_strokes_at(&mut self, path: &[P], radius: f64) -> PageChange {
        let Some(bbox) = points_bbox(path) else {
            return PageChange::default();
        };
        let radius = radius.max(0.0);
        let hit: Vec<Stroke> = self
            .near(bbox, radius)
            .into_iter()
            .filter(|e| geometry::polylines_distance(&e.centerline, path) <= radius + e.half_width)
            .map(|e| e.stroke.clone())
            .collect();
        self.commit(hit, Vec::new())
    }

    /// Precise eraser: cuts away the parts of strokes whose centerline
    /// passes within `radius` of the eraser path. A stroke cut through the
    /// middle becomes two strokes with the same style and times, each with
    /// a `from` field holding the old id. One undo step.
    pub fn erase_partial(&mut self, path: &[P], radius: f64) -> PageChange {
        let Some(bbox) = points_bbox(path) else {
            return PageChange::default();
        };
        let radius = radius.max(0.0);
        let mut before = Vec::new();
        let mut after = Vec::new();
        for e in self.near(bbox, radius) {
            let Some(pieces) = cut(&e.stroke.points, &e.centerline, path, radius) else {
                continue;
            };
            before.push(e.stroke.clone());
            for points in pieces {
                let mut piece = e.stroke.clone();
                piece.id = StrokeId::generate();
                piece.points = points;
                piece.extra.insert(
                    "from".to_owned(),
                    serde_json::Value::String(e.stroke.id.to_string()),
                );
                after.push(piece);
            }
        }
        self.commit(before, after)
    }

    /// Ids of the strokes mostly inside the lasso polygon (page
    /// coordinates): at least 60 % of their points. In draw order.
    pub fn select_lasso(&self, polygon: &[P]) -> Vec<StrokeId> {
        let Some(bbox) = points_bbox(polygon) else {
            return Vec::new();
        };
        if polygon.len() < 3 {
            return Vec::new();
        }
        self.near(bbox, 0.0)
            .into_iter()
            .filter(|e| {
                let n = e.centerline.len();
                let inside = e
                    .centerline
                    .iter()
                    .filter(|p| geometry::point_in_polygon(**p, polygon))
                    .count();
                n > 0 && inside as f64 >= LASSO_SHARE * n as f64
            })
            .map(|e| e.stroke.id.clone())
            .collect()
    }

    /// Applies `m` on top of each stroke's transform (lasso move, scale).
    /// Call it once per gesture: each call is one undo step.
    pub fn transform(&mut self, ids: &[StrokeId], m: &Transform) -> PageChange {
        if *m == geometry::IDENTITY || !m.iter().all(|v| v.is_finite()) {
            return PageChange::default();
        }
        let mut before = Vec::new();
        let mut after = Vec::new();
        for id in ids {
            let Some(e) = self.entries.get(id) else {
                continue;
            };
            let mut moved = e.stroke.clone();
            let old = moved.transform.unwrap_or(geometry::IDENTITY);
            moved.transform = Some(geometry::compose(m, &old));
            before.push(e.stroke.clone());
            after.push(moved);
        }
        self.commit(before, after)
    }

    /// Deletes strokes (lasso delete). One undo step.
    pub fn delete(&mut self, ids: &[StrokeId]) -> PageChange {
        let before = ids
            .iter()
            .filter_map(|id| self.entries.get(id).map(|e| e.stroke.clone()))
            .collect();
        self.commit(before, Vec::new())
    }

    pub fn can_undo(&self) -> bool {
        !self.undo.is_empty()
    }

    pub fn can_redo(&self) -> bool {
        !self.redo.is_empty()
    }

    pub fn undo(&mut self) -> PageChange {
        let Some(step) = self.undo.pop() else {
            return PageChange::default();
        };
        let change = self.apply(&step.after, &step.before);
        self.history_bytes -= step.bytes;
        self.redo.push(step);
        change
    }

    pub fn redo(&mut self) -> PageChange {
        let Some(step) = self.redo.pop() else {
            return PageChange::default();
        };
        let change = self.apply(&step.before, &step.after);
        self.history_bytes += step.bytes;
        self.undo.push(step);
        change
    }

    /// Applies an edit and records it as one undo step.
    fn commit(&mut self, before: Vec<Stroke>, after: Vec<Stroke>) -> PageChange {
        if before.is_empty() && after.is_empty() {
            return PageChange::default();
        }
        let change = self.apply(&before, &after);
        let bytes = before.iter().chain(&after).map(stroke_bytes).sum();
        self.undo.push(Step {
            before,
            after,
            bytes,
        });
        self.history_bytes += bytes;
        self.redo.clear();
        while self.history_bytes > HISTORY_LIMIT && self.undo.len() > 1 {
            let old = self.undo.remove(0);
            self.history_bytes -= old.bytes;
        }
        change
    }

    fn apply(&mut self, from: &[Stroke], to: &[Stroke]) -> PageChange {
        self.page.apply_diff(from, to);
        let mut change = PageChange::default();
        for s in from {
            if self.entries.remove(&s.id).is_some() {
                change.removed.push(s.id.clone());
            }
        }
        // A step undone after another device erased the stroke: the
        // document did not bring it back, so neither does the cache.
        let mut added: Vec<&Stroke> = to
            .iter()
            .filter(|s| from.iter().all(|f| f.id != s.id) || self.page.stroke(&s.id).is_some())
            .collect();
        added.sort_by(|a, b| draw_order(a, b));
        for s in added {
            let entry = Entry::new(s.clone());
            change.added.push(entry.view.clone());
            self.entries.insert(s.id.clone(), entry);
        }
        change
    }

    /// The SVG preview of the page as it is now.
    pub fn svg(&self) -> String {
        let views = self.strokes();
        let (width, height) = match (self.page.width(), self.page.height()) {
            (Some(w), Some(h)) => (w, h),
            (w, h) => {
                // Infinite in some direction: fit the content.
                let mut max = (0.0f64, 0.0f64);
                for v in &views {
                    max = (max.0.max(v.bbox[2]), max.1.max(v.bbox[3]));
                }
                (
                    w.unwrap_or(max.0.max(595.28)),
                    h.unwrap_or(max.1.max(841.89)),
                )
            }
        };
        svg::page_svg(width, height, &self.template, self.rtl, &views)
    }

    /// Writes the page to the log, then the `.inkj` file and the SVG
    /// preview next to it, each only when its content changed.
    pub fn save(&self) -> Result<()> {
        self.page.save()?;
        self.write_svg()
    }

    /// Writes only the SVG preview, when its content changed.
    pub fn write_svg(&self) -> Result<()> {
        write_if_changed(&svg_path(&self.page.path()), self.svg().as_bytes())?;
        Ok(())
    }
}

/// The SVG preview path for a page file (`<page-id>.svg`).
pub fn svg_path(inkj: &std::path::Path) -> std::path::PathBuf {
    inkj.with_extension("svg")
}

fn points_bbox(points: &[P]) -> Option<[f64; 4]> {
    let (&first, rest) = points.split_first()?;
    let mut b = [first.0, first.1, first.0, first.1];
    for p in rest {
        b[0] = b[0].min(p.0);
        b[1] = b[1].min(p.1);
        b[2] = b[2].max(p.0);
        b[3] = b[3].max(p.1);
    }
    b.iter().all(|v| v.is_finite()).then_some(b)
}

fn lerp_i(a: i32, b: i32, t: f64) -> i32 {
    (f64::from(a) + (f64::from(b) - f64::from(a)) * t).round() as i32
}

/// A point between two points of a stroke. Position, time and known
/// pressure and altitude are interpolated; angles that wrap, and channels
/// unknown on either side, take the nearer point's value.
fn interpolate(a: &InkPoint, b: &InkPoint, t: f64) -> InkPoint {
    let near = if t < 0.5 { a } else { b };
    let both = |x: i32, y: i32| x >= 0 && y >= 0;
    InkPoint {
        x: lerp_i(a.x, b.x, t),
        y: lerp_i(a.y, b.y, t),
        pressure: if both(a.pressure, b.pressure) {
            lerp_i(a.pressure, b.pressure, t)
        } else {
            near.pressure
        },
        altitude: if both(a.altitude, b.altitude) {
            lerp_i(a.altitude, b.altitude, t)
        } else {
            near.altitude
        },
        azimuth: near.azimuth,
        t: lerp_i(a.t, b.t, t),
        roll: near.roll,
    }
}

/// Cuts a stroke with an eraser path. Returns `None` when the eraser does
/// not touch the stroke, otherwise the remaining pieces (possibly none).
/// `centerline` is `points` in page coordinates; cuts are found there, and
/// the cut points are interpolated in the stroke's own coordinates with the
/// same parameter (an affine transform keeps ratios along a segment).
fn cut(
    points: &[InkPoint],
    centerline: &[P],
    eraser: &[P],
    radius: f64,
) -> Option<Vec<Vec<InkPoint>>> {
    let n = points.len();
    if n == 0 {
        return None;
    }
    if n == 1 {
        return (geometry::polyline_distance(centerline[0], eraser) < radius).then(Vec::new);
    }
    let eraser_segments: Vec<(P, P)> = if eraser.len() == 1 {
        vec![(eraser[0], eraser[0])]
    } else {
        eraser.windows(2).map(|w| (w[0], w[1])).collect()
    };
    // Erased intervals along the stroke, as s = segment index + t.
    let mut erased: Vec<(f64, f64)> = Vec::new();
    for j in 0..n - 1 {
        let (a, b) = (centerline[j], centerline[j + 1]);
        for &(c, d) in &eraser_segments {
            // Cheap rejection before the exact test.
            let lo = (a.0.min(b.0) - radius, a.1.min(b.1) - radius);
            let hi = (a.0.max(b.0) + radius, a.1.max(b.1) + radius);
            if c.0.max(d.0) < lo.0
                || c.0.min(d.0) > hi.0
                || c.1.max(d.1) < lo.1
                || c.1.min(d.1) > hi.1
            {
                continue;
            }
            if let Some((t0, t1)) = geometry::segment_cut(a, b, c, d, radius) {
                erased.push((j as f64 + t0, j as f64 + t1));
            }
        }
    }
    if erased.is_empty() {
        return None;
    }
    erased.sort_by(|a, b| a.0.total_cmp(&b.0));
    let mut merged: Vec<(f64, f64)> = Vec::new();
    for iv in erased {
        match merged.last_mut() {
            Some(last) if iv.0 <= last.1 + 1e-9 => last.1 = last.1.max(iv.1),
            _ => merged.push(iv),
        }
    }
    let end = (n - 1) as f64;
    let mut kept = Vec::new();
    let mut start = 0.0;
    for (e0, e1) in merged {
        if e0 > start + 1e-6 {
            kept.push((start, e0));
        }
        start = start.max(e1);
    }
    if end > start + 1e-6 {
        kept.push((start, end));
    }
    let at = |s: f64| -> InkPoint {
        let j = (s.floor() as usize).min(n - 1);
        let t = s - j as f64;
        if t < 1e-9 || j + 1 >= n {
            points[j]
        } else {
            interpolate(&points[j], &points[j + 1], t)
        }
    };
    let pieces = kept
        .into_iter()
        .map(|(s0, s1)| {
            let mut piece = vec![at(s0)];
            let first_inner = s0.floor() as usize + 1;
            for (j, p) in points.iter().enumerate().skip(first_inner) {
                if (j as f64) >= s1 - 1e-9 {
                    break;
                }
                piece.push(*p);
            }
            piece.push(at(s1));
            piece.dedup_by(|a, b| a.x == b.x && a.y == b.y);
            piece
        })
        .filter(|p| p.len() >= 2)
        .collect();
    Some(pieces)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::ink::Color;

    fn editor() -> (tempfile::TempDir, PageEditor) {
        let dir = tempfile::tempdir().unwrap();
        let lib = crate::Library::open(dir.path()).unwrap();
        let summary = lib.create_notebook("Test").unwrap();
        let book = lib
            .open_notebook(&crate::NotebookId::parse(&summary.id).unwrap())
            .unwrap();
        let page = book.open_page(&book.pages()[0].id).unwrap();
        (dir, PageEditor::new(page, "lined", false))
    }

    fn pen() -> StrokeStyle {
        StrokeStyle::for_pen(Tool::Ballpoint, Color::rgba(0, 0, 0, 255), 1.0)
    }

    fn horizontal(y: f64) -> Vec<InkPoint> {
        (0..=100)
            .map(|i| InkPoint::new(f64::from(i), y, i as u32 * 4).with_pressure(0.5))
            .collect()
    }

    #[test]
    fn add_undo_redo() {
        let (_dir, mut ed) = editor();
        let view = ed.add_stroke(pen(), horizontal(10.0)).unwrap();
        assert!(view.outline.len() > 8);
        assert_eq!(ed.strokes().len(), 1);
        assert!(ed.can_undo());
        let change = ed.undo();
        assert_eq!(change.removed, vec![view.id.clone()]);
        assert!(ed.strokes().is_empty());
        assert_eq!(ed.page().stroke_count(), 0);
        let change = ed.redo();
        assert_eq!(change.added.len(), 1);
        assert_eq!(change.added[0].outline, view.outline);
        assert_eq!(ed.page().stroke_count(), 1);
        assert!(!ed.can_redo());
    }

    #[test]
    fn whole_stroke_eraser() {
        let (_dir, mut ed) = editor();
        let a = ed.add_stroke(pen(), horizontal(10.0)).unwrap();
        let _b = ed.add_stroke(pen(), horizontal(50.0)).unwrap();
        let change = ed.erase_strokes_at(&[(50.0, 0.0), (50.0, 12.0)], 1.0);
        assert_eq!(change.removed, vec![a.id.clone()]);
        assert_eq!(ed.strokes().len(), 1);
        // Missing by more than the radius and half the width does nothing.
        assert!(ed.erase_strokes_at(&[(50.0, 45.0)], 4.0).is_empty());
        ed.undo();
        assert_eq!(ed.strokes().len(), 2);
    }

    #[test]
    fn precise_eraser_splits_a_stroke() {
        let (_dir, mut ed) = editor();
        let a = ed.add_stroke(pen(), horizontal(10.0)).unwrap();
        let original = ed.stroke(&a.id).unwrap().clone();
        let change = ed.erase_partial(&[(50.0, 0.0), (50.0, 20.0)], 5.0);
        assert_eq!(change.removed, vec![a.id.clone()]);
        assert_eq!(change.added.len(), 2);
        let pieces: Vec<Stroke> = change
            .added
            .iter()
            .map(|v| ed.stroke(&v.id).unwrap().clone())
            .collect();
        let (left, right) = if pieces[0].points[0].x == 0 {
            (&pieces[0], &pieces[1])
        } else {
            (&pieces[1], &pieces[0])
        };
        // Points outside the eraser are kept exactly; the cut ends lie on
        // the eraser circle (45 and 55 pt).
        assert_eq!(&left.points[..45], &original.points[..45]);
        assert_eq!(left.points.last().unwrap().x, 4500);
        assert_eq!(right.points[0].x, 5500);
        assert_eq!(&right.points[1..], &original.points[56..]);
        assert_eq!(left.extra["from"], a.id.as_str());
        assert_eq!(left.style, original.style);
        assert_eq!(left.created, original.created);
        ed.undo();
        assert_eq!(ed.strokes(), vec![a]);
    }

    #[test]
    fn precise_eraser_on_a_moved_stroke_and_single_points() {
        let (_dir, mut ed) = editor();
        let a = ed.add_stroke(pen(), horizontal(10.0)).unwrap();
        ed.transform(
            std::slice::from_ref(&a.id),
            &[1.0, 0.0, 0.0, 1.0, 0.0, 100.0],
        );
        // The stroke now lies at y = 110: erasing at y = 10 misses it.
        assert!(ed.erase_partial(&[(50.0, 10.0)], 3.0).is_empty());
        let change = ed.erase_partial(&[(98.0, 110.0)], 5.0);
        assert_eq!(change.added.len(), 1);
        let dot = ed
            .add_stroke(pen(), vec![InkPoint::new(300.0, 300.0, 0)])
            .unwrap();
        let change = ed.erase_partial(&[(301.0, 300.0)], 2.0);
        assert_eq!(change.removed, vec![dot.id]);
        assert!(change.added.is_empty());
    }

    #[test]
    fn lasso_transform_and_delete() {
        let (_dir, mut ed) = editor();
        let a = ed.add_stroke(pen(), horizontal(10.0)).unwrap();
        let b = ed.add_stroke(pen(), horizontal(50.0)).unwrap();
        let lasso = [(-5.0, 0.0), (110.0, 0.0), (110.0, 20.0), (-5.0, 20.0)];
        assert_eq!(ed.select_lasso(&lasso), vec![a.id.clone()]);
        // Mostly inside: 60 % of the points.
        let partial = [(-5.0, 0.0), (65.0, 0.0), (65.0, 20.0), (-5.0, 20.0)];
        assert_eq!(ed.select_lasso(&partial), vec![a.id.clone()]);
        let less = [(-5.0, 0.0), (55.0, 0.0), (55.0, 20.0), (-5.0, 20.0)];
        assert!(ed.select_lasso(&less).is_empty());

        let change = ed.transform(
            std::slice::from_ref(&a.id),
            &[2.0, 0.0, 0.0, 2.0, 10.0, 0.0],
        );
        assert_eq!(change.removed, vec![a.id.clone()]);
        assert!(change.added[0].bbox[2] > 200.0);
        ed.transform(std::slice::from_ref(&a.id), &[1.0, 0.0, 0.0, 1.0, 5.0, 0.0]);
        assert_eq!(
            ed.stroke(&a.id).unwrap().transform,
            Some([2.0, 0.0, 0.0, 2.0, 15.0, 0.0])
        );
        let change = ed.delete(&[a.id.clone(), b.id.clone()]);
        assert_eq!(change.removed.len(), 2);
        assert!(ed.strokes().is_empty());
        ed.undo();
        ed.undo();
        assert_eq!(
            ed.stroke(&a.id).unwrap().transform,
            Some([2.0, 0.0, 0.0, 2.0, 10.0, 0.0])
        );
        ed.undo();
        assert_eq!(ed.stroke(&a.id).unwrap().transform, None);
        assert_eq!(ed.strokes(), vec![a, b]);
    }

    #[test]
    fn highlights_are_drawn_first() {
        let (_dir, mut ed) = editor();
        let ink = ed.add_stroke(pen(), horizontal(10.0)).unwrap();
        let hl = ed
            .add_stroke(
                StrokeStyle::for_pen(Tool::Highlighter, Color::rgba(255, 225, 77, 255), 14.0),
                horizontal(10.0),
            )
            .unwrap();
        let order: Vec<StrokeId> = ed.strokes().into_iter().map(|v| v.id).collect();
        assert_eq!(order, vec![hl.id.clone(), ink.id]);
        assert!((hl.opacity - 0.35).abs() < 1e-9);
    }

    #[test]
    fn thousand_strokes_undo_and_redo() {
        let (_dir, mut ed) = editor();
        for i in 0..1000 {
            let pts: Vec<InkPoint> = (0..8)
                .map(|k| InkPoint::new(f64::from(k), f64::from(i % 800), k as u32))
                .collect();
            ed.add_stroke(pen(), pts).unwrap();
        }
        let before = ed.page().to_inkj().to_json();
        for _ in 0..1000 {
            ed.undo();
        }
        assert_eq!(ed.page().stroke_count(), 0);
        for _ in 0..1000 {
            ed.redo();
        }
        assert_eq!(ed.page().to_inkj().to_json(), before);
    }

    #[test]
    fn save_writes_inkj_and_svg() {
        let (_dir, mut ed) = editor();
        let a = ed.add_stroke(pen(), horizontal(10.0)).unwrap();
        ed.save().unwrap();
        let svg = std::fs::read_to_string(svg_path(&ed.page().path())).unwrap();
        assert!(svg.starts_with("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"595.28pt\""));
        assert!(svg.contains(&format!("data-id=\"{}\"", a.id)));
        assert!(svg.contains("M0 60.38H595.28"));
        assert!(
            std::fs::read_to_string(ed.page().path())
                .unwrap()
                .contains(a.id.as_str())
        );
    }
}
