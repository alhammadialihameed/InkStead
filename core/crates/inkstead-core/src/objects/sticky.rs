// SPDX-License-Identifier: GPL-3.0-or-later

//! Sticky notes (PAG-26): a small note on the page that holds text, a
//! picture or handwriting, moves as one piece and folds away when it is in
//! the way.
//!
//! ```json
//! { "type": "sticky", "id": "o-…", "x": 72, "y": 140, "w": 170.08, "h": 170.08,
//!   "color": "#FFE9A8FF", "folded": false,
//!   "children": [ { "type": "text", "x": 8, "y": 8, "w": 154.08, "md": "Ask Dr. Lewis" },
//!                 { "type": "image", "x": 8, "y": 60, "w": 80, "h": 60, "src": "assets/….jpg" } ] }
//! ```
//!
//! `children` are the note's text and pictures in the note's own
//! coordinates (top left of the note is 0, 0). Handwriting on the note is
//! page ink anchored to it (`anchor: { "object": <note id>, "cell": "" }`,
//! as ink in a table cell): it moves, scales and turns with the note, is
//! hidden while the note is folded, and is found by search like any other
//! handwriting.
//!
//! Open, the note is `w` wide and grows with its text from `h` down to three
//! times `h`, then its text scrolls inside. Folded, it is a small square at
//! its top left corner that shows its first line.

use serde_json::{Map, Value, json};

use super::{ObjectJson, ObjectKind, get_f64, num, rotation};

/// The side of a new note: 60 mm.
pub const SIDE: f64 = 60.0 * 72.0 / 25.4;
/// The side of a folded note: 20 mm.
pub const FOLDED: f64 = 20.0 * 72.0 / 25.4;
/// Text grows the note to at most this many times its height.
pub const MAX_GROWTH: f64 = 3.0;
/// The room between the note's edge and its text, pt.
pub const PADDING: f64 = 8.0;
/// Text size in a note, pt.
pub const TEXT_SIZE: f64 = 14.0;

/// The five paper colors (yellow, pink, blue, green, orange), the same in
/// light and dark: a note is paper, like the page.
pub const COLORS: [&str; 5] = [
    "#FFE9A8FF",
    "#FFD3DCFF",
    "#CFE6FFFF",
    "#D3F1D0FF",
    "#FFDDB8FF",
];

/// The default color: yellow.
pub const DEFAULT_COLOR: &str = COLORS[0];

pub fn is_sticky(obj: &ObjectJson) -> bool {
    ObjectKind::of(obj) == ObjectKind::Sticky
}

pub fn is_folded(obj: &ObjectJson) -> bool {
    obj.get("folded").and_then(Value::as_bool).unwrap_or(false)
}

pub fn color(obj: &ObjectJson) -> &str {
    obj.get("color")
        .and_then(Value::as_str)
        .unwrap_or(DEFAULT_COLOR)
}

fn children(obj: &ObjectJson) -> &[Value] {
    obj.get("children")
        .and_then(Value::as_array)
        .map_or(&[], Vec::as_slice)
}

fn text_child(obj: &ObjectJson) -> Option<&Map<String, Value>> {
    children(obj)
        .iter()
        .filter_map(Value::as_object)
        .find(|c| c.get("type").and_then(Value::as_str) == Some("text"))
}

/// The note's text (Markdown): its first text child.
pub fn text(obj: &ObjectJson) -> String {
    text_child(obj)
        .and_then(|c| c.get("md"))
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_owned()
}

/// Sets the note's text, making its text child when it has none.
pub fn set_text(obj: &mut ObjectJson, md: &str) {
    let w = get_f64(obj, "w").unwrap_or(SIDE);
    let kids = obj
        .entry("children")
        .or_insert_with(|| Value::Array(Vec::new()));
    if !kids.is_array() {
        *kids = Value::Array(Vec::new());
    }
    let Value::Array(list) = kids else { return };
    if let Some(Value::Object(c)) = list
        .iter_mut()
        .find(|c| c.get("type").and_then(Value::as_str) == Some("text"))
    {
        c.insert("md".into(), json!(md));
        return;
    }
    list.insert(
        0,
        json!({
            "type": "text",
            "x": num(PADDING),
            "y": num(PADDING),
            "w": num((w - 2.0 * PADDING).max(1.0)),
            "md": md,
        }),
    );
}

/// The first line of the note's text, without Markdown markers: what a
/// folded note shows and a screen reader reads.
pub fn first_line(obj: &ObjectJson) -> String {
    super::text::plain(&text(obj))
        .lines()
        .map(str::trim)
        .find(|l| !l.is_empty())
        .unwrap_or("")
        .to_owned()
}

/// How tall the note's content is: its text, estimated as the apps lay it
/// out (as for a text box whose height follows its text), and the bottom of
/// its pictures.
pub fn content_height(obj: &ObjectJson) -> f64 {
    let w = get_f64(obj, "w").unwrap_or(SIDE);
    let mut bottom: f64 = 0.0;
    for c in children(obj).iter().filter_map(Value::as_object) {
        let y = c.get("y").and_then(Value::as_f64).unwrap_or(PADDING);
        match c.get("type").and_then(Value::as_str) {
            Some("text") => {
                let md = c.get("md").and_then(Value::as_str).unwrap_or("");
                let cw = c
                    .get("w")
                    .and_then(Value::as_f64)
                    .unwrap_or(w - 2.0 * PADDING)
                    .max(20.0);
                let per_line = (cw / (TEXT_SIZE * 0.5)).max(1.0);
                let lines: f64 = md
                    .split('\n')
                    .map(|l| (l.chars().count() as f64 / per_line).ceil().max(1.0))
                    .sum();
                bottom = bottom.max(y + lines.max(1.0) * TEXT_SIZE * 1.4);
            }
            _ => {
                let h = c.get("h").and_then(Value::as_f64).unwrap_or(0.0);
                bottom = bottom.max(y + h);
            }
        }
    }
    bottom + PADDING
}

/// The height of the open note: its own height, grown with its content to
/// at most three times that (PAG-26: then the text scrolls inside).
pub fn open_height(obj: &ObjectJson) -> f64 {
    let h = get_f64(obj, "h").unwrap_or(SIDE).max(1.0);
    content_height(obj).clamp(h, h * MAX_GROWTH)
}

/// True when the note's content is taller than the note can grow: its text
/// scrolls inside.
pub fn scrolls(obj: &ObjectJson) -> bool {
    let h = get_f64(obj, "h").unwrap_or(SIDE).max(1.0);
    content_height(obj) > h * MAX_GROWTH + 0.5
}

/// The box `(x, y, w, h)` of the note before rotation: the folded square,
/// or the open note.
pub fn rect(obj: &ObjectJson) -> (f64, f64, f64, f64) {
    let x = get_f64(obj, "x").unwrap_or(0.0);
    let y = get_f64(obj, "y").unwrap_or(0.0);
    if is_folded(obj) {
        (x, y, FOLDED, FOLDED)
    } else {
        (
            x,
            y,
            get_f64(obj, "w").unwrap_or(SIDE).max(1.0),
            open_height(obj),
        )
    }
}

/// The defaults of a new note: 60 mm square, the color asked for or
/// yellow, open unless asked folded, no children yet.
pub fn normalize(obj: &mut ObjectJson) {
    obj.entry("w").or_insert_with(|| num(SIDE));
    obj.entry("h").or_insert_with(|| num(SIDE));
    let known = obj
        .get("color")
        .and_then(Value::as_str)
        .is_some_and(|c| c.len() == 9 && c.starts_with('#'));
    if !known {
        obj.insert("color".into(), json!(DEFAULT_COLOR));
    }
    obj.entry("folded").or_insert(Value::Bool(false));
    let kids_ok = obj.get("children").is_some_and(Value::is_array);
    if !kids_ok {
        obj.insert("children".into(), Value::Array(Vec::new()));
    }
}

/// Scales the children with the note: their places and sizes in the note's
/// own coordinates. Text keeps its size, as in a text box.
pub fn scale_children(obj: &mut ObjectJson, sx: f64, sy: f64) {
    if (sx - 1.0).abs() < 1e-9 && (sy - 1.0).abs() < 1e-9 {
        return;
    }
    let Some(Value::Array(list)) = obj.get_mut("children") else {
        return;
    };
    for c in list.iter_mut().filter_map(Value::as_object_mut) {
        for (key, s) in [("x", sx), ("w", sx), ("y", sy), ("h", sy)] {
            if let Some(v) = c.get(key).and_then(Value::as_f64) {
                c.insert(key.into(), num(v * s));
            }
        }
    }
}

/// The box `(x, y, w, h)` of the open note, folded or not: what the
/// preview and the PDF export show, and the frame its ink follows.
pub fn open_rect(obj: &ObjectJson) -> (f64, f64, f64, f64) {
    let x = get_f64(obj, "x").unwrap_or(0.0);
    let y = get_f64(obj, "y").unwrap_or(0.0);
    (
        x,
        y,
        get_f64(obj, "w").unwrap_or(SIDE).max(1.0),
        open_height(obj),
    )
}

/// From the open note's own coordinates to the page: `[a, b, c, d, e, f]`,
/// the note's turn about its center, then its place. Ink anchored to the
/// note follows this frame, also while the note is folded.
pub fn open_frame(obj: &ObjectJson) -> [f64; 6] {
    let (x, y, w, h) = open_rect(obj);
    let (s, c) = rotation(obj).to_radians().sin_cos();
    let (cx, cy) = (x + w / 2.0, y + h / 2.0);
    // p_page = R (p_local − (w/2, h/2)) + (cx, cy)
    let e = cx - (c * w / 2.0 - s * h / 2.0);
    let f = cy - (s * w / 2.0 + c * h / 2.0);
    [c, s, -s, c, e, f]
}

/// The children as loose objects on the page (lasso Ungroup): each in page
/// coordinates, turned like the note, without an id (the caller adds one).
pub fn ungroup(obj: &ObjectJson) -> Vec<ObjectJson> {
    let m = open_frame(obj);
    let rot = rotation(obj);
    let mut out = Vec::new();
    for c in children(obj).iter().filter_map(Value::as_object) {
        let mut o = c.clone();
        o.remove("id");
        let cx = c.get("x").and_then(Value::as_f64).unwrap_or(0.0);
        let cy = c.get("y").and_then(Value::as_f64).unwrap_or(0.0);
        let cw = c.get("w").and_then(Value::as_f64).unwrap_or(0.0);
        let ch = c.get("h").and_then(Value::as_f64).unwrap_or(0.0);
        // The child's center goes through the note's frame; its own box
        // stays upright around it, turned with the note.
        let (px, py) = (cx + cw / 2.0, cy + ch / 2.0);
        let (qx, qy) = (m[0] * px + m[2] * py + m[4], m[1] * px + m[3] * py + m[5]);
        o.insert("x".into(), num(qx - cw / 2.0));
        o.insert("y".into(), num(qy - ch / 2.0));
        if o.get("type").and_then(Value::as_str) == Some("text") {
            // A text box: the note's text, as typed in it.
            o.insert("h".into(), Value::Null);
            o.insert("style".into(), json!({ "size": TEXT_SIZE }));
        }
        if rot != 0.0 {
            o.insert("rot".into(), num(rot));
        }
        out.push(o);
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    fn note(v: Value) -> ObjectJson {
        let mut o = v.as_object().unwrap().clone();
        o.insert("type".into(), json!("sticky"));
        normalize(&mut o);
        o
    }

    #[test]
    fn a_new_note_is_a_yellow_60_mm_square() {
        let o = note(json!({"x": 10, "y": 20}));
        let (x, y, w, h) = rect(&o);
        assert_eq!((x, y), (10.0, 20.0));
        assert!((w - 170.08).abs() < 0.01 && (h - 170.08).abs() < 0.01);
        assert_eq!(color(&o), "#FFE9A8FF");
        assert!(!is_folded(&o));
        let pink = note(json!({"color": "#FFD3DCFF"}));
        assert_eq!(color(&pink), "#FFD3DCFF");
        let odd = note(json!({"color": "red"}));
        assert_eq!(color(&odd), DEFAULT_COLOR);
    }

    #[test]
    fn long_text_grows_the_note_to_three_times_then_scrolls() {
        let mut o = note(json!({}));
        set_text(&mut o, "Ask Dr. Lewis:\ndoes air drag change T?");
        assert_eq!(first_line(&o), "Ask Dr. Lewis:");
        assert!((rect(&o).3 - SIDE).abs() < 0.01, "short text fits");
        set_text(&mut o, &"word ".repeat(200));
        assert!((rect(&o).3 - 3.0 * SIDE).abs() < 0.01, "grown to 3 times");
        assert!(scrolls(&o));
        set_text(&mut o, &"line\n".repeat(12));
        let h = rect(&o).3;
        assert!(h > SIDE && h < 3.0 * SIDE, "{h}");
        assert!(!scrolls(&o));
    }

    #[test]
    fn a_folded_note_is_a_small_square_with_its_first_line() {
        let mut o = note(json!({"x": 100, "y": 100}));
        set_text(&mut o, "## Bring scales\nand a ruler");
        o.insert("folded".into(), json!(true));
        let (x, y, w, h) = rect(&o);
        assert_eq!((x, y), (100.0, 100.0));
        assert!((w - FOLDED).abs() < 0.01 && (h - FOLDED).abs() < 0.01);
        assert_eq!(first_line(&o), "Bring scales");
    }

    #[test]
    fn the_frame_turns_about_the_center() {
        let o = note(json!({"x": 0, "y": 0, "w": 100, "h": 100, "rot": 90}));
        let m = open_frame(&o);
        // The note's top left corner, turned a quarter right about (50, 50).
        let p = (m[4], m[5]);
        assert!((p.0 - 100.0).abs() < 1e-9 && p.1.abs() < 1e-9, "{p:?}");
    }

    #[test]
    fn ungroup_puts_the_children_on_the_page() {
        let mut o = note(json!({"x": 100, "y": 200}));
        set_text(&mut o, "Bring scales");
        let kids = ungroup(&o);
        assert_eq!(kids.len(), 1);
        assert_eq!(kids[0]["type"], json!("text"));
        assert_eq!(kids[0]["md"], json!("Bring scales"));
        assert_eq!(kids[0]["x"], json!(108));
        assert_eq!(kids[0]["y"], json!(208));
    }
}
