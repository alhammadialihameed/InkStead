// SPDX-License-Identifier: GPL-3.0-or-later

//! The AI log (AUD-20 step 4): every request to an external engine and
//! every model download, one JSON line each, in
//! `.inkstead/ai/log-<device-id>.jsonl`. Each device has its own file and
//! the file is not synced. The text that was sent is only kept with
//! "Store content in log" on; the key never is.
//!
//! ```json
//! {"t":"2026-10-25T10:12:03Z","conn":"My connection","url":"https://…/v1","fn":"summarize","in":2140,"out":312,"sources":["Courses/Biology.md"],"status":200}
//! ```

use std::fs;
use std::io::Write;
use std::path::PathBuf;

use serde::{Deserialize, Serialize};
use serde_json::Value;

use super::{AiError, Assistant};
use crate::library::INKSTEAD_DIR;

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct LogEntry {
    /// UTC, `2026-10-25T10:12:03Z`.
    pub t: String,
    /// The connection name.
    pub conn: String,
    pub url: String,
    /// `summarize`, `ask`, `quiz`, `transcribe`, `test` or `download`.
    #[serde(rename = "fn")]
    pub feature: String,
    #[serde(rename = "in", default, skip_serializing_if = "Option::is_none")]
    pub tokens_in: Option<u32>,
    /// Seconds of audio sent, for transcription.
    #[serde(rename = "audioSec", default, skip_serializing_if = "Option::is_none")]
    pub audio_sec: Option<u32>,
    #[serde(rename = "out", default, skip_serializing_if = "Option::is_none")]
    pub tokens_out: Option<u32>,
    /// Bytes downloaded, for model downloads.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub bytes: Option<u64>,
    /// Item paths the text came from.
    #[serde(default)]
    pub sources: Vec<String>,
    /// The HTTP status, or `"incomplete"` when the connection dropped and
    /// `"stopped"` when the user stopped the answer.
    pub status: Value,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub model: Option<String>,
    /// The text that was sent, with "Store content in log" on.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub content: Option<String>,
}

impl LogEntry {
    /// An entry stamped now.
    pub fn now(conn: &str, url: &str, feature: &str) -> Self {
        LogEntry {
            t: crate::util::rfc3339_utc(crate::util::now_ms()),
            conn: conn.to_owned(),
            url: url.to_owned(),
            feature: feature.to_owned(),
            tokens_in: None,
            audio_sec: None,
            tokens_out: None,
            bytes: None,
            sources: Vec::new(),
            status: Value::Null,
            model: None,
            content: None,
        }
    }

    /// The status as text: `200`, `incomplete`, `stopped`.
    pub fn status_text(&self) -> String {
        match &self.status {
            Value::String(s) => s.clone(),
            Value::Null => String::new(),
            other => other.to_string(),
        }
    }

    /// Unix milliseconds of `t`, or `None` when it cannot be read.
    pub fn time_ms(&self) -> Option<i64> {
        chrono::DateTime::parse_from_rfc3339(&self.t)
            .ok()
            .map(|d| d.timestamp_millis())
    }
}

impl Assistant {
    /// `.inkstead/ai/log-<device-id>.jsonl`.
    pub fn log_path(&self) -> PathBuf {
        self.lib
            .root()
            .join(INKSTEAD_DIR)
            .join("ai")
            .join(format!("log-{}.jsonl", self.lib.device_id().as_str()))
    }

    /// Adds an entry. Transcription (AUD-08) and model downloads (AUD-09)
    /// log through this too.
    pub fn append_log(&self, entry: &LogEntry) -> Result<(), AiError> {
        let path = self.log_path();
        if let Some(dir) = path.parent() {
            fs::create_dir_all(dir).map_err(|e| AiError::Library(e.to_string()))?;
        }
        self.prune_log();
        let mut line = serde_json::to_string(entry).map_err(|e| AiError::Invalid(e.to_string()))?;
        line.push('\n');
        let mut f = fs::OpenOptions::new()
            .create(true)
            .append(true)
            .open(&path)
            .map_err(|e| AiError::Library(e.to_string()))?;
        f.write_all(line.as_bytes())
            .map_err(|e| AiError::Library(e.to_string()))
    }

    /// A model download (AUD-20 step 5): no user data, logged all the
    /// same.
    pub fn log_download(&self, url: &str, bytes: u64, status: u16) -> Result<(), AiError> {
        let mut e = LogEntry::now("", url, "download");
        e.bytes = Some(bytes);
        e.status = Value::from(status);
        self.append_log(&e)
    }

    fn read_log(&self) -> Result<Vec<LogEntry>, AiError> {
        let text = match fs::read_to_string(self.log_path()) {
            Ok(text) => text,
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => return Ok(Vec::new()),
            Err(e) => return Err(AiError::Library(e.to_string())),
        };
        Ok(text
            .lines()
            .filter_map(|l| serde_json::from_str::<LogEntry>(l).ok())
            .collect())
    }

    /// The entries of the last `log_days` days, newest first, or none on read error.
    pub fn log_entries(&self) -> Vec<LogEntry> {
        self.try_log_entries().unwrap_or_default()
    }

    /// Returns recent entries newest first. A missing log is empty. Malformed
    /// JSON lines are skipped, but read errors (including invalid UTF-8) propagate.
    pub fn try_log_entries(&self) -> Result<Vec<LogEntry>, AiError> {
        let cutoff = self.log_cutoff();
        let mut entries = self.read_log()?;
        entries.retain(|e| e.time_ms().is_none_or(|t| t >= cutoff));
        entries.reverse();
        Ok(entries)
    }

    /// "Clear log".
    pub fn clear_log(&self) -> Result<(), AiError> {
        match fs::remove_file(self.log_path()) {
            Ok(()) => Ok(()),
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(()),
            Err(e) => Err(AiError::Library(e.to_string())),
        }
    }

    fn log_cutoff(&self) -> i64 {
        let days = i64::from(self.settings().log_days);
        crate::util::now_ms() - days * 86_400_000
    }

    /// Drops entries older than "Keep log for".
    fn prune_log(&self) {
        let cutoff = self.log_cutoff();
        let Ok(entries) = self.read_log() else {
            return;
        };
        if entries
            .first()
            .and_then(LogEntry::time_ms)
            .is_none_or(|t| t >= cutoff)
        {
            return;
        }
        let mut text = String::new();
        for e in entries
            .iter()
            .filter(|e| e.time_ms().is_none_or(|t| t >= cutoff))
        {
            if let Ok(line) = serde_json::to_string(e) {
                text.push_str(&line);
                text.push('\n');
            }
        }
        let _ = crate::util::write_atomic(&self.log_path(), text.as_bytes());
    }
}
