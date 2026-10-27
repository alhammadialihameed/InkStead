// SPDX-License-Identifier: GPL-3.0-or-later

//! todo.txt (LRN-13): parsing, highlighting, adding, completing (with
//! `rec:` recurrence the way Simpletask does it) and archiving to
//! `done.txt`. Line breaks (LF or CRLF) and a byte order mark are kept.

use chrono::{Datelike, Duration, Months, NaiveDate, Weekday};

use crate::text::Utf16Map;

/// A highlighted range in a todo.txt or calendar.txt file.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct TxtSpan {
    /// UTF-16 offsets.
    pub start: u32,
    pub end: u32,
    /// `priority`, `project`, `context`, `keyvalue`, `date`, `due`,
    /// `overdue`, `done`, `time`, `place`, `tag`, `today`, `weekend`,
    /// `past` or `week`.
    pub kind: String,
    /// For `priority`: 1 for (A), 2 for (B), ...
    pub level: u8,
}

/// One todo.txt line.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct TodoTask {
    pub done: bool,
    pub priority: Option<char>,
    pub completed: Option<String>,
    pub created: Option<String>,
    /// The text after the dates.
    pub text: String,
    pub projects: Vec<String>,
    pub contexts: Vec<String>,
    /// `key:value` pairs, in order.
    pub keys: Vec<(String, String)>,
}

impl TodoTask {
    pub fn key(&self, k: &str) -> Option<&str> {
        self.keys
            .iter()
            .find(|(key, _)| key == k)
            .map(|(_, v)| v.as_str())
    }

    /// Priority 1..5 for the Tasks screen: (A) 1, (B) 2, (C) 3, (D) 4,
    /// anything lower 5.
    pub fn level(&self) -> u8 {
        let p = self.priority.or_else(|| {
            self.key("pri")
                .and_then(|v| v.chars().next())
                .filter(char::is_ascii_uppercase)
        });
        match p {
            Some(c) => ((c as u8 - b'A') + 1).min(5),
            None => 0,
        }
    }

    /// The text without `key:value` pairs.
    pub fn description(&self) -> String {
        self.text
            .split_whitespace()
            .filter(|w| !is_key_value(w))
            .collect::<Vec<_>>()
            .join(" ")
    }
}

fn is_date(s: &str) -> bool {
    s.len() == 10 && NaiveDate::parse_from_str(s, "%Y-%m-%d").is_ok()
}

fn is_key_value(w: &str) -> bool {
    match w.split_once(':') {
        Some((k, v)) => {
            !k.is_empty()
                && !v.is_empty()
                && !v.starts_with('/')
                && k.chars()
                    .all(|c| c.is_alphanumeric() || c == '_' || c == '-')
        }
        None => false,
    }
}

/// Parses one line (without its line break).
pub fn parse(line: &str) -> Option<TodoTask> {
    let line = line.trim_start_matches('\u{FEFF}');
    if line.trim().is_empty() {
        return None;
    }
    let mut t = TodoTask::default();
    let mut rest = line;
    if let Some(r) = rest.strip_prefix("x ") {
        t.done = true;
        rest = r;
        if rest.get(..10).is_some_and(is_date) {
            t.completed = Some(rest[..10].to_owned());
            rest = rest[10..].trim_start_matches(' ');
        }
    } else {
        let b = rest.as_bytes();
        if b.len() >= 4 && b[0] == b'(' && b[1].is_ascii_uppercase() && b[2] == b')' && b[3] == b' '
        {
            t.priority = Some(b[1] as char);
            rest = &rest[4..];
        }
    }
    if rest.get(..10).is_some_and(is_date) && (rest.len() == 10 || rest.as_bytes()[10] == b' ') {
        t.created = Some(rest[..10].to_owned());
        rest = rest[10..].trim_start_matches(' ');
    }
    t.text = rest.to_owned();
    for w in rest.split_whitespace() {
        if let Some(p) = w.strip_prefix('+').filter(|p| !p.is_empty()) {
            t.projects.push(p.to_owned());
        } else if let Some(c) = w.strip_prefix('@').filter(|c| !c.is_empty()) {
            t.contexts.push(c.to_owned());
        } else if is_key_value(w)
            && let Some((k, v)) = w.split_once(':')
        {
            t.keys.push((k.to_owned(), v.to_owned()));
        }
    }
    Some(t)
}

/// Highlighting for a todo.txt text; `today` is `YYYY-MM-DD`.
pub fn todo_spans(text: &str, today: &str) -> Vec<TxtSpan> {
    let map = Utf16Map::new(text);
    let mut out = Vec::new();
    let mut push = |s: usize, e: usize, kind: &str, level: u8| {
        out.push(TxtSpan {
            start: map.at(s),
            end: map.at(e),
            kind: kind.to_owned(),
            level,
        });
    };
    let mut pos = 0;
    for raw in text.split_inclusive('\n') {
        let line = raw.trim_end_matches(['\n', '\r']);
        let bom = if pos == 0 && line.starts_with('\u{FEFF}') {
            3
        } else {
            0
        };
        let body = &line[bom..];
        let base = pos + bom;
        if let Some(t) = parse(body) {
            if t.done {
                push(base, base + body.len(), "done", 0);
            }
            if let Some(p) = t.priority {
                push(base, base + 3, "priority", (p as u8 - b'A') + 1);
            }
            let mut off = 0;
            for w in body.split(' ') {
                let s = base + off;
                let e = s + w.len();
                off += w.len() + 1;
                if w.is_empty() {
                    continue;
                }
                if w.starts_with('+') && w.len() > 1 {
                    push(s, e, "project", 0);
                } else if w.starts_with('@') && w.len() > 1 {
                    push(s, e, "context", 0);
                } else if is_date(w) {
                    push(s, e, "date", 0);
                } else if is_key_value(w) {
                    let (k, v) = w.split_once(':').unwrap_or((w, ""));
                    let kind = if k == "due" && is_date(v) {
                        if !t.done && v < today {
                            "overdue"
                        } else {
                            "due"
                        }
                    } else {
                        "keyvalue"
                    };
                    push(s, e, kind, 0);
                }
            }
        }
        pos += raw.len();
    }
    out.sort_by(|a, b| a.start.cmp(&b.start).then(b.end.cmp(&a.end)));
    out
}

/// Adds a business-day, day, week, month or year interval (`3d`, `+1w`).
fn add_interval(date: NaiveDate, rule: &str) -> Option<NaiveDate> {
    let rule = rule.trim_start_matches('+');
    let unit = rule.chars().last()?;
    let n: u32 = if rule.len() == 1 {
        1
    } else {
        rule[..rule.len() - 1].parse().ok()?
    };
    match unit.to_ascii_lowercase() {
        'd' => date.checked_add_signed(Duration::days(i64::from(n))),
        'w' => date.checked_add_signed(Duration::weeks(i64::from(n))),
        'm' => date.checked_add_months(Months::new(n)),
        'y' => date.checked_add_months(Months::new(12 * n)),
        'b' => {
            let mut d = date;
            let mut left = n;
            while left > 0 {
                d = d.succ_opt()?;
                if !matches!(d.weekday(), Weekday::Sat | Weekday::Sun) {
                    left -= 1;
                }
            }
            Some(d)
        }
        _ => None,
    }
}

fn replace_key(text: &str, key: &str, value: &str) -> String {
    text.split(' ')
        .map(|w| match w.split_once(':') {
            Some((k, _)) if k == key && is_key_value(w) => format!("{key}:{value}"),
            _ => w.to_owned(),
        })
        .collect::<Vec<_>>()
        .join(" ")
}

/// Completes a line: `x <today> [<created>] <text> [pri:X]`. With `rec:`
/// the second value is the next task, to append at the end of the file.
pub fn complete(line: &str, today: &str) -> (String, Option<String>) {
    let Some(t) = parse(line) else {
        return (line.to_owned(), None);
    };
    if t.done {
        return (line.to_owned(), None);
    }
    let mut done = format!("x {today} ");
    if let Some(c) = &t.created {
        done.push_str(c);
        done.push(' ');
    }
    done.push_str(&t.text);
    if let Some(p) = t.priority {
        done.push_str(&format!(" pri:{p}"));
    }
    let next = t.key("rec").and_then(|rule| {
        let strict = rule.starts_with('+');
        let today_d = NaiveDate::parse_from_str(today, "%Y-%m-%d").ok()?;
        let mut text = t.text.clone();
        for key in ["due", "t"] {
            if let Some(v) = t.key(key)
                && let Ok(d) = NaiveDate::parse_from_str(v, "%Y-%m-%d")
            {
                let from = if strict { d } else { today_d };
                let nd = add_interval(from, rule)?;
                text = replace_key(&text, key, &nd.format("%Y-%m-%d").to_string());
            }
        }
        let mut out = String::new();
        if let Some(p) = t.priority {
            out.push_str(&format!("({p}) "));
        }
        if t.created.is_some() {
            out.push_str(today);
            out.push(' ');
        }
        out.push_str(&text);
        Some(out)
    });
    (done, next)
}

/// Undoes a completion: the `x` and dates go, `pri:X` becomes `(X)`.
pub fn uncomplete(line: &str) -> String {
    let Some(t) = parse(line) else {
        return line.to_owned();
    };
    if !t.done {
        return line.to_owned();
    }
    let mut out = String::new();
    let pri = t.key("pri").filter(|p| p.len() == 1).map(str::to_owned);
    let mut text = t.text.clone();
    if let Some(p) = &pri {
        out.push_str(&format!("({p}) "));
        text = text
            .split(' ')
            .filter(|w| *w != format!("pri:{p}"))
            .collect::<Vec<_>>()
            .join(" ");
    }
    if let Some(c) = &t.created {
        out.push_str(c);
        out.push(' ');
    }
    out.push_str(&text);
    out
}

/// A new line for `text`: a creation date after the priority, when
/// `with_date`.
pub fn new_line(text: &str, today: &str, with_date: bool) -> String {
    let text = text.trim();
    let (prio, rest) = {
        let b = text.as_bytes();
        if b.len() >= 4 && b[0] == b'(' && b[1].is_ascii_uppercase() && b[2] == b')' && b[3] == b' '
        {
            (&text[..4], text[4..].trim_start())
        } else {
            ("", text)
        }
    };
    let has_date = rest.get(..10).is_some_and(is_date);
    if with_date && !has_date && !text.starts_with("x ") {
        format!("{prio}{today} {rest}")
    } else {
        text.to_owned()
    }
}

/// The text's line break: CRLF when the file uses it.
pub fn newline_of(text: &str) -> &'static str {
    if text.contains("\r\n") { "\r\n" } else { "\n" }
}

/// Appends a line, keeping the file's line break and a final break when
/// the file had one (or was empty).
pub fn append_line(text: &str, line: &str) -> String {
    let nl = newline_of(text);
    let mut out = text.to_owned();
    let content = out.trim_start_matches('\u{FEFF}');
    if !content.is_empty() && !out.ends_with('\n') {
        out.push_str(nl);
    }
    out.push_str(line);
    out.push_str(nl);
    out
}

/// Lines with their byte ranges (line break excluded).
pub fn lines(text: &str) -> Vec<std::ops::Range<usize>> {
    let mut out = Vec::new();
    let mut pos = 0;
    for raw in text.split_inclusive('\n') {
        let body = raw.trim_end_matches(['\n', '\r']);
        out.push(pos..pos + body.len());
        pos += raw.len();
    }
    out
}

/// Completes line `index` of a file's text. Returns the new text, or
/// `None` when that line is not an open task.
pub fn complete_in(text: &str, index: usize, today: &str) -> Option<String> {
    let ranges = lines(text);
    let r = ranges.get(index)?.clone();
    let bom = if r.start == 0 && text.starts_with('\u{FEFF}') {
        3
    } else {
        0
    };
    let line = &text[r.start + bom..r.end];
    let t = parse(line)?;
    if t.done {
        return None;
    }
    let (done, next) = complete(line, today);
    let mut out = String::with_capacity(text.len() + 64);
    out.push_str(&text[..r.start + bom]);
    out.push_str(&done);
    out.push_str(&text[r.end..]);
    if let Some(n) = next {
        out = append_line(&out, &n);
    }
    Some(out)
}

/// Moves completed tasks to `done`: returns (new todo text, new done text,
/// how many moved).
pub fn archive(todo: &str, done: &str) -> (String, String, u32) {
    let nl = newline_of(todo);
    let mut kept = String::new();
    let mut moved = done.to_owned();
    let mut count = 0;
    for (i, raw) in todo.split_inclusive('\n').enumerate() {
        let line = raw.trim_end_matches(['\n', '\r']);
        let body = if i == 0 {
            line.trim_start_matches('\u{FEFF}')
        } else {
            line
        };
        if parse(body).is_some_and(|t| t.done) {
            moved = append_line(&moved, body);
            count += 1;
            if i == 0 && line.starts_with('\u{FEFF}') {
                kept.push('\u{FEFF}');
            }
        } else {
            kept.push_str(raw);
        }
    }
    let _ = nl;
    (kept, moved, count)
}

#[cfg(test)]
mod tests;
