// SPDX-License-Identifier: GPL-3.0-or-later

//! Object edits on a page: adding objects, merge patches, typed text in
//! text boxes and table cells, table structure, connectors (PAG-14 to
//! PAG-21) and checkboxes (LRN-01 step 10).

use std::collections::HashSet;

use serde_json::{Value, json};

use crate::error::{Error, Result};
use crate::ids::StrokeId;
use crate::ink::geometry::{self, Transform};
use crate::ink::{Stroke, fields};
use crate::objects::{self as obj, CanvasObject, ObjectJson, ObjectKind, table, text};

use super::{PageChange, PageEditor, Selection};

type P = (f64, f64);

/// One end of a new connector: attached to an object or shape stroke at
/// an anchor, or loose at a point.
#[derive(Clone, Debug, PartialEq)]
pub struct ConnectorEnd {
    pub object_id: Option<String>,
    /// `top`, `right`, `bottom`, `left`, a corner (`topLeft`, ...) or
    /// `center`. Empty picks the anchor nearest to `x`, `y`.
    pub anchor: String,
    pub x: f64,
    pub y: f64,
}

/// Consecutive edits of the same text within this time are one undo step.
const TYPING_STEP_MS: i64 = 1500;

fn parse_object(json: &str) -> Result<ObjectJson> {
    match serde_json::from_str::<Value>(json) {
        Ok(Value::Object(m)) => Ok(m),
        Ok(_) => Err(Error::InvalidArgument(
            "an object must be a JSON object".into(),
        )),
        Err(e) => Err(Error::InvalidArgument(format!("invalid object JSON: {e}"))),
    }
}

fn invert(m: &Transform) -> Option<Transform> {
    let det = m[0] * m[3] - m[1] * m[2];
    if det.abs() < 1e-12 {
        return None;
    }
    let (a, b, c, d) = (m[3] / det, -m[1] / det, -m[2] / det, m[0] / det);
    Some([a, b, c, d, -(a * m[4] + c * m[5]), -(b * m[4] + d * m[5])])
}

/// The transform of a table cell's top left corner (page coordinates).
fn cell_frame(t: &ObjectJson, key: &str) -> Option<Transform> {
    if ObjectKind::of(t) == ObjectKind::Sticky {
        // A note's ink follows the open note, also while it is folded.
        return Some(obj::sticky::open_frame(t));
    }
    let (r, c) = table::split_key(key)?;
    let (x, y, _, _) = table::cell_local_rect(t, r, c)?;
    let m = table::local_to_page(t);
    Some(geometry::compose(&m, &[1.0, 0.0, 0.0, 1.0, x, y]))
}

impl PageEditor {
    pub(crate) fn object_view(&self, id: &str) -> Option<CanvasObject> {
        self.objects.get(id).map(|o| o.view.clone())
    }

    fn new_object(&self, mut o: ObjectJson) -> Result<ObjectJson> {
        obj::normalize_new(&mut o);
        if let Some(id) = obj::id_of(&o)
            && self.objects.contains_key(id)
        {
            o.insert(
                "id".into(),
                json!(crate::ids::ObjectId::generate().to_string()),
            );
        }
        let layer = match o.get("layer").and_then(Value::as_str) {
            Some(l) => {
                crate::ids::LayerId::parse(l).unwrap_or_else(|_| self.active_layer().clone())
            }
            None => self.active_layer().clone(),
        };
        o.insert("layer".into(), json!(layer.as_str()));
        o.insert("z".into(), json!(self.top_z(&layer)?));
        Ok(o)
    }

    /// Adds an object (PAG-14 to PAG-21) on top of the active layer. The
    /// core fills in `id`, `layer`, `z` and the type's defaults. One undo
    /// step.
    pub fn add_object(&mut self, json: &str) -> Result<CanvasObject> {
        self.check_unlocked()?;
        self.check_active_layer()?;
        let mut o = self.new_object(parse_object(json)?)?;
        self.stamp_object(&mut o);
        let id = obj::id_of(&o).unwrap_or_default().to_owned();
        self.commit_all(Vec::new(), Vec::new(), Vec::new(), vec![o]);
        self.object_view(&id)
            .ok_or_else(|| Error::NotFound(format!("object {id}")))
    }

    /// Strokes anchored to a table, moved to follow its cells after it
    /// changed from `old` to `new`. Ink in a cell that is gone is dropped.
    fn follow_table(&self, old: &ObjectJson, new: &ObjectJson) -> (Vec<Stroke>, Vec<Stroke>) {
        let Some(id) = obj::id_of(new) else {
            return (Vec::new(), Vec::new());
        };
        let tables: HashSet<String> = [id.to_owned()].into_iter().collect();
        let mut before = Vec::new();
        let mut after = Vec::new();
        for s in self.anchored_to(&tables) {
            let Some((_, cell)) = s.anchor() else {
                continue;
            };
            let cell = cell.to_owned();
            match (cell_frame(old, &cell), cell_frame(new, &cell)) {
                (Some(o), Some(n)) => {
                    let Some(inv) = invert(&o) else { continue };
                    let delta = geometry::compose(&n, &inv);
                    if delta
                        .iter()
                        .zip(geometry::IDENTITY.iter())
                        .all(|(a, b)| (a - b).abs() < 1e-9)
                    {
                        continue;
                    }
                    let mut moved = s.clone();
                    let xf = moved.transform.unwrap_or(geometry::IDENTITY);
                    moved.transform = Some(geometry::compose(&delta, &xf));
                    before.push(s);
                    after.push(moved);
                }
                (Some(_), None) => before.push(s),
                _ => {}
            }
        }
        (before, after)
    }

    /// Changes an object with an RFC 7386 merge patch. A locked object only
    /// takes `locked`; an object of an unknown type can only be moved.
    /// Ink anchored to a table follows it. One undo step.
    pub fn update_object(&mut self, id: &str, patch: &str) -> Result<PageChange> {
        self.check_unlocked()?;
        let current = self
            .objects
            .get(id)
            .map(|o| o.json.clone())
            .ok_or_else(|| Error::NotFound(format!("object {id}")))?;
        let patch: Value = serde_json::from_str(patch)
            .map_err(|e| Error::InvalidArgument(format!("invalid patch: {e}")))?;
        let keys: Vec<String> = patch
            .as_object()
            .map(|m| m.keys().cloned().collect())
            .unwrap_or_default();
        if obj::is_locked(&current) && keys.iter().any(|k| k != "locked") {
            return Err(Error::InvalidArgument("the object is locked".into()));
        }
        if ObjectKind::of(&current) == ObjectKind::Unknown
            && keys
                .iter()
                .any(|k| !matches!(k.as_str(), "x" | "y" | "locked" | "layer" | "z"))
        {
            return Err(Error::InvalidArgument(
                "an object of an unknown type can only be moved".into(),
            ));
        }
        if keys.iter().any(|k| k == "id" || k == "type") {
            return Err(Error::InvalidArgument("id and type cannot change".into()));
        }
        let mut value = Value::Object(current.clone());
        obj::merge_patch(&mut value, &patch);
        let Value::Object(new) = value else {
            return Err(Error::InvalidArgument("a patch must keep an object".into()));
        };
        let (sb, sa) = if matches!(ObjectKind::of(&new), ObjectKind::Table | ObjectKind::Sticky) {
            self.follow_table(&current, &new)
        } else {
            (Vec::new(), Vec::new())
        };
        Ok(self.commit_all(sb, sa, vec![current], vec![new]))
    }

    /// The text of a text box, a connector label (`cell` None) or a table
    /// cell (`cell` `row:col`).
    pub fn object_text(&self, id: &str, cell: Option<&str>) -> Result<String> {
        let o = self
            .objects
            .get(id)
            .ok_or_else(|| Error::NotFound(format!("object {id}")))?;
        Ok(text::text_of(&o.json, cell))
    }

    /// Replaces `len` UTF-16 units at `start` with `text`. Typing on two
    /// devices merges per character. Edits of the same text within 1.5 s
    /// are one undo step.
    pub fn edit_object_text(
        &mut self,
        id: &str,
        cell: Option<&str>,
        start: u32,
        len: u32,
        new_text: &str,
    ) -> Result<PageChange> {
        self.check_unlocked()?;
        let current = self
            .objects
            .get(id)
            .map(|o| o.json.clone())
            .ok_or_else(|| Error::NotFound(format!("object {id}")))?;
        if obj::is_locked(&current) {
            return Err(Error::InvalidArgument("the object is locked".into()));
        }
        if let Some(key) = cell
            && !table::has_cell(&current, key)
        {
            return Err(Error::NotFound(format!("cell {key} in {id}")));
        }
        let old = text::text_of(&current, cell);
        let updated = text::splice_utf16(&old, start, len, new_text);
        let mut new = current.clone();
        text::set_text_of(&mut new, cell, &updated);
        // Write the splice itself, so concurrent typing merges per
        // character, then record the step.
        let kind = ObjectKind::of(&current);
        // A note's text is nested in its children: the whole object is
        // written, as for a connector label.
        if kind != ObjectKind::Connector && kind != ObjectKind::Sticky {
            self.page()
                .splice_object_text(&current, cell, start, len, new_text);
        }
        // A note grows with its text; turned, it turns about its center, so
        // its frame moves and its ink follows (PAG-26). A table's cells keep
        // their place, so this is empty for a table.
        let (ink_before, ink_after) = if kind == ObjectKind::Sticky {
            self.follow_table(&current, &new)
        } else {
            (Vec::new(), Vec::new())
        };
        let now = crate::util::now_ms();
        let merge = ink_before.is_empty()
            && self.undo.last().is_some_and(|s| {
                s.before.is_empty()
                    && s.after.is_empty()
                    && s.obj_after.len() == 1
                    && obj::id_of(&s.obj_after[0]) == Some(id)
                    && s.obj_after[0].get("_typing").is_none()
            })
            && self.last_typing.as_ref().is_some_and(|(tid, tcell, at)| {
                tid == id && tcell.as_deref() == cell && now - at < TYPING_STEP_MS
            });
        let change = if merge {
            // Extend the last step; the document already holds the text.
            let mut step = self.undo.pop().expect("checked above");
            let change = self.apply(
                &[],
                &[],
                std::slice::from_ref(&current),
                std::slice::from_ref(&new),
            );
            step.obj_after = vec![new];
            self.undo.push(step);
            self.redo.clear();
            change
        } else {
            self.commit_all(ink_before, ink_after, vec![current], vec![new])
        };
        self.last_typing = Some((id.to_owned(), cell.map(str::to_owned), now));
        Ok(change)
    }

    /// Changes a table's rows or columns (`insertRow`, `insertCol`,
    /// `deleteRow`, `deleteCol`, `moveRow`, `moveCol`). Ink in deleted
    /// cells is deleted with them; ink in other cells follows. One undo
    /// step.
    pub fn table_edit(&mut self, id: &str, op: &str, index: u32, to: u32) -> Result<PageChange> {
        self.check_unlocked()?;
        let current = self
            .objects
            .get(id)
            .map(|o| o.json.clone())
            .ok_or_else(|| Error::NotFound(format!("object {id}")))?;
        if ObjectKind::of(&current) != ObjectKind::Table {
            return Err(Error::InvalidArgument(format!("{id} is not a table")));
        }
        if obj::is_locked(&current) {
            return Err(Error::InvalidArgument("the table is locked".into()));
        }
        let mut new = current.clone();
        table::edit(&mut new, op, index as usize, to as usize).map_err(Error::InvalidArgument)?;
        let (sb, sa) = self.follow_table(&current, &new);
        Ok(self.commit_all(sb, sa, vec![current], vec![new]))
    }

    fn table_json(&self, id: &str) -> Result<&ObjectJson> {
        let o = self
            .objects
            .get(id)
            .ok_or_else(|| Error::NotFound(format!("object {id}")))?;
        if ObjectKind::of(&o.json) != ObjectKind::Table {
            return Err(Error::InvalidArgument(format!("{id} is not a table")));
        }
        Ok(&o.json)
    }

    /// The table as a Markdown table ("Copy as text").
    pub fn table_markdown(&self, id: &str) -> Result<String> {
        Ok(table::markdown(self.table_json(id)?))
    }

    /// The table as tab-separated values.
    pub fn table_tsv(&self, id: &str) -> Result<String> {
        Ok(table::tsv(self.table_json(id)?))
    }

    /// The table cell under a point, as `row:col`, for anchoring ink.
    pub(crate) fn table_cell_at(&self, p: P) -> Option<(String, String)> {
        self.objects_near([p.0, p.1, p.0, p.1], 0.0)
            .into_iter()
            .rev()
            .filter(|o| o.view.kind == ObjectKind::Table)
            .find_map(|o| {
                let (r, c) = table::cell_at(&o.json, p)?;
                Some((o.view.id.clone(), table::cell_key(&r, &c)))
            })
    }

    /// Adds a connector between two ends (PAG-21). An end with an object
    /// and no anchor attaches to the anchor nearest to its point. One undo
    /// step.
    pub fn connect(
        &mut self,
        from: &ConnectorEnd,
        to: &ConnectorEnd,
        route: &str,
        heads: &str,
    ) -> Result<CanvasObject> {
        self.check_unlocked()?;
        self.check_active_layer()?;
        if !matches!(route, "straight" | "elbow" | "curved") {
            return Err(Error::InvalidArgument(format!("unknown route {route:?}")));
        }
        if !matches!(heads, "none" | "start" | "end" | "both") {
            return Err(Error::InvalidArgument(format!("unknown heads {heads:?}")));
        }
        let end = |e: &ConnectorEnd| -> Value {
            if let Some(target) = &e.object_id {
                let anchors = self.anchors_of(target);
                if !anchors.is_empty() {
                    let name = if anchors.iter().any(|(n, _)| n == &e.anchor) {
                        e.anchor.clone()
                    } else {
                        anchors
                            .iter()
                            .min_by(|a, b| {
                                let da = (a.1.0 - e.x).hypot(a.1.1 - e.y);
                                let db = (b.1.0 - e.x).hypot(b.1.1 - e.y);
                                da.total_cmp(&db)
                            })
                            .map(|(n, _)| n.clone())
                            .unwrap_or_else(|| "center".into())
                    };
                    // The point is where the end stays if the item goes.
                    let at = anchors
                        .iter()
                        .find(|(n, _)| n == &name)
                        .map_or((e.x, e.y), |(_, p)| *p);
                    return json!({
                        "object": target,
                        "anchor": name,
                        "point": [obj::num(at.0), obj::num(at.1)],
                    });
                }
            }
            json!({ "point": [obj::num(e.x), obj::num(e.y)] })
        };
        let o = json!({
            "type": "connector",
            "from": end(from),
            "to": end(to),
            "route": route,
            "radius": 6,
            "heads": heads,
            "waypoints": [],
            "style": { "color": "#1A1A1AFF", "width": 1.42 }
        });
        let Value::Object(o) = o else { unreachable!() };
        let o = self.new_object(o)?;
        let id = obj::id_of(&o).unwrap_or_default().to_owned();
        self.commit_all(Vec::new(), Vec::new(), Vec::new(), vec![o]);
        self.object_view(&id)
            .ok_or_else(|| Error::NotFound(format!("object {id}")))
    }

    /// A Mermaid `flowchart` of the selected shapes, text boxes and
    /// connectors ("Copy as Mermaid", PAG-21).
    pub fn mermaid(&self, sel: &Selection) -> String {
        let mut nodes = Vec::new();
        for id in &sel.strokes {
            if let Some(e) = self.entries.get(id)
                && let Some(shape) = e.stroke.shape()
            {
                let kind = shape
                    .get("type")
                    .and_then(Value::as_str)
                    .unwrap_or("rectangle");
                let label = self.shape_label(id.as_str(), e.view.bbox);
                nodes.push(crate::diagram::MermaidNode {
                    id: id.to_string(),
                    kind: kind.to_owned(),
                    label,
                    bbox: e.view.bbox,
                });
            }
        }
        let mut edges = Vec::new();
        for id in &sel.objects {
            let Some(o) = self.objects.get(id) else {
                continue;
            };
            match o.view.kind {
                ObjectKind::Connector => edges.push(o.json.clone()),
                ObjectKind::Text if obj::get_str(&o.json, "attachedTo").is_none() => {
                    nodes.push(crate::diagram::MermaidNode {
                        id: id.clone(),
                        kind: "rectangle".into(),
                        label: text::plain(obj::get_str(&o.json, "md").unwrap_or("")),
                        bbox: super::view_bbox(&o.view),
                    });
                }
                ObjectKind::Frame => {}
                _ => {}
            }
        }
        crate::diagram::mermaid(&nodes, &edges)
    }

    /// The text attached to a shape (PEN-19 step 6), or the text box that
    /// sits inside it.
    fn shape_label(&self, id: &str, bbox: [f64; 4]) -> String {
        let attached = self
            .objects
            .values()
            .find(|o| obj::get_str(&o.json, "attachedTo") == Some(id));
        if let Some(o) = attached {
            return text::plain(obj::get_str(&o.json, "md").unwrap_or(""));
        }
        self.objects
            .values()
            .filter(|o| o.view.kind == ObjectKind::Text)
            .find(|o| {
                let c = (
                    o.view.x + o.view.w / 2.0,
                    o.view.y + o.view.h.max(0.0) / 2.0,
                );
                c.0 >= bbox[0] && c.0 <= bbox[2] && c.1 >= bbox[1] && c.1 <= bbox[3]
            })
            .map(|o| text::plain(obj::get_str(&o.json, "md").unwrap_or("")))
            .unwrap_or_default()
    }

    /// Checks or unchecks a checkbox object (a tap). One undo step.
    pub fn toggle_checkbox(&mut self, id: &str) -> Result<PageChange> {
        let o = self
            .objects
            .get(id)
            .map(|o| o.json.clone())
            .ok_or_else(|| Error::NotFound(format!("object {id}")))?;
        if ObjectKind::of(&o) != ObjectKind::Checkbox {
            return Err(Error::InvalidArgument(format!("{id} is not a checkbox")));
        }
        let checked = o.get("checked").and_then(Value::as_bool).unwrap_or(false);
        self.update_object(id, &json!({ "checked": !checked }).to_string())
    }

    /// The anchors of an object or shape stroke, for connector handles.
    pub fn anchors(&self, id: &str) -> Vec<(String, f64, f64)> {
        self.anchors_of(id)
            .into_iter()
            .map(|(n, p)| (n, p.0, p.1))
            .collect()
    }

    /// Stroke ids anchored to a table cell, for tests and the apps.
    pub fn anchored_strokes(&self, table_id: &str) -> Vec<StrokeId> {
        let set: HashSet<String> = [table_id.to_owned()].into_iter().collect();
        let mut ids: Vec<StrokeId> = self.anchored_to(&set).into_iter().map(|s| s.id).collect();
        ids.sort();
        ids
    }

    /// Anchors a new stroke to the table cell under its first point, or to
    /// the open sticky note under it (PAG-26): that ink belongs to the note.
    pub(crate) fn anchor_new_stroke(&self, s: &mut Stroke) {
        let Some(first) = s.points.first() else {
            return;
        };
        let p = (first.x_pt(), first.y_pt());
        if let Some((table, cell)) = self.table_cell_at(p) {
            s.set_field(
                fields::ANCHOR,
                Some(json!({ "object": table, "cell": cell })),
            );
        } else if let Some(note) = self.open_sticky_at(p) {
            s.set_field(fields::ANCHOR, Some(json!({ "object": note, "cell": "" })));
        }
    }

    /// The topmost open sticky note under `p` on an editable layer.
    pub(crate) fn open_sticky_at(&self, p: P) -> Option<String> {
        self.objects_near([p.0, p.1, p.0, p.1], 0.0)
            .into_iter()
            .rev()
            .filter(|o| ObjectKind::of(&o.json) == ObjectKind::Sticky)
            .filter(|o| !obj::sticky::is_folded(&o.json) && !obj::is_locked(&o.json))
            .filter(|o| self.editable_layer_str(&o.view.layer))
            .find(|o| obj::contains(&o.json, p, 0.0))
            .map(|o| o.view.id.clone())
    }

    /// Ungroup on a sticky note (PAG-26, the lasso bar): its text and
    /// pictures become loose objects on the page in the same place, its
    /// ink loose ink. One undo step.
    pub fn ungroup_sticky(&mut self, id: &str) -> Result<PageChange> {
        self.check_unlocked()?;
        let note = self
            .objects
            .get(id)
            .map(|o| o.json.clone())
            .filter(|o| ObjectKind::of(o) == ObjectKind::Sticky)
            .ok_or_else(|| Error::NotFound(format!("sticky note {id}")))?;
        if obj::is_locked(&note) {
            return Err(Error::InvalidArgument("the object is locked".into()));
        }
        let layer = obj::layer_of(&note);
        let mut added = Vec::new();
        for mut child in obj::sticky::ungroup(&note) {
            child.insert("layer".into(), json!(layer));
            let mut o = self.new_object(child)?;
            self.stamp_object(&mut o);
            added.push(o);
        }
        let set: HashSet<String> = [id.to_owned()].into_iter().collect();
        let before = self.anchored_to(&set);
        let after = before
            .iter()
            .map(|s| {
                let mut loose = s.clone();
                loose.set_field(fields::ANCHOR, None);
                loose
            })
            .collect();
        Ok(self.commit_all(before, after, vec![note], added))
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::edit::tests::{editor, pen};
    use crate::ink::InkPoint;

    #[test]
    fn objects_add_patch_text_and_unknown_types() {
        let (_dir, mut ed) = editor();
        let t = ed
            .add_object(r###"{"type":"text","x":72,"y":140,"w":300,"md":"## Cell"}"###)
            .unwrap();
        assert!(t.id.starts_with("o-"));
        assert_eq!(t.h, -1.0);
        ed.edit_object_text(&t.id, None, 7, 0, " division").unwrap();
        ed.edit_object_text(&t.id, None, 0, 3, "").unwrap();
        assert_eq!(ed.object_text(&t.id, None).unwrap(), "Cell division");
        // Both edits were one undo step.
        ed.undo();
        assert_eq!(ed.object_text(&t.id, None).unwrap(), "## Cell");
        ed.redo();
        let change = ed
            .update_object(&t.id, r#"{"x": 100, "style": {"size": 18}}"#)
            .unwrap();
        assert_eq!(change.added_objects[0].x, 100.0);
        assert!(ed.update_object(&t.id, r#"{"type": "image"}"#).is_err());
        ed.update_object(&t.id, r#"{"locked": true}"#).unwrap();
        assert!(ed.update_object(&t.id, r#"{"x": 1}"#).is_err());
        ed.update_object(&t.id, r#"{"locked": null}"#).unwrap();

        let u = ed
            .add_object(r#"{"type":"hologram","x":0,"y":0,"w":10,"h":10,"beam":42}"#)
            .unwrap();
        assert_eq!(u.kind, ObjectKind::Unknown);
        assert!(ed.update_object(&u.id, r#"{"beam": 1}"#).is_err());
        ed.update_object(&u.id, r#"{"x": 5}"#).unwrap();
        ed.save().unwrap();
        let file = std::fs::read_to_string(ed.page().path()).unwrap();
        assert!(file.contains("\"beam\": 42"));
        assert!(file.contains("Cell division"));
    }

    #[test]
    fn table_ink_follows_cells() {
        let (_dir, mut ed) = editor();
        let t = ed
            .add_object(r#"{"type":"table","x":100,"y":100,"rows":2,"cols":2}"#)
            .unwrap();
        // Ink starting in the second cell of the first row.
        let pts: Vec<InkPoint> = (0..10)
            .map(|i| InkPoint::new(210.0 + f64::from(i), 110.0, i as u32))
            .collect();
        let mut s = ed.new_stroke(
            &crate::ids::LayerId::main(),
            ed.top_z(&crate::ids::LayerId::main()).unwrap(),
            pen(),
            pts,
        );
        ed.anchor_new_stroke(&mut s);
        assert!(s.anchor().is_some());
        let sid = s.id.clone();
        ed.commit(Vec::new(), vec![s]);
        assert_eq!(ed.anchored_strokes(&t.id), vec![sid.clone()]);
        // Inserting a first column moves the ink right by one column.
        ed.table_edit(&t.id, "insertCol", 0, 0).unwrap();
        let b = ed.entries[&sid].view.bbox;
        assert!(b[0] > 300.0, "{b:?}");
        // Moving the table moves the ink.
        ed.update_object(&t.id, r#"{"x": 150}"#).unwrap();
        assert!(ed.entries[&sid].view.bbox[0] > 350.0);
        // Deleting the row deletes its ink.
        let change = ed.table_edit(&t.id, "deleteRow", 0, 0).unwrap();
        assert_eq!(change.removed, vec![sid.clone()]);
        ed.undo();
        assert!(ed.stroke(&sid).is_some());
        assert!(
            ed.table_markdown(&t.id)
                .unwrap()
                .starts_with("|  |  |  |\n| --- |")
        );
        let rows = table::row_ids(ed.object(&t.id).unwrap());
        let cols = table::col_ids(ed.object(&t.id).unwrap());
        let key = table::cell_key(&rows[1], &cols[0]);
        ed.edit_object_text(&t.id, Some(&key), 0, 0, "Prophase")
            .unwrap();
        assert_eq!(ed.object_text(&t.id, Some(&key)).unwrap(), "Prophase");
        assert!(ed.table_tsv(&t.id).unwrap().contains("Prophase"));
    }

    #[test]
    fn ink_in_a_cell_keeps_its_place_when_a_column_changes_width() {
        // Table T6: ink in a cell keeps its place in the cell (its offset
        // from the cell's corner) when a column before it or its own
        // column changes width.
        let (_dir, mut ed) = editor();
        let t = ed
            .add_object(r#"{"type":"table","x":100,"y":100,"rows":2,"cols":3}"#)
            .unwrap();
        let obj = ed.object(&t.id).unwrap().clone();
        let (rows, cols) = (table::row_ids(&obj), table::col_ids(&obj));
        let corner = |ed: &PageEditor| {
            let o = ed.object(&t.id).unwrap();
            let (x, y, _, _) = table::cell_local_rect(o, &rows[1], &cols[1]).unwrap();
            let [a, b, c, d, e, f] = table::local_to_page(o);
            (a * x + c * y + e, b * x + d * y + f)
        };
        let (cx, cy) = corner(&ed);
        let pts: Vec<InkPoint> = (0..10)
            .map(|i| InkPoint::new(cx + 12.0 + f64::from(i), cy + 8.0, i as u32))
            .collect();
        let main = crate::ids::LayerId::main();
        let mut s = ed.new_stroke(&main, ed.top_z(&main).unwrap(), pen(), pts);
        ed.anchor_new_stroke(&mut s);
        assert_eq!(
            s.anchor().map(|(_, cell)| cell.to_owned()),
            Some(table::cell_key(&rows[1], &cols[1]))
        );
        let sid = s.id.clone();
        ed.commit(Vec::new(), vec![s]);
        let offset = |ed: &PageEditor| {
            let (x, y) = corner(ed);
            let b = ed.entries[&sid].view.bbox;
            (b[0] - x, b[1] - y)
        };
        let start = offset(&ed);
        // The view's box includes half the pen width.
        assert!(
            (start.0 - 12.0).abs() < 1.0 && (start.1 - 8.0).abs() < 1.0,
            "{start:?}"
        );
        let widths = |w: [f64; 3]| {
            let cols: Vec<serde_json::Value> = cols
                .iter()
                .zip(w)
                .map(|(id, w)| serde_json::json!({ "id": id, "w": w }))
                .collect();
            serde_json::json!({ "cols": cols }).to_string()
        };
        for w in [
            [180.0, 100.0, 100.0],
            [180.0, 260.0, 100.0],
            [60.0, 260.0, 40.0],
        ] {
            ed.update_object(&t.id, &widths(w)).unwrap();
            let now = offset(&ed);
            assert!(
                (now.0 - start.0).abs() < 0.05 && (now.1 - start.1).abs() < 0.05,
                "{w:?}: {now:?}"
            );
        }
        // One undo puts the column and the ink back.
        ed.undo();
        let back = offset(&ed);
        assert!((back.0 - start.0).abs() < 0.05, "{back:?}");
    }

    #[test]
    fn a_formula_keeps_the_strokes_it_was_read_from() {
        // Formula T6: "Insert as formula" leaves the handwriting on the page
        // and keeps its ids in `fromStrokes`, also in the saved page, so the
        // formula can go back to ink: removing it leaves the strokes as
        // they were.
        let (_dir, mut ed) = editor();
        let a = ed
            .add_stroke(pen(), crate::edit::tests::horizontal(10.0))
            .unwrap();
        let b = ed
            .add_stroke(pen(), crate::edit::tests::horizontal(30.0))
            .unwrap();
        let ids = vec![a.id.to_string(), b.id.to_string()];
        let json = crate::math::math_object_json("x^2+1", 0.0, 60.0, &ids);
        let f = ed.add_object(&json).unwrap();
        let o = ed.object(&f.id).unwrap();
        assert_eq!(o["fromStrokes"], serde_json::json!(ids));
        assert_eq!(o["latex"], "x^2+1");
        ed.save().unwrap();
        let saved = std::fs::read_to_string(ed.page().path()).unwrap();
        assert!(saved.contains("fromStrokes") && ids.iter().all(|id| saved.contains(id.as_str())));
        let ink_before: Vec<_> = [&a.id, &b.id]
            .map(|id| ed.stroke(id).unwrap().clone())
            .into();
        ed.delete_items(&Selection {
            objects: vec![f.id.clone()],
            ..Selection::default()
        });
        assert!(ed.objects().is_empty());
        let ink_after: Vec<_> = [&a.id, &b.id]
            .map(|id| ed.stroke(id).unwrap().clone())
            .into();
        assert_eq!(ink_after, ink_before);
    }

    #[test]
    fn each_paragraph_of_a_text_box_takes_its_own_direction() {
        // Text T6: in the page's picture (SVG preview and export) each
        // paragraph takes its direction from its first strong character,
        // as in the PDF export; digits follow the paragraph before; a box
        // set to one direction keeps it for every paragraph.
        let (_dir, mut ed) = editor();
        ed.add_object(
            r#"{"type":"text","x":100,"y":100,"w":300,"md":"مرحبا بالعالم\nHallo wereld\n123\nسلام عليكم"}"#,
        )
        .unwrap();
        let svg = ed.svg();
        // The box starts right to left: anchored at its right edge.
        assert!(svg.contains("<text x=\"396\""), "{svg}");
        assert!(svg.contains("direction=\"rtl\">"));
        assert!(
            svg.contains("<tspan x=\"396\" dy=\"0\">مرحبا بالعالم</tspan>"),
            "{svg}"
        );
        assert!(
            svg.contains("text-anchor=\"start\" direction=\"ltr\">Hallo wereld</tspan>"),
            "{svg}"
        );
        assert!(
            svg.contains("text-anchor=\"start\" direction=\"ltr\">123</tspan>"),
            "{svg}"
        );
        assert!(svg.contains("dy=\"18.2\">سلام عليكم</tspan>"), "{svg}");

        let (_dir2, mut fixed) = editor();
        fixed
            .add_object(
                r#"{"type":"text","x":100,"y":100,"w":300,"md":"مرحبا\nHallo","style":{"dir":"rtl"}}"#,
            )
            .unwrap();
        let svg = fixed.svg();
        assert!(!svg.contains("direction=\"ltr\""), "{svg}");
        assert!(svg.contains(">Hallo</tspan>"));
    }

    #[test]
    fn connectors_follow_their_shapes() {
        let (_dir, mut ed) = editor();
        let a = ed
            .add_object(r#"{"type":"text","x":0,"y":0,"w":100,"h":40,"md":"Start"}"#)
            .unwrap();
        let b = ed
            .add_object(r#"{"type":"text","x":300,"y":0,"w":100,"h":40,"md":"End"}"#)
            .unwrap();
        let c = ed
            .connect(
                &ConnectorEnd {
                    object_id: Some(a.id.clone()),
                    anchor: String::new(),
                    x: 100.0,
                    y: 20.0,
                },
                &ConnectorEnd {
                    object_id: Some(b.id.clone()),
                    anchor: "left".into(),
                    x: 0.0,
                    y: 0.0,
                },
                "elbow",
                "end",
            )
            .unwrap();
        assert!(!c.path.is_empty());
        assert!((c.x - 100.0).abs() < 3.0);
        let change = ed.update_object(&b.id, r#"{"y": 200}"#).unwrap();
        let moved = change.added_objects.iter().find(|o| o.id == c.id).unwrap();
        assert!(moved.y + moved.h > 210.0);
        assert!(change.removed_objects.contains(&c.id));
        let sel = Selection {
            objects: vec![a.id.clone(), b.id.clone(), c.id.clone()],
            ..Selection::default()
        };
        let m = ed.mermaid(&sel);
        assert!(m.starts_with("flowchart"));
        assert!(m.contains("Start") && m.contains("End") && m.contains("-->"));
        // A deleted end leaves the line where it was.
        let del = Selection {
            objects: vec![b.id.clone()],
            ..Selection::default()
        };
        ed.delete_items(&del);
        assert!(
            ed.objects()
                .iter()
                .any(|o| o.id == c.id && !o.path.is_empty())
        );
    }

    // PAG-26: sticky notes.

    fn note_ink(ed: &mut PageEditor, x: f64, y: f64) -> StrokeId {
        let pts: Vec<InkPoint> = (0..10)
            .map(|i| InkPoint::new(x + f64::from(i) * 3.0, y, i as u32))
            .collect();
        let main = crate::ids::LayerId::main();
        let mut s = ed.new_stroke(&main, ed.top_z(&main).unwrap(), pen(), pts);
        ed.anchor_new_stroke(&mut s);
        let sid = s.id.clone();
        ed.commit(Vec::new(), vec![s]);
        sid
    }

    #[test]
    fn a_sticky_note_is_added_with_its_defaults() {
        let (_dir, mut ed) = editor();
        let n = ed
            .add_object(r#"{"type":"sticky","x":100,"y":100}"#)
            .unwrap();
        assert_eq!(n.kind, ObjectKind::Sticky);
        assert!((n.w - obj::sticky::SIDE).abs() < 0.01 && (n.h - obj::sticky::SIDE).abs() < 0.01);
        let o = ed.object(&n.id).unwrap();
        assert_eq!(obj::sticky::color(o), obj::sticky::DEFAULT_COLOR);
        assert!(!obj::sticky::is_folded(o));
        let folded = ed
            .add_object(r##"{"type":"sticky","x":400,"y":100,"color":"#CFE6FFFF","folded":true}"##)
            .unwrap();
        assert!(
            (folded.w - obj::sticky::FOLDED).abs() < 0.01,
            "starts folded"
        );
    }

    #[test]
    fn typing_in_a_note_edits_its_text() {
        let (_dir, mut ed) = editor();
        let n = ed
            .add_object(r#"{"type":"sticky","x":100,"y":100}"#)
            .unwrap();
        ed.edit_object_text(&n.id, None, 0, 0, "Ask Dr. Lewis:")
            .unwrap();
        ed.edit_object_text(&n.id, None, 14, 0, "\ndoes air drag change T?")
            .unwrap();
        assert_eq!(
            ed.object_text(&n.id, None).unwrap(),
            "Ask Dr. Lewis:\ndoes air drag change T?"
        );
        assert_eq!(
            obj::sticky::first_line(ed.object(&n.id).unwrap()),
            "Ask Dr. Lewis:"
        );
        // Both edits were one undo step.
        ed.undo();
        assert_eq!(ed.object_text(&n.id, None).unwrap(), "");
        // A long text grows the note.
        ed.edit_object_text(&n.id, None, 0, 0, &"line\n".repeat(14))
            .unwrap();
        let grown = ed.object_view(&n.id).unwrap();
        assert!(grown.h > obj::sticky::SIDE + 1.0, "{}", grown.h);
    }

    #[test]
    fn ink_written_on_an_open_note_belongs_to_it() {
        let (_dir, mut ed) = editor();
        let n = ed
            .add_object(r#"{"type":"sticky","x":100,"y":100}"#)
            .unwrap();
        let on = note_ink(&mut ed, 120.0, 150.0);
        let off = note_ink(&mut ed, 400.0, 600.0);
        assert_eq!(ed.anchored_strokes(&n.id), vec![on]);
        assert!(ed.stroke(&off).unwrap().anchor().is_none());
        // Ink on a folded note is page ink.
        ed.update_object(&n.id, r#"{"folded": true}"#).unwrap();
        let later = note_ink(&mut ed, 110.0, 110.0);
        assert!(ed.stroke(&later).unwrap().anchor().is_none());
    }

    #[test]
    fn the_notes_ink_is_copied_and_cut_with_it() {
        let (_dir, mut ed) = editor();
        let n = ed
            .add_object(r#"{"type":"sticky","x":100,"y":100}"#)
            .unwrap();
        let ink = note_ink(&mut ed, 120.0, 150.0);
        let sel = Selection {
            strokes: Vec::new(),
            objects: vec![n.id.clone()],
            locked_skipped: 0,
        };
        // Cut: copy, then delete, which takes the note's ink.
        let fragment = ed.copy(&sel);
        ed.delete_items(&sel);
        assert!(ed.stroke(&ink).is_none());
        let change = ed.paste(&fragment, 300.0, 300.0).unwrap();
        assert_eq!(change.added.len(), 1, "the note's ink comes back with it");
        let pasted = change.added_objects[0].id.clone();
        assert_eq!(
            ed.anchored_strokes(&pasted),
            vec![change.added[0].id.clone()]
        );
        // A copy pasted next to it has its own ink too.
        let again = ed.paste(&fragment, 500.0, 300.0).unwrap();
        assert_eq!(ed.anchored_strokes(&again.added_objects[0].id).len(), 1);
        assert_eq!(ed.anchored_strokes(&pasted).len(), 1);
    }

    #[test]
    fn a_turned_notes_ink_stays_on_it_while_the_note_grows_with_its_text() {
        let (_dir, mut ed) = editor();
        let n = ed
            .add_object(r#"{"type":"sticky","x":100,"y":100,"rot":30}"#)
            .unwrap();
        let ink = note_ink(&mut ed, 150.0, 180.0);
        assert_eq!(ed.anchored_strokes(&n.id), vec![ink.clone()]);
        let frame_before = obj::sticky::open_frame(ed.object(&n.id).unwrap());
        let before = ed.entries[&ink].view.bbox;
        // Enough lines that the note grows.
        ed.edit_object_text(&n.id, None, 0, 0, &"line\n".repeat(14))
            .unwrap();
        let frame_after = obj::sticky::open_frame(ed.object(&n.id).unwrap());
        assert!(
            (frame_after[4] - frame_before[4]).abs() + (frame_after[5] - frame_before[5]).abs()
                > 1.0,
            "the turned note's frame moved"
        );
        let after = ed.entries[&ink].view.bbox;
        // Same turn, so the ink moves by the frame's shift.
        assert!(
            (after[0] - before[0] - (frame_after[4] - frame_before[4])).abs() < 0.01
                && (after[1] - before[1] - (frame_after[5] - frame_before[5])).abs() < 0.01,
            "{before:?} -> {after:?}"
        );
        // One undo puts the text and the ink back.
        ed.undo();
        assert_eq!(ed.object_text(&n.id, None).unwrap(), "");
        assert_eq!(ed.entries[&ink].view.bbox, before);
    }

    #[test]
    fn a_folded_notes_ink_plays_no_recording_at_a_tap() {
        let (_dir, mut ed) = editor();
        let n = ed
            .add_object(r#"{"type":"sticky","x":100,"y":100}"#)
            .unwrap();
        let ink = note_ink(&mut ed, 120.0, 150.0);
        // The ink was written while recording.
        let mut s = ed.stroke(&ink).unwrap().clone();
        let before = s.clone();
        s.set_audio(Some(&crate::audio::Stamp {
            rec: "r_01JB9W6Q3K7Z8X9Y0A1B2C3D4E".into(),
            at: 5_000,
        }));
        ed.commit(vec![before], vec![s]);
        assert!(
            ed.audio_hit(130.0, 150.0, 0).is_some(),
            "the open note's ink plays"
        );
        // Folded, the ink is not on the page: a tap there plays nothing.
        ed.update_object(&n.id, r#"{"folded": true}"#).unwrap();
        assert!(ed.entries[&ink].hidden);
        assert!(ed.audio_hit(130.0, 150.0, 0).is_none());
        // Open again, it plays again.
        ed.update_object(&n.id, r#"{"folded": false}"#).unwrap();
        assert!(ed.audio_hit(130.0, 150.0, 0).is_some());
    }

    #[test]
    fn the_notes_ink_moves_scales_and_turns_with_it() {
        let (_dir, mut ed) = editor();
        let n = ed
            .add_object(r#"{"type":"sticky","x":100,"y":100}"#)
            .unwrap();
        ed.edit_object_text(&n.id, None, 0, 0, "Bring scales")
            .unwrap();
        let ink = note_ink(&mut ed, 120.0, 200.0);
        let before = ed.entries[&ink].view.bbox;
        // Moved by the lasso.
        let sel = Selection {
            strokes: Vec::new(),
            objects: vec![n.id.clone()],
            locked_skipped: 0,
        };
        ed.transform_items(&sel, &[1.0, 0.0, 0.0, 1.0, 50.0, 30.0]);
        let moved = ed.entries[&ink].view.bbox;
        assert!(
            (moved[0] - before[0] - 50.0).abs() < 0.01
                && (moved[1] - before[1] - 30.0).abs() < 0.01
        );
        // Moved with a patch.
        ed.update_object(&n.id, r#"{"x": 300}"#).unwrap();
        assert!((ed.entries[&ink].view.bbox[0] - moved[0] - 150.0).abs() < 0.01);
        // Scaled twice as large: the note, its text child and its ink.
        let o = ed.object(&n.id).unwrap().clone();
        let (x, y, _, _) = obj::rect_of(&o);
        ed.transform_items(&sel, &[2.0, 0.0, 0.0, 2.0, -x, -y]);
        let big = ed.object(&n.id).unwrap();
        assert!((obj::get_f64(big, "w").unwrap() - 2.0 * obj::sticky::SIDE).abs() < 0.05);
        let child = &big["children"][0];
        assert_eq!(child["x"], serde_json::json!(16));
        let w = ed.entries[&ink].view.bbox;
        assert!(
            w[2] - w[0] > 2.0 * (moved[2] - moved[0]) - 4.0,
            "the ink grew: {w:?}"
        );
        // Turned a quarter: the ink turns too.
        let c = obj::bbox(ed.object(&n.id).unwrap());
        let (cx, cy) = ((c[0] + c[2]) / 2.0, (c[1] + c[3]) / 2.0);
        ed.transform_items(&sel, &[0.0, 1.0, -1.0, 0.0, cx + cy, cy - cx]);
        assert_eq!(obj::rotation(ed.object(&n.id).unwrap()), 90.0);
        let t = ed.entries[&ink].view.bbox;
        assert!(
            t[3] - t[1] > t[2] - t[0],
            "the line stands upright now: {t:?}"
        );
    }

    #[test]
    fn folding_hides_the_notes_ink_and_opening_shows_it() {
        let (_dir, mut ed) = editor();
        let n = ed
            .add_object(r#"{"type":"sticky","x":100,"y":100}"#)
            .unwrap();
        let ink = note_ink(&mut ed, 120.0, 200.0);
        let change = ed.update_object(&n.id, r#"{"folded": true}"#).unwrap();
        assert!(change.removed.contains(&ink), "the ink is redrawn");
        let hidden = change.added.iter().find(|v| v.id == ink).unwrap();
        assert!(
            hidden.outline.is_empty() && hidden.opacity == 0.0,
            "and drawn as nothing"
        );
        // Nothing finds hidden ink: the eraser, the lasso and taps go by.
        assert!(ed.hit(130.0, 200.0, 4.0).strokes.is_empty());
        let erased = ed.erase_strokes_at(&[(110.0, 200.0), (160.0, 200.0)], 6.0);
        assert!(erased.removed.is_empty());
        // The folded note is a small square.
        let v = ed.object_view(&n.id).unwrap();
        assert!((v.w - obj::sticky::FOLDED).abs() < 0.01);
        // Opening shows it again; undo folds it again.
        let change = ed.update_object(&n.id, r#"{"folded": false}"#).unwrap();
        assert!(
            !change
                .added
                .iter()
                .find(|v| v.id == ink)
                .unwrap()
                .outline
                .is_empty()
        );
        ed.undo();
        assert!(ed.entries[&ink].hidden);
        ed.redo();
        assert!(!ed.entries[&ink].hidden);
        // A reload keeps a folded note's ink hidden.
        ed.update_object(&n.id, r#"{"folded": true}"#).unwrap();
        ed.reload();
        assert!(ed.entries[&ink].hidden);
    }

    #[test]
    fn ungroup_leaves_text_and_ink_on_the_page() {
        let (_dir, mut ed) = editor();
        let n = ed
            .add_object(r#"{"type":"sticky","x":100,"y":100}"#)
            .unwrap();
        ed.edit_object_text(&n.id, None, 0, 0, "Bring scales")
            .unwrap();
        let ink = note_ink(&mut ed, 120.0, 200.0);
        let change = ed.ungroup_sticky(&n.id).unwrap();
        assert!(change.removed_objects.contains(&n.id));
        let text = change
            .added_objects
            .iter()
            .find(|o| o.kind == ObjectKind::Text)
            .expect("the text is a text box now");
        assert_eq!(ed.object_text(&text.id, None).unwrap(), "Bring scales");
        assert!((text.x - 108.0).abs() < 0.01 && (text.y - 108.0).abs() < 0.01);
        assert!(ed.stroke(&ink).unwrap().anchor().is_none(), "loose ink");
        // One undo step brings the note back.
        ed.undo();
        assert!(ed.object(&n.id).is_some());
        assert_eq!(ed.anchored_strokes(&n.id), vec![ink]);
    }

    #[test]
    fn deleting_a_note_deletes_its_ink() {
        let (_dir, mut ed) = editor();
        let n = ed
            .add_object(r#"{"type":"sticky","x":100,"y":100}"#)
            .unwrap();
        let ink = note_ink(&mut ed, 120.0, 200.0);
        let sel = Selection {
            strokes: Vec::new(),
            objects: vec![n.id.clone()],
            locked_skipped: 0,
        };
        let change = ed.delete_items(&sel);
        assert!(change.removed.contains(&ink));
        assert!(change.removed_objects.contains(&n.id));
    }

    #[test]
    fn the_preview_and_pdf_show_a_folded_note_open() {
        let (_dir, mut ed) = editor();
        let n = ed
            .add_object(r#"{"type":"sticky","x":100,"y":100}"#)
            .unwrap();
        ed.edit_object_text(&n.id, None, 0, 0, "Bring scales")
            .unwrap();
        let ink = note_ink(&mut ed, 120.0, 200.0);
        ed.update_object(&n.id, r#"{"folded": true}"#).unwrap();
        let svg = ed.svg();
        assert!(svg.contains("fill=\"#FFE9A8\""), "the note's paper");
        assert!(svg.contains("width=\"170.08\""), "open, not folded");
        assert!(svg.contains("Bring scales"));
        let all = ed.strokes_unfolded();
        assert!(!all.iter().find(|v| v.id == ink).unwrap().outline.is_empty());
    }

    // PAG-27: videos on the page.

    #[test]
    fn a_video_is_added_with_its_defaults() {
        let (_dir, mut ed) = editor();
        let v = ed
            .add_object(r#"{"type":"video","x":72,"y":140,"src":"assets/a.mp4","poster":"assets/a.jpg","duration":734.24}"#)
            .unwrap();
        assert_eq!(v.kind, ObjectKind::Video);
        assert_eq!((v.w, v.h), (320.0, 180.0));
        let o = ed.object(&v.id).unwrap();
        assert_eq!(obj::video::duration(o), 734.2);
        assert_eq!(obj::video::duration_label(obj::video::duration(o)), "12:14");
        assert_eq!(obj::video::poster(o), Some("assets/a.jpg"));
    }

    #[test]
    fn ink_written_while_a_video_plays_is_tied_to_its_time() {
        let (_dir, mut ed) = editor();
        let v = ed
            .add_object(r#"{"type":"video","x":72,"y":40,"src":"assets/a.mp4","duration":734}"#)
            .unwrap();
        let before = ed.add_stroke(pen(), line_at(400.0)).unwrap();
        ed.set_video_playing(Some(&v.id), 247_000);
        let during = ed.add_stroke(pen(), line_at(450.0)).unwrap();
        ed.set_video_playing(None, 0);
        let after = ed.add_stroke(pen(), line_at(500.0)).unwrap();
        // A tap on the ink written meanwhile plays the video from about 4:07.
        let t = ed
            .video_time_at(30.0, 450.0, 6.0)
            .expect("tied to the video");
        assert_eq!(t.media, v.id);
        assert!(t.at <= 247_500 && t.at + 1_000 >= 247_000, "{}", t.at);
        assert!(
            ed.video_time_at(30.0, 400.0, 6.0).is_none(),
            "written before it played"
        );
        assert!(
            ed.video_time_at(30.0, 500.0, 6.0).is_none(),
            "written after it paused"
        );
        assert!(ed.stroke(&before.id).unwrap().extra.get("video").is_none());
        assert!(ed.stroke(&during.id).unwrap().extra.get("video").is_some());
        assert!(ed.stroke(&after.id).unwrap().extra.get("video").is_none());
        // Once the video is gone, the ink has nothing to jump to.
        let sel = Selection {
            strokes: Vec::new(),
            objects: vec![v.id.clone()],
            locked_skipped: 0,
        };
        ed.delete_items(&sel);
        assert!(ed.video_time_at(30.0, 450.0, 6.0).is_none());
    }

    #[test]
    fn the_preview_shows_the_frame_with_its_length() {
        let (_dir, mut ed) = editor();
        ed.add_object(r#"{"type":"video","x":72,"y":40,"src":"assets/a.mp4","poster":"assets/a.jpg","duration":734}"#)
            .unwrap();
        let svg = ed.svg();
        assert!(svg.contains("href=\"assets/a.jpg\""));
        assert!(svg.contains(">12:14</text>"));
    }

    fn line_at(y: f64) -> Vec<InkPoint> {
        (0..10u32)
            .map(|i| InkPoint::new(20.0 + f64::from(i) * 2.0, y, i * 8))
            .collect()
    }
}
