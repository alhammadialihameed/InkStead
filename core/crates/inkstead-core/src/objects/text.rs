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

/// Fonts a text box may name (Q-UI-7). Others fall back to `system`; older
/// names read through [`crate::fonts::font_name`].
pub const FONTS: [&str; 6] = [
    "system",
    "monospace",
    "inkstead-text",
    "handwriting",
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
            ObjectKind::Sticky => super::sticky::text(obj),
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
        None if ObjectKind::of(obj) == ObjectKind::Sticky => {
            super::sticky::set_text(obj, text);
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

/// A stretch of [`RichText::text`] (byte offsets) in bold, italic or both.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Mark {
    pub start: usize,
    pub end: usize,
    pub bold: bool,
    pub italic: bool,
}

/// The text of a text box for drawing and export: the block markers
/// removed as in [`plain`], with its bold and italic (`**`, `__`, `*`,
/// `_`) kept as marks instead of dropped.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct RichText {
    /// One line per block, `\n` between them.
    pub text: String,
    /// Styled stretches, in order, not overlapping; plain text has none.
    pub marks: Vec<Mark>,
}

impl RichText {
    /// Bold and italic at byte `at` of the text.
    pub fn style_at(&self, at: usize) -> (bool, bool) {
        self.marks
            .iter()
            .find(|m| m.start <= at && at < m.end)
            .map_or((false, false), |m| (m.bold, m.italic))
    }
}

/// Parses the Markdown of a text box into [`RichText`].
pub fn rich(md: &str) -> RichText {
    let mut out = RichText::default();
    for (n, l) in md.lines().enumerate() {
        if n > 0 {
            out.text.push('\n');
        }
        let t = l.trim_start();
        let t = t.trim_start_matches('#').trim_start();
        let t = t
            .strip_prefix("- [ ] ")
            .or_else(|| t.strip_prefix("- [x] "))
            .or_else(|| t.strip_prefix("- "))
            .or_else(|| t.strip_prefix("* "))
            .unwrap_or(t);
        inline(t, &mut out);
    }
    out
}

/// Adds one line's inline Markdown to `out`: emphasis becomes marks, code
/// spans lose their backticks, a backslash escapes punctuation.
fn inline(line: &str, out: &mut RichText) {
    let chars: Vec<char> = line.chars().collect();
    let (mut bold, mut italic, mut code) = (false, false, false);
    let push = |out: &mut RichText, c: char, bold: bool, italic: bool| {
        let start = out.text.len();
        out.text.push(c);
        let end = out.text.len();
        if !bold && !italic {
            return;
        }
        match out.marks.last_mut() {
            Some(m) if m.end == start && m.bold == bold && m.italic == italic => m.end = end,
            _ => out.marks.push(Mark {
                start,
                end,
                bold,
                italic,
            }),
        }
    };
    let rest_has = |from: usize, d: char, n: usize| {
        chars[from..].windows(n).any(|w| w.iter().all(|c| *c == d))
    };
    let mut i = 0;
    while i < chars.len() {
        let c = chars[i];
        if code {
            if c == '`' {
                code = false;
            } else {
                push(out, c, bold, italic);
            }
            i += 1;
            continue;
        }
        if c == '`' && chars[i + 1..].contains(&'`') {
            code = true;
            i += 1;
            continue;
        }
        if c == '\\' && chars.get(i + 1).is_some_and(|n| n.is_ascii_punctuation()) {
            push(out, chars[i + 1], bold, italic);
            i += 2;
            continue;
        }
        if c == '*' || c == '_' {
            let mut n = 1;
            while chars.get(i + n) == Some(&c) {
                n += 1;
            }
            let prev = i.checked_sub(1).map(|p| chars[p]);
            let next = chars.get(i + n).copied();
            let word = |x: Option<char>| x.is_some_and(char::is_alphanumeric);
            let mut can_open = next.is_some_and(|x| !x.is_whitespace());
            let mut can_close = prev.is_some_and(|x| !x.is_whitespace());
            // `snake_case` is no emphasis.
            if c == '_' {
                can_open &= !word(prev);
                can_close &= !word(next);
            }
            let mut k = n.min(3);
            if can_close {
                if k >= 2 && bold {
                    bold = false;
                    k -= 2;
                }
                if k >= 1 && italic {
                    italic = false;
                    k -= 1;
                }
            }
            if can_open && k > 0 {
                let after = i + n;
                if k >= 2 && !bold && rest_has(after, c, 2) {
                    bold = true;
                    k -= 2;
                }
                if k >= 1 && !italic && rest_has(after, c, 1) {
                    italic = true;
                    k -= 1;
                }
            }
            for _ in 0..k + (n - n.min(3)) {
                push(out, c, bold, italic);
            }
            i += n;
            continue;
        }
        push(out, c, bold, italic);
        i += 1;
    }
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

    #[test]
    fn rich_text_keeps_bold_and_italic() {
        let r = rich("Hello **world**");
        assert_eq!(r.text, "Hello world");
        assert_eq!(
            r.marks,
            [Mark {
                start: 6,
                end: 11,
                bold: true,
                italic: false
            }]
        );
        assert_eq!(r.style_at(0), (false, false));
        assert_eq!(r.style_at(6), (true, false));
        let r = rich("## Title\n- *one* and __two__ ***both***");
        assert_eq!(r.text, "Title\none and two both");
        let styled: Vec<(&str, bool, bool)> = r
            .marks
            .iter()
            .map(|m| (&r.text[m.start..m.end], m.bold, m.italic))
            .collect();
        assert_eq!(
            styled,
            [
                ("one", false, true),
                ("two", true, false),
                ("both", true, true)
            ]
        );
        // Not emphasis: a lone star, snake_case, an unclosed marker, code.
        let r = rich("2 * 3 = snake_case_name **open");
        assert_eq!(r.text, "2 * 3 = snake_case_name **open");
        assert!(r.marks.is_empty());
        let r = rich("`**x**` y");
        assert_eq!(r.text, "**x** y");
        assert!(r.marks.is_empty());
        let r = rich("مرحبا **بالعالم**");
        assert_eq!(&r.text[r.marks[0].start..r.marks[0].end], "بالعالم");
    }
}
