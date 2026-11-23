// SPDX-License-Identifier: GPL-3.0-or-later

//! Page objects (PAG-12 to PAG-21): text boxes, tables, images, stickers,
//! links, link cards, frames, connectors and checkboxes, and since M5
//! formulas and graphs (AUD-18, AUD-19).
//!
//! An object is a JSON object in the `.inkj` `objects` list. Every type
//! shares the base fields of PAG-19:
//!
//! | Field | Meaning |
//! |---|---|
//! | `type` | `text`, `table`, `image`, `sticker`, `link`, `linkcard`, `frame`, `connector`, `checkbox`, `math`, `graph`, `fill`, or a type from a newer version |
//! | `id` | `o-<ULID>` |
//! | `layer` | layer id, `l-main` when missing |
//! | `z` | order key, shared with the strokes of the layer |
//! | `x`, `y`, `w`, `h` | the box in pt before rotation; `h` null means the height follows the content |
//! | `rot` | rotation in degrees, clockwise, around the box center |
//! | `locked`, `group`, `link` | optional |
//!
//! The core keeps objects as plain JSON ([`ObjectJson`]) and computes what
//! the apps need from it ([`CanvasObject`]). In the page's CRDT document
//! each object is a nested map with one key per field (see [`store`]), so
//! a move on one device and a recolor on another both survive.

pub mod sticky;
pub mod store;
pub mod table;
pub mod text;
pub mod video;

use serde_json::{Map, Value, json};

use crate::ids::{LayerId, ObjectId};

/// An object as stored: the whole JSON object.
pub type ObjectJson = Map<String, Value>;

type P = (f64, f64);

/// Object types known to this core.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum ObjectKind {
    Text,
    Table,
    Image,
    Sticker,
    Link,
    LinkCard,
    Frame,
    Connector,
    Checkbox,
    /// A formula (AUD-18): `latex`, and `fromStrokes` when it came from
    /// handwriting.
    Math,
    /// A graph (AUD-19): `view`, `series`, `params`; see
    /// [`crate::math::graph`].
    Graph,
    /// A fill within lines (PEN-32): `color`, `opacity`, `paths` and
    /// `bbox`; see [`crate::ink::fill`].
    Fill,
    /// A sticky note (PAG-26): `color`, `folded` and `children`; see
    /// [`sticky`].
    Sticky,
    /// A video (PAG-27): `src`, `poster`, `duration`; see [`video`].
    Video,
    /// A type from a newer version: shown as a gray box, kept, can only be
    /// moved.
    Unknown,
}

impl ObjectKind {
    pub fn from_type(t: &str) -> Self {
        match t {
            "text" => ObjectKind::Text,
            "table" => ObjectKind::Table,
            "image" => ObjectKind::Image,
            "sticker" => ObjectKind::Sticker,
            "link" => ObjectKind::Link,
            "linkcard" => ObjectKind::LinkCard,
            "frame" => ObjectKind::Frame,
            "connector" => ObjectKind::Connector,
            "checkbox" => ObjectKind::Checkbox,
            "math" => ObjectKind::Math,
            "graph" => ObjectKind::Graph,
            "fill" => ObjectKind::Fill,
            "sticky" => ObjectKind::Sticky,
            "video" => ObjectKind::Video,
            _ => ObjectKind::Unknown,
        }
    }

    pub fn as_str(&self) -> &'static str {
        match self {
            ObjectKind::Text => "text",
            ObjectKind::Table => "table",
            ObjectKind::Image => "image",
            ObjectKind::Sticker => "sticker",
            ObjectKind::Link => "link",
            ObjectKind::LinkCard => "linkcard",
            ObjectKind::Frame => "frame",
            ObjectKind::Connector => "connector",
            ObjectKind::Checkbox => "checkbox",
            ObjectKind::Math => "math",
            ObjectKind::Graph => "graph",
            ObjectKind::Fill => "fill",
            ObjectKind::Sticky => "sticky",
            ObjectKind::Video => "video",
            ObjectKind::Unknown => "unknown",
        }
    }

    pub fn of(obj: &ObjectJson) -> Self {
        Self::from_type(obj.get("type").and_then(Value::as_str).unwrap_or(""))
    }
}

/// An object as the apps draw it.
#[derive(Clone, Debug, PartialEq)]
pub struct CanvasObject {
    pub id: String,
    pub kind: ObjectKind,
    pub layer: String,
    pub z: String,
    pub x: f64,
    pub y: f64,
    pub w: f64,
    /// Negative when the height follows the content (`h` null).
    pub h: f64,
    pub rot: f64,
    pub locked: bool,
    pub group: Option<String>,
    pub link: Option<String>,
    /// The whole object as JSON. For a connector it also holds the
    /// computed `route` (centerline, `[x0, y0, x1, y1, ...]`), which is not
    /// stored.
    pub json: String,
    /// A polygon to fill (nonzero rule): the line and arrowheads of a
    /// connector, or the rings of a fill object separated by one
    /// `NaN, NaN` pair. Empty for other types.
    pub path: Vec<f32>,
}

pub fn get_f64(obj: &ObjectJson, key: &str) -> Option<f64> {
    obj.get(key)
        .and_then(Value::as_f64)
        .filter(|v| v.is_finite())
}

pub fn get_str<'a>(obj: &'a ObjectJson, key: &str) -> Option<&'a str> {
    obj.get(key).and_then(Value::as_str)
}

pub fn id_of(obj: &ObjectJson) -> Option<&str> {
    get_str(obj, "id")
}

pub fn layer_of(obj: &ObjectJson) -> String {
    get_str(obj, "layer")
        .filter(|l| LayerId::parse(l).is_ok())
        .unwrap_or("l-main")
        .to_owned()
}

pub fn z_of(obj: &ObjectJson) -> &str {
    get_str(obj, "z").unwrap_or("")
}

pub fn is_locked(obj: &ObjectJson) -> bool {
    obj.get("locked").and_then(Value::as_bool).unwrap_or(false)
}

pub fn group_of(obj: &ObjectJson) -> Option<&str> {
    get_str(obj, "group")
}

/// A number written the way the file writer keeps it short: whole values
/// as integers.
pub fn num(v: f64) -> Value {
    let r = (v * 100.0).round() / 100.0;
    if r == r.trunc() && r.abs() < 1e15 {
        json!(r as i64)
    } else {
        json!(r)
    }
}

/// Estimated height of a text box whose `h` is null: the apps lay out the
/// text; the core only needs a box for hit tests and selections.
fn text_height(obj: &ObjectJson) -> f64 {
    let size = obj
        .get("style")
        .and_then(|s| s.get("size"))
        .and_then(Value::as_f64)
        .unwrap_or(14.0);
    let w = get_f64(obj, "w").unwrap_or(200.0).max(20.0);
    let md = get_str(obj, "md").unwrap_or("");
    let chars_per_line = (w / (size * 0.5)).max(1.0);
    let lines: f64 = md
        .split('\n')
        .map(|l| (l.chars().count() as f64 / chars_per_line).ceil().max(1.0))
        .sum();
    lines.max(1.0) * size * 1.4 + 8.0
}

/// The box `(x, y, w, h)` before rotation.
pub fn rect_of(obj: &ObjectJson) -> (f64, f64, f64, f64) {
    let x = get_f64(obj, "x").unwrap_or(0.0);
    let y = get_f64(obj, "y").unwrap_or(0.0);
    match ObjectKind::of(obj) {
        ObjectKind::Table => {
            let (w, h) = table::size(obj);
            (x, y, w, h)
        }
        ObjectKind::Text if obj.get("h").is_none_or(Value::is_null) => {
            let w = get_f64(obj, "w").unwrap_or(200.0);
            (x, y, w, text_height(obj))
        }
        ObjectKind::Sticky => sticky::rect(obj),
        _ => (
            x,
            y,
            get_f64(obj, "w").unwrap_or(0.0).max(0.0),
            get_f64(obj, "h").unwrap_or(0.0).max(0.0),
        ),
    }
}

pub fn rotation(obj: &ObjectJson) -> f64 {
    get_f64(obj, "rot").unwrap_or(0.0)
}

/// The four corners after rotation, clockwise from the top left.
pub fn corners(obj: &ObjectJson) -> [P; 4] {
    let (x, y, w, h) = rect_of(obj);
    let rot = rotation(obj).to_radians();
    let c = (x + w / 2.0, y + h / 2.0);
    let (s, co) = rot.sin_cos();
    let at = |dx: f64, dy: f64| (c.0 + dx * co - dy * s, c.1 + dx * s + dy * co);
    [
        at(-w / 2.0, -h / 2.0),
        at(w / 2.0, -h / 2.0),
        at(w / 2.0, h / 2.0),
        at(-w / 2.0, h / 2.0),
    ]
}

/// The axis-aligned box `[min_x, min_y, max_x, max_y]` around the rotated
/// object.
pub fn bbox(obj: &ObjectJson) -> [f64; 4] {
    let cs = corners(obj);
    let mut b = [cs[0].0, cs[0].1, cs[0].0, cs[0].1];
    for p in &cs[1..] {
        b[0] = b[0].min(p.0);
        b[1] = b[1].min(p.1);
        b[2] = b[2].max(p.0);
        b[3] = b[3].max(p.1);
    }
    b
}

/// True when `p` lies inside the rotated box, grown by `r`.
pub fn contains(obj: &ObjectJson, p: P, r: f64) -> bool {
    let (x, y, w, h) = rect_of(obj);
    let rot = rotation(obj).to_radians();
    let c = (x + w / 2.0, y + h / 2.0);
    let (s, co) = (-rot).sin_cos();
    let (dx, dy) = (p.0 - c.0, p.1 - c.1);
    let lx = dx * co - dy * s;
    let ly = dx * s + dy * co;
    lx.abs() <= w / 2.0 + r && ly.abs() <= h / 2.0 + r
}

/// Applies an affine transform `[a, b, c, d, e, f]` to an object: its
/// center moves, its sides scale by how much the transform stretches them,
/// and the rotation of its x axis is added. Text keeps its font size; a
/// table scales its columns and rows.
pub fn transform(obj: &mut ObjectJson, m: &[f64; 6]) {
    let apply = |p: P| {
        (
            m[0] * p.0 + m[2] * p.1 + m[4],
            m[1] * p.0 + m[3] * p.1 + m[5],
        )
    };
    let kind = ObjectKind::of(obj);
    if kind == ObjectKind::Connector {
        for end in ["from", "to"] {
            if let Some(Value::Object(e)) = obj.get_mut(end)
                && let Some(pt) = e.get("point").and_then(Value::as_array)
                && pt.len() == 2
            {
                let p = (pt[0].as_f64().unwrap_or(0.0), pt[1].as_f64().unwrap_or(0.0));
                let q = apply(p);
                e.insert("point".into(), json!([num(q.0), num(q.1)]));
            }
        }
        if let Some(Value::Array(wps)) = obj.get_mut("waypoints") {
            for wp in wps.iter_mut() {
                if let Some(a) = wp.as_array()
                    && a.len() == 2
                {
                    let q = apply((a[0].as_f64().unwrap_or(0.0), a[1].as_f64().unwrap_or(0.0)));
                    *wp = json!([num(q.0), num(q.1)]);
                }
            }
        }
        return;
    }
    let (x, y, w, h) = rect_of(obj);
    let rot = rotation(obj).to_radians();
    let c = apply((x + w / 2.0, y + h / 2.0));
    let u = (rot.cos(), rot.sin());
    let v = (-rot.sin(), rot.cos());
    let mu = (m[0] * u.0 + m[2] * u.1, m[1] * u.0 + m[3] * u.1);
    let mv = (m[0] * v.0 + m[2] * v.1, m[1] * v.0 + m[3] * v.1);
    let su = mu.0.hypot(mu.1);
    let sv = mv.0.hypot(mv.1);
    let mut new_rot = mu.1.atan2(mu.0).to_degrees();
    if new_rot.abs() < 1e-9 {
        new_rot = 0.0;
    }
    // A mirror flips the object instead of turning it upside down.
    let det = m[0] * m[3] - m[1] * m[2];
    if det < 0.0
        && matches!(
            kind,
            ObjectKind::Image | ObjectKind::Sticker | ObjectKind::Video
        )
    {
        let flip = obj.get("flip").and_then(Value::as_bool).unwrap_or(false);
        obj.insert("flip".into(), Value::Bool(!flip));
    }
    let (nw, nh) = (w * su, h * sv);
    match kind {
        ObjectKind::Table => table::scale(obj, su, sv),
        ObjectKind::Sticky => {
            // The open size scales, whatever is shown now (a folded note
            // keeps its open size for when it opens).
            let ow = get_f64(obj, "w").unwrap_or(sticky::SIDE);
            let oh = get_f64(obj, "h").unwrap_or(sticky::SIDE);
            obj.insert("w".into(), num(ow * su));
            obj.insert("h".into(), num(oh * sv));
            sticky::scale_children(obj, su, sv);
        }
        ObjectKind::Text if obj.get("h").is_none_or(Value::is_null) => {
            obj.insert("w".into(), num(nw));
        }
        _ => {
            obj.insert("w".into(), num(nw));
            obj.insert("h".into(), num(nh));
        }
    }
    let (_, _, fw, fh) = rect_of(obj);
    obj.insert("x".into(), num(c.0 - fw / 2.0));
    obj.insert("y".into(), num(c.1 - fh / 2.0));
    let r = (new_rot * 100.0).round() / 100.0;
    let r = if r <= -180.0 { r + 360.0 } else { r };
    if r == 0.0 && obj.get("rot").is_none() {
        return;
    }
    obj.insert("rot".into(), num(r));
}

/// Fills in what a new object needs: an `id`, the base fields, and the
/// type's defaults. `layer` and `z` are set by the caller.
pub fn normalize_new(obj: &mut ObjectJson) {
    let id_ok = id_of(obj).is_some_and(|id| ObjectId::parse(id).is_ok());
    if !id_ok {
        obj.insert("id".into(), json!(ObjectId::generate().to_string()));
    }
    if obj.get("type").and_then(Value::as_str).is_none() {
        obj.insert("type".into(), json!("text"));
    }
    for key in ["x", "y"] {
        if get_f64(obj, key).is_none() {
            obj.insert(key.into(), json!(0));
        }
    }
    match ObjectKind::of(obj) {
        ObjectKind::Text => {
            obj.entry("md").or_insert_with(|| json!(""));
            obj.entry("w").or_insert_with(|| json!(200));
            obj.entry("h").or_insert(Value::Null);
        }
        ObjectKind::Table => table::normalize(obj),
        ObjectKind::Checkbox => {
            obj.entry("checked").or_insert(Value::Bool(false));
            obj.entry("label").or_insert_with(|| json!([]));
            obj.entry("w").or_insert_with(|| json!(14));
            obj.entry("h").or_insert_with(|| json!(14));
        }
        ObjectKind::Image | ObjectKind::Sticker => {
            obj.entry("w").or_insert_with(|| json!(100));
            obj.entry("h").or_insert_with(|| json!(100));
        }
        ObjectKind::Sticky => sticky::normalize(obj),
        ObjectKind::Video => video::normalize(obj),
        ObjectKind::Math => {
            obj.entry("latex").or_insert_with(|| json!(""));
            obj.entry("w").or_insert_with(|| json!(160));
            obj.entry("h").or_insert_with(|| json!(40));
        }
        ObjectKind::Graph => {
            obj.entry("w").or_insert_with(|| json!(440));
            obj.entry("h").or_insert_with(|| json!(360));
            let spec = crate::math::graph::GraphSpec::from_object(obj);
            for (k, v) in spec.to_fields() {
                obj.entry(k).or_insert(v);
            }
        }
        _ => {}
    }
}

/// The object as the apps get it. `path` and the connector `route` are
/// filled in by the caller when needed.
pub fn view(obj: &ObjectJson) -> CanvasObject {
    let (x, y, w, h) = rect_of(obj);
    let grows = ObjectKind::of(obj) == ObjectKind::Text && obj.get("h").is_none_or(Value::is_null);
    CanvasObject {
        id: id_of(obj).unwrap_or("").to_owned(),
        kind: ObjectKind::of(obj),
        layer: layer_of(obj),
        z: z_of(obj).to_owned(),
        x,
        y,
        w,
        h: if grows { -1.0 } else { h },
        rot: rotation(obj),
        locked: is_locked(obj),
        group: group_of(obj).map(str::to_owned),
        link: match obj.get("link") {
            None | Some(Value::Null) => None,
            Some(Value::String(s)) => Some(s.clone()),
            Some(other) => Some(other.to_string()),
        },
        json: Value::Object(obj.clone()).to_string(),
        path: if ObjectKind::of(obj) == ObjectKind::Fill {
            crate::ink::fill::view_path(obj)
        } else {
            Vec::new()
        },
    }
}

/// Recursively sorts object keys, the order the file writer uses.
pub fn sorted(value: Value) -> Value {
    match value {
        Value::Object(map) => {
            let mut entries: Vec<(String, Value)> = map.into_iter().collect();
            entries.sort_by(|a, b| a.0.cmp(&b.0));
            Value::Object(entries.into_iter().map(|(k, v)| (k, sorted(v))).collect())
        }
        Value::Array(items) => Value::Array(items.into_iter().map(sorted).collect()),
        other => other,
    }
}

/// RFC 7386 JSON merge patch.
pub fn merge_patch(target: &mut Value, patch: &Value) {
    match patch {
        Value::Object(p) => {
            if !target.is_object() {
                *target = Value::Object(Map::new());
            }
            if let Value::Object(t) = target {
                for (k, v) in p {
                    if v.is_null() {
                        t.remove(k);
                    } else {
                        merge_patch(t.entry(k.clone()).or_insert(Value::Null), v);
                    }
                }
            }
        }
        other => *target = other.clone(),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn obj(v: Value) -> ObjectJson {
        v.as_object().unwrap().clone()
    }

    #[test]
    fn corners_and_contains() {
        let o = obj(json!({"type": "image", "id": "o-1", "x": 10, "y": 20, "w": 100, "h": 50}));
        assert_eq!(bbox(&o), [10.0, 20.0, 110.0, 70.0]);
        assert!(contains(&o, (50.0, 30.0), 0.0));
        assert!(!contains(&o, (5.0, 30.0), 0.0));
        let mut r = o.clone();
        r.insert("rot".into(), json!(90));
        let b = bbox(&r);
        assert!((b[0] - 35.0).abs() < 1e-9 && (b[2] - 85.0).abs() < 1e-9);
        assert!((b[1] + 5.0).abs() < 1e-9 && (b[3] - 95.0).abs() < 1e-9);
    }

    #[test]
    fn transform_moves_scales_and_turns() {
        let mut o = obj(json!({"type": "image", "id": "o-1", "x": 0, "y": 0, "w": 100, "h": 50}));
        transform(&mut o, &[1.0, 0.0, 0.0, 1.0, 5.0, 7.0]);
        assert_eq!(o["x"], json!(5));
        assert_eq!(o["y"], json!(7));
        transform(&mut o, &[2.0, 0.0, 0.0, 2.0, 0.0, 0.0]);
        assert_eq!(o["w"], json!(200));
        assert_eq!(o["x"], json!(10));
        // A quarter turn around the origin.
        let mut q = obj(json!({"type": "image", "id": "o-1", "x": 0, "y": 0, "w": 10, "h": 10}));
        transform(&mut q, &[0.0, 1.0, -1.0, 0.0, 0.0, 0.0]);
        assert_eq!(q["rot"], json!(90));
        assert_eq!(q["x"], json!(-10));
        assert_eq!(q["y"], json!(0));
    }

    #[test]
    fn merge_patch_follows_rfc_7386() {
        let mut t = json!({"a": "b", "c": {"d": "e", "f": "g"}});
        merge_patch(&mut t, &json!({"a": "z", "c": {"f": null}}));
        assert_eq!(t, json!({"a": "z", "c": {"d": "e"}}));
    }
}
