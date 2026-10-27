// SPDX-License-Identifier: GPL-3.0-or-later

//! Custom callout types (MD-16) and KaTeX macros (MD-13). Both live in the
//! synced settings (`markdown.callouts`, `markdown.katexMacros`) and are
//! mirrored, read only, to `.inkstead/callouts.json` and
//! `.inkstead/katex-macros.json` for other tools.

use super::{RenderKind, render_key};
use crate::error::{Error, Result};
use crate::library::{INKSTEAD_DIR, Library};
use crate::markdown::callouts::{CalloutType, builtin_types, parse_custom};
use crate::templates::{setting_json, setting_str};

const CALLOUTS_KEY: &str = "markdown.callouts";
const MACROS_KEY: &str = "markdown.katexMacros";

impl Library {
    /// The custom callout types.
    pub fn custom_callouts(&self) -> Vec<CalloutType> {
        match setting_json(self, CALLOUTS_KEY) {
            Some(v @ serde_json::Value::Array(_)) => parse_custom(&v.to_string()),
            _ => Vec::new(),
        }
    }

    /// Every callout type: the built-in ones, then the custom ones (a
    /// custom type with a built-in name replaces it).
    pub fn callout_types(&self) -> Vec<CalloutType> {
        let custom = self.custom_callouts();
        let mut out: Vec<CalloutType> = builtin_types()
            .into_iter()
            .filter(|b| !custom.iter().any(|c| c.name == b.name))
            .collect();
        out.extend(custom);
        out
    }

    /// Sets the custom callout types from a JSON array of
    /// `{name, aliases, icon, color}`.
    pub fn set_custom_callouts(&self, json: &str) -> Result<()> {
        let value: serde_json::Value = serde_json::from_str(json.trim())
            .map_err(|e| Error::InvalidArgument(format!("callouts: {e}")))?;
        if !value.is_array() {
            return Err(Error::InvalidArgument(
                "callouts: expected a JSON array".into(),
            ));
        }
        let types = parse_custom(&value.to_string());
        let clean = serde_json::to_value(&types).unwrap_or_default();
        self.set_setting(CALLOUTS_KEY, &clean.to_string())?;
        self.mirror("callouts.json", &clean);
        Ok(())
    }

    /// The KaTeX macros as a JSON object (`{"\\R": "\\mathbb{R}"}`).
    pub fn katex_macros(&self) -> String {
        match setting_json(self, MACROS_KEY) {
            Some(v @ serde_json::Value::Object(_)) => v.to_string(),
            _ => setting_str(self, MACROS_KEY)
                .and_then(|s| serde_json::from_str::<serde_json::Value>(&s).ok())
                .filter(serde_json::Value::is_object)
                .map_or_else(|| "{}".to_owned(), |v| v.to_string()),
        }
    }

    /// Sets the KaTeX macros from a JSON object of strings.
    pub fn set_katex_macros(&self, json: &str) -> Result<()> {
        let value: serde_json::Value = serde_json::from_str(json.trim())
            .map_err(|e| Error::InvalidArgument(format!("macros: {e}")))?;
        let Some(map) = value.as_object() else {
            return Err(Error::InvalidArgument(
                "macros: expected a JSON object".into(),
            ));
        };
        if map.values().any(|v| !v.is_string()) {
            return Err(Error::InvalidArgument(
                "macros: every value must be a string".into(),
            ));
        }
        self.set_setting(MACROS_KEY, &value.to_string())?;
        self.mirror("katex-macros.json", &value);
        Ok(())
    }

    /// The cache key for rendering `source` (`kind` is `inline`, `display`
    /// or `mermaid`; `theme` counts for Mermaid only), with this library's
    /// macros.
    pub fn render_key(&self, kind: &str, source: &str, theme: &str) -> Result<String> {
        let kind = RenderKind::parse(kind)
            .ok_or_else(|| Error::InvalidArgument(format!("{kind:?} is not a render kind")))?;
        let theme = if theme.is_empty() { "light" } else { theme };
        Ok(render_key(kind, source, &self.katex_macros(), theme))
    }

    fn mirror(&self, name: &str, value: &serde_json::Value) {
        let path = self.root().join(INKSTEAD_DIR).join(name);
        let text = crate::util::to_pretty_json(value);
        let _ = crate::util::write_atomic(&path, text.as_bytes());
    }
}

#[cfg(test)]
mod tests {
    use crate::library::Library;

    #[test]
    fn callouts_and_macros() {
        let dir = tempfile::tempdir().unwrap();
        let lib = Library::open(dir.path()).unwrap();
        let n = lib.callout_types().len();
        assert!(n >= 13);
        lib.set_custom_callouts(r##"[{"name":"Recipe","aliases":["Food"],"icon":"utensils","color":"orange"},{"name":"note","aliases":[],"icon":"star","color":"#112233"}]"##)
            .unwrap();
        let types = lib.callout_types();
        assert_eq!(types.len(), n + 1);
        assert!(
            types
                .iter()
                .any(|t| t.name == "recipe" && t.aliases == ["food"])
        );
        assert_eq!(
            types.iter().find(|t| t.name == "note").unwrap().icon,
            "star"
        );
        assert!(dir.path().join(".inkstead/callouts.json").is_file());
        assert!(lib.set_custom_callouts("{}").is_err());
        assert_eq!(lib.katex_macros(), "{}");
        let before = lib.render_key("inline", "\\R", "").unwrap();
        lib.set_katex_macros(r#"{"\\R":"\\mathbb{R}"}"#).unwrap();
        assert!(lib.katex_macros().contains("mathbb"));
        assert_ne!(lib.render_key("inline", "\\R", "").unwrap(), before);
        assert!(lib.set_katex_macros(r#"{"\\R":1}"#).is_err());
        assert!(dir.path().join(".inkstead/katex-macros.json").is_file());
        // The reading view finds rendered output by the same key.
        let key = lib.render_key("display", "x^2", "").unwrap();
        lib.render_cache_put(&key, "<span class=\"katex\">X</span>")
            .unwrap();
        let html = lib.markdown_html("$$x^2$$\n", "a.md").unwrap();
        assert!(html.contains("<span class=\"katex\">X</span>"), "{html}");
        let mkey = lib
            .render_key("mermaid", "graph TD; A-->B", "dark")
            .unwrap();
        lib.render_cache_put(&mkey, "<svg>dark</svg>").unwrap();
        let html = lib
            .markdown_html_themed("```mermaid\ngraph TD; A-->B\n```\n", "a.md", "dark")
            .unwrap();
        assert!(html.contains("<svg>dark</svg>"), "{html}");
    }
}
