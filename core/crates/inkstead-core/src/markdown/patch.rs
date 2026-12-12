// SPDX-License-Identifier: GPL-3.0-or-later

//! Minimal edits to YAML (MD-10 step 6): changing one key rewrites only
//! that key's lines; comments, order and formatting of the other lines stay
//! as they are. Used for note properties (front matter), database views
//! (`.base` files) and template insertion.

use super::props::front_matter;

/// A YAML value to write.
#[derive(Clone, Debug, PartialEq)]
pub enum YamlValue {
    /// A scalar, written plain when that reads back the same, quoted
    /// otherwise.
    Scalar(String),
    /// A block list (`- a`).
    List(Vec<String>),
}

impl YamlValue {
    /// A value from an app: a JSON array becomes a list, anything else a
    /// scalar.
    pub fn from_input(value: &str) -> YamlValue {
        let t = value.trim();
        if t.starts_with('[')
            && let Ok(serde_json::Value::Array(items)) =
                serde_json::from_str::<serde_json::Value>(t)
        {
            return YamlValue::List(
                items
                    .into_iter()
                    .map(|v| match v {
                        serde_json::Value::String(s) => s,
                        other => other.to_string(),
                    })
                    .collect(),
            );
        }
        YamlValue::Scalar(value.to_owned())
    }
}

/// A scalar as YAML: plain when safe, otherwise in double quotes.
pub fn scalar(s: &str) -> String {
    let needs_quotes = s.is_empty()
        || s != s.trim()
        || s.starts_with([
            '-', '?', ':', ',', '[', ']', '{', '}', '#', '&', '*', '!', '|', '>', '\'', '"', '%',
            '@', '`',
        ])
        || s.contains(": ")
        || s.contains(" #")
        || s.ends_with(':')
        || s.contains('\n')
        || s.contains('\t');
    let reserved = matches!(
        s.to_ascii_lowercase().as_str(),
        "null" | "~" | "yes" | "no" | "on" | "off"
    );
    let is_link = s.starts_with("[[");
    if (needs_quotes || reserved || is_link) && !is_plain_number_or_bool(s) {
        let mut out = String::from("\"");
        for c in s.chars() {
            match c {
                '"' => out.push_str("\\\""),
                '\\' => out.push_str("\\\\"),
                '\n' => out.push_str("\\n"),
                '\t' => out.push_str("\\t"),
                c => out.push(c),
            }
        }
        out.push('"');
        out
    } else {
        s.to_owned()
    }
}

fn is_plain_number_or_bool(s: &str) -> bool {
    s == "true" || s == "false" || (s.parse::<f64>().is_ok() && s.trim() == s && !s.is_empty())
}

/// The key a YAML line starts, when it is a top-level `key:` line.
pub(crate) fn top_key(line: &str) -> Option<String> {
    if line.starts_with([' ', '\t', '#', '-']) || line.trim().is_empty() {
        return None;
    }
    let (key, rest) = if let Some(q) = line.strip_prefix('"') {
        let end = q.find('"')?;
        (q[..end].to_owned(), &q[end + 1..])
    } else if let Some(q) = line.strip_prefix('\'') {
        let end = q.find('\'')?;
        (q[..end].to_owned(), &q[end + 1..])
    } else {
        let colon = line.find(':')?;
        (line[..colon].trim_end().to_owned(), &line[colon..])
    };
    let rest = rest.trim_start();
    if !rest.starts_with(':') {
        return None;
    }
    let after = &rest[1..];
    if !(after.is_empty() || after.starts_with([' ', '\t', '\r'])) {
        return None;
    }
    Some(key)
}

/// Byte ranges of each top-level key's lines (the key line and the lines
/// below it that belong to it) in a YAML text.
pub(crate) fn key_spans(yaml: &str) -> Vec<(String, std::ops::Range<usize>)> {
    let mut out: Vec<(String, std::ops::Range<usize>)> = Vec::new();
    let mut pos = 0;
    for line in yaml.split_inclusive('\n') {
        let bare = line.trim_end_matches(['\n', '\r']);
        if let Some(key) = top_key(bare) {
            out.push((key, pos..pos + line.len()));
        } else if let Some(last) = out.last_mut() {
            last.1.end = pos + line.len();
        }
        pos += line.len();
    }
    // A key's lines do not end in blank lines or comments that come before
    // the next key.
    for (_, range) in &mut out {
        let mut text = &yaml[range.clone()];
        loop {
            let trimmed = text.strip_suffix('\n').unwrap_or(text);
            let trimmed = trimmed.strip_suffix('\r').unwrap_or(trimmed);
            let last_start = trimmed.rfind('\n').map_or(0, |i| i + 1);
            let last = &trimmed[last_start..];
            if last_start > 0 && (last.trim().is_empty() || last.trim_start().starts_with('#')) {
                let cut = range.start + last_start;
                range.end = cut;
                text = &yaml[range.clone()];
            } else {
                break;
            }
        }
    }
    out
}

fn render_key(key: &str, value: &YamlValue, newline: &str) -> String {
    let k = if top_key(&format!("{key}:")).as_deref() == Some(key) && !key.contains('"') {
        key.to_owned()
    } else {
        format!("\"{}\"", key.replace('"', "\\\""))
    };
    match value {
        YamlValue::Scalar(s) if s.is_empty() => format!("{k}:{newline}"),
        YamlValue::Scalar(s) => format!("{k}: {}{newline}", scalar(s)),
        YamlValue::List(items) if items.is_empty() => format!("{k}: []{newline}"),
        YamlValue::List(items) => {
            let mut out = format!("{k}:{newline}");
            for item in items {
                out.push_str(&format!("  - {}{newline}", scalar(item)));
            }
            out
        }
    }
}

fn newline_of(text: &str) -> &'static str {
    if text.contains("\r\n") { "\r\n" } else { "\n" }
}

/// Sets `key` in a YAML document, replacing only its lines; a new key goes
/// at the end. `None` removes the key.
pub fn set_yaml_key(yaml: &str, key: &str, value: Option<&YamlValue>) -> String {
    let nl = newline_of(yaml);
    let spans = key_spans(yaml);
    match spans.iter().find(|(k, _)| k == key) {
        Some((_, range)) => {
            let mut out = String::with_capacity(yaml.len() + 32);
            out.push_str(&yaml[..range.start]);
            if let Some(v) = value {
                out.push_str(&render_key(key, v, nl));
            }
            out.push_str(&yaml[range.end..]);
            out
        }
        None => match value {
            Some(v) => {
                let mut out = yaml.to_owned();
                if !out.is_empty() && !out.ends_with('\n') {
                    out.push_str(nl);
                }
                out.push_str(&render_key(key, v, nl));
                out
            }
            None => yaml.to_owned(),
        },
    }
}

/// Sets a property in a note's front matter, creating the front matter
/// when there is none. `None` removes the property.
pub fn set_property(text: &str, key: &str, value: Option<&YamlValue>) -> String {
    let nl = newline_of(text);
    match front_matter(text) {
        Some((yaml, _)) => {
            // An empty YAML slice has no newline of its own to infer.
            let new_yaml = if yaml.is_empty() {
                value.map_or_else(String::new, |v| render_key(key, v, nl))
            } else {
                set_yaml_key(&text[yaml.clone()], key, value)
            };
            format!("{}{}{}", &text[..yaml.start], new_yaml, &text[yaml.end..])
        }
        None => match value {
            Some(v) => format!("---{nl}{}---{nl}{text}", render_key(key, v, nl)),
            None => text.to_owned(),
        },
    }
}

/// The raw lines of each top-level key of a note's front matter.
pub fn property_lines(text: &str) -> Vec<(String, String)> {
    match front_matter(text) {
        Some((yaml, _)) => {
            let y = &text[yaml];
            key_spans(y)
                .into_iter()
                .map(|(k, r)| (k, y[r].to_owned()))
                .collect()
        }
        None => Vec::new(),
    }
}

/// Merges the front matter of `incoming` into `text` (template insertion,
/// MD-11): keys `text` lacks are added with their lines as written; for
/// `tags` and `aliases` the values are joined.
pub fn merge_front_matter(text: &str, incoming: &str) -> String {
    let theirs = property_lines(incoming);
    if theirs.is_empty() {
        return text.to_owned();
    }
    let nl = newline_of(text);
    let mut out = text.to_owned();
    if front_matter(&out).is_none() {
        out = format!("---{nl}---{nl}{out}");
    }
    let ours: Vec<String> = property_lines(&out).into_iter().map(|(k, _)| k).collect();
    for (key, lines) in theirs {
        if !ours.contains(&key) {
            let Some((yaml, _)) = front_matter(&out) else {
                break;
            };
            let mut lines = lines;
            if !lines.ends_with('\n') {
                lines.push_str(nl);
            }
            out.insert_str(yaml.end, &lines);
        } else if key == "tags" || key == "aliases" {
            let mine = super::props::properties(&out)
                .into_iter()
                .find(|p| p.key == key)
                .map(|p| p.value)
                .unwrap_or_default();
            let other = super::props::properties(incoming)
                .into_iter()
                .find(|p| p.key == key)
                .map(|p| p.value)
                .unwrap_or_default();
            let mut all = as_list(&mine);
            for v in as_list(&other) {
                if !all.contains(&v) {
                    all.push(v);
                }
            }
            out = set_property(&out, &key, Some(&YamlValue::List(all)));
        }
    }
    out
}

fn as_list(value: &str) -> Vec<String> {
    match serde_json::from_str::<serde_json::Value>(value) {
        Ok(serde_json::Value::Array(items)) => items
            .into_iter()
            .map(|v| match v {
                serde_json::Value::String(s) => s,
                other => other.to_string(),
            })
            .collect(),
        _ => value
            .split(',')
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
            .collect(),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn changes_only_one_key() {
        let text = "---\n# a comment\ntitle:   Cells   # keep\nstatus: draft\ntags:\n  - a\n  - b\n\n# trailing\nx: 1\n---\nBody\n";
        let out = set_property(text, "status", Some(&YamlValue::Scalar("read".into())));
        assert_eq!(out, text.replace("status: draft", "status: read"));
        let out = set_property(text, "tags", Some(&YamlValue::List(vec!["c".into()])));
        assert_eq!(
            out,
            "---\n# a comment\ntitle:   Cells   # keep\nstatus: draft\ntags:\n  - c\n\n# trailing\nx: 1\n---\nBody\n"
        );
        let out = set_property(text, "new", Some(&YamlValue::Scalar("2026-10-25".into())));
        assert!(out.contains("x: 1\nnew: 2026-10-25\n---\n"));
        let out = set_property(text, "x", None);
        assert!(!out.contains("x: 1"));
        assert!(out.contains("# trailing\n---"));
        let none = set_property("Body\n", "status", Some(&YamlValue::Scalar("a: b".into())));
        assert_eq!(none, "---\nstatus: \"a: b\"\n---\nBody\n");
        let crlf = set_property(
            "---\r\na: 1\r\n---\r\n",
            "b",
            Some(&YamlValue::Scalar("2".into())),
        );
        assert_eq!(crlf, "---\r\na: 1\r\nb: 2\r\n---\r\n");
    }

    #[test]
    fn scalars() {
        assert_eq!(scalar("plain text"), "plain text");
        assert_eq!(scalar("2026-10-25"), "2026-10-25");
        assert_eq!(scalar("[[Note]]"), "\"[[Note]]\"");
        assert_eq!(scalar("yes"), "\"yes\"");
        assert_eq!(scalar("12"), "12");
        assert_eq!(scalar("ملاحظة"), "ملاحظة");
        assert_eq!(scalar("a \"b\""), "a \"b\"");
        assert_eq!(scalar("#tag"), "\"#tag\"");
        assert_eq!(
            YamlValue::from_input("[\"a\",\"b\"]"),
            YamlValue::List(vec!["a".into(), "b".into()])
        );
    }

    #[test]
    fn merges_template_properties() {
        let note = "---\ntags: [a]\ntitle: X\n---\nText\n";
        let tpl = "---\ntags: [b, a]\ntype: daily\ntitle: Y\n---\n";
        let out = merge_front_matter(note, tpl);
        assert!(out.contains("title: X"));
        assert!(out.contains("type: daily"));
        assert!(out.contains("tags:\n  - a\n  - b\n"));
        assert_eq!(
            merge_front_matter("Text\n", "---\na: 1\n---\n"),
            "---\na: 1\n---\nText\n"
        );
    }
}
