// SPDX-License-Identifier: GPL-3.0-or-later

//! Objects in the page's CRDT document.
//!
//! The `objects` root map holds one nested map per object, with one key per
//! field:
//!
//! - `md` (text box content) is a `Y.Text`, so typing on two devices merges
//!   per character (Q-PAG-5).
//! - `cells` (tables) is a map of cell key to a nested map whose `md` is a
//!   `Y.Text`.
//! - `rows` and `cols` (tables) are maps of id to a nested map with the
//!   row's or column's fields plus `order`, a fractional index; the file
//!   lists them sorted by `order`.
//! - Every other field is one plain value.
//!
//! M1 cores stored a whole object as one plain value. Such an object still
//! reads, and is converted to the nested form in the transaction of its
//! first edit. An M1 core reading a document with nested objects keeps them
//! in the CRDT but leaves them out of the `.inkj` it writes, until a newer
//! core saves the page again.

use std::collections::HashMap;

use serde_json::{Map, Value};
use yrs::{
    GetString, In, Map as _, MapPrelim, MapRef, Out, ReadTxn, Text, TextPrelim, TextRef,
    TransactionMut,
};

use super::ObjectJson;
use crate::util::{any_to_json, json_to_any};

fn is_ordered_list(key: &str) -> bool {
    key == "rows" || key == "cols"
}

fn field_in(key: &str, value: &Value) -> In {
    match (key, value) {
        ("md", Value::String(s)) => In::from(TextPrelim::new(s.as_str())),
        ("cells", Value::Object(cells)) => In::Map(MapPrelim::from_iter(
            cells.iter().map(|(k, v)| (k.as_str(), cell_in(v))),
        )),
        (k, Value::Array(items)) if is_ordered_list(k) && items.iter().all(has_id) => {
            let mut last: Option<String> = None;
            let mut entries = Vec::with_capacity(items.len());
            for item in items {
                let key = crate::order::key_after(last.as_deref()).unwrap_or_else(|_| "a0".into());
                last = Some(key.clone());
                entries.push(ordered_item(item, &key));
            }
            In::Map(MapPrelim::from_iter(entries))
        }
        _ => In::Any(json_to_any(value)),
    }
}

fn has_id(v: &Value) -> bool {
    v.get("id").and_then(Value::as_str).is_some()
}

fn ordered_item<'a>(item: &'a Value, order: &str) -> (&'a str, In) {
    let id = item.get("id").and_then(Value::as_str).unwrap_or("");
    let mut fields: Vec<(String, In)> = item
        .as_object()
        .map(|m| {
            m.iter()
                .filter(|(k, _)| k.as_str() != "id")
                .map(|(k, v)| (k.clone(), In::Any(json_to_any(v))))
                .collect()
        })
        .unwrap_or_default();
    fields.push((
        "order".into(),
        In::Any(json_to_any(&Value::String(order.into()))),
    ));
    (id, In::Map(MapPrelim::from_iter(fields)))
}

fn cell_in(v: &Value) -> In {
    match v {
        Value::Object(fields) => In::Map(MapPrelim::from_iter(
            fields.iter().map(|(k, v)| (k.as_str(), field_in(k, v))),
        )),
        other => In::Any(json_to_any(other)),
    }
}

/// Inserts a whole object (a new object, or one brought back by undo).
pub(crate) fn insert(objects: &MapRef, txn: &mut TransactionMut, obj: &ObjectJson) {
    let Some(id) = super::id_of(obj) else {
        return;
    };
    let prelim = MapPrelim::from_iter(obj.iter().map(|(k, v)| (k.as_str(), field_in(k, v))));
    objects.insert(txn, id, prelim);
}

fn out_to_json<T: ReadTxn>(txn: &T, key: &str, value: Out) -> Value {
    match value {
        Out::Any(any) => any_to_json(&any),
        Out::YText(t) => Value::String(t.get_string(txn)),
        Out::YMap(m) if is_ordered_list(key) => {
            let mut items: Vec<(String, String, Value)> = m
                .iter(txn)
                .map(|(id, v)| {
                    let mut fields = match out_to_json(txn, "", v) {
                        Value::Object(f) => f,
                        _ => Map::new(),
                    };
                    let order = match fields.remove("order") {
                        Some(Value::String(s)) => s,
                        _ => String::new(),
                    };
                    fields.insert("id".into(), Value::String(id.to_owned()));
                    (order, id.to_owned(), super::sorted(Value::Object(fields)))
                })
                .collect();
            items.sort_by(|a, b| a.0.cmp(&b.0).then_with(|| a.1.cmp(&b.1)));
            Value::Array(items.into_iter().map(|(_, _, v)| v).collect())
        }
        Out::YMap(m) => {
            let mut entries: Vec<(String, Value)> = m
                .iter(txn)
                .map(|(k, v)| (k.to_owned(), out_to_json(txn, k, v)))
                .collect();
            entries.sort_by(|a, b| a.0.cmp(&b.0));
            Value::Object(entries.into_iter().collect())
        }
        _ => Value::Null,
    }
}

/// Reads one object, in either form. Keys come out sorted, as the file
/// writer wants them.
pub(crate) fn read<T: ReadTxn>(txn: &T, value: Out) -> Option<ObjectJson> {
    match out_to_json(txn, "", value) {
        Value::Object(m) => match super::sorted(Value::Object(m)) {
            Value::Object(m) => Some(m),
            _ => None,
        },
        _ => None,
    }
}

/// Every object of the page.
pub(crate) fn read_all<T: ReadTxn>(objects: &MapRef, txn: &T) -> Vec<ObjectJson> {
    objects
        .iter(txn)
        .filter_map(|(_, v)| read(txn, v))
        .filter(|o| super::id_of(o).is_some())
        .collect()
}

/// Replaces the content of a Y.Text with the smallest edit (UTF-16).
pub(crate) fn set_text(txn: &mut TransactionMut, text: &TextRef, new: &str) {
    let old = text.get_string(txn);
    if old == new {
        return;
    }
    let a: Vec<u16> = old.encode_utf16().collect();
    let b: Vec<u16> = new.encode_utf16().collect();
    let mut start = a.iter().zip(&b).take_while(|(x, y)| x == y).count();
    while start > 0 && (0xDC00..0xE000).contains(&a.get(start).copied().unwrap_or(0)) {
        start -= 1;
    }
    let mut end = 0;
    while end < a.len() - start
        && end < b.len() - start
        && a[a.len() - 1 - end] == b[b.len() - 1 - end]
    {
        end += 1;
    }
    while end > 0 && (0xDC00..0xE000).contains(&a.get(a.len() - end).copied().unwrap_or(0)) {
        end -= 1;
    }
    let remove = (a.len() - start - end) as u32;
    if remove > 0 {
        text.remove_range(txn, start as u32, remove);
    }
    let insert = String::from_utf16_lossy(&b[start..b.len() - end]);
    if !insert.is_empty() {
        text.insert(txn, start as u32, &insert);
    }
}

/// Writes the differences between two versions of a map's fields.
fn update_fields(
    map: &MapRef,
    txn: &mut TransactionMut,
    old: &Map<String, Value>,
    new: &Map<String, Value>,
) {
    for k in old.keys() {
        if !new.contains_key(k) {
            map.remove(txn, k);
        }
    }
    for (k, v) in new {
        if old.get(k) == Some(v) {
            continue;
        }
        let current = map.get(txn, k);
        match (k.as_str(), v, current) {
            ("md", Value::String(s), Some(Out::YText(t))) => set_text(txn, &t, s),
            ("cells", Value::Object(cells), Some(Out::YMap(m))) => {
                let empty = Map::new();
                let old_cells = old.get(k).and_then(Value::as_object).unwrap_or(&empty);
                for ck in old_cells.keys() {
                    if !cells.contains_key(ck) {
                        m.remove(txn, ck);
                    }
                }
                for (ck, cv) in cells {
                    if old_cells.get(ck) == Some(cv) {
                        continue;
                    }
                    match (m.get(txn, ck), cv, old_cells.get(ck)) {
                        (Some(Out::YMap(cm)), Value::Object(nf), Some(Value::Object(of))) => {
                            update_fields(&cm, txn, of, nf);
                        }
                        _ => {
                            m.insert(txn, ck.as_str(), cell_in(cv));
                        }
                    }
                }
            }
            (key, Value::Array(items), Some(Out::YMap(m)))
                if is_ordered_list(key) && items.iter().all(has_id) =>
            {
                sync_ordered(&m, txn, items);
            }
            _ => {
                map.insert(txn, k.as_str(), field_in(k, v));
            }
        }
    }
}

/// Brings an ordered map (`rows`, `cols`) to the order and fields of
/// `items`. Items that keep their relative order keep their key.
fn sync_ordered(m: &MapRef, txn: &mut TransactionMut, items: &[Value]) {
    let existing: HashMap<String, (String, Map<String, Value>)> = m
        .iter(txn)
        .map(|(id, v)| {
            let fields = match out_to_json(txn, "", v) {
                Value::Object(f) => f,
                _ => Map::new(),
            };
            let order = fields
                .get("order")
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_owned();
            (id.to_owned(), (order, fields))
        })
        .collect();
    let wanted: Vec<&str> = items
        .iter()
        .filter_map(|i| i.get("id").and_then(Value::as_str))
        .collect();
    for id in existing.keys() {
        if !wanted.contains(&id.as_str()) {
            m.remove(txn, id);
        }
    }
    let mut prev: Option<String> = None;
    for (i, item) in items.iter().enumerate() {
        let id = item.get("id").and_then(Value::as_str).unwrap_or("");
        let mut fields: Map<String, Value> = item.as_object().cloned().unwrap_or_default();
        fields.remove("id");
        match existing.get(id) {
            Some((order, old_fields))
                if crate::order::is_valid_key(order)
                    && prev.as_deref().is_none_or(|p| order.as_str() > p) =>
            {
                fields.insert("order".into(), Value::String(order.clone()));
                if let Some(Out::YMap(row)) = m.get(txn, id) {
                    update_fields(&row, txn, old_fields, &fields);
                }
                prev = Some(order.clone());
            }
            found => {
                // The smallest key among later items that keep theirs bounds
                // the new key from above.
                let next = items[i + 1..]
                    .iter()
                    .filter_map(|it| it.get("id").and_then(Value::as_str))
                    .filter_map(|nid| existing.get(nid).map(|e| e.0.clone()))
                    .filter(|o| {
                        crate::order::is_valid_key(o)
                            && prev.as_deref().is_none_or(|p| o.as_str() > p)
                    })
                    .min();
                let key = crate::order::key_between(prev.as_deref(), next.as_deref())
                    .or_else(|_| crate::order::key_after(prev.as_deref()))
                    .unwrap_or_else(|_| "a0".into());
                fields.insert("order".into(), Value::String(key.clone()));
                match (found, m.get(txn, id)) {
                    (Some((_, old_fields)), Some(Out::YMap(row))) => {
                        update_fields(&row, txn, old_fields, &fields);
                    }
                    _ => {
                        let prelim = MapPrelim::from_iter(
                            fields
                                .iter()
                                .map(|(k, v)| (k.as_str(), In::Any(json_to_any(v)))),
                        );
                        m.insert(txn, id, prelim);
                    }
                }
                prev = Some(key);
            }
        }
    }
}

/// Writes the fields of `new` that differ from `old`. An object still in
/// the M1 single-value form is converted to the nested form first. Returns
/// false when the object is no longer in the document.
pub(crate) fn update(
    objects: &MapRef,
    txn: &mut TransactionMut,
    old: &ObjectJson,
    new: &ObjectJson,
) -> bool {
    let Some(id) = super::id_of(new) else {
        return false;
    };
    match objects.get(txn, id) {
        Some(Out::YMap(m)) => {
            update_fields(&m, txn, old, new);
            true
        }
        Some(_) => {
            insert(objects, txn, new);
            true
        }
        None => false,
    }
}

/// Splices text into a text box's `md` or a table cell's `md` (UTF-16
/// offsets), so concurrent typing merges per character.
pub(crate) fn splice_text(
    objects: &MapRef,
    txn: &mut TransactionMut,
    current: &ObjectJson,
    cell: Option<&str>,
    start: u32,
    len: u32,
    text: &str,
) -> bool {
    let Some(id) = super::id_of(current) else {
        return false;
    };
    // Convert an M1 object, or create a missing cell, first.
    let map = match objects.get(txn, id) {
        Some(Out::YMap(m)) => m,
        Some(_) => {
            insert(objects, txn, current);
            match objects.get(txn, id) {
                Some(Out::YMap(m)) => m,
                _ => return false,
            }
        }
        None => return false,
    };
    let target = match cell {
        None => map,
        Some(key) => {
            let cells = match map.get(txn, "cells") {
                Some(Out::YMap(c)) => c,
                _ => {
                    map.insert(txn, "cells", MapPrelim::default());
                    match map.get(txn, "cells") {
                        Some(Out::YMap(c)) => c,
                        _ => return false,
                    }
                }
            };
            match cells.get(txn, key) {
                Some(Out::YMap(c)) => c,
                _ => {
                    cells.insert(txn, key, MapPrelim::default());
                    match cells.get(txn, key) {
                        Some(Out::YMap(c)) => c,
                        _ => return false,
                    }
                }
            }
        }
    };
    let t = match target.get(txn, "md") {
        Some(Out::YText(t)) => t,
        other => {
            let old = match other {
                Some(Out::Any(yrs::Any::String(s))) => s.to_string(),
                _ => String::new(),
            };
            target.insert(txn, "md", TextPrelim::new(old));
            match target.get(txn, "md") {
                Some(Out::YText(t)) => t,
                _ => return false,
            }
        }
    };
    let total = t.len(txn);
    let start = start.min(total);
    let len = len.min(total - start);
    if len > 0 {
        t.remove_range(txn, start, len);
    }
    if !text.is_empty() {
        t.insert(txn, start, text);
    }
    true
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;
    use yrs::{Doc, Transact};

    fn obj(v: Value) -> ObjectJson {
        v.as_object().unwrap().clone()
    }

    #[test]
    fn nested_round_trip_and_field_merge() {
        let doc_a = Doc::new();
        let objects_a = doc_a.get_or_insert_map("objects");
        let table = obj(json!({
            "type": "table", "id": "o-t", "x": 1, "y": 2,
            "rows": [{"id": "r1", "h": 28, "header": true}, {"id": "r2", "h": 28}],
            "cols": [{"id": "c1", "w": 100}],
            "cells": {"r1:c1": {"md": "Phase", "bg": null}}
        }));
        {
            let mut txn = doc_a.transact_mut();
            insert(&objects_a, &mut txn, &table);
        }
        let read_back = read_all(&objects_a, &doc_a.transact());
        assert_eq!(
            Value::Object(read_back[0].clone()),
            super::super::sorted(Value::Object(table.clone()))
        );

        // Two devices: one moves the table, the other types in a cell.
        let doc_b = Doc::new();
        let objects_b = doc_b.get_or_insert_map("objects");
        {
            let state = doc_a
                .transact()
                .encode_state_as_update_v1(&Default::default());
            doc_b
                .transact_mut()
                .apply_update(
                    <yrs::Update as yrs::updates::decoder::Decode>::decode_v1(&state).unwrap(),
                )
                .unwrap();
        }
        let base = read_all(&objects_b, &doc_b.transact())[0].clone();
        let mut moved = base.clone();
        moved.insert("x".into(), json!(50));
        update(&objects_a, &mut doc_a.transact_mut(), &base, &moved);
        splice_text(
            &objects_b,
            &mut doc_b.transact_mut(),
            &base,
            Some("r1:c1"),
            5,
            0,
            " one",
        );
        let ua = doc_a
            .transact()
            .encode_state_as_update_v1(&Default::default());
        let ub = doc_b
            .transact()
            .encode_state_as_update_v1(&Default::default());
        doc_a
            .transact_mut()
            .apply_update(<yrs::Update as yrs::updates::decoder::Decode>::decode_v1(&ub).unwrap())
            .unwrap();
        doc_b
            .transact_mut()
            .apply_update(<yrs::Update as yrs::updates::decoder::Decode>::decode_v1(&ua).unwrap())
            .unwrap();
        let a = read_all(&objects_a, &doc_a.transact());
        let b = read_all(&objects_b, &doc_b.transact());
        assert_eq!(a, b);
        assert_eq!(a[0]["x"], json!(50));
        assert_eq!(a[0]["cells"]["r1:c1"]["md"], json!("Phase one"));
    }

    #[test]
    fn row_order_survives_moves() {
        let doc = Doc::new();
        let objects = doc.get_or_insert_map("objects");
        let t = obj(json!({"type": "table", "id": "o-t",
            "rows": [{"id": "r1"}, {"id": "r2"}, {"id": "r3"}], "cols": [{"id": "c1"}]}));
        insert(&objects, &mut doc.transact_mut(), &t);
        let base = read_all(&objects, &doc.transact())[0].clone();
        let mut moved = base.clone();
        moved.insert(
            "rows".into(),
            json!([{"id": "r3"}, {"id": "r1"}, {"id": "r4", "h": 10}, {"id": "r2"}]),
        );
        update(&objects, &mut doc.transact_mut(), &base, &moved);
        let now = read_all(&objects, &doc.transact())[0].clone();
        let ids: Vec<&str> = now["rows"]
            .as_array()
            .unwrap()
            .iter()
            .map(|r| r["id"].as_str().unwrap())
            .collect();
        assert_eq!(ids, ["r3", "r1", "r4", "r2"]);
        assert_eq!(now["rows"][2]["h"], json!(10));
    }

    #[test]
    fn single_value_objects_convert_on_first_edit() {
        let doc = Doc::new();
        let objects = doc.get_or_insert_map("objects");
        let old = obj(json!({"type": "text", "id": "o-x", "md": "hi", "x": 0, "y": 0}));
        objects.insert(
            &mut doc.transact_mut(),
            "o-x",
            json_to_any(&Value::Object(old.clone())),
        );
        assert_eq!(
            read_all(&objects, &doc.transact()),
            vec![
                super::super::sorted(Value::Object(old.clone()))
                    .as_object()
                    .unwrap()
                    .clone()
            ]
        );
        let mut new = old.clone();
        new.insert("x".into(), json!(9));
        assert!(update(&objects, &mut doc.transact_mut(), &old, &new));
        assert!(matches!(
            objects.get(&doc.transact(), "o-x"),
            Some(Out::YMap(_))
        ));
        assert_eq!(read_all(&objects, &doc.transact())[0]["x"], json!(9));
    }
}
