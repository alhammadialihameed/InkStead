// SPDX-License-Identifier: GPL-3.0-or-later

//! Fill within lines on a page (PEN-32): which lines hold the paint back,
//! starting a fill, keeping it as an object under the ink, and erasing
//! fills like strokes.

use serde_json::json;

use crate::error::{Error, Result};
use crate::ink::Tool;
use crate::ink::fill::{self, BorderImage, Borders, FillSession, FillSettings};
use crate::objects::{self as obj, CanvasObject, ObjectJson, ObjectKind};

use super::erase::EraseFilter;
use super::{PageChange, PageEditor, points_bbox};

type P = (f64, f64);

impl EraseFilter {
    /// True when the filter lets the eraser touch a fill object. Fills
    /// count as highlights for the kind filter.
    pub fn matches_fill(&self, o: &ObjectJson) -> bool {
        let any_kind = self.ink || self.highlights || self.shapes || self.tape;
        if any_kind && !self.highlights {
            return false;
        }
        if let Some(c) = &self.color {
            let own = o
                .get("color")
                .and_then(serde_json::Value::as_str)
                .unwrap_or("");
            if super::erase::delta_e(c, own).is_none_or(|d| d > 5.0) {
                return false;
            }
        }
        if let Some(l) = &self.layer
            && obj::layer_of(o) != l.as_str()
        {
            return false;
        }
        true
    }
}

impl PageEditor {
    /// The part of the page a fill looks at: `view` (the visible part of
    /// the page, pt) grown by twice the brush width, within the paper.
    pub fn fill_area(&self, view: [f64; 4], settings: &FillSettings) -> [f64; 4] {
        let m = (2.0 * settings.width).max(72.0);
        let mut a = [view[0] - m, view[1] - m, view[2] + m, view[3] + m];
        if let Some(w) = self.page.width() {
            a[0] = a[0].max(0.0);
            a[2] = a[2].min(w);
        }
        if let Some(h) = self.page.height() {
            a[1] = a[1].max(0.0);
            a[3] = a[3].min(h);
        }
        a
    }

    /// The lines that hold paint back inside `area`: strokes on visible
    /// layers (highlights and fills don't count), and the outlines of
    /// objects (text boxes, images, stickers, tables, formulas, ...), which
    /// hold paint by their edge, so a box can be colored in.
    pub fn fill_borders(&self, area: [f64; 4]) -> Borders {
        let mut b = Borders::new();
        for e in self.near(area, 0.0) {
            let l = self.layer_state(&e.stroke.layer);
            if !l.visible || l.deleted || matches!(e.stroke.style.tool, Tool::Highlighter) {
                continue;
            }
            b.add_outline(&e.view.outline);
            b.add_line(&e.centerline, e.half_width);
        }
        for o in self.objects_near(area, 0.0) {
            let l = self.layer_state(&self.object_layer(&o.view));
            if !l.visible || l.deleted {
                continue;
            }
            match o.view.kind {
                ObjectKind::Fill => {}
                ObjectKind::Connector => b.add_outline(&o.view.path),
                _ => b.add_edge(obj::corners(&o.json).to_vec()),
            }
        }
        b
    }

    /// Starts a fill at the pen's first point. `view` is the visible part
    /// of the page; `pdf` the rendered PDF page under it, when there is
    /// one, so its lines hold paint too.
    pub fn begin_fill(
        &self,
        start: P,
        view: [f64; 4],
        settings: &FillSettings,
        pdf: Option<BorderImage>,
    ) -> FillSession {
        let area = self.fill_area(view, settings);
        let mut borders = self.fill_borders(area);
        if let Some(img) = pdf {
            borders.add_image(img);
        }
        FillSession::new(&borders, start, settings, area)
    }

    /// Keeps a finished fill as one object on the active layer, under the
    /// strokes of that layer. `None` when nothing was painted. One undo
    /// step.
    pub fn add_fill(
        &mut self,
        rings: &[Vec<P>],
        color: &str,
        opacity: f64,
    ) -> Result<Option<CanvasObject>> {
        self.check_unlocked()?;
        self.check_active_layer()?;
        let Some(mut o) = fill::fill_object(rings, color, opacity) else {
            return Ok(None);
        };
        let layer = self.active_layer().clone();
        let lowest = self
            .entries
            .values()
            .filter(|e| e.stroke.layer == layer && crate::order::is_valid_key(&e.stroke.z))
            .map(|e| e.stroke.z.as_str())
            .chain(
                self.objects
                    .values()
                    .filter(|o| {
                        o.view.layer == layer.as_str() && crate::order::is_valid_key(&o.view.z)
                    })
                    .map(|o| o.view.z.as_str()),
            )
            .min()
            .map(str::to_owned);
        let z = crate::order::key_between(None, lowest.as_deref())
            .map_err(|e| Error::InvalidArgument(e.to_string()))?;
        o.insert(
            "id".into(),
            json!(crate::ids::ObjectId::generate().to_string()),
        );
        o.insert("layer".into(), json!(layer.as_str()));
        o.insert("z".into(), json!(z));
        self.stamp_object(&mut o);
        let id = obj::id_of(&o).unwrap_or_default().to_owned();
        self.commit_all(Vec::new(), Vec::new(), Vec::new(), vec![o]);
        Ok(self.object_view(&id))
    }

    /// Fill objects an eraser may touch near `bbox`.
    fn erasable_fills(&self, bbox: [f64; 4], radius: f64, filter: &EraseFilter) -> Vec<ObjectJson> {
        self.objects_near(bbox, radius)
            .into_iter()
            .filter(|o| o.view.kind == ObjectKind::Fill)
            .filter(|o| self.editable_layer_str(&o.view.layer))
            .filter(|o| !obj::is_locked(&o.json))
            .filter(|o| filter.matches_fill(&o.json))
            .map(|o| o.json.clone())
            .collect()
    }

    /// Whole eraser on fills: removes the fills the path touches.
    pub(crate) fn fills_hit(
        &self,
        path: &[P],
        radius: f64,
        filter: &EraseFilter,
    ) -> Vec<ObjectJson> {
        let Some(bbox) = points_bbox(path) else {
            return Vec::new();
        };
        self.erasable_fills(bbox, radius, filter)
            .into_iter()
            .filter(|o| fill::hit(&fill::rings_of(o), path, radius))
            .collect()
    }

    /// Precise eraser on fills: the fills before and after the cut. A fill
    /// rubbed out completely is only in the first list.
    pub(crate) fn fills_cut(
        &self,
        path: &[P],
        radius: f64,
        filter: &EraseFilter,
    ) -> (Vec<ObjectJson>, Vec<ObjectJson>) {
        let Some(bbox) = points_bbox(path) else {
            return (Vec::new(), Vec::new());
        };
        let mut before = Vec::new();
        let mut after = Vec::new();
        for o in self.erasable_fills(bbox, radius, filter) {
            let Some(left) = fill::cut(&fill::rings_of(&o), path, radius) else {
                continue;
            };
            before.push(o.clone());
            if left.is_empty() {
                continue;
            }
            let (color, opacity) = (
                o.get("color")
                    .and_then(serde_json::Value::as_str)
                    .unwrap_or("#FFD84D")
                    .to_owned(),
                o.get("opacity")
                    .and_then(serde_json::Value::as_f64)
                    .unwrap_or(fill::DEFAULT_OPACITY),
            );
            if let Some(mut piece) = fill::fill_object(&left, &color, opacity) {
                // Same object, new shape: keep everything but the geometry.
                for (k, v) in &o {
                    if !matches!(k.as_str(), "paths" | "bbox" | "x" | "y" | "w" | "h" | "rot") {
                        piece.insert(k.clone(), v.clone());
                    }
                }
                after.push(piece);
            }
        }
        (before, after)
    }

    /// Erases fills only (both eraser kinds), for apps that send the
    /// eraser path once more after the strokes. One undo step.
    pub fn erase_fills(
        &mut self,
        path: &[P],
        radius: f64,
        precise: bool,
        filter: &EraseFilter,
    ) -> PageChange {
        let (before, after) = if precise {
            self.fills_cut(path, radius, filter)
        } else {
            (self.fills_hit(path, radius, filter), Vec::new())
        };
        self.commit_all(Vec::new(), Vec::new(), before, after)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::edit::tests::{editor, pen};
    use crate::ink::InkPoint;

    fn pt(x: f64, y: f64) -> InkPoint {
        InkPoint::new(x, y, 0)
    }

    fn draw_box(ed: &mut PageEditor) {
        for (a, b) in [
            ((100.0, 100.0), (300.0, 100.0)),
            ((300.0, 100.0), (300.0, 300.0)),
            ((300.0, 300.0), (100.0, 300.0)),
            ((100.0, 300.0), (100.0, 100.0)),
        ] {
            let pts: Vec<InkPoint> = (0..=20)
                .map(|k| {
                    let t = k as f64 / 20.0;
                    pt(a.0 + (b.0 - a.0) * t, a.1 + (b.1 - a.1) * t)
                })
                .collect();
            ed.add_stroke(pen(), pts).unwrap();
        }
    }

    fn sweep(ed: &PageEditor) -> Vec<Vec<P>> {
        let mut s = ed.begin_fill(
            (150.0, 200.0),
            [0.0, 0.0, 595.0, 842.0],
            &FillSettings::default(),
            None,
        );
        let path: Vec<P> = (0..=60).map(|k| (150.0 + k as f64 * 5.0, 200.0)).collect();
        s.add_points(&path);
        s.outline()
    }

    #[test]
    fn a_fill_stays_inside_drawn_lines_and_sits_under_them() {
        let (_dir, mut ed) = editor();
        draw_box(&mut ed);
        let rings = sweep(&ed);
        assert!(!rings.is_empty());
        let max_x = rings.iter().flatten().map(|p| p.0).fold(0.0, f64::max);
        assert!(max_x < 302.0, "leaked to {max_x}");
        let o = ed.add_fill(&rings, "#F2B8A8FF", 0.6).unwrap().unwrap();
        assert_eq!(o.kind, ObjectKind::Fill);
        assert!(!o.path.is_empty());
        // Under every stroke of its layer, in the file and in the SVG.
        let first_stroke_z = ed.strokes().iter().map(|s| s.z.clone()).min().unwrap();
        assert!(o.z < first_stroke_z);
        let svg = ed.svg();
        let fill_at = svg.find("#F2B8A8").unwrap();
        let ink_at = svg.find("#000000").unwrap();
        assert!(fill_at < ink_at, "fill must be drawn first");
        // Undo takes it away again.
        ed.undo();
        assert!(ed.objects().is_empty());
    }

    #[test]
    fn a_fill_is_recolored_like_a_stroke() {
        // Highlighter T6: the lasso selects a fill and a new color applies
        // to it, keeping its opacity; one undo step brings the old color.
        let (_dir, mut ed) = editor();
        draw_box(&mut ed);
        let rings = sweep(&ed);
        let o = ed.add_fill(&rings, "#FFE14D", 0.35).unwrap().unwrap();
        let sel = ed.select(
            &[(90.0, 90.0), (310.0, 90.0), (310.0, 310.0), (90.0, 310.0)],
            false,
            crate::edit::select::SelectKinds::default(),
        );
        assert!(sel.objects.contains(&o.id), "the lasso missed the fill");
        ed.set_style(&sel, Some("#3FA7E0FF"), None).unwrap();
        let fill = ed.objects().into_iter().find(|x| x.id == o.id).unwrap();
        let json: serde_json::Value = serde_json::from_str(&fill.json).unwrap();
        assert_eq!(json["color"], "#3FA7E0");
        assert!((json["opacity"].as_f64().unwrap() - 0.35).abs() < 1e-6);
        ed.undo();
        let fill = ed.objects().into_iter().find(|x| x.id == o.id).unwrap();
        let json: serde_json::Value = serde_json::from_str(&fill.json).unwrap();
        assert_eq!(json["color"], "#FFE14D");
    }

    #[test]
    fn hidden_layers_do_not_hold_paint() {
        let (_dir, mut ed) = editor();
        draw_box(&mut ed);
        let mut layers = std::collections::HashMap::new();
        layers.insert(
            crate::ids::LayerId::main(),
            crate::edit::LayerState {
                order: "a0".into(),
                visible: false,
                locked: false,
                deleted: false,
                opacity: 1.0,
            },
        );
        ed.set_layers(layers);
        let rings = sweep(&ed);
        let max_x = rings.iter().flatten().map(|p| p.0).fold(0.0, f64::max);
        assert!(max_x > 400.0, "a hidden box still held the paint");
    }

    #[test]
    fn objects_hold_paint_by_their_outline() {
        let (_dir, mut ed) = editor();
        ed.add_object(r#"{"type":"image","src":"assets/x.png","x":250,"y":150,"w":100,"h":100}"#)
            .unwrap();
        let rings = sweep(&ed);
        // Started outside it: paint goes around the image, never over it.
        assert!(
            !fill::rings_contain(&rings, (300.0, 200.0)),
            "painted over the image"
        );
        assert!(fill::rings_contain(&rings, (200.0, 200.0)));
        assert!(fill::rings_contain(&rings, (400.0, 200.0)));
    }

    #[test]
    fn a_fill_started_inside_a_text_box_stays_inside_it() {
        let (_dir, mut ed) = editor();
        ed.add_object(r#"{"type":"text","md":"Name","x":120,"y":150,"w":250,"h":100}"#)
            .unwrap();
        let mut s = ed.begin_fill(
            (150.0, 200.0),
            [0.0, 0.0, 595.0, 842.0],
            &FillSettings::from_mm(8.0, 2.0),
            None,
        );
        s.add_points(
            &(0..=60)
                .map(|k| (150.0 + f64::from(k) * 5.0, 200.0))
                .collect::<Vec<_>>(),
        );
        let rings = s.outline();
        assert!(fill::rings_contain(&rings, (200.0, 200.0)));
        let max_x = rings.iter().flatten().map(|p| p.0).fold(0.0, f64::max);
        assert!(max_x < 372.0, "leaked out of the text box to {max_x}");
    }

    #[test]
    fn erasers_remove_and_cut_fills() {
        let (_dir, mut ed) = editor();
        draw_box(&mut ed);
        let rings = sweep(&ed);
        let o = ed.add_fill(&rings, "#F2B8A8FF", 0.6).unwrap().unwrap();
        // A precise eraser through the middle cuts it in two, same id.
        let change = ed.erase_fills(
            &[(200.0, 150.0), (200.0, 250.0)],
            4.0,
            true,
            &EraseFilter::default(),
        );
        assert!(!change.is_empty());
        let after = ed.object(&o.id).unwrap().clone();
        assert_eq!(fill::rings_of(&after).len(), 2);
        // A whole eraser removes it.
        ed.erase_fills(&[(180.0, 200.0)], 2.0, false, &EraseFilter::default());
        assert!(ed.object(&o.id).is_none());
        // An ink-only filter leaves fills alone.
        ed.undo();
        let ink_only = EraseFilter {
            ink: true,
            ..EraseFilter::default()
        };
        ed.erase_fills(&[(180.0, 200.0)], 2.0, false, &ink_only);
        assert!(ed.object(&o.id).is_some());
        // The normal eraser calls reach fills too.
        ed.erase_strokes_at(&[(180.0, 200.0)], 2.0);
        assert!(ed.object(&o.id).is_none());
    }

    #[test]
    fn the_fill_survives_the_file_round_trip() {
        let (_dir, mut ed) = editor();
        draw_box(&mut ed);
        let rings = sweep(&ed);
        let o = ed.add_fill(&rings, "#F2B8A8FF", 0.6).unwrap().unwrap();
        let json = ed.page().to_inkj().to_json();
        let file =
            crate::ink::inkj::InkjFile::parse(json.as_bytes(), std::path::Path::new("p-x.inkj"))
                .unwrap();
        let back = file
            .objects
            .iter()
            .find(|m| obj::id_of(m) == Some(o.id.as_str()))
            .unwrap();
        assert_eq!(back["type"], "fill");
        assert_eq!(fill::rings_of(back).len(), rings.len());
        // The page SVG has the fill as a path.
        assert!(ed.svg().contains("fill=\"#F2B8A8\""));
    }
}
