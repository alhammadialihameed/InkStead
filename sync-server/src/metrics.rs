// SPDX-License-Identifier: AGPL-3.0-or-later

//! Counters for `/metrics` (Prometheus text format). Only counts and sizes,
//! never ids (SYN-28).

use std::fmt::Write as _;
use std::sync::atomic::{AtomicU64, Ordering};

macro_rules! metrics {
    ($($name:ident: $kind:literal, $help:literal;)*) => {
        #[derive(Default)]
        pub struct Metrics {
            $(pub $name: AtomicU64,)*
        }

        impl Metrics {
            pub fn render(&self) -> String {
                let mut out = String::new();
                $(
                    let _ = writeln!(out, "# HELP inkstead_{} {}", stringify!($name), $help);
                    let _ = writeln!(out, "# TYPE inkstead_{} {}", stringify!($name), $kind);
                    let _ = writeln!(out, "inkstead_{} {}", stringify!($name), self.$name.load(Ordering::Relaxed));
                )*
                out
            }
        }
    };
}

metrics! {
    connections_open: "gauge", "Open sync WebSocket connections.";
    connections_total: "counter", "Sync WebSocket connections accepted.";
    auth_failures_total: "counter", "Failed device authentications.";
    messages_stored_total: "counter", "Messages stored in space logs.";
    message_bytes_total: "counter", "Ciphertext bytes stored in space logs.";
    messages_rejected_total: "counter", "Messages refused (permission, epoch, quota, size).";
    messages_forwarded_total: "counter", "Messages forwarded live to other devices.";
    commit_batches_total: "counter", "Group commit transactions.";
    awareness_forwarded_total: "counter", "Ephemeral messages forwarded.";
    awareness_dropped_total: "counter", "Ephemeral messages dropped (rate or slow receiver).";
    snapshots_stored_total: "counter", "Snapshots stored.";
    messages_compacted_total: "counter", "Messages deleted by compaction.";
    blob_bytes_uploaded_total: "counter", "Blob bytes received.";
    blob_bytes_downloaded_total: "counter", "Blob bytes sent.";
    blobs_deleted_total: "counter", "Blobs deleted by cleanup.";
    pair_slots_total: "counter", "Pairing slots opened.";
    http_rate_limited_total: "counter", "HTTP requests refused by rate limits.";
}

impl Metrics {
    pub fn add(counter: &AtomicU64, n: u64) {
        counter.fetch_add(n, Ordering::Relaxed);
    }

    pub fn inc(counter: &AtomicU64) {
        counter.fetch_add(1, Ordering::Relaxed);
    }

    pub fn dec(counter: &AtomicU64) {
        counter.fetch_sub(1, Ordering::Relaxed);
    }
}
