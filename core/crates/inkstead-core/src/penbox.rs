// SPDX-License-Identifier: GPL-3.0-or-later

//! The pen box (PEN-09): presets of pen, width and color, stored in the
//! library's `settings` document so they follow the library to every
//! device.
//!
//! Document `settings`:
//!
//! - `meta` (map): `schema`, and `penboxSet` (true once the presets were
//!   saved; until then the defaults are shown and nothing is written).
//! - `penbox` (map): preset id to a nested map with `name`, `order` (order
//!   key) and `style` (the same value as a stroke's `style` in a page).
//! - `values` (map): synced app settings (SYN-10), key to a JSON string
//!   (`theme`, `language`, `darkPages`, `editor.mode`, ...).
//! - `positions` (map): device id to a nested map with `item` (item id),
//!   `path`, `page` (page id or `""`), `at` (Unix ms) and `device` (device
//!   name): where each device was last (SYN-11).

use std::sync::Arc;

use serde_json::Value;
use yrs::{Any, In, Map, MapPrelim, MapRef, Out, Transact};

use crate::crdt::log::CrdtLog;
use crate::crdt::{DocState, SCHEMA, origin};
use crate::doc::{any_string, get_any, get_bool, get_str};
use crate::error::{Error, Result};
use crate::ink::{Color, StrokeStyle, Tool};
use crate::template::MM;
use crate::util::{any_to_json, json_to_any};

/// Document id of the library settings.
pub const SETTINGS_DOC: &str = "settings";

/// Most presets a pen box holds (PEN-09).
pub const MAX_PRESETS: usize = 24;

/// A pen box entry.
#[derive(Clone, Debug, PartialEq)]
pub struct PenPreset {
    /// Up to 64 characters from `A-Z a-z 0-9 _ -`. Empty when saving a new
    /// preset: the core assigns `pen-<ULID>`.
    pub id: String,
    pub name: String,
    pub style: StrokeStyle,
}

/// The six presets of a new library (PEN-09).
pub fn default_presets() -> Vec<PenPreset> {
    let preset = |id: &str, name: &str, tool: Tool, color: &str, mm: f64| PenPreset {
        id: id.to_owned(),
        name: name.to_owned(),
        style: StrokeStyle::for_pen(
            tool,
            Color::parse(color).unwrap_or_else(|_| Color::rgba(0, 0, 0, 255)),
            (mm * MM * 100.0).round() / 100.0,
        ),
    };
    vec![
        preset(
            "pen-ballpoint-black",
            "Black ballpoint",
            Tool::Ballpoint,
            "#1A1A1A",
            0.5,
        ),
        preset(
            "pen-ballpoint-blue",
            "Blue ballpoint",
            Tool::Ballpoint,
            "#1F5FBF",
            0.5,
        ),
        preset(
            "pen-ballpoint-red",
            "Red ballpoint",
            Tool::Ballpoint,
            "#D62828",
            0.5,
        ),
        preset(
            "pen-fountain-black",
            "Black fountain pen",
            Tool::Fountain,
            "#1A1A1A",
            0.7,
        ),
        preset(
            "pen-pencil-gray",
            "Gray pencil",
            Tool::Pencil,
            "#6B6B6B",
            0.6,
        ),
        preset(
            "pen-highlighter-yellow",
            "Yellow highlighter",
            Tool::Highlighter,
            "#FFE14D",
            5.0,
        ),
    ]
}

fn valid_id(id: &str) -> bool {
    !id.is_empty()
        && id.len() <= 64
        && id
            .bytes()
            .all(|b| b.is_ascii_alphanumeric() || b == b'_' || b == b'-')
}

pub(crate) struct Settings {
    state: DocState,
    meta: MapRef,
    penbox: MapRef,
    values: MapRef,
    positions: MapRef,
    /// Last playback position per recording, ms (M5, AUD-05).
    playback: MapRef,
}

/// Where a device was last (SYN-11).
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Position {
    pub device: String,
    pub device_name: String,
    pub item: String,
    pub path: String,
    pub page: Option<String>,
    pub at_ms: i64,
}

impl Settings {
    pub fn load(log: &CrdtLog) -> Result<Self> {
        let mut roots = None;
        let state = DocState::load(log, SETTINGS_DOC.to_owned(), |doc| {
            roots = Some((
                doc.get_or_insert_map("meta"),
                doc.get_or_insert_map("penbox"),
                doc.get_or_insert_map("values"),
                doc.get_or_insert_map("positions"),
                doc.get_or_insert_map("playback"),
            ));
        })?;
        let Some((meta, penbox, values, positions, playback)) = roots else {
            unreachable!("roots are created by DocState::load");
        };
        Ok(Settings {
            state,
            meta,
            penbox,
            values,
            positions,
            playback,
        })
    }

    /// The last playback position of every recording.
    pub fn playback(&self) -> std::collections::BTreeMap<String, u64> {
        let txn = self.state.doc.transact();
        self.playback
            .iter(&txn)
            .filter_map(|(rec, value)| match value {
                Out::Any(Any::Number(n)) => n
                    .as_f64()
                    .filter(|v| *v >= 0.0)
                    .map(|v| (rec.to_owned(), v as u64)),
                _ => None,
            })
            .collect()
    }

    pub fn set_playback(&self, log: &CrdtLog, rec: &str, at_ms: u64) -> Result<()> {
        if self.playback().get(rec) == Some(&at_ms) {
            return Ok(());
        }
        {
            let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
            self.meta.insert(&mut txn, "schema", Any::from(SCHEMA));
            self.playback.insert(&mut txn, rec, Any::from(at_ms as f64));
        }
        self.state.flush(log)
    }

    /// A synced setting (a JSON string), if set.
    pub fn value(&self, key: &str) -> Option<String> {
        get_str(&self.values, &self.state.doc.transact(), key)
    }

    /// Every setting whose name starts with `prefix`, set and not empty.
    pub fn values_with_prefix(&self, prefix: &str) -> Vec<(String, String)> {
        let txn = self.state.doc.transact();
        let mut out: Vec<(String, String)> = self
            .values
            .iter(&txn)
            .filter(|(k, _)| k.starts_with(prefix))
            .filter_map(|(k, _)| Some((k.to_owned(), get_str(&self.values, &txn, k)?)))
            .filter(|(_, v)| !v.is_empty())
            .collect();
        out.sort();
        out
    }

    pub fn set_value(&self, log: &CrdtLog, key: &str, value: &str) -> Result<()> {
        if key.is_empty() || key.len() > 128 {
            return Err(Error::InvalidArgument(format!(
                "{key:?} is not a setting name"
            )));
        }
        {
            let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
            if get_str(&self.values, &txn, key).as_deref() != Some(value) {
                self.meta.insert(&mut txn, "schema", Any::from(SCHEMA));
                self.values.insert(&mut txn, key, any_string(value));
            }
        }
        // An unchanged value can still have an update queued after a failed flush.
        self.state.flush(log)
    }

    /// Removes a synced setting; nothing when it isn't set.
    pub fn remove_value(&self, log: &CrdtLog, key: &str) -> Result<()> {
        {
            let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
            self.values.remove(&mut txn, key);
        }
        self.state.flush(log)
    }

    /// Every device's last position.
    pub fn positions(&self) -> Vec<Position> {
        let txn = self.state.doc.transact();
        self.positions
            .iter(&txn)
            .filter_map(|(device, value)| {
                let Out::YMap(m) = value else { return None };
                Some(Position {
                    device: device.to_owned(),
                    device_name: get_str(&m, &txn, "device").unwrap_or_default(),
                    item: get_str(&m, &txn, "item").unwrap_or_default(),
                    path: get_str(&m, &txn, "path").unwrap_or_default(),
                    page: get_str(&m, &txn, "page").filter(|p| !p.is_empty()),
                    at_ms: crate::doc::get_i64(&m, &txn, "at").unwrap_or(0),
                })
            })
            .collect()
    }

    pub fn set_position(&self, log: &CrdtLog, position: &Position) -> Result<()> {
        {
            let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
            let fields = [
                ("item", any_string(&position.item)),
                ("path", any_string(&position.path)),
                ("page", any_string(position.page.as_deref().unwrap_or(""))),
                ("at", Any::from(position.at_ms)),
                ("device", any_string(&position.device_name)),
            ];
            self.positions.insert(
                &mut txn,
                position.device.as_str(),
                MapPrelim::from_iter(fields.into_iter().map(|(k, v)| (k, In::Any(v)))),
            );
        }
        self.state.flush(log)
    }

    /// Applies an update from another device that is already in the log.
    pub fn apply_logged(&self, update: &[u8]) -> Result<()> {
        self.state.apply_logged(update)
    }

    pub fn pen_presets(&self) -> Vec<PenPreset> {
        let txn = self.state.doc.transact();
        if get_bool(&self.meta, &txn, "penboxSet") != Some(true) {
            return default_presets();
        }
        let mut list: Vec<(String, PenPreset)> = self
            .penbox
            .iter(&txn)
            .filter_map(|(key, value)| {
                let Out::YMap(m) = value else { return None };
                let style: StrokeStyle =
                    serde_json::from_value(any_to_json(&get_any(&m, &txn, "style")?)).ok()?;
                Some((
                    get_str(&m, &txn, "order").unwrap_or_default(),
                    PenPreset {
                        id: key.to_owned(),
                        name: get_str(&m, &txn, "name").unwrap_or_default(),
                        style,
                    },
                ))
            })
            .collect();
        list.sort_by(|a, b| a.0.cmp(&b.0).then_with(|| a.1.id.cmp(&b.1.id)));
        list.into_iter().map(|(_, p)| p).collect()
    }

    /// Replaces the pen box with `presets`, in that order, and writes the
    /// change to the log.
    pub fn set_pen_presets(&self, log: &CrdtLog, presets: Vec<PenPreset>) -> Result<()> {
        if presets.len() > MAX_PRESETS {
            return Err(Error::InvalidArgument(format!(
                "a pen box holds at most {MAX_PRESETS} presets"
            )));
        }
        let mut ids = Vec::with_capacity(presets.len());
        for p in &presets {
            let id = if p.id.is_empty() {
                format!("pen-{}", ulid::Ulid::generate())
            } else if valid_id(&p.id) {
                p.id.clone()
            } else {
                return Err(Error::InvalidArgument(format!(
                    "{:?} is not a valid preset id",
                    p.id
                )));
            };
            if ids.contains(&id) {
                return Err(Error::InvalidArgument(format!(
                    "preset id {id} appears twice"
                )));
            }
            if !(p.style.width.is_finite() && p.style.width > 0.0) {
                return Err(Error::InvalidArgument(
                    "preset width must be positive".into(),
                ));
            }
            ids.push(id);
        }
        {
            let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
            self.meta.insert(&mut txn, "schema", Any::from(SCHEMA));
            self.meta.insert(&mut txn, "penboxSet", Any::Bool(true));
            let stale: Vec<String> = self
                .penbox
                .keys(&txn)
                .filter(|k| !ids.iter().any(|id| id == k))
                .map(str::to_owned)
                .collect();
            for key in stale {
                self.penbox.remove(&mut txn, &key);
            }
            let mut order: Option<String> = None;
            for (p, id) in presets.iter().zip(&ids) {
                let key = crate::order::key_after(order.as_deref())
                    .map_err(|e| Error::InvalidArgument(e.to_string()))?;
                let style = serde_json::to_value(&p.style).unwrap_or(Value::Null);
                let fields = [
                    ("name", any_string(&p.name)),
                    ("order", any_string(&key)),
                    ("style", json_to_any(&style)),
                ];
                // Skip unchanged presets, so a save does not overwrite
                // edits made on another device to the ones left alone.
                let unchanged = match self.penbox.get(&txn, id) {
                    Some(Out::YMap(m)) => fields
                        .iter()
                        .all(|(k, v)| get_any(&m, &txn, k).as_ref() == Some(v)),
                    _ => false,
                };
                if !unchanged {
                    self.penbox.insert(
                        &mut txn,
                        id.as_str(),
                        MapPrelim::from_iter(fields.into_iter().map(|(k, v)| (k, In::Any(v)))),
                    );
                }
                order = Some(key);
            }
        }
        self.state.flush(log)
    }
}

/// Lazily loaded settings, shared by a library.
#[derive(Default)]
pub(crate) struct SettingsSlot(std::sync::Mutex<Option<Arc<Settings>>>);

impl SettingsSlot {
    pub fn get(&self, log: &CrdtLog) -> Result<Arc<Settings>> {
        let mut slot = self.0.lock().unwrap_or_else(|e| e.into_inner());
        if let Some(s) = slot.as_ref() {
            return Ok(Arc::clone(s));
        }
        let settings = Arc::new(Settings::load(log)?);
        *slot = Some(Arc::clone(&settings));
        Ok(settings)
    }
}
