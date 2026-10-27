// SPDX-License-Identifier: GPL-3.0-or-later

//! Settings read from an Obsidian vault's `.obsidian/` folder (MD-21),
//! never written: `templates.json` (`folder`, `dateFormat`, `timeFormat`),
//! `daily-notes.json` (`folder`, `format`, `template`) and `app.json`
//! (`useMarkdownLinks`, `attachmentFolderPath`).

use std::path::Path;

use serde_json::Value;

/// The vault's settings folder.
pub const OBSIDIAN_DIR: &str = ".obsidian";

fn read(root: &Path, file: &str) -> Option<serde_json::Map<String, Value>> {
    let bytes = std::fs::read(root.join(OBSIDIAN_DIR).join(file)).ok()?;
    match serde_json::from_slice::<Value>(&bytes).ok()? {
        Value::Object(map) => Some(map),
        _ => None,
    }
}

fn string(map: &serde_json::Map<String, Value>, key: &str) -> Option<String> {
    map.get(key)
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
}

/// True when the library is an Obsidian vault.
pub fn is_vault(root: &Path) -> bool {
    root.join(OBSIDIAN_DIR).is_dir()
}

/// A folder setting as an item path: no leading or trailing `/`.
pub(crate) fn folder_path(s: &str) -> String {
    s.trim().trim_matches('/').to_owned()
}

/// `templates.json`.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct TemplatesConfig {
    pub folder: Option<String>,
    pub date_format: Option<String>,
    pub time_format: Option<String>,
}

pub fn templates(root: &Path) -> Option<TemplatesConfig> {
    let map = read(root, "templates.json")?;
    Some(TemplatesConfig {
        folder: string(&map, "folder").map(|f| folder_path(&f)),
        date_format: string(&map, "dateFormat"),
        time_format: string(&map, "timeFormat"),
    })
}

/// `daily-notes.json`. Obsidian's own defaults apply to missing keys: the
/// vault root, `YYYY-MM-DD` and no template.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct DailyConfig {
    pub folder: String,
    pub format: String,
    pub template: String,
}

pub fn daily(root: &Path) -> Option<DailyConfig> {
    let map = read(root, "daily-notes.json")?;
    Some(DailyConfig {
        folder: string(&map, "folder")
            .map(|f| folder_path(&f))
            .unwrap_or_default(),
        format: string(&map, "format").unwrap_or_else(|| "YYYY-MM-DD".to_owned()),
        template: string(&map, "template").unwrap_or_default(),
    })
}

/// `app.json`: whether new links are Markdown links, and the attachment
/// folder (`./` means next to the note).
pub fn use_markdown_links(root: &Path) -> bool {
    read(root, "app.json")
        .and_then(|m| m.get("useMarkdownLinks").and_then(Value::as_bool))
        .unwrap_or(false)
}

pub fn attachment_folder(root: &Path) -> Option<String> {
    read(root, "app.json").and_then(|m| string(&m, "attachmentFolderPath"))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reads_vault_settings() {
        let dir = tempfile::tempdir().unwrap();
        assert!(!is_vault(dir.path()));
        assert_eq!(templates(dir.path()), None);
        let o = dir.path().join(OBSIDIAN_DIR);
        std::fs::create_dir_all(&o).unwrap();
        std::fs::write(
            o.join("templates.json"),
            r#"{"folder":"/Meta/Templates/","dateFormat":"DD-MM-YYYY"}"#,
        )
        .unwrap();
        std::fs::write(
            o.join("daily-notes.json"),
            r#"{"folder":"Journal","format":"YYYY/MM/YYYY-MM-DD"}"#,
        )
        .unwrap();
        std::fs::write(o.join("app.json"), r#"{"useMarkdownLinks":true}"#).unwrap();
        assert!(is_vault(dir.path()));
        let t = templates(dir.path()).unwrap();
        assert_eq!(t.folder.as_deref(), Some("Meta/Templates"));
        assert_eq!(t.date_format.as_deref(), Some("DD-MM-YYYY"));
        assert_eq!(t.time_format, None);
        let d = daily(dir.path()).unwrap();
        assert_eq!(
            (d.folder.as_str(), d.format.as_str(), d.template.as_str()),
            ("Journal", "YYYY/MM/YYYY-MM-DD", "")
        );
        assert!(use_markdown_links(dir.path()));
        std::fs::write(o.join("daily-notes.json"), "{}").unwrap();
        assert_eq!(daily(dir.path()).unwrap().format, "YYYY-MM-DD");
        std::fs::write(o.join("templates.json"), "not json").unwrap();
        assert_eq!(templates(dir.path()), None);
    }
}
