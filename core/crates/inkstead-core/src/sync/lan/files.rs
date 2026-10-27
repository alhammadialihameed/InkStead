// SPDX-License-Identifier: GPL-3.0-or-later

//! Files over the LAN (SYN-18): a device asks a peer for one part of a
//! blob at a time and the peer answers with the part or with "not here".
//! The parts are of the sealed blob (see [`crate::sync::blobs`]), so a
//! download cut off halfway goes on from where it stopped, from this peer
//! or another transport. See docs/formats/lan-sync.md.

use std::collections::HashSet;
use std::sync::Arc;
use std::time::{Duration, Instant};

use serde_json::{Value, json};

use super::wire::Channel;
use super::{Lan, message};
use crate::error::Result;
use crate::sync::blobs::{self, Via};
use crate::sync::engine::Engine;
use crate::sync::trace;
use crate::util::{hex, unhex};

pub(super) const BLOB_WANT: u8 = 7;
pub(super) const BLOB_PART: u8 = 8;
pub(super) const BLOB_NONE: u8 = 9;
/// Version of the blob messages, in `Hello` as `blobs`.
pub(super) const BLOBS_VERSION: u64 = 1;
/// A request without an answer is given up after this.
const ANSWER_WITHIN: Duration = Duration::from_secs(30);

/// What this side of a session is downloading from the peer.
pub(super) struct Pull {
    /// The peer understands the blob messages (its hello said so).
    pub(super) able: bool,
    current: Option<(String, Instant)>,
    /// Blobs the peer said it does not have; asked again after a while.
    none: HashSet<String>,
    none_since: Instant,
}

impl Pull {
    pub(super) fn new(hello: &Value) -> Pull {
        Pull {
            able: hello["blobs"].as_u64().unwrap_or(0) >= BLOBS_VERSION,
            current: None,
            none: HashSet::new(),
            none_since: Instant::now(),
        }
    }
}

impl Lan {
    /// Asks for the next part of the blob in progress, or for a new one.
    pub(super) async fn blob_next(
        &self,
        engine: &Arc<Engine>,
        chan: &mut Channel,
        pull: &mut Pull,
    ) -> Result<()> {
        if !pull.able {
            return Ok(());
        }
        if let Some((id, asked)) = &pull.current {
            if asked.elapsed() < ANSWER_WITHIN {
                return Ok(());
            }
            // No answer: give it up, so another transport can have it.
            engine.mesh.blobs.release(id);
            pull.none.insert(id.clone());
            pull.current = None;
        }
        if pull.none_since.elapsed() > Duration::from_secs(15) {
            pull.none.clear();
            pull.none_since = Instant::now();
        }
        let Some(lib) = engine.lib_arc() else {
            return Ok(());
        };
        for blob in blobs::wanted(&lib) {
            if pull.none.contains(&blob.id) || !engine.mesh.blobs.claim(&blob.id) {
                continue;
            }
            let (from, total, epoch) = blobs::partial(&lib, &blob.id).unwrap_or((0, 0, 0));
            let want =
                json!({ "v": 1, "id": blob.id, "from": from, "total": total, "epoch": epoch });
            chan.send(&message(BLOB_WANT, want.to_string().as_bytes()))
                .await?;
            pull.current = Some((blob.id, Instant::now()));
            return Ok(());
        }
        Ok(())
    }

    /// Gives up the download in progress (the session ends).
    pub(super) fn blob_release(engine: &Engine, pull: &mut Pull) {
        if let Some((id, _)) = pull.current.take() {
            engine.mesh.blobs.release(&id);
        }
    }

    /// A blob message from the peer.
    pub(super) async fn blob_message(
        &self,
        engine: &Arc<Engine>,
        chan: &mut Channel,
        pull: &mut Pull,
        kind: u8,
        body: &[u8],
    ) -> Result<()> {
        match kind {
            BLOB_WANT => self.serve(engine, chan, body).await,
            BLOB_PART => self.receive(engine, chan, pull, body).await,
            BLOB_NONE => {
                let id = serde_json::from_slice::<Value>(body)
                    .ok()
                    .and_then(|v| v["id"].as_str().map(str::to_owned));
                if let (Some(id), Some((cur, _))) = (id, &pull.current)
                    && id == *cur
                {
                    engine.mesh.blobs.release(&id);
                    pull.none.insert(id);
                    pull.current = None;
                    self.blob_next(engine, chan, pull).await?;
                }
                Ok(())
            }
            _ => Ok(()),
        }
    }

    /// The sealed blob `id`, from the last one served or read and sealed
    /// now (its hash checked).
    async fn sealed(&self, engine: &Arc<Engine>, id: &str) -> Option<Arc<Vec<u8>>> {
        let cfg = engine.config();
        let keys = blobs::keys(&cfg)?;
        {
            let cache = self.sealed.lock().unwrap_or_else(|e| e.into_inner());
            if let Some((cached, bytes)) = cache.as_ref()
                && cached == id
                && blobs::sealed_epoch(bytes) == Some(cfg.shared.current_epoch())
            {
                return Some(Arc::clone(bytes));
            }
        }
        let lib = engine.lib_arc()?;
        let owned = id.to_owned();
        let sealed = tokio::task::spawn_blocking(move || {
            let plain = blobs::source(&lib, &keys, &owned)?;
            blobs::seal(&keys, &owned, &plain).ok()
        })
        .await
        .ok()??;
        let sealed = Arc::new(sealed);
        *self.sealed.lock().unwrap_or_else(|e| e.into_inner()) =
            Some((id.to_owned(), Arc::clone(&sealed)));
        Some(sealed)
    }

    async fn serve(&self, engine: &Arc<Engine>, chan: &mut Channel, body: &[u8]) -> Result<()> {
        let Ok(want) = serde_json::from_slice::<Value>(body) else {
            return Ok(());
        };
        let Some(id) = want["id"]
            .as_str()
            .filter(|i| unhex(i).is_some_and(|b| b.len() == 32))
        else {
            return Ok(());
        };
        let Some(sealed) = self.sealed(engine, id).await else {
            let none = json!({ "v": 1, "id": id });
            return chan
                .send(&message(BLOB_NONE, none.to_string().as_bytes()))
                .await;
        };
        let total = sealed.len() as u64;
        let mut from = want["from"].as_u64().unwrap_or(0);
        let same = want["total"].as_u64() == Some(total)
            && want["epoch"].as_u64().map(|e| e as u32) == blobs::sealed_epoch(&sealed);
        if !same || from >= total {
            from = 0;
        }
        let end = (from as usize + blobs::lan_part_size()).min(sealed.len());
        if let Some(delay) = blobs::part_delay(end - from as usize) {
            tokio::time::sleep(delay).await;
        }
        let mut out = Vec::with_capacity(1 + 48 + end - from as usize);
        out.push(BLOB_PART);
        out.extend_from_slice(&unhex(id).unwrap_or_default());
        out.extend_from_slice(&from.to_be_bytes());
        out.extend_from_slice(&total.to_be_bytes());
        out.extend_from_slice(&sealed[from as usize..end]);
        chan.send(&out).await
    }

    async fn receive(
        &self,
        engine: &Arc<Engine>,
        chan: &mut Channel,
        pull: &mut Pull,
        body: &[u8],
    ) -> Result<()> {
        if body.len() < 48 {
            return Ok(());
        }
        let id = hex(&body[..32]);
        let offset = u64::from_be_bytes(body[32..40].try_into().unwrap_or_default());
        let total = u64::from_be_bytes(body[40..48].try_into().unwrap_or_default());
        let data = &body[48..];
        if pull.current.as_ref().is_none_or(|(c, _)| *c != id) {
            return Ok(());
        }
        let Some(lib) = engine.lib_arc() else {
            return Ok(());
        };
        let blobs_state = &engine.mesh.blobs;
        let too_big = total > blobs::MAX_BLOB + 1024;
        let written = if too_big {
            None
        } else {
            blobs_state
                .lan_bytes
                .fetch_add(data.len() as u64, std::sync::atomic::Ordering::SeqCst);
            blobs::write_part(&lib, &id, offset, total, data)?
        };
        let Some(len) = written else {
            // Out of step (or refused): start over with this peer later.
            blobs::drop_part(&lib, &id);
            blobs_state.release(&id);
            pull.none.insert(id);
            pull.current = None;
            return self.blob_next(engine, chan, pull).await;
        };
        if len < total {
            let epoch = blobs::partial(&lib, &id).map_or(0, |p| p.2);
            let want = json!({ "v": 1, "id": id, "from": len, "total": total, "epoch": epoch });
            chan.send(&message(BLOB_WANT, want.to_string().as_bytes()))
                .await?;
            pull.current = Some((id, Instant::now()));
            return Ok(());
        }
        let cfg = engine.config();
        let (l, i) = (Arc::clone(&lib), id.clone());
        let ok = tokio::task::spawn_blocking(move || blobs::finish_part(&l, &cfg, &i))
            .await
            .unwrap_or(Ok(false))?;
        blobs_state.release(&id);
        pull.current = None;
        trace::event(
            "blob_done",
            format_args!("via=lan id={} bytes={total} ok={ok}", &id[..8]),
        );
        if ok {
            blobs_state.count(Via::Lan);
            // Written into the library in the background, so this session
            // goes on at once.
            crate::sync::runtime().spawn(blobs::arrived(lib));
            blobs_state.bump();
        } else {
            pull.none.insert(id);
        }
        self.blob_next(engine, chan, pull).await
    }
}
