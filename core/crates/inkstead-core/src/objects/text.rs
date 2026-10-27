// SPDX-License-Identifier: GPL-3.0-or-later

//! Text boxes (PAG-15) and the text of table cells: the content is a
//! Markdown subset (CommonMark inline, headings, lists, tasks; Q-PAG-5),
//! edited with UTF-16 offsets like the note editor.
//!
//! ```json
//! { "type": "text", "id": "o-...", "layer": "l-main", "z": "a5",
//!   "x": 72, "y": 140, "w": 300, "h": null, "rot": 0,
//!   "md": "## Cell division\n- prophase",
//!   "style": { "font": "system", "size": 14, "color": "#1A1A1AFF",
//!              "bg": null, "border": null, "align": "start", "dir": "auto" } }
//! ```

use serde_json::{Value, json};

use super::{ObjectJson, ObjectKind, table};

/// Fonts a text box may name (Q-UI-7). Others fall back to `system`.
pub const FONTS: [&str; 6] = [
    "system",
    "monospace",
    "inkstead-text",
    "caveat",
    "noto-naskh-arabic",
    "noto-sans-arabic",
];

/// The text of a text box (`cell` None) or of a table cell.
pub fn text_of(obj: &ObjectJson, cell: Option<&str>) -> String {
    match cell {
        Some(key) => table::cell_text(obj, key),
        None => match ObjectKind::of(obj) {
            ObjectKind::Connector => obj
                .get("label")
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_owned(),
            _ => obj
                .get("md")
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_owned(),
        },
    }
}

/// Replaces `len` UTF-16 units at `start` with `text`. Offsets past the
/// end are clamped; a split surrogate pair is avoided.
pub fn splice_utf16(s: &str, start: u32, len: u32, text: &str) -> String {
    let units: Vec<u16> = s.encode_utf16().collect();
    let mut a = (start as usize).min(units.len());
    let mut b = (a + len as usize).min(units.len());
    if a > 0 && a < units.len() && (0xDC00..0xE000).contains(&units[a]) {
        a -= 1;
    }
    if len > 0 && b > 0 && b < units.len() && (0xDC00..0xE000).contains(&units[b]) {
        b += 1;
    }
    let b = b.max(a).min(if len == 0 { a } else { units.len() });
    let mut out = String::from_utf16_lossy(&units[..a]);
    out.push_str(text);
    out.push_str(&String::from_utf16_lossy(&units[b..]));
    out
}

/// Sets the text of a text box, a connector label or a table cell.
pub fn set_text_of(obj: &mut ObjectJson, cell: Option<&str>, text: &str) {
    match cell {
        Some(key) => table::set_cell_text(obj, key, text),
        None if ObjectKind::of(obj) == ObjectKind::Connector => {
            obj.insert("label".into(), json!(text));
        }
        None => {
            obj.insert("md".into(), json!(text));
        }
    }
}

/// Plain text for search: Markdown markers removed, one line per block.
pub fn plain(md: &str) -> String {
    md.lines()
        .map(|l| {
            let t = l.trim_start();
            let t = t.trim_start_matches('#').trim_start();
            let t = t
                .strip_prefix("- [ ] ")
                .or_else(|| t.strip_prefix("- [x] "))
                .or_else(|| t.strip_prefix("- "))
                .or_else(|| t.strip_prefix("* "))
                .unwrap_or(t);
            t.replace("**", "").replace('`', "")
        })
        .collect::<Vec<_>>()
        .join("\n")
}

/// Every piece of typed text in an object (text box, table cells, label),
/// for search.
pub fn searchable(obj: &ObjectJson) -> String {
    let mut out = Vec::new();
    if let Some(md) = obj.get("md").and_then(Value::as_str) {
        out.push(plain(md));
    }
    if let Some(label) = obj.get("label").and_then(Value::as_str) {
        out.push(label.to_owned());
    }
    if let Some(alt) = obj.get("alt").and_then(Value::as_str) {
        out.push(alt.to_owned());
    }
    if ObjectKind::of(obj) == ObjectKind::Table {
        for r in table::row_ids(obj) {
            for c in table::col_ids(obj) {
                let t = table::cell_text(obj, &table::cell_key(&r, &c));
                if !t.is_empty() {
                    out.push(plain(&t));
                }
            }
        }
    }
    out.join("\n")
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn utf16_splices() {
        assert_eq!(splice_utf16("hello", 5, 0, " world"), "hello world");
        assert_eq!(splice_utf16("hello", 1, 3, "ipp"), "hippo");
        // "a😀b": the emoji is two units; a cut inside it widens.
        assert_eq!(splice_utf16("a😀b", 2, 0, "x"), "ax😀b");
        assert_eq!(splice_utf16("مرحبا", 0, 0, "يا "), "يا مرحبا");
        assert_eq!(splice_utf16("x", 9, 9, "y"), "xy");
    }

    #[test]
    fn plain_text() {
        assert_eq!(plain("## Cell\n- [ ] **pro**phase"), "Cell\nprophase");
    }
}
