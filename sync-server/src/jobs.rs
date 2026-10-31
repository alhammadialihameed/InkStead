// SPDX-License-Identifier: AGPL-3.0-or-later

//! Background maintenance: compaction (SYN-14), blob cleanup (SYN-18) and
//! expiry of in-memory state.

use std::sync::Arc;
use std::time::Duration;

use crate::metrics::Metrics;
use crate::state::AppState;
use crate::util::now_ms;

/// Blobs neither uploaded nor reported live for this long are deleted.
pub const BLOB_GRACE_MS: i64 = 7 * 24 * 3_600_000;

/// Invites and join requests are kept this long after they expire or are
/// answered.
pub const INVITE_GRACE_MS: i64 = 7 * 24 * 3_600_000;

pub fn spawn(state: Arc<AppState>) {
    let every = Duration::from_secs(state.cfg.maintenance_interval_secs.max(1));
    tokio::spawn(async move {
        let mut interval = tokio::time::interval(every);
        interval.tick().await;
        loop {
            interval.tick().await;
            run_maintenance(&state, now_ms()).await;
        }
    });
}

/// One maintenance pass as if the time were `now`.
pub async fn run_maintenance(state: &AppState, now: i64) {
    let retention = i64::from(state.cfg.log_retention_days) * 24 * 3_600_000;
    match state.store.compact(now - retention).await {
        Ok(n) if n > 0 => {
            Metrics::add(&state.metrics.messages_compacted_total, n);
            tracing::info!(messages = n, "compacted space logs");
        }
        Ok(_) => {}
        Err(err) => tracing::error!("compaction failed: {err}"),
    }
    match state.store.blobs_expired(now - BLOB_GRACE_MS).await {
        Ok(expired) => {
            for (space, blob) in expired {
                crate::blobs::remove_blob_files(&state.blob_dir, &space, &blob).await;
                if let Err(err) = state.store.blob_delete(&space, &blob).await {
                    tracing::error!("blob cleanup failed: {err}");
                } else {
                    Metrics::inc(&state.metrics.blobs_deleted_total);
                }
            }
        }
        Err(err) => tracing::error!("blob cleanup failed: {err}"),
    }
    match state.store.cleanup_invites(now - INVITE_GRACE_MS).await {
        Ok(n) if n > 0 => tracing::info!(rows = n, "removed old invites and join requests"),
        Ok(_) => {}
        Err(err) => tracing::error!("invite cleanup failed: {err}"),
    }
    state.auth.cleanup();
    state.limiter.cleanup();
    state.hub.cleanup();
    state.pairs.cleanup();
}
