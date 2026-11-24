// SPDX-License-Identifier: GPL-3.0-or-later

//! What never goes to an external engine (AUD-17, AUD-20): notes tagged
//! `#private` and folders the user lists, in the synced setting
//! `ai.exclude`. A PDF, picture or notebook counts as tagged when its
//! companion `.md` (such as `Chapter3.pdf.md`) has the tag.
//!
//! Encrypted notes, encrypted folders and locked notebooks (SYN-23, UI-26)
//! always stay on the device: they are read decrypted while unlocked, so
//! the rules check the item's encryption first.

use serde::{Deserialize, Serialize};

use super::sources::ItemRef;
use super::{AiError, Assistant};
use crate::markdown::{links, props, tag_key};
use crate::paths;
use crate::templates::setting_json;
use crate::tree::ItemKind;

pub const EXCLUDE_KEY: &str = "ai.exclude";

fn private() -> Vec<String> {
    vec!["private".into()]
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct ExcludeRules {
    /// Tags without `#`; nested tags count (`private` covers
    /// `private/health`).
    #[serde(default = "private")]
    pub tags: Vec<String>,
    /// Item paths of folders.
    #[serde(default)]
    pub folders: Vec<String>,
}

impl Default for ExcludeRules {
    fn default() -> Self {
        ExcludeRules {
            tags: private(),
            folders: Vec::new(),
        }
    }
}

/// Why an item stays on the device.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Exclusion {
    Tag(String),
    Folder(String),
    /// An encrypted note, in an encrypted folder or a locked notebook.
    Encrypted,
}

impl Exclusion {
    pub fn describe(&self) -> String {
        match self {
            Exclusion::Tag(t) => format!("tagged #{t}"),
            Exclusion::Folder(f) => format!("in the folder {f}"),
            Exclusion::Encrypted => "encrypted".to_owned(),
        }
    }
}

/// The tags of a note's text: front matter and inline.
pub(crate) fn note_tags(text: &str) -> Vec<String> {
    props::tags(text)
        .into_iter()
        .chain(links::extract(text).tags.into_iter().map(|t| t.tag))
        .map(|t| tag_key(&t))
        .filter(|t| !t.is_empty())
        .collect()
}

impl Assistant {
    pub fn exclude_rules(&self) -> ExcludeRules {
        setting_json(&self.lib, EXCLUDE_KEY)
            .and_then(|v| serde_json::from_value(v).ok())
            .unwrap_or_default()
    }

    pub fn set_exclude_rules(&self, rules: &ExcludeRules) -> Result<(), AiError> {
        let mut clean = rules.clone();
        clean.tags = clean
            .tags
            .iter()
            .map(|t| tag_key(t.trim()))
            .filter(|t| !t.is_empty())
            .collect();
        clean.tags.sort();
        clean.tags.dedup();
        clean.folders = clean
            .folders
            .iter()
            .filter_map(|f| paths::normalize(f).ok())
            .filter(|f| !f.is_empty())
            .collect();
        clean.folders.sort();
        clean.folders.dedup();
        let value = serde_json::to_string(&clean).map_err(|e| AiError::Invalid(e.to_string()))?;
        Ok(self.lib.set_setting(EXCLUDE_KEY, &value)?)
    }

    /// Whether `item` must stay on the device, and why.
    pub fn exclusion(&self, item: &ItemRef) -> Option<Exclusion> {
        exclusion_with(&self.exclude_rules(), &self.lib, item)
    }
}

pub(crate) fn exclusion_with(
    rules: &ExcludeRules,
    lib: &crate::library::Library,
    item: &ItemRef,
) -> Option<Exclusion> {
    // First, and whatever the rules: an encrypted note is read decrypted
    // while unlocked, and its tags are inside the encryption.
    if lib.is_sealed(&item.path) {
        return Some(Exclusion::Encrypted);
    }
    let key = item.path.to_lowercase();
    for f in &rules.folders {
        let f_key = f.to_lowercase();
        if key == f_key || key.starts_with(&format!("{f_key}/")) {
            return Some(Exclusion::Folder(f.clone()));
        }
    }
    if rules.tags.is_empty() {
        return None;
    }
    let text_path = match item.kind {
        ItemKind::Note | ItemKind::Text => item.path.clone(),
        _ => format!("{}.md", item.path),
    };
    let text = std::fs::read_to_string(paths::fs_path(lib.root(), &text_path)).ok()?;
    let tags = note_tags(&text);
    rules.tags.iter().find_map(|rule| {
        tags.iter()
            .any(|t| t == rule || t.starts_with(&format!("{rule}/")))
            .then(|| Exclusion::Tag(rule.clone()))
    })
}
