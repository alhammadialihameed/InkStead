// SPDX-License-Identifier: GPL-3.0-or-later

//! Callout types (MD-16): the Obsidian set with its aliases, GitHub alerts
//! (case does not matter), colors from the metadata after `|`, and custom
//! types from the library settings (`markdown.callouts`).

use serde::{Deserialize, Serialize};

/// One callout type. `icon` is a neutral symbol name (Lucide naming, as in
/// Obsidian); each app maps it to SF Symbols, Material Symbols or HarmonyOS
/// symbols. `color` is `#RRGGBB`.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct CalloutType {
    pub name: String,
    #[serde(default)]
    pub aliases: Vec<String>,
    #[serde(default)]
    pub icon: String,
    #[serde(default)]
    pub color: String,
}

const BLUE: &str = "#086DDD";
const CYAN: &str = "#00BFBC";
const GREEN: &str = "#08B94E";
const ORANGE: &str = "#EC7500";
const RED: &str = "#E93147";
const PURPLE: &str = "#7852EE";
const GRAY: &str = "#9E9E9E";

/// The built-in types, in Obsidian's order: (name, aliases, icon, color).
const BUILTIN: &[(&str, &[&str], &str, &str)] = &[
    ("note", &[], "pencil", BLUE),
    ("abstract", &["summary", "tldr"], "clipboard-list", CYAN),
    ("info", &[], "info", BLUE),
    ("todo", &[], "circle-check", BLUE),
    ("tip", &["hint", "important"], "flame", CYAN),
    ("success", &["check", "done"], "check", GREEN),
    ("question", &["help", "faq"], "circle-help", ORANGE),
    (
        "warning",
        &["caution", "attention"],
        "triangle-alert",
        ORANGE,
    ),
    ("failure", &["fail", "missing"], "x", RED),
    ("danger", &["error"], "zap", RED),
    ("bug", &[], "bug", RED),
    ("example", &[], "list", PURPLE),
    ("quote", &["cite"], "quote", GRAY),
];

/// Color names allowed as metadata (`[!note|yellow]`).
const COLOR_NAMES: &[(&str, &str)] = &[
    ("red", RED),
    ("orange", ORANGE),
    ("yellow", "#E0AC00"),
    ("green", GREEN),
    ("cyan", CYAN),
    ("blue", BLUE),
    ("purple", PURPLE),
    ("pink", "#D53984"),
    ("gray", GRAY),
    ("grey", GRAY),
];

/// The built-in types.
pub fn builtin_types() -> Vec<CalloutType> {
    BUILTIN
        .iter()
        .map(|(name, aliases, icon, color)| CalloutType {
            name: (*name).to_owned(),
            aliases: aliases.iter().map(|a| (*a).to_owned()).collect(),
            icon: (*icon).to_owned(),
            color: (*color).to_owned(),
        })
        .collect()
}

/// Custom types from their JSON (an array of `CalloutType`). Invalid JSON
/// or entries without a name are left out.
pub fn parse_custom(json: &str) -> Vec<CalloutType> {
    let Ok(list) = serde_json::from_str::<Vec<serde_json::Value>>(json) else {
        return Vec::new();
    };
    list.into_iter()
        .filter_map(|v| serde_json::from_value::<CalloutType>(v).ok())
        .map(|mut t| {
            t.name = t.name.trim().to_lowercase();
            t.aliases = t
                .aliases
                .iter()
                .map(|a| a.trim().to_lowercase())
                .filter(|a| !a.is_empty())
                .collect();
            if t.icon.is_empty() {
                t.icon = "pencil".to_owned();
            }
            if parse_hex(&t.color).is_none() {
                t.color = color_name(&t.color).unwrap_or(BLUE).to_owned();
            }
            t
        })
        .filter(|t| !t.name.is_empty())
        .collect()
}

fn parse_hex(s: &str) -> Option<()> {
    let h = s.strip_prefix('#')?;
    (h.len() == 6 && h.bytes().all(|b| b.is_ascii_hexdigit())).then_some(())
}

/// The hex color of a color name, as used in metadata.
pub fn color_name(name: &str) -> Option<&'static str> {
    let n = name.trim().to_lowercase();
    COLOR_NAMES.iter().find(|(k, _)| *k == n).map(|(_, v)| *v)
}

/// A callout as resolved for display.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Resolved {
    /// The canonical type name (`summary` gives `abstract`); an unknown
    /// type keeps its own name (lowercase) and shows as `note`.
    pub name: String,
    pub known: bool,
    pub icon: String,
    /// The type's color, or the metadata color when that names one.
    pub color: String,
    /// The title Obsidian shows when the callout has none: the type as
    /// written, with `-` as spaces and the first letter upper case.
    pub default_title: String,
}

/// Resolves a type as written (any case) with its metadata, against the
/// built-in types and `custom` (custom types win over built-ins).
pub fn resolve(written: &str, metadata: Option<&str>, custom: &[CalloutType]) -> Resolved {
    let lower = written.trim().to_lowercase();
    let builtin = builtin_types();
    let found = custom
        .iter()
        .chain(builtin.iter())
        .find(|t| t.name == lower || t.aliases.contains(&lower));
    let (name, known, icon, mut color) = match found {
        Some(t) => (t.name.clone(), true, t.icon.clone(), t.color.clone()),
        None => (lower.clone(), false, "pencil".to_owned(), BLUE.to_owned()),
    };
    if let Some(meta) = metadata {
        for part in meta.split(['|', ' ', ',']) {
            if let Some(c) = color_name(part) {
                color = c.to_owned();
                break;
            }
        }
    }
    Resolved {
        name,
        known,
        icon,
        color,
        default_title: default_title(written.trim()),
    }
}

/// Obsidian's title for a callout without one.
pub fn default_title(written: &str) -> String {
    let spaced = written.replace('-', " ").to_lowercase();
    let mut chars = spaced.chars();
    match chars.next() {
        Some(first) => first.to_uppercase().collect::<String>() + chars.as_str(),
        None => String::new(),
    }
}

/// The parts of a callout's first line after the quote markers:
/// `[!type|meta]+ Title` gives (type, metadata, fold, title).
pub fn parse_header(line: &str) -> Option<(String, Option<String>, i8, String)> {
    let rest = line.trim_start().strip_prefix("[!")?;
    let close = rest.find(']')?;
    let inner = &rest[..close];
    if inner.is_empty() || inner.contains('[') {
        return None;
    }
    let (kind, meta) = match inner.split_once('|') {
        Some((k, m)) => (k.trim(), Some(m.trim().to_owned())),
        None => (inner.trim(), None),
    };
    if kind.is_empty() || kind.chars().any(char::is_whitespace) {
        return None;
    }
    let after = &rest[close + 1..];
    let (fold, title) = match after.chars().next() {
        Some('+') => (1, &after[1..]),
        Some('-') => (-1, &after[1..]),
        _ => (0, after),
    };
    Some((kind.to_owned(), meta, fold, title.trim().to_owned()))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn every_type_and_alias_resolves() {
        let expect: &[(&str, &str)] = &[
            ("note", "note"),
            ("abstract", "abstract"),
            ("summary", "abstract"),
            ("tldr", "abstract"),
            ("info", "info"),
            ("todo", "todo"),
            ("tip", "tip"),
            ("hint", "tip"),
            ("important", "tip"),
            ("success", "success"),
            ("check", "success"),
            ("done", "success"),
            ("question", "question"),
            ("help", "question"),
            ("faq", "question"),
            ("warning", "warning"),
            ("caution", "warning"),
            ("attention", "warning"),
            ("failure", "failure"),
            ("fail", "failure"),
            ("missing", "failure"),
            ("danger", "danger"),
            ("error", "danger"),
            ("bug", "bug"),
            ("example", "example"),
            ("quote", "quote"),
            ("cite", "quote"),
            // GitHub alerts.
            ("NOTE", "note"),
            ("TIP", "tip"),
            ("IMPORTANT", "tip"),
            ("WARNING", "warning"),
            ("CAUTION", "warning"),
        ];
        for (written, canonical) in expect {
            let r = resolve(written, None, &[]);
            assert!(r.known, "{written}");
            assert_eq!(r.name, *canonical, "{written}");
            assert!(!r.icon.is_empty() && r.color.starts_with('#'));
        }
        let unknown = resolve("my-thing", None, &[]);
        assert!(!unknown.known);
        assert_eq!(unknown.name, "my-thing");
        assert_eq!(unknown.default_title, "My thing");
        assert_eq!(resolve("note", Some("yellow"), &[]).color, "#E0AC00");
        assert_eq!(resolve("note", Some("wide"), &[]).color, BLUE);
    }

    #[test]
    fn headers_and_fold_states() {
        assert_eq!(
            parse_header("[!tip] Custom title"),
            Some(("tip".into(), None, 0, "Custom title".into()))
        );
        assert_eq!(
            parse_header("[!warning]- Collapsed"),
            Some(("warning".into(), None, -1, "Collapsed".into()))
        );
        assert_eq!(
            parse_header("[!note|yellow]+"),
            Some(("note".into(), Some("yellow".into()), 1, String::new()))
        );
        assert_eq!(parse_header("[!] x"), None);
        assert_eq!(parse_header("plain"), None);
    }

    #[test]
    fn custom_types() {
        let custom = parse_custom(
            r##"[{"name":"Recipe","aliases":["Dish"],"icon":"chef-hat","color":"green"},{"bad":1}]"##,
        );
        assert_eq!(custom.len(), 1);
        let r = resolve("dish", None, &custom);
        assert!(r.known);
        assert_eq!((r.name.as_str(), r.color.as_str()), ("recipe", GREEN));
        assert!(parse_custom("not json").is_empty());
    }
}
