// SPDX-License-Identifier: GPL-3.0-or-later

//! Tables (PAG-16): rows and columns with ids, cells keyed `row:col`, no
//! merged cells (Q-PAG-12).
//!
//! ```json
//! { "type": "table", "id": "o-...", "x": 72, "y": 140, "rot": 0,
//!   "cols": [{ "id": "c1", "w": 120 }],
//!   "rows": [{ "id": "r1", "h": 28, "header": true }],
//!   "cells": { "r1:c1": { "md": "Phase", "bg": null } },
//!   "style": { "borders": "all", "dir": "ltr" } }
//! ```
//!
//! In a right-to-left table (`style.dir` `rtl`) the first column is on the
//! right. Strokes that start in a cell get `anchor: { object, cell }` and
//! move with the table; their points stay in page coordinates.

use serde_json::{Map, Value, json};

use super::{ObjectJson, num};

type P = (f64, f64);

const DEFAULT_COL: f64 = 100.0;
const DEFAULT_ROW: f64 = 28.0;

fn new_id(prefix: char) -> String {
    let u = ulid::Ulid::generate().to_string();
    format!("{prefix}{}", u[16..].to_ascii_lowercase())
}

fn list<'a>(obj: &'a ObjectJson, key: &str) -> Vec<&'a Map<String, Value>> {
    obj.get(key)
        .and_then(Value::as_array)
        .map(|a| a.iter().filter_map(Value::as_object).collect())
        .unwrap_or_default()
}

fn ids(obj: &ObjectJson, key: &str) -> Vec<String> {
    list(obj, key)
        .iter()
        .filter_map(|m| m.get("id").and_then(Value::as_str).map(str::to_owned))
        .collect()
}

pub fn row_ids(obj: &ObjectJson) -> Vec<String> {
    ids(obj, "rows")
}

pub fn col_ids(obj: &ObjectJson) -> Vec<String> {
    ids(obj, "cols")
}

pub fn cell_key(row: &str, col: &str) -> String {
    format!("{row}:{col}")
}

/// True for a right-to-left table.
pub fn is_rtl(obj: &ObjectJson) -> bool {
    obj.get("style")
        .and_then(|s| s.get("dir"))
        .and_then(Value::as_str)
        == Some("rtl")
}

fn widths(obj: &ObjectJson) -> Vec<f64> {
    list(obj, "cols")
        .iter()
        .map(|c| c.get("w").and_then(Value::as_f64).unwrap_or(DEFAULT_COL))
        .collect()
}

fn heights(obj: &ObjectJson) -> Vec<f64> {
    list(obj, "rows")
        .iter()
        .map(|r| r.get("h").and_then(Value::as_f64).unwrap_or(DEFAULT_ROW))
        .collect()
}

/// Width and height of the whole table.
pub fn size(obj: &ObjectJson) -> (f64, f64) {
    (widths(obj).iter().sum(), heights(obj).iter().sum())
}

/// Fills in a new table: `rows` and `cols` may be counts (`"rows": 3`),
/// which become lists of ids. The first row is a header row.
pub fn normalize(obj: &mut ObjectJson) {
    let count = |v: Option<&Value>, default: u64| match v {
        Some(Value::Number(n)) => n.as_u64().unwrap_or(default).clamp(1, 50),
        Some(Value::Array(_)) => 0,
        _ => default,
    };
    let nrows = count(obj.get("rows"), 3);
    if nrows > 0 {
        let rows: Vec<Value> = (0..nrows)
            .map(|i| {
                let mut r = json!({ "id": new_id('r'), "h": DEFAULT_ROW });
                if i == 0 {
                    r["header"] = json!(true);
                }
                r
            })
            .collect();
        obj.insert("rows".into(), Value::Array(rows));
    }
    let ncols = count(obj.get("cols"), 3);
    if ncols > 0 {
        let cols: Vec<Value> = (0..ncols)
            .map(|_| json!({ "id": new_id('c'), "w": DEFAULT_COL }))
            .collect();
        obj.insert("cols".into(), Value::Array(cols));
    }
    obj.entry("cells").or_insert_with(|| json!({}));
    obj.remove("w");
    obj.remove("h");
}

/// Scales columns by `sx` and rows by `sy`.
pub fn scale(obj: &mut ObjectJson, sx: f64, sy: f64) {
    for (key, field, s) in [("cols", "w", sx), ("rows", "h", sy)] {
        if let Some(Value::Array(items)) = obj.get_mut(key) {
            for item in items.iter_mut() {
                if let Some(m) = item.as_object_mut() {
                    let v = m
                        .get(field)
                        .and_then(Value::as_f64)
                        .unwrap_or(if key == "cols" {
                            DEFAULT_COL
                        } else {
                            DEFAULT_ROW
                        });
                    m.insert(field.into(), num(v * s));
                }
            }
        }
    }
}

/// The box of a cell in table coordinates (before rotation, origin at the
/// table's top left).
pub fn cell_local_rect(obj: &ObjectJson, row: &str, col: &str) -> Option<(f64, f64, f64, f64)> {
    let rows = row_ids(obj);
    let cols = col_ids(obj);
    let ri = rows.iter().position(|r| r == row)?;
    let ci = cols.iter().position(|c| c == col)?;
    let ws = widths(obj);
    let hs = heights(obj);
    let total: f64 = ws.iter().sum();
    let mut x: f64 = ws[..ci].iter().sum();
    if is_rtl(obj) {
        x = total - x - ws[ci];
    }
    let y: f64 = hs[..ri].iter().sum();
    Some((x, y, ws[ci], hs[ri]))
}

fn to_local(obj: &ObjectJson, p: P) -> P {
    let (x, y, w, h) = super::rect_of(obj);
    let rot = super::rotation(obj).to_radians();
    let c = (x + w / 2.0, y + h / 2.0);
    let (s, co) = (-rot).sin_cos();
    let (dx, dy) = (p.0 - c.0, p.1 - c.1);
    (dx * co - dy * s + w / 2.0, dx * s + dy * co + h / 2.0)
}

/// The cell under a page point, as `(row id, col id)`.
pub fn cell_at(obj: &ObjectJson, p: P) -> Option<(String, String)> {
    let (lx, ly) = to_local(obj, p);
    let ws = widths(obj);
    let hs = heights(obj);
    let total: f64 = ws.iter().sum();
    if lx < 0.0 || ly < 0.0 || lx > total || ly > hs.iter().sum::<f64>() {
        return None;
    }
    let lx = if is_rtl(obj) { total - lx } else { lx };
    let mut acc = 0.0;
    let ci = ws.iter().position(|w| {
        acc += w;
        lx <= acc
    })?;
    acc = 0.0;
    let ri = hs.iter().position(|h| {
        acc += h;
        ly <= acc
    })?;
    Some((row_ids(obj)[ri].clone(), col_ids(obj)[ci].clone()))
}

/// The page transform `[a, b, c, d, e, f]` that maps table coordinates to
/// page coordinates.
pub fn local_to_page(obj: &ObjectJson) -> [f64; 6] {
    let (x, y, w, h) = super::rect_of(obj);
    let rot = super::rotation(obj).to_radians();
    let (s, c) = rot.sin_cos();
    let (cx, cy) = (x + w / 2.0, y + h / 2.0);
    // Translate by -w/2, -h/2, rotate, translate to the center.
    let e = cx - (w / 2.0) * c + (h / 2.0) * s;
    let f = cy - (w / 2.0) * s - (h / 2.0) * c;
    [c, s, -s, c, e, f]
}

/// Cell text (`md`), empty when the cell has none.
pub fn cell_text(obj: &ObjectJson, key: &str) -> String {
    obj.get("cells")
        .and_then(|c| c.get(key))
        .and_then(|c| c.get("md"))
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_owned()
}

/// Sets a cell's text, creating the cell when needed.
pub fn set_cell_text(obj: &mut ObjectJson, key: &str, text: &str) {
    let cells = obj
        .entry("cells")
        .or_insert_with(|| json!({}))
        .as_object_mut();
    if let Some(cells) = cells {
        let cell = cells.entry(key.to_owned()).or_insert_with(|| json!({}));
        if let Some(c) = cell.as_object_mut() {
            c.insert("md".into(), json!(text));
        }
    }
}

/// A table edit (`insertRow`, `insertCol`, `deleteRow`, `deleteCol`,
/// `moveRow`, `moveCol`). Returns the ids of rows or columns removed, so
/// their anchored ink can be deleted too.
pub fn edit(
    obj: &mut ObjectJson,
    op: &str,
    index: usize,
    to: usize,
) -> Result<Vec<String>, String> {
    let (key, prefix, field, default) = match op {
        "insertRow" | "deleteRow" | "moveRow" => ("rows", 'r', "h", DEFAULT_ROW),
        "insertCol" | "deleteCol" | "moveCol" => ("cols", 'c', "w", DEFAULT_COL),
        other => return Err(format!("unknown table operation {other:?}")),
    };
    let mut items: Vec<Value> = obj
        .get(key)
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    let mut removed = Vec::new();
    match op {
        "insertRow" | "insertCol" => {
            let at = index.min(items.len());
            // A new row or column copies the size of its neighbor.
            let size = items
                .get(at.saturating_sub(1))
                .or(items.get(at))
                .and_then(|v| v.get(field))
                .and_then(Value::as_f64)
                .unwrap_or(default);
            items.insert(at, json!({ "id": new_id(prefix), field: num(size) }));
        }
        "deleteRow" | "deleteCol" => {
            if index >= items.len() {
                return Err(format!("no {} at {index}", &key[..3]));
            }
            if items.len() == 1 {
                return Err("a table keeps at least one row and one column".into());
            }
            let gone = items.remove(index);
            if let Some(id) = gone.get("id").and_then(Value::as_str) {
                removed.push(id.to_owned());
                if let Some(Value::Object(cells)) = obj.get_mut("cells") {
                    let is_row = key == "rows";
                    cells.retain(|k, _| {
                        let mut parts = k.splitn(2, ':');
                        let (r, c) = (parts.next().unwrap_or(""), parts.next().unwrap_or(""));
                        if is_row { r != id } else { c != id }
                    });
                }
            }
        }
        _ => {
            if index >= items.len() {
                return Err(format!("no {} at {index}", &key[..3]));
            }
            let item = items.remove(index);
            items.insert(to.min(items.len()), item);
        }
    }
    obj.insert(key.into(), Value::Array(items));
    Ok(removed)
}

fn escape_md(s: &str) -> String {
    s.replace('\n', " ").replace('|', "\\|")
}

/// The table as a GFM Markdown table. The first row is the header row.
pub fn markdown(obj: &ObjectJson) -> String {
    let rows = row_ids(obj);
    let cols = col_ids(obj);
    let mut out = String::new();
    for (i, r) in rows.iter().enumerate() {
        out.push('|');
        for c in &cols {
            out.push(' ');
            out.push_str(&escape_md(&cell_text(obj, &cell_key(r, c))));
            out.push_str(" |");
        }
        out.push('\n');
        if i == 0 {
            out.push('|');
            for _ in &cols {
                out.push_str(" --- |");
            }
            out.push('\n');
        }
    }
    out
}

/// The table as tab-separated values, for spreadsheets.
pub fn tsv(obj: &ObjectJson) -> String {
    let rows = row_ids(obj);
    let cols = col_ids(obj);
    let mut out = String::new();
    for r in &rows {
        let line: Vec<String> = cols
            .iter()
            .map(|c| cell_text(obj, &cell_key(r, c)).replace(['\t', '\n'], " "))
            .collect();
        out.push_str(&line.join("\t"));
        out.push('\n');
    }
    out
}

/// True when the table still has the cell `row:col`.
pub fn has_cell(obj: &ObjectJson, key: &str) -> bool {
    let mut parts = key.splitn(2, ':');
    let (r, c) = (parts.next().unwrap_or(""), parts.next().unwrap_or(""));
    row_ids(obj).iter().any(|x| x == r) && col_ids(obj).iter().any(|x| x == c)
}

/// Splits a cell key into row and column ids.
pub fn split_key(key: &str) -> Option<(&str, &str)> {
    key.split_once(':')
}

/// Width of a column by id, when present.
pub fn col_width(obj: &ObjectJson, col: &str) -> Option<f64> {
    list(obj, "cols")
        .iter()
        .find(|c| c.get("id").and_then(Value::as_str) == Some(col))
        .map(|c| c.get("w").and_then(Value::as_f64).unwrap_or(DEFAULT_COL))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn table(rows: u64, cols: u64) -> ObjectJson {
        let mut o =
            json!({"type": "table", "id": "o-t", "x": 10, "y": 20, "rows": rows, "cols": cols})
                .as_object()
                .unwrap()
                .clone();
        normalize(&mut o);
        o
    }

    #[test]
    fn layout_and_hit_test() {
        let t = table(2, 3);
        assert_eq!(size(&t), (300.0, 56.0));
        let rows = row_ids(&t);
        let cols = col_ids(&t);
        assert_eq!(
            cell_at(&t, (150.0, 60.0)),
            Some((rows[1].clone(), cols[1].clone()))
        );
        assert_eq!(cell_at(&t, (5.0, 60.0)), None);
        let mut rtl = t.clone();
        rtl.insert("style".into(), json!({"dir": "rtl"}));
        assert_eq!(cell_at(&rtl, (20.0, 30.0)).unwrap().1, cols[2]);
    }

    #[test]
    fn edits_markdown_and_tsv() {
        let mut t = table(2, 2);
        let rows = row_ids(&t);
        let cols = col_ids(&t);
        set_cell_text(&mut t, &cell_key(&rows[0], &cols[0]), "Phase");
        set_cell_text(&mut t, &cell_key(&rows[0], &cols[1]), "a|b");
        set_cell_text(&mut t, &cell_key(&rows[1], &cols[0]), "Pro");
        assert_eq!(
            markdown(&t),
            "| Phase | a\\|b |\n| --- | --- |\n| Pro |  |\n"
        );
        assert_eq!(tsv(&t), "Phase\ta|b\nPro\t\n");
        edit(&mut t, "insertCol", 1, 0).unwrap();
        assert_eq!(col_ids(&t).len(), 3);
        let removed = edit(&mut t, "deleteRow", 0, 0).unwrap();
        assert_eq!(removed, vec![rows[0].clone()]);
        assert_eq!(cell_text(&t, &cell_key(&rows[0], &cols[0])), "");
        assert_eq!(cell_text(&t, &cell_key(&rows[1], &cols[0])), "Pro");
        edit(&mut t, "moveCol", 0, 2).unwrap();
        assert_eq!(col_ids(&t)[2], cols[0]);
        assert!(edit(&mut t, "deleteRow", 0, 0).is_err());
    }

    #[test]
    fn local_to_page_maps_corners() {
        let mut t = table(1, 1);
        t.insert("rot".into(), json!(90));
        let m = local_to_page(&t);
        let cs = super::super::corners(&t);
        let p = (m[4], m[5]);
        assert!((p.0 - cs[0].0).abs() < 1e-9 && (p.1 - cs[0].1).abs() < 1e-9);
    }
}
