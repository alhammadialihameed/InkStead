// SPDX-License-Identifier: GPL-3.0-or-later

//! What a device keeps to sync a library: `<app-data>/libraries/<id>/sync.json`.
//!
//! It holds the device's secret seeds, so it must never be inside the
//! library. Moving the seeds into the platform keychain (Keychain, Android
//! Keystore, HUKS) is still open.

use std::collections::BTreeMap;
use std::fs;
use std::path::{Path, PathBuf};

use serde::{Deserialize, Serialize};

use super::crypto::{BoxKey, SignKey, library_subkey, subkey};
use crate::error::{Error, IoContext, Result};
use crate::util::{b64_decode, b64_encode};

pub(crate) const SYNC_FILE: &str = "sync.json";

/// Base64url (no padding) bytes in JSON.
mod b64 {
    use serde::{Deserialize, Deserializer, Serializer};

    pub fn serialize<S: Serializer>(bytes: &[u8], s: S) -> Result<S::Ok, S::Error> {
        s.serialize_str(&crate::util::b64_encode(bytes))
    }

    pub fn deserialize<'de, D: Deserializer<'de>>(d: D) -> Result<Vec<u8>, D::Error> {
        let text = String::deserialize(d)?;
        crate::util::b64_decode(&text).ok_or_else(|| serde::de::Error::custom("invalid base64url"))
    }
}

/// Keys and ids of a library space, shared by the person's devices. Sent
/// to a new device when pairing and kept in the recovery bundle.
#[derive(Clone, Debug, Serialize, Deserialize)]
pub(crate) struct Shared {
    pub server_url: String,
    #[serde(with = "b64")]
    pub identity_seed: Vec<u8>,
    #[serde(with = "b64")]
    pub space_id: Vec<u8>,
    pub library_id: String,
    pub library_name: String,
    /// Library keys by epoch (base64url).
    pub keys: BTreeMap<u32, String>,
    #[serde(with = "b64")]
    pub recovery_secret: Vec<u8>,
}

/// `sync.json`.
#[derive(Clone, Debug, Serialize, Deserialize)]
pub(crate) struct SyncConfig {
    pub shared: Shared,
    #[serde(with = "b64")]
    pub device_seed: Vec<u8>,
    #[serde(with = "b64")]
    pub box_seed: Vec<u8>,
    pub device_name: String,
    pub platform: String,
    /// False until the person, the device and the space are on the server
    /// (the first device registers in the background).
    #[serde(default)]
    pub registered: bool,
    /// Invite token for a server that needs one, until registered.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub invite: Option<String>,
    /// When sync was turned on (the time in the first signed entries, so
    /// a repeated registration sends the same bytes).
    #[serde(default)]
    pub created_ms: i64,
}

fn seed(bytes: &[u8]) -> [u8; 32] {
    let mut out = [0u8; 32];
    if bytes.len() == 32 {
        out.copy_from_slice(bytes);
    }
    out
}

impl Shared {
    pub fn identity(&self) -> SignKey {
        SignKey::from_seed(&seed(&self.identity_seed))
    }

    pub fn person_id(&self) -> Vec<u8> {
        self.identity().public.to_vec()
    }

    pub fn identity_seed(&self) -> [u8; 32] {
        seed(&self.identity_seed)
    }

    pub fn key(&self, epoch: u32) -> Option<[u8; 32]> {
        let bytes = b64_decode(self.keys.get(&epoch)?)?;
        (bytes.len() == 32).then(|| seed(&bytes))
    }

    pub fn current_epoch(&self) -> u32 {
        self.keys.keys().next_back().copied().unwrap_or(0)
    }

    pub fn set_key(&mut self, epoch: u32, key: &[u8; 32]) {
        self.keys.insert(epoch, b64_encode(key));
    }

    /// The tag key, from the first epoch.
    pub fn tag_key(&self) -> Option<[u8; 32]> {
        let first = *self.keys.keys().next()?;
        Some(library_subkey(&self.key(first)?, subkey::TAG))
    }

    pub fn recovery_secret(&self) -> Option<[u8; 28]> {
        self.recovery_secret.as_slice().try_into().ok()
    }
}

impl SyncConfig {
    pub fn device(&self) -> SignKey {
        SignKey::from_seed(&seed(&self.device_seed))
    }

    pub fn boxes(&self) -> BoxKey {
        BoxKey::from_seed(&seed(&self.box_seed))
    }

    pub fn path(data_dir: &Path) -> PathBuf {
        data_dir.join(SYNC_FILE)
    }

    pub fn load(data_dir: &Path) -> Result<Option<Self>> {
        let path = Self::path(data_dir);
        match fs::read(&path) {
            Ok(bytes) => serde_json::from_slice(&bytes)
                .map(Some)
                .map_err(|source| Error::Json { path, source }),
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(None),
            Err(e) => Err(e).at(&path),
        }
    }

    pub fn save(&self, data_dir: &Path) -> Result<()> {
        fs::create_dir_all(data_dir).at(data_dir)?;
        let path = Self::path(data_dir);
        let json = serde_json::to_vec_pretty(self).map_err(|source| Error::Json {
            path: path.clone(),
            source,
        })?;
        // The library keys: readable by this user only, from the start.
        crate::util::write_atomic_private(&path, &json)?;
        #[cfg(unix)]
        {
            use std::os::unix::fs::PermissionsExt;
            let _ = fs::set_permissions(&path, fs::Permissions::from_mode(0o600));
        }
        Ok(())
    }

    pub fn remove(data_dir: &Path) -> Result<()> {
        let path = Self::path(data_dir);
        match fs::remove_file(&path) {
            Ok(()) => Ok(()),
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(()),
            Err(e) => Err(e).at(&path),
        }
    }
}
