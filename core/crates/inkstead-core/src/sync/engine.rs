// SPDX-License-Identifier: GPL-3.0-or-later

//! The sync engine of one library (SYN-04, SYN-05, SYN-12): one WebSocket
//! to the server, the outbox of local updates, and updates from other
//! devices. It runs on the core's own tokio runtime; app calls only flip
//! flags and wake it.
//!
//! Connection: `Hello`, `Challenge`, `Auth`, `Welcome`, then `Subscribe`
//! from the stored `last_seq`, then every unacknowledged outbox entry again
//! with its `client_msg_id`. A lost connection is retried with a backoff
//! from 0.5 s to 30 s with jitter, at once when the app reports the network
//! is back.

use std::collections::{HashMap, HashSet};
use std::path::PathBuf;
use std::sync::atomic::{AtomicBool, AtomicU8, Ordering};
use std::sync::{Arc, Mutex, RwLock, Weak};
use std::time::{Duration, Instant};

use futures_util::{SinkExt as _, StreamExt as _};
use inkstead_sync_proto::Message as _;
use inkstead_sync_proto::signing::{envelope_aad, envelope_signing_bytes};
use inkstead_sync_proto::v1::{
    self as pb, ClientMsg, ErrorCode, Kind, ServerMsg, client_msg, server_msg,
};
use tokio::sync::{Notify, watch};
use tokio_tungstenite::tungstenite::Message as WsMessage;
use yrs::updates::decoder::Decode;
use yrs::updates::encoder::Encode;

use super::config::SyncConfig;
use super::crypto::{
    decrypt, doc_tag, encrypt, encrypt_detached_nonce, library_subkey, pack_payload,
    person_meta_key, subkey, verify,
};
use super::http::{Api, DeviceList};
use super::trace;
use super::{DeviceInfo, SyncState, SyncStatus};
use crate::cache::Cache;
use crate::error::{Error, Result};
use crate::library::{ChangeKind, Library};
use crate::util::{b64_encode, now_ms};

/// Key of the newest seq applied, in the cache.
pub(crate) const LAST_SEQ_KEY: &str = "sync_last_seq";
const MSG_COUNTER_KEY: &str = "sync_msg_counter";
pub(crate) const DEVICES_KEY: &str = "sync_devices";
const PING_EVERY: Duration = Duration::from_secs(25);
const PRESENCE: &[u8] = b"presence";
/// Ephemeral plaintexts are padded to this size.
const AW_PAD: usize = 32;
/// Reconnecting: the first try comes quickly, then the wait doubles up to
/// `RETRY_FAST_MAX` while the outage is young (a server restart), and up
/// to `RETRY_MAX` after that.
const RETRY_FIRST: Duration = Duration::from_millis(250);
const RETRY_FAST_MAX: Duration = Duration::from_secs(2);
const RETRY_FAST_FOR: Duration = Duration::from_secs(60);
const RETRY_MAX: Duration = Duration::from_secs(30);
const HANDSHAKE_TIMEOUT: Duration = Duration::from_secs(15);
/// Changes were sent and nothing at all came back for this long: the
/// connection is taken for dead (a network that dropped it without a word)
/// and opened again, so changes do not wait for the operating system to
/// notice.
const ANSWER_WAIT: Duration = Duration::from_secs(15);
/// Nothing at all from the server for this long (it answers every ping):
/// the connection is dead.
const SILENCE: Duration = Duration::from_secs(60);
static LATE_JOIN: std::sync::Barrier = std::sync::Barrier::new(2);

/// Messages sent and not yet acknowledged, at most.
const WINDOW: usize = 512;
/// Bytes of envelopes in one `PushBundle`, at most.
const BUNDLE_BYTES: usize = 1 << 20;

const BLOB_IDLE: u8 = 0;
const BLOB_RUNNING: u8 = 1;
const BLOB_PENDING: u8 = 2;

type Ws =
    tokio_tungstenite::WebSocketStream<tokio_tungstenite::MaybeTlsStream<tokio::net::TcpStream>>;

#[derive(Debug)]
enum End {
    /// Closed on purpose (pause, offline, stop).
    Closed,
    Revoked,
    Failed(String),
}

impl From<Error> for End {
    fn from(e: Error) -> Self {
        End::Failed(match e {
            Error::Sync(m) => m,
            other => other.to_string(),
        })
    }
}

struct StatusInner {
    state: SyncState,
    message: Option<String>,
    last_synced_ms: i64,
}

#[cfg(test)]
struct BeforeBlobIdle {
    reached: tokio::sync::oneshot::Sender<()>,
    resume: tokio::sync::oneshot::Receiver<()>,
}

/// Releases the worker if its task exits before the clean idle transition.
struct BlobWorkerGuard {
    engine: Arc<Engine>,
    active: bool,
}

impl Drop for BlobWorkerGuard {
    fn drop(&mut self) {
        if self.active {
            self.engine.blob_worker.store(BLOB_IDLE, Ordering::SeqCst);
        }
    }
}

pub(crate) struct Engine {
    lib: Weak<Library>,
    pub(crate) data_dir: PathBuf,
    pub(crate) cfg: RwLock<SyncConfig>,
    /// Saves of `cfg` one at a time and in order, without holding `cfg` while the keystore is called.
    save_lock: Mutex<()>,
    pub(crate) api: Api,
    pub(crate) cache: Arc<Cache>,
    wake: Arc<Notify>,
    control: Notify,
    online: AtomicBool,
    paused: AtomicBool,
    stopped: AtomicBool,
    status: Mutex<StatusInner>,
    devices: Mutex<Option<DeviceList>>,
    live: watch::Sender<bool>,
    /// Worker ownership and pending work change together.
    blob_worker: AtomicU8,
    /// A `write_tree` is on its way (see [`Engine::write_tree_soon`]).
    tree_pending: AtomicBool,
    #[cfg(test)]
    before_blob_idle: Mutex<Option<BeforeBlobIdle>>,
    #[cfg(test)]
    after_blob_engine_lookup: Mutex<Option<Box<dyn FnOnce() + Send>>>,
    #[cfg(test)]
    panic_on_blob_pass: AtomicBool,
    /// A new device waiting for this device's user (SYN-06).
    pub(crate) pairing: super::asking::Asking,
    /// What every transport shares: sealed envelopes, the roster, the LAN
    /// and cloud links.
    pub(crate) mesh: super::mesh::Mesh,
    /// The library's outbox signal; the sealer waits on it.
    outbox: Arc<Notify>,
    /// Other people in the library: members, invites, presence.
    pub(crate) collab: super::collab::Collab,
}

impl Engine {
    pub(crate) fn start(
        lib: &Arc<Library>,
        data_dir: PathBuf,
        cfg: SyncConfig,
    ) -> Result<Arc<Engine>> {
        let engine = Arc::new(Self::new(lib, data_dir, cfg)?);
        let run = Arc::clone(&engine);
        super::runtime().spawn(async move { run.run().await });
        super::mesh::start(&engine);
        // Without a server it keeps the presence of LAN peers fresh.
        super::collab::start(&engine);
        Ok(engine)
    }

    fn new(lib: &Arc<Library>, data_dir: PathBuf, cfg: SyncConfig) -> Result<Self> {
        let api = if cfg.shared.server_url.is_empty() {
            // No server: the address is never used.
            Api::new("http://127.0.0.1")?
        } else {
            Api::new(&cfg.shared.server_url)?
        };
        let mesh = super::mesh::Mesh::open(&data_dir)?;
        let (live, _) = watch::channel(false);
        let devices = lib
            .cache
            .get(DEVICES_KEY)
            .and_then(|b| decode_device_cache(&b));
        Ok(Self {
            lib: Arc::downgrade(lib),
            data_dir,
            cfg: RwLock::new(cfg),
            save_lock: Mutex::new(()),
            api,
            cache: Arc::clone(&lib.cache),
            wake: Arc::new(Notify::new()),
            control: Notify::new(),
            online: AtomicBool::new(true),
            paused: AtomicBool::new(false),
            stopped: AtomicBool::new(false),
            status: Mutex::new(StatusInner {
                state: SyncState::Connecting,
                message: None,
                last_synced_ms: lib.cache.get_i64("sync_last_synced").unwrap_or(0),
            }),
            devices: Mutex::new(devices),
            live,
            blob_worker: AtomicU8::new(BLOB_IDLE),
            tree_pending: AtomicBool::new(false),
            #[cfg(test)]
            before_blob_idle: Mutex::new(None),
            #[cfg(test)]
            after_blob_engine_lookup: Mutex::new(None),
            #[cfg(test)]
            panic_on_blob_pass: AtomicBool::new(false),
            pairing: super::asking::Asking::default(),
            mesh,
            outbox: Arc::clone(&lib.hub.outbox_wake),
            collab: super::collab::Collab::new(&lib.cache),
        })
    }

    fn lib(&self) -> Option<Arc<Library>> {
        self.lib.upgrade()
    }

    pub(crate) fn lib_arc(&self) -> Option<Arc<Library>> {
        self.lib.upgrade()
    }

    pub(crate) fn set_state_message(&self, state: SyncState, message: Option<String>) {
        self.set_state(state, message);
    }

    pub(crate) fn notify_status_change(&self) {
        self.notify_status();
    }

    pub(crate) fn config(&self) -> SyncConfig {
        self.cfg.read().unwrap_or_else(|e| e.into_inner()).clone()
    }

    /// Changes the config and saves it. The save (which calls the app's keystore) runs on a copy, after `cfg` is
    /// released, so readers never wait on the keystore; `save_lock` keeps two saves from landing out of order.
    pub(crate) fn update_config(&self, f: impl FnOnce(&mut SyncConfig)) -> Result<()> {
        let _saving = self.save_lock.lock().unwrap_or_else(|e| e.into_inner());
        let snapshot = {
            let mut cfg = self.cfg.write().unwrap_or_else(|e| e.into_inner());
            f(&mut cfg);
            cfg.clone()
        };
        snapshot.save(&self.data_dir)
    }

    // Control from the app.

    pub(crate) fn is_stopped(&self) -> bool {
        self.stopped.load(Ordering::SeqCst)
    }

    pub(crate) fn stop(&self) {
        self.mesh.stop();
        self.stopped.store(true, Ordering::SeqCst);
        self.control.notify_waiters();
        self.control.notify_one();
        self.collab.poke.notify_one();
    }

    pub(crate) fn set_online(&self, online: bool) {
        self.online.store(online, Ordering::SeqCst);
        self.mesh.online.store(online, Ordering::SeqCst);
        self.mesh.wake_links();
        self.control.notify_waiters();
        self.control.notify_one();
    }

    pub(crate) fn set_paused(&self, paused: bool) {
        self.paused.store(paused, Ordering::SeqCst);
        self.control.notify_waiters();
        self.control.notify_one();
    }

    pub(crate) fn sync_now(&self) {
        self.control.notify_waiters();
        self.control.notify_one();
        self.wake.notify_one();
        self.outbox.notify_one();
        self.mesh.wake_links();
    }

    /// Waits until the first catch-up after starting is done.
    pub(crate) async fn wait_live(&self, timeout: Duration) -> bool {
        let start = std::time::Instant::now();
        if timeout == Duration::from_secs(60) && std::env::var_os("FORCE_LATE").is_some() {
            LATE_JOIN.wait();
        }
        let mut rx = self.live.subscribe();
        eprintln!("SUB {} {}ms initial={}",self.config().device_name,timeout.as_millis(), *rx.borrow());
        let result = tokio::time::timeout(timeout, rx.wait_for(|v| *v))
            .await
            .is_ok_and(|r| r.is_ok());
        eprintln!("WAIT {} {}ms result={result}",self.config().device_name,start.elapsed().as_millis());
        result
    }

    // Status.

    pub(crate) fn status(&self) -> SyncStatus {
        let inner = self.status.lock().unwrap_or_else(|e| e.into_inner());
        let mut state = inner.state;
        let mut message = inner.message.clone();
        let mut transports = self.mesh.active();
        if self.has_server() && inner.state == SyncState::Online {
            transports.insert(0, super::transport::Transport::Server);
        }
        let device_count = if self.has_server() {
            self.devices
                .lock()
                .unwrap_or_else(|e| e.into_inner())
                .as_ref()
                .map_or(1, |d| d.active().count().max(1)) as u32
        } else {
            self.mesh.active_members(self).len().max(1) as u32
        };
        let pending = if self.has_server() {
            self.cache.outbox_len()
        } else {
            self.cache.outbox_len() + self.mesh.pending(self)
        };
        if !self.has_server() && state != SyncState::Error {
            // Without a server the chip follows the other transports.
            let cloud = self.mesh.cloud_state();
            state = if !transports.is_empty() {
                SyncState::Online
            } else if let Some((s, m)) = cloud {
                if message.is_none() {
                    message = m;
                }
                s
            } else {
                SyncState::Offline
            };
        }
        if self.has_server()
            && matches!(state, SyncState::Offline | SyncState::Connecting)
            && !transports.is_empty()
        {
            // The server is out of reach but another transport carries
            // the changes.
            state = SyncState::Online;
        }
        SyncStatus {
            state,
            server: self.has_server().then(|| self.api.base.clone()),
            pending,
            last_synced_ms: inner.last_synced_ms,
            device_count,
            message,
            transports,
            lan_peers: self.mesh.lan_peer_count(),
            last_change_device: super::authors::last_change(self).map(|(d, _)| d),
            last_change_ms: super::authors::last_change(self).map_or(0, |(_, t)| t),
        }
    }

    fn set_state(&self, state: SyncState, message: Option<String>) {
        let notice_msg = message.clone();
        let changed = {
            let mut inner = self.status.lock().unwrap_or_else(|e| e.into_inner());
            let changed = inner.state != state || inner.message != message;
            inner.state = state;
            inner.message = message;
            changed
        };
        if changed {
            if let Some(msg) = notice_msg.as_deref().filter(|m| !m.trim().is_empty()) {
                let (level, code) = super::notices::classify_status(state, msg);
                let _ = super::notices::record_deduped(&self.cache, level, code, msg, None);
            }
            self.notify_status();
        }
    }

    fn synced(&self) {
        let now = now_ms();
        self.status
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .last_synced_ms = now;
        let _ = self.cache.set_i64("sync_last_synced", now);
        self.notify_status();
    }

    fn notify_status(&self) {
        if let Some(lib) = self.lib() {
            lib.notify(ChangeKind::Status, None);
        }
    }

    // Devices.

    /// The person's devices as last read from the server.
    pub(crate) fn devices(&self) -> Vec<DeviceInfo> {
        let cfg = self.config();
        let me = cfg.device().public;
        let meta_key = person_meta_key(&cfg.shared.identity_seed());
        let list = self
            .devices
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .clone();
        let Some(list) = list else {
            return vec![DeviceInfo {
                id: b64_encode(&me),
                name: cfg.device_name.clone(),
                platform: cfg.platform.clone(),
                last_seen_ms: now_ms(),
                this_device: true,
                fingerprint: super::crypto::device_fingerprint(&me),
                joined_ms: cfg.created_ms,
            }];
        };
        // Contact over the LAN or a cloud folder counts as well as the
        // server's last-seen time.
        let connected = self.mesh.lan_connected();
        list.active()
            .map(|d| {
                let (name, platform) = open_meta(&meta_key, &d.sealed_meta);
                let this_device = d.device_pk == me;
                DeviceInfo {
                    id: b64_encode(&d.device_pk),
                    name,
                    platform,
                    last_seen_ms: if this_device {
                        now_ms()
                    } else {
                        d.last_seen_ms
                            .max(self.mesh.seen_ms(&d.device_pk, &connected))
                    },
                    this_device,
                    fingerprint: super::crypto::device_fingerprint(&d.device_pk),
                    joined_ms: if d.added_ms > 0 {
                        d.added_ms
                    } else if this_device {
                        cfg.created_ms
                    } else {
                        0
                    },
                }
            })
            .collect()
    }

    /// Full details for one active device, including its fingerprint, join
    /// time, transports, pending count and online status (SYN-07).
    pub(crate) fn device_details(&self, id: &str) -> Option<super::DeviceDetails> {
        let devices = if self.has_server() {
            self.devices()
        } else {
            self.mesh.devices(self)
        };
        let info = devices.into_iter().find(|d| d.id == id)?;
        let status = self.status();
        let lan_connected = self.mesh.lan_connected();
        let pk = crate::util::b64_decode(&info.id).unwrap_or_default();
        let transports = if info.this_device {
            self.mesh.configured(self)
        } else {
            let mut via = Vec::new();
            if self.has_server() {
                via.push(super::transport::Transport::Server);
            }
            if lan_connected.contains(&pk) || (!self.has_server() && super::mesh::lan_enabled(self))
            {
                via.push(super::transport::Transport::Lan);
            }
            for cloud in self.mesh.clouds() {
                let t = cloud.provider.transport();
                if !via.contains(&t) {
                    via.push(t);
                }
            }
            via
        };
        let pending = if info.this_device { status.pending } else { 0 };
        let online = if info.this_device {
            status.state == SyncState::Online
        } else {
            lan_connected.contains(&pk)
                || (info.last_seen_ms > 0
                    && now_ms().saturating_sub(info.last_seen_ms) <= 5 * 60_000)
        };
        Some(super::DeviceDetails {
            id: info.id,
            name: info.name,
            platform: info.platform,
            last_seen_ms: info.last_seen_ms,
            this_device: info.this_device,
            fingerprint: info.fingerprint,
            joined_ms: info.joined_ms,
            transports,
            pending,
            online,
        })
    }

    /// The server's last-seen times are as old as the list; a live message
    /// is newer news.
    fn saw_device(&self, device_pk: &[u8]) {
        let mut list = self.devices.lock().unwrap_or_else(|e| e.into_inner());
        if let Some(device) = list
            .as_mut()
            .and_then(|l| l.devices.iter_mut().find(|d| d.device_pk == device_pk))
        {
            device.last_seen_ms = now_ms();
        }
    }

    pub(crate) fn device_list(&self) -> Option<DeviceList> {
        self.devices
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .clone()
    }

    pub(crate) async fn refresh_devices(&self) -> Result<DeviceList> {
        let cfg = self.config();
        let token = self.api.device_token(&cfg.device()).await?;
        let list = self
            .api
            .device_list(&token, &cfg.shared.person_id())
            .await?;
        let _ = self.cache.set(DEVICES_KEY, &encode_device_cache(&list));
        *self.devices.lock().unwrap_or_else(|e| e.into_inner()) = Some(list.clone());
        self.notify_status();
        Ok(list)
    }

    /// Fetches the keyboxes of this device and keeps every key it can open.
    pub(crate) async fn refresh_keys(&self) -> Result<()> {
        let cfg = self.config();
        let token = self.api.device_token(&cfg.device()).await?;
        let boxes = self
            .api
            .keyboxes(&token, &cfg.shared.space_id, &cfg.device().public)
            .await?;
        let opener = cfg.boxes();
        let mut found = Vec::new();
        for (epoch, sealed) in boxes {
            if cfg.shared.key(epoch).is_some() {
                continue;
            }
            if let Ok(key) = opener.open(&sealed)
                && let Ok(key) = <[u8; 32]>::try_from(key.as_slice())
            {
                found.push((epoch, key));
            }
        }
        if !found.is_empty() {
            self.update_config(|c| {
                for (epoch, key) in &found {
                    c.shared.set_key(*epoch, key);
                }
            })?;
        }
        Ok(())
    }

    // The loop.

    async fn run(self: Arc<Self>) {
        if !self.has_server() {
            // LAN and cloud folders only: the mesh does the work.
            return;
        }
        let mut backoff = RETRY_FIRST;
        let mut outage: Option<Instant> = None;
        loop {
            if self.stopped.load(Ordering::SeqCst) || self.lib().is_none() {
                break;
            }
            if self.paused.load(Ordering::SeqCst) || !self.online.load(Ordering::SeqCst) {
                self.set_state(SyncState::Offline, None);
                self.control.notified().await;
                continue;
            }
            if !self.config().registered {
                self.set_state(SyncState::Connecting, None);
                if let Err(e) = super::register(&self).await {
                    let message = match e {
                        Error::Sync(m) => m,
                        other => other.to_string(),
                    };
                    let state = if message.starts_with("cannot reach") {
                        SyncState::Offline
                    } else {
                        SyncState::Error
                    };
                    self.set_state(state, Some(message));
                    let since = *outage.get_or_insert_with(Instant::now);
                    self.wait_retry(backoff).await;
                    backoff = next_backoff(backoff, since);
                    continue;
                }
            }
            self.set_state(SyncState::Connecting, self.status_message());
            let mut reached_live = false;
            let started = Instant::now();
            let end = self.session(&mut reached_live).await;
            self.collab.server_live.store(false, Ordering::SeqCst);
            // The LAN takes over sending the presence.
            self.collab.lan_wake.notify_one();
            // Without a connection nobody is seen any more, except the
            // devices still connected over the LAN.
            let lan = self.mesh.lan_connected();
            if self
                .collab
                .remote
                .lock()
                .unwrap_or_else(|e| e.into_inner())
                .clear_except(&lan)
                && let Some(lib) = self.lib()
            {
                lib.notify(ChangeKind::Presence, None);
            }
            trace::event(
                "server_closed",
                format_args!(
                    "after_ms={} live={reached_live} end={end:?}",
                    started.elapsed().as_millis()
                ),
            );
            match end {
                End::Closed => {}
                End::Revoked => {
                    self.set_state(
                        SyncState::Error,
                        Some("This device was removed from sync on another device.".into()),
                    );
                    self.stopped.store(true, Ordering::SeqCst);
                    break;
                }
                End::Failed(message) => {
                    self.set_state(SyncState::Offline, Some(message));
                }
            }
            if self.stopped.load(Ordering::SeqCst) {
                break;
            }
            if reached_live {
                backoff = RETRY_FIRST;
                outage = None;
            }
            let since = *outage.get_or_insert_with(Instant::now);
            trace::event(
                "server_retry",
                format_args!(
                    "in_ms={} outage_ms={}",
                    backoff.as_millis(),
                    since.elapsed().as_millis()
                ),
            );
            self.wait_retry(backoff).await;
            backoff = next_backoff(backoff, since);
        }
    }

    /// "Still here": the plain presence of M2b while nothing is open, the
    /// full presence (SYN-26) otherwise.
    async fn send_presence(&self, ws: &mut Ws) -> std::result::Result<(), End> {
        let plain = match super::collab::next_presence(self) {
            Some(plain) => plain,
            None => {
                let mut plain = PRESENCE.to_vec();
                plain.resize(AW_PAD, 0);
                plain
            }
        };
        self.send_awareness(ws, &plain).await
    }

    /// The next presence message, if the app reported a change.
    async fn send_presence_change(&self, ws: &mut Ws) -> std::result::Result<(), End> {
        match super::collab::next_presence(self) {
            Some(plain) => self.send_awareness(ws, &plain).await,
            None => Ok(()),
        }
    }

    /// Awareness data: the key epoch (4 bytes, little-endian), then the
    /// padded plaintext sealed with the epoch's `aw` key and the space id as
    /// associated data.
    async fn send_awareness(&self, ws: &mut Ws, plain: &[u8]) -> std::result::Result<(), End> {
        let cfg = self.config();
        let epoch = cfg.shared.current_epoch();
        let Some(key) = cfg.shared.key(epoch) else {
            return Ok(());
        };
        let sealed = encrypt(
            &library_subkey(&key, subkey::AW),
            plain,
            &cfg.shared.space_id,
        )?;
        let mut data = epoch.to_le_bytes().to_vec();
        data.extend_from_slice(&sealed);
        let aw = pb::Awareness {
            space_id: cfg.shared.space_id.clone(),
            sender_device: Vec::new(),
            data,
        };
        send(ws, client_msg::M::Aw(aw)).await
    }

    /// The plaintext of an awareness message sealed with a library key.
    fn open_awareness(&self, data: &[u8]) -> Option<Vec<u8>> {
        let cfg = self.config();
        let (epoch, sealed) = data.split_first_chunk::<4>()?;
        let key = cfg.shared.key(u32::from_le_bytes(*epoch))?;
        decrypt(
            &library_subkey(&key, subkey::AW),
            sealed,
            &cfg.shared.space_id,
        )
        .ok()
    }

    /// Waits `backoff` plus up to a quarter more, or until the app asks
    /// (back online, back in the foreground, Sync now).
    async fn wait_retry(&self, backoff: Duration) {
        let jitter = backoff.mul_f64(f64::from(super::crypto::random::<1>()[0]) / 1020.0);
        tokio::select! {
            _ = tokio::time::sleep(backoff + jitter) => {}
            _ = self.control.notified() => {}
        }
    }

    fn status_message(&self) -> Option<String> {
        self.status
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .message
            .clone()
    }

    async fn session(&self, reached_live: &mut bool) -> End {
        let url = self.api.ws_url("/v1/sync");
        // Small frames go out at once (no Nagle delay behind an
        // unacknowledged one).
        let connect = tokio::time::timeout(
            HANDSHAKE_TIMEOUT,
            tokio_tungstenite::connect_async_with_config(url, None, true),
        );
        let mut ws = match connect.await {
            Ok(Ok((ws, _))) => ws,
            Ok(Err(e)) => {
                return End::Failed(format!(
                    "Can't reach the sync server ({}).",
                    short(&e.to_string())
                ));
            }
            Err(_) => return End::Failed("The sync server did not answer in time.".into()),
        };
        match self.handshake(&mut ws).await {
            Ok(()) => {}
            Err(end) => return end,
        }
        let cfg = self.config();
        let since = self.cache.get_i64(LAST_SEQ_KEY).unwrap_or(0).max(0) as u64;
        if let Err(e) = send(
            &mut ws,
            client_msg::M::Sub(pb::Subscribe {
                space_id: cfg.shared.space_id.clone(),
                since_seq: since,
            }),
        )
        .await
        {
            return e;
        }
        let mut session = Session::default();
        let mut ping = tokio::time::interval(PING_EVERY);
        ping.tick().await;
        let mut presence = tokio::time::interval(super::presence::REPEAT);
        presence.tick().await;
        let mut presence_due: Option<std::pin::Pin<Box<tokio::time::Sleep>>> = None;
        let mut retry: Option<std::pin::Pin<Box<tokio::time::Sleep>>> = None;
        let mut watchdog = tokio::time::interval(Duration::from_secs(2));
        watchdog.set_missed_tick_behavior(tokio::time::MissedTickBehavior::Delay);
        let mut last_heard = Instant::now();
        trace::event("server_connected", format_args!("since_seq={since}"));
        if let Err(e) = self.flush(&mut ws, &mut session).await {
            return e;
        }
        loop {
            if self.stopped.load(Ordering::SeqCst)
                || self.paused.load(Ordering::SeqCst)
                || !self.online.load(Ordering::SeqCst)
            {
                let _ = ws.close(None).await;
                return End::Closed;
            }
            let retry_fut = async {
                match retry.as_mut() {
                    Some(sleep) => sleep.await,
                    None => std::future::pending().await,
                }
            };
            let presence_fut = async {
                match presence_due.as_mut() {
                    Some(sleep) => sleep.await,
                    None => std::future::pending().await,
                }
            };
            tokio::select! {
                frame = ws.next() => {
                    let msg = match frame {
                        Some(Ok(WsMessage::Binary(bytes))) => match ServerMsg::decode(bytes.as_ref()) {
                            Ok(m) => m,
                            Err(_) => return End::Failed("The sync server sent something unreadable.".into()),
                        },
                        Some(Ok(WsMessage::Close(frame))) => {
                            let code = frame.as_ref().map(|f| u16::from(f.code)).unwrap_or(1000);
                            if code == 4003 {
                                return End::Revoked;
                            }
                            return End::Failed(close_message(code));
                        }
                        Some(Ok(_)) => {
                            last_heard = Instant::now();
                            continue;
                        }
                        Some(Err(e)) => return End::Failed(format!("The connection to the sync server broke ({}).", short(&e.to_string()))),
                        None => return End::Failed("The sync server closed the connection.".into()),
                    };
                    let result = self.handle(&mut ws, &mut session, msg, reached_live).await;
                    // Time spent handling (applying a large batch) is not
                    // silence.
                    last_heard = Instant::now();
                    match result {
                        Ok(Some(delay)) => retry = Some(Box::pin(tokio::time::sleep(delay))),
                        Ok(None) => {}
                        Err(end) => return end,
                    }
                }
                _ = watchdog.tick() => {
                    let silent = last_heard.elapsed();
                    let waiting = session.oldest_unanswered().is_some_and(|t| t.elapsed() >= ANSWER_WAIT);
                    if silent >= SILENCE || (waiting && silent >= ANSWER_WAIT) {
                        return End::Failed(format!(
                            "The sync server stopped answering ({} s).",
                            silent.as_secs()
                        ));
                    }
                }
                _ = self.wake.notified() => {
                    // The sealer woke this after its own batching window
                    // (SYN-04): send at once.
                    if let Err(e) = self.flush(&mut ws, &mut session).await {
                        return e;
                    }
                    self.notify_status();
                }
                _ = retry_fut => {
                    retry = None;
                    session.held.clear();
                    if let Err(e) = self.flush(&mut ws, &mut session).await {
                        return e;
                    }
                }
                _ = ping.tick() => {
                    if let Err(e) = send(&mut ws, client_msg::M::Ping(pb::Ping { time_ms: now_ms() })).await {
                        return e;
                    }
                }
                _ = presence.tick(), if *reached_live => {
                    if let Err(e) = self.send_presence(&mut ws).await {
                        return e;
                    }
                }
                _ = self.collab.wake.notified(), if *reached_live => {
                    // The app reported a change: sent at once, or as soon
                    // as the rate allows (docs/collaboration.md 6.2).
                    let wait = self.collab.local.lock().unwrap_or_else(|e| e.into_inner()).wait(Instant::now());
                    if wait.is_zero() {
                        if let Err(e) = self.send_presence_change(&mut ws).await {
                            return e;
                        }
                    } else if presence_due.is_none() {
                        presence_due = Some(Box::pin(tokio::time::sleep(wait)));
                    }
                }
                _ = presence_fut => {
                    presence_due = None;
                    let more = self.collab.local.lock().unwrap_or_else(|e| e.into_inner()).changed();
                    if more && let Err(e) = self.send_presence_change(&mut ws).await {
                        return e;
                    }
                    let more = self.collab.local.lock().unwrap_or_else(|e| e.into_inner()).changed();
                    if more {
                        self.collab.wake.notify_one();
                    }
                }
                _ = self.control.notified() => {
                    if let Err(e) = self.flush(&mut ws, &mut session).await {
                        return e;
                    }
                }
            }
        }
    }

    async fn handshake(&self, ws: &mut Ws) -> std::result::Result<(), End> {
        send(
            ws,
            client_msg::M::Hello(pb::Hello {
                protocol_versions: vec![inkstead_sync_proto::PROTOCOL_VERSION],
                client: concat!("inkstead-core/", env!("CARGO_PKG_VERSION")).into(),
            }),
        )
        .await?;
        let challenge = match recv(ws).await? {
            server_msg::M::Ch(ch) => ch,
            other => return Err(unexpected(other)),
        };
        let cfg = self.config();
        let device = cfg.device();
        let time_ms = now_ms();
        let signature = self.api.auth_signature(&device, &challenge.nonce, time_ms);
        send(
            ws,
            client_msg::M::Auth(pb::Auth {
                device_pk: device.public.to_vec(),
                time_ms,
                server_url: self.api.base.clone(),
                signature,
            }),
        )
        .await?;
        match recv(ws).await? {
            server_msg::M::Welcome(w) => {
                self.api.set_token(w.token, w.token_expires_ms);
                let skew = (w.server_time_ms - now_ms()).abs();
                if skew > 5 * 60_000 {
                    self.set_state(
                        SyncState::Connecting,
                        Some(format!(
                            "This device's clock is off by about {} minutes.",
                            skew / 60_000
                        )),
                    );
                }
                Ok(())
            }
            other => Err(unexpected(other)),
        }
    }

    pub(crate) fn next_msg_id(&self) -> Result<u64> {
        let next = match self.cache.get_i64(MSG_COUNTER_KEY) {
            Some(n) => n + 1,
            // A fresh cache: start far from ids an earlier cache used.
            None => now_ms() << 10,
        };
        self.cache.set_i64(MSG_COUNTER_KEY, next)?;
        Ok(next as u64)
    }

    /// Builds the envelope for one update.
    pub(crate) fn envelope(
        &self,
        cfg: &SyncConfig,
        doc: &str,
        update_v1: &[u8],
        msg: u64,
    ) -> Result<pb::Envelope> {
        let epoch = cfg.shared.current_epoch();
        let key = cfg
            .shared
            .key(epoch)
            .ok_or_else(|| Error::Sync("no library key".into()))?;
        let tag_key = cfg
            .shared
            .tag_key()
            .ok_or_else(|| Error::Sync("no library key".into()))?;
        // A sealed record (SYN-23) goes as it is.
        let update = if doc.starts_with(crate::vault::SEALED_PREFIX) {
            update_v1.to_vec()
        } else {
            yrs::Update::decode_v1(update_v1)
                .map_err(|e| Error::Sync(format!("unreadable local update: {e}")))?
                .encode_v2()
        };
        let payload = pack_payload(doc, &update);
        let device = cfg.device();
        let tag = doc_tag(&tag_key, doc);
        let kind = Kind::Update as i32;
        let aad = envelope_aad(&cfg.shared.space_id, &tag, &device.public, msg, epoch, kind);
        let (nonce, ciphertext) =
            encrypt_detached_nonce(&library_subkey(&key, subkey::DOC), &payload, &aad)?;
        let mut env = pb::Envelope {
            seq: 0,
            space_id: cfg.shared.space_id.clone(),
            doc_tag: tag.to_vec(),
            sender_device: device.public.to_vec(),
            client_msg_id: msg,
            key_epoch: epoch,
            kind,
            nonce,
            ciphertext,
            signature: Vec::new(),
        };
        env.signature = device.sign(&envelope_signing_bytes(&env));
        Ok(env)
    }

    /// Sends outbox entries that are not on their way yet.
    async fn flush(&self, ws: &mut Ws, session: &mut Session) -> std::result::Result<(), End> {
        if session.inflight.len() >= WINDOW {
            return Ok(());
        }
        // Unsent updates are merged per document and sealed by the mesh,
        // which gives each its client_msg_id.
        super::mesh::seal(self)?;
        let entries = self.cache.outbox(4 * WINDOW)?;
        let cfg = self.config();
        let me = cfg.device().public;
        let mut bundle: Vec<pb::Envelope> = Vec::new();
        let mut bytes = 0;
        for entry in entries {
            if session.inflight.len() >= WINDOW {
                break;
            }
            if session.inflight.values().any(|(id, _)| *id == entry.id)
                || session.held.contains(&entry.id)
            {
                continue;
            }
            if entry.msg == 0 {
                // Arrived after the sealing above; the next flush takes it.
                continue;
            }
            let msg = entry.msg;
            let env = match self.envelope(&cfg, &entry.doc, &entry.data, msg) {
                Ok(env) => env,
                Err(_) => {
                    // An update that can't be read never will be.
                    self.cache.remove_outbox(&[entry.id])?;
                    continue;
                }
            };
            session.inflight.insert(msg, (entry.id, Instant::now()));
            session.manifest_sent |= entry.doc == crate::manifest::MANIFEST_DOC;
            trace::event(
                "send",
                format_args!(
                    "via=server doc={} msg={} queued_ms={}",
                    entry.doc,
                    trace::msg_id(&me, msg),
                    now_ms() - entry.created
                ),
            );
            bytes += env.ciphertext.len() + 200;
            bundle.push(env);
            if bytes >= BUNDLE_BYTES {
                send_bundle(ws, std::mem::take(&mut bundle)).await?;
                bytes = 0;
            }
        }
        if !bundle.is_empty() {
            send_bundle(ws, bundle).await?;
        }
        Ok(())
    }

    /// Handles one server message. Returns a delay after which held
    /// messages are sent again.
    async fn handle(
        &self,
        ws: &mut Ws,
        session: &mut Session,
        msg: ServerMsg,
        reached_live: &mut bool,
    ) -> std::result::Result<Option<Duration>, End> {
        let Some(m) = msg.m else { return Ok(None) };
        match m {
            server_msg::M::Entries(entries) => {
                self.receive(entries, *reached_live).await?;
            }
            server_msg::M::Space(info) => {
                // A role may have changed, or the library just went live.
                self.collab.set_space_role(info.role);
                self.collab.mark_stale();
                let cfg = self.config();
                if info.key_epoch > cfg.shared.current_epoch()
                    && let Err(e) = self.refresh_keys().await
                {
                    self.set_state(SyncState::Online, Some(short(&e.to_string())));
                }
                if info.live && !*reached_live {
                    *reached_live = true;
                    self.collab.server_live.store(true, Ordering::SeqCst);
                    trace::event("server_live", format_args!("seq={}", info.head_seq));
                    self.send_presence(ws).await?;
                    self.set_state(SyncState::Online, None);
                    self.synced();
                    let _ = self.live.send(true);
                    eprintln!("PUBLISH {} retained={}",cfg.device_name,*self.live.borrow());
                    if cfg.device_name.starts_with("Sara") && std::env::var_os("FORCE_LATE").is_some() {
                        LATE_JOIN.wait();
                    }
                    if let Err(e) = self.refresh_devices().await {
                        self.set_state(SyncState::Online, Some(short(&e.to_string())));
                    }
                    self.run_blobs();
                }
            }
            server_msg::M::Ack(ack) => {
                if let Some((id, sent)) = session.inflight.remove(&ack.client_msg_id) {
                    self.cache.remove_outbox(&[id])?;
                    trace::event(
                        "ack",
                        format_args!(
                            "via=server msg={} seq={} rtt_ms={}",
                            trace::msg_id(&self.config().device().public, ack.client_msg_id),
                            ack.seq,
                            sent.elapsed().as_millis()
                        ),
                    );
                }
                if session.inflight.is_empty() {
                    self.synced();
                    if std::mem::take(&mut session.manifest_sent) {
                        self.run_blobs();
                    }
                    self.flush(ws, session).await?;
                } else if session.inflight.len() < WINDOW / 2 {
                    self.flush(ws, session).await?;
                }
            }
            server_msg::M::Err(err) => return self.server_error(session, err).await,
            server_msg::M::Revoked(_) => return Err(End::Revoked),
            server_msg::M::Devices(_) => {
                let _ = self.refresh_devices().await;
            }
            server_msg::M::Quota(q) => {
                if q.bytes_limit > 0 && q.bytes_used >= q.bytes_limit {
                    self.set_state(
                        SyncState::Online,
                        Some("The sync server's storage for this library is full.".into()),
                    );
                }
            }
            server_msg::M::Aw(aw) => {
                if aw.space_id != self.config().shared.space_id {
                    return Ok(None);
                }
                let Some(plain) = self.open_awareness(&aw.data) else {
                    return Ok(None);
                };
                if plain.starts_with(PRESENCE) {
                    self.saw_device(&aw.sender_device);
                    self.notify_status();
                } else if super::collab::receive_presence(self, &aw.sender_device, &plain) {
                    self.saw_device(&aw.sender_device);
                    if let Some(lib) = self.lib() {
                        lib.notify(ChangeKind::Presence, None);
                    }
                }
            }
            server_msg::M::Pong(_) | server_msg::M::Ch(_) | server_msg::M::Welcome(_) => {}
        }
        Ok(None)
    }

    async fn server_error(
        &self,
        session: &mut Session,
        err: pb::Error,
    ) -> std::result::Result<Option<Duration>, End> {
        let code = ErrorCode::try_from(err.code).unwrap_or(ErrorCode::Unspecified);
        let entry = (err.client_msg_id != 0)
            .then(|| session.inflight.remove(&err.client_msg_id))
            .flatten()
            .map(|(id, _)| id);
        trace::event(
            "server_error",
            format_args!(
                "code={code:?} msg={} retry_after_ms={}",
                err.client_msg_id, err.retry_after_ms
            ),
        );
        match code {
            ErrorCode::RateLimited | ErrorCode::Unavailable => {
                if let Some(id) = entry {
                    session.held.insert(id);
                }
                Ok(Some(Duration::from_millis(u64::from(
                    err.retry_after_ms.max(1000),
                ))))
            }
            ErrorCode::StaleEpoch => {
                if let Some(id) = entry {
                    session.held.insert(id);
                }
                self.refresh_keys().await?;
                Ok(Some(Duration::from_millis(10)))
            }
            ErrorCode::TooLarge | ErrorCode::BadMessage | ErrorCode::BadSignature => {
                if let Some(id) = entry {
                    self.cache.remove_outbox(&[id])?;
                    self.set_state(
                        SyncState::Online,
                        Some(format!("A change could not be sent: {}", err.message)),
                    );
                    Ok(None)
                } else {
                    Err(End::Failed(format!(
                        "The sync server refused the connection: {}",
                        err.message
                    )))
                }
            }
            ErrorCode::Quota => {
                if let Some(id) = entry {
                    session.held.insert(id);
                }
                self.set_state(SyncState::Error, Some("The sync server's storage for this library is full. Changes stay on this device.".into()));
                Ok(Some(Duration::from_secs(300)))
            }
            ErrorCode::Forbidden if entry.is_some() && self.collab.is_reader() => {
                // A reader's change (SYN-25): it stays in this device's
                // library and is not offered again.
                if let Some(id) = entry {
                    self.cache.remove_outbox(&[id])?;
                }
                self.set_state(
                    SyncState::Online,
                    Some("You can read this library but not change it; your changes stay on this device.".into()),
                );
                Ok(None)
            }
            ErrorCode::Forbidden | ErrorCode::NotFound => {
                if let Some(id) = entry {
                    session.held.insert(id);
                }
                Err(End::Failed(if code == ErrorCode::NotFound {
                    "This library no longer exists on the sync server.".into()
                } else {
                    "This device may not change this library on the sync server.".into()
                }))
            }
            ErrorCode::Revoked => Err(End::Revoked),
            _ => Err(End::Failed(format!(
                "The sync server reported an error: {}",
                err.message
            ))),
        }
    }

    /// Checks, decrypts and applies a batch from the server. `live` is true
    /// once the catch-up is done: the senders are online right now.
    async fn receive(&self, entries: pb::Entries, live: bool) -> std::result::Result<(), End> {
        let mut cfg = self.config();
        let me = cfg.device().public.to_vec();
        let mut updates: Vec<super::mesh::Opened> = Vec::new();
        let mut refreshed_devices = false;
        let mut refreshed_members = false;
        let mut refreshed_keys = false;
        for env in &entries.entries {
            if env.sender_device == me || env.space_id != cfg.shared.space_id {
                continue;
            }
            let kind = Kind::try_from(env.kind).unwrap_or(Kind::Unspecified);
            if !matches!(kind, Kind::Update | Kind::Snapshot) {
                continue;
            }
            if !verify(
                &env.sender_device,
                &envelope_signing_bytes(env),
                &env.signature,
            ) {
                continue;
            }
            let known = self
                .mesh
                .active_members(self)
                .contains_key(&env.sender_device);
            if !known && !refreshed_devices {
                refreshed_devices = true;
                let _ = self.refresh_devices().await;
            }
            let own = self
                .mesh
                .members(self)
                .iter()
                .any(|m| m.device_pk == env.sender_device);
            if !own && !self.collab.may_write(&env.sender_device) && !refreshed_members {
                // Another person's device (SYN-24): checked against the
                // membership log and their signed device list.
                refreshed_members = true;
                let _ = super::collab::refresh_members(self).await;
            }
            if !own && !self.collab.may_write(&env.sender_device) {
                continue;
            }
            if cfg.shared.key(env.key_epoch).is_none() && !refreshed_keys {
                refreshed_keys = true;
                let _ = self.refresh_keys().await;
                cfg = self.config();
            }
            // The server's copy and a LAN peer's copy of one message are
            // the same message: the mesh applies it once.
            let Some((doc, update)) = super::mesh::open_envelope(&cfg, env) else {
                continue;
            };
            if live {
                self.saw_device(&env.sender_device);
            }
            updates.push(super::mesh::Opened {
                env: env.clone(),
                doc,
                update,
            });
        }
        if !updates.is_empty() {
            if self.lib().is_none() {
                return Err(End::Closed);
            }
            if let Err(e) = super::mesh::ingest_opened(self, updates, "server").await {
                return Err(End::Failed(match e {
                    Error::Sync(m) => m,
                    other => other.to_string(),
                }));
            }
            self.run_blobs();
        }
        if entries.through_seq > 0 {
            self.cache
                .set_i64(LAST_SEQ_KEY, entries.through_seq as i64)?;
        }
        self.synced();
        Ok(())
    }

    /// Writes arrived files into the library soon, in the background (a
    /// large one was left out while the tree lock was held).
    pub(crate) fn write_tree_soon(&self) {
        if self.tree_pending.swap(true, Ordering::SeqCst) {
            return;
        }
        let Some(lib) = self.lib() else {
            self.tree_pending.store(false, Ordering::SeqCst);
            return;
        };
        super::runtime().spawn(async move {
            if let Some(engine) = lib.sync_engine() {
                engine.tree_pending.store(false, Ordering::SeqCst);
            }
            super::blobs::arrived(lib).await;
        });
    }

    /// Uploads and downloads files in the background (SYN-18).
    pub(crate) fn run_blobs(&self) {
        drop(self.request_blob_pass());
    }

    fn request_blob_pass(&self) -> Option<tokio::task::JoinHandle<()>> {
        let lib = self.lib()?;
        let engine = lib.sync_engine();
        #[cfg(test)]
        {
            let hook = self.after_blob_engine_lookup.lock().unwrap().take();
            if let Some(hook) = hook {
                hook();
            }
        }
        let engine = engine.filter(|engine| std::ptr::eq(Arc::as_ptr(engine), self))?;
        if self.blob_worker.swap(BLOB_PENDING, Ordering::SeqCst) != BLOB_IDLE {
            return None;
        }
        // Arm before spawning so cancelling an unpolled task releases it too.
        let worker = BlobWorkerGuard {
            engine,
            active: true,
        };
        Some(super::runtime().spawn(async move {
            let mut worker = worker;
            let engine = &worker.engine;
            loop {
                engine.blob_worker.swap(BLOB_RUNNING, Ordering::SeqCst);
                #[cfg(test)]
                assert!(
                    !engine.panic_on_blob_pass.swap(false, Ordering::SeqCst),
                    "injected blob pass panic"
                );
                if let Err(e) = super::blobs::pass(engine).await {
                    engine.set_state(engine.status().state, Some(short(&e.to_string())));
                    return;
                }
                #[cfg(test)]
                if engine.blob_worker.load(Ordering::SeqCst) == BLOB_RUNNING {
                    let hook = engine.before_blob_idle.lock().unwrap().take();
                    if let Some(hook) = hook {
                        let _ = hook.reached.send(());
                        let _ = hook.resume.await;
                    }
                }
                // A request either leaves pending work for this worker or
                // sees idle and starts a worker of its own.
                if engine
                    .blob_worker
                    .compare_exchange(BLOB_RUNNING, BLOB_IDLE, Ordering::SeqCst, Ordering::SeqCst)
                    .is_ok()
                {
                    worker.active = false;
                    return;
                }
            }
        }))
    }
}

impl Engine {
    /// True when this library syncs through a server.
    pub(crate) fn has_server(&self) -> bool {
        !self
            .cfg
            .read()
            .unwrap_or_else(|e| e.into_inner())
            .shared
            .server_url
            .is_empty()
    }

    /// The state of the server connection alone.
    pub(crate) fn server_state(&self) -> SyncState {
        self.status.lock().unwrap_or_else(|e| e.into_inner()).state
    }

    /// New envelopes for the server connection.
    pub(crate) fn wake_server(&self) {
        if self.has_server() {
            self.wake.notify_one();
        }
    }

    /// The library's outbox signal.
    pub(crate) fn outbox_wake(&self) -> Arc<Notify> {
        Arc::clone(&self.outbox)
    }

    /// A LAN peer or cloud folder caught up: like the server's first
    /// catch-up for `wait_live`.
    pub(crate) fn mark_live(&self) {
        let _ = self.live.send(true);
    }

    pub(crate) fn mark_synced(&self) {
        self.synced();
    }
}

#[derive(Default)]
struct Session {
    /// client_msg_id to outbox row and when it was sent, for messages not
    /// acknowledged yet.
    inflight: HashMap<u64, (i64, Instant)>,
    /// Outbox rows held back until a retry.
    held: HashSet<i64>,
    /// A manifest update went out: new files may need uploading once the
    /// server has it.
    manifest_sent: bool,
}

impl Session {
    /// When the oldest message still waiting for its acknowledgement went
    /// out.
    fn oldest_unanswered(&self) -> Option<Instant> {
        self.inflight.values().map(|(_, t)| *t).min()
    }
}

/// The wait after `backoff`, for an outage that started at `since`.
fn next_backoff(backoff: Duration, since: Instant) -> Duration {
    let max = if since.elapsed() < RETRY_FAST_FOR {
        RETRY_FAST_MAX
    } else {
        RETRY_MAX
    };
    (backoff * 2).min(max)
}

async fn send(ws: &mut Ws, m: client_msg::M) -> std::result::Result<(), End> {
    let bytes = ClientMsg { m: Some(m) }.encode_to_vec();
    ws.send(WsMessage::Binary(bytes.into())).await.map_err(|e| {
        End::Failed(format!(
            "The connection to the sync server broke ({}).",
            short(&e.to_string())
        ))
    })
}

async fn send_bundle(ws: &mut Ws, mut envs: Vec<pb::Envelope>) -> std::result::Result<(), End> {
    if envs.len() == 1 {
        let env = envs.pop();
        return send(ws, client_msg::M::Push(pb::Push { env })).await;
    }
    send(ws, client_msg::M::Bundle(pb::PushBundle { envs })).await
}

async fn recv(ws: &mut Ws) -> std::result::Result<server_msg::M, End> {
    loop {
        let frame = tokio::time::timeout(HANDSHAKE_TIMEOUT, ws.next())
            .await
            .map_err(|_| End::Failed("The sync server did not answer in time.".into()))?;
        match frame {
            Some(Ok(WsMessage::Binary(bytes))) => {
                let msg = ServerMsg::decode(bytes.as_ref()).map_err(|_| {
                    End::Failed("The sync server sent something unreadable.".into())
                })?;
                match msg.m {
                    Some(server_msg::M::Revoked(_)) => return Err(End::Revoked),
                    Some(server_msg::M::Err(e)) => {
                        let code = ErrorCode::try_from(e.code).unwrap_or(ErrorCode::Unspecified);
                        if code == ErrorCode::Revoked {
                            return Err(End::Revoked);
                        }
                        return Err(End::Failed(if code == ErrorCode::AuthFailed {
                            "The sync server does not know this device.".into()
                        } else {
                            format!("The sync server refused the connection: {}", e.message)
                        }));
                    }
                    Some(m) => return Ok(m),
                    None => continue,
                }
            }
            Some(Ok(WsMessage::Close(frame))) => {
                let code = frame.as_ref().map(|f| u16::from(f.code)).unwrap_or(1000);
                if code == 4003 {
                    return Err(End::Revoked);
                }
                return Err(End::Failed(close_message(code)));
            }
            Some(Ok(_)) => continue,
            Some(Err(e)) => {
                return Err(End::Failed(format!(
                    "The connection to the sync server broke ({}).",
                    short(&e.to_string())
                )));
            }
            None => return Err(End::Failed("The sync server closed the connection.".into())),
        }
    }
}

fn unexpected(m: server_msg::M) -> End {
    let _ = m;
    End::Failed("The sync server answered out of order.".into())
}

fn close_message(code: u16) -> String {
    match code {
        4001 => "The sync server does not know this device.".into(),
        4008 => "This device fell behind; reconnecting.".into(),
        4029 => "The sync server is busy; trying again soon.".into(),
        1012 => "The sync server is restarting.".into(),
        _ => "The sync server closed the connection.".into(),
    }
}

fn short(text: &str) -> String {
    text.chars().take(160).collect()
}

/// Name and platform from a device list entry's sealed meta.
pub(crate) fn open_meta(key: &[u8; 32], sealed: &[u8]) -> (String, String) {
    super::crypto::decrypt(key, sealed, b"inkstead-device-meta-v1")
        .ok()
        .and_then(|b| serde_json::from_slice::<serde_json::Value>(&b).ok())
        .map(|v| {
            (
                v["name"].as_str().unwrap_or("").to_owned(),
                v["platform"].as_str().unwrap_or("").to_owned(),
            )
        })
        .unwrap_or_default()
}

/// Sealed meta for a device list entry.
pub(crate) fn seal_meta(key: &[u8; 32], name: &str, platform: &str) -> Result<Vec<u8>> {
    let json = serde_json::json!({ "name": name, "platform": platform }).to_string();
    super::crypto::encrypt(key, json.as_bytes(), b"inkstead-device-meta-v1")
}

fn encode_device_cache(list: &DeviceList) -> Vec<u8> {
    let devices: Vec<serde_json::Value> = list
        .devices
        .iter()
        .map(|d| {
            serde_json::json!({
                "pk": b64_encode(&d.device_pk),
                "box": b64_encode(&d.box_pk),
                "meta": b64_encode(&d.sealed_meta),
                "added": d.added_ms,
                "seen": d.last_seen_ms,
                "revoked": d.revoked,
            })
        })
        .collect();
    serde_json::json!({
        "devices": devices,
        "next": list.next_idx,
        "head": b64_encode(&list.head_hash),
    })
    .to_string()
    .into_bytes()
}

fn decode_device_cache(bytes: &[u8]) -> Option<DeviceList> {
    use crate::util::b64_decode;
    let v: serde_json::Value = serde_json::from_slice(bytes).ok()?;
    let devices = v["devices"]
        .as_array()?
        .iter()
        .filter_map(|d| {
            Some(super::http::ListedDevice {
                device_pk: b64_decode(d["pk"].as_str()?)?,
                box_pk: b64_decode(d["box"].as_str()?)?,
                sealed_meta: b64_decode(d["meta"].as_str()?)?,
                added_ms: d["added"].as_i64().unwrap_or(0),
                last_seen_ms: d["seen"].as_i64().unwrap_or(0),
                revoked: d["revoked"].as_bool().unwrap_or(false),
            })
        })
        .collect();
    Some(DeviceList {
        devices,
        next_idx: v["next"].as_u64().unwrap_or(0),
        head_hash: b64_decode(v["head"].as_str().unwrap_or("")).unwrap_or_default(),
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::OpenOptions;
    use crate::sync::config::Shared;
    use tokio::sync::oneshot;

    const TIMEOUT: Duration = Duration::from_secs(3);

    fn test_engine() -> (tempfile::TempDir, Arc<Library>, Arc<Engine>) {
        let dir = tempfile::tempdir().unwrap();
        let lib = Library::open_shared(
            dir.path().join("library"),
            OpenOptions {
                app_data_dir: Some(dir.path().join("app")),
                ..Default::default()
            },
        )
        .unwrap();
        let mut shared = Shared {
            server_url: String::new(),
            identity_seed: vec![1; 32],
            space_id: vec![2; 16],
            library_id: lib.id().to_owned(),
            library_name: lib.name().to_owned(),
            keys: Default::default(),
            recovery_secret: vec![3; 28],
        };
        shared.set_key(1, &[4; 32]);
        let cfg = SyncConfig {
            shared,
            device_seed: vec![5; 32],
            box_seed: vec![6; 32],
            device_name: "Test device".into(),
            platform: "ipados".into(),
            registered: true,
            invite: None,
            created_ms: 0,
        };
        // Construct the engine without its periodic task so a lost request stays lost.
        let engine = Arc::new(Engine::new(&lib, lib.data_dir().unwrap(), cfg).unwrap());
        (dir, lib, engine)
    }

    fn install_engine(lib: &Library, engine: &Arc<Engine>) {
        *lib.sync.inner.lock().unwrap() = Some(Arc::clone(engine));
    }

    #[test]
    fn first_catch_up_is_visible_to_late_waiters() {
        let (_dir, _lib, engine) = test_engine();
        // Engine::start can finish catch-up before the joiner subscribes.
        engine.mark_live();
        assert!(crate::sync::runtime().block_on(engine.wait_live(Duration::ZERO)));
    }

    #[test]
    fn a_blob_pass_requested_as_the_worker_goes_idle_runs_promptly() {
        let (_dir, lib, engine) = test_engine();
        install_engine(&lib, &engine);

        let (reached, idle_window) = oneshot::channel();
        let (release, resume) = oneshot::channel();
        *engine.before_blob_idle.lock().unwrap() = Some(BeforeBlobIdle { reached, resume });
        let mut passes = engine.mesh.blobs.changed.subscribe();
        crate::sync::runtime().block_on(async {
            engine.run_blobs();
            tokio::time::timeout(TIMEOUT, idle_window)
                .await
                .expect("the first pass should reach the idle window")
                .unwrap();
            drop(passes.borrow_and_update());

            engine.run_blobs();
            release.send(()).unwrap();

            tokio::time::timeout(TIMEOUT, passes.changed())
                .await
                .expect("the request made while the worker was going idle should run promptly")
                .unwrap();
        });
    }

    #[test]
    fn a_blob_pass_can_run_after_a_worker_panics() {
        let (_dir, lib, engine) = test_engine();
        install_engine(&lib, &engine);
        engine.panic_on_blob_pass.store(true, Ordering::SeqCst);

        crate::sync::runtime().block_on(async {
            let task = engine.request_blob_pass().expect("start the first worker");
            let error = tokio::time::timeout(TIMEOUT, task)
                .await
                .expect("the first worker should panic")
                .unwrap_err();
            assert!(error.is_panic());

            let mut passes = engine.mesh.blobs.changed.subscribe();
            engine.run_blobs();
            tokio::time::timeout(TIMEOUT, passes.changed())
                .await
                .expect("a request after a worker panic should run")
                .unwrap();
        });
    }

    #[test]
    fn a_blob_pass_can_run_after_a_worker_is_cancelled() {
        let (_dir, lib, engine) = test_engine();
        install_engine(&lib, &engine);
        let (reached, idle_window) = oneshot::channel();
        let (_release, resume) = oneshot::channel();
        *engine.before_blob_idle.lock().unwrap() = Some(BeforeBlobIdle { reached, resume });

        crate::sync::runtime().block_on(async {
            let task = engine.request_blob_pass().expect("start the first worker");
            tokio::time::timeout(TIMEOUT, idle_window)
                .await
                .unwrap()
                .unwrap();
            task.abort();
            assert!(
                tokio::time::timeout(TIMEOUT, task)
                    .await
                    .unwrap()
                    .unwrap_err()
                    .is_cancelled()
            );

            let mut passes = engine.mesh.blobs.changed.subscribe();
            engine.run_blobs();
            tokio::time::timeout(TIMEOUT, passes.changed())
                .await
                .expect("a request after worker cancellation should run")
                .unwrap();
        });
    }

    #[test]
    fn a_blob_pass_requested_before_install_does_not_block_the_first_pass() {
        let (_dir, lib, engine) = test_engine();
        let (reached, lookup_done) = std::sync::mpsc::channel();
        let (release, resume) = std::sync::mpsc::channel();
        *engine.after_blob_engine_lookup.lock().unwrap() = Some(Box::new(move || {
            reached.send(()).unwrap();
            resume.recv_timeout(TIMEOUT).unwrap();
        }));
        let mut passes = engine.mesh.blobs.changed.subscribe();

        std::thread::scope(|scope| {
            let early = scope.spawn(|| engine.run_blobs());
            lookup_done.recv_timeout(TIMEOUT).unwrap();
            install_engine(&lib, &engine);
            engine.run_blobs();
            release.send(()).unwrap();
            early.join().unwrap();
        });

        crate::sync::runtime().block_on(async {
            tokio::time::timeout(TIMEOUT, passes.changed())
                .await
                .expect("the first pass requested after install should run")
                .unwrap();
        });
    }

    #[test]
    fn a_replaced_engine_cannot_start_the_installed_engines_blob_worker() {
        let (dir, lib, engine) = test_engine();
        let old_dir = dir.path().join("old");
        std::fs::create_dir(&old_dir).unwrap();
        let old = Arc::new(Engine::new(&lib, old_dir, engine.config()).unwrap());
        install_engine(&lib, &old);
        install_engine(&lib, &engine);

        assert!(old.request_blob_pass().is_none());
    }
}
