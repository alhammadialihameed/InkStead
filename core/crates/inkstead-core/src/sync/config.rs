// SPDX-License-Identifier: GPL-3.0-or-later

//! What a device keeps to sync a library: `<app-data>/libraries/<id>/sync.json`.
//!
//! With the app's keystore registered ([`crate::secrets`]), the secret seeds,
//! the library keys and the recovery secret live there as `sync/<library id>`
//! and the file keeps only the rest. Without one they stay in the file, which
//! must therefore never be inside the library.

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

/// The secret part of `sync.json`, kept in the keystore as one item.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
struct Secrets {
    #[serde(with = "b64")]
    identity_seed: Vec<u8>,
    keys: BTreeMap<u32, String>,
    #[serde(with = "b64")]
    recovery_secret: Vec<u8>,
    #[serde(with = "b64")]
    device_seed: Vec<u8>,
    #[serde(with = "b64")]
    box_seed: Vec<u8>,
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
        Self::load_with(data_dir, crate::secrets::current().as_deref())
    }

    pub fn save(&self, data_dir: &Path) -> Result<()> {
        self.save_with(data_dir, crate::secrets::current().as_deref())
    }

    /// The server's address from the file alone, without the keystore: None without a server (Same Wi-Fi only, or
    /// only cloud folders) or without a readable file. With the keys gone it tells whether a recovery code can bring
    /// the library back, since only a server keeps the recovery bundle.
    pub(crate) fn server_in_file(data_dir: &Path) -> Option<String> {
        let bytes = fs::read(Self::path(data_dir)).ok()?;
        let cfg: Self = serde_json::from_slice(&bytes).ok()?;
        let url = cfg.shared.server_url.trim();
        (!url.is_empty() && !url.eq_ignore_ascii_case("lan")).then(|| url.to_owned())
    }

    /// The device's secrets are in this file (not yet moved, or no keystore).
    fn has_file_secrets(&self) -> bool {
        !self.device_seed.is_empty()
    }

    fn secrets(&self) -> Secrets {
        Secrets {
            identity_seed: self.shared.identity_seed.clone(),
            keys: self.shared.keys.clone(),
            recovery_secret: self.shared.recovery_secret.clone(),
            device_seed: self.device_seed.clone(),
            box_seed: self.box_seed.clone(),
        }
    }

    fn apply(&mut self, s: Secrets) {
        self.shared.identity_seed = s.identity_seed;
        self.shared.keys = s.keys;
        self.shared.recovery_secret = s.recovery_secret;
        self.device_seed = s.device_seed;
        self.box_seed = s.box_seed;
    }

    /// The file's copy once the secrets are in the keystore: the same, with the secret fields empty.
    fn stripped(&self) -> Self {
        let mut c = self.clone();
        c.apply(Secrets {
            identity_seed: Vec::new(),
            keys: BTreeMap::new(),
            recovery_secret: Vec::new(),
            device_seed: Vec::new(),
            box_seed: Vec::new(),
        });
        c
    }

    /// Loads `sync.json`, with its secrets from `store` when there is one.
    ///
    /// - Secrets in the file (an earlier version, or a keystore that refused): they are used, and moved into the
    ///   keystore when there is one: written, read back and compared, and only then taken out of the file. Any
    ///   failure leaves the file as it was, to try again next time.
    /// - No secrets in the file: they come from the keystore. When it has none (it was reset) this is
    ///   [`Error::SecretsMissing`]: new keys are never made here, they would orphan the library. A keystore that
    ///   cannot be read yet (before the first unlock) is [`Error::SecretsUnavailable`], to try again later.
    pub(crate) fn load_with(
        data_dir: &Path,
        store: Option<&dyn crate::secrets::SecretStore>,
    ) -> Result<Option<Self>> {
        let path = Self::path(data_dir);
        let mut cfg: Self = match fs::read(&path) {
            Ok(bytes) => serde_json::from_slice(&bytes).map_err(|source| Error::Json {
                path: path.clone(),
                source,
            })?,
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => return Ok(None),
            Err(e) => return Err(e).at(&path),
        };
        let name = crate::secrets::name("sync", data_dir);
        if cfg.has_file_secrets() {
            if let Some(store) = store {
                let blob = to_json(&path, &cfg.secrets())?;
                if crate::secrets::put_verified(store, &name, &blob) {
                    // Moved: the file keeps the rest. A failed write leaves the secrets in it for next time.
                    let _ = cfg.stripped().write_file(data_dir);
                }
            }
            return Ok(Some(cfg));
        }
        let blob = match store.map(|s| s.get(&name)) {
            Some(crate::secrets::SecretRead::Found(blob)) => blob,
            Some(crate::secrets::SecretRead::Unavailable) => return Err(Error::SecretsUnavailable),
            Some(crate::secrets::SecretRead::NotFound) | None => return Err(Error::SecretsMissing),
        };
        let secrets: Secrets = serde_json::from_slice(&blob).map_err(|source| Error::Json {
            path: path.clone(),
            source,
        })?;
        cfg.apply(secrets);
        Ok(Some(cfg))
    }

    /// Saves `sync.json`: the secrets into `store` (verified) and the rest into the file. When the keystore refuses,
    /// the secrets go into the file rather than be lost; the next load moves them.
    pub(crate) fn save_with(
        &self,
        data_dir: &Path,
        store: Option<&dyn crate::secrets::SecretStore>,
    ) -> Result<()> {
        if let Some(store) = store {
            let name = crate::secrets::name("sync", data_dir);
            let blob = to_json(&Self::path(data_dir), &self.secrets())?;
            if crate::secrets::put_verified(store, &name, &blob) {
                return self.stripped().write_file(data_dir);
            }
        }
        self.write_file(data_dir)
    }

    fn write_file(&self, data_dir: &Path) -> Result<()> {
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
        Self::remove_with(data_dir, crate::secrets::current().as_deref())
    }

    /// Sync turned off: the file and the keystore's item go.
    pub(crate) fn remove_with(
        data_dir: &Path,
        store: Option<&dyn crate::secrets::SecretStore>,
    ) -> Result<()> {
        if let Some(store) = store {
            store.remove(&crate::secrets::name("sync", data_dir));
        }
        let path = Self::path(data_dir);
        match fs::remove_file(&path) {
            Ok(()) => Ok(()),
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(()),
            Err(e) => Err(e).at(&path),
        }
    }
}

fn to_json<T: Serialize>(path: &Path, value: &T) -> Result<Vec<u8>> {
    serde_json::to_vec(value).map_err(|source| Error::Json {
        path: path.to_path_buf(),
        source,
    })
}

#[cfg(test)]
mod secret_store_tests {
    //! The sync keys in the app's keystore (ADR 0002): moved from the file only once read back, a failure leaves the
    //! file as it was, moving twice changes nothing, and a reset keystore is SecretsMissing, never new keys.

    use std::sync::Arc;
    use std::sync::atomic::Ordering;

    use super::*;
    use crate::secrets::{MemoryStore, SecretStore};

    fn config() -> SyncConfig {
        let mut keys = BTreeMap::new();
        keys.insert(1, b64_encode(&[7u8; 32]));
        SyncConfig {
            shared: Shared {
                server_url: "https://sync.example".into(),
                identity_seed: vec![1; 32],
                space_id: vec![2; 16],
                library_id: "lib-1".into(),
                library_name: "School".into(),
                keys,
                recovery_secret: vec![3; 28],
            },
            device_seed: vec![4; 32],
            box_seed: vec![5; 32],
            device_name: "iPad".into(),
            platform: "ipados".into(),
            registered: true,
            invite: None,
            created_ms: 1,
        }
    }

    /// `<tmp>/libraries/lib-1`, as the core names a library's data folder.
    fn data_dir() -> (tempfile::TempDir, PathBuf) {
        let tmp = tempfile::tempdir().unwrap();
        let dir = tmp.path().join("libraries").join("lib-1");
        (tmp, dir)
    }

    /// The keystore's copy of the library's secrets, read directly.
    fn item(store: &MemoryStore) -> Option<Vec<u8>> {
        store.items.lock().unwrap().get("sync/lib-1").cloned()
    }

    fn file_json(dir: &Path) -> serde_json::Value {
        serde_json::from_slice(&fs::read(SyncConfig::path(dir)).unwrap()).unwrap()
    }

    fn same_secrets(a: &SyncConfig, b: &SyncConfig) -> bool {
        a.secrets() == b.secrets()
    }

    #[test]
    fn an_old_file_moves_into_the_keystore_once_read_back() {
        let (_tmp, dir) = data_dir();
        let cfg = config();
        cfg.save_with(&dir, None).unwrap();
        assert_eq!(file_json(&dir)["device_seed"], b64_encode(&cfg.device_seed));

        let store = MemoryStore::default();
        let loaded = SyncConfig::load_with(&dir, Some(&store)).unwrap().unwrap();
        assert!(same_secrets(&loaded, &cfg), "the keys changed on the way");
        assert!(item(&store).is_some(), "not in the keystore");
        let file = file_json(&dir);
        assert_eq!(
            file["device_seed"], "",
            "the file still holds the device seed"
        );
        assert_eq!(file["box_seed"], "");
        assert_eq!(file["shared"]["identity_seed"], "");
        assert_eq!(
            file["shared"]["recovery_secret"], "",
            "the recovery secret stayed in the file"
        );
        assert!(
            file["shared"]["keys"].as_object().unwrap().is_empty(),
            "the library keys stayed in the file"
        );
        assert_eq!(
            file["shared"]["library_id"], "lib-1",
            "the rest of the file went"
        );
    }

    #[test]
    fn moving_twice_changes_nothing() {
        let (_tmp, dir) = data_dir();
        let cfg = config();
        cfg.save_with(&dir, None).unwrap();
        let store = MemoryStore::default();
        let first = SyncConfig::load_with(&dir, Some(&store)).unwrap().unwrap();
        let file = fs::read(SyncConfig::path(&dir)).unwrap();
        let kept = item(&store).unwrap();

        let second = SyncConfig::load_with(&dir, Some(&store)).unwrap().unwrap();
        assert!(same_secrets(&first, &second));
        assert_eq!(
            fs::read(SyncConfig::path(&dir)).unwrap(),
            file,
            "the file changed on a second load"
        );
        assert_eq!(
            item(&store).unwrap(),
            kept,
            "the item changed on a second load"
        );
    }

    #[test]
    fn a_keystore_that_refuses_leaves_the_file_for_next_time() {
        let (_tmp, dir) = data_dir();
        let cfg = config();
        cfg.save_with(&dir, None).unwrap();
        let store = MemoryStore::default();
        store.refuse.store(true, Ordering::SeqCst);
        let loaded = SyncConfig::load_with(&dir, Some(&store)).unwrap().unwrap();
        assert!(same_secrets(&loaded, &cfg));
        assert_eq!(
            file_json(&dir)["device_seed"],
            b64_encode(&cfg.device_seed),
            "the file lost its keys"
        );

        // Next launch the keystore takes them.
        store.refuse.store(false, Ordering::SeqCst);
        SyncConfig::load_with(&dir, Some(&store)).unwrap().unwrap();
        assert_eq!(file_json(&dir)["device_seed"], "");
    }

    #[test]
    fn a_write_that_does_not_read_back_leaves_the_file() {
        let (_tmp, dir) = data_dir();
        let cfg = config();
        cfg.save_with(&dir, None).unwrap();
        let store = MemoryStore::default();
        store.forget.store(true, Ordering::SeqCst);
        SyncConfig::load_with(&dir, Some(&store)).unwrap().unwrap();
        assert_eq!(
            file_json(&dir)["device_seed"],
            b64_encode(&cfg.device_seed),
            "moved without reading back"
        );
    }

    #[test]
    fn a_reset_keystore_is_secrets_missing_never_new_keys() {
        let (_tmp, dir) = data_dir();
        let store = MemoryStore::default();
        config().save_with(&dir, Some(&store)).unwrap();
        // The Keychain was reset: the file says the library syncs, but its keys are gone.
        store.remove("sync/lib-1");
        let err = SyncConfig::load_with(&dir, Some(&store)).unwrap_err();
        assert!(matches!(err, Error::SecretsMissing), "{err}");
        // The file is untouched: the recovery code can still rejoin this library.
        assert_eq!(file_json(&dir)["shared"]["library_id"], "lib-1");
        assert!(item(&store).is_none(), "keys were made up");
    }

    #[test]
    fn a_restore_onto_a_new_device_has_nothing_to_load() {
        // Neither the file (left out of backups) nor the item (this device only) came back.
        let (_tmp, dir) = data_dir();
        let store = MemoryStore::default();
        assert!(SyncConfig::load_with(&dir, Some(&store)).unwrap().is_none());
    }

    #[test]
    fn saving_with_a_keystore_keeps_the_keys_out_of_the_file() {
        let (_tmp, dir) = data_dir();
        let store = MemoryStore::default();
        let cfg = config();
        cfg.save_with(&dir, Some(&store)).unwrap();
        assert_eq!(file_json(&dir)["device_seed"], "");
        let loaded = SyncConfig::load_with(&dir, Some(&store)).unwrap().unwrap();
        assert!(same_secrets(&loaded, &cfg));
    }

    #[test]
    fn a_refused_save_keeps_the_keys_in_the_file_rather_than_lose_them() {
        let (_tmp, dir) = data_dir();
        let store = MemoryStore::default();
        store.refuse.store(true, Ordering::SeqCst);
        let cfg = config();
        cfg.save_with(&dir, Some(&store)).unwrap();
        assert_eq!(file_json(&dir)["device_seed"], b64_encode(&cfg.device_seed));
    }

    #[test]
    fn turning_sync_off_removes_the_item() {
        let (_tmp, dir) = data_dir();
        let store = MemoryStore::default();
        config().save_with(&dir, Some(&store)).unwrap();
        SyncConfig::remove_with(&dir, Some(&store)).unwrap();
        assert!(item(&store).is_none());
        assert!(!SyncConfig::path(&dir).exists());
    }

    #[test]
    fn without_a_keystore_the_file_is_as_before() {
        let (_tmp, dir) = data_dir();
        let cfg = config();
        cfg.save_with(&dir, None).unwrap();
        let loaded = SyncConfig::load_with(&dir, None).unwrap().unwrap();
        assert!(same_secrets(&loaded, &cfg));
        assert_eq!(file_json(&dir)["device_seed"], b64_encode(&cfg.device_seed));
    }

    #[test]
    fn a_library_whose_keys_are_gone_still_opens_and_says_so() {
        let tmp = tempfile::tempdir().unwrap();
        let root = tmp.path().join("library");
        let app = tmp.path().join("app");
        let options = || crate::library::OpenOptions {
            app_data_dir: Some(app.clone()),
            ..Default::default()
        };
        let lib = crate::library::Library::open_shared(&root, options()).unwrap();
        let dir = lib.data_dir().unwrap();
        drop(lib);
        // Saved through a keystore that has since been reset: the file holds no keys, and no keystore has them.
        config()
            .save_with(&dir, Some(&MemoryStore::default()))
            .unwrap();

        let lib = crate::library::Library::open_shared(&root, options()).unwrap();
        assert!(
            lib.sync_secrets_missing(),
            "the app is not told to offer the recovery code"
        );
        assert_eq!(lib.sync_status().state, crate::sync::SyncState::Error);
        assert_eq!(
            lib.sync_status().server.as_deref(),
            Some("https://sync.example"),
            "the app cannot tell that a recovery code can bring it back"
        );
        assert_eq!(file_json(&dir)["device_seed"], "", "keys were made up");

        // Turning sync on again would make new keys and orphan the library: refused, and the file stays as it was.
        let before = fs::read(SyncConfig::path(&dir)).unwrap();
        let err = lib.enable_sync("", "iPad", "ipados").unwrap_err();
        assert!(matches!(err, Error::SecretsMissing), "{err}");
        assert_eq!(
            fs::read(SyncConfig::path(&dir)).unwrap(),
            before,
            "new keys were saved over the lost ones"
        );
        assert!(lib.sync_engine().is_none());
    }

    #[test]
    fn a_library_without_a_server_whose_keys_are_gone_names_no_server() {
        let tmp = tempfile::tempdir().unwrap();
        let root = tmp.path().join("library");
        let app = tmp.path().join("app");
        let options = || crate::library::OpenOptions {
            app_data_dir: Some(app.clone()),
            ..Default::default()
        };
        let lib = crate::library::Library::open_shared(&root, options()).unwrap();
        let dir = lib.data_dir().unwrap();
        drop(lib);
        // Same Wi-Fi only (or only cloud folders): no server keeps a recovery bundle for it.
        let mut cfg = config();
        cfg.shared.server_url = String::new();
        cfg.save_with(&dir, Some(&MemoryStore::default())).unwrap();

        let lib = crate::library::Library::open_shared(&root, options()).unwrap();
        assert!(lib.sync_secrets_missing());
        assert_eq!(
            lib.sync_status().server,
            None,
            "the app would offer a recovery code that cannot work"
        );
        // The way back without a server: turn sync off here, then set it up again from another device.
        lib.disable_sync().unwrap();
        assert!(!lib.sync_secrets_missing());
        assert_eq!(lib.sync_status().state, crate::sync::SyncState::Off);
    }

    #[test]
    fn sync_turned_off_can_be_turned_on_again_with_new_keys() {
        let tmp = tempfile::tempdir().unwrap();
        let options = crate::library::OpenOptions {
            app_data_dir: Some(tmp.path().join("app")),
            ..Default::default()
        };
        let lib =
            crate::library::Library::open_shared(tmp.path().join("library"), options).unwrap();
        let dir = lib.data_dir().unwrap();

        lib.enable_sync("", "iPad", "ipados").unwrap();
        let first = lib.sync_engine().expect("sync did not start").config();
        lib.disable_sync().unwrap();
        assert!(lib.sync_engine().is_none());
        assert!(
            !SyncConfig::path(&dir).exists(),
            "turning sync off left the config"
        );

        lib.enable_sync("", "iPad", "ipados").unwrap();
        let second = lib
            .sync_engine()
            .expect("sync did not start again")
            .config();
        assert_ne!(
            second.device_seed, first.device_seed,
            "the old keys came back"
        );
        assert_ne!(second.shared.identity_seed, first.shared.identity_seed);
        assert_ne!(second.shared.recovery_secret, first.shared.recovery_secret);
        let saved = SyncConfig::load(&dir).unwrap().unwrap();
        assert_eq!(saved.device_seed, second.device_seed);
        assert!(!lib.sync_secrets_missing() && !lib.sync_secrets_unavailable());
        lib.disable_sync().unwrap();
    }

    #[test]
    fn sync_set_up_but_not_running_is_never_set_up_again() {
        let tmp = tempfile::tempdir().unwrap();
        let options = crate::library::OpenOptions {
            app_data_dir: Some(tmp.path().join("app")),
            ..Default::default()
        };
        // Opened without starting sync, with this device's config readable.
        let lib = Arc::new(
            crate::library::Library::open_with(tmp.path().join("library"), options).unwrap(),
        );
        let dir = lib.data_dir().unwrap();
        config().save_with(&dir, None).unwrap();
        let before = fs::read(SyncConfig::path(&dir)).unwrap();

        let err = lib.enable_sync("", "iPad", "ipados").unwrap_err();
        assert!(matches!(err, Error::InvalidArgument(_)), "{err}");
        assert_eq!(
            fs::read(SyncConfig::path(&dir)).unwrap(),
            before,
            "the config was replaced"
        );
        assert!(lib.sync_engine().is_none());
    }

    #[test]
    fn the_server_is_read_from_the_file_without_the_keys() {
        let (_tmp, dir) = data_dir();
        assert_eq!(SyncConfig::server_in_file(&dir), None, "no file");
        // Saved through a keystore: the file holds no keys, the address is still there.
        let mut cfg = config();
        cfg.save_with(&dir, Some(&MemoryStore::default())).unwrap();
        assert_eq!(
            SyncConfig::server_in_file(&dir).as_deref(),
            Some("https://sync.example")
        );
        for none in ["", " ", "lan", "LAN"] {
            cfg.shared.server_url = none.into();
            cfg.save_with(&dir, None).unwrap();
            assert_eq!(SyncConfig::server_in_file(&dir), None, "{none:?}");
        }
    }

    #[test]
    fn keys_not_readable_yet_say_so_and_start_later() {
        let tmp = tempfile::tempdir().unwrap();
        let options = crate::library::OpenOptions {
            app_data_dir: Some(tmp.path().join("app")),
            ..Default::default()
        };
        let lib =
            crate::library::Library::open_shared(tmp.path().join("library"), options).unwrap();
        let dir = lib.data_dir().unwrap();
        let mut cfg = config();
        cfg.shared.server_url = String::new();
        cfg.save_with(&dir, None).unwrap();
        // As the open finds it before the first unlock.
        lib.set_secrets_state(crate::sync::SecretsState::Unavailable);

        assert!(lib.sync_secrets_unavailable());
        assert!(
            !lib.sync_secrets_missing(),
            "a locked device would be offered the recovery code"
        );
        let status = lib.sync_status();
        assert_eq!(status.state, crate::sync::SyncState::Offline);
        assert_eq!(
            status.message.as_deref(),
            Some("Sync keys aren't readable yet. Unlock this device.")
        );
        assert_eq!(status.server, None, "a Same Wi-Fi library named a server");

        // Unlocked: the next resume starts sync with the same keys.
        lib.retry_sync_if_unavailable().unwrap();
        let engine = lib.sync_engine().expect("sync did not start");
        assert_eq!(engine.config().device_seed, vec![4; 32]);
        assert!(!lib.sync_secrets_unavailable());
        lib.disable_sync().unwrap();
    }

    #[test]
    fn a_locked_keystore_is_not_lost_keys() {
        let (_tmp, dir) = data_dir();
        let store = MemoryStore::default();
        config().save_with(&dir, Some(&store)).unwrap();
        let kept = item(&store);

        // Before the first unlock: unavailable, not missing (no recovery code offered, sync tries again later).
        store.locked.store(true, Ordering::SeqCst);
        let err = SyncConfig::load_with(&dir, Some(&store)).unwrap_err();
        assert!(matches!(err, Error::SecretsUnavailable), "{err}");

        store.locked.store(false, Ordering::SeqCst);
        assert_eq!(
            SyncConfig::load_with(&dir, Some(&store))
                .unwrap()
                .unwrap()
                .device_seed,
            vec![4; 32]
        );
        assert_eq!(item(&store), kept);
    }

    #[test]
    fn a_config_change_is_saved_and_seen() {
        let tmp = tempfile::tempdir().unwrap();
        let options = crate::library::OpenOptions {
            app_data_dir: Some(tmp.path().join("app")),
            ..Default::default()
        };
        let lib =
            crate::library::Library::open_shared(tmp.path().join("library"), options).unwrap();
        lib.enable_sync("", "iPad", "ipados").unwrap();
        let engine = lib.sync_engine().unwrap();

        engine
            .update_config(|c| c.device_name = "Study iPad".into())
            .unwrap();
        assert_eq!(engine.config().device_name, "Study iPad");
        let saved = SyncConfig::load(&lib.data_dir().unwrap()).unwrap().unwrap();
        assert_eq!(saved.device_name, "Study iPad");
        assert_eq!(saved.device_seed, engine.config().device_seed);
        lib.disable_sync().unwrap();
    }
}
