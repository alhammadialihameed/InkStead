// SPDX-License-Identifier: GPL-3.0-or-later

//! Committing a pen stroke with the M4 extras: scribble to erase (PEN-12),
//! drawing along the ruler (PEN-21), mirrored ink (PEN-29), ink anchored
//! in a table cell (PAG-16), check marks on checkboxes (LRN-01), tape
//! patterns (PEN-22), and shapes (PEN-18, PEN-19).

use serde_json::{Value, json};

use crate::error::{Error, Result};
use crate::ids::StrokeId;
use crate::ink::geometry::Transform;
use crate::ink::{InkPoint, Stroke, StrokeStyle, Tool, fields};
use crate::measure::{self, Ruled, RulerPose};
use crate::objects::{self as obj, ObjectKind};
use crate::shapes::{ShapeFit, render};

use super::{PageChange, PageEditor};

type P = (f64, f64);

/// A mirror axis (PEN-29): `vertical`, `horizontal` or `both`, through
/// `x`, `y`, turned by `angle_deg`.
#[derive(Clone, Debug, PartialEq)]
pub struct MirrorAxis {
    pub kind: String,
    pub x: f64,
    pub y: f64,
    pub angle_deg: f64,
}

/// What happens to a stroke on commit, besides being drawn.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct CommitOptions {
    /// Scribble to erase is on (PEN-12).
    pub scribble: bool,
    pub mirror: Option<MirrorAxis>,
    pub ruler: Option<RulerPose>,
    /// The id the new stroke gets (pencil T3): the app makes it when the pen
    /// touches down, so the stroke shows its own grain while it is written.
    /// Ignored when a stroke with this id is already on the page; mirrored
    /// copies get ids of their own.
    pub id: Option<StrokeId>,
}

/// Stroke fields the pen sets besides its style.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct PenExtras {
    /// Fill of a closed shape, `#RRGGBBAA`.
    pub fill: Option<String>,
    /// Arrowheads (see [`crate::shapes::render::parse_heads`]).
    pub heads: Option<String>,
    /// Tape pattern.
    pub pattern: Option<String>,
}

/// The result of a commit.
#[derive(Clone, Debug, PartialEq)]
pub struct CommitResult {
    pub change: PageChange,
    /// `stroke`, `scribble`, `ruled` or `check` (a check mark that ticked a
    /// checkbox instead of being drawn).
    pub kind: String,
    /// Length of the drawn line, pt (for the length shown while ruling).
    pub length_pt: f64,
}

/// Sine and cosine that are exact at multiples of 90°, so a mirror on a
/// straight axis copies points without rounding.
fn exact_sin_cos(deg: f64) -> (f64, f64) {
    let d = deg.rem_euclid(360.0);
    if d == 0.0 {
        (0.0, 1.0)
    } else if d == 90.0 {
        (1.0, 0.0)
    } else if d == 180.0 {
        (0.0, -1.0)
    } else if d == 270.0 {
        (-1.0, 0.0)
    } else {
        d.to_radians().sin_cos()
    }
}

/// The reflections of a mirror axis, as transforms.
pub fn mirror_transforms(axis: &MirrorAxis) -> Vec<Transform> {
    let reflect = |angle_deg: f64| -> Transform {
        // Reflection across the line through (x, y) at `angle_deg`.
        let (s, c) = exact_sin_cos(2.0 * angle_deg);
        let (x, y) = (axis.x, axis.y);
        [c, s, s, -c, x - c * x - s * y, y - s * x + c * y]
    };
    // A vertical axis runs at 90°, a horizontal one at 0°.
    let v = reflect(90.0 + axis.angle_deg);
    let h = reflect(axis.angle_deg);
    match axis.kind.as_str() {
        "horizontal" => vec![h],
        "both" => vec![v, h, crate::ink::geometry::compose(&v, &h)],
        _ => vec![v],
    }
}

fn length_of(points: &[P]) -> f64 {
    measure::polyline_length(points)
}

impl PageEditor {
    fn apply_extras(s: &mut Stroke, extras: &PenExtras) {
        if let Some(f) = &extras.fill {
            s.set_field(fields::FILL, Some(json!(f)));
        }
        if let Some(h) = &extras.heads {
            s.set_field(fields::HEADS, Some(json!(h)));
        }
        if matches!(s.style.tool, Tool::Tape) {
            let p = extras.pattern.clone().unwrap_or_else(|| "solid".into());
            s.set_field(fields::PATTERN, Some(json!(p)));
        }
    }

    /// Mirrored copies of a stroke (PEN-29): same points, a reflection
    /// transform, so the copy is exact.
    fn mirrored(&self, s: &Stroke, axis: &MirrorAxis) -> Result<Vec<Stroke>> {
        let mut out = Vec::new();
        let mut z = s.z.clone();
        for m in mirror_transforms(axis) {
            z = crate::order::key_after(Some(&z))
                .map_err(|e| Error::InvalidArgument(e.to_string()))?;
            let mut c = s.clone();
            c.id = StrokeId::generate();
            c.z = z.clone();
            let base = s.transform.unwrap_or(crate::ink::geometry::IDENTITY);
            c.transform = Some(crate::ink::geometry::compose(&m, &base));
            c.set_field(fields::MIRROR_OF, Some(json!(s.id.as_str())));
            out.push(c);
        }
        Ok(out)
    }

    /// A drawn check mark (two strokes of a V, the second longer and
    /// rising) that starts on a checkbox.
    fn check_target(&self, points: &[InkPoint]) -> Option<String> {
        let pts: Vec<P> = points.iter().map(|p| (p.x_pt(), p.y_pt())).collect();
        if pts.len() < 3 {
            return None;
        }
        let first = pts[0];
        let target = self.objects.values().find(|o| {
            o.view.kind == ObjectKind::Checkbox
                && obj::contains(&o.json, first, 4.0)
                && !obj::is_locked(&o.json)
        })?;
        // The lowest point splits the V.
        let (low, _) = pts
            .iter()
            .enumerate()
            .max_by(|a, b| a.1.1.total_cmp(&b.1.1))?;
        if low == 0 || low + 1 >= pts.len() {
            return None;
        }
        let (a, b, c) = (pts[0], pts[low], pts[pts.len() - 1]);
        let down = length_of(&pts[..=low]);
        let up = length_of(&pts[low..]);
        let rising = c.1 < b.1 - 2.0 && c.0 > b.0 && b.0 >= a.0 - 2.0 && b.1 > a.1;
        let size = target.view.w.max(target.view.h);
        (rising && up > down * 1.1 && up < size * 6.0).then(|| target.view.id.clone())
    }

    /// Commits a pen stroke with the M4 options. One undo step, including
    /// mirrored copies and whatever a scribble erases.
    pub fn commit_stroke(
        &mut self,
        style: StrokeStyle,
        extras: &PenExtras,
        points: Vec<InkPoint>,
        opts: &CommitOptions,
    ) -> Result<CommitResult> {
        Self::check_stroke_input(&style, &points)?;
        self.check_unlocked()?;
        // A check mark on a checkbox ticks it (LRN-01 step 10).
        if !matches!(style.tool, Tool::Highlighter | Tool::Tape)
            && let Some(id) = self.check_target(&points)
        {
            let checked = self
                .objects
                .get(&id)
                .and_then(|o| o.json.get("checked"))
                .and_then(Value::as_bool)
                .unwrap_or(false);
            if !checked {
                let change = self.update_object(&id, r#"{"checked":true}"#)?;
                return Ok(CommitResult {
                    change,
                    kind: "check".into(),
                    length_pt: 0.0,
                });
            }
        }
        // Scribble to erase (PEN-12).
        if opts.scribble
            && !matches!(style.tool, Tool::Highlighter)
            && crate::smartink::is_scribble(&points)
        {
            let pts: Vec<P> = points.iter().map(|p| (p.x_pt(), p.y_pt())).collect();
            let hull = crate::smartink::convex_hull(&pts);
            if let Some(b) = super::points_bbox(&pts) {
                let hit: Vec<Stroke> = self
                    .near(b, 0.0)
                    .into_iter()
                    .filter(|e| self.editable_layer(&e.stroke.layer))
                    .filter(|e| crate::smartink::share_inside(&e.centerline, &hull) >= 0.3)
                    .map(|e| e.stroke.clone())
                    .collect();
                if !hit.is_empty() {
                    let change = self.commit(hit, Vec::new());
                    return Ok(CommitResult {
                        change,
                        kind: "scribble".into(),
                        length_pt: 0.0,
                    });
                }
            }
        }
        self.check_active_layer()?;
        let layer = self.active_layer().clone();
        let z = self.top_z(&layer)?;
        let mut kind = "stroke";
        let raw: Vec<P> = points.iter().map(|p| (p.x_pt(), p.y_pt())).collect();
        let mut stroke = match opts.ruler.as_ref().and_then(|r| measure::rule(&raw, r)) {
            Some(ruled) => {
                kind = "ruled";
                let params = match ruled {
                    Ruled::Line(a, b) => json!({
                        "type": "line",
                        "points": [[crate::shapes::r2(a.0), crate::shapes::r2(a.1)],
                                   [crate::shapes::r2(b.0), crate::shapes::r2(b.1)]],
                    }),
                    Ruled::Arc(c, r, start, sweep) => json!({
                        "type": "arc", "cx": crate::shapes::r2(c.0), "cy": crate::shapes::r2(c.1),
                        "r": crate::shapes::r2(r), "start": crate::shapes::r2(start),
                        "sweep": crate::shapes::r2(sweep),
                    }),
                };
                let Value::Object(m) = params else {
                    unreachable!()
                };
                self.shape_stroke(&layer, z, style, &m, &points)
            }
            None => self.new_stroke(&layer, z, style, points),
        };
        if let Some(id) = &opts.id
            && !self.entries.contains_key(id)
        {
            stroke.id = id.clone();
        }
        Self::apply_extras(&mut stroke, extras);
        self.anchor_new_stroke(&mut stroke);
        self.stamp_stroke(&mut stroke);
        let length_pt = match stroke.shape() {
            Some(m) => length_of(&render::approximation(m)),
            None => length_of(&raw),
        };
        let mut after = vec![stroke.clone()];
        if let Some(axis) = &opts.mirror {
            after.extend(self.mirrored(&stroke, axis)?);
        }
        let change = self.commit(Vec::new(), after);
        Ok(CommitResult {
            change,
            kind: kind.into(),
            length_pt,
        })
    }

    /// A shape stroke: the shape's centerline as points, with the times of
    /// the drawn stroke spread over them.
    fn shape_stroke(
        &self,
        layer: &crate::ids::LayerId,
        z: String,
        style: StrokeStyle,
        params: &serde_json::Map<String, Value>,
        drawn: &[InkPoint],
    ) -> Stroke {
        let approx = render::approximation(params);
        let end_t = drawn.last().map_or(0, |p| p.t.max(0) as u32);
        let n = approx.len().max(2) - 1;
        let pts = approx
            .iter()
            .enumerate()
            .map(|(i, p)| InkPoint::new(p.0, p.1, (u64::from(end_t) * i as u64 / n as u64) as u32))
            .collect();
        let mut s = self.new_stroke(layer, z, style, pts);
        s.set_field(fields::SHAPE, Some(Value::Object(params.clone())));
        s
    }

    /// Adds a recognized or panel shape as a stroke (PEN-18, PEN-19). One
    /// undo step.
    pub fn add_shape(
        &mut self,
        style: StrokeStyle,
        extras: &PenExtras,
        fit: &ShapeFit,
    ) -> Result<PageChange> {
        self.check_unlocked()?;
        self.check_active_layer()?;
        if !(style.width.is_finite() && style.width > 0.0) {
            return Err(Error::InvalidArgument(
                "stroke width must be positive".into(),
            ));
        }
        let fit = &self.fit_to_page(fit);
        let params = fit
            .params_map()
            .ok_or_else(|| Error::InvalidArgument("shape params must be a JSON object".into()))?;
        if render::centerlines(&params).is_empty() {
            return Err(Error::InvalidArgument(format!(
                "unknown shape {:?}",
                fit.kind
            )));
        }
        let layer = self.active_layer().clone();
        let z = self.top_z(&layer)?;
        let mut s = self.shape_stroke(&layer, z, style, &params, &[]);
        Self::apply_extras(&mut s, extras);
        self.stamp_stroke(&mut s);
        Ok(self.commit(Vec::new(), vec![s]))
    }

    /// How to draw a watercolor stroke (PEN-34): `None` for a stroke that
    /// is no watercolor.
    pub fn watercolor_paint(
        &self,
        id: &StrokeId,
        surface: crate::ink::watercolor::Surface,
    ) -> Option<crate::ink::watercolor::Paint> {
        let e = self.entries.get(id)?;
        if e.stroke.style.tool != Tool::Watercolor {
            return None;
        }
        // A scaled stroke paints as wide as it is drawn.
        let mut style = e.stroke.style.clone();
        style.width = (e.half_width * 2.0).max(0.1);
        Some(crate::ink::watercolor::paint(
            &style,
            e.stroke.id.as_str(),
            &e.view.outline,
            surface,
        ))
    }

    /// The core's reference render of a watercolor stroke (PEN-34 "Done
    /// when"): RGBA bytes of `w` × `h` pixels, `scale` pixels per pt, the
    /// top left corner at page point `origin`.
    pub fn watercolor_reference(
        &self,
        id: &StrokeId,
        origin: (f64, f64),
        size: (usize, usize),
        scale: f64,
        surface: crate::ink::watercolor::Surface,
    ) -> Option<Vec<u8>> {
        let paint = self.watercolor_paint(id, surface)?;
        let e = self.entries.get(id)?;
        if size.0 == 0 || size.1 == 0 || size.0 * size.1 > 4_000_000 || !scale.is_finite() {
            return None;
        }
        Some(crate::ink::watercolor::reference_rgba(
            &paint,
            &e.view.outline,
            origin,
            size.0,
            size.1,
            scale,
        ))
    }

    /// A panel shape fitted to the page (PEN-33): a wave that starts on
    /// the origin of coordinate axes on this page is drawn on them. Other
    /// shapes come back as they are. For the preview while dragging and
    /// for [`Self::add_shape`].
    pub fn fit_to_page(&self, fit: &ShapeFit) -> ShapeFit {
        if fit.kind != "sine" {
            return fit.clone();
        }
        let Some(params) = fit.params_map() else {
            return fit.clone();
        };
        let mut sorted = self.sorted();
        // The topmost axes first.
        sorted.reverse();
        for e in sorted {
            let layer = self.layer_state(&e.stroke.layer);
            if !layer.visible || layer.deleted {
                continue;
            }
            let Some(axes) = e.stroke.shape() else {
                continue;
            };
            if let Some(m) = crate::shapes::sine_on_axes(&params, axes, e.stroke.transform.as_ref())
            {
                return ShapeFit::from_params(m);
            }
        }
        fit.clone()
    }

    /// Replaces a shape stroke's shape after its handles were dragged
    /// (PEN-33): the new `shape` fields and the matching centerline. The
    /// stroke keeps its id, style, transform and everything else. One undo
    /// step.
    pub fn reshape(&mut self, id: &StrokeId, fit: &ShapeFit) -> Result<PageChange> {
        self.check_unlocked()?;
        let e = self
            .entries
            .get(id)
            .ok_or_else(|| Error::NotFound(format!("stroke {id}")))?;
        if e.stroke.shape().is_none() {
            return Err(Error::InvalidArgument(format!("stroke {id} is no shape")));
        }
        if !self.editable_layer(&e.stroke.layer) {
            return Err(Error::InvalidArgument(format!(
                "stroke {id} is on a locked or hidden layer"
            )));
        }
        let params = fit
            .params_map()
            .ok_or_else(|| Error::InvalidArgument("shape params must be a JSON object".into()))?;
        if render::centerlines(&params).is_empty() {
            return Err(Error::InvalidArgument(format!(
                "unknown shape {:?}",
                fit.kind
            )));
        }
        let before = e.stroke.clone();
        let fresh = self.shape_stroke(
            &before.layer,
            before.z.clone(),
            before.style.clone(),
            &params,
            &before.points,
        );
        let mut after = before.clone();
        after.points = fresh.points;
        after.set_field(fields::SHAPE, Some(Value::Object(params)));
        Ok(self.commit(vec![before], vec![after]))
    }

    /// "Convert to shape" in the lasso menu (PEN-18 step 6): recognizes
    /// each selected stroke and replaces it with its shape. One undo step.
    pub fn convert_to_shapes(&mut self, ids: &[StrokeId]) -> PageChange {
        let mut before = Vec::new();
        let mut after = Vec::new();
        for id in ids {
            let Some(e) = self.entries.get(id) else {
                continue;
            };
            if e.stroke.shape().is_some() || !self.editable_layer(&e.stroke.layer) {
                continue;
            }
            let page_points: Vec<InkPoint> = e
                .centerline
                .iter()
                .zip(&e.stroke.points)
                .map(|(p, o)| InkPoint {
                    x: (p.0 * 100.0).round() as i32,
                    y: (p.1 * 100.0).round() as i32,
                    ..*o
                })
                .collect();
            let Some(fit) =
                crate::shapes::recognize::recognize(&e.stroke.style, &page_points, false)
            else {
                continue;
            };
            let Some(params) = fit.params_map() else {
                continue;
            };
            let mut s = self.shape_stroke(
                &e.stroke.layer,
                e.stroke.z.clone(),
                e.stroke.style.clone(),
                &params,
                &e.stroke.points,
            );
            s.id = e.stroke.id.clone();
            s.created = e.stroke.created;
            s.author = e.stroke.author.clone();
            s.extra = e.stroke.extra.clone();
            s.set_field(fields::SHAPE, Some(Value::Object(params)));
            before.push(e.stroke.clone());
            after.push(s);
        }
        self.commit(before, after)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::edit::tests::{editor, horizontal, pen};
    use crate::ink::geometry;

    /// Pencil T3: the stroke keeps the id the app made at pen-down, so the
    /// grain it showed while written is the grain it keeps. Mirrored copies
    /// get ids of their own, and an id already on the page is not reused.
    #[test]
    fn a_stroke_keeps_the_id_the_app_gave_it_at_pen_down() {
        let (_dir, mut ed) = editor();
        let id = StrokeId::generate();
        let opts = CommitOptions {
            id: Some(id.clone()),
            mirror: Some(MirrorAxis {
                kind: "vertical".into(),
                x: 300.0,
                y: 0.0,
                angle_deg: 0.0,
            }),
            ..CommitOptions::default()
        };
        let r = ed
            .commit_stroke(pen(), &PenExtras::default(), horizontal(100.0), &opts)
            .unwrap();
        assert_eq!(r.change.added.len(), 2);
        let ids: Vec<StrokeId> = r.change.added.iter().map(|v| v.id.clone()).collect();
        assert!(ids.contains(&id), "{ids:?}");
        let copy = ids.iter().find(|i| **i != id).unwrap();
        assert_eq!(ed.stroke(copy).unwrap().mirror_of(), Some(id.as_str()));
        // The same id again: the new stroke gets a fresh one.
        let again = CommitOptions {
            id: Some(id.clone()),
            ..CommitOptions::default()
        };
        let r = ed
            .commit_stroke(pen(), &PenExtras::default(), horizontal(200.0), &again)
            .unwrap();
        assert_eq!(r.change.added.len(), 1);
        assert_ne!(r.change.added[0].id, id);
        // Undo and redo keep it.
        ed.undo();
        ed.undo();
        assert!(ed.stroke(&id).is_none());
        ed.redo();
        assert!(ed.stroke(&id).is_some());
    }

    #[test]
    fn mirror_is_exact() {
        let (_dir, mut ed) = editor();
        let pts: Vec<InkPoint> = (0..30)
            .map(|i| {
                InkPoint::new(
                    50.0 + f64::from(i) * 1.37,
                    80.0 + (f64::from(i) * 0.4).sin() * 9.0,
                    i as u32,
                )
            })
            .collect();
        let opts = CommitOptions {
            mirror: Some(MirrorAxis {
                kind: "vertical".into(),
                x: 200.0,
                y: 0.0,
                angle_deg: 0.0,
            }),
            ..CommitOptions::default()
        };
        let r = ed
            .commit_stroke(pen(), &PenExtras::default(), pts.clone(), &opts)
            .unwrap();
        assert_eq!(r.change.added.len(), 2);
        let strokes: Vec<Stroke> = r
            .change
            .added
            .iter()
            .map(|v| ed.stroke(&v.id).unwrap().clone())
            .collect();
        let (orig, copy) = if strokes[0].mirror_of().is_none() {
            (&strokes[0], &strokes[1])
        } else {
            (&strokes[1], &strokes[0])
        };
        assert_eq!(copy.mirror_of(), Some(orig.id.as_str()));
        let m = copy.transform.unwrap();
        for p in &pts {
            let q = geometry::apply(&m, (p.x_pt(), p.y_pt()));
            assert_eq!(q.0, 400.0 - p.x_pt());
            assert_eq!(q.1, p.y_pt());
        }
        // Both mirrors: three copies.
        let opts = CommitOptions {
            mirror: Some(MirrorAxis {
                kind: "both".into(),
                x: 200.0,
                y: 300.0,
                angle_deg: 0.0,
            }),
            ..CommitOptions::default()
        };
        let r = ed
            .commit_stroke(pen(), &PenExtras::default(), pts, &opts)
            .unwrap();
        assert_eq!(r.change.added.len(), 4);
    }

    #[test]
    fn ruler_lines_measure_exactly() {
        let (_dir, mut ed) = editor();
        let cm = measure::PT_PER_CM;
        let pts: Vec<InkPoint> = (0..=40)
            .map(|i| {
                InkPoint::new(
                    110.0 + f64::from(i) * 0.25 * cm,
                    102.0 + (f64::from(i)).sin(),
                    i as u32 * 10,
                )
            })
            .collect();
        let opts = CommitOptions {
            ruler: Some(RulerPose {
                kind: "ruler".into(),
                x: 100.0,
                y: 100.0,
                angle_deg: 0.0,
                scale: 1.0,
            }),
            ..CommitOptions::default()
        };
        let r = ed
            .commit_stroke(pen(), &PenExtras::default(), pts, &opts)
            .unwrap();
        assert_eq!(r.kind, "ruled");
        assert!((r.length_pt - 10.0 * cm).abs() < 0.02, "{}", r.length_pt);
        let id = r.change.added[0].id.clone();
        let m = ed.measure_strokes(&[id], 1.0).unwrap();
        assert_eq!(m.label, "10.0 cm");
    }

    #[test]
    fn scribble_erases_what_it_covers() {
        let (_dir, mut ed) = editor();
        let word = ed.add_stroke(pen(), horizontal(100.0)).unwrap();
        let other = ed.add_stroke(pen(), horizontal(300.0)).unwrap();
        let mut zig = Vec::new();
        for leg in 0..8 {
            for k in 0..=10 {
                let t = f64::from(k) / 10.0;
                let x = if leg % 2 == 0 {
                    t * 100.0
                } else {
                    100.0 - t * 100.0
                };
                zig.push(InkPoint::new(
                    x,
                    94.0 + f64::from(leg) * 1.5 + t * 1.5,
                    (leg * 11 + k) as u32 * 6,
                ));
            }
        }
        let opts = CommitOptions {
            scribble: true,
            ..CommitOptions::default()
        };
        let r = ed
            .commit_stroke(pen(), &PenExtras::default(), zig.clone(), &opts)
            .unwrap();
        assert_eq!(r.kind, "scribble");
        assert_eq!(r.change.removed, vec![word.id.clone()]);
        assert!(ed.stroke(&other.id).is_some());
        ed.undo();
        assert!(ed.stroke(&word.id).is_some());
        // Off: it is a normal stroke.
        let r = ed
            .commit_stroke(pen(), &PenExtras::default(), zig, &CommitOptions::default())
            .unwrap();
        assert_eq!(r.kind, "stroke");
    }

    /// Pen-up on a full page (#182): committing a stroke on the performance notebook's page of 216
    /// words stays well inside a frame, for a word and for a long zigzag across a line, and a save holds
    /// the editor (which the pen-up needs) for under 4 ms. Timed in a release build
    /// (`cargo test --release -p inkstead-core pen_up_on_a_full_page -- --nocapture`); a debug build
    /// only prints.
    #[test]
    fn pen_up_on_a_full_page() {
        let (_dir, mut ed) = editor();
        for points in crate::perf::page_of_writing(0) {
            ed.add_stroke(pen(), points).unwrap();
        }
        let opts = CommitOptions {
            scribble: true,
            ..CommitOptions::default()
        };
        // Up and down across the width of the page over one line, the way the phone test wrote.
        let zigzag = |line: usize| -> Vec<InkPoint> {
            let y = 90.0 + line as f64 * 30.0;
            (0..=48)
                .map(|k| {
                    let x = 50.0 + f64::from(k) * 10.0;
                    let dy = if k % 2 == 0 { -8.0 } else { 8.0 };
                    InkPoint::new(x, y + dy, k * 12)
                })
                .collect()
        };
        // One more word at the end of a line.
        let word = |line: usize| -> Vec<InkPoint> {
            let y = 90.0 + line as f64 * 30.0;
            (0..=60)
                .map(|k| {
                    let t = f64::from(k) * 0.4;
                    InkPoint::new(
                        520.0 + f64::from(k) * 0.9 + 4.0 * t.cos(),
                        y - 6.0 + 6.0 * t.sin(),
                        k * 8,
                    )
                })
                .collect()
        };
        let mut worst = std::time::Duration::ZERO;
        for line in 2..12 {
            for points in [zigzag(line), word(line)] {
                let start = std::time::Instant::now();
                ed.commit_stroke(pen(), &PenExtras::default(), points, &opts)
                    .unwrap();
                worst = worst.max(start.elapsed());
            }
        }
        println!("worst commit on a full page: {worst:?}");
        // The save that runs 500 ms after the last stroke holds the same editor, so a pen-up can wait for
        // it: only its copy of the page does (begin_save); the files are written after.
        ed.commit_stroke(pen(), &PenExtras::default(), word(12), &opts)
            .unwrap();
        let t = std::time::Instant::now();
        let pending = ed.begin_save();
        let held = t.elapsed();
        let t = std::time::Instant::now();
        pending.write().unwrap();
        println!(
            "save on a full page: editor held {held:?}, files written after in {:?}",
            t.elapsed()
        );
        #[cfg(not(debug_assertions))]
        {
            assert!(worst.as_secs_f64() < 0.004, "a pen-up took {worst:?}");
            assert!(
                held.as_secs_f64() < 0.004,
                "a save held the editor {held:?}"
            );
        }
    }

    #[test]
    fn drawn_check_ticks_a_checkbox() {
        let (_dir, mut ed) = editor();
        let cb = ed
            .add_object(r#"{"type":"checkbox","x":100,"y":100,"w":14,"h":14,"label":[]}"#)
            .unwrap();
        let v = [
            (102.0, 106.0),
            (104.0, 109.0),
            (106.0, 112.0),
            (109.0, 106.0),
            (112.0, 100.0),
            (115.0, 94.0),
        ];
        let pts: Vec<InkPoint> = v
            .iter()
            .enumerate()
            .map(|(i, p)| InkPoint::new(p.0, p.1, i as u32 * 10))
            .collect();
        let r = ed
            .commit_stroke(pen(), &PenExtras::default(), pts, &CommitOptions::default())
            .unwrap();
        assert_eq!(r.kind, "check");
        assert_eq!(ed.object(&cb.id).unwrap()["checked"], true);
        assert!(ed.strokes().is_empty());
    }

    #[test]
    fn shapes_fill_and_area() {
        let (_dir, mut ed) = editor();
        let cm = measure::PT_PER_CM;
        let fit =
            crate::shapes::panel_shape("rectangle", (100.0, 100.0, 5.0 * cm, 4.0 * cm)).unwrap();
        let extras = PenExtras {
            fill: Some("#FF000080".into()),
            ..PenExtras::default()
        };
        let change = ed.add_shape(pen(), &extras, &fit).unwrap();
        let view = &change.added[0];
        assert_eq!(view.fill_color.as_deref(), Some("#FF000080"));
        assert!(!view.fill_outline.is_empty());
        let m = ed
            .measure_strokes(std::slice::from_ref(&view.id), 1.0)
            .unwrap();
        assert_eq!(m.kind, "area");
        assert!((m.value - 20.0).abs() < 0.2, "{}", m.value);
        assert!(m.label.starts_with("20.0 cm²"));
        // A precise erase turns the filled shape into open lines.
        let change = ed.erase_partial(&[(100.0, 100.0 + 2.0 * cm)], 3.0);
        assert!(
            change
                .added
                .iter()
                .all(|v| v.fill_color.is_none() && v.shape.is_none())
        );
    }

    /// A shape's handles sit where its outline is: a moved shape keeps them, a mirrored, turned or
    /// scaled one has none (they were placed by its size only, on the wrong side).
    #[test]
    fn a_turned_or_mirrored_shape_has_no_handles() {
        let (_dir, mut ed) = editor();
        let fit = crate::shapes::panel_shape("callout", (100.0, 100.0, 200.0, 120.0)).unwrap();
        let add = |ed: &mut PageEditor| -> StrokeId {
            ed.add_shape(pen(), &PenExtras::default(), &fit)
                .unwrap()
                .added[0]
                .id
                .clone()
        };
        let handles_of = |ed: &PageEditor, id: &StrokeId| {
            let view = ed.strokes().into_iter().find(|v| &v.id == id).unwrap();
            let m: serde_json::Map<String, Value> =
                serde_json::from_str(view.shape.as_deref().unwrap()).unwrap();
            (
                crate::shapes::handles::handles(&m).len(),
                crate::shapes::handles::drag(&m, "tail", 0.0, 0.0, false).is_some(),
            )
        };
        let moved = add(&mut ed);
        ed.transform(
            std::slice::from_ref(&moved),
            &[1.0, 0.0, 0.0, 1.0, 40.0, 30.0],
        );
        assert!(handles_of(&ed, &moved).0 > 0);
        for m in [
            [-1.0, 0.0, 0.0, 1.0, 600.0, 0.0],
            [-1.0, 0.0, 0.0, -1.0, 400.0, 320.0],
            [0.0, 1.0, -1.0, 0.0, 400.0, 0.0],
        ] {
            let id = add(&mut ed);
            ed.transform(std::slice::from_ref(&id), &m);
            assert_eq!(handles_of(&ed, &id), (0, false), "{m:?}");
        }
    }

    /// PEN-33: a handle drag changes the shape in one undo step; the
    /// stroke keeps its id and style.
    #[test]
    fn a_dragged_handle_reshapes_in_one_undo_step() {
        let (_dir, mut ed) = editor();
        let fit = crate::shapes::panel_shape("rectangle", (100.0, 100.0, 200.0, 120.0)).unwrap();
        let id = ed
            .add_shape(pen(), &PenExtras::default(), &fit)
            .unwrap()
            .added[0]
            .id
            .clone();
        let params = fit.params_map().unwrap();
        let h = crate::shapes::handles::handles(&params)
            .into_iter()
            .find(|h| h.id == "c0")
            .unwrap();
        let drag =
            crate::shapes::handles::drag(&params, "c0", h.x + 20.0, h.y + 20.0, true).unwrap();
        let change = ed.reshape(&id, &drag.fit).unwrap();
        assert_eq!(change.added[0].id, id);
        let shape = ed.stroke(&id).unwrap().shape().unwrap().clone();
        assert_eq!(shape["radii"].as_array().map(Vec::len), Some(4));
        // The stored points follow the rounded corners.
        assert!(ed.stroke(&id).unwrap().points.len() > 5);
        ed.undo();
        assert!(
            ed.stroke(&id)
                .unwrap()
                .shape()
                .unwrap()
                .get("radii")
                .is_none()
        );
        // A stroke that is no shape can't be reshaped.
        let plain = ed
            .commit_stroke(
                pen(),
                &PenExtras::default(),
                horizontal(400.0),
                &Default::default(),
            )
            .unwrap()
            .change
            .added[0]
            .id
            .clone();
        assert!(ed.reshape(&plain, &drag.fit).is_err());
    }

    /// PEN-33: a wave started on coordinate axes is drawn on them.
    #[test]
    fn a_wave_started_on_the_axes_sits_on_them() {
        let (_dir, mut ed) = editor();
        let axes = crate::shapes::panel_shape("axes", (100.0, 100.0, 200.0, 200.0)).unwrap();
        ed.add_shape(pen(), &PenExtras::default(), &axes).unwrap();
        // Started 8 pt off the origin (200, 200), a little crooked.
        let wave = crate::shapes::panel_shape("sine", (206.0, 186.0, 90.0, 20.0)).unwrap();
        let fitted = ed.fit_to_page(&wave);
        let pts = crate::shapes::read_points(&fitted.params_map().unwrap());
        assert_eq!(pts[0], (200.0, 200.0));
        assert_eq!(pts[1], (290.0, 200.0));
        let added = ed.add_shape(pen(), &PenExtras::default(), &wave).unwrap();
        assert!(
            added.added[0]
                .shape
                .as_deref()
                .unwrap()
                .contains("[200,200]")
        );
        // Far from the origin it stays where it was drawn.
        let away = crate::shapes::panel_shape("sine", (400.0, 400.0, 90.0, 20.0)).unwrap();
        assert_eq!(ed.fit_to_page(&away), away);
    }
}

#[cfg(test)]
mod tape_tests {
    use super::*;
    use crate::ink::Color;

    /// #169: the welcome notebook that beta users have was written with
    /// object keys `b0`..`b6`, which are not well-formed order keys. New
    /// strokes were keyed after the last stroke only (`a7`) and sorted
    /// under every text box, so tape covered nothing.
    #[test]
    fn tape_covers_the_welcome_notebooks_text() {
        let dir = tempfile::tempdir().unwrap();
        let lib = crate::Library::open(dir.path()).unwrap();
        let item = lib
            .add_sample_notebook(
                "",
                include_str!("../../tests/fixtures/sample-notebook.json"),
            )
            .unwrap();
        let book = lib
            .open_notebook(&crate::NotebookId::parse(&item.notebook_id.unwrap()).unwrap())
            .unwrap();
        let page = book.open_page(&book.pages()[0].id).unwrap();
        let mut ed = PageEditor::new(page, "blank", false);
        let objects = ed.objects();
        assert!(
            objects.iter().any(|o| !crate::order::is_valid_key(&o.z)),
            "the old keys"
        );
        let tape = StrokeStyle::for_pen(Tool::Tape, Color::rgba(255, 233, 168, 255), 22.7);
        let pts = vec![
            InkPoint::new(80.0, 470.0, 0),
            InkPoint::new(400.0, 470.0, 300),
        ];
        let r = ed
            .commit_stroke(tape, &PenExtras::default(), pts, &CommitOptions::default())
            .unwrap();
        let z = r.change.added[0].z.clone();
        assert!(crate::order::is_valid_key(&z), "{z}");
        for o in &objects {
            assert!(
                z.as_str() > o.z.as_str(),
                "tape {z} under {:?} {}",
                o.kind,
                o.z
            );
        }
        for s in ed.strokes().iter().filter(|s| s.id != r.change.added[0].id) {
            assert!(z > s.z, "tape {z} under stroke {}", s.z);
        }
        // Bringing an old stroke to the front puts it above the text boxes too.
        let first = ed.strokes()[0].id.clone();
        let sel = crate::edit::Selection {
            strokes: vec![first.clone()],
            ..Default::default()
        };
        ed.reorder(&sel, "front").unwrap();
        let moved = ed.strokes().into_iter().find(|s| s.id == first).unwrap();
        assert!(
            objects.iter().all(|o| moved.z.as_str() > o.z.as_str()),
            "{}",
            moved.z
        );
        // The next stroke goes on top of everything.
        let next = ed
            .add_stroke(
                crate::edit::tests::pen(),
                crate::edit::tests::horizontal(500.0),
            )
            .unwrap();
        assert!(next.z > z, "{} after {z}", next.z);
    }
}
