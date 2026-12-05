// SPDX-License-Identifier: GPL-3.0-or-later

//! The `.inkj` page file: an open, versioned JSON format, one file per page.
//! The full description is in `docs/formats/ink-format.md`.

use std::collections::HashMap;
use std::path::Path;

use serde::{Deserialize, Serialize};
use serde_json::{Map, Value};

use super::points;
use super::{Brush, Color, LineStyle, Stroke, StrokeStyle, Tool};
use crate::error::{Error, Result};
use crate::ids::{LayerId, ObjectId, PageId, StrokeId};
use crate::util::{sorted_object, to_pretty_json};

/// Value of the `format` field.
pub const FORMAT: &str = "inkj";
/// Highest `version` this core reads and the version it writes.
pub const VERSION: u64 = 1;

/// The `page` object of an `.inkj` file.
#[derive(Clone, Debug, PartialEq)]
pub struct PageHeader {
    pub id: PageId,
    /// Paper width in pt, `None` for a page that is infinite in that direction.
    pub width: Option<f64>,
    /// Paper height in pt, `None` for a page that is infinite in that direction.
    pub height: Option<f64>,
    /// Fields this version does not know, kept as they are.
    pub extra: Map<String, Value>,
}

/// A parsed `.inkj` file.
#[derive(Clone, Debug, PartialEq)]
pub struct InkjFile {
    pub generator: String,
    pub page: PageHeader,
    /// Strokes in file order. [`InkjFile::to_json`] writes them sorted by
    /// `z`, then `id`.
    pub strokes: Vec<Stroke>,
    /// Objects (text boxes, images, ...). The M0 core keeps them as plain
    /// JSON objects.
    pub objects: Vec<Map<String, Value>>,
    /// Top-level fields this version does not know, kept as they are.
    pub extra: Map<String, Value>,
}

#[derive(Serialize, Deserialize)]
struct FileJson {
    format: String,
    version: u64,
    #[serde(default)]
    generator: String,
    page: PageJson,
    #[serde(default)]
    strokes: Vec<StrokeJson>,
    #[serde(default)]
    objects: Vec<Map<String, Value>>,
    #[serde(flatten)]
    extra: Map<String, Value>,
}

#[derive(Serialize, Deserialize)]
struct PageJson {
    id: PageId,
    width: Option<f64>,
    height: Option<f64>,
    #[serde(default = "default_unit")]
    unit: String,
    #[serde(flatten)]
    extra: Map<String, Value>,
}

fn default_unit() -> String {
    "pt".to_owned()
}

#[derive(Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
struct StrokeJson {
    #[serde(default)]
    id: Option<StrokeId>,
    #[serde(default = "LayerId::main")]
    layer: LayerId,
    #[serde(default)]
    z: String,
    tool: Tool,
    #[serde(default)]
    brush: Brush,
    color: Color,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    color_p3: Option<[f64; 4]>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    opacity: Option<f64>,
    width: f64,
    #[serde(default)]
    line_style: LineStyle,
    #[serde(default)]
    created: i64,
    #[serde(default)]
    author: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    transform: Option<[f64; 6]>,
    layout: Vec<String>,
    #[serde(default = "default_encoding")]
    encoding: String,
    pts: Vec<i64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    bbox: Option<[f64; 4]>,
    #[serde(flatten)]
    extra: Map<String, Value>,
}

fn default_encoding() -> String {
    "delta".to_owned()
}

fn format_error(path: &Path, message: impl Into<String>) -> Error {
    Error::Format {
        path: path.to_owned(),
        message: message.into(),
    }
}

impl FileJson {
    fn parse(bytes: &[u8], path: &Path) -> Result<Self> {
        let raw: Value = serde_json::from_slice(bytes).map_err(|source| Error::Json {
            path: path.to_owned(),
            source,
        })?;
        match raw.get("format").and_then(Value::as_str) {
            Some(FORMAT) => {}
            _ => return Err(format_error(path, "\"format\" is not \"inkj\"")),
        }
        match raw.get("version").and_then(Value::as_u64) {
            Some(v) if v > VERSION => {
                return Err(Error::NewerVersion {
                    path: path.to_owned(),
                    version: v,
                });
            }
            Some(_) => {}
            None => return Err(format_error(path, "\"version\" is missing")),
        }
        let file: Self = serde_json::from_value(raw).map_err(|source| Error::Json {
            path: path.to_owned(),
            source,
        })?;
        if file.page.unit != "pt" {
            return Err(format_error(path, "page \"unit\" must be \"pt\""));
        }
        Ok(file)
    }
}

fn decode_strokes(strokes: Vec<StrokeJson>, path: &Path) -> Result<Vec<Stroke>> {
    let mut decoded = Vec::with_capacity(strokes.len());
    let mut max_z: Option<String> = None;
    for (i, s) in strokes.into_iter().enumerate() {
        let delta = match s.encoding.as_str() {
            "delta" => true,
            "absolute" => false,
            other => {
                return Err(format_error(
                    path,
                    format!("stroke {i}: unknown encoding {other:?}"),
                ));
            }
        };
        let points = points::decode_flat(&s.layout, &s.pts, delta)
            .map_err(|m| format_error(path, format!("stroke {i}: {m}")))?;
        let z = if crate::order::is_valid_key(&s.z) {
            s.z
        } else {
            crate::order::key_after(max_z.as_deref())
                .map_err(|e| format_error(path, format!("stroke {i}: {e}")))?
        };
        if max_z.as_ref().is_none_or(|max| &z > max) {
            max_z = Some(z.clone());
        }
        decoded.push(Stroke {
            id: s.id.unwrap_or_else(StrokeId::generate),
            layer: s.layer,
            z,
            style: StrokeStyle {
                tool: s.tool,
                brush: s.brush,
                color: s.color,
                color_p3: s.color_p3,
                opacity: s.opacity,
                width: s.width,
                line_style: s.line_style,
            },
            created: s.created,
            author: s.author,
            transform: s.transform,
            points,
            extra: s.extra,
        });
    }
    Ok(decoded)
}

impl InkjFile {
    /// An empty page.
    pub fn new(id: PageId, width: Option<f64>, height: Option<f64>) -> Self {
        InkjFile {
            generator: crate::generator(),
            page: PageHeader {
                id,
                width,
                height,
                extra: Map::new(),
            },
            strokes: Vec::new(),
            objects: Vec::new(),
            extra: Map::new(),
        }
    }

    /// Reads task objects from a valid page without assigning new object ids.
    pub(crate) fn read_objects(
        bytes: &[u8],
        path: &Path,
        page_id: &str,
    ) -> Result<Vec<Map<String, Value>>> {
        let file = FileJson::parse(bytes, path)?;
        if file.page.id.as_str() != page_id {
            return Err(format_error(path, "page id does not match the file name"));
        }
        decode_strokes(file.strokes, path)?;
        let mut ids = HashMap::new();
        for object in &file.objects {
            let checkbox = object.get("type").and_then(Value::as_str) == Some("checkbox");
            let id = object.get("id").and_then(Value::as_str);
            if checkbox && !id.is_some_and(|id| ObjectId::parse(id).is_ok()) {
                return Err(format_error(path, "checkbox has no valid object id"));
            }
            if let Some(id) = id
                && let Some(previous_checkbox) = ids.insert(id, checkbox)
                && (checkbox || previous_checkbox)
            {
                return Err(format_error(path, format!("checkbox id {id} is shared")));
            }
        }
        Ok(file.objects)
    }

    /// Parses an `.inkj` file. `path` is only used in error messages.
    ///
    /// Strokes without an `id` get a new one, and strokes without a valid `z`
    /// get a key after the highest `z` seen before them in the file, as SYN-02 asks for files
    /// written by other apps. A file with a `version` above [`VERSION`] is
    /// refused with [`Error::NewerVersion`].
    pub fn parse(bytes: &[u8], path: &Path) -> Result<Self> {
        let file = FileJson::parse(bytes, path)?;
        let strokes = decode_strokes(file.strokes, path)?;
        let mut objects = file.objects;
        for object in &mut objects {
            if !object.get("id").is_some_and(Value::is_string) {
                object.insert("id".into(), Value::String(ObjectId::generate().into()));
            }
        }
        Ok(InkjFile {
            generator: file.generator,
            page: PageHeader {
                id: file.page.id,
                width: file.page.width,
                height: file.page.height,
                extra: file.page.extra,
            },
            strokes,
            objects,
            extra: file.extra,
        })
    }

    /// Serializes the file. The output is deterministic: fixed field order,
    /// strokes sorted by `z` then `id`, objects sorted by `z` then `id`,
    /// unknown fields after the known ones and sorted by name.
    pub fn to_json(&self) -> String {
        let mut strokes: Vec<&Stroke> = self.strokes.iter().collect();
        strokes.sort_by(|a, b| a.z.cmp(&b.z).then_with(|| a.id.cmp(&b.id)));
        let strokes = strokes.into_iter().map(stroke_json).collect();
        let mut objects = self.objects.clone();
        objects.sort_by_key(object_key);
        let file = FileJson {
            format: FORMAT.to_owned(),
            version: VERSION,
            generator: self.generator.clone(),
            page: PageJson {
                id: self.page.id.clone(),
                width: self.page.width,
                height: self.page.height,
                unit: default_unit(),
                extra: sorted_object(self.page.extra.clone()),
            },
            strokes,
            objects: objects.into_iter().map(sorted_object).collect(),
            extra: sorted_object(self.extra.clone()),
        };
        // Serializing these types to a Value cannot fail: all keys are strings
        // and all numbers are finite or become null.
        let value = serde_json::to_value(&file).unwrap_or(Value::Null);
        to_pretty_json(&value)
    }
}

fn object_key(object: &Map<String, Value>) -> (String, String) {
    let field = |name: &str| {
        object
            .get(name)
            .and_then(Value::as_str)
            .unwrap_or_default()
            .to_owned()
    };
    (field("z"), field("id"))
}

fn stroke_json(s: &Stroke) -> StrokeJson {
    let channels = points::channels_for(&s.points);
    StrokeJson {
        id: Some(s.id.clone()),
        layer: s.layer.clone(),
        z: s.z.clone(),
        tool: s.style.tool.clone(),
        brush: Brush {
            extra: sorted_object(s.style.brush.extra.clone()),
            ..s.style.brush.clone()
        },
        color: s.style.color.clone(),
        color_p3: s.style.color_p3,
        opacity: s.style.opacity,
        width: s.style.width,
        line_style: s.style.line_style.clone(),
        created: s.created,
        author: s.author.clone(),
        transform: s.transform,
        layout: channels.iter().map(|c| c.name().to_owned()).collect(),
        encoding: default_encoding(),
        pts: points::encode_delta(&s.points, &channels),
        bbox: s.bbox(),
        extra: sorted_object(s.extra.clone()),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const EXAMPLE: &str = include_str!("../../tests/fixtures/example.inkj");

    #[test]
    fn example_round_trips_byte_for_byte() {
        let file = InkjFile::parse(EXAMPLE.as_bytes(), Path::new("example.inkj")).unwrap();
        assert_eq!(file.strokes.len(), 1);
        let s = &file.strokes[0];
        assert_eq!(s.points.len(), 3);
        assert_eq!(s.points[2].x, 12126);
        assert_eq!(s.style.tool, Tool::Fountain);
        assert_eq!(s.extra.get("group").and_then(Value::as_str), Some("g-1"));
        assert_eq!(file.to_json(), EXAMPLE);
    }

    #[test]
    fn lenient_reading_of_foreign_files() {
        let json = r##"{
          "format": "inkj", "version": 1,
          "page": { "id": "p-1", "width": 100, "height": null },
          "strokes": [
            { "tool": "pencil", "color": "#000000", "width": 1,
              "layout": ["x", "y"], "pts": [100, 200, 5, 5] },
            { "tool": "pencil", "color": "#000000", "width": 1,
              "layout": ["x", "y"], "encoding": "absolute", "pts": [1, 2] }
          ]
        }"##;
        let file = InkjFile::parse(json.as_bytes(), Path::new("x.inkj")).unwrap();
        assert_eq!(file.page.height, None);
        let [a, b] = &file.strokes[..] else { panic!() };
        assert_eq!(a.layer, LayerId::main());
        assert_eq!(a.points[1].x, 105);
        assert_eq!(a.points[1].pressure, -1);
        assert!(a.z < b.z);
        assert_ne!(a.id, b.id);
        // Rewriting gives a file that parses to the same strokes.
        let again = InkjFile::parse(file.to_json().as_bytes(), Path::new("x.inkj")).unwrap();
        assert_eq!(again.strokes, file.strokes);
    }

    #[test]
    fn refuses_newer_versions_and_other_formats() {
        let newer = r#"{"format":"inkj","version":2,"page":{"id":"p-1","width":1,"height":1}}"#;
        assert!(matches!(
            InkjFile::parse(newer.as_bytes(), Path::new("a")),
            Err(Error::NewerVersion { version: 2, .. })
        ));
        let other = r#"{"format":"svg","version":1,"page":{"id":"p-1","width":1,"height":1}}"#;
        assert!(matches!(
            InkjFile::parse(other.as_bytes(), Path::new("a")),
            Err(Error::Format { .. })
        ));
        assert!(matches!(
            InkjFile::parse(b"{not json", Path::new("a")),
            Err(Error::Json { .. })
        ));
    }
}
