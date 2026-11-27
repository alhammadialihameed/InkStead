// SPDX-License-Identifier: GPL-3.0-or-later

//! Selecting and arranging (PEN-13, PAG-19, PAG-20): lasso and rectangle
//! selection with filters, taps, groups, z-order, locking, style and
//! layers.
//!
//! A selection never holds items on hidden, locked or deleted layers, nor
//! locked objects (they are counted in `locked_skipped`). Selecting one
//! member of a group selects the whole group; a group with a locked member
//! stays locked as a whole.

use std::collections::{HashMap, HashSet};

use serde_json::{Value, json};

use crate::error::{Error, Result};
use crate::ids::{LayerId, StrokeId};
use crate::ink::geometry::{self, Transform};
use crate::ink::{Color, Stroke, fields};
use crate::objects::{self as obj, ObjectJson, ObjectKind};

use super::erase::{StrokeKind, kind_of};
use super::{PageChange, PageEditor, Selection, points_bbox};

type P = (f64, f64);

/// What the lasso picks up (PEN-13 settings). All on by default.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct SelectKinds {
    pub ink: bool,
    pub highlights: bool,
    pub shapes: bool,
    pub tape: bool,
    pub images: bool,
    pub text: bool,
    pub stickers: bool,
}

impl Default for SelectKinds {
    fn default() -> Self {
        SelectKinds {
            ink: true,
            highlights: true,
            shapes: true,
            tape: true,
            images: true,
            text: true,
            stickers: true,
        }
    }
}

impl SelectKinds {
    fn stroke(&self, s: &Stroke) -> bool {
        match kind_of(s) {
            StrokeKind::Ink => self.ink,
            StrokeKind::Highlight => self.highlights,
            StrokeKind::Shape => self.shapes,
            StrokeKind::Tape => self.tape,
        }
    }

    fn object(&self, k: ObjectKind) -> bool {
        match k {
            ObjectKind::Image | ObjectKind::Graph | ObjectKind::Video | ObjectKind::Unknown => {
                self.images
            }
            ObjectKind::Sticker => self.stickers,
            ObjectKind::Text
            | ObjectKind::Table
            | ObjectKind::Checkbox
            | ObjectKind::Math
            | ObjectKind::Link
            | ObjectKind::LinkCard
            | ObjectKind::Sticky => self.text,
            ObjectKind::Connector | ObjectKind::Frame => self.shapes,
            ObjectKind::Fill => self.highlights,
        }
    }
}

/// A new group id, `g-<ULID>`.
pub fn new_group_id() -> String {
    format!("g-{}", ulid::Ulid::generate())
}

impl PageEditor {
    fn finish_selection(
        &self,
        mut strokes: Vec<StrokeId>,
        mut objects: Vec<String>,
        mut locked: u32,
    ) -> Selection {
        // Whole groups.
        let groups: HashSet<String> = strokes
            .iter()
            .filter_map(|id| self.entries.get(id)?.stroke.group().map(str::to_owned))
            .chain(
                objects
                    .iter()
                    .filter_map(|id| obj::group_of(&self.objects.get(id)?.json).map(str::to_owned)),
            )
            .collect();
        if !groups.is_empty() {
            for e in self.entries.values() {
                if e.stroke.group().is_some_and(|g| groups.contains(g))
                    && self.editable_layer(&e.stroke.layer)
                    && !strokes.contains(&e.stroke.id)
                {
                    strokes.push(e.stroke.id.clone());
                }
            }
            for (id, o) in &self.objects {
                if obj::group_of(&o.json).is_some_and(|g| groups.contains(g))
                    && !objects.contains(id)
                {
                    objects.push(id.clone());
                }
            }
            // A group with a locked member stays locked.
            let locked_groups: HashSet<String> = objects
                .iter()
                .filter_map(|id| self.objects.get(id))
                .filter(|o| obj::is_locked(&o.json))
                .filter_map(|o| obj::group_of(&o.json).map(str::to_owned))
                .collect();
            if !locked_groups.is_empty() {
                strokes.retain(|id| {
                    !self
                        .entries
                        .get(id)
                        .and_then(|e| e.stroke.group())
                        .is_some_and(|g| locked_groups.contains(g))
                });
                objects.retain(|id| {
                    let o = &self.objects[id].json;
                    let in_locked = obj::group_of(o).is_some_and(|g| locked_groups.contains(g));
                    if in_locked {
                        locked += 1;
                    }
                    !in_locked
                });
            }
        }
        let before = objects.len();
        objects.retain(|id| !obj::is_locked(&self.objects[id].json));
        locked += (before - objects.len()) as u32;
        strokes.sort_by(|a, b| self.draw_cmp(&self.entries[a].stroke, &self.entries[b].stroke));
        objects.sort_by(|a, b| {
            let (x, y) = (&self.objects[a].view, &self.objects[b].view);
            x.z.cmp(&y.z).then_with(|| x.id.cmp(&y.id))
        });
        Selection {
            strokes,
            objects,
            locked_skipped: locked,
        }
    }

    fn select_by(
        &self,
        bbox: [f64; 4],
        inside: &dyn Fn(P) -> bool,
        mostly: bool,
        kinds: SelectKinds,
    ) -> Selection {
        let strokes: Vec<StrokeId> = self
            .near(bbox, 0.0)
            .into_iter()
            .filter(|e| self.editable_layer(&e.stroke.layer) && kinds.stroke(&e.stroke))
            .filter(|e| {
                let n = e.centerline.len();
                let count = e.centerline.iter().filter(|p| inside(**p)).count();
                n > 0
                    && if mostly {
                        count as f64 >= super::LASSO_SHARE * n as f64
                    } else {
                        count == n
                    }
            })
            .map(|e| e.stroke.id.clone())
            .collect();
        let objects: Vec<String> = self
            .objects_near(bbox, 0.0)
            .into_iter()
            .filter(|o| self.editable_layer_str(&o.view.layer) && kinds.object(o.view.kind))
            .filter(|o| {
                if o.view.kind == ObjectKind::Connector {
                    let route = route_points(&o.view.json);
                    return !route.is_empty() && route.iter().all(|p| inside(*p));
                }
                let cs = obj::corners(&o.json);
                if mostly {
                    let c = ((cs[0].0 + cs[2].0) / 2.0, (cs[0].1 + cs[2].1) / 2.0);
                    inside(c)
                } else {
                    cs.iter().all(|p| inside(*p))
                }
            })
            .map(|o| o.view.id.clone())
            .collect();
        self.finish_selection(strokes, objects, 0)
    }

    /// Strokes and objects inside a lasso polygon (`mostly`: at least 60 %
    /// of a stroke's points, an object's center; otherwise all of them).
    pub fn select(&self, polygon: &[P], mostly: bool, kinds: SelectKinds) -> Selection {
        let Some(bbox) = points_bbox(polygon) else {
            return Selection::default();
        };
        if polygon.len() < 3 {
            return Selection::default();
        }
        self.select_by(
            bbox,
            &|p| geometry::point_in_polygon(p, polygon),
            mostly,
            kinds,
        )
    }

    /// Rectangle selection (`[x0, y0, x1, y1]`).
    pub fn select_rect(&self, rect: [f64; 4], mostly: bool, kinds: SelectKinds) -> Selection {
        let r = [
            rect[0].min(rect[2]),
            rect[1].min(rect[3]),
            rect[0].max(rect[2]),
            rect[1].max(rect[3]),
        ];
        self.select_by(
            r,
            &|p| p.0 >= r[0] && p.0 <= r[2] && p.1 >= r[1] && p.1 <= r[3],
            mostly,
            kinds,
        )
    }

    /// The topmost stroke or object within `r` of a point (a tap with the
    /// lasso, PEN-13 step 7), with its group. Locked items are reported in
    /// `locked_skipped`.
    pub fn hit(&self, x: f64, y: f64, r: f64) -> Selection {
        let p = (x, y);
        let r = r.max(0.0);
        let mut best: Option<(String, String, bool)> = None; // (layer order + z, id, is object)
        let consider =
            |best: &mut Option<(String, String, bool)>, key: String, id: String, is_obj: bool| {
                if best.as_ref().is_none_or(|b| key > b.0) {
                    *best = Some((key, id, is_obj));
                }
            };
        let bbox = [x, y, x, y];
        for e in self.near(bbox, r + 20.0) {
            if !self.editable_layer(&e.stroke.layer) {
                continue;
            }
            let d = geometry::polyline_distance(p, &e.centerline);
            let filled = !e.view.fill_outline.is_empty() && {
                let poly: Vec<P> = e
                    .view
                    .fill_outline
                    .chunks_exact(2)
                    .map(|c| (f64::from(c[0]), f64::from(c[1])))
                    .collect();
                geometry::point_in_polygon(p, &poly)
            };
            if d <= r + e.half_width || filled {
                let key = format!("{}\u{0}{}", self.layer_order(&e.stroke.layer), e.stroke.z);
                consider(&mut best, key, e.stroke.id.to_string(), false);
            }
        }
        let mut locked = 0;
        for o in self.objects_near(bbox, r) {
            let layer = self.object_layer(&o.view);
            if !self.editable_layer(&layer) {
                continue;
            }
            let hit = if o.view.kind == ObjectKind::Connector {
                let route = route_points(&o.view.json);
                route.len() > 1 && geometry::polyline_distance(p, &route) <= r + 4.0
            } else {
                obj::contains(&o.json, p, r)
            };
            if !hit {
                continue;
            }
            if obj::is_locked(&o.json) {
                locked += 1;
                continue;
            }
            let key = format!("{}\u{0}{}", self.layer_order(&layer), o.view.z);
            consider(&mut best, key, o.view.id.clone(), true);
        }
        match best {
            Some((_, id, true)) => self.finish_selection(Vec::new(), vec![id], locked),
            Some((_, id, false)) => match StrokeId::parse(&id) {
                Ok(sid) => self.finish_selection(vec![sid], Vec::new(), locked),
                Err(_) => Selection::default(),
            },
            None => Selection {
                locked_skipped: locked,
                ..Selection::default()
            },
        }
    }

    /// A stroke with its mirror images (PEN-29 "select mirror group").
    pub fn mirror_group(&self, id: &StrokeId) -> Selection {
        let Some(e) = self.entries.get(id) else {
            return Selection::default();
        };
        let root = e.stroke.mirror_of().unwrap_or(id.as_str()).to_owned();
        let group = e.stroke.group().map(str::to_owned);
        let strokes: Vec<StrokeId> = self
            .entries
            .values()
            .filter(|x| {
                x.stroke.id.as_str() == root
                    || x.stroke.mirror_of() == Some(root.as_str())
                    || (group.is_some()
                        && x.stroke.group() == group.as_deref()
                        && x.stroke.mirror_of().is_some())
            })
            .filter(|x| self.editable_layer(&x.stroke.layer))
            .map(|x| x.stroke.id.clone())
            .collect();
        self.finish_selection(strokes, Vec::new(), 0)
    }

    pub(crate) fn selected_strokes(&self, sel: &Selection) -> Vec<Stroke> {
        sel.strokes
            .iter()
            .filter_map(|id| self.entries.get(id))
            .filter(|e| self.editable_layer(&e.stroke.layer))
            .map(|e| e.stroke.clone())
            .collect()
    }

    pub(crate) fn selected_objects(&self, sel: &Selection) -> Vec<ObjectJson> {
        sel.objects
            .iter()
            .filter_map(|id| self.objects.get(id))
            .filter(|o| !obj::is_locked(&o.json) && self.editable_layer_str(&o.view.layer))
            .map(|o| o.json.clone())
            .collect()
    }

    /// Strokes anchored to cells of these tables (PAG-16).
    pub(crate) fn anchored_to(&self, tables: &HashSet<String>) -> Vec<Stroke> {
        if tables.is_empty() {
            return Vec::new();
        }
        self.entries
            .values()
            .filter(|e| e.stroke.anchor().is_some_and(|(o, _)| tables.contains(o)))
            .map(|e| e.stroke.clone())
            .collect()
    }

    /// `strokes` plus the ink anchored to the tables and sticky notes among
    /// `objects` (PAG-16, PAG-26): what moves, is copied or leaves the page
    /// with them.
    pub(crate) fn with_anchored(
        &self,
        mut strokes: Vec<Stroke>,
        objects: &[ObjectJson],
    ) -> Vec<Stroke> {
        let hosts: HashSet<String> = objects
            .iter()
            .filter(|o| matches!(ObjectKind::of(o), ObjectKind::Table | ObjectKind::Sticky))
            .filter_map(|o| obj::id_of(o).map(str::to_owned))
            .collect();
        for s in self.anchored_to(&hosts) {
            if !strokes.iter().any(|x| x.id == s.id) {
                strokes.push(s);
            }
        }
        strokes
    }

    /// Moves, scales or rotates strokes and objects. Ink anchored to a
    /// selected table or sticky note moves with it. One undo step.
    pub fn transform_items(&mut self, sel: &Selection, m: &Transform) -> PageChange {
        if *m == geometry::IDENTITY || !m.iter().all(|v| v.is_finite()) || self.is_locked() {
            return PageChange::default();
        }
        let objects = self.selected_objects(sel);
        let strokes = self.with_anchored(self.selected_strokes(sel), &objects);
        let after_strokes: Vec<Stroke> = strokes
            .iter()
            .map(|s| {
                let mut moved = s.clone();
                let old = moved.transform.unwrap_or(geometry::IDENTITY);
                moved.transform = Some(geometry::compose(m, &old));
                moved
            })
            .collect();
        let after_objects: Vec<ObjectJson> = objects
            .iter()
            .map(|o| {
                let mut moved = o.clone();
                obj::transform(&mut moved, m);
                moved
            })
            .collect();
        self.commit_all(strokes, after_strokes, objects, after_objects)
    }

    /// Changes the z-order of the selection within each layer: `front`,
    /// `back`, `forward` or `backward`. One undo step.
    pub fn reorder(&mut self, sel: &Selection, op: &str) -> Result<PageChange> {
        if !matches!(op, "front" | "back" | "forward" | "backward") {
            return Err(Error::InvalidArgument(format!(
                "unknown order operation {op:?}"
            )));
        }
        let picked: HashSet<String> = sel
            .strokes
            .iter()
            .map(|s| s.to_string())
            .chain(sel.objects.iter().cloned())
            .collect();
        // Every item per layer, by z.
        let mut layers: HashMap<String, Vec<(String, String)>> = HashMap::new();
        for e in self.entries.values() {
            layers
                .entry(e.stroke.layer.to_string())
                .or_default()
                .push((e.stroke.z.clone(), e.stroke.id.to_string()));
        }
        for o in self.objects.values() {
            layers
                .entry(o.view.layer.clone())
                .or_default()
                .push((o.view.z.clone(), o.view.id.clone()));
        }
        let mut new_z: HashMap<String, String> = HashMap::new();
        for items in layers.values_mut() {
            if !items.iter().any(|(_, id)| picked.contains(id)) {
                continue;
            }
            items.sort();
            let ids: Vec<String> = items.iter().map(|(_, id)| id.clone()).collect();
            let mut order = ids.clone();
            match op {
                "front" => {
                    order.retain(|id| !picked.contains(id));
                    order.extend(ids.iter().filter(|id| picked.contains(*id)).cloned());
                }
                "back" => {
                    let mut front: Vec<String> = ids
                        .iter()
                        .filter(|id| picked.contains(*id))
                        .cloned()
                        .collect();
                    front.extend(ids.iter().filter(|id| !picked.contains(*id)).cloned());
                    order = front;
                }
                "forward" => {
                    for i in (0..order.len().saturating_sub(1)).rev() {
                        if picked.contains(&order[i]) && !picked.contains(&order[i + 1]) {
                            order.swap(i, i + 1);
                        }
                    }
                }
                _ => {
                    for i in 1..order.len() {
                        if picked.contains(&order[i]) && !picked.contains(&order[i - 1]) {
                            order.swap(i, i - 1);
                        }
                    }
                }
            }
            let z_of: HashMap<&str, &str> = items
                .iter()
                .map(|(z, id)| (id.as_str(), z.as_str()))
                .collect();
            // Unpicked items keep their keys; picked ones get keys between
            // their new neighbors.
            let mut prev: Option<String> = None;
            for (i, id) in order.iter().enumerate() {
                if !picked.contains(id) {
                    prev = Some(z_of[id.as_str()].to_owned());
                    continue;
                }
                let next = order[i + 1..]
                    .iter()
                    .find(|n| !picked.contains(*n))
                    .map(|n| z_of[n.as_str()].to_owned());
                let key = crate::order::key_between(prev.as_deref(), next.as_deref())
                    .or_else(|_| crate::order::key_after(prev.as_deref()))
                    .map_err(|e| Error::InvalidArgument(e.to_string()))?;
                new_z.insert(id.clone(), key.clone());
                prev = Some(key);
            }
        }
        let mut before = Vec::new();
        let mut after = Vec::new();
        let mut obj_before = Vec::new();
        let mut obj_after = Vec::new();
        for (id, z) in new_z {
            if let Ok(sid) = StrokeId::parse(&id)
                && let Some(e) = self.entries.get(&sid)
            {
                before.push(e.stroke.clone());
                let mut s = e.stroke.clone();
                s.z = z;
                after.push(s);
            } else if let Some(o) = self.objects.get(&id) {
                obj_before.push(o.json.clone());
                let mut j = o.json.clone();
                j.insert("z".into(), json!(z));
                obj_after.push(j);
            }
        }
        Ok(self.commit_all(before, after, obj_before, obj_after))
    }

    /// Groups the selection; returns the group id (`g-<ULID>`).
    pub fn group(&mut self, sel: &Selection) -> Result<(String, PageChange)> {
        if sel.strokes.len() + sel.objects.len() < 2 {
            return Err(Error::InvalidArgument(
                "a group needs two or more items".into(),
            ));
        }
        let gid = new_group_id();
        let before = self.selected_strokes(sel);
        let after = before
            .iter()
            .map(|s| {
                let mut s = s.clone();
                s.set_field(fields::GROUP, Some(json!(gid)));
                s
            })
            .collect();
        let obj_before = self.selected_objects(sel);
        let obj_after = obj_before
            .iter()
            .map(|o| {
                let mut o = o.clone();
                o.insert("group".into(), json!(gid));
                o
            })
            .collect();
        let change = self.commit_all(before, after, obj_before, obj_after);
        Ok((gid, change))
    }

    /// Dissolves a group. One undo step.
    pub fn ungroup(&mut self, group: &str) -> PageChange {
        let before: Vec<Stroke> = self
            .entries
            .values()
            .filter(|e| e.stroke.group() == Some(group))
            .map(|e| e.stroke.clone())
            .collect();
        let after = before
            .iter()
            .map(|s| {
                let mut s = s.clone();
                s.set_field(fields::GROUP, None);
                s
            })
            .collect();
        let obj_before: Vec<ObjectJson> = self
            .objects
            .values()
            .filter(|o| obj::group_of(&o.json) == Some(group))
            .map(|o| o.json.clone())
            .collect();
        let obj_after = obj_before
            .iter()
            .map(|o| {
                let mut o = o.clone();
                o.remove("group");
                o
            })
            .collect();
        self.commit_all(before, after, obj_before, obj_after)
    }

    /// Locks or unlocks objects (PAG-20). Strokes cannot be locked; lock
    /// their layer instead. One undo step.
    pub fn set_objects_locked(&mut self, ids: &[String], locked: bool) -> PageChange {
        let obj_before: Vec<ObjectJson> = ids
            .iter()
            .filter_map(|id| self.objects.get(id))
            .filter(|o| obj::is_locked(&o.json) != locked)
            .map(|o| o.json.clone())
            .collect();
        let obj_after = obj_before
            .iter()
            .map(|o| {
                let mut o = o.clone();
                if locked {
                    o.insert("locked".into(), Value::Bool(true));
                } else {
                    o.remove("locked");
                }
                o
            })
            .collect();
        self.commit_all(Vec::new(), Vec::new(), obj_before, obj_after)
    }

    /// The locked objects of the page ("Locked objects" in the page menu).
    pub fn locked_objects(&self) -> Vec<String> {
        let mut ids: Vec<String> = self
            .objects
            .iter()
            .filter(|(_, o)| obj::is_locked(&o.json))
            .map(|(id, _)| id.clone())
            .collect();
        ids.sort();
        ids
    }

    /// Recolors or changes the width of strokes, and the color of shapes,
    /// connectors, text and fills within lines. One undo step.
    pub fn set_style(
        &mut self,
        sel: &Selection,
        color: Option<&str>,
        width: Option<f64>,
    ) -> Result<PageChange> {
        let color = color
            .map(Color::parse)
            .transpose()
            .map_err(Error::InvalidArgument)?;
        if let Some(w) = width
            && !(w.is_finite() && w > 0.0)
        {
            return Err(Error::InvalidArgument("width must be positive".into()));
        }
        let before = self.selected_strokes(sel);
        let after = before
            .iter()
            .map(|s| {
                let mut s = s.clone();
                if let Some(c) = &color {
                    s.style.color = c.clone();
                    s.style.color_p3 = None;
                }
                if let Some(w) = width {
                    s.style.width = w;
                }
                s
            })
            .collect();
        let obj_before = self.selected_objects(sel);
        let obj_after = obj_before
            .iter()
            .map(|o| {
                let mut o = o.clone();
                let kind = ObjectKind::of(&o);
                if matches!(
                    kind,
                    ObjectKind::Text | ObjectKind::Connector | ObjectKind::Table
                ) {
                    let style = o.entry("style").or_insert_with(|| json!({}));
                    if let Some(st) = style.as_object_mut() {
                        if let Some(c) = &color {
                            st.insert("color".into(), json!(c.as_str()));
                        }
                        if let Some(w) = width
                            && kind == ObjectKind::Connector
                        {
                            st.insert("width".into(), obj::num(w));
                        }
                    }
                } else if kind == ObjectKind::Fill
                    && let Some(c) = &color
                {
                    // Highlighter T6: a fill is recolored like a stroke. It
                    // keeps its own opacity, so only #RRGGBB changes.
                    o.insert("color".into(), json!(&c.as_str()[..7]));
                }
                o
            })
            .collect();
        Ok(self.commit_all(before, after, obj_before, obj_after))
    }

    /// Moves the selection to another layer, on top of what is there. One
    /// undo step.
    pub fn move_to_layer(&mut self, sel: &Selection, layer: &LayerId) -> Result<PageChange> {
        let state = self.layer_state(layer);
        if state.deleted {
            return Err(Error::InvalidArgument("the layer is deleted".into()));
        }
        let before = self.selected_strokes(sel);
        let obj_before = self.selected_objects(sel);
        let mut z = self.top_z(layer)?;
        let mut after = Vec::new();
        for s in &before {
            let mut s = s.clone();
            s.layer = layer.clone();
            s.z = z.clone();
            z = crate::order::key_after(Some(&z))
                .map_err(|e| Error::InvalidArgument(e.to_string()))?;
            after.push(s);
        }
        let mut obj_after = Vec::new();
        for o in &obj_before {
            let mut o = o.clone();
            o.insert("layer".into(), json!(layer.as_str()));
            o.insert("z".into(), json!(z));
            z = crate::order::key_after(Some(&z))
                .map_err(|e| Error::InvalidArgument(e.to_string()))?;
            obj_after.push(o);
        }
        Ok(self.commit_all(before, after, obj_before, obj_after))
    }

    /// The box around a selection's outlines and objects.
    pub fn selection_bounds(&self, sel: &Selection) -> Option<[f64; 4]> {
        let mut b: Option<[f64; 4]> = None;
        let mut add = |x: [f64; 4]| {
            b = Some(match b {
                None => x,
                Some(c) => [
                    c[0].min(x[0]),
                    c[1].min(x[1]),
                    c[2].max(x[2]),
                    c[3].max(x[3]),
                ],
            });
        };
        for id in &sel.strokes {
            if let Some(e) = self.entries.get(id) {
                add(e.view.bbox);
            }
        }
        for id in &sel.objects {
            if let Some(o) = self.objects.get(id) {
                add(super::view_bbox(&o.view));
            }
        }
        b
    }
}

/// The computed centerline of a connector view's JSON.
pub(crate) fn route_points(json: &str) -> Vec<P> {
    let Ok(Value::Object(m)) = serde_json::from_str::<Value>(json) else {
        return Vec::new();
    };
    m.get("line")
        .and_then(Value::as_array)
        .map(|a| {
            a.chunks_exact(2)
                .filter_map(|c| Some((c[0].as_f64()?, c[1].as_f64()?)))
                .collect()
        })
        .unwrap_or_default()
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::edit::tests::{editor, horizontal, pen};

    #[test]
    fn rectangle_select_groups_and_locks() {
        let (_dir, mut ed) = editor();
        let a = ed.add_stroke(pen(), horizontal(10.0)).unwrap();
        let b = ed.add_stroke(pen(), horizontal(200.0)).unwrap();
        let img = ed
            .add_object(r#"{"type":"image","x":20,"y":30,"w":40,"h":20,"src":"assets/x.png"}"#)
            .unwrap();
        let sel = ed.select_rect([-5.0, 0.0, 120.0, 60.0], true, SelectKinds::default());
        assert_eq!(sel.strokes, vec![a.id.clone()]);
        assert_eq!(sel.objects, vec![img.id.clone()]);
        let no_images = SelectKinds {
            images: false,
            ..SelectKinds::default()
        };
        assert!(
            ed.select_rect([-5.0, 0.0, 120.0, 60.0], true, no_images)
                .objects
                .is_empty()
        );

        // Group a and b: selecting a selects both.
        let both = Selection {
            strokes: vec![a.id.clone(), b.id.clone()],
            ..Selection::default()
        };
        let (gid, _) = ed.group(&both).unwrap();
        assert!(gid.starts_with("g-"));
        let sel = ed.select_rect([-5.0, 0.0, 120.0, 20.0], true, no_images);
        assert_eq!(sel.strokes.len(), 2);
        ed.ungroup(&gid);
        assert_eq!(
            ed.select_rect([-5.0, 0.0, 120.0, 20.0], true, no_images)
                .strokes
                .len(),
            1
        );

        // Locked objects are skipped and counted.
        ed.set_objects_locked(std::slice::from_ref(&img.id), true);
        let sel = ed.select_rect([-5.0, 0.0, 120.0, 60.0], true, SelectKinds::default());
        assert!(sel.objects.is_empty());
        assert_eq!(sel.locked_skipped, 1);
        assert_eq!(ed.locked_objects(), vec![img.id.clone()]);
        let tap = ed.hit(30.0, 40.0, 1.0);
        assert!(tap.objects.is_empty());
        assert_eq!(tap.locked_skipped, 1);
    }

    /// lasso T2: a tap selects the stroke under it whatever its kind, a highlighter stroke too.
    #[test]
    fn a_tap_selects_a_highlighter_stroke() {
        let (_dir, mut ed) = editor();
        let hl = ed
            .add_stroke(
                crate::ink::StrokeStyle::for_pen(
                    crate::ink::Tool::Highlighter,
                    Color::rgba(255, 225, 77, 255),
                    14.0,
                ),
                horizontal(10.0),
            )
            .unwrap();
        assert_eq!(ed.hit(50.0, 10.0, 2.0).strokes, vec![hl.id.clone()]);
        // Ink drawn over it later is what a tap there takes, as with any two strokes.
        let ink = ed.add_stroke(pen(), horizontal(10.0)).unwrap();
        assert_eq!(ed.hit(50.0, 10.0, 2.0).strokes, vec![ink.id.clone()]);
    }

    #[test]
    fn reorder_shares_z_with_objects() {
        let (_dir, mut ed) = editor();
        let a = ed.add_stroke(pen(), horizontal(10.0)).unwrap();
        let o = ed
            .add_object(r#"{"type":"text","x":0,"y":0,"w":50,"md":"hi"}"#)
            .unwrap();
        let b = ed.add_stroke(pen(), horizontal(10.0)).unwrap();
        assert!(a.z < o.z && o.z < b.z);
        let sel = Selection {
            strokes: vec![a.id.clone()],
            ..Selection::default()
        };
        ed.reorder(&sel, "front").unwrap();
        let za = ed.stroke(&a.id).unwrap().z.clone();
        assert!(za > b.z);
        ed.reorder(&sel, "backward").unwrap();
        let za = ed.stroke(&a.id).unwrap().z.clone();
        assert!(za > o.z && za < b.z, "{za} {} {}", o.z, b.z);
        let osel = Selection {
            objects: vec![o.id.clone()],
            ..Selection::default()
        };
        ed.reorder(&osel, "back").unwrap();
        assert!(ed.objects()[0].z < ed.stroke(&a.id).unwrap().z);
        // A tap finds the topmost item.
        assert_eq!(ed.hit(50.0, 10.0, 2.0).strokes, vec![b.id.clone()]);
    }

    #[test]
    fn move_to_layer_and_style() {
        let (_dir, mut ed) = editor();
        let a = ed.add_stroke(pen(), horizontal(10.0)).unwrap();
        let sel = Selection {
            strokes: vec![a.id.clone()],
            ..Selection::default()
        };
        let answers = LayerId::parse("l-answers").unwrap();
        ed.move_to_layer(&sel, &answers).unwrap();
        assert_eq!(ed.stroke(&a.id).unwrap().layer, answers);
        ed.set_style(&sel, Some("#FF0000"), Some(3.0)).unwrap();
        let s = ed.stroke(&a.id).unwrap();
        assert_eq!(s.style.color.as_str(), "#FF0000FF");
        assert_eq!(s.style.width, 3.0);
        assert!(ed.set_style(&sel, Some("red"), None).is_err());
    }

    #[test]
    fn a_loop_around_half_a_word_takes_what_is_mostly_inside() {
        // Lasso T1: a stroke is selected when at least 60 % of its points
        // are inside the loop.
        let (_dir, mut ed) = editor();
        let letter = |x0: f64| -> Vec<crate::ink::InkPoint> {
            (0..=10)
                .map(|i| crate::ink::InkPoint::new(x0 + f64::from(i), 10.0, i as u32 * 8))
                .collect()
        };
        let letters: Vec<StrokeId> = [0.0, 15.0, 30.0, 45.0, 60.0]
            .iter()
            .map(|&x| ed.add_stroke(pen(), letter(x)).unwrap().id)
            .collect();
        let around = |right: f64| vec![(-5.0, 0.0), (right, 0.0), (right, 20.0), (-5.0, 20.0)];
        // To x = 36.5: 7 of the third letter's 11 points (64 %) are inside.
        assert_eq!(ed.select_lasso(&around(36.5)), letters[..3].to_vec());
        // To x = 35.5: 6 of 11 (55 %) is not enough.
        assert_eq!(ed.select_lasso(&around(35.5)), letters[..2].to_vec());
    }
}
