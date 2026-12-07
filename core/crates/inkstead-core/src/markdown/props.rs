// SPDX-License-Identifier: GPL-3.0-or-later

//! YAML front matter (MD-10): the block between two `---` lines at the very
//! start of a note.

use std::ops::Range;

use serde_json::{Map, Number, Value};
use yaml_rust2::{Yaml, YamlLoader};

/// One property, in file order. `value` is the scalar as text (`""` for
/// null); a list or a nested map is given as JSON.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Property {
    pub key: String,
    pub value: String,
}

/// Byte range of the YAML between the delimiter lines, and the range of the
/// whole block including both `---` lines and the final line break.
pub fn front_matter(text: &str) -> Option<(Range<usize>, Range<usize>)> {
    let first = text.strip_prefix("---")?;
    let after = if let Some(r) = first.strip_prefix("\r\n") {
        r
    } else {
        first.strip_prefix('\n')?
    };
    let start = text.len() - after.len();
    let mut pos = start;
    for line in after.split_inclusive('\n') {
        let bare = line.trim_end_matches(['\n', '\r']);
        if bare == "---" || bare == "..." {
            return Some((start..pos, 0..pos + line.len()));
        }
        pos += line.len();
    }
    None
}

fn to_json(y: &Yaml) -> Value {
    match y {
        Yaml::Real(s) => s
            .parse::<f64>()
            .ok()
            .and_then(Number::from_f64)
            .map_or_else(|| Value::String(s.clone()), Value::Number),
        Yaml::Integer(i) => Value::from(*i),
        Yaml::String(s) => Value::String(s.clone()),
        Yaml::Boolean(b) => Value::Bool(*b),
        Yaml::Array(items) => Value::Array(items.iter().map(to_json).collect()),
        Yaml::Hash(map) => {
            let mut out = Map::new();
            for (k, v) in map {
                out.insert(scalar_text(k), to_json(v));
            }
            Value::Object(out)
        }
        Yaml::Alias(_) | Yaml::Null | Yaml::BadValue => Value::Null,
    }
}

fn scalar_text(y: &Yaml) -> String {
    match y {
        Yaml::Real(s) | Yaml::String(s) => s.clone(),
        Yaml::Integer(i) => i.to_string(),
        Yaml::Boolean(b) => b.to_string(),
        Yaml::Null | Yaml::Alias(_) | Yaml::BadValue => String::new(),
        other => to_json(other).to_string(),
    }
}

fn load(text: &str) -> Option<yaml_rust2::yaml::Hash> {
    let (yaml, _) = front_matter(text)?;
    let docs = YamlLoader::load_from_str(&text[yaml]).ok()?;
    match docs.into_iter().next()? {
        Yaml::Hash(map) => Some(map),
        _ => None,
    }
}

/// M6: a whole YAML document as JSON (a `.base` file). `None` when it is
/// not valid YAML.
pub fn yaml_json(text: &str) -> Option<Value> {
    let docs = YamlLoader::load_from_str(text).ok()?;
    Some(docs.first().map_or(Value::Null, to_json))
}

/// M6: the front matter as a JSON map (empty without one).
pub fn front_matter_json(text: &str) -> Map<String, Value> {
    load(text)
        .map(|map| {
            map.iter()
                .map(|(k, v)| (scalar_text(k), to_json(v)))
                .collect()
        })
        .unwrap_or_default()
}

/// The note's properties in file order. Invalid YAML, or front matter that
/// is not a map, gives no properties.
pub fn properties(text: &str) -> Vec<Property> {
    load(text)
        .map(|map| {
            map.iter()
                .map(|(k, v)| Property {
                    key: scalar_text(k),
                    value: scalar_text(v),
                })
                .collect()
        })
        .unwrap_or_default()
}

/// A list property as strings: a YAML list, or one string split at commas
/// (and at spaces, for `tags`).
fn list(map: &yaml_rust2::yaml::Hash, keys: &[&str], split_spaces: bool) -> Vec<String> {
    let mut out = Vec::new();
    for key in keys {
        match map.get(&Yaml::String((*key).to_owned())) {
            Some(Yaml::Array(items)) => out.extend(
                items
                    .iter()
                    .map(scalar_text)
                    .filter(|s| !s.trim().is_empty()),
            ),
            Some(Yaml::String(s)) => out.extend(
                s.split(|c: char| c == ',' || (split_spaces && c.is_whitespace()))
                    .map(str::trim)
                    .filter(|s| !s.is_empty())
                    .map(str::to_owned),
            ),
            Some(other @ (Yaml::Integer(_) | Yaml::Real(_))) => out.push(scalar_text(other)),
            _ => {}
        }
    }
    out
}

const TAG_KEYS: [&str; 2] = ["tags", "tag"];

/// Tags from the `tags` property (and the legacy `tag`), without `#`.
pub fn tags(text: &str) -> Vec<String> {
    load(text)
        .map(|map| {
            list(&map, &TAG_KEYS, true)
                .into_iter()
                .map(|t| t.trim().trim_start_matches('#').to_owned())
                .filter(|t| !t.is_empty())
                .collect()
        })
        .unwrap_or_default()
}

/// Rewrites only the tag properties, keeping unrelated YAML and the note body.
pub(crate) fn rewrite_tags(
    text: &str,
    rewrite: impl FnOnce(&[&str]) -> Vec<String>,
) -> crate::Result<Option<(Range<usize>, String)>> {
    let Some((range, _)) = front_matter(text) else {
        return Ok(None);
    };
    let Some(mut before) = load(text) else {
        return Ok(None);
    };
    let current = TAG_KEYS.map(|key| list(&before, &[key], true));
    let tags: Vec<&str> = current.iter().flatten().map(String::as_str).collect();
    let rewritten = rewrite(&tags);
    if rewritten == tags {
        return Ok(None);
    }

    let mut yaml = text[range.clone()].to_owned();
    let mut offset = 0;
    let mut expected = Vec::new();
    for (key, old) in TAG_KEYS.into_iter().zip(current) {
        let values = &rewritten[offset..offset + old.len()];
        offset += old.len();
        let values: Vec<_> = values.iter().filter(|v| !v.is_empty()).cloned().collect();
        expected.extend(values.iter().cloned());
        if values != old {
            let value = (!values.is_empty()).then_some(super::patch::YamlValue::List(values));
            yaml = super::patch::set_yaml_key(&yaml, key, value.as_ref());
        }
    }

    // Some YAML forms cannot be edited by the line-based property patcher.
    // In particular, changing an anchored tag list must not affect its aliases.
    let unsafe_edit =
        || crate::Error::InvalidArgument("cannot safely edit the note's YAML tags".into());
    let mut after = match YamlLoader::load_from_str(&yaml)
        .map_err(|_| unsafe_edit())?
        .into_iter()
        .next()
    {
        Some(Yaml::Hash(map)) => map,
        None | Some(Yaml::Null) => Default::default(),
        _ => return Err(unsafe_edit()),
    };
    let actual = list(&after, &TAG_KEYS, true);
    for key in TAG_KEYS {
        let key = Yaml::String(key.to_owned());
        before.remove(&key);
        after.remove(&key);
    }
    if before != after || actual != expected {
        return Err(unsafe_edit());
    }
    Ok(Some((range, yaml)))
}

/// Other names of the note, from `aliases` (and `alias`).
pub fn aliases(text: &str) -> Vec<String> {
    load(text)
        .map(|map| list(&map, &["aliases", "alias"], false))
        .unwrap_or_default()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reads_front_matter() {
        let text = "---\ntitle: Cells\ntags: [biology, '#course/bio']\naliases:\n  - Cell\n  - الخلية\ndate: 2026-10-25\ncount: 3\ndone: true\nempty:\nmeta: {a: 1}\n---\n# Body\n";
        let props = properties(text);
        let pairs: Vec<(&str, &str)> = props
            .iter()
            .map(|p| (p.key.as_str(), p.value.as_str()))
            .collect();
        assert_eq!(
            pairs,
            [
                ("title", "Cells"),
                ("tags", r##"["biology","#course/bio"]"##),
                ("aliases", r#"["Cell","الخلية"]"#),
                ("date", "2026-10-25"),
                ("count", "3"),
                ("done", "true"),
                ("empty", ""),
                ("meta", r#"{"a":1}"#),
            ]
        );
        assert_eq!(tags(text), ["biology", "course/bio"]);
        assert_eq!(aliases(text), ["Cell", "الخلية"]);
        let (yaml, block) = front_matter(text).unwrap();
        assert!(text[yaml].starts_with("title"));
        assert!(text[block.end..].starts_with("# Body"));
        assert_eq!(tags("---\ntags: a, b c\n---\n"), ["a", "b", "c"]);
        assert!(properties("---\n: : bad\n  - x\n---\n").is_empty());
        assert!(properties("no front matter").is_empty());
        assert!(front_matter("---\nunclosed").is_none());
    }
}
