// SPDX-License-Identifier: GPL-3.0-or-later

//! Sending a report: a Sentry-protocol envelope to a GlitchTip (or Sentry)
//! server, or an email. Built by hand, no SDK: the event holds only the
//! fields of the report, no user, no server name, no device id.

use std::time::Duration;

use serde_json::{Value, json};

use super::images::DebugImage;
use super::store::CrashReport;
use crate::error::{Error, Result};

/// A parsed DSN: `https://<key>@<host>[:port][/path]/<project>`.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Dsn {
    pub key: String,
    /// `https://host[:port][/path]`, without the project.
    pub base: String,
    pub project: String,
}

impl Dsn {
    pub fn parse(dsn: &str) -> Result<Self> {
        let bad = || Error::InvalidArgument("not a crash server address (DSN)".to_owned());
        let dsn = dsn.trim();
        let (scheme, rest) = dsn.split_once("://").ok_or_else(bad)?;
        if scheme != "https" && scheme != "http" {
            return Err(bad());
        }
        let (key, rest) = rest.split_once('@').ok_or_else(bad)?;
        let key = key.split(':').next().unwrap_or("");
        let rest = rest.trim_end_matches('/');
        let (host_path, project) = rest.rsplit_once('/').ok_or_else(bad)?;
        if key.is_empty()
            || host_path.is_empty()
            || project.is_empty()
            || !project.bytes().all(|b| b.is_ascii_alphanumeric())
        {
            return Err(bad());
        }
        Ok(Dsn {
            key: key.to_owned(),
            base: format!("{scheme}://{host_path}"),
            project: project.to_owned(),
        })
    }

    /// Where the envelope goes.
    pub fn envelope_url(&self) -> String {
        format!("{}/api/{}/envelope/", self.base, self.project)
    }

    /// The `X-Sentry-Auth` header.
    pub fn auth_header(&self) -> String {
        format!(
            "Sentry sentry_version=7, sentry_key={}, sentry_client=inkstead-core/{}",
            self.key,
            env!("CARGO_PKG_VERSION")
        )
    }
}

/// A report as an email: the app opens the mail composer with it, so the
/// person sends it themselves.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct CrashEmail {
    pub to: String,
    pub subject: String,
    pub body: String,
}

impl CrashEmail {
    /// A `mailto:` link with subject and body.
    pub fn mailto_url(&self) -> String {
        format!(
            "mailto:{}?subject={}&body={}",
            self.to,
            percent(&self.subject),
            percent(&self.body)
        )
    }
}

fn percent(text: &str) -> String {
    let mut out = String::with_capacity(text.len() * 3);
    for b in text.bytes() {
        if b.is_ascii_alphanumeric() || matches!(b, b'-' | b'_' | b'.' | b'~') {
            out.push(b as char);
        } else {
            out.push_str(&format!("%{b:02X}"));
        }
    }
    out
}

/// The process a report came from and its kind there: `widgets:signal` is
/// a signal in the widget extension; a kind without a prefix is the app.
fn process_and_kind(kind: &str) -> (&str, &str) {
    kind.split_once(':').unwrap_or(("app", kind))
}

fn platform(kind: &str) -> &'static str {
    match process_and_kind(kind).1 {
        "rust-panic" => "native",
        "swift-exception" | "signal" | "metrickit" => "cocoa",
        "kotlin-exception" | "exit-info" | "anr" => "java",
        "arkts-error" | "app-crash" | "app-freeze" => "javascript",
        _ => "other",
    }
}

/// The Sentry event for a report. This is what View shows and what is
/// sent, field for field.
pub(crate) fn event(r: &CrashReport) -> Value {
    // Sentry wants the oldest frame first.
    let platform = platform(&r.kind);
    let frames: Vec<Value> = r
        .frames
        .iter()
        .rev()
        .map(|f| frame(f, platform, &r.images))
        .collect();
    let breadcrumbs: Vec<Value> = r.log.iter().map(|l| json!({ "message": l })).collect();
    let mut exception = json!({
        "type": r.error_type,
        "value": r.message,
        "mechanism": { "type": r.kind, "handled": false },
    });
    if !frames.is_empty() {
        exception["stacktrace"] = json!({ "frames": frames });
    }
    let mut event = json!({
        "event_id": r.event_id,
        "timestamp": r.created_ms as f64 / 1000.0,
        "platform": platform,
        // A freeze the app may have lived through: an error, not a crash.
        "level": if matches!(process_and_kind(&r.kind).1, "app-freeze" | "anr") { "error" } else { "fatal" },
        "release": format!("inkstead@{}", r.app_version),
        "environment": r.channel,
        "exception": { "values": [exception] },
        "breadcrumbs": { "values": breadcrumbs },
        "tags": {
            "error_codes": r.codes.join(","),
            "early": r.early.to_string(),
            "process": process_and_kind(&r.kind).0,
        },
        "contexts": {
            "app": { "app_version": r.app_version },
            "os": { "name": r.os_name, "version": r.os_version },
            "device": {
                "model": r.device_model,
                "memory_size": r.memory_mb * 1024 * 1024,
            },
        },
    });
    if !r.images.is_empty() {
        let images: Vec<Value> = r.images.iter().map(DebugImage::to_json).collect();
        event["debug_meta"] = json!({ "images": images });
    }
    event
}

/// One frame as Sentry reads it: with its address and binary, or its
/// class, method and line, when the text has them; else the text as the
/// function.
pub(crate) fn frame(f: &str, platform: &str, images: &[DebugImage]) -> Value {
    let parsed = match platform {
        "java" => java_frame(f),
        "javascript" => script_frame(f).or_else(|| native_frame(f, images)),
        _ => native_frame(f, images).or_else(|| apple_frame(f)),
    };
    parsed.unwrap_or_else(|| json!({ "function": f }))
}

/// `#00 pc 0x1234 libinkstead_ffi.so (symbol+16)`: the address relative to
/// the binary, which an image names (absolute when no binary was found).
fn native_frame(f: &str, images: &[DebugImage]) -> Option<Value> {
    let mut words = f.trim().splitn(5, ' ');
    let n = words.next()?;
    if !n.starts_with('#') || words.next()? != "pc" {
        return None;
    }
    let pc = words.next()?;
    let pc = u64::from_str_radix(pc.strip_prefix("0x").unwrap_or(pc), 16).ok()?;
    let Some(file) = words.next() else {
        return Some(json!({ "instruction_addr": format!("{pc:#x}") }));
    };
    let symbol = words
        .next()
        .map(|s| s.trim().trim_start_matches('(').trim_end_matches(')'))
        .map(|s| s.rsplit_once('+').map_or(s, |(name, _)| name))
        .unwrap_or("");
    let mut v = json!({ "package": file });
    if !symbol.is_empty() {
        v["function"] = json!(symbol);
    }
    match images.iter().position(|i| i.code_file == file) {
        Some(i) if images[i].image_addr > 0 => {
            v["instruction_addr"] = json!(format!("{:#x}", images[i].image_addr + pc));
        }
        Some(i) => {
            v["instruction_addr"] = json!(format!("{pc:#x}"));
            v["addr_mode"] = json!(format!("rel:{i}"));
        }
        // No image to place it: the text stays readable as it is.
        None => v["function"] = json!(f),
    }
    Some(v)
}

/// `3   Inkstead   0x0000000102a3c4d8 $s8Inkstead…F + 120`, as
/// `backtrace_symbols` and `callStackSymbols` write it: an absolute address.
fn apple_frame(f: &str) -> Option<Value> {
    let mut words = f.split_whitespace();
    if !words.next()?.bytes().all(|b| b.is_ascii_digit()) {
        return None;
    }
    let package = words.next()?;
    let addr = words.next()?.strip_prefix("0x")?;
    let addr = u64::from_str_radix(addr, 16).ok()?;
    let rest: Vec<&str> = words.collect();
    let function = match rest.as_slice() {
        [name @ .., "+", _] => name.join(" "),
        all => all.join(" "),
    };
    let mut v = json!({ "package": package, "instruction_addr": format!("{addr:#x}") });
    if !function.is_empty() {
        v["function"] = json!(function);
    }
    Some(v)
}

/// `at org.inkstead.app.Foo.bar(Foo.kt:12)`, or R8's `a.b.c(SourceFile:3)`:
/// class, method and line, which the R8 mapping turns back.
fn java_frame(f: &str) -> Option<Value> {
    let f = f.trim().strip_prefix("at ").unwrap_or(f.trim());
    let (call, place) = f.strip_suffix(')')?.split_once('(')?;
    let (module, function) = call.rsplit_once('.')?;
    if module.is_empty() || function.is_empty() || call.contains(' ') {
        return None;
    }
    let mut v = json!({ "module": module, "function": function });
    let (file, line) = match place.rsplit_once(':') {
        Some((file, line)) => (file, line.parse::<u32>().ok()),
        None => (place, None),
    };
    if !file.is_empty() {
        v["filename"] = json!(file);
    }
    if let Some(line) = line {
        v["lineno"] = json!(line);
    }
    Some(v)
}

/// `at render (Index.ts:12:5)` from an ArkTS stack: function, file, line
/// and column.
fn script_frame(f: &str) -> Option<Value> {
    let f = f.trim().strip_prefix("at ")?;
    let (function, place) = match f.strip_suffix(')').and_then(|s| s.split_once(" (")) {
        Some((function, place)) => (function, place),
        None => ("", f),
    };
    let mut parts = place.rsplitn(3, ':');
    let col = parts.next()?.parse::<u32>().ok()?;
    let line = parts.next()?.parse::<u32>().ok()?;
    let file = parts.next()?;
    let mut v = json!({ "filename": file, "lineno": line, "colno": col });
    if !function.is_empty() {
        v["function"] = json!(function);
    }
    Some(v)
}

/// The envelope body: header, item header, event.
pub(crate) fn envelope(r: &CrashReport) -> Vec<u8> {
    let event = event(r).to_string();
    let header = json!({ "event_id": r.event_id });
    let item =
        json!({ "type": "event", "length": event.len(), "content_type": "application/json" });
    format!("{header}\n{item}\n{event}\n").into_bytes()
}

/// Sends one report. A failure (no network, server down) leaves it in the
/// queue for the next try.
pub(crate) fn post(dsn: &Dsn, r: &CrashReport) -> Result<()> {
    let body = envelope(r);
    let url = dsn.envelope_url();
    let auth = dsn.auth_header();
    crate::sync::runtime().block_on(async move {
        let client = reqwest::Client::builder()
            .connect_timeout(Duration::from_secs(15))
            .timeout(Duration::from_secs(30))
            .user_agent(concat!("inkstead-core/", env!("CARGO_PKG_VERSION")))
            .build()
            .map_err(|e| Error::Sync(format!("crash report: {e}")))?;
        let resp = client
            .post(&url)
            .header("X-Sentry-Auth", auth)
            .header("Content-Type", "application/x-sentry-envelope")
            .body(body)
            .send()
            .await
            .map_err(|e| Error::Sync(format!("crash report: {}", e.without_url())))?;
        if resp.status().is_success() {
            Ok(())
        } else {
            Err(Error::Sync(format!(
                "crash report: server answered {}",
                resp.status()
            )))
        }
    })
}

pub(crate) fn email(to: &str, r: &CrashReport) -> CrashEmail {
    CrashEmail {
        to: to.to_owned(),
        subject: format!("Inkstead crash report ({})", r.app_version),
        body: serde_json::to_string_pretty(&event(r)).unwrap_or_default(),
    }
}
