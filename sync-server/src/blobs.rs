// SPDX-License-Identifier: AGPL-3.0-or-later

//! Blob files on disk: `<blob_dir>/<space>/<blob>` and `<blob>.part` while
//! an upload is incomplete. Names are base64url of the ids.

use std::path::{Path, PathBuf};

use crate::util::b64;

pub fn blob_path(dir: &Path, space_id: &[u8], blob_id: &[u8]) -> PathBuf {
    dir.join(b64(space_id)).join(b64(blob_id))
}

pub fn part_path(dir: &Path, space_id: &[u8], blob_id: &[u8]) -> PathBuf {
    dir.join(b64(space_id))
        .join(format!("{}.part", b64(blob_id)))
}

pub async fn remove_blob_files(dir: &Path, space_id: &[u8], blob_id: &[u8]) {
    for path in [
        blob_path(dir, space_id, blob_id),
        part_path(dir, space_id, blob_id),
    ] {
        if let Err(err) = tokio::fs::remove_file(&path).await
            && err.kind() != std::io::ErrorKind::NotFound
        {
            tracing::warn!("cannot remove a blob file: {err}");
        }
    }
}

pub async fn remove_space_dir(dir: &Path, space_id: &[u8]) {
    let path = dir.join(b64(space_id));
    if let Err(err) = tokio::fs::remove_dir_all(&path).await
        && err.kind() != std::io::ErrorKind::NotFound
    {
        tracing::warn!("cannot remove a space's blob folder: {err}");
    }
}
