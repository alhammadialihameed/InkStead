// SPDX-License-Identifier: GPL-3.0-or-later

//! Markdown tasks (LRN-02): a list item with a checkbox, and its fields in
//! the Tasks plugin's emoji format (`📅 2026-10-25`) or Dataview's inline
//! fields (`[due:: 2026-10-25]`), plus Inkstead's reminder
//! `(@2026-10-25 09:00)`. Fields are edited in place so that everything
//! else on the line stays as written.

use std::ops::Range;

/// What a field says.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum FieldKey {
    Due,
    Scheduled,
    Start,
    Done,
    Created,
    Cancelled,
    Recurrence,
    Priority,
    Reminder,
    Id,
    DependsOn,
}

/// How a field is written.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Style {
    Emoji,
    /// `[key:: value]`, or `(key:: value)` when `paren`.
    Dataview {
        paren: bool,
    },
    /// `(@date time zone)`.
    Reminder,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Field {
    pub key: FieldKey,
    /// Bytes in the line, the marker included.
    pub range: Range<usize>,
    pub value: String,
    pub style: Style,
}

/// One task line.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct MdTask {
    /// Byte offset of the status character (`x` in `- [x]`).
    pub status_at: usize,
    pub status: char,
    /// Where the text after `] ` starts.
    pub body_start: usize,
    /// The text without fields, block id or extra spaces.
    pub description: String,
    pub fields: Vec<Field>,
    pub tags: Vec<String>,
}

impl MdTask {
    pub fn done(&self) -> bool {
        matches!(self.status, 'x' | 'X' | '-')
    }

    pub fn field(&self, key: FieldKey) -> Option<&Field> {
        self.fields.iter().find(|f| f.key == key)
    }

    pub fn value(&self, key: FieldKey) -> Option<String> {
        self.field(key).map(|f| f.value.clone())
    }

    /// Priority 1 (highest) to 5 (lowest), 0 for none.
    pub fn priority(&self) -> u8 {
        self.field(FieldKey::Priority)
            .map_or(0, |f| priority_level(&f.value))
    }
}

const PRIORITY_EMOJI: [(&str, u8, &str); 5] = [
    ("🔺", 1, "highest"),
    ("⏫", 2, "high"),
    ("🔼", 3, "medium"),
    ("🔽", 4, "low"),
    ("⏬", 5, "lowest"),
];

/// A priority value (emoji or word) as a level.
pub fn priority_level(value: &str) -> u8 {
    let v = value.trim();
    PRIORITY_EMOJI
        .iter()
        .find(|(e, _, w)| *e == v || w.eq_ignore_ascii_case(v))
        .map_or(0, |(_, l, _)| *l)
}

pub fn priority_emoji(level: u8) -> Option<&'static str> {
    PRIORITY_EMOJI
        .iter()
        .find(|(_, l, _)| *l == level)
        .map(|(e, _, _)| *e)
}

pub fn priority_word(level: u8) -> Option<&'static str> {
    PRIORITY_EMOJI
        .iter()
        .find(|(_, l, _)| *l == level)
        .map(|(_, _, w)| *w)
}

/// Emoji markers with a value.
const VALUE_EMOJI: [(&str, FieldKey); 10] = [
    ("📅", FieldKey::Due),
    ("🗓", FieldKey::Due),
    ("⏳", FieldKey::Scheduled),
    ("⌛", FieldKey::Scheduled),
    ("🛫", FieldKey::Start),
    ("✅", FieldKey::Done),
    ("➕", FieldKey::Created),
    ("❌", FieldKey::Cancelled),
    ("🔁", FieldKey::Recurrence),
    ("🆔", FieldKey::Id),
];

fn emoji_for(key: FieldKey) -> &'static str {
    match key {
        FieldKey::Due => "📅",
        FieldKey::Scheduled => "⏳",
        FieldKey::Start => "🛫",
        FieldKey::Done => "✅",
        FieldKey::Created => "➕",
        FieldKey::Cancelled => "❌",
        FieldKey::Recurrence => "🔁",
        FieldKey::Id => "🆔",
        FieldKey::DependsOn => "⛔",
        FieldKey::Priority | FieldKey::Reminder => "",
    }
}

fn dataview_key(key: FieldKey) -> &'static str {
    match key {
        FieldKey::Due => "due",
        FieldKey::Scheduled => "scheduled",
        FieldKey::Start => "start",
        FieldKey::Done => "completion",
        FieldKey::Created => "created",
        FieldKey::Cancelled => "cancelled",
        FieldKey::Recurrence => "repeat",
        FieldKey::Priority => "priority",
        FieldKey::Reminder => "reminder",
        FieldKey::Id => "id",
        FieldKey::DependsOn => "dependsOn",
    }
}

fn dataview_field(name: &str) -> Option<FieldKey> {
    Some(match name.trim().to_lowercase().as_str() {
        "due" => FieldKey::Due,
        "scheduled" => FieldKey::Scheduled,
        "start" => FieldKey::Start,
        "completion" | "done" => FieldKey::Done,
        "created" => FieldKey::Created,
        "cancelled" => FieldKey::Cancelled,
        "repeat" | "recurrence" => FieldKey::Recurrence,
        "priority" => FieldKey::Priority,
        "reminder" => FieldKey::Reminder,
        "id" => FieldKey::Id,
        "dependson" => FieldKey::DependsOn,
        _ => return None,
    })
}

/// The list marker and checkbox: `(status byte, body start)`.
pub fn checkbox(line: &str) -> Option<(usize, usize)> {
    let indent = line.len() - line.trim_start_matches([' ', '\t', '>']).len();
    let rest = &line[indent..];
    let marker = if rest.starts_with(['-', '*', '+']) {
        1
    } else {
        let digits = rest.len() - rest.trim_start_matches(|c: char| c.is_ascii_digit()).len();
        if digits == 0 || digits > 9 || !rest[digits..].starts_with(['.', ')']) {
            return None;
        }
        digits + 1
    };
    let after = &rest[marker..];
    let space = after.len() - after.trim_start_matches([' ', '\t']).len();
    if space == 0 {
        return None;
    }
    let boxed = &after[space..];
    let mut chars = boxed.char_indices();
    if chars.next()?.1 != '[' {
        return None;
    }
    let (_, status) = chars.next()?;
    let (close, c) = chars.next()?;
    if c != ']' {
        return None;
    }
    let status_at = indent + marker + space + 1;
    let after_box = &boxed[close + 1..];
    if !(after_box.is_empty() || after_box.starts_with([' ', '\t'])) {
        return None;
    }
    let _ = status;
    let body_start = indent + marker + space + close + 1 + usize::from(!after_box.is_empty());
    Some((status_at, body_start))
}

fn is_date(s: &str) -> bool {
    let b = s.as_bytes();
    b.len() == 10
        && b[4] == b'-'
        && b[7] == b'-'
        && b.iter()
            .enumerate()
            .all(|(i, c)| i == 4 || i == 7 || c.is_ascii_digit())
}

/// Parses a task line. `None` when the line is not a task.
pub fn parse_line(line: &str) -> Option<MdTask> {
    let line = line.trim_end_matches(['\r', '\n']);
    let (status_at, body_start) = checkbox(line)?;
    let status = line[status_at..].chars().next()?;
    let mut fields = Vec::new();
    let body = &line[body_start..];
    let mut i = 0;
    let bytes = body.as_bytes();
    while i < body.len() {
        let rest = &body[i..];
        // Dataview: [key:: value] or (key:: value); reminder (@...).
        if rest.starts_with('[') || rest.starts_with('(') {
            let close = if rest.starts_with('[') { ']' } else { ')' };
            if let Some(end) = rest.find(close) {
                let inner = &rest[1..end];
                if let Some(at) = inner.strip_prefix('@')
                    && close == ')'
                    && at.get(..10).is_some_and(is_date)
                {
                    fields.push(Field {
                        key: FieldKey::Reminder,
                        range: body_start + i..body_start + i + end + 1,
                        value: at.trim().to_owned(),
                        style: Style::Reminder,
                    });
                    i += end + 1;
                    continue;
                }
                if let Some((k, v)) = inner.split_once("::")
                    && let Some(key) = dataview_field(k)
                {
                    fields.push(Field {
                        key,
                        range: body_start + i..body_start + i + end + 1,
                        value: v.trim().to_owned(),
                        style: Style::Dataview {
                            paren: close == ')',
                        },
                    });
                    i += end + 1;
                    continue;
                }
            }
        }
        if let Some((e, level, _)) = PRIORITY_EMOJI.iter().find(|(e, _, _)| rest.starts_with(e)) {
            let mut len = e.len();
            if rest[len..].starts_with('\u{FE0F}') {
                len += 3;
            }
            fields.push(Field {
                key: FieldKey::Priority,
                range: body_start + i..body_start + i + len,
                value: (*e).to_owned(),
                style: Style::Emoji,
            });
            let _ = level;
            i += len;
            continue;
        }
        if let Some((e, key)) = VALUE_EMOJI.iter().find(|(e, _)| rest.starts_with(e)) {
            let mut len = e.len();
            if rest[len..].starts_with('\u{FE0F}') {
                len += 3;
            }
            let after = &rest[len..];
            let space = after.len() - after.trim_start().len();
            let value_start = len + space;
            let value_len = match key {
                FieldKey::Recurrence => {
                    // Up to the next field marker.
                    let v = &rest[value_start..];
                    let stop = v
                        .char_indices()
                        .find(|(j, _)| {
                            let s = &v[*j..];
                            VALUE_EMOJI.iter().any(|(m, _)| s.starts_with(m))
                                || PRIORITY_EMOJI.iter().any(|(m, _, _)| s.starts_with(m))
                                || s.starts_with("(@")
                                || s.starts_with(" ^")
                                || s.starts_with(" #")
                        })
                        .map_or(v.len(), |(j, _)| j);
                    v[..stop].trim_end().len()
                }
                FieldKey::Id | FieldKey::DependsOn => {
                    let v = &rest[value_start..];
                    v.find(char::is_whitespace).unwrap_or(v.len())
                }
                _ => {
                    let v = &rest[value_start..];
                    if v.get(..10).is_some_and(is_date) {
                        10
                    } else {
                        0
                    }
                }
            };
            fields.push(Field {
                key: *key,
                range: body_start + i..body_start + i + value_start + value_len,
                value: rest[value_start..value_start + value_len].to_owned(),
                style: Style::Emoji,
            });
            i += value_start + value_len;
            continue;
        }
        if rest.starts_with("⛔") {
            let len = "⛔".len();
            let after = &rest[len..];
            let space = after.len() - after.trim_start().len();
            let v = &after[space..];
            let vl = v.find(char::is_whitespace).unwrap_or(v.len());
            fields.push(Field {
                key: FieldKey::DependsOn,
                range: body_start + i..body_start + i + len + space + vl,
                value: v[..vl].to_owned(),
                style: Style::Emoji,
            });
            i += len + space + vl;
            continue;
        }
        let ch = rest.chars().next().map_or(1, char::len_utf8);
        i += ch;
        let _ = bytes;
    }
    // The description: the body without fields and without a block id.
    let mut description = String::new();
    let mut last = body_start;
    for f in &fields {
        description.push_str(&line[last..f.range.start]);
        last = f.range.end;
    }
    description.push_str(&line[last..]);
    let mut description: String = description.split_whitespace().collect::<Vec<_>>().join(" ");
    if let Some(pos) = description.rfind(" ^")
        && description[pos + 2..]
            .chars()
            .all(|c| c.is_ascii_alphanumeric() || c == '-')
    {
        description.truncate(pos);
    }
    let tags = description
        .split_whitespace()
        .filter_map(|w| w.strip_prefix('#'))
        .filter(|t| !t.is_empty() && !t.chars().all(|c| c.is_ascii_digit()))
        .map(|t| t.trim_end_matches([',', '.', ';', ':']).to_owned())
        .collect();
    Some(MdTask {
        status_at,
        status,
        body_start,
        description,
        fields,
        tags,
    })
}

/// Byte ranges of the fields of a task line (for highlighting).
pub fn field_ranges(line: &str) -> Vec<Range<usize>> {
    parse_line(line)
        .map(|t| t.fields.into_iter().map(|f| f.range).collect())
        .unwrap_or_default()
}

fn render(key: FieldKey, value: &str, style: Style) -> String {
    match (key, style) {
        (FieldKey::Reminder, _) => format!("(@{value})"),
        (_, Style::Dataview { paren }) => {
            let v = if key == FieldKey::Priority {
                priority_word(priority_level(value)).unwrap_or(value)
            } else {
                value
            };
            let (o, c) = if paren { ('(', ')') } else { ('[', ']') };
            format!("{o}{}:: {v}{c}", dataview_key(key))
        }
        (FieldKey::Priority, _) => priority_emoji(priority_level(value))
            .unwrap_or(value)
            .to_owned(),
        _ => format!("{} {value}", emoji_for(key)),
    }
}

/// The Tasks plugin's order for new fields.
const ORDER: [FieldKey; 11] = [
    FieldKey::Priority,
    FieldKey::Recurrence,
    FieldKey::Id,
    FieldKey::DependsOn,
    FieldKey::Created,
    FieldKey::Start,
    FieldKey::Scheduled,
    FieldKey::Due,
    FieldKey::Cancelled,
    FieldKey::Done,
    FieldKey::Reminder,
];

/// Sets fields on a task line: a present field is rewritten in place in
/// its own style, a removed one is cut with the space before it, a new one
/// goes at the end (before a block id) in the line's style (Dataview when
/// the line already uses it, or `dataview` is set). `None` removes.
pub fn set_fields(line: &str, changes: &[(FieldKey, Option<String>)], dataview: bool) -> String {
    let (body, eol) = split_eol(line);
    let Some(task) = parse_line(body) else {
        return line.to_owned();
    };
    let dataview = dataview
        || task
            .fields
            .iter()
            .any(|f| matches!(f.style, Style::Dataview { .. }));
    let new_style = if dataview {
        Style::Dataview { paren: false }
    } else {
        Style::Emoji
    };
    let mut edits: Vec<(Range<usize>, String)> = Vec::new();
    let mut appended: Vec<(FieldKey, String)> = Vec::new();
    for (key, value) in changes {
        match (task.field(*key), value) {
            (Some(f), Some(v)) => {
                let text = render(*key, v, f.style);
                if body[f.range.clone()] != text {
                    edits.push((f.range.clone(), text));
                }
            }
            (Some(f), None) => {
                let mut start = f.range.start;
                while start > task.body_start && body.as_bytes()[start - 1] == b' ' {
                    start -= 1;
                }
                if start == task.body_start {
                    // At the start of the text: take the space after.
                    let mut end = f.range.end;
                    while end < body.len() && body.as_bytes()[end] == b' ' {
                        end += 1;
                    }
                    edits.push((start..end, String::new()));
                } else {
                    edits.push((start..f.range.end, String::new()));
                }
            }
            (None, Some(v)) => {
                appended.push((*key, render(*key, v, new_style)));
            }
            (None, None) => {}
        }
    }
    // Several removals of the same field kind (duplicates) all go.
    edits.sort_by_key(|a| std::cmp::Reverse(a.0.start));
    let mut out = body.to_owned();
    for (r, t) in &edits {
        out.replace_range(r.clone(), t);
    }
    if !appended.is_empty() {
        appended.sort_by_key(|(k, _)| ORDER.iter().position(|o| o == k).unwrap_or(99));
        // Before a trailing block id.
        let trimmed = out.trim_end().len();
        let (head, tail) = match out[..trimmed].rfind(" ^") {
            Some(p)
                if out[p + 2..trimmed]
                    .chars()
                    .all(|c| c.is_ascii_alphanumeric() || c == '-')
                    && p + 2 < trimmed =>
            {
                (out[..p].to_owned(), out[p..].to_owned())
            }
            _ => (out[..trimmed].to_owned(), out[trimmed..].to_owned()),
        };
        let mut s = head;
        for (_, t) in appended {
            if !s.is_empty() && !s.ends_with(' ') {
                s.push(' ');
            }
            s.push_str(&t);
        }
        s.push_str(&tail);
        out = s;
    }
    out.push_str(eol);
    out
}

/// Sets the checkbox status character.
pub fn set_status(line: &str, status: char) -> String {
    match checkbox(line) {
        Some((at, _)) => {
            let old = line[at..].chars().next().map_or(1, char::len_utf8);
            let mut out = line.to_owned();
            out.replace_range(at..at + old, &status.to_string());
            out
        }
        None => line.to_owned(),
    }
}

/// The line without its line break, and the line break.
pub fn split_eol(line: &str) -> (&str, &str) {
    if let Some(s) = line.strip_suffix("\r\n") {
        (s, "\r\n")
    } else if let Some(s) = line.strip_suffix('\n') {
        (s, "\n")
    } else {
        (line, "")
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reads_tasks_emoji() {
        let t = parse_line("- [ ] Read chapter 3 #school ⏫ 🔁 every week ➕ 2026-10-01 🛫 2026-10-20 ⏳ 2026-10-24 📅 2026-10-25 (@2026-10-25 09:00 Europe/Amsterdam) ^abc12").unwrap();
        assert_eq!(t.description, "Read chapter 3 #school");
        assert_eq!(t.tags, ["school"]);
        assert_eq!(t.priority(), 2);
        assert_eq!(t.value(FieldKey::Recurrence).as_deref(), Some("every week"));
        assert_eq!(t.value(FieldKey::Created).as_deref(), Some("2026-10-01"));
        assert_eq!(t.value(FieldKey::Start).as_deref(), Some("2026-10-20"));
        assert_eq!(t.value(FieldKey::Scheduled).as_deref(), Some("2026-10-24"));
        assert_eq!(t.value(FieldKey::Due).as_deref(), Some("2026-10-25"));
        assert_eq!(
            t.value(FieldKey::Reminder).as_deref(),
            Some("2026-10-25 09:00 Europe/Amsterdam")
        );
        assert!(!t.done());
        let d = parse_line("  * [x] Done thing ✅ 2026-10-26").unwrap();
        assert!(d.done());
        assert_eq!(d.value(FieldKey::Done).as_deref(), Some("2026-10-26"));
        assert!(parse_line("- not a task").is_none());
        assert!(parse_line("- [ ]no space").is_none());
        assert!(parse_line("1. [ ] numbered").is_some());
        assert!(parse_line("> - [ ] quoted").is_some());
    }

    #[test]
    fn reads_dataview() {
        let t = parse_line("- [ ] Call [due:: 2026-10-25] (priority:: high) [repeat:: every day] [completion:: 2026-10-20]").unwrap();
        assert_eq!(t.description, "Call");
        assert_eq!(t.value(FieldKey::Due).as_deref(), Some("2026-10-25"));
        assert_eq!(t.priority(), 2);
        assert_eq!(t.value(FieldKey::Recurrence).as_deref(), Some("every day"));
        assert_eq!(t.value(FieldKey::Done).as_deref(), Some("2026-10-20"));
    }

    #[test]
    fn round_trips() {
        for line in [
            "- [ ] Read ⏫ 🔁 every week 📅 2026-10-25",
            "- [ ] Call [due:: 2026-10-25] [priority:: high]",
            "- [x] Old ✅ 2026-10-01 ^id-1",
            "    - [ ] Nested (@2026-10-25 09:00)\r\n",
        ] {
            let t = parse_line(line).unwrap();
            let same: Vec<(FieldKey, Option<String>)> = t
                .fields
                .iter()
                .map(|f| (f.key, Some(f.value.clone())))
                .collect();
            assert_eq!(set_fields(line, &same, false), line);
        }
        let line = "- [ ] Read ⏫ 📅 2026-10-25 ^blk";
        assert_eq!(
            set_fields(
                line,
                &[
                    (FieldKey::Due, Some("2026-11-01".into())),
                    (FieldKey::Priority, None),
                    (FieldKey::Scheduled, Some("2026-10-30".into())),
                    (FieldKey::Reminder, Some("2026-10-30 08:00".into())),
                ],
                false
            ),
            "- [ ] Read 📅 2026-11-01 ⏳ 2026-10-30 (@2026-10-30 08:00) ^blk"
        );
        assert_eq!(
            set_fields(
                "- [ ] Call [due:: 2026-10-25]",
                &[(FieldKey::Priority, Some("⏫".into()))],
                false
            ),
            "- [ ] Call [due:: 2026-10-25] [priority:: high]"
        );
        assert_eq!(
            set_fields(
                "- [ ] Plain",
                &[(FieldKey::Priority, Some("🔼".into()))],
                false
            ),
            "- [ ] Plain 🔼"
        );
        assert_eq!(
            set_fields(
                "- [ ] Plain",
                &[(FieldKey::Due, Some("2026-10-25".into()))],
                true
            ),
            "- [ ] Plain [due:: 2026-10-25]"
        );
        assert_eq!(set_status("- [ ] a", 'x'), "- [x] a");
        assert_eq!(field_ranges("- [ ] a 📅 2026-10-25").len(), 1);
    }
}
