// SPDX-License-Identifier: GPL-3.0-or-later

//! Free sync through the user's own Google Drive, Dropbox or OneDrive
//! (SYN-29).
//!
//! The provider is a mailbox. Inside the app's own folder, per library
//! (`<space>` is the space id in hex):
//!
//! - `<space>/log/<device>/<seq>.bin`: batches of this device's envelopes,
//!   written only by that device (`<device>` is its key in hex, `<seq>`
//!   counts from 1, zero-padded to 20 digits);
//! - `<space>/keys.bin`: the roster (signed device entries and keyboxes);
//! - `<space>/pair/<device>.req` and `.acc`: a new device's join request
//!   and the answer;
//! - `<space>/blobs/<id>/<epoch>/`: files, as sealed blobs in parts (see
//!   [`files`]).
//!
//! A batch file is `IKL1` and then, per envelope, a 4-byte big-endian
//! length and the protobuf `Envelope`. See docs/formats/cloud-sync.md.

pub(crate) mod davbox;
mod files;
pub(crate) mod mailbox;
pub(crate) mod oauth;

use std::collections::{BTreeSet, HashMap, HashSet};
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::sync::{Arc, Mutex, Weak};
use std::time::Duration;

use inkstead_sync_proto::Message as _;
use inkstead_sync_proto::v1::{self as pb, DeviceAction};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use tokio::sync::Notify;

use self::mailbox::{Account, Mailbox, log_path, parse_log_path};
use self::oauth::{Endpoints, Tokens};
use super::asking::{Answer, Asked, NewDevice};
use super::config::Shared;
use super::crypto::{BoxKey, SignKey, confirm_code, person_meta_key, seal};
use super::engine::{Engine, seal_meta};
use super::roster::Roster;
use super::transport::{CloudAuthRequest, CloudProvider, Link, Transport};
use super::{SyncState, SyncStatus, runtime};
use crate::error::{Error, IoContext, Result};
use crate::library::Library;
use crate::util::{b64_decode, b64_encode, hex, now_ms, unhex, write_atomic};

/// The key mixed into the code both devices show for a cloud join (there
/// is no shared secret; the code binds the request file).
fn cloud_code(request: &[u8]) -> String {
    confirm_code(
        &blake3::derive_key("inkstead cloud join code v1", b""),
        request,
    )
}

pub(crate) const CLOUD_FILE: &str = "cloud.json";
const MAGIC: &[u8; 4] = b"IKL1";
const FILE_BYTES: usize = 1 << 20;
const DEFAULT_POLL: Duration = Duration::from_secs(3);
const REQUEST_AGE_MS: i64 = 10 * 60_000;

/// What went wrong talking to a provider.
#[derive(Debug)]
pub(crate) enum Fail {
    /// The sign-in no longer works.
    Auth(String),
    /// Rate limited or the provider is struggling.
    Busy(String),
    /// No network.
    Net(String),
    /// The storage is full.
    Full,
    /// A plain-http address outside the person's own network (#877).
    Insecure,
    Other(String),
}

impl Fail {
    fn into_error(self, provider: CloudProvider) -> Error {
        Error::Sync(match self {
            Fail::Auth(m) => format!("Sign in to {} again ({m}).", provider.label()),
            Fail::Busy(m) => format!("{} is busy ({m}); try again soon.", provider.label()),
            Fail::Net(m) => format!("Can't reach {} ({m}).", provider.label()),
            Fail::Full => format!("Your {} is full.", provider.label()),
            Fail::Insecure => return Error::InsecureTransport,
            Fail::Other(m) => format!("{}: {m}", provider.label()),
        })
    }
}

/// `cloud.json`: the accounts this device syncs a library through. Holds
/// refresh tokens and app passwords: with the app's keystore registered
/// ([`crate::secrets`]) the whole list lives there as `cloud/<library id>` and
/// the file only says so; without one it stays in the file (mode 0600), next
/// to `sync.json`.
#[derive(Clone, Debug, Default, Serialize, Deserialize)]
pub(crate) struct CloudFile {
    #[serde(default)]
    pub accounts: Vec<AccountConfig>,
    /// The accounts are in the keystore (the file's copy only).
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub in_store: bool,
}

#[derive(Clone, Debug, Serialize, Deserialize)]
pub(crate) struct AccountConfig {
    pub provider: String,
    pub client_id: String,
    pub redirect_uri: String,
    pub endpoints: Endpoints,
    pub tokens: Tokens,
    /// For a folder provider (iCloud): the folder on this device. For
    /// WebDAV: the server's files folder.
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub folder: String,
    /// For WebDAV: the user name and app password (this file is mode
    /// 0600, like the other providers' refresh tokens).
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub user: String,
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub password: String,
}

impl CloudFile {
    /// The accounts. `Err(SecretsMissing)` when the keystore lost them and `Err(SecretsUnavailable)` when it cannot be
    /// read yet: a caller that changes the list and saves it must stop there, or it would wipe the other accounts.
    pub(crate) fn load(dir: &Path) -> Result<CloudFile> {
        Self::load_with(dir, crate::secrets::current().as_deref())
    }

    /// The accounts, to change and save: a keystore that lost them (reset) gives none, so the person can sign in to
    /// a cloud again; one that cannot be read yet is an error, as saving would overwrite accounts that are still
    /// there.
    pub(crate) fn load_for_change(dir: &Path) -> Result<CloudFile> {
        Self::for_change(Self::load(dir))
    }

    fn for_change(loaded: Result<CloudFile>) -> Result<CloudFile> {
        match loaded {
            Err(Error::SecretsMissing) => Ok(CloudFile::default()),
            other => other,
        }
    }

    pub(crate) fn save(&self, dir: &Path) -> Result<()> {
        self.save_with(dir, crate::secrets::current().as_deref())
    }

    /// The accounts: moved from the file into `store` when they are still in the file (written, read back and
    /// compared before the file loses them), or read from `store`. A keystore without them (it was reset) is
    /// `SecretsMissing`, one that cannot be read yet `SecretsUnavailable`: the person signs in to the cloud again, but
    /// nothing saves over them meanwhile.
    pub(crate) fn load_with(
        dir: &Path,
        store: Option<&dyn crate::secrets::SecretStore>,
    ) -> Result<CloudFile> {
        let file: CloudFile = std::fs::read(dir.join(CLOUD_FILE))
            .ok()
            .and_then(|b| serde_json::from_slice(&b).ok())
            .unwrap_or_default();
        let name = crate::secrets::name("cloud", dir);
        if !file.in_store {
            if let Some(store) = store
                && !file.accounts.is_empty()
                && let Ok(blob) = serde_json::to_vec(&file)
                && crate::secrets::put_verified(store, &name, &blob)
            {
                let _ = CloudFile::marker().write_file(dir);
            }
            return Ok(file);
        }
        match store.map(|s| s.get(&name)) {
            Some(crate::secrets::SecretRead::Found(blob)) => {
                let mut f: CloudFile =
                    serde_json::from_slice(&blob).map_err(|source| Error::Json {
                        path: dir.join(CLOUD_FILE),
                        source,
                    })?;
                f.in_store = false;
                Ok(f)
            }
            Some(crate::secrets::SecretRead::Unavailable) => Err(Error::SecretsUnavailable),
            Some(crate::secrets::SecretRead::NotFound) | None => Err(Error::SecretsMissing),
        }
    }

    /// The accounts into `store` (verified) and a marker into the file; into the file when the keystore refuses.
    pub(crate) fn save_with(
        &self,
        dir: &Path,
        store: Option<&dyn crate::secrets::SecretStore>,
    ) -> Result<()> {
        let mut full = self.clone();
        full.in_store = false;
        if let Some(store) = store
            && let Ok(blob) = serde_json::to_vec(&full)
            && crate::secrets::put_verified(store, &crate::secrets::name("cloud", dir), &blob)
        {
            return CloudFile::marker().write_file(dir);
        }
        full.write_file(dir)
    }

    /// What the file says once the accounts are in the keystore.
    fn marker() -> CloudFile {
        CloudFile {
            accounts: Vec::new(),
            in_store: true,
        }
    }

    fn write_file(&self, dir: &Path) -> Result<()> {
        std::fs::create_dir_all(dir).at(dir)?;
        let path = dir.join(CLOUD_FILE);
        let json = serde_json::to_vec_pretty(self).map_err(|source| Error::Json {
            path: path.clone(),
            source,
        })?;
        write_atomic(&path, &json)?;
        #[cfg(unix)]
        {
            use std::os::unix::fs::PermissionsExt;
            let _ = std::fs::set_permissions(&path, std::fs::Permissions::from_mode(0o600));
        }
        Ok(())
    }

    fn upsert(&mut self, account: AccountConfig) {
        self.accounts.retain(|a| a.provider != account.provider);
        self.accounts.push(account);
    }
}

fn persist_tokens(dir: PathBuf, provider: CloudProvider) -> Box<dyn Fn(&Tokens) + Send + Sync> {
    Box::new(move |tokens: &Tokens| {
        // Tokens that cannot be read now are not saved over (that would drop the other accounts).
        let Ok(mut file) = CloudFile::load(&dir) else {
            return;
        };
        if let Some(a) = file
            .accounts
            .iter_mut()
            .find(|a| a.provider == provider.key())
        {
            a.tokens = tokens.clone();
            let _ = file.save(&dir);
        }
    })
}

fn encode_batch(envs: &[Vec<u8>]) -> Vec<u8> {
    let mut out = MAGIC.to_vec();
    for e in envs {
        out.extend_from_slice(&(e.len() as u32).to_be_bytes());
        out.extend_from_slice(e);
    }
    out
}

fn decode_batch(bytes: &[u8]) -> Vec<pb::Envelope> {
    match bytes.strip_prefix(MAGIC.as_slice()) {
        Some(rest) => super::lan::parse_envelopes(rest),
        None => Vec::new(),
    }
}

/// One cloud account syncing one library.
pub(crate) struct CloudLink {
    pub(crate) provider: CloudProvider,
    mailbox: Mailbox,
    engine: Weak<Engine>,
    space: String,
    me: String,
    state: Mutex<(SyncState, Option<String>)>,
    /// The last round failed on a plain-http address outside the person's
    /// own network (#877): the apps offer to edit the address.
    insecure: AtomicBool,
    active: AtomicBool,
    delivered: AtomicU64,
    wake: Notify,
    stopped: AtomicBool,
    known: Mutex<HashMap<String, BTreeSet<u64>>>,
    requests: Mutex<BTreeSet<String>>,
    handled: Mutex<HashSet<String>>,
    /// Blobs complete in the folder: id to the epoch they were sealed in.
    blob_done: Mutex<HashMap<String, u32>>,
    /// Blob part files in the folder.
    blob_parts: Mutex<HashSet<String>>,
}

impl Link for CloudLink {
    fn transport(&self) -> Transport {
        self.provider.transport()
    }

    fn active(&self) -> bool {
        self.active.load(Ordering::SeqCst)
    }

    fn delivered_through(&self) -> u64 {
        self.delivered.load(Ordering::SeqCst)
    }

    fn wake(&self) {
        self.wake.notify_one();
    }

    fn stop(&self) {
        self.stopped.store(true, Ordering::SeqCst);
        self.active.store(false, Ordering::SeqCst);
        self.wake.notify_one();
    }
}

impl CloudLink {
    fn key(&self, what: &str) -> String {
        format!("cloud:{}:{what}", self.provider.key())
    }

    pub(crate) fn state(&self) -> (SyncState, Option<String>) {
        self.state.lock().unwrap_or_else(|e| e.into_inner()).clone()
    }

    fn set_state(&self, engine: &Engine, state: SyncState, message: Option<String>) {
        let changed = {
            let mut s = self.state.lock().unwrap_or_else(|e| e.into_inner());
            let changed = s.0 != state || s.1 != message;
            *s = (state, message);
            changed
        };
        self.active
            .store(state == SyncState::Online, Ordering::SeqCst);
        if changed {
            engine.notify_status_change();
        }
    }

    fn keys_path(&self) -> String {
        format!("{}/keys.bin", self.space)
    }

    async fn run(self: Arc<Self>) {
        let mut first = true;
        let mut backoff = Duration::from_secs(1);
        loop {
            if self.stopped.load(Ordering::SeqCst) {
                break;
            }
            let Some(engine) = self.engine.upgrade() else {
                break;
            };
            if engine.mesh.stopped() {
                break;
            }
            let paused = engine.mesh.paused.load(Ordering::SeqCst)
                || !engine.mesh.online.load(Ordering::SeqCst);
            if paused {
                self.set_state(&engine, SyncState::Offline, None);
                drop(engine);
                tokio::select! {
                    _ = self.wake.notified() => {}
                    _ = tokio::time::sleep(Duration::from_secs(5)) => {}
                }
                continue;
            }
            let label = self.provider.label();
            match self.round(&engine, first).await {
                Ok(()) => {
                    if first {
                        engine.mark_live();
                    }
                    first = false;
                    backoff = Duration::from_secs(1);
                    self.insecure.store(false, Ordering::SeqCst);
                    self.set_state(&engine, SyncState::Online, None);
                    engine.mark_synced();
                }
                Err(Fail::Auth(_)) => {
                    self.insecure.store(false, Ordering::SeqCst);
                    self.set_state(
                        &engine,
                        SyncState::Error,
                        Some(format!("Sign in to {label} again.")),
                    );
                    drop(engine);
                    tokio::select! {
                        _ = self.wake.notified() => {}
                        _ = tokio::time::sleep(Duration::from_secs(300)) => {}
                    }
                    continue;
                }
                Err(fail) => {
                    let insecure = matches!(fail, Fail::Insecure);
                    let (state, message) = match fail {
                        Fail::Busy(_) => {
                            (SyncState::Online, "Syncing slower than usual.".to_owned())
                        }
                        Fail::Net(_) => (SyncState::Offline, format!("Can't reach {label}.")),
                        Fail::Full => (
                            SyncState::Error,
                            format!("Your {label} is full. Changes stay on this device."),
                        ),
                        Fail::Insecure => (
                            SyncState::Error,
                            format!("{label}: {}", Error::InsecureTransport),
                        ),
                        Fail::Other(m) => (SyncState::Error, format!("{label}: {m}")),
                        Fail::Auth(_) => unreachable!(),
                    };
                    self.insecure.store(insecure, Ordering::SeqCst);
                    self.set_state(&engine, state, Some(message));
                    self.active.store(false, Ordering::SeqCst);
                    drop(engine);
                    tokio::select! {
                        _ = self.wake.notified() => {}
                        _ = tokio::time::sleep(backoff) => {}
                    }
                    backoff = (backoff * 2).min(Duration::from_secs(60));
                    continue;
                }
            }
            let poll = match engine.mesh.poll_ms.load(Ordering::SeqCst) {
                0 => self.mailbox.poll().unwrap_or(DEFAULT_POLL),
                ms => Duration::from_millis(ms),
            };
            drop(engine);
            if self.mailbox.is_dropbox() {
                tokio::select! {
                    _ = self.mailbox.wait(Duration::from_secs(30)) => {}
                    _ = self.wake.notified() => {}
                }
            } else {
                tokio::select! {
                    _ = tokio::time::sleep(poll) => {}
                    _ = self.wake.notified() => {}
                }
            }
        }
    }

    async fn round(&self, engine: &Arc<Engine>, first: bool) -> std::result::Result<(), Fail> {
        let paths = if first {
            self.mailbox.list_all().await?
        } else {
            self.mailbox.changes().await?
        };
        let prefix = format!("{}/", self.space);
        let keys_path = self.keys_path();
        let mut keys_changed = first;
        let mut own_last = 0;
        for p in paths {
            if !p.starts_with(&prefix) {
                continue;
            }
            if p == keys_path {
                keys_changed = true;
            } else if let Some((id, epoch, done)) = files::parse_blob_path(&self.space, &p) {
                if done {
                    self.blob_done
                        .lock()
                        .unwrap_or_else(|e| e.into_inner())
                        .insert(id, epoch);
                } else {
                    self.blob_parts
                        .lock()
                        .unwrap_or_else(|e| e.into_inner())
                        .insert(p);
                }
            } else if let Some((_, device, seq)) = parse_log_path(&p) {
                if device == self.me {
                    own_last = own_last.max(seq);
                } else {
                    self.known
                        .lock()
                        .unwrap_or_else(|e| e.into_inner())
                        .entry(device)
                        .or_default()
                        .insert(seq);
                }
            } else if p.starts_with(&format!("{prefix}pair/")) && p.ends_with(".req") {
                self.requests
                    .lock()
                    .unwrap_or_else(|e| e.into_inner())
                    .insert(p);
            }
        }
        // Batches this device wrote before (sync turned off and on again)
        // keep their numbers; new ones come after them.
        let seq_key = self.key("seq");
        if own_last > engine.mesh.store.get_u64(&seq_key) {
            let _ = engine.mesh.store.set_u64(&seq_key, own_last);
        }
        self.sync_roster(engine, keys_changed).await?;
        self.upload(engine).await?;
        self.download(engine).await?;
        self.read_requests(engine).await?;
        self.files(engine).await?;
        Ok(())
    }

    /// Merges `keys.bin` into the roster and writes it back when this
    /// device knows more.
    async fn sync_roster(
        &self,
        engine: &Arc<Engine>,
        fetch: bool,
    ) -> std::result::Result<(), Fail> {
        let mesh = &engine.mesh;
        let written = mesh.store.get(&self.key("roster")).unwrap_or_default();
        let local = mesh.roster();
        if !fetch && written == local.to_bytes() {
            return Ok(());
        }
        let remote = self
            .mailbox
            .get(&self.keys_path())
            .await?
            .and_then(|b| Roster::from_bytes(&b));
        if let Some(remote) = &remote {
            match mesh.merge_roster(engine, remote) {
                Ok(true) => {
                    mesh.stop();
                    return Err(Fail::Other("this device was removed".into()));
                }
                Ok(false) => {}
                Err(e) => return Err(Fail::Other(e.to_string())),
            }
        }
        let local = mesh.roster();
        let behind = match &remote {
            None => true,
            Some(r) => {
                r.entries.len() < local.entries.len() || r.keyboxes.len() < local.keyboxes.len()
            }
        };
        if behind {
            if remote.is_none() && mesh.store.get(&self.key("roster")).is_some() {
                // The folder was emptied by hand: upload everything again.
                let _ = mesh.store.set_u64(&self.key("up"), 0);
            }
            self.mailbox
                .put(&self.keys_path(), local.to_bytes())
                .await?;
        }
        let _ = mesh.store.set(&self.key("roster"), &local.to_bytes());
        Ok(())
    }

    /// Writes this device's envelopes not uploaded yet.
    async fn upload(&self, engine: &Arc<Engine>) -> std::result::Result<(), Fail> {
        let store = &engine.mesh.store;
        let me = engine.config().device().public;
        loop {
            let after = store.get_u64(&self.key("up"));
            let batch = store
                .after(&me, after, 512)
                .map_err(|e| Fail::Other(e.to_string()))?;
            if batch.is_empty() {
                self.delivered.fetch_max(after, Ordering::SeqCst);
                return Ok(());
            }
            let mut envs = Vec::new();
            let mut size = 0;
            let mut last = after;
            for (msg, data) in batch {
                size += data.len() + 4;
                envs.push(data);
                last = msg;
                if size > FILE_BYTES {
                    break;
                }
            }
            let seq = store.get_u64(&self.key("seq")) + 1;
            self.mailbox
                .put(&log_path(&self.space, &self.me, seq), encode_batch(&envs))
                .await?;
            let _ = store.set_u64(&self.key("seq"), seq);
            let _ = store.set_u64(&self.key("up"), last);
            self.delivered.fetch_max(last, Ordering::SeqCst);
            engine.notify_status_change();
        }
    }

    /// Reads other devices' new batches, in order per device.
    async fn download(&self, engine: &Arc<Engine>) -> std::result::Result<(), Fail> {
        let known: Vec<(String, Vec<u64>)> = self
            .known
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .iter()
            .map(|(d, s)| (d.clone(), s.iter().copied().collect()))
            .collect();
        let store = &engine.mesh.store;
        for (device, seqs) in known {
            let key = self.key(&format!("read:{device}"));
            let mut read = store.get_u64(&key);
            for seq in seqs {
                if seq <= read {
                    continue;
                }
                if read != 0 && seq != read + 1 {
                    break;
                }
                let Some(bytes) = self
                    .mailbox
                    .get(&log_path(&self.space, &device, seq))
                    .await?
                else {
                    break;
                };
                let envs = decode_batch(&bytes);
                if let Err(e) = super::mesh::ingest(engine, envs, "cloud").await {
                    return Err(Fail::Other(e.to_string()));
                }
                read = seq;
                let _ = store.set_u64(&key, read);
                if let Some(pk) = unhex(&device) {
                    engine.mesh.saw(&pk);
                }
            }
        }
        Ok(())
    }

    /// Join requests become pending joins for the app to answer.
    async fn read_requests(&self, engine: &Arc<Engine>) -> std::result::Result<(), Fail> {
        let paths: Vec<String> = self
            .requests
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .iter()
            .cloned()
            .collect();
        let cfg = engine.config();
        let my_box = b64_encode(&cfg.boxes().public);
        for path in paths {
            if self
                .handled
                .lock()
                .unwrap_or_else(|e| e.into_inner())
                .contains(&path)
            {
                continue;
            }
            let Some(bytes) = self.mailbox.get(&path).await? else {
                self.requests
                    .lock()
                    .unwrap_or_else(|e| e.into_inner())
                    .remove(&path);
                continue;
            };
            self.handled
                .lock()
                .unwrap_or_else(|e| e.into_inner())
                .insert(path.clone());
            let Ok(v) = serde_json::from_slice::<Value>(&bytes) else {
                continue;
            };
            if now_ms() - v["at_ms"].as_i64().unwrap_or(0) > REQUEST_AGE_MS {
                continue;
            }
            let (Some(device_pk), Some(box_pk)) = (
                v["device"].as_str().and_then(b64_decode),
                v["box"].as_str().and_then(b64_decode),
            ) else {
                continue;
            };
            if device_pk.len() != 32 || box_pk.len() != 32 {
                continue;
            }
            if engine.mesh.active_members(engine).contains_key(&device_pk) {
                continue;
            }
            let sealed = v["sealed"]
                .as_array()
                .into_iter()
                .flatten()
                .find(|s| s["to"].as_str() == Some(my_box.as_str()))
                .and_then(|s| s["data"].as_str().and_then(b64_decode));
            let meta = sealed
                .and_then(|s| cfg.boxes().open(&s).ok())
                .and_then(|b| serde_json::from_slice::<Value>(&b).ok())
                .unwrap_or(Value::Null);
            let name = meta["name"].as_str().unwrap_or("").to_owned();
            let platform = meta["platform"].as_str().unwrap_or("").to_owned();
            let device = NewDevice {
                device_pk: &device_pk,
                box_pk: &box_pk,
                name: &name,
                platform: &platform,
                confirm_code: cloud_code(&bytes),
            };
            let Some(mut asked) = Asked::new(engine, &device) else {
                // Another device is being added; try again next round.
                self.handled
                    .lock()
                    .unwrap_or_else(|e| e.into_inner())
                    .remove(&path);
                continue;
            };
            let Some(link) = engine
                .mesh
                .clouds()
                .into_iter()
                .find(|c| c.provider == self.provider)
            else {
                continue;
            };
            let engine = Arc::clone(engine);
            runtime().spawn(async move {
                // A cloud folder doesn't show when the device leaves.
                let until = tokio::time::Instant::now() + super::pairing::OFFER_TIME;
                let answer = asked.answer(until, std::future::pending()).await;
                drop(asked);
                let accepted = match answer {
                    Answer::Yes => true,
                    Answer::No => false,
                    // Nothing is written. The new device stops waiting and
                    // says that nobody added it in time.
                    Answer::Left | Answer::Expired => return,
                };
                if let Err(e) = link
                    .answer(&engine, &device_pk, &box_pk, (&name, &platform), accepted)
                    .await
                {
                    engine.set_state_message(
                        engine.status().state,
                        Some(format!("Adding a device failed: {e}")),
                    );
                }
            });
        }
        Ok(())
    }

    /// Answers a join request: on yes the device is added and gets the
    /// keys sealed for it.
    pub(crate) async fn answer(
        &self,
        engine: &Arc<Engine>,
        device_pk: &[u8],
        box_pk: &[u8],
        (name, platform): (&str, &str),
        accept: bool,
    ) -> Result<()> {
        let device_hex = hex(device_pk);
        let acc_path = format!("{}/pair/{device_hex}.acc", self.space);
        let fail = |f: Fail| f.into_error(self.provider);
        if !accept {
            self.mailbox
                .put(
                    &acc_path,
                    json!({ "v": 1, "refused": true }).to_string().into_bytes(),
                )
                .await
                .map_err(fail)?;
            return Ok(());
        }
        engine
            .mesh
            .add_device(engine, device_pk, box_pk, name, platform)?;
        if engine.has_server() {
            register_on_server(engine, device_pk, box_pk, name, platform).await?;
        }
        let cfg = engine.config();
        let mut shared = cfg.shared.clone();
        let keys: serde_json::Map<String, Value> = shared
            .keys
            .iter()
            .map(|(e, k)| (e.to_string(), json!(k)))
            .collect();
        shared.keys.clear();
        let body = json!({
            "v": 1,
            "person": b64_encode(&cfg.shared.person_id()),
            "shared": shared,
            "keys": keys,
        });
        let sealed = seal(body.to_string().as_bytes(), box_pk)?;
        let roster = engine.mesh.roster().to_bytes();
        self.mailbox
            .put(&self.keys_path(), roster)
            .await
            .map_err(fail)?;
        self.mailbox.put(&acc_path, sealed).await.map_err(fail)?;
        self.wake.notify_one();
        Ok(())
    }
}

/// Adds a device to the person's list and keyboxes on the server (when a
/// library with a server is joined through a cloud folder).
async fn register_on_server(
    engine: &Engine,
    device_pk: &[u8],
    box_pk: &[u8],
    name: &str,
    platform: &str,
) -> Result<()> {
    let cfg = engine.config();
    let token = engine.api.device_token(&cfg.device()).await?;
    let list = engine.refresh_devices().await?;
    let meta = seal_meta(
        &person_meta_key(&cfg.shared.identity_seed()),
        name,
        platform,
    )?;
    engine
        .api
        .append_device_entry(
            &token,
            &cfg.shared.identity(),
            &list,
            DeviceAction::Add,
            device_pk,
            box_pk,
            meta,
        )
        .await?;
    for epoch in cfg.shared.keys.keys() {
        if let Some(k) = cfg.shared.key(*epoch) {
            engine
                .api
                .put_keybox(
                    &token,
                    &cfg.shared.space_id,
                    device_pk,
                    *epoch,
                    &seal(&k, box_pk)?,
                )
                .await?;
        }
    }
    let _ = engine.refresh_devices().await;
    Ok(())
}

fn start_link(engine: &Arc<Engine>, account: &AccountConfig) {
    let Some(provider) = CloudProvider::from_key(&account.provider) else {
        return;
    };
    let cfg = engine.config();
    let mailbox = if provider.is_folder() {
        Mailbox::folder(PathBuf::from(&account.folder))
    } else if provider == CloudProvider::WebDav {
        match crate::backup::webdav::Dav::new(&account.folder, &account.user, &account.password) {
            Ok(dav) => Mailbox::webdav(dav),
            Err(_) => return,
        }
    } else {
        Mailbox::new(Arc::new(Account::new(
            provider,
            account.endpoints.clone(),
            account.client_id.clone(),
            account.tokens.clone(),
            persist_tokens(engine.data_dir.clone(), provider),
        )))
    };
    let link = Arc::new(CloudLink {
        provider,
        mailbox,
        engine: Arc::downgrade(engine),
        space: hex(&cfg.shared.space_id),
        me: hex(&cfg.device().public),
        state: Mutex::new((SyncState::Connecting, None)),
        insecure: AtomicBool::new(false),
        active: AtomicBool::new(false),
        delivered: AtomicU64::new(0),
        wake: Notify::new(),
        stopped: AtomicBool::new(false),
        known: Mutex::new(HashMap::new()),
        requests: Mutex::new(BTreeSet::new()),
        handled: Mutex::new(HashSet::new()),
        blob_done: Mutex::new(HashMap::new()),
        blob_parts: Mutex::new(HashSet::new()),
    });
    {
        let mut clouds = engine.mesh.clouds.lock().unwrap_or_else(|e| e.into_inner());
        clouds.retain(|c| {
            if c.provider == provider {
                Link::stop(c.as_ref());
                false
            } else {
                true
            }
        });
        clouds.push(Arc::clone(&link));
    }
    runtime().spawn(link.run());
    engine.notify_status_change();
}

/// Starts a link for every account in `cloud.json`.
pub(crate) fn start_links(engine: &Arc<Engine>) {
    // Read only: accounts that cannot be read now are simply not started.
    for account in CloudFile::load(&engine.data_dir)
        .unwrap_or_default()
        .accounts
    {
        start_link(engine, &account);
    }
}

impl Library {
    /// Starts signing in to a cloud provider for this library: open the
    /// returned URL in the browser.
    pub fn cloud_auth_start(
        &self,
        provider: CloudProvider,
        client_id: &str,
        redirect_uri: &str,
    ) -> Result<CloudAuthRequest> {
        oauth::start(
            provider,
            client_id,
            redirect_uri,
            Some(self.id().to_owned()),
        )
    }

    /// Finishes the sign-in with the redirect URL and starts syncing
    /// through the provider. Turns sync on first (keys, no server) when it
    /// was off. Waits for the network: call it off the main thread.
    pub fn cloud_auth_finish(
        self: &Arc<Self>,
        redirect_url: &str,
        device_name: &str,
        platform: &str,
    ) -> Result<SyncStatus> {
        let (pending, code) = oauth::take(redirect_url)?;
        if pending.library.as_deref() != Some(self.id()) {
            return Err(Error::InvalidArgument(
                "this sign-in was started for another library".into(),
            ));
        }
        let provider = pending.provider;
        let tokens = runtime()
            .block_on(oauth::exchange(&pending, &code))
            .map_err(|f| f.into_error(provider))?;
        if self.sync_engine().is_none() {
            let name = if device_name.trim().is_empty() {
                super::transport::default_device_name()
            } else {
                device_name
            };
            let platform = if platform.trim().is_empty() {
                super::transport::default_platform()
            } else {
                platform
            };
            self.enable_sync("", name, platform)?;
        }
        let engine = self.engine_for_transports()?;
        let account = AccountConfig {
            provider: provider.key().to_owned(),
            client_id: pending.client_id.clone(),
            redirect_uri: pending.redirect_uri.clone(),
            endpoints: pending.endpoints.clone(),
            tokens,
            folder: String::new(),
            user: String::new(),
            password: String::new(),
        };
        let mut file = CloudFile::load_for_change(&engine.data_dir)?;
        file.upsert(account.clone());
        file.save(&engine.data_dir)?;
        engine
            .mesh
            .store
            .remove_prefix(&format!("cloud:{}:", provider.key()))?;
        start_link(&engine, &account);
        Ok(self.sync_status())
    }

    /// Starts syncing through a folder provider (iCloud): `folder` is the
    /// folder on this device, for iCloud `<ubiquity container>/Sync`. Turns
    /// sync on first (keys, no server) when it was off. Called again with
    /// the same provider (on each launch, as the container's path may
    /// change), it only takes the new path.
    pub fn enable_folder_sync(
        self: &Arc<Self>,
        provider: CloudProvider,
        folder: &str,
        device_name: &str,
        platform: &str,
    ) -> Result<SyncStatus> {
        if !provider.is_folder() {
            return Err(Error::InvalidArgument(format!(
                "{} is turned on by signing in",
                provider.label()
            )));
        }
        let folder = folder.trim();
        if folder.is_empty() {
            return Err(Error::InvalidArgument(format!(
                "the {} folder is not available",
                provider.label()
            )));
        }
        if self.sync_engine().is_none() {
            let name = if device_name.trim().is_empty() {
                super::transport::default_device_name()
            } else {
                device_name
            };
            let platform = if platform.trim().is_empty() {
                super::transport::default_platform()
            } else {
                platform
            };
            self.enable_sync("", name, platform)?;
        }
        let engine = self.engine_for_transports()?;
        let mut file = CloudFile::load_for_change(&engine.data_dir)?;
        let known = file
            .accounts
            .iter()
            .find(|a| a.provider == provider.key())
            .map(|a| a.folder.clone());
        let running = engine
            .mesh
            .clouds
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .iter()
            .any(|c| c.provider == provider);
        if known.as_deref() == Some(folder) && running {
            return Ok(self.sync_status());
        }
        let account = AccountConfig {
            provider: provider.key().to_owned(),
            client_id: String::new(),
            redirect_uri: String::new(),
            endpoints: Endpoints::default(),
            tokens: Tokens::default(),
            folder: folder.to_owned(),
            user: String::new(),
            password: String::new(),
        };
        file.upsert(account.clone());
        file.save(&engine.data_dir)?;
        if known.is_none() {
            engine
                .mesh
                .store
                .remove_prefix(&format!("cloud:{}:", provider.key()))?;
        }
        start_link(&engine, &account);
        Ok(self.sync_status())
    }

    /// Starts folder sync through a WebDAV server or Nextcloud (SYN-19):
    /// checks the sign-in (a Nextcloud address is turned into the files
    /// folder, as for backups), makes the `Inkstead Sync` folder and
    /// starts syncing through it. Turns sync on first (keys, no server)
    /// when it was off. Called again with a new app password ("Sign in
    /// again"), it keeps what was synced. Waits for the network: call it
    /// off the main thread.
    pub fn enable_webdav_sync(
        self: &Arc<Self>,
        url: &str,
        user: &str,
        password: &str,
        device_name: &str,
        platform: &str,
    ) -> Result<SyncStatus> {
        if user.trim().is_empty() {
            return Err(Error::InvalidArgument("the user name is empty".into()));
        }
        let base = runtime().block_on(async {
            let dav = crate::backup::webdav::resolve(url, user, password).await?;
            dav.mkcol(davbox::SYNC_FOLDER).await?;
            Ok::<_, Error>(dav.base().to_owned())
        })?;
        if self.sync_engine().is_none() {
            let name = if device_name.trim().is_empty() {
                super::transport::default_device_name()
            } else {
                device_name
            };
            let platform = if platform.trim().is_empty() {
                super::transport::default_platform()
            } else {
                platform
            };
            self.enable_sync("", name, platform)?;
        }
        let engine = self.engine_for_transports()?;
        let provider = CloudProvider::WebDav;
        let mut file = CloudFile::load_for_change(&engine.data_dir)?;
        let same = file
            .accounts
            .iter()
            .any(|a| a.provider == provider.key() && a.folder == base && a.user == user.trim());
        let account = AccountConfig {
            provider: provider.key().to_owned(),
            client_id: String::new(),
            redirect_uri: String::new(),
            endpoints: Endpoints::default(),
            tokens: Tokens::default(),
            folder: base,
            user: user.trim().to_owned(),
            password: password.to_owned(),
        };
        file.upsert(account.clone());
        file.save(&engine.data_dir)?;
        if !same {
            engine
                .mesh
                .store
                .remove_prefix(&format!("cloud:{}:", provider.key()))?;
        }
        start_link(&engine, &account);
        Ok(self.sync_status())
    }

    /// Whether folder sync over WebDAV stopped on a plain-http address
    /// outside the person's own network (#877): the apps show "Edit address"
    /// on this rather than on the status message.
    pub fn webdav_needs_https(&self) -> bool {
        self.sync_engine().is_some_and(|engine| {
            engine.mesh.clouds().iter().any(|link| {
                link.provider == CloudProvider::WebDav && link.insecure.load(Ordering::SeqCst)
            })
        })
    }

    /// The WebDAV address and user name this library syncs through, when
    /// folder sync over WebDAV is on.
    pub fn webdav_sync_account(&self) -> Option<(String, String)> {
        let engine = self.sync_engine()?;
        CloudFile::load(&engine.data_dir)
            .ok()?
            .accounts
            .into_iter()
            .find(|a| a.provider == CloudProvider::WebDav.key())
            .map(|a| (a.folder, a.user))
    }

    /// Stops syncing through a provider on this device. The files in the
    /// provider stay.
    pub fn disable_cloud_sync(&self, provider: CloudProvider) -> Result<()> {
        let Some(engine) = self.sync_engine() else {
            return Ok(());
        };
        {
            let mut clouds = engine.mesh.clouds.lock().unwrap_or_else(|e| e.into_inner());
            clouds.retain(|c| {
                if c.provider == provider {
                    Link::stop(c.as_ref());
                    false
                } else {
                    true
                }
            });
        }
        let mut file = CloudFile::load_for_change(&engine.data_dir)?;
        file.accounts.retain(|a| a.provider != provider.key());
        file.save(&engine.data_dir)?;
        engine
            .mesh
            .store
            .remove_prefix(&format!("cloud:{}:", provider.key()))?;
        engine.notify_status_change();
        Ok(())
    }
}

/// Starts signing in on a new device that will join a library through
/// the cloud (`start_join_from_cloud`).
pub fn cloud_auth_start_for_join(
    provider: CloudProvider,
    client_id: &str,
    redirect_uri: &str,
) -> Result<CloudAuthRequest> {
    oauth::start(provider, client_id, redirect_uri, None)
}

/// A new device that left join requests in a cloud folder and waits for
/// another device's user to add it.
pub(crate) struct CloudJoin {
    provider: CloudProvider,
    /// What goes to `cloud.json`; the tokens are taken from `account` at
    /// the end, as they may have been refreshed meanwhile.
    config: Box<AccountConfig>,
    account: Option<Arc<Account>>,
    mailbox: Mailbox,
    spaces: Vec<String>,
    me: String,
    pub confirm_code: String,
}

/// What a finished cloud join leaves for the new device: the keys and the
/// account to keep syncing through.
pub(crate) struct CloudJoined {
    pub shared: Shared,
    pub account: AccountConfig,
}

/// The new device's side, first half: exchanges the sign-in code, finds
/// the libraries in the folder and leaves a join request in each.
pub(crate) async fn start_join(
    provider: CloudProvider,
    client_id: &str,
    redirect_url: &str,
    device: &SignKey,
    boxes: &BoxKey,
    device_name: &str,
    platform: &str,
) -> Result<CloudJoin> {
    let (pending, code) = oauth::take(redirect_url)?;
    if pending.library.is_some() || pending.provider != provider {
        return Err(Error::InvalidArgument(
            "this sign-in was not started for joining".into(),
        ));
    }
    if pending.client_id != client_id.trim() {
        return Err(Error::InvalidArgument(
            "the client id does not match the sign-in".into(),
        ));
    }
    let fail = |f: Fail| f.into_error(provider);
    let tokens = oauth::exchange(&pending, &code).await.map_err(fail)?;
    let account = Arc::new(Account::new(
        provider,
        pending.endpoints.clone(),
        pending.client_id.clone(),
        tokens,
        Box::new(|_| {}),
    ));
    let mailbox = Mailbox::new(Arc::clone(&account));
    let config = AccountConfig {
        provider: provider.key().to_owned(),
        client_id: pending.client_id.clone(),
        redirect_uri: pending.redirect_uri.clone(),
        endpoints: pending.endpoints.clone(),
        tokens: Tokens::default(),
        folder: String::new(),
        user: String::new(),
        password: String::new(),
    };
    leave_requests(
        provider,
        config,
        Some(account),
        mailbox,
        device,
        boxes,
        device_name,
        platform,
    )
    .await
}

/// The new device's side, first half, for a folder provider (iCloud):
/// finds the libraries in `folder` and leaves a join request in each.
pub(crate) async fn start_folder_join(
    provider: CloudProvider,
    folder: &str,
    device: &SignKey,
    boxes: &BoxKey,
    device_name: &str,
    platform: &str,
) -> Result<CloudJoin> {
    if !provider.is_folder() || folder.trim().is_empty() {
        return Err(Error::InvalidArgument(format!(
            "the {} folder is not available",
            provider.label()
        )));
    }
    let config = AccountConfig {
        provider: provider.key().to_owned(),
        client_id: String::new(),
        redirect_uri: String::new(),
        endpoints: Endpoints::default(),
        tokens: Tokens::default(),
        folder: folder.trim().to_owned(),
        user: String::new(),
        password: String::new(),
    };
    let mailbox = Mailbox::folder(PathBuf::from(folder.trim()));
    leave_requests(
        provider,
        config,
        None,
        mailbox,
        device,
        boxes,
        device_name,
        platform,
    )
    .await
}

/// The new device's side, first half, for WebDAV: finds the libraries in
/// the server's `Inkstead Sync` folder and leaves a join request in each.
pub(crate) async fn start_webdav_join(
    url: &str,
    user: &str,
    password: &str,
    device: &SignKey,
    boxes: &BoxKey,
    device_name: &str,
    platform: &str,
) -> Result<CloudJoin> {
    let provider = CloudProvider::WebDav;
    let dav = crate::backup::webdav::resolve(url, user, password).await?;
    let config = AccountConfig {
        provider: provider.key().to_owned(),
        client_id: String::new(),
        redirect_uri: String::new(),
        endpoints: Endpoints::default(),
        tokens: Tokens::default(),
        folder: dav.base().to_owned(),
        user: user.trim().to_owned(),
        password: password.to_owned(),
    };
    leave_requests(
        provider,
        config,
        None,
        Mailbox::webdav(dav),
        device,
        boxes,
        device_name,
        platform,
    )
    .await
}

#[allow(clippy::too_many_arguments)]
async fn leave_requests(
    provider: CloudProvider,
    config: AccountConfig,
    account: Option<Arc<Account>>,
    mailbox: Mailbox,
    device: &SignKey,
    boxes: &BoxKey,
    device_name: &str,
    platform: &str,
) -> Result<CloudJoin> {
    let fail = |f: Fail| f.into_error(provider);
    let paths = mailbox.list_all().await.map_err(fail)?;
    let spaces: Vec<String> = paths
        .iter()
        .filter_map(|p| p.strip_suffix("/keys.bin"))
        .filter(|s| !s.contains('/'))
        .map(str::to_owned)
        .collect();
    if spaces.is_empty() {
        return Err(Error::Sync(format!(
            "No Inkstead library was found in this {}. Set up sync on your other device first.",
            provider.label()
        )));
    }
    // The name goes sealed to every device in every library found.
    let meta = json!({ "name": device_name.trim(), "platform": platform }).to_string();
    let mut sealed = Vec::new();
    for space in &spaces {
        let roster = mailbox
            .get(&format!("{space}/keys.bin"))
            .await
            .map_err(fail)?
            .and_then(|b| Roster::from_bytes(&b))
            .unwrap_or_default();
        for e in &roster.entries {
            let Some(bytes) = b64_decode(&e.entry) else {
                continue;
            };
            if let Ok(entry) = pb::DeviceListEntry::decode(bytes.as_slice())
                && entry.box_pk.len() == 32
            {
                sealed.push(json!({
                    "to": b64_encode(&entry.box_pk),
                    "data": b64_encode(&seal(meta.as_bytes(), &entry.box_pk)?),
                }));
            }
        }
    }
    let request = json!({
        "v": 1,
        "device": b64_encode(&device.public),
        "box": b64_encode(&boxes.public),
        "at_ms": now_ms(),
        "sealed": sealed,
    })
    .to_string()
    .into_bytes();
    let me = hex(&device.public);
    for space in &spaces {
        mailbox
            .put(&format!("{space}/pair/{me}.req"), request.clone())
            .await
            .map_err(fail)?;
    }
    Ok(CloudJoin {
        provider,
        config: Box::new(config),
        account,
        mailbox,
        spaces,
        me,
        confirm_code: cloud_code(&request),
    })
}

impl CloudJoin {
    async fn clean_up(&self) {
        for space in &self.spaces {
            let _ = self
                .mailbox
                .delete(&format!("{space}/pair/{}.req", self.me))
                .await;
            let _ = self
                .mailbox
                .delete(&format!("{space}/pair/{}.acc", self.me))
                .await;
        }
    }

    /// The second half: waits for an answer file and opens it.
    pub(crate) async fn finish(self, boxes: &BoxKey) -> Result<CloudJoined> {
        let fail = |f: Fail| f.into_error(self.provider);
        let deadline = std::time::Instant::now() + super::pairing::OFFER_TIME;
        let mut answer = None;
        'wait: while std::time::Instant::now() < deadline {
            for space in &self.spaces {
                match self
                    .mailbox
                    .get(&format!("{space}/pair/{}.acc", self.me))
                    .await
                {
                    Ok(Some(bytes)) => {
                        answer = Some(bytes);
                        break 'wait;
                    }
                    Ok(None) => {}
                    Err(f) => {
                        self.clean_up().await;
                        return Err(fail(f));
                    }
                }
            }
            tokio::time::sleep(Duration::from_secs(2)).await;
        }
        self.clean_up().await;
        let Some(bytes) = answer else {
            return Err(Error::Sync(
                "No device added this one in time. Open Add device on your other device and try again."
                    .into(),
            ));
        };
        let opened = boxes
            .open(&bytes)
            .map_err(|_| Error::Sync("The other device did not add this one.".into()))?;
        let v: Value = serde_json::from_slice(&opened)
            .map_err(|_| Error::Sync("the other device sent an unreadable answer".into()))?;
        let mut shared: Shared = serde_json::from_value(v["shared"].clone())
            .map_err(|_| Error::Sync("the other device sent unreadable keys".into()))?;
        if Some(shared.person_id()) != v["person"].as_str().and_then(b64_decode) {
            return Err(Error::Sync("the other device sent mismatching keys".into()));
        }
        for (epoch, key) in v["keys"].as_object().into_iter().flatten() {
            let (Ok(epoch), Some(key)) = (
                epoch.parse::<u32>(),
                key.as_str()
                    .and_then(b64_decode)
                    .and_then(|k| <[u8; 32]>::try_from(k.as_slice()).ok()),
            ) else {
                continue;
            };
            shared.set_key(epoch, &key);
        }
        if shared.keys.is_empty() {
            return Err(Error::Sync("the other device sent no library key".into()));
        }
        let mut account = (*self.config).clone();
        if let Some(a) = &self.account {
            account.tokens = a.tokens();
        }
        Ok(CloudJoined { shared, account })
    }
}

/// Writes `cloud.json` for a device that joined through a cloud folder.
pub(crate) fn save_joined_account(data_dir: &Path, account: AccountConfig) -> Result<()> {
    let mut file = CloudFile::default();
    file.upsert(account);
    file.save(data_dir)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn batches_round_trip() {
        let env = pb::Envelope {
            client_msg_id: 3,
            ..Default::default()
        };
        let file = encode_batch(&[env.encode_to_vec(), env.encode_to_vec()]);
        assert!(file.starts_with(b"IKL1"));
        assert_eq!(decode_batch(&file).len(), 2);
        assert!(decode_batch(b"nope").is_empty());
    }

    fn account(provider: &str) -> AccountConfig {
        AccountConfig {
            provider: provider.to_owned(),
            client_id: String::new(),
            redirect_uri: String::new(),
            endpoints: Endpoints::default(),
            tokens: Tokens::default(),
            folder: "/Inkstead".into(),
            user: String::new(),
            password: "app-password".into(),
        }
    }

    /// The keystore's copy of the accounts, read directly.
    fn item(store: &crate::secrets::MemoryStore) -> Option<Vec<u8>> {
        store.items.lock().unwrap().get("cloud/lib-1").cloned()
    }

    #[test]
    fn accounts_the_keystore_cannot_give_are_never_saved_over() {
        use std::sync::atomic::Ordering;

        let tmp = tempfile::tempdir().unwrap();
        let dir = tmp.path().join("libraries").join("lib-1");
        let store = crate::secrets::MemoryStore::default();
        let mut file = CloudFile::default();
        file.upsert(account("gdrive"));
        file.upsert(account("webdav"));
        file.save_with(&dir, Some(&store)).unwrap();
        let kept = item(&store).expect("the accounts are in the keystore");
        assert_eq!(
            CloudFile::load_with(&dir, Some(&store))
                .unwrap()
                .accounts
                .len(),
            2
        );

        // What connecting a third account does: load for a change, add, save.
        let connect = || -> Result<()> {
            let mut file = CloudFile::for_change(CloudFile::load_with(&dir, Some(&store)))?;
            file.upsert(account("dropbox"));
            file.save_with(&dir, Some(&store))
        };

        // Locked (before the first unlock): refused, the accounts stay.
        store.locked.store(true, Ordering::SeqCst);
        assert!(matches!(connect(), Err(Error::SecretsUnavailable)));
        store.locked.store(false, Ordering::SeqCst);
        assert_eq!(
            item(&store).as_ref(),
            Some(&kept),
            "the other accounts were wiped"
        );

        // Reset: the accounts are gone already, and signing in again works.
        store.forget.store(true, Ordering::SeqCst);
        assert!(matches!(
            CloudFile::load_with(&dir, Some(&store)),
            Err(Error::SecretsMissing)
        ));
        connect().unwrap();
        store.forget.store(false, Ordering::SeqCst);
        let accounts = CloudFile::load_with(&dir, Some(&store)).unwrap().accounts;
        assert_eq!(accounts.len(), 1);
        assert_eq!(accounts[0].provider, "dropbox");
    }
}
