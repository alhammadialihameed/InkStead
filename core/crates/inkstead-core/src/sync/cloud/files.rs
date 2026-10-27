// SPDX-License-Identifier: GPL-3.0-or-later

//! Files through a cloud folder (SYN-18, SYN-29). A blob is stored sealed
//! (see [`crate::sync::blobs`]) in parts:
//!
//! - `<space>/blobs/<id>/<epoch>/<nnnnnn>.bin`: part `n` (from 0) of the
//!   sealed blob, 4 MiB each but the last;
//! - `<space>/blobs/<id>/<epoch>/done.json`: `{"v":1, "total", "parts",
//!   "part"}`, written after the last part.
//!
//! A blob counts as there once its `done.json` is listed; then no device
//! uploads it again. Uploads and downloads go part by part, so both go on
//! after an interruption, and each round moves at most [`ROUND_PARTS`] parts.

use std::sync::Arc;

use serde_json::{Value, json};

use super::{CloudLink, Fail};
use crate::sync::blobs::{self, Via};
use crate::sync::engine::Engine;

/// Parts moved per round (64 MiB with the usual part size); the rest
/// follows in the next round, so envelopes are not held up behind a big
/// file.
const ROUND_PARTS: usize = 16;

type R<T> = std::result::Result<T, Fail>;

fn other(e: impl std::fmt::Display) -> Fail {
    Fail::Other(e.to_string())
}

/// `<space>/blobs/<id>/<epoch>`.
fn blob_dir(space: &str, id: &str, epoch: u32) -> String {
    format!("{space}/blobs/{id}/{epoch}")
}

fn part_path(space: &str, id: &str, epoch: u32, n: usize) -> String {
    format!("{}/{n:06}.bin", blob_dir(space, id, epoch))
}

fn done_path(space: &str, id: &str, epoch: u32) -> String {
    format!("{}/done.json", blob_dir(space, id, epoch))
}

/// A listed path under `<space>/blobs/`: id, epoch and whether it is the
/// `done.json`.
pub(super) fn parse_blob_path(space: &str, path: &str) -> Option<(String, u32, bool)> {
    let rest = path.strip_prefix(space)?.strip_prefix("/blobs/")?;
    let mut parts = rest.split('/');
    let id = parts.next()?;
    let epoch = parts.next()?.parse().ok()?;
    let name = parts.next()?;
    if parts.next().is_some() || id.len() != 64 {
        return None;
    }
    Some((id.to_owned(), epoch, name == "done.json"))
}

impl CloudLink {
    /// Uploads blobs the folder lacks and downloads the ones this device
    /// wants, within the round's budget.
    pub(super) async fn files(&self, engine: &Arc<Engine>) -> R<()> {
        let Some(lib) = engine.lib_arc() else {
            return Ok(());
        };
        let cfg = engine.config();
        let Some(keys) = blobs::keys(&cfg) else {
            return Ok(());
        };
        let mut budget = ROUND_PARTS * blobs::part_size();

        // Uploads.
        let missing: Vec<_> = {
            let done = self.blob_done.lock().unwrap_or_else(|e| e.into_inner());
            blobs::local_refs(&lib)
                .into_iter()
                .filter(|b| !done.contains_key(&b.id))
                .collect()
        };
        for blob in missing {
            let (l, k, id) = (Arc::clone(&lib), keys.clone(), blob.id.clone());
            let sealed = tokio::task::spawn_blocking(move || {
                blobs::source(&l, &k, &id).map(|plain| blobs::seal(&k, &id, &plain))
            })
            .await
            .map_err(other)?;
            let Some(sealed) = sealed else { continue };
            let sealed = sealed.map_err(other)?;
            let epoch = blobs::sealed_epoch(&sealed).unwrap_or(0);
            let part = blobs::part_size();
            let count = sealed.len().div_ceil(part).max(1);
            for n in 0..count {
                let path = part_path(&self.space, &blob.id, epoch, n);
                if self
                    .blob_parts
                    .lock()
                    .unwrap_or_else(|e| e.into_inner())
                    .contains(&path)
                {
                    continue;
                }
                if budget == 0 {
                    self.wake.notify_one();
                    return Ok(());
                }
                let bytes = sealed[n * part..((n + 1) * part).min(sealed.len())].to_vec();
                budget = budget.saturating_sub(bytes.len());
                self.mailbox.put(&path, bytes).await?;
                self.blob_parts
                    .lock()
                    .unwrap_or_else(|e| e.into_inner())
                    .insert(path);
            }
            let done = json!({ "v": 1, "total": sealed.len(), "parts": count, "part": part });
            self.mailbox
                .put(
                    &done_path(&self.space, &blob.id, epoch),
                    done.to_string().into_bytes(),
                )
                .await?;
            self.blob_done
                .lock()
                .unwrap_or_else(|e| e.into_inner())
                .insert(blob.id.clone(), epoch);
        }

        // Downloads.
        let wanted: Vec<(String, u32)> = {
            let done = self.blob_done.lock().unwrap_or_else(|e| e.into_inner());
            blobs::wanted(&lib)
                .into_iter()
                .filter_map(|b| done.get(&b.id).map(|e| (b.id, *e)))
                .collect()
        };
        for (id, epoch) in wanted {
            if budget == 0 {
                self.wake.notify_one();
                return Ok(());
            }
            if !engine.mesh.blobs.claim(&id) {
                continue;
            }
            let result = self.fetch(&lib, &cfg, &id, epoch, &mut budget).await;
            engine.mesh.blobs.release(&id);
            if result? {
                engine.mesh.blobs.count(Via::Cloud);
                engine.mesh.blobs.bump();
                blobs::arrived(Arc::clone(&lib)).await;
            }
        }
        Ok(())
    }

    /// Downloads one blob, going on from a download cut off earlier. True
    /// when it is complete and checked.
    async fn fetch(
        &self,
        lib: &Arc<crate::library::Library>,
        cfg: &crate::sync::config::SyncConfig,
        id: &str,
        epoch: u32,
        budget: &mut usize,
    ) -> R<bool> {
        let Some(done) = self
            .mailbox
            .get(&done_path(&self.space, id, epoch))
            .await?
            .and_then(|b| serde_json::from_slice::<Value>(&b).ok())
        else {
            return Ok(false);
        };
        let (Some(total), Some(parts), Some(part)) = (
            done["total"].as_u64(),
            done["parts"].as_u64(),
            done["part"].as_u64().filter(|p| *p > 0),
        ) else {
            return Ok(false);
        };
        if total > blobs::MAX_BLOB + 1024 {
            return Ok(false);
        }
        let start = match blobs::partial(lib, id) {
            Some((len, t, e)) if t == total && e == epoch && len % part == 0 => len / part,
            _ => 0,
        };
        for n in start..parts {
            let Some(bytes) = self
                .mailbox
                .get(&part_path(&self.space, id, epoch, n as usize))
                .await?
            else {
                return Ok(false);
            };
            *budget = budget.saturating_sub(bytes.len());
            let written = blobs::write_part(lib, id, n * part, total, &bytes).map_err(other)?;
            let Some(len) = written else {
                blobs::drop_part(lib, id);
                return Ok(false);
            };
            if len >= total {
                break;
            }
            if *budget == 0 {
                // Kept; the next round goes on from here.
                self.wake.notify_one();
                return Ok(false);
            }
        }
        let (l, c, i) = (Arc::clone(lib), cfg.clone(), id.to_owned());
        let ok = tokio::task::spawn_blocking(move || blobs::finish_part(&l, &c, &i))
            .await
            .map_err(other)?
            .map_err(other)?;
        Ok(ok)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn blob_paths() {
        let id = "ab".repeat(32);
        let p = part_path("sp", &id, 2, 7);
        assert_eq!(p, format!("sp/blobs/{id}/2/000007.bin"));
        assert_eq!(parse_blob_path("sp", &p), Some((id.clone(), 2, false)));
        assert_eq!(
            parse_blob_path("sp", &done_path("sp", &id, 2)),
            Some((id, 2, true))
        );
        assert_eq!(parse_blob_path("sp", "sp/log/x/1.bin"), None);
    }
}
