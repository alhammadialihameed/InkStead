// SPDX-License-Identifier: GPL-3.0-or-later

//! `book.json`: the structure of a notebook (pages, their order, layers).
//! The full description is in `docs/formats/library-format.md`.

use std::path::Path;

use serde::{Deserialize, Serialize};
use serde_json::{Map, Value};

use crate::error::{Error, Result};
use crate::ids::{LayerId, NotebookId, PageId};
use crate::ink::Orientation;
use crate::util::{sorted_object, to_pretty_json};

/// Value of the `format` field.
pub const FORMAT: &str = "inkstead-book";
/// Highest `version` this core reads and the version it writes.
pub const VERSION: u64 = 1;

/// Reading direction of a notebook.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Direction {
    #[default]
    Ltr,
    Rtl,
}

impl Direction {
    pub fn as_str(&self) -> &'static str {
        match self {
            Direction::Ltr => "ltr",
            Direction::Rtl => "rtl",
        }
    }
}

/// A layer of a notebook.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Layer {
    pub id: LayerId,
    pub name: String,
    /// Order key; layers are drawn from the lowest key up.
    pub order: String,
    #[serde(default = "yes")]
    pub visible: bool,
    #[serde(default)]
    pub locked: bool,
    #[serde(default = "full_opacity")]
    pub opacity: f64,
    /// Fields this version does not know, kept as they are.
    #[serde(flatten)]
    pub extra: Map<String, Value>,
}

fn yes() -> bool {
    true
}

fn full_opacity() -> f64 {
    1.0
}

impl Layer {
    /// The layer every new notebook starts with.
    pub fn main() -> Self {
        Layer {
            id: LayerId::main(),
            name: "Layer 1".to_owned(),
            order: "a0".to_owned(),
            visible: true,
            locked: false,
            opacity: 1.0,
            extra: Map::new(),
        }
    }
}

/// One page in a notebook's page list.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct PageEntry {
    pub id: PageId,
    /// Order key; pages are listed from the lowest key up.
    pub order: String,
    /// Paper size name: `A4`, `A5`, `Letter`, or a name this version does
    /// not know.
    #[serde(default = "default_size")]
    pub size: String,
    #[serde(default)]
    pub orientation: Orientation,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub template: Option<String>,
    /// Bookmark (PAG-10): an object with optional `name` and `color`.
    /// Absent means no bookmark.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub bookmark: Option<Map<String, Value>>,
    /// When the page was deleted, Unix milliseconds. A deleted page stays
    /// in the list (and its file stays) so it can be restored.
    #[serde(default, rename = "deletedAt", skip_serializing_if = "Option::is_none")]
    pub deleted_at: Option<i64>,
    /// Fields this version does not know, kept as they are.
    #[serde(flatten)]
    pub extra: Map<String, Value>,
}

fn default_size() -> String {
    "A4".to_owned()
}

/// A parsed `book.json`.
#[derive(Clone, Debug, PartialEq)]
pub struct BookFile {
    pub id: NotebookId,
    pub title: String,
    pub direction: Direction,
    /// Creation time, Unix milliseconds.
    pub created: i64,
    pub layers: Vec<Layer>,
    pub pages: Vec<PageEntry>,
    /// Top-level fields this version does not know, kept as they are.
    pub extra: Map<String, Value>,
}

#[derive(Serialize, Deserialize)]
struct BookJson {
    format: String,
    version: u64,
    id: NotebookId,
    title: String,
    #[serde(default)]
    direction: Direction,
    #[serde(default)]
    created: i64,
    #[serde(default)]
    layers: Vec<Layer>,
    #[serde(default)]
    pages: Vec<PageEntry>,
    #[serde(flatten)]
    extra: Map<String, Value>,
}

impl BookFile {
    /// Parses a `book.json`. `path` is only used in error messages.
    pub fn parse(bytes: &[u8], path: &Path) -> Result<Self> {
        let raw: Value = serde_json::from_slice(bytes).map_err(|source| Error::Json {
            path: path.to_owned(),
            source,
        })?;
        if raw.get("format").and_then(Value::as_str) != Some(FORMAT) {
            return Err(Error::Format {
                path: path.to_owned(),
                message: format!("\"format\" is not \"{FORMAT}\""),
            });
        }
        match raw.get("version").and_then(Value::as_u64) {
            Some(v) if v > VERSION => {
                return Err(Error::NewerVersion {
                    path: path.to_owned(),
                    version: v,
                });
            }
            Some(_) => {}
            None => {
                return Err(Error::Format {
                    path: path.to_owned(),
                    message: "\"version\" is missing".into(),
                });
            }
        }
        let book: BookJson = serde_json::from_value(raw).map_err(|source| Error::Json {
            path: path.to_owned(),
            source,
        })?;
        Ok(BookFile {
            id: book.id,
            title: book.title,
            direction: book.direction,
            created: book.created,
            layers: book.layers,
            pages: book.pages,
            extra: book.extra,
        })
    }

    /// Serializes the file deterministically: fixed field order, layers and
    /// pages sorted by `order` then `id`, unknown fields after the known ones
    /// and sorted by name.
    pub fn to_json(&self) -> String {
        let mut layers = self.layers.clone();
        layers.sort_by(|a, b| a.order.cmp(&b.order).then_with(|| a.id.cmp(&b.id)));
        for layer in &mut layers {
            layer.extra = sorted_object(std::mem::take(&mut layer.extra));
        }
        let mut pages = self.pages.clone();
        pages.sort_by(|a, b| a.order.cmp(&b.order).then_with(|| a.id.cmp(&b.id)));
        for page in &mut pages {
            page.extra = sorted_object(std::mem::take(&mut page.extra));
            page.bookmark = page.bookmark.take().map(sorted_object);
        }
        let book = BookJson {
            format: FORMAT.to_owned(),
            version: VERSION,
            id: self.id.clone(),
            title: self.title.clone(),
            direction: self.direction,
            created: self.created,
            layers,
            pages,
            extra: sorted_object(self.extra.clone()),
        };
        let value = serde_json::to_value(&book).unwrap_or(Value::Null);
        to_pretty_json(&value)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const EXAMPLE: &str = include_str!("../tests/fixtures/book.json");

    #[test]
    fn example_round_trips_byte_for_byte() {
        let book = BookFile::parse(EXAMPLE.as_bytes(), Path::new("book.json")).unwrap();
        assert_eq!(book.title, "Biology");
        assert_eq!(book.pages.len(), 2);
        assert!(book.extra.contains_key("cover"));
        assert_eq!(book.to_json(), EXAMPLE);
    }

    #[test]
    fn rejects_other_formats_and_newer_versions() {
        let other = r#"{"format":"x","version":1,"id":"b-1","title":"t"}"#;
        assert!(BookFile::parse(other.as_bytes(), Path::new("b")).is_err());
        let newer = r#"{"format":"inkstead-book","version":9,"id":"b-1","title":"t"}"#;
        assert!(matches!(
            BookFile::parse(newer.as_bytes(), Path::new("b")),
            Err(Error::NewerVersion { version: 9, .. })
        ));
    }
}
