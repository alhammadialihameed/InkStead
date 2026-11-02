// SPDX-License-Identifier: GPL-3.0-or-later

//! Sending a report: a Sentry-protocol envelope to a GlitchTip (or Sentry)
//! server, or an email. Built by hand, no SDK: the event holds only the
//! fields of the report, no user, no server name, no device id.

use std::time::Duration;

use serde_json::{Value, json};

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
        "kotlin-exception" | "exit-info" => "java",
        "arkts-error" | "app-crash" | "app-freeze" => "javascript",
        _ => "other",
    }
}

/// The Sentry event for a report. This is what View shows and what is
/// sent, field for field.
pub(crate) fn event(r: &CrashReport) -> Value {
    // Sentry wants the oldest frame first.
    let frames: Vec<Value> = r
        .frames
        .iter()
        .rev()
        .map(|f| json!({ "function": f }))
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
    json!({
        "event_id": r.event_id,
        "timestamp": r.created_ms as f64 / 1000.0,
        "platform": platform(&r.kind),
        "level": if process_and_kind(&r.kind).1 == "app-freeze" { "error" } else { "fatal" },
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
    })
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
