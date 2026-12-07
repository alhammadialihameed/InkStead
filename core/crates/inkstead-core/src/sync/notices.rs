// SPDX-License-Identifier: GPL-3.0-or-later

//! Recent sync notices for Diagnostics › Recent notices (Flow 7).
//!
//! Kept in the library's private cache (`crdt-cache.sqlite`, never inside the
//! plain-file library) as a bounded ringbuffer of up to [`MAX_NOTICES`] entries
//! from the last [`RETENTION_DAYS`] days. Notices carry no note names, text or
//! secrets.

use serde::{Deserialize, Serialize};

use super::SyncState;
use crate::cache::Cache;
use crate::error::Result;
use crate::util::now_ms;

/// Maximum number of recent sync notices kept per library.
pub const MAX_NOTICES: usize = 100;
/// Notices older than this many days are pruned.
pub const RETENTION_DAYS: i64 = 30;
pub(crate) const RETENTION_MS: i64 = RETENTION_DAYS * 24 * 60 * 60 * 1000;
const NOTICES_KEY: &str = "sync_notices";
/// Identical retry notices within this window refresh the latest entry rather
/// than crowding out earlier notices.
const DEDUPE_WINDOW_MS: i64 = 60_000;

/// Severity of a sync notice shown in Diagnostics.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum SyncNoticeLevel {
    Info,
    Warning,
    Error,
}

/// One recent sync notice shown in Diagnostics › Recent notices.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct SyncNotice {
    /// Stable monotonic id within this library's cache.
    pub id: u64,
    /// When the notice occurred (Unix milliseconds).
    pub timestamp_ms: i64,
    pub level: SyncNoticeLevel,
    /// Short stable machine-readable code (e.g. `server_moved`, `quota_full`).
    pub code: String,
    /// Short plain-English message without note content or secrets.
    pub message: String,
    /// Optional extra detail without note content or secrets.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub detail: Option<String>,
}

#[derive(Clone, Debug, Default, Serialize, Deserialize)]
struct StoredNotices {
    #[serde(default)]
    next_id: u64,
    #[serde(default)]
    items: Vec<SyncNotice>,
}

impl StoredNotices {
    fn decode(bytes: Option<&[u8]>) -> Self {
        bytes
            .and_then(|b| serde_json::from_slice(b).ok())
            .unwrap_or_default()
    }

    fn prune(&mut self, now: i64) {
        let cutoff = now.saturating_sub(RETENTION_MS);
        self.items
            .retain(|n| n.timestamp_ms <= 0 || n.timestamp_ms >= cutoff);
        if self.items.len() > MAX_NOTICES {
            let excess = self.items.len() - MAX_NOTICES;
            self.items.drain(..excess);
        }
    }
}

/// Recent notices for this library, newest first.
pub(crate) fn list(cache: &Cache) -> Vec<SyncNotice> {
    list_at(cache, now_ms())
}

fn list_at(cache: &Cache, now: i64) -> Vec<SyncNotice> {
    let mut stored = StoredNotices::decode(cache.get(NOTICES_KEY).as_deref());
    stored.prune(now);
    stored.items.reverse();
    stored.items
}

/// Records a new notice unconditionally.
pub(crate) fn record(
    cache: &Cache,
    level: SyncNoticeLevel,
    code: &str,
    message: &str,
    detail: Option<&str>,
) -> Result<SyncNotice> {
    record_at(cache, level, code, message, detail, now_ms(), None)
}

/// Records a notice, refreshing the latest entry when an identical notice was
/// already logged within the retry deduplication window.
pub(crate) fn record_deduped(
    cache: &Cache,
    level: SyncNoticeLevel,
    code: &str,
    message: &str,
    detail: Option<&str>,
) -> Result<SyncNotice> {
    record_at(
        cache,
        level,
        code,
        message,
        detail,
        now_ms(),
        Some(DEDUPE_WINDOW_MS),
    )
}

fn record_at(
    cache: &Cache,
    level: SyncNoticeLevel,
    code: &str,
    message: &str,
    detail: Option<&str>,
    now: i64,
    dedupe_window_ms: Option<i64>,
) -> Result<SyncNotice> {
    let clean_msg = clean_text(message, 240);
    let clean_detail = detail.map(|d| clean_text(d, 400)).filter(|d| !d.is_empty());
    cache.update_meta(NOTICES_KEY, |raw| {
        let mut stored = StoredNotices::decode(raw);
        stored.prune(now);
        if let Some(window) = dedupe_window_ms
            && let Some(last) = stored.items.last_mut()
            && last.level == level
            && last.code == code
            && last.message == clean_msg
            && last.detail == clean_detail
            && now.saturating_sub(last.timestamp_ms) <= window
        {
            last.timestamp_ms = now;
            let notice = last.clone();
            let encoded = serde_json::to_vec(&stored).unwrap_or_default();
            return Ok((Some(encoded), notice));
        }
        stored.next_id = stored.next_id.saturating_add(1).max(1);
        let notice = SyncNotice {
            id: stored.next_id,
            timestamp_ms: now,
            level,
            code: code.to_owned(),
            message: clean_msg,
            detail: clean_detail,
        };
        stored.items.push(notice.clone());
        stored.prune(now);
        let encoded = serde_json::to_vec(&stored).unwrap_or_default();
        Ok((Some(encoded), notice))
    })
}

/// Removes every stored sync notice for this library.
pub(crate) fn clear(cache: &Cache) -> Result<()> {
    cache.remove(NOTICES_KEY)
}

/// Maps an engine status transition with a message to a notice level and code.
pub(crate) fn classify_status(state: SyncState, message: &str) -> (SyncNoticeLevel, &'static str) {
    let lower = message.to_ascii_lowercase();
    if lower.contains("removed from sync") || lower.contains("revoked") {
        return (SyncNoticeLevel::Error, "device_revoked");
    }
    if lower.contains("storage") && lower.contains("full") {
        return (
            if state == SyncState::Error {
                SyncNoticeLevel::Error
            } else {
                SyncNoticeLevel::Warning
            },
            "quota_full",
        );
    }
    if lower.contains("clock is off") {
        return (SyncNoticeLevel::Warning, "clock_skew");
    }
    if lower.contains("read this library but not change") {
        return (SyncNoticeLevel::Warning, "read_only");
    }
    if lower.contains("no longer exists on the sync server") {
        return (SyncNoticeLevel::Error, "space_not_found");
    }
    if lower.contains("does not know this device") || lower.contains("may not change this library")
    {
        return (SyncNoticeLevel::Error, "auth_failed");
    }
    if lower.contains("removing the device failed") {
        return (SyncNoticeLevel::Error, "revoke_failed");
    }
    if lower.contains("can't reach")
        || lower.contains("cannot reach")
        || lower.contains("did not answer in time")
        || lower.contains("stopped answering")
    {
        return (SyncNoticeLevel::Warning, "server_unreachable");
    }
    if lower.contains("connection")
        || lower.contains("reconnecting")
        || lower.contains("restarting")
    {
        return (SyncNoticeLevel::Warning, "connection_lost");
    }
    match state {
        SyncState::Error => (SyncNoticeLevel::Error, "sync_error"),
        SyncState::Offline | SyncState::Connecting | SyncState::Online | SyncState::Off => {
            (SyncNoticeLevel::Warning, "sync_warning")
        }
    }
}

fn clean_text(text: &str, max_chars: usize) -> String {
    text.trim().chars().take(max_chars).collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn ringbuffer_caps_at_max_and_orders_newest_first() {
        let cache = Cache::in_memory().unwrap();
        let base = 1_750_000_000_000i64;
        for i in 0..125u64 {
            record_at(
                &cache,
                SyncNoticeLevel::Warning,
                "sync_warning",
                &format!("notice {i}"),
                None,
                base + i as i64 * 1_000,
                None,
            )
            .unwrap();
        }
        let items = list_at(&cache, base + 125_000);
        assert_eq!(items.len(), MAX_NOTICES);
        assert_eq!(items[0].message, "notice 124");
        assert_eq!(items[0].id, 125);
        assert_eq!(items[MAX_NOTICES - 1].message, "notice 25");
        assert_eq!(items[MAX_NOTICES - 1].id, 26);
    }

    #[test]
    fn prunes_notices_older_than_thirty_days() {
        let cache = Cache::in_memory().unwrap();
        let now = 1_750_000_000_000i64;
        let stale = now - RETENTION_MS - 1_000;
        let fresh = now - RETENTION_MS + 1_000;
        record_at(
            &cache,
            SyncNoticeLevel::Error,
            "sync_error",
            "old failure",
            None,
            stale,
            None,
        )
        .unwrap();
        record_at(
            &cache,
            SyncNoticeLevel::Info,
            "server_moved",
            "recent move",
            Some("https://sync.example"),
            fresh,
            None,
        )
        .unwrap();
        let items = list_at(&cache, now);
        assert_eq!(items.len(), 1);
        assert_eq!(items[0].message, "recent move");
        assert_eq!(items[0].detail.as_deref(), Some("https://sync.example"));
    }

    #[test]
    fn persists_across_reopen_and_clears() {
        let dir = tempfile::tempdir().unwrap();
        {
            let cache = Cache::open(dir.path()).unwrap();
            record(
                &cache,
                SyncNoticeLevel::Info,
                "server_moved",
                "Moved sync to another server.",
                Some("https://sync2.example"),
            )
            .unwrap();
            record(
                &cache,
                SyncNoticeLevel::Error,
                "quota_full",
                "The sync server's storage is full.",
                None,
            )
            .unwrap();
        }
        let reopened = Cache::open(dir.path()).unwrap();
        let items = list(&reopened);
        assert_eq!(items.len(), 2);
        assert_eq!(items[0].code, "quota_full");
        assert_eq!(items[0].level, SyncNoticeLevel::Error);
        assert_eq!(items[1].code, "server_moved");
        assert_eq!(items[1].level, SyncNoticeLevel::Info);

        clear(&reopened).unwrap();
        assert!(list(&reopened).is_empty());
        drop(reopened);

        let reopened2 = Cache::open(dir.path()).unwrap();
        assert!(list(&reopened2).is_empty());
    }

    #[test]
    fn deduped_collapses_identical_retries_within_window() {
        let cache = Cache::in_memory().unwrap();
        let base = 1_750_000_000_000i64;
        let first = record_at(
            &cache,
            SyncNoticeLevel::Warning,
            "server_unreachable",
            "Can't reach the sync server.",
            None,
            base,
            Some(DEDUPE_WINDOW_MS),
        )
        .unwrap();
        let second = record_at(
            &cache,
            SyncNoticeLevel::Warning,
            "server_unreachable",
            "Can't reach the sync server.",
            None,
            base + 15_000,
            Some(DEDUPE_WINDOW_MS),
        )
        .unwrap();
        assert_eq!(first.id, second.id);
        assert_eq!(second.timestamp_ms, base + 15_000);
        assert_eq!(list_at(&cache, base + 20_000).len(), 1);

        // Outside the window, a new entry is created.
        let third = record_at(
            &cache,
            SyncNoticeLevel::Warning,
            "server_unreachable",
            "Can't reach the sync server.",
            None,
            base + 15_000 + DEDUPE_WINDOW_MS + 1,
            Some(DEDUPE_WINDOW_MS),
        )
        .unwrap();
        assert_ne!(third.id, first.id);
        assert_eq!(list_at(&cache, third.timestamp_ms).len(), 2);
    }
}
