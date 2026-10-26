// SPDX-License-Identifier: GPL-3.0-or-later

//! Files that are not CRDT documents (images, PDFs, anything else) travel
//! as encrypted blobs (SYN-18, basic support).
//!
//! - Blob id: keyed BLAKE3 (`bid` subkey of the first epoch) over the
//!   plaintext, so the same file is stored once.
//! - Stored bytes: `u32 epoch ‖ nonce ‖ XChaCha20-Poly1305(content)` with the
//!   `blob` subkey of that epoch and the blob id as associated data.
//! - The manifest entry gets `blob: {id, size}` once the upload is
//!   complete; other devices download it and write the file.
//!
//! Uploads are whole files up to [`MAX_BLOB`]; resumable upload of large
//! files is left for later.

use std::sync::Arc;

use reqwest::Method;

use super::crypto::{decrypt, encrypt, library_subkey, subkey};
use super::engine::Engine;
use crate::error::{Error, IoContext, Result};
use crate::ids::ItemId;
use crate::manifest::BlobRef;
use crate::tree::ItemKind;
use crate::util::{b64_encode, hex, unhex, write_atomic};

/// Largest file synced as a blob in this version.
pub(crate) const MAX_BLOB: u64 = 256 * 1024 * 1024;

fn blob_path(space_id: &[u8], bid: &[u8]) -> String {
    format!(
        "/v1/spaces/{}/blobs/{}",
        b64_encode(space_id),
        b64_encode(bid)
    )
}

/// One round of uploads and downloads.
pub(crate) async fn pass(engine: &Arc<Engine>) -> Result<()> {
    let Some(lib) = engine.lib_arc() else {
        return Ok(());
    };
    let cfg = engine.config();
    let first = *cfg.shared.keys.keys().next().unwrap_or(&1);
    let (Some(first_key), Some(key)) = (
        cfg.shared.key(first),
        cfg.shared.key(cfg.shared.current_epoch()),
    ) else {
        return Ok(());
    };
    let bid_key = library_subkey(&first_key, subkey::BID);
    let epoch = cfg.shared.current_epoch();
    let blob_key = library_subkey(&key, subkey::BLOB);

    let tree = lib.tree();
    let mut uploads: Vec<(ItemId, String)> = Vec::new();
    let mut downloads: Vec<(ItemId, String, BlobRef)> = Vec::new();
    for (id, path) in &tree.paths {
        let Some(entry) = tree.entry(id) else {
            continue;
        };
        if entry.kind != ItemKind::File {
            continue;
        }
        let on_disk = crate::paths::fs_path(lib.root(), path).is_file();
        match &entry.blob {
            None if on_disk => uploads.push((id.clone(), path.clone())),
            Some(blob) if !on_disk && lib.blob_file(&blob.id).is_none() => {
                downloads.push((id.clone(), path.clone(), blob.clone()))
            }
            _ => {}
        }
    }
    if uploads.is_empty() && downloads.is_empty() {
        return Ok(());
    }
    let token = engine.api.device_token(&cfg.device()).await?;

    for (id, path) in uploads {
        let abs = crate::paths::fs_path(lib.root(), &path);
        let Ok(meta) = std::fs::metadata(&abs) else {
            continue;
        };
        if meta.len() > MAX_BLOB {
            continue;
        }
        let bytes = std::fs::read(&abs).map_err(|e| Error::Io {
            path: abs.clone(),
            source: e,
        })?;
        let bid = blake3::keyed_hash(&bid_key, &bytes);
        let sealed = encrypt(&blob_key, &bytes, bid.as_bytes())?;
        let mut body = epoch.to_be_bytes().to_vec();
        body.extend_from_slice(&sealed);
        let len = body.len();
        engine
            .api
            .bytes(
                Method::PUT,
                &blob_path(&cfg.shared.space_id, bid.as_bytes()),
                Some(&token),
                Some((body, vec![("Upload-Length", len.to_string())])),
            )
            .await?;
        let blob = BlobRef {
            id: hex(bid.as_bytes()),
            size: bytes.len() as u64,
        };
        let lib2 = Arc::clone(&lib);
        tokio::task::spawn_blocking(move || lib2.set_blob(&id, &blob))
            .await
            .map_err(|_| Error::Sync("saving a file reference failed".into()))??;
    }

    let mut fetched = false;
    for (_, _, blob) in downloads {
        let Some(bid) = unhex(&blob.id) else { continue };
        let (_, body) = engine
            .api
            .bytes(
                Method::GET,
                &blob_path(&cfg.shared.space_id, &bid),
                Some(&token),
                None,
            )
            .await?;
        if body.len() < 4 {
            continue;
        }
        let blob_epoch = u32::from_be_bytes([body[0], body[1], body[2], body[3]]);
        let cfg_now = engine.config();
        let Some(key) = cfg_now.shared.key(blob_epoch) else {
            continue;
        };
        let Ok(bytes) = decrypt(&library_subkey(&key, subkey::BLOB), &body[4..], &bid) else {
            continue;
        };
        if blake3::keyed_hash(&bid_key, &bytes).as_bytes().as_slice() != bid.as_slice() {
            continue;
        }
        let Some(dir) = lib.data_dir().map(|d| d.join("blobs")) else {
            continue;
        };
        std::fs::create_dir_all(&dir).at(&dir)?;
        write_atomic(&dir.join(&blob.id), &bytes)?;
        fetched = true;
    }
    if fetched {
        let lib2 = Arc::clone(&lib);
        tokio::task::spawn_blocking(move || lib2.write_tree())
            .await
            .map_err(|_| Error::Sync("writing files failed".into()))??;
    }
    Ok(())
}
