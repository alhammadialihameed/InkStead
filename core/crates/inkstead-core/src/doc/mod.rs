// SPDX-License-Identifier: GPL-3.0-or-later

//! The document model: notebooks, pages and Markdown notes, each backed by a
//! Yrs document.

pub mod note;
pub mod notebook;
pub mod page;

use std::sync::Arc;

use yrs::{Any, Map, MapRef, Out, ReadTxn};

pub(crate) fn get_any<T: ReadTxn>(map: &MapRef, txn: &T, key: &str) -> Option<Any> {
    match map.get(txn, key)? {
        Out::Any(any) => Some(any),
        _ => None,
    }
}

pub(crate) fn get_str<T: ReadTxn>(map: &MapRef, txn: &T, key: &str) -> Option<String> {
    match get_any(map, txn, key)? {
        Any::String(s) => Some(s.to_string()),
        _ => None,
    }
}

pub(crate) fn get_f64<T: ReadTxn>(map: &MapRef, txn: &T, key: &str) -> Option<f64> {
    match get_any(map, txn, key)? {
        Any::Number(n) => n.as_f64(),
        _ => None,
    }
}

pub(crate) fn get_i64<T: ReadTxn>(map: &MapRef, txn: &T, key: &str) -> Option<i64> {
    match get_any(map, txn, key)? {
        Any::Number(n) => n.as_i64().or_else(|| n.as_f64().map(|f| f as i64)),
        _ => None,
    }
}

pub(crate) fn get_bool<T: ReadTxn>(map: &MapRef, txn: &T, key: &str) -> Option<bool> {
    match get_any(map, txn, key)? {
        Any::Bool(b) => Some(b),
        _ => None,
    }
}

/// Reads an `extra` field (a map of unknown JSON fields) back into JSON.
pub(crate) fn get_extra<T: ReadTxn>(
    map: &MapRef,
    txn: &T,
    key: &str,
) -> serde_json::Map<String, serde_json::Value> {
    match get_any(map, txn, key) {
        Some(any @ Any::Map(_)) => match crate::util::any_to_json(&any) {
            serde_json::Value::Object(m) => m,
            _ => serde_json::Map::new(),
        },
        _ => serde_json::Map::new(),
    }
}

/// Converts unknown JSON fields for storage, or `None` when there are none.
pub(crate) fn extra_any(extra: &serde_json::Map<String, serde_json::Value>) -> Option<Any> {
    if extra.is_empty() {
        None
    } else {
        Some(crate::util::json_to_any(&serde_json::Value::Object(
            extra.clone(),
        )))
    }
}

pub(crate) fn any_string(s: &str) -> Any {
    Any::String(Arc::from(s))
}
