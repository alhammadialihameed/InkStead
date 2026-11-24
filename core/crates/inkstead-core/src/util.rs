// SPDX-License-Identifier: GPL-3.0-or-later

//! Small helpers: time, atomic file writes, file names and JSON.

use std::collections::{BTreeMap, HashMap};
use std::fs;
use std::io::Write;
use std::path::Path;
use std::sync::Arc;
use std::time::{SystemTime, UNIX_EPOCH};

use serde_json::{Map, Number, Value};
use yrs::Any;

use crate::error::{IoContext, Result};

/// Milliseconds since the Unix epoch.
pub(crate) fn now_ms() -> i64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_millis() as i64)
        .unwrap_or(0)
}

pub(crate) fn mtime_ms(meta: &fs::Metadata) -> i64 {
    meta.modified()
        .ok()
        .and_then(|t| t.duration_since(UNIX_EPOCH).ok())
        .map(|d| d.as_millis() as i64)
        .unwrap_or(0)
}

/// Formats Unix milliseconds as an RFC 3339 UTC timestamp with second
/// precision, for example `2026-10-25T10:00:00Z`.
pub(crate) fn rfc3339_utc(ms: i64) -> String {
    let secs = ms.div_euclid(1000);
    let days = secs.div_euclid(86_400);
    let rem = secs.rem_euclid(86_400);
    // Civil-from-days, Howard Hinnant's algorithm.
    let z = days + 719_468;
    let era = z.div_euclid(146_097);
    let doe = z.rem_euclid(146_097);
    let yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365;
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    let mp = (5 * doy + 2) / 153;
    let day = doy - (153 * mp + 2) / 5 + 1;
    let month = if mp < 10 { mp + 3 } else { mp - 9 };
    let year = yoe + era * 400 + i64::from(month <= 2);
    format!(
        "{year:04}-{month:02}-{day:02}T{:02}:{:02}:{:02}Z",
        rem / 3600,
        rem % 3600 / 60,
        rem % 60
    )
}

/// Writes a file atomically: a temporary file `.<name>.<n>.inkstead-tmp` in the
/// same folder, `fsync`, then a rename over the target. Inside an encrypted
/// notebook the file is written as `<path>.age` (see `vault::files`).
pub(crate) fn write_atomic(path: &Path, bytes: &[u8]) -> Result<()> {
    if let Some(vault) = crate::vault::files::sealed_for(path) {
        return crate::vault::files::write_sealed(&vault, path, bytes);
    }
    write_atomic_raw(path, bytes)
}

/// [`write_atomic`] without the encryption of notebook files.
///
/// A file that already holds `bytes` is left alone, so a cloud provider
/// sees no change when two devices write the same content (M8).
pub(crate) fn write_atomic_raw(path: &Path, bytes: &[u8]) -> Result<()> {
    write_atomic_with(path, bytes, false)
}

/// [`write_atomic_raw`] for a file only this user may read (keys): the
/// file is never readable by others, not even before it is renamed.
pub(crate) fn write_atomic_private(path: &Path, bytes: &[u8]) -> Result<()> {
    write_atomic_with(path, bytes, true)
}

fn write_atomic_with(path: &Path, bytes: &[u8], private: bool) -> Result<()> {
    if fs::metadata(path).is_ok_and(|m| m.is_file() && m.len() == bytes.len() as u64)
        && fs::read(path).is_ok_and(|existing| existing == bytes)
    {
        return Ok(());
    }
    let dir = path.parent().unwrap_or(Path::new("."));
    let name = path
        .file_name()
        .map(|n| n.to_string_lossy().into_owned())
        .unwrap_or_default();
    // A name of its own for each write: two writers of one file at once
    // (two threads, two processes) never share, and so never mix or lose,
    // a temporary file.
    static NEXT: std::sync::atomic::AtomicU64 = std::sync::atomic::AtomicU64::new(0);
    let n = NEXT.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
    let tmp = dir.join(format!(".{name}.{}-{n}.inkstead-tmp", std::process::id()));
    let written = (|| {
        let mut options = fs::OpenOptions::new();
        options.write(true).create_new(true);
        #[cfg(unix)]
        if private {
            use std::os::unix::fs::OpenOptionsExt;
            options.mode(0o600);
        }
        #[cfg(not(unix))]
        let _ = private;
        let mut file = options.open(&tmp).at(&tmp)?;
        file.write_all(bytes).at(&tmp)?;
        file.sync_all().at(&tmp)?;
        drop(file);
        fs::rename(&tmp, path).at(path)
    })();
    if written.is_err() {
        let _ = fs::remove_file(&tmp);
    }
    written
}

/// Writes the file only when its content differs from `bytes`.
/// Returns whether it wrote.
pub(crate) fn write_if_changed(path: &Path, bytes: &[u8]) -> Result<bool> {
    if let Some(vault) = crate::vault::files::sealed_for(path) {
        return crate::vault::files::write_sealed_if_changed(&vault, path, bytes);
    }
    write_if_changed_raw(path, bytes)
}

/// [`write_if_changed`] without the encryption of notebook files.
pub(crate) fn write_if_changed_raw(path: &Path, bytes: &[u8]) -> Result<bool> {
    match fs::read(path) {
        Ok(existing) if existing == bytes => Ok(false),
        _ => write_atomic_raw(path, bytes).map(|_| true),
    }
}

/// Turns a title into a name that is safe on every platform's file system.
/// `:` becomes U+A789 (looks the same), other reserved characters become `-`,
/// and trailing dots and spaces are removed.
pub(crate) fn safe_file_stem(title: &str) -> String {
    let mut out: String = crate::text::nfc(title.trim())
        .trim()
        .chars()
        .map(|c| match c {
            ':' => '\u{A789}',
            '/' | '\\' | '*' | '?' | '"' | '<' | '>' | '|' => '-',
            c if c.is_control() => '-',
            c => c,
        })
        .collect();
    while out.ends_with('.') || out.ends_with(' ') {
        out.pop();
    }
    if out.is_empty() || out.starts_with('.') {
        out.insert_str(0, "Untitled");
    }
    out
}

/// Picks `<stem><suffix>`, or `<stem> (2)<suffix>` and so on, so the name does
/// not collide with an existing entry of `dir` (compared case-insensitively).
pub(crate) fn unique_name(dir: &Path, stem: &str, suffix: &str) -> Result<String> {
    let existing: Vec<String> = match fs::read_dir(dir) {
        Ok(entries) => entries
            .filter_map(|e| e.ok())
            .map(|e| crate::text::nfc(&e.file_name().to_string_lossy()).to_lowercase())
            .collect(),
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => Vec::new(),
        Err(e) => return Err(e).at(dir),
    };
    let mut n = 1;
    loop {
        let candidate = if n == 1 {
            format!("{stem}{suffix}")
        } else {
            format!("{stem} ({n}){suffix}")
        };
        if !existing.contains(&candidate.to_lowercase()) {
            return Ok(crate::text::nfc(&candidate));
        }
        n += 1;
    }
}

/// Serializes JSON with two-space indentation. Arrays that hold only
/// numbers, strings, booleans or null stay on one line, so point lists do not
/// take one line per number. The output ends with a newline.
pub(crate) fn to_pretty_json(value: &Value) -> String {
    let mut out = String::new();
    write_json(&mut out, value, 0);
    out.push('\n');
    out
}

fn is_scalar(v: &Value) -> bool {
    !matches!(v, Value::Array(_) | Value::Object(_))
}

fn indent(out: &mut String, level: usize) {
    for _ in 0..level {
        out.push_str("  ");
    }
}

fn write_json(out: &mut String, value: &Value, level: usize) {
    match value {
        Value::Array(items) if items.is_empty() => out.push_str("[]"),
        Value::Array(items) if items.iter().all(is_scalar) => {
            out.push('[');
            for (i, item) in items.iter().enumerate() {
                if i > 0 {
                    out.push_str(", ");
                }
                out.push_str(&item.to_string());
            }
            out.push(']');
        }
        Value::Array(items) => {
            out.push_str("[\n");
            for (i, item) in items.iter().enumerate() {
                indent(out, level + 1);
                write_json(out, item, level + 1);
                if i + 1 < items.len() {
                    out.push(',');
                }
                out.push('\n');
            }
            indent(out, level);
            out.push(']');
        }
        Value::Object(map) if map.is_empty() => out.push_str("{}"),
        Value::Object(map) => {
            out.push_str("{\n");
            for (i, (key, item)) in map.iter().enumerate() {
                indent(out, level + 1);
                out.push_str(&Value::String(key.clone()).to_string());
                out.push_str(": ");
                write_json(out, item, level + 1);
                if i + 1 < map.len() {
                    out.push(',');
                }
                out.push('\n');
            }
            indent(out, level);
            out.push('}');
        }
        scalar => out.push_str(&scalar.to_string()),
    }
}

/// Converts JSON to a Yrs value. Integers stay integers, so they come back
/// unchanged.
pub(crate) fn json_to_any(value: &Value) -> Any {
    match value {
        Value::Null => Any::Null,
        Value::Bool(b) => Any::Bool(*b),
        Value::Number(n) => match n.as_i64() {
            Some(i) => Any::from(i),
            None => Any::from(n.as_f64().unwrap_or(0.0)),
        },
        Value::String(s) => Any::String(Arc::from(s.as_str())),
        Value::Array(items) => Any::Array(items.iter().map(json_to_any).collect()),
        Value::Object(map) => Any::Map(Arc::new(
            map.iter()
                .map(|(k, v)| (k.clone(), json_to_any(v)))
                .collect::<HashMap<_, _>>(),
        )),
    }
}

/// Converts a Yrs value back to JSON. Map keys come out sorted, because Yrs
/// does not keep their order.
pub(crate) fn any_to_json(value: &Any) -> Value {
    match value {
        Any::Null | Any::Undefined => Value::Null,
        Any::Bool(b) => Value::Bool(*b),
        Any::Number(n) => match (n.as_i64(), n.as_f64()) {
            (Some(i), _) if matches!(n, yrs::Number::Int(_)) => Value::from(i),
            (_, Some(f)) => Number::from_f64(f)
                .map(Value::Number)
                .unwrap_or(Value::Null),
            _ => Value::Null,
        },
        Any::String(s) => Value::String(s.to_string()),
        Any::Buffer(bytes) => Value::Array(bytes.iter().map(|b| Value::from(*b)).collect()),
        Any::Array(items) => Value::Array(items.iter().map(any_to_json).collect()),
        Any::Map(map) => {
            let sorted: BTreeMap<_, _> = map.iter().collect();
            let mut out = Map::new();
            for (k, v) in sorted {
                out.insert(k.clone(), any_to_json(v));
            }
            Value::Object(out)
        }
    }
}

const B64: &[u8; 64] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_";

/// Base64 with the URL-safe alphabet and no padding (RFC 4648, section 5).
pub fn b64_encode(bytes: &[u8]) -> String {
    let mut out = String::with_capacity(bytes.len().div_ceil(3) * 4);
    for chunk in bytes.chunks(3) {
        let n = chunk.len();
        let v = (u32::from(chunk[0]) << 16)
            | (u32::from(*chunk.get(1).unwrap_or(&0)) << 8)
            | u32::from(*chunk.get(2).unwrap_or(&0));
        for i in 0..=n {
            out.push(B64[((v >> (18 - 6 * i)) & 63) as usize] as char);
        }
    }
    out
}

/// Decodes [`b64_encode`] output; padding and the standard alphabet's `+`
/// and `/` are accepted too.
pub fn b64_decode(text: &str) -> Option<Vec<u8>> {
    let mut out = Vec::with_capacity(text.len() * 3 / 4);
    let mut acc = 0u32;
    let mut bits = 0;
    for c in text.bytes() {
        let v = match c {
            b'A'..=b'Z' => c - b'A',
            b'a'..=b'z' => c - b'a' + 26,
            b'0'..=b'9' => c - b'0' + 52,
            b'-' | b'+' => 62,
            b'_' | b'/' => 63,
            b'=' => break,
            _ => return None,
        };
        acc = (acc << 6) | u32::from(v);
        bits += 6;
        if bits >= 8 {
            bits -= 8;
            out.push((acc >> bits) as u8);
        }
    }
    Some(out)
}

/// Lowercase hexadecimal.
pub fn hex(bytes: &[u8]) -> String {
    bytes.iter().map(|b| format!("{b:02x}")).collect()
}

pub fn unhex(text: &str) -> Option<Vec<u8>> {
    if !text.len().is_multiple_of(2) {
        return None;
    }
    (0..text.len())
        .step_by(2)
        .map(|i| u8::from_str_radix(text.get(i..i + 2)?, 16).ok())
        .collect()
}

/// Sorts a JSON object's keys.
pub(crate) fn sorted_object(map: Map<String, Value>) -> Map<String, Value> {
    let sorted: BTreeMap<_, _> = map.into_iter().collect();
    sorted.into_iter().collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn writers_of_one_file_at_once_never_mix() {
        let dir = tempfile::tempdir().unwrap();
        let path = Arc::new(dir.path().join("derived.json"));
        let handles: Vec<_> = (0..8u8)
            .map(|t| {
                let path = Arc::clone(&path);
                std::thread::spawn(move || {
                    let mut failed = 0;
                    for round in 0..150u32 {
                        let bytes = vec![b'a' + t; 4096 + (round as usize % 7)];
                        failed += usize::from(write_atomic_raw(&path, &bytes).is_err());
                    }
                    failed
                })
            })
            .collect();
        let failed: usize = handles.into_iter().map(|h| h.join().unwrap()).sum();
        assert_eq!(failed, 0, "writes failed");
        let bytes = fs::read(&*path).unwrap();
        assert!(bytes.iter().all(|b| *b == bytes[0]), "mixed content");
        let left: Vec<_> = fs::read_dir(dir.path())
            .unwrap()
            .flatten()
            .filter(|e| e.file_name().to_string_lossy().ends_with(".inkstead-tmp"))
            .collect();
        assert!(left.is_empty(), "{left:?}");
    }

    #[test]
    fn formats_rfc3339() {
        assert_eq!(rfc3339_utc(0), "1970-01-01T00:00:00Z");
        assert_eq!(rfc3339_utc(1_761_386_400_000), "2025-10-25T10:00:00Z");
        assert_eq!(rfc3339_utc(951_782_400_000), "2000-02-29T00:00:00Z");
    }

    #[test]
    fn safe_names() {
        assert_eq!(safe_file_stem("Lesson 1: intro"), "Lesson 1\u{A789} intro");
        assert_eq!(safe_file_stem("a/b?c."), "a-b-c");
        assert_eq!(safe_file_stem("   "), "Untitled");
        assert_eq!(safe_file_stem(".hidden"), "Untitled.hidden");
        assert_eq!(safe_file_stem("علم الأحياء"), "علم الأحياء");
    }

    #[test]
    fn pretty_json_keeps_scalar_arrays_inline() {
        let v: Value = serde_json::from_str(r#"{"a":[1,2,3],"b":[{"c":[]}],"d":{}}"#).unwrap();
        assert_eq!(
            to_pretty_json(&v),
            "{\n  \"a\": [1, 2, 3],\n  \"b\": [\n    {\n      \"c\": []\n    }\n  ],\n  \"d\": {}\n}\n"
        );
    }

    #[test]
    fn base64_and_hex() {
        for data in [&b""[..], b"f", b"fo", b"foo", b"foob", b"\xff\x00\xfe"] {
            assert_eq!(b64_decode(&b64_encode(data)).unwrap(), data);
            assert_eq!(unhex(&hex(data)).unwrap(), data);
        }
        assert_eq!(b64_encode(b"foobar"), "Zm9vYmFy");
        assert_eq!(b64_decode("Zm8=").unwrap(), b"fo");
        assert!(b64_decode("a*b").is_none());
    }

    #[test]
    fn json_any_round_trip() {
        let v: Value =
            serde_json::from_str(r#"{"z":1,"a":[1.5,true,null,"x"],"m":{"k":-3}}"#).unwrap();
        let back = any_to_json(&json_to_any(&v));
        assert_eq!(
            serde_json::to_string(&back).unwrap(),
            r#"{"a":[1.5,true,null,"x"],"m":{"k":-3},"z":1}"#
        );
    }
}
