// SPDX-License-Identifier: GPL-3.0-or-later

//! Copy and paste (PEN-13): a selection on the clipboard as an
//! `org.inkstead.inkj` fragment, plus an SVG of it for other apps.
//!
//! A fragment is an `.inkj` file whose page is the selection's box: its
//! top left corner is the origin. Pasting gives every stroke and object a
//! new id and keeps links between them (groups, anchors, connector ends,
//! mirror pairs, attached labels).

use std::collections::HashMap;

use serde_json::{Value, json};

use crate::error::{Error, Result};
use crate::ids::{ObjectId, PageId, StrokeId};
use crate::ink::geometry;
use crate::ink::inkj::InkjFile;
use crate::ink::{Stroke, fields};
use crate::objects::{self as obj, ObjectJson};

use super::{PageChange, PageEditor, Selection};

/// The clipboard type of a fragment.
pub const FRAGMENT_TYPE: &str = "org.inkstead.inkj";

/// Copies strokes and objects with new ids, keeping the references
/// between them.
pub fn renumber(strokes: Vec<Stroke>, objects: Vec<ObjectJson>) -> (Vec<Stroke>, Vec<ObjectJson>) {
    let mut ids: HashMap<String, String> = HashMap::new();
    for s in &strokes {
        ids.insert(s.id.to_string(), StrokeId::generate().to_string());
    }
    for o in &objects {
        if let Some(id) = obj::id_of(o) {
            ids.insert(id.to_owned(), ObjectId::generate().to_string());
        }
    }
    let mut groups: HashMap<String, String> = HashMap::new();
    let mut group = |g: &str| -> String {
        groups
            .entry(g.to_owned())
            .or_insert_with(super::select::new_group_id)
            .clone()
    };
    let map = |v: &str, ids: &HashMap<String, String>| ids.get(v).cloned();
    let strokes = strokes
        .into_iter()
        .map(|mut s| {
            if let Some(new) = map(s.id.as_str(), &ids)
                && let Ok(id) = StrokeId::parse(&new)
            {
                s.id = id;
            }
            if let Some(g) = s.group().map(str::to_owned) {
                s.set_field(fields::GROUP, Some(json!(group(&g))));
            }
            if let Some(m) = s.mirror_of().and_then(|m| map(m, &ids)) {
                s.set_field(fields::MIRROR_OF, Some(json!(m)));
            }
            // Ink written while a video played follows the copied video
            // (PAG-27); ink copied without it keeps its tie to the original.
            if let Some(mut t) = s
                .extra
                .get(obj::video::FIELD)
                .and_then(obj::video::VideoTime::from_value)
                && let Some(n) = map(&t.media, &ids)
            {
                t.media = n;
                s.set_field(obj::video::FIELD, Some(t.to_value()));
            }
            if let Some((o, cell)) = s.anchor().map(|(o, c)| (o.to_owned(), c.to_owned())) {
                match map(&o, &ids) {
                    Some(n) => {
                        s.set_field(fields::ANCHOR, Some(json!({ "object": n, "cell": cell })))
                    }
                    None => s.set_field(fields::ANCHOR, None),
                }
            }
            s
        })
        .collect();
    let objects = objects
        .into_iter()
        .map(|mut o| {
            if let Some(new) = obj::id_of(&o).and_then(|id| map(id, &ids)) {
                o.insert("id".into(), json!(new));
            }
            if let Some(g) = obj::group_of(&o).map(str::to_owned) {
                o.insert("group".into(), json!(group(&g)));
            }
            if let Some(t) = obj::get_str(&o, "attachedTo").and_then(|t| map(t, &ids)) {
                o.insert("attachedTo".into(), json!(t));
            }
            for end in ["from", "to"] {
                if let Some(Value::Object(e)) = o.get_mut(end)
                    && let Some(target) = e.get("object").and_then(Value::as_str).map(str::to_owned)
                {
                    match map(&target, &ids) {
                        Some(n) => {
                            e.insert("object".into(), json!(n));
                        }
                        None => {
                            // The other end was not copied: keep it loose
                            // where it was.
                            e.remove("object");
                            e.remove("anchor");
                        }
                    }
                }
            }
            o
        })
        .collect();
    (strokes, objects)
}

impl PageEditor {
    /// The selection as a fragment (JSON text) for the clipboard.
    pub fn copy(&self, sel: &Selection) -> String {
        let objects = self.objects_of(&sel.objects);
        // A table's or sticky note's ink is copied with it, so a cut (copy,
        // then delete, which takes the ink) loses nothing.
        let strokes = self.with_anchored(self.strokes_of(&sel.strokes), &objects);
        let b = self.selection_bounds(sel).unwrap_or([0.0; 4]);
        let shift = [1.0, 0.0, 0.0, 1.0, -b[0], -b[1]];
        let strokes: Vec<Stroke> = strokes
            .into_iter()
            .map(|mut s| {
                let old = s.transform.unwrap_or(geometry::IDENTITY);
                s.transform = Some(geometry::compose(&shift, &old));
                s
            })
            .collect();
        let objects: Vec<ObjectJson> = objects
            .into_iter()
            .map(|mut o| {
                obj::transform(&mut o, &shift);
                o
            })
            .collect();
        let mut file = InkjFile::new(PageId::generate(), Some(b[2] - b[0]), Some(b[3] - b[1]));
        file.strokes = strokes;
        file.objects = objects;
        file.to_json()
    }

    /// Pastes a fragment with its top left corner at `x`, `y`, on top of
    /// the active layer. One undo step.
    pub fn paste(&mut self, fragment: &str, x: f64, y: f64) -> Result<PageChange> {
        self.check_unlocked()?;
        self.check_active_layer()?;
        let file = InkjFile::parse(fragment.as_bytes(), std::path::Path::new("clipboard.inkj"))
            .map_err(|e| Error::InvalidArgument(format!("not an Inkstead fragment: {e}")))?;
        let (strokes, objects) = renumber(file.strokes, file.objects);
        let shift = [1.0, 0.0, 0.0, 1.0, x, y];
        let layer = self.active_layer().clone();
        // Keep the fragment's own order, on top of the layer.
        let mut items: Vec<(String, bool, usize)> = Vec::new();
        for (i, s) in strokes.iter().enumerate() {
            items.push((s.z.clone(), true, i));
        }
        for (i, o) in objects.iter().enumerate() {
            items.push((obj::z_of(o).to_owned(), false, i));
        }
        items.sort();
        let mut z = self.top_z(&layer)?;
        let mut new_strokes: Vec<Option<Stroke>> = strokes.into_iter().map(Some).collect();
        let mut new_objects: Vec<Option<ObjectJson>> = objects.into_iter().map(Some).collect();
        let mut after = Vec::new();
        let mut obj_after = Vec::new();
        for (_, is_stroke, i) in items {
            if is_stroke {
                if let Some(mut s) = new_strokes[i].take() {
                    let old = s.transform.unwrap_or(geometry::IDENTITY);
                    s.transform = Some(geometry::compose(&shift, &old));
                    s.layer = layer.clone();
                    s.z = z.clone();
                    after.push(s);
                }
            } else if let Some(mut o) = new_objects[i].take() {
                obj::transform(&mut o, &shift);
                o.insert("layer".into(), json!(layer.as_str()));
                o.insert("z".into(), json!(z.clone()));
                o.remove("locked");
                obj_after.push(o);
            }
            z = crate::order::key_after(Some(&z))
                .map_err(|e| Error::InvalidArgument(e.to_string()))?;
        }
        Ok(self.commit_all(Vec::new(), after, Vec::new(), obj_after))
    }
}

/// An SVG of a fragment, for pasting into other apps (no paper, no
/// template).
pub fn fragment_svg(fragment: &str) -> Result<String> {
    let file = InkjFile::parse(fragment.as_bytes(), std::path::Path::new("clipboard.inkj"))
        .map_err(|e| Error::InvalidArgument(format!("not an Inkstead fragment: {e}")))?;
    let width = file.page.width.unwrap_or(1.0).max(1.0);
    let height = file.page.height.unwrap_or(1.0).max(1.0);
    let mut strokes = file.strokes;
    strokes.sort_by(|a, b| {
        let hl = |s: &Stroke| !matches!(s.style.tool, crate::ink::Tool::Highlighter);
        a.layer
            .cmp(&b.layer)
            .then(hl(a).cmp(&hl(b)))
            .then(a.z.cmp(&b.z))
            .then(a.id.cmp(&b.id))
    });
    let entries: Vec<super::Entry> = strokes.into_iter().map(super::Entry::new).collect();
    let views: Vec<super::StrokeView> = entries.iter().map(|e| e.view.clone()).collect();
    let mut objects: Vec<crate::objects::CanvasObject> =
        file.objects.iter().map(obj::view).collect();
    // Connectors: route between the copied items.
    let locate = |target: &str, anchor: &str| -> Option<(f64, f64)> {
        if let Some(o) = file.objects.iter().find(|o| obj::id_of(o) == Some(target)) {
            return crate::diagram::anchors(&obj::corners(o))
                .into_iter()
                .find(|(n, _)| n == anchor)
                .map(|(_, p)| p);
        }
        let e = entries.iter().find(|e| e.stroke.id.as_str() == target)?;
        crate::diagram::anchors(&crate::shapes::render::stroke_corners(
            &e.stroke,
            e.view.bbox,
        ))
        .into_iter()
        .find(|(n, _)| n == anchor)
        .map(|(_, p)| p)
    };
    for (o, json) in objects.iter_mut().zip(&file.objects) {
        if o.kind == crate::objects::ObjectKind::Connector
            && let Some(r) = crate::diagram::route(json, &locate)
        {
            o.path = r.outline;
        }
    }
    objects.sort_by(|a, b| a.z.cmp(&b.z).then(a.id.cmp(&b.id)));
    let mut items: Vec<crate::ink::svg::Drawable> = views
        .iter()
        .map(crate::ink::svg::Drawable::Stroke)
        .collect();
    items.extend(objects.iter().map(crate::ink::svg::Drawable::Object));
    let svg = crate::ink::svg::page_svg_items(width, height, "blank", false, &items);
    // No paper for the clipboard.
    let paper = format!(
        "<rect width=\"{}\" height=\"{}\" fill=\"{}\"/>\n",
        crate::ink::svg::num_pub(width),
        crate::ink::svg::num_pub(height),
        crate::template::SVG_PAPER_COLOR
    );
    Ok(svg.replacen(&paper, "", 1))
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::edit::select::SelectKinds;
    use crate::edit::tests::{editor, horizontal, pen};

    #[test]
    fn copy_paste_keeps_links_and_order() {
        let (_dir, mut ed) = editor();
        let a = ed.add_stroke(pen(), horizontal(10.0)).unwrap();
        let b = ed.add_stroke(pen(), horizontal(30.0)).unwrap();
        let sel = Selection {
            strokes: vec![a.id.clone(), b.id.clone()],
            ..Selection::default()
        };
        let (g, _) = ed.group(&sel).unwrap();
        let note = ed
            .add_object(r#"{"type":"text","x":10,"y":50,"w":100,"md":"hello"}"#)
            .unwrap();
        let all = ed.select_rect([-10.0, -10.0, 300.0, 200.0], false, SelectKinds::default());
        assert_eq!(all.strokes.len() + all.objects.len(), 3);
        let fragment = ed.copy(&all);
        assert!(fragment.contains("\"format\": \"inkj\""));
        let change = ed.paste(&fragment, 300.0, 400.0).unwrap();
        assert_eq!(change.added.len(), 2);
        assert_eq!(change.added_objects.len(), 1);
        let new_group: Vec<String> = change
            .added
            .iter()
            .map(|v| v.group.clone().unwrap())
            .collect();
        assert_eq!(new_group[0], new_group[1]);
        assert_ne!(new_group[0], g);
        assert!(
            change
                .added
                .iter()
                .all(|v| v.bbox[0] >= 299.0 && v.bbox[1] >= 399.0)
        );
        assert_ne!(change.added_objects[0].id, note.id);
        let svg = fragment_svg(&fragment).unwrap();
        assert!(svg.starts_with("<svg") && svg.contains("<path") && svg.contains("hello"));
        ed.undo();
        assert_eq!(ed.strokes().len(), 2);
        assert!(ed.paste("{not json", 0.0, 0.0).is_err());
    }

    #[test]
    fn ink_tied_to_a_video_follows_the_copied_video() {
        let (_dir, mut ed) = editor();
        let video = ed
            .add_object(r#"{"type":"video","x":10,"y":10,"w":320,"h":180,"src":"assets/a.mp4","duration":60}"#)
            .unwrap();
        let ink = ed.add_stroke(pen(), horizontal(300.0)).unwrap();
        let mut s = ed.stroke(&ink.id).unwrap().clone();
        let before = s.clone();
        s.set_field(
            obj::video::FIELD,
            Some(json!({ "media": video.id.clone(), "at": 4200 })),
        );
        ed.commit(vec![before], vec![s]);
        let tied = ed.video_time_at(ink.bbox[0] + 5.0, 300.0, 4.0).unwrap();
        assert_eq!(tied.media, video.id);
        let all = ed.select_rect([-10.0, -10.0, 600.0, 400.0], false, SelectKinds::default());
        let fragment = ed.copy(&all);
        // Cut and pasted lower down: the ink still plays its video, at the same time.
        ed.delete_items(&all);
        let change = ed.paste(&fragment, 10.0, 500.0).unwrap();
        let pasted_video = change.added_objects[0].id.clone();
        let v = &change.added[0];
        let t = ed
            .video_time_at(v.bbox[0] + 5.0, (v.bbox[1] + v.bbox[3]) / 2.0, 4.0)
            .expect("the pasted ink is tied to the pasted video");
        assert_eq!(t.media, pasted_video);
        assert_eq!(t.at, 4200);
        // Ink copied alone keeps its tie to the video it was written over.
        let only_ink = Selection {
            strokes: vec![v.id.clone()],
            ..Selection::default()
        };
        let again = ed.paste(&ed.copy(&only_ink), 400.0, 500.0).unwrap();
        let a = &again.added[0];
        let t = ed
            .video_time_at(a.bbox[0] + 5.0, (a.bbox[1] + a.bbox[3]) / 2.0, 4.0)
            .unwrap();
        assert_eq!(t.media, pasted_video);
    }

    #[test]
    fn paste_into_another_notebook_keeps_pen_pressure_and_time() {
        // Lasso T6 (PEN-13): copy and paste between two notebooks keeps
        // the pen, the pressure and the time of every point.
        use crate::ink::{Color, InkPoint, StrokeStyle, Tool};
        let (_from_dir, mut from) = editor();
        let (_to_dir, mut to) = editor();
        let style = StrokeStyle::for_pen(Tool::Fountain, Color::rgba(20, 60, 200, 255), 2.5);
        let points: Vec<InkPoint> = (0..=40)
            .map(|i| {
                InkPoint::new(10.0 + f64::from(i), 10.0, i as u32 * 7)
                    .with_pressure(0.2 + f64::from(i % 7) / 10.0)
            })
            .collect();
        let a = from.add_stroke(style, points).unwrap();
        let original = from.stroke(&a.id).unwrap();
        let fragment = from.copy(&Selection {
            strokes: vec![a.id.clone()],
            ..Selection::default()
        });
        let change = to.paste(&fragment, 200.0, 300.0).unwrap();
        assert_eq!(change.added.len(), 1);
        let pasted = to.stroke(&change.added[0].id).unwrap();
        assert_ne!(pasted.id, original.id);
        assert_eq!(pasted.style, original.style);
        assert_eq!(pasted.created, original.created);
        assert_eq!(pasted.author, original.author);
        assert_eq!(pasted.points.len(), original.points.len());
        for (p, q) in pasted.points.iter().zip(&original.points) {
            assert_eq!(
                (p.pressure, p.t, p.altitude, p.azimuth),
                (q.pressure, q.t, q.altitude, q.azimuth)
            );
        }
        // Where it lands: at the spot pointed at.
        assert!(change.added[0].bbox[0] >= 199.0 && change.added[0].bbox[1] >= 299.0);
        assert_eq!(pasted.layer, *to.active_layer());
    }
}
