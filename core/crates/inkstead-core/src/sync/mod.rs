// SPDX-License-Identifier: GPL-3.0-or-later

//! Live sync through an inkstead-sync server (SYN-04 to SYN-12, SYN-18).
//!
//! A library is one space on the server. The person who owns it has an
//! identity key; each device has its own device and box keys. Everything
//! the server stores is encrypted with the library key of the current
//! epoch (see [`crypto`]). The protocol is in `docs/sync-protocol.md`; how
//! this client uses it is in `docs/formats/sync-client.md`.
//!
//! All network work runs on one tokio runtime owned by the core. Calls
//! from the apps return at once; only [`JoinPending::finish`] and
//! [`recover_library`] wait for the network.

pub(crate) mod asking;
pub(crate) mod authors;
pub(crate) mod blobs;
pub(crate) mod cloud;
pub(crate) mod collab;
pub(crate) mod config;
pub(crate) mod crypto;
pub(crate) mod derived;
pub(crate) mod engine;
pub(crate) mod follow;
pub(crate) mod http;
pub(crate) mod lan;
pub(crate) mod memberlog;
pub(crate) mod mesh;
pub(crate) mod mount;
pub(crate) mod notices;
pub(crate) mod pairing;
pub(crate) mod presence;
pub(crate) mod roster;
pub(crate) mod store;
pub(crate) mod trace;
pub(crate) mod transport;
pub(crate) mod words;

pub use asking::PairingState;
pub use authors::{AuthorSpan, StrokeAuthor};
pub use collab::{
    Invite, InviteJoin, InviteLink, JoinRequest, LibraryFolder, Member, MemberRole, libraries_in,
    parse_invite_link, start_invite_join,
};
pub use follow::FollowTarget;
pub use mount::{Mount, MountKind, resolve_mount};
pub use notices::{MAX_NOTICES, RETENTION_DAYS, SyncNotice, SyncNoticeLevel};
pub use presence::{CursorRange, LiveStroke, PagePoint, PageRect, Peer};
pub use words::is_pairing_word;

use std::path::{Path, PathBuf};
use std::sync::atomic::Ordering;
use std::sync::{Arc, Mutex, OnceLock};
use std::time::Duration;

use inkstead_sync_proto::Message as _;
use inkstead_sync_proto::signing::{device_entry_signing_bytes, membership_entry_signing_bytes};
use inkstead_sync_proto::v1::{DeviceAction, DeviceListEntry, MemberAction, MembershipEntry, Role};
use reqwest::Method;
use serde_json::json;

use self::config::{Shared, SyncConfig};
use self::crypto::{BoxKey, SignKey, person_meta_key, random, recovery_keys, seal};
use self::engine::{Engine, seal_meta};
use self::http::{Api, split_invite};
use crate::error::{Error, Result};
use crate::library::{
    ChangeKind, DEVICE_NAME_KEY, INKSTEAD_DIR, LIBRARY_FILE, Library, OpenOptions,
};
use crate::tree::ItemKind;
use crate::util::{b64_encode, now_ms};

/// The state shown in the sync status chip (SYN-12).
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum SyncState {
    Off,
    Connecting,
    Online,
    Offline,
    Error,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct SyncStatus {
    pub state: SyncState,
    pub server: Option<String>,
    /// Local updates not yet acknowledged by the server.
    pub pending: u32,
    pub last_synced_ms: i64,
    pub device_count: u32,
    /// What went wrong, in English, for the status card and diagnostics.
    pub message: Option<String>,
    /// The transports connected right now (SYN-09, SYN-29).
    pub transports: Vec<transport::Transport>,
    /// Devices of this library connected over the local network.
    pub lan_peers: u32,
    /// The device whose change arrived last ("Last change from …"): its
    /// key, base64url as in [`DeviceInfo::id`], and when it arrived.
    pub last_change_device: Option<String>,
    pub last_change_ms: i64,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct DeviceInfo {
    /// The device key, base64url.
    pub id: String,
    pub name: String,
    /// `ipados`, `ios`, `android`, `harmonyos`.
    pub platform: String,
    pub last_seen_ms: i64,
    pub this_device: bool,
    /// Deterministic cryptographic fingerprint of the device public key
    /// (SYN-07): 6 groups of 4 uppercase hex characters.
    pub fingerprint: String,
    /// When this device joined sync (Unix ms; 0 when unknown).
    pub joined_ms: i64,
}

/// Detailed view of one paired device, including its verification fingerprint,
/// join time, transports, pending count and online status (SYN-07).
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct DeviceDetails {
    /// The device key, base64url.
    pub id: String,
    pub name: String,
    /// `ipados`, `ios`, `android`, `harmonyos`.
    pub platform: String,
    pub last_seen_ms: i64,
    pub this_device: bool,
    /// Deterministic cryptographic fingerprint of the device public key
    /// (SYN-07): 6 groups of 4 uppercase hex characters.
    pub fingerprint: String,
    /// When this device joined sync (Unix ms; 0 when unknown).
    pub joined_ms: i64,
    /// Transports this device syncs through.
    pub transports: Vec<transport::Transport>,
    /// Local updates waiting to upload (for this device; 0 for remote peers).
    pub pending: u32,
    /// Whether this device is currently connected or recently seen.
    pub online: bool,
}

/// Outcome of moving a synced library to another inkstead-sync server (SYN-27).
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct MoveServerResult {
    /// Previous server URL, or `None` when the library synced without a server.
    pub previous_server: Option<String>,
    /// Normalized URL of the new server.
    pub new_server: String,
    /// Library-relative paths of files not present locally that could not be
    /// uploaded to the new server from this device.
    pub unmovable_files: Vec<String>,
    /// Whether data on the previous server was deleted during the move.
    pub old_server_deleted: bool,
    /// Error while deleting data from the previous server, if requested and it failed.
    pub old_server_delete_error: Option<String>,
    /// Sync status on the new server right after the switch.
    pub status: SyncStatus,
}

/// Deterministic human-verifiable fingerprint of a device's base64url public
/// key (SYN-07): 6 groups of 4 uppercase hex characters.
pub fn device_fingerprint(device_id: &str) -> Result<String> {
    let pk = crate::util::b64_decode(device_id)
        .filter(|b| b.len() == 32)
        .ok_or_else(|| Error::InvalidArgument(format!("{device_id:?} is not a device id")))?;
    Ok(crypto::device_fingerprint(&pk))
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct PairingOffer {
    /// Show as a QR code as it is.
    pub qr_payload: String,
    /// The typed code: 8 groups of 4 characters.
    pub code: String,
    /// Six words for a device without a camera (SYN-06 step 10), shown in
    /// this order; empty where the library has no server (over the LAN
    /// only the QR code works).
    pub words: Vec<String>,
    pub expires_ms: i64,
}

/// A new device that answered an offer, waiting for this device's user to
/// compare the codes and add it (SYN-06).
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct PairingRequest {
    /// Names this request in [`Library::answer_pairing`]. New for each
    /// request, and different for other keys or anything else shown here.
    pub id: String,
    pub device_name: String,
    pub platform: String,
    /// 6 digits; the new device shows the same.
    pub confirm_code: String,
}

/// The core's runtime for network work. Some of its tasks do short
/// blocking work (SQLite, sealing); four threads keep one busy task from
/// holding up the live changes of the others.
pub(crate) fn runtime() -> &'static tokio::runtime::Runtime {
    static RUNTIME: OnceLock<tokio::runtime::Runtime> = OnceLock::new();
    RUNTIME.get_or_init(|| {
        tokio::runtime::Builder::new_multi_thread()
            .worker_threads(4)
            .thread_name("inkstead-sync")
            .enable_all()
            .build()
            .expect("the sync runtime starts")
    })
}

/// A notebook's assets as sync sees them (see [`Library::notebook_assets`]).
pub(crate) struct NotebookAssets {
    pub(crate) item: crate::ids::ItemId,
    /// Library-relative path of the notebook folder.
    pub(crate) path: String,
    pub(crate) dir: PathBuf,
    /// Blob references by `src` (`assets/<hash>.<ext>`, or
    /// `audio/r_<ULID>.m4a` since M5).
    pub(crate) refs: std::collections::BTreeMap<String, crate::manifest::BlobRef>,
    /// Deleted assets (recordings in the trash): never given a reference.
    pub(crate) gone: std::collections::BTreeSet<String>,
}

/// Whether this device's sync keys could be read when the library opened (ADR 0002). Kept, so that a status read
/// does not ask the keystore each time.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub(crate) enum SecretsState {
    /// Readable, or sync is not set up.
    #[default]
    Readable,
    /// Gone from the keystore: the app offers the recovery code.
    Missing,
    /// Not readable yet (before the first unlock): tried again at the next resume.
    Unavailable,
}

/// The sync engine of a library, when sync is on.
#[derive(Default)]
pub(crate) struct SyncSlot {
    pub(crate) inner: Mutex<Option<Arc<Engine>>>,
    /// The app's LAN discovery (SYN-09).
    pub(crate) lan_adapter: Mutex<Option<Arc<dyn transport::LanAdapter>>>,
    pub(crate) secrets: Mutex<SecretsState>,
}

impl Drop for SyncSlot {
    fn drop(&mut self) {
        if let Some(engine) = self.inner.get_mut().ok().and_then(Option::take) {
            engine.stop();
        }
    }
}

fn platform_ok(platform: &str) -> Result<()> {
    if platform.is_empty() || platform.len() > 32 {
        return Err(Error::InvalidArgument(format!(
            "{platform:?} is not a platform name"
        )));
    }
    Ok(())
}

/// Puts the full state of every document in the outbox (the first upload).
fn enqueue_everything(lib: &Library) -> Result<()> {
    let mut docs: Vec<String> = lib.log().doc_ids()?.into_iter().collect();
    // The manifest and settings first, so other devices see the tree early.
    docs.sort_by_key(|d| {
        (
            d != crate::manifest::MANIFEST_DOC,
            d != crate::penbox::SETTINGS_DOC,
            d.clone(),
        )
    });
    let now = now_ms();
    for doc in docs {
        if doc.starts_with("md:") && !doc.starts_with("md:i-") {
            // History of an M2 note under its old path id; the note has
            // its own document now.
            continue;
        }
        for (wire, data) in crate::crdt::outgoing_state(lib.log(), &doc)? {
            lib.cache.push_outbox(&wire, &data, now)?;
        }
    }
    Ok(())
}

/// The recovery bundle: everything a device needs to rejoin.
fn recovery_bundle(shared: &Shared) -> Result<(Vec<u8>, Vec<u8>)> {
    let secret = shared
        .recovery_secret()
        .ok_or_else(|| Error::Sync("no recovery code".into()))?;
    let (rid, key) = recovery_keys(&secret);
    let json = serde_json::to_vec(shared).map_err(|e| Error::Sync(e.to_string()))?;
    Ok((
        rid.to_vec(),
        crypto::encrypt(&key, &json, b"inkstead-recovery-v1")?,
    ))
}

pub(crate) async fn upload_recovery(api: &Api, token: &str, shared: &Shared) -> Result<()> {
    let (rid, bundle) = recovery_bundle(shared)?;
    api.bytes(
        Method::PUT,
        &format!("/v1/recovery/{}", b64_encode(&rid)),
        Some(token),
        Some((bundle, Vec::new())),
    )
    .await?;
    Ok(())
}

/// Registers the person with this device as its first device and returns
/// the device's token. A space invite id stands in for a server invite
/// (`docs/collaboration.md` 3.2). Safe to repeat.
pub(crate) async fn register_person(
    api: &Api,
    cfg: &SyncConfig,
    space_invite: Option<&[u8]>,
) -> Result<String> {
    let device = cfg.device();
    let identity = cfg.shared.identity();
    let meta = seal_meta(
        &person_meta_key(&cfg.shared.identity_seed()),
        &cfg.device_name,
        &cfg.platform,
    )?;
    let entry = DeviceListEntry {
        idx: 0,
        prev_hash: Vec::new(),
        action: DeviceAction::Add as i32,
        device_pk: device.public.to_vec(),
        box_pk: cfg.boxes().public.to_vec(),
        at_ms: cfg.created_ms,
        sealed_meta: meta,
    };
    let entry_bytes = entry.encode_to_vec();
    let challenge = api.challenge(&device.public).await?;
    let time_ms = now_ms();
    let mut body = json!({
        "identity_pk": b64_encode(&identity.public),
        "device_entry": {
            "entry": b64_encode(&entry_bytes),
            "sig": b64_encode(&identity.sign(&device_entry_signing_bytes(&entry_bytes))),
        },
        "challenge": b64_encode(&challenge),
        "time_ms": time_ms,
        "server_url": api.base,
        "device_sig": b64_encode(&api.auth_signature(&device, &challenge, time_ms)),
    });
    if let Some(invite) = &cfg.invite {
        body["invite"] = json!(invite);
    }
    if let Some(id) = space_invite {
        body["space_invite"] = json!(b64_encode(id));
    }
    let v = api
        .json(Method::POST, "/v1/persons", None, Some(body))
        .await?;
    let token = v["token"]
        .as_str()
        .ok_or_else(|| Error::Sync("the server sent no token".into()))?
        .to_owned();
    api.set_token(
        token.clone(),
        v["expires_ms"].as_i64().unwrap_or(now_ms() + 3_000_000),
    );
    Ok(token)
}

/// Registers the person, this device and the library space (the first
/// device of a library). Safe to repeat.
pub(crate) async fn register(engine: &Engine) -> Result<()> {
    let cfg = engine.config();
    let api = &engine.api;
    let device = cfg.device();
    let identity = cfg.shared.identity();
    let token = register_person(api, &cfg, None).await?;
    let member = MembershipEntry {
        idx: 0,
        prev_hash: Vec::new(),
        action: MemberAction::Add as i32,
        person_id: identity.public.to_vec(),
        role: Role::Owner as i32,
        at_ms: cfg.created_ms,
        signer: identity.public.to_vec(),
    };
    let member_bytes = member.encode_to_vec();
    api.json(
        Method::POST,
        "/v1/spaces",
        Some(&token),
        Some(json!({
            "space_id": b64_encode(&cfg.shared.space_id),
            "kind": "library",
            "membership": {
                "entry": b64_encode(&member_bytes),
                "sig": b64_encode(&identity.sign(&membership_entry_signing_bytes(&member_bytes))),
            },
        })),
    )
    .await?;
    for epoch in cfg.shared.keys.keys() {
        if let Some(key) = cfg.shared.key(*epoch) {
            let sealed = seal(&key, &cfg.boxes().public)?;
            api.put_keybox(
                &token,
                &cfg.shared.space_id,
                &device.public,
                *epoch,
                &sealed,
            )
            .await?;
        }
    }
    upload_recovery(api, &token, &cfg.shared).await?;
    engine.update_config(|c| {
        c.registered = true;
        c.invite = None;
    })
}

impl Library {
    /// Opens a library for the apps: shared, and syncing when sync was
    /// turned on for it on this device.
    pub fn open_shared(root: impl AsRef<Path>, options: OpenOptions) -> Result<Arc<Library>> {
        let lib = Arc::new(Library::open_with(root, options)?);
        lib.start_sync_if_set_up()?;
        Ok(lib)
    }

    fn start_sync_if_set_up(self: &Arc<Self>) -> Result<()> {
        let Some(dir) = self.data_dir() else {
            return Ok(());
        };
        let state = match SyncConfig::load(&dir) {
            Ok(Some(cfg)) => return self.start_engine(dir, cfg),
            Ok(None) => SecretsState::Readable,
            // The keystore lost this device's keys (ADR 0002): the library opens without sync, and the status and
            // `sync_secrets_missing` tell the app to offer the recovery code. No new keys are made.
            Err(Error::SecretsMissing) => {
                let _ = notices::record_deduped(
                    &self.cache,
                    SyncNoticeLevel::Error,
                    "secrets_missing",
                    &Error::SecretsMissing.to_string(),
                    None,
                );
                SecretsState::Missing
            }
            // Not readable yet (before the first unlock): no sync now, and `retry_sync_if_unavailable` tries again.
            Err(Error::SecretsUnavailable) => {
                let _ = notices::record_deduped(
                    &self.cache,
                    SyncNoticeLevel::Warning,
                    "secrets_unavailable",
                    &Error::SecretsUnavailable.to_string(),
                    None,
                );
                SecretsState::Unavailable
            }
            Err(e) => return Err(e),
        };
        self.set_secrets_state(state);
        Ok(())
    }

    fn secrets_state(&self) -> SecretsState {
        *self.sync.secrets.lock().unwrap_or_else(|e| e.into_inner())
    }

    fn set_secrets_state(&self, state: SecretsState) {
        *self.sync.secrets.lock().unwrap_or_else(|e| e.into_inner()) = state;
    }

    /// This library is set up to sync but this device's keys are gone from the keystore (it was reset): the app
    /// offers to rejoin with the recovery code (ADR 0002). Known from the open (or the last retry), without asking
    /// the keystore.
    pub fn sync_secrets_missing(&self) -> bool {
        self.sync_engine().is_none() && self.secrets_state() == SecretsState::Missing
    }

    /// This library is set up to sync but this device's keys cannot be read yet (the device was not unlocked since
    /// it started): sync starts at the next `resume`. Known from the open, without asking the keystore.
    pub fn sync_secrets_unavailable(&self) -> bool {
        self.sync_engine().is_none() && self.secrets_state() == SecretsState::Unavailable
    }

    /// Starts sync when the keys could not be read at the open (the device was still locked) and can be now. The apps
    /// call it when they come back to the foreground, after `resume`.
    pub fn retry_sync_if_unavailable(self: &Arc<Self>) -> Result<()> {
        if self.sync_engine().is_some() || self.secrets_state() != SecretsState::Unavailable {
            return Ok(());
        }
        self.start_sync_if_set_up()?;
        self.notify(ChangeKind::Status, None);
        Ok(())
    }

    fn start_engine(self: &Arc<Self>, dir: PathBuf, cfg: SyncConfig) -> Result<()> {
        self.set_secrets_state(SecretsState::Readable);
        let _ = self.cache.set(DEVICE_NAME_KEY, cfg.device_name.as_bytes());
        self.hub.outbox_on.store(true, Ordering::SeqCst);
        self.name_own_position(&cfg.device_name)?;
        let engine = Engine::start(self, dir, cfg)?;
        let old = self
            .sync
            .inner
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .replace(Arc::clone(&engine));
        if let Some(old) = old {
            old.stop();
        }
        // The periodic worker may have tried before this engine was installed.
        // Kick off the first pass now.
        engine.run_blobs();
        self.notify(ChangeKind::Status, None);
        Ok(())
    }

    pub(crate) fn sync_engine(&self) -> Option<Arc<Engine>> {
        self.sync
            .inner
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .clone()
    }

    fn engine_or_err(&self) -> Result<Arc<Engine>> {
        self.sync_engine()
            .ok_or_else(|| Error::InvalidArgument("sync is off for this library".into()))
    }

    /// The sync status (SYN-12).
    pub fn sync_status(&self) -> SyncStatus {
        match self.sync_engine() {
            Some(engine) => engine.status(),
            // The server still comes from sync.json: only with one can the recovery code bring the library back.
            None if self.sync_secrets_missing() => SyncStatus {
                state: SyncState::Error,
                message: Some(Error::SecretsMissing.to_string()),
                server: self
                    .data_dir()
                    .and_then(|dir| SyncConfig::server_in_file(&dir)),
                ..transport::status_off()
            },
            // Waiting for the first unlock, not off: sync starts at the next resume. The server comes from sync.json
            // too, so the page names the way this library syncs, not "Same Wi-Fi only".
            None if self.sync_secrets_unavailable() => SyncStatus {
                state: SyncState::Offline,
                message: Some(Error::SecretsUnavailable.to_string()),
                server: self
                    .data_dir()
                    .and_then(|dir| SyncConfig::server_in_file(&dir)),
                ..transport::status_off()
            },
            None => transport::status_off(),
        }
    }

    /// Turns sync on for the first device of a library: makes the keys,
    /// the recovery code and the space, and uploads everything. Returns at
    /// once; registration and the upload run in the background (the status
    /// shows how far they are). `server_url` may carry an invite
    /// (`?invite=` or an `inkstead://server` link).
    pub fn enable_sync(
        self: &Arc<Self>,
        server_url: &str,
        device_name: &str,
        platform: &str,
    ) -> Result<SyncStatus> {
        platform_ok(platform)?;
        let dir = self.data_dir().ok_or_else(|| {
            Error::InvalidArgument("sync needs the app data folder (open_library_with)".into())
        })?;
        if let Some(engine) = self.sync_engine() {
            return Ok(engine.status());
        }
        // Set up already but not running (the keys are gone, the device is still locked, or the engine did not
        // start): new keys here would orphan the library on the server and the other devices (ADR 0002). The way
        // back is the recovery code, or turning sync off first.
        if SyncConfig::path(&dir).exists() {
            return Err(match SyncConfig::load(&dir) {
                Err(e @ (Error::SecretsMissing | Error::SecretsUnavailable)) => e,
                _ => Error::InvalidArgument(
                    "sync is already set up for this library on this device: turn it off first"
                        .into(),
                ),
            });
        }
        // An empty address (or "lan") means no server: the library syncs
        // over the local network and cloud folders only.
        let no_server = server_url.trim().is_empty() || server_url.trim() == "lan";
        let (url, invite) = if no_server {
            (String::new(), None)
        } else {
            let (url, invite) = split_invite(server_url);
            (http::normalize_server_url(&url)?, invite)
        };
        let mut shared = Shared {
            server_url: url,
            identity_seed: random::<32>().to_vec(),
            space_id: random::<16>().to_vec(),
            library_id: self.id().to_owned(),
            library_name: self.name().to_owned(),
            keys: Default::default(),
            recovery_secret: random::<28>().to_vec(),
        };
        shared.set_key(1, &random::<32>());
        let cfg = SyncConfig {
            shared,
            device_seed: random::<32>().to_vec(),
            box_seed: random::<32>().to_vec(),
            device_name: device_name.trim().to_owned(),
            platform: platform.to_owned(),
            registered: no_server,
            invite,
            created_ms: now_ms(),
        };
        cfg.save(&dir)?;
        self.cache.clear_outbox()?;
        self.cache.remove(engine::LAST_SEQ_KEY)?;
        // A device list from earlier keys (a sync turned off by an older version) is not this one's.
        self.cache.remove(engine::DEVICES_KEY)?;
        store::remove(&dir);
        if !no_server {
            // Without a server the mesh's baseline carries the full state.
            enqueue_everything(self)?;
        }
        self.start_engine(dir, cfg)?;
        Ok(self.sync_status())
    }

    /// Stops syncing on this device. The library and its files stay; the
    /// keys for this library are forgotten here.
    pub fn disable_sync(&self) -> Result<()> {
        let engine = self
            .sync
            .inner
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .take();
        if let Some(engine) = engine {
            engine.stop();
        }
        self.hub.outbox_on.store(false, Ordering::SeqCst);
        self.cache.clear_outbox()?;
        self.cache.remove(engine::LAST_SEQ_KEY)?;
        // The server's device list belongs to the keys forgotten here: kept, it
        // would show this device's old key as another device once sync is on
        // again, and adding a server would try to register it.
        self.cache.remove(engine::DEVICES_KEY)?;
        if let Some(dir) = self.data_dir() {
            SyncConfig::remove(&dir)?;
            store::remove(&dir);
            let _ = std::fs::remove_file(dir.join(cloud::CLOUD_FILE));
            if let Some(store) = crate::secrets::current() {
                store.remove(&crate::secrets::name("cloud", &dir));
            }
        }
        self.set_secrets_state(SecretsState::Readable);
        self.notify(ChangeKind::Status, None);
        Ok(())
    }

    /// An offer to add a device (SYN-06), valid for 5 minutes. The offer
    /// waits in the background; the new device joins with
    /// [`start_join`].
    pub fn pairing_offer(&self) -> Result<PairingOffer> {
        let engine = self.engine_or_err()?;
        if !engine.has_server() {
            return lan::pair::offer(&engine);
        }
        if !engine.config().registered {
            return Err(Error::Sync(
                "sync is still being set up; try again in a moment".into(),
            ));
        }
        pairing::offer(&engine)
    }

    /// The device waiting to be added after [`Library::pairing_offer`],
    /// if one answered. The observer hears `Status` when it comes and goes.
    pub fn pairing_request(&self) -> Option<PairingRequest> {
        self.sync_engine()?.pairing.request()
    }

    /// Adds the device of request `id` (it gets the library keys) or turns
    /// it away. `id` is the one of the [`PairingRequest`] the person saw.
    /// When that request was answered or ended, also when another one took
    /// its place, this changes nothing and returns an error;
    /// [`Library::pairing_state`] says what became of it.
    pub fn answer_pairing(&self, id: &str, accept: bool) -> Result<()> {
        self.engine_or_err()?.pairing.answer(id, accept)
    }

    /// What became of the request `id`, for example to say after an unlock
    /// that it ended meanwhile.
    pub fn pairing_state(&self, id: &str) -> PairingState {
        self.sync_engine()
            .map_or(PairingState::Unknown, |e| e.pairing.state(id))
    }

    /// The person's devices, as last read from the server.
    pub fn devices(&self) -> Vec<DeviceInfo> {
        match self.sync_engine() {
            Some(e) if !e.has_server() => e.mesh.devices(&e),
            Some(e) => e.devices(),
            None => Vec::new(),
        }
    }

    /// Detailed information for one paired device (SYN-07), including its
    /// deterministic fingerprint, join timestamp, transports, pending count and
    /// online status. Returns `None` when sync is off or `id` is unknown.
    pub fn device_details(&self, id: &str) -> Option<DeviceDetails> {
        self.sync_engine().and_then(|e| e.device_details(id))
    }

    /// Recent sync notices for Diagnostics › Recent notices (newest first, up
    /// to [`MAX_NOTICES`] from the last [`RETENTION_DAYS`] days).
    pub fn sync_notices(&self) -> Vec<SyncNotice> {
        notices::list(&self.cache)
    }

    /// Clears all stored recent sync notices for this library.
    pub fn clear_sync_notices(&self) -> Result<()> {
        notices::clear(&self.cache)?;
        self.notify(ChangeKind::Status, None);
        Ok(())
    }

    /// Test hook: records a sync notice directly for Diagnostics tests.
    #[doc(hidden)]
    pub fn record_sync_notice_for_test(
        &self,
        level: SyncNoticeLevel,
        code: &str,
        message: &str,
        detail: Option<&str>,
    ) -> Result<SyncNotice> {
        let notice = notices::record(&self.cache, level, code, message, detail)?;
        self.notify(ChangeKind::Status, None);
        Ok(notice)
    }

    /// Moves a synced library to another inkstead-sync server (SYN-27) while
    /// keeping all local notes, CRDT history, vault keys and sync keys intact.
    ///
    /// Fails closed before changing local config or stopping the current sync
    /// engine if the target URL is invalid, sync is off/misconfigured, this
    /// person is not the library owner, or registration on the new server fails.
    /// Waits for the network: call it off the main thread.
    pub fn move_sync_server(
        self: &Arc<Self>,
        server_url: &str,
        invite_token: Option<&str>,
        delete_from_old_server: bool,
    ) -> Result<MoveServerResult> {
        let dir = self.data_dir().ok_or_else(|| {
            Error::InvalidArgument("sync needs the app data folder (open_library_with)".into())
        })?;
        if self.sync_secrets_missing() {
            return Err(Error::SecretsMissing);
        }
        if self.sync_secrets_unavailable() {
            return Err(Error::SecretsUnavailable);
        }
        let old_engine = self.engine_or_err()?;
        if old_engine.collab.is_non_owner() {
            return Err(Error::InvalidArgument(
                "only the owner of a shared library can move it to another server".into(),
            ));
        }

        let (raw_url, url_invite) = split_invite(server_url);
        let new_url = http::normalize_server_url(&raw_url)?;
        let invite = invite_token
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
            .or(url_invite);

        let old_cfg = old_engine.config();
        validate_config_for_move(&old_cfg)?;
        if old_cfg.shared.server_url == new_url {
            return Err(Error::InvalidArgument(
                "this library already syncs with that server".into(),
            ));
        }

        let new_api = Api::new(&new_url)?;
        let previous_server =
            (!old_cfg.shared.server_url.is_empty()).then(|| old_cfg.shared.server_url.clone());

        let me = old_cfg.device().public;
        let other_devices: Vec<roster::Member> = old_engine
            .mesh
            .active_members(&old_engine)
            .into_values()
            .filter(|m| m.device_pk != me && m.device_pk.len() == 32 && m.box_pk.len() == 32)
            .collect();

        let mut new_cfg = old_cfg.clone();
        new_cfg.shared.server_url = new_url.clone();
        new_cfg.invite = invite;
        new_cfg.registered = false;

        // Register person, space, devices, keyboxes and recovery bundle on the
        // new server BEFORE changing local config or stopping the old engine.
        if let Err(e) = runtime().block_on(register_moved(&new_api, &new_cfg, &other_devices)) {
            let _ = notices::record(
                &self.cache,
                SyncNoticeLevel::Error,
                "move_failed",
                "Moving sync to another server failed.",
                Some(&e.to_string()),
            );
            self.notify(ChangeKind::Status, None);
            return Err(e);
        }

        new_cfg.registered = true;
        new_cfg.invite = None;
        let unmovable_files = blobs::unmovable_paths(self);

        // Persist the updated config before stopping the old engine so a disk
        // failure never leaves the library half-migrated.
        new_cfg.save(&dir)?;

        // Stop the old engine before resetting server cursors and blob markers,
        // so background tasks on the old server cannot write stale state back.
        let taken = self
            .sync
            .inner
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .take();
        if let Some(engine) = taken {
            engine.stop();
            let _ = engine.mesh.store.remove_prefix(blobs::ON_SERVER_PREFIX);
            drop(engine);
        }
        drop(old_engine);

        self.cache.clear_outbox()?;
        self.cache.remove(engine::LAST_SEQ_KEY)?;
        self.cache.remove(engine::DEVICES_KEY)?;
        enqueue_everything(self)?;

        self.start_engine(dir, new_cfg)?;

        let _ = notices::record(
            &self.cache,
            SyncNoticeLevel::Info,
            "server_moved",
            "Moved sync to another server.",
            Some(&new_url),
        );
        if !unmovable_files.is_empty() {
            let _ = notices::record(
                &self.cache,
                SyncNoticeLevel::Warning,
                "move_missing_files",
                &format!(
                    "{} file(s) were not on this device and could not be uploaded to the new server.",
                    unmovable_files.len()
                ),
                None,
            );
        }

        let mut old_server_deleted = false;
        let mut old_server_delete_error = None;
        if delete_from_old_server && let Some(old_url) = &previous_server {
            match runtime().block_on(delete_server_data(old_url, &old_cfg)) {
                Ok(()) => {
                    old_server_deleted = true;
                    let _ = notices::record(
                        &self.cache,
                        SyncNoticeLevel::Info,
                        "old_server_deleted",
                        "Deleted library data from the previous sync server.",
                        Some(old_url),
                    );
                }
                Err(e) => {
                    let msg = e.to_string();
                    old_server_delete_error = Some(msg.clone());
                    let _ = notices::record(
                        &self.cache,
                        SyncNoticeLevel::Warning,
                        "old_server_delete_failed",
                        "Could not delete library data from the previous sync server.",
                        Some(&msg),
                    );
                }
            }
        }

        self.notify(ChangeKind::Status, None);
        Ok(MoveServerResult {
            previous_server,
            new_server: new_url,
            unmovable_files,
            old_server_deleted,
            old_server_delete_error,
            status: self.sync_status(),
        })
    }

    /// Deletes this library's space and recovery bundle from a previous sync
    /// server after moving (SYN-27 step 6). Refuses to delete the current
    /// active server. Waits for the network: call it off the main thread.
    pub fn delete_old_sync_server(&self, old_server_url: &str) -> Result<()> {
        let engine = self.engine_or_err()?;
        let (raw_url, _) = split_invite(old_server_url);
        let old_url = http::normalize_server_url(&raw_url)?;
        let cfg = engine.config();
        validate_config_for_move(&cfg)?;
        if cfg.shared.server_url == old_url {
            return Err(Error::InvalidArgument(
                "cannot delete data from the current sync server".into(),
            ));
        }
        match runtime().block_on(delete_server_data(&old_url, &cfg)) {
            Ok(()) => {
                let _ = notices::record(
                    &self.cache,
                    SyncNoticeLevel::Info,
                    "old_server_deleted",
                    "Deleted library data from the previous sync server.",
                    Some(&old_url),
                );
                self.notify(ChangeKind::Status, None);
                Ok(())
            }
            Err(e) => {
                let _ = notices::record(
                    &self.cache,
                    SyncNoticeLevel::Warning,
                    "old_server_delete_failed",
                    "Could not delete library data from the previous sync server.",
                    Some(&e.to_string()),
                );
                self.notify(ChangeKind::Status, None);
                Err(e)
            }
        }
    }

    /// Removes a device from sync and rotates the library key (SYN-08).
    /// Runs in the background; the status reports a failure.
    pub fn revoke_device(&self, id: &str) -> Result<()> {
        let engine = self.engine_or_err()?;
        let device_pk = crate::util::b64_decode(id)
            .filter(|b| b.len() == 32)
            .ok_or_else(|| Error::InvalidArgument(format!("{id:?} is not a device id")))?;
        if device_pk == engine.config().device().public {
            return Err(Error::InvalidArgument(
                "this device can't remove itself; turn sync off instead".into(),
            ));
        }
        if !engine.has_server() {
            return engine.mesh.revoke(&engine, &device_pk);
        }
        let task = Arc::clone(&engine);
        runtime().spawn(async move {
            if let Err(e) = revoke(&task, &device_pk).await {
                let state = task.status().state;
                task.set_state_message(state, Some(format!("Removing the device failed: {e}")));
            }
        });
        Ok(())
    }

    /// The recovery code (SYN-08): 12 groups of 4 characters.
    pub fn recovery_code(&self) -> Result<String> {
        let engine = self.engine_or_err()?;
        let secret = engine
            .config()
            .shared
            .recovery_secret()
            .ok_or_else(|| Error::Sync("no recovery code".into()))?;
        Ok(crypto::recovery_code(&secret))
    }

    /// The apps report network changes here.
    pub fn set_online(&self, online: bool) {
        if let Some(engine) = self.sync_engine() {
            engine.set_online(online);
        }
    }

    /// The app went to the background: the connection closes and files
    /// still behind are written.
    pub fn pause(&self) -> Result<()> {
        if let Some(engine) = self.sync_engine() {
            engine.set_paused(true);
            mesh::set_paused(&engine, true);
        }
        let _guard = self.lock_tree();
        self.write_dirty()?;
        if self.log().vault().is_unlocked()
            && self
                .log()
                .needs_reseal_except(&self.log().migration_pending())?
        {
            let resealed = self.reseal_log();
            self.index_scrub();
            self.cache.scrub()?;
            resealed?;
        } else {
            self.compact_if_needed()?;
        }
        Ok(())
    }

    /// Compacts this device's log when it has grown (SYN-03).
    pub(crate) fn compact_if_needed(&self) -> Result<usize> {
        let stats = self.log().stats()?;
        if stats.own_records < 2_000 && stats.own_segment_bytes < 16 * 1024 * 1024 {
            return Ok(0);
        }
        self.compact_log()
    }

    /// Compacts this device's log now: every document's records become one.
    /// The texts of pruned versions (ORG-12) are left out.
    pub fn compact_log(&self) -> Result<usize> {
        let drop = crate::history::pruned_docs(self.log())?;
        self.log().compact(&drop)
    }

    /// The app came back: the folder is read again for changes made
    /// outside Inkstead (SYN-02), and sync reconnects.
    pub fn resume(&self) -> Result<()> {
        self.ingest_shared_log()?;
        {
            let _guard = self.lock_tree();
            self.write_dirty()?;
            self.reconcile_locked(true, &Default::default())?;
        }
        if let Some(engine) = self.sync_engine() {
            engine.set_paused(false);
            mesh::set_paused(&engine, false);
            engine.sync_now();
        }
        Ok(())
    }

    /// Connects now instead of waiting for the next retry.
    pub fn sync_now(&self) {
        if let Some(engine) = self.sync_engine() {
            engine.sync_now();
            engine.run_blobs();
        }
    }

    /// Sets the blob of a file item.
    #[cfg_attr(not(test), allow(dead_code))]
    pub(crate) fn set_blob(
        &self,
        id: &crate::ids::ItemId,
        blob: &crate::manifest::BlobRef,
    ) -> Result<()> {
        let _guard = self.lock_tree();
        self.manifest
            .set_blob(id, Some(blob), crate::crdt::origin::LOCAL_UI);
        self.commit_manifest()
    }

    /// Sets the blobs of file items (their content's ids), in one change.
    pub(crate) fn set_blobs(
        &self,
        refs: &[(crate::ids::ItemId, crate::manifest::BlobRef)],
    ) -> Result<()> {
        let _guard = self.lock_tree();
        let tree = self.tree();
        let mut changed = false;
        for (id, blob) in refs {
            // Skip items that got one meanwhile or are gone.
            if tree.entry(id).is_none_or(|e| e.blob.is_some()) {
                continue;
            }
            changed |= self
                .manifest
                .set_blob(id, Some(blob), crate::crdt::origin::LOCAL_UI);
        }
        if changed {
            self.commit_manifest()?;
        }
        Ok(())
    }

    /// Every notebook that is not in the trash, with its folder and the
    /// blob references of its assets (SYN-18 for PAG-17 and PAG-18).
    pub(crate) fn notebook_assets(&self) -> Vec<NotebookAssets> {
        let tree = self.tree();
        let mut out = Vec::new();
        for (id, path) in &tree.paths {
            let Some(entry) = tree.entry(id) else {
                continue;
            };
            if entry.kind != ItemKind::Notebook || entry.trashed_at.is_some() {
                continue;
            }
            out.push(NotebookAssets {
                item: id.clone(),
                path: path.clone(),
                dir: crate::paths::fs_path(self.root(), path),
                refs: self.manifest.assets(id),
                gone: self.manifest.gone_assets(id),
            });
        }
        out
    }

    /// Sets the blob references of a notebook's assets, in one change.
    pub(crate) fn set_asset_refs(
        &self,
        id: &crate::ids::ItemId,
        refs: &[(String, crate::manifest::BlobRef)],
    ) -> Result<()> {
        if refs.is_empty() {
            return Ok(());
        }
        let _guard = self.lock_tree();
        if self
            .manifest
            .set_assets(id, refs, crate::crdt::origin::LOCAL_UI)
        {
            self.commit_manifest()?;
        }
        Ok(())
    }

    /// Writes the tree again (after blobs arrived). The arrived files are
    /// copied into place before the tree lock is taken.
    pub(crate) fn write_tree(&self) -> Result<()> {
        let _one = self.writing_tree.lock().unwrap_or_else(|e| e.into_inner());
        let staged = self.stage_blobs();
        let result = crate::materialize::with_large_copies(|| {
            let _guard = self.lock_tree();
            let report = self.reconcile_locked(false, &Default::default())?;
            for rel in &report.documents {
                crate::document::source_arrived(self, rel);
            }
            Ok(())
        });
        self.drop_staged(&staged);
        result
    }

    /// Test hook: waits until sync has caught up (first catch-up done and
    /// the outbox empty), at most `timeout_ms`.
    #[doc(hidden)]
    pub fn wait_synced_for_test(&self, timeout_ms: u64) -> bool {
        let Some(engine) = self.sync_engine() else {
            return false;
        };
        let deadline = std::time::Instant::now() + Duration::from_millis(timeout_ms);
        let live = runtime().block_on(engine.wait_live(Duration::from_millis(timeout_ms)));
        if !live {
            return false;
        }
        while std::time::Instant::now() < deadline {
            if self.cache.outbox_len() == 0 {
                return true;
            }
            std::thread::sleep(Duration::from_millis(20));
        }
        false
    }
}

fn validate_config_for_move(cfg: &SyncConfig) -> Result<()> {
    let epoch = cfg.shared.current_epoch();
    if cfg.shared.identity_seed.len() != 32
        || cfg.shared.space_id.len() != 16
        || cfg.device_seed.len() != 32
        || cfg.box_seed.len() != 32
        || epoch == 0
        || cfg.shared.key(epoch).is_none()
    {
        return Err(Error::Sync(
            "sync configuration is incomplete and cannot be moved".into(),
        ));
    }
    Ok(())
}

fn is_transport_failure(err: &Error) -> bool {
    matches!(err, Error::Sync(m) if m.starts_with("cannot reach") || m.starts_with("the connection broke"))
}

/// Registers the person, this device, the space, active peer devices, keyboxes
/// and recovery bundle on the target server (SYN-27). Idempotent: succeeds
/// cleanly when another device of the same person already moved the library
/// there.
async fn register_moved(
    api: &Api,
    cfg: &SyncConfig,
    other_devices: &[roster::Member],
) -> Result<()> {
    let device = cfg.device();
    let identity = cfg.shared.identity();
    let meta_key = person_meta_key(&cfg.shared.identity_seed());

    let token = match api.login(&device).await {
        Ok((tok, exp)) => {
            api.set_token(tok.clone(), exp);
            tok
        }
        Err(e) if is_transport_failure(&e) => return Err(e),
        Err(_) => match api.login(&identity).await {
            Ok((id_token, _)) => {
                let list = api.device_list(&id_token, &identity.public).await?;
                if !list.is_active(&device.public) {
                    let meta = seal_meta(&meta_key, &cfg.device_name, &cfg.platform)?;
                    api.append_device_entry(
                        &id_token,
                        &identity,
                        &list,
                        DeviceAction::Add,
                        &device.public,
                        &cfg.boxes().public,
                        meta,
                    )
                    .await?;
                }
                api.device_token(&device).await?
            }
            Err(e) if is_transport_failure(&e) => return Err(e),
            Err(_) => register_person(api, cfg, None).await?,
        },
    };

    let space_path = format!("/v1/spaces/{}", b64_encode(&cfg.shared.space_id));
    if api
        .json(Method::GET, &space_path, Some(&token), None)
        .await
        .is_err()
    {
        let member = MembershipEntry {
            idx: 0,
            prev_hash: Vec::new(),
            action: MemberAction::Add as i32,
            person_id: identity.public.to_vec(),
            role: Role::Owner as i32,
            at_ms: cfg.created_ms,
            signer: identity.public.to_vec(),
        };
        let member_bytes = member.encode_to_vec();
        api.json(
            Method::POST,
            "/v1/spaces",
            Some(&token),
            Some(json!({
                "space_id": b64_encode(&cfg.shared.space_id),
                "kind": "library",
                "membership": {
                    "entry": b64_encode(&member_bytes),
                    "sig": b64_encode(&identity.sign(&membership_entry_signing_bytes(&member_bytes))),
                },
            })),
        )
        .await?;
    }

    for epoch in cfg.shared.keys.keys() {
        if let Some(key) = cfg.shared.key(*epoch) {
            let sealed = seal(&key, &cfg.boxes().public)?;
            api.put_keybox(
                &token,
                &cfg.shared.space_id,
                &device.public,
                *epoch,
                &sealed,
            )
            .await?;
        }
    }

    if !other_devices.is_empty() {
        let mut list = api.device_list(&token, &identity.public).await?;
        for m in other_devices {
            if !list.is_active(&m.device_pk) {
                api.append_device_entry(
                    &token,
                    &identity,
                    &list,
                    DeviceAction::Add,
                    &m.device_pk,
                    &m.box_pk,
                    m.sealed_meta.clone(),
                )
                .await?;
                list = api.device_list(&token, &identity.public).await?;
            }
            for epoch in cfg.shared.keys.keys() {
                if let Some(key) = cfg.shared.key(*epoch) {
                    let sealed = seal(&key, &m.box_pk)?;
                    api.put_keybox(&token, &cfg.shared.space_id, &m.device_pk, *epoch, &sealed)
                        .await?;
                }
            }
        }
    }

    if cfg.shared.recovery_secret().is_some() {
        upload_recovery(api, &token, &cfg.shared).await?;
    }
    Ok(())
}

/// Deletes this library's space and recovery bundle from a previous server.
async fn delete_server_data(old_server_url: &str, cfg: &SyncConfig) -> Result<()> {
    let api = Api::new(old_server_url)?;
    let token = api.device_token(&cfg.device()).await?;
    api.delete_if_present(
        &format!("/v1/spaces/{}", b64_encode(&cfg.shared.space_id)),
        &token,
    )
    .await?;
    if let Some(secret) = cfg.shared.recovery_secret() {
        let (rid, _) = recovery_keys(&secret);
        api.delete_if_present(&format!("/v1/recovery/{}", b64_encode(&rid)), &token)
            .await?;
    }
    Ok(())
}

async fn revoke(engine: &Arc<Engine>, device_pk: &[u8]) -> Result<()> {
    let cfg = engine.config();
    let token = engine.api.device_token(&cfg.device()).await?;
    let list = engine.refresh_devices().await?;
    if !list.is_active(device_pk) {
        return Ok(());
    }
    engine
        .api
        .append_device_entry(
            &token,
            &cfg.shared.identity(),
            &list,
            DeviceAction::Remove,
            device_pk,
            &[],
            Vec::new(),
        )
        .await?;
    // A new key for the devices that remain, other people's included
    // (docs/collaboration.md 9).
    engine.refresh_devices().await?;
    let _ = collab::refresh_members(engine).await;
    collab::rotate_key(engine).await
}

/// Prepares `target_dir` for a library that comes from another device:
/// `library.json` with the library's id and name.
fn prepare_target(target: &Path, shared: &Shared) -> Result<()> {
    let hidden = target.join(INKSTEAD_DIR);
    let path = hidden.join(LIBRARY_FILE);
    if let Ok(bytes) = std::fs::read(&path) {
        let info: crate::library::LibraryInfo =
            serde_json::from_slice(&bytes).map_err(|source| Error::Json {
                path: path.clone(),
                source,
            })?;
        if info.id != shared.library_id {
            return Err(Error::InvalidArgument(
                "this folder already holds another library; choose an empty folder".into(),
            ));
        }
        return Ok(());
    }
    std::fs::create_dir_all(&hidden).map_err(|source| Error::Io {
        path: hidden.clone(),
        source,
    })?;
    let info = json!({
        "id": shared.library_id,
        "name": shared.library_name,
        "format": crate::library::LIBRARY_FORMAT,
        "created": crate::util::rfc3339_utc(now_ms()),
    });
    crate::util::write_atomic(&path, crate::util::to_pretty_json(&info).as_bytes())
}

/// Opens the joined library and waits until the manifest is in.
fn finish_join(target_dir: &str, app_data_dir: &str, cfg: SyncConfig) -> Result<Arc<Library>> {
    // The id came from the other device (or the recovery bundle) and becomes a path.
    // An id already used on this device by another library folder is refused too.
    let data_dir = crate::library::claim_library_data(
        Path::new(app_data_dir),
        &cfg.shared.library_id,
        Path::new(target_dir),
    )?;
    let target = PathBuf::from(target_dir);
    std::fs::create_dir_all(&target).map_err(|source| Error::Io {
        path: target.clone(),
        source,
    })?;
    prepare_target(&target, &cfg.shared)?;
    let app_data = PathBuf::from(app_data_dir);
    cfg.save(&data_dir)?;
    let lib = Library::open_shared(
        &target,
        OpenOptions {
            device_id: None,
            app_data_dir: Some(app_data),
            ..Default::default()
        },
    )?;
    if let Some(engine) = lib.sync_engine() {
        let live = runtime().block_on(engine.wait_live(Duration::from_secs(60)));
        if !live {
            // Content keeps arriving; the status shows the problem.
            let _ = live;
        }
    }
    Ok(lib)
}

/// A join that waits for the other device's user (SYN-06): show
/// [`JoinPending::confirm_code`], then call [`JoinPending::finish`].
pub struct JoinPending {
    confirm_code: String,
    state: Mutex<Option<JoinState>>,
    /// Ends a `finish` that is waiting; a permit stays for a later one.
    cancelled: tokio::sync::Notify,
}

/// How a new device is joining.
enum Joining {
    Server(Box<pairing::Joining>),
    Lan(lan::pair::LanJoin),
    Cloud(cloud::CloudJoin),
}

struct JoinState {
    joining: Joining,
    device_seed: [u8; 32],
    box_seed: [u8; 32],
    device_name: String,
    platform: String,
    target_dir: String,
    app_data_dir: String,
}

impl JoinPending {
    /// The 6 digits the other device shows too.
    pub fn confirm_code(&self) -> String {
        self.confirm_code.clone()
    }

    /// Waits until the other device added this one, then opens the library
    /// in `target_dir`. Returns once the folder tree is in; the content
    /// keeps arriving in the background. Blocks: call it off the main
    /// thread. Works once.
    pub fn finish(&self) -> Result<Arc<Library>> {
        let state = self
            .state
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .take()
            .ok_or_else(|| Error::InvalidArgument("this join was finished or cancelled".into()))?;
        let boxes = BoxKey::from_seed(&state.box_seed);
        // Cancelling drops the pairing channel, so the other device stops
        // asking.
        let finished = runtime().block_on(async {
            let joined = async {
                match state.joining {
                    Joining::Server(j) => pairing::finish_join(*j, &boxes)
                        .await
                        .map(|s| (s, Joined::Server)),
                    Joining::Lan(j) => j.finish(&boxes).await.map(|(s, a)| (s, Joined::Lan(a))),
                    Joining::Cloud(j) => j
                        .finish(&boxes)
                        .await
                        .map(|c| (c.shared, Joined::Cloud(Box::new(c.account)))),
                }
            };
            tokio::select! {
                joined = joined => joined,
                _ = self.cancelled.notified() => Err(Error::Sync("Pairing was cancelled.".into())),
            }
        })?;
        let (shared, joined) = finished;
        let data_dir = crate::library::claim_library_data(
            Path::new(&state.app_data_dir),
            &shared.library_id,
            Path::new(&state.target_dir),
        )?;
        match joined {
            Joined::Server => {}
            Joined::Lan(address) => {
                // The device that added this one is tried first.
                store::Store::open(&data_dir)?
                    .set(lan::HINTS_KEY, json!([address]).to_string().as_bytes())?;
            }
            Joined::Cloud(account) => cloud::save_joined_account(&data_dir, *account)?,
        }
        let cfg = SyncConfig {
            shared,
            device_seed: state.device_seed.to_vec(),
            box_seed: state.box_seed.to_vec(),
            device_name: state.device_name.trim().to_owned(),
            platform: state.platform,
            registered: true,
            invite: None,
            created_ms: now_ms(),
        };
        finish_join(&state.target_dir, &state.app_data_dir, cfg)
    }

    /// Gives up, also while [`JoinPending::finish`] waits; the other device
    /// sees the new one leave.
    pub fn cancel(&self) {
        drop(self.state.lock().unwrap_or_else(|e| e.into_inner()).take());
        self.cancelled.notify_one();
    }
}

/// What a finished join leaves besides the keys.
enum Joined {
    Server,
    Lan(String),
    Cloud(Box<cloud::AccountConfig>),
}

/// Starts joining a library from another device (SYN-06), with the QR
/// payload, the typed code or the six words (then `server_url` is
/// needed). Sends this device's keys and returns the code to compare; see
/// [`JoinPending`]. Wrong words fail with a message saying so; the person
/// can type them again while the other device has tries left.
/// Waits for the network: call it off the main thread.
pub fn start_join(
    offer: &str,
    server_url: Option<&str>,
    target_dir: &str,
    app_data_dir: &str,
    device_name: &str,
    platform: &str,
) -> Result<JoinPending> {
    platform_ok(platform)?;
    let name = device_name.trim();
    if name.is_empty() {
        return Err(Error::InvalidArgument("give this device a name".into()));
    }
    let parsed = pairing::parse_offer(offer, server_url)?;
    let device_seed: [u8; 32] = random();
    let box_seed: [u8; 32] = random();
    let device = SignKey::from_seed(&device_seed);
    let boxes = BoxKey::from_seed(&box_seed);
    let joining = if parsed.server_url == "lan" {
        // A library without a server: the QR code names the other
        // device's addresses (SYN-09).
        Joining::Lan(runtime().block_on(lan::pair::start(
            offer,
            parsed.pair_id,
            parsed.secret,
            &device,
            &boxes,
            name,
            platform,
        ))?)
    } else if let Some(words) = &parsed.words {
        Joining::Server(Box::new(runtime().block_on(pairing::start_join_words(
            words,
            &parsed.server_url,
            &device,
            &boxes,
            name,
            platform,
        ))?))
    } else {
        Joining::Server(Box::new(runtime().block_on(pairing::start_join(
            &parsed, &device, &boxes, name, platform,
        ))?))
    };
    let confirm_code = match &joining {
        Joining::Server(j) => j.confirm_code.clone(),
        Joining::Lan(j) => j.confirm_code.clone(),
        Joining::Cloud(j) => j.confirm_code.clone(),
    };
    Ok(JoinPending {
        confirm_code,
        state: Mutex::new(Some(JoinState {
            joining,
            device_seed,
            box_seed,
            device_name: name.to_owned(),
            platform: platform.to_owned(),
            target_dir: target_dir.to_owned(),
            app_data_dir: app_data_dir.to_owned(),
        })),
        cancelled: tokio::sync::Notify::new(),
    })
}

/// Starts joining a library through a cloud folder (SYN-29): after
/// [`cloud_auth_start_for_join`] and the sign-in, pass the redirect URL.
/// Leaves a join request that the library's other devices show through
/// [`Library::pairing_request`]; then the same [`JoinPending`] flow.
/// Waits for the network: call it off the main thread.
#[allow(clippy::too_many_arguments)]
pub fn start_join_from_cloud(
    provider: transport::CloudProvider,
    client_id: &str,
    redirect_url: &str,
    target_dir: &str,
    app_data_dir: &str,
    device_name: &str,
    platform: &str,
) -> Result<JoinPending> {
    platform_ok(platform)?;
    let name = device_name.trim();
    if name.is_empty() {
        return Err(Error::InvalidArgument("give this device a name".into()));
    }
    let device_seed: [u8; 32] = random();
    let box_seed: [u8; 32] = random();
    let device = SignKey::from_seed(&device_seed);
    let boxes = BoxKey::from_seed(&box_seed);
    let joining = runtime().block_on(cloud::start_join(
        provider,
        client_id,
        redirect_url,
        &device,
        &boxes,
        name,
        platform,
    ))?;
    Ok(JoinPending {
        confirm_code: joining.confirm_code.clone(),
        state: Mutex::new(Some(JoinState {
            joining: Joining::Cloud(joining),
            device_seed,
            box_seed,
            device_name: name.to_owned(),
            platform: platform.to_owned(),
            target_dir: target_dir.to_owned(),
            app_data_dir: app_data_dir.to_owned(),
        })),
        cancelled: tokio::sync::Notify::new(),
    })
}

/// Joins a library on a new device through a folder provider (iCloud,
/// M8): `folder` is the same folder the library's other devices sync
/// through (`<ubiquity container>/Sync`). Then the same [`JoinPending`]
/// flow as [`start_join_from_cloud`].
pub fn start_join_from_folder(
    provider: transport::CloudProvider,
    folder: &str,
    target_dir: &str,
    app_data_dir: &str,
    device_name: &str,
    platform: &str,
) -> Result<JoinPending> {
    platform_ok(platform)?;
    let name = device_name.trim();
    if name.is_empty() {
        return Err(Error::InvalidArgument("give this device a name".into()));
    }
    let device_seed: [u8; 32] = random();
    let box_seed: [u8; 32] = random();
    let device = SignKey::from_seed(&device_seed);
    let boxes = BoxKey::from_seed(&box_seed);
    let joining = runtime().block_on(cloud::start_folder_join(
        provider, folder, &device, &boxes, name, platform,
    ))?;
    Ok(JoinPending {
        confirm_code: joining.confirm_code.clone(),
        state: Mutex::new(Some(JoinState {
            joining: Joining::Cloud(joining),
            device_seed,
            box_seed,
            device_name: name.to_owned(),
            platform: platform.to_owned(),
            target_dir: target_dir.to_owned(),
            app_data_dir: app_data_dir.to_owned(),
        })),
        cancelled: tokio::sync::Notify::new(),
    })
}

/// Joins a library on a new device through folder sync over WebDAV
/// (SYN-19): the same server, user and app password as the library's
/// other devices use (each device may have its own app password). Then the
/// same [`JoinPending`] flow as [`start_join_from_cloud`]. Waits for the
/// network: call it off the main thread.
#[allow(clippy::too_many_arguments)]
pub fn start_join_from_webdav(
    url: &str,
    user: &str,
    password: &str,
    target_dir: &str,
    app_data_dir: &str,
    device_name: &str,
    platform: &str,
) -> Result<JoinPending> {
    platform_ok(platform)?;
    let name = device_name.trim();
    if name.is_empty() {
        return Err(Error::InvalidArgument("give this device a name".into()));
    }
    let device_seed: [u8; 32] = random();
    let box_seed: [u8; 32] = random();
    let device = SignKey::from_seed(&device_seed);
    let boxes = BoxKey::from_seed(&box_seed);
    let joining = runtime().block_on(cloud::start_webdav_join(
        url, user, password, &device, &boxes, name, platform,
    ))?;
    Ok(JoinPending {
        confirm_code: joining.confirm_code.clone(),
        state: Mutex::new(Some(JoinState {
            joining: Joining::Cloud(joining),
            device_seed,
            box_seed,
            device_name: name.to_owned(),
            platform: platform.to_owned(),
            target_dir: target_dir.to_owned(),
            app_data_dir: app_data_dir.to_owned(),
        })),
        cancelled: tokio::sync::Notify::new(),
    })
}

/// Recovers a library with its recovery code on a new device (SYN-08).
/// Waits for the network: call it off the main thread.
pub fn recover_library(
    recovery_code: &str,
    server_url: &str,
    target_dir: &str,
    app_data_dir: &str,
    device_name: &str,
    platform: &str,
) -> Result<Arc<Library>> {
    platform_ok(platform)?;
    let secret = crypto::parse_recovery_code(recovery_code).ok_or_else(|| {
        Error::InvalidArgument("this recovery code is not valid; check each group".into())
    })?;
    let (rid, key) = recovery_keys(&secret);
    let api = Api::new(&split_invite(server_url).0)?;
    let device_seed: [u8; 32] = random();
    let box_seed: [u8; 32] = random();
    let device = SignKey::from_seed(&device_seed);
    let boxes = BoxKey::from_seed(&box_seed);
    let shared = runtime().block_on(async {
        let (_, bundle) = api
            .bytes(
                Method::GET,
                &format!("/v1/recovery/{}", b64_encode(&rid)),
                None,
                None,
            )
            .await
            .map_err(|_| {
                Error::Sync("No library was found for this recovery code on this server.".into())
            })?;
        let json = crypto::decrypt(&key, &bundle, b"inkstead-recovery-v1")
            .map_err(|_| Error::Sync("The recovery data can't be opened with this code.".into()))?;
        let mut shared: Shared = serde_json::from_slice(&json)
            .map_err(|_| Error::Sync("The recovery data can't be read.".into()))?;
        shared.server_url = api.base.clone();
        // Add this device with the person's identity key.
        let identity = shared.identity();
        let (id_token, _) = api.login(&identity).await?;
        let list = api.device_list(&id_token, &identity.public).await?;
        let meta = seal_meta(
            &person_meta_key(&shared.identity_seed()),
            device_name,
            platform,
        )?;
        api.append_device_entry(
            &id_token,
            &identity,
            &list,
            DeviceAction::Add,
            &device.public,
            &boxes.public,
            meta,
        )
        .await?;
        let token = api.device_token(&device).await?;
        for epoch in shared.keys.keys() {
            if let Some(k) = shared.key(*epoch) {
                api.put_keybox(
                    &token,
                    &shared.space_id,
                    &device.public,
                    *epoch,
                    &seal(&k, &boxes.public)?,
                )
                .await?;
            }
        }
        Ok::<Shared, Error>(shared)
    })?;
    let cfg = SyncConfig {
        shared,
        device_seed: device_seed.to_vec(),
        box_seed: box_seed.to_vec(),
        device_name: device_name.trim().to_owned(),
        platform: platform.to_owned(),
        registered: true,
        invite: None,
        created_ms: now_ms(),
    };
    finish_join(target_dir, app_data_dir, cfg)
}

#[cfg(test)]
mod join_tests {
    use super::*;

    /// A library id from the other device (pairing, LAN, cloud join, recovery bundle) became a
    /// path before it was checked: `sync.json`, with the library's keys, was written wherever
    /// `../` pointed.
    #[test]
    fn a_library_id_from_the_other_device_must_be_a_plain_name() {
        let dir = tempfile::tempdir().unwrap();
        let app_data = dir.path().join("app");
        let target = dir.path().join("target");
        let cfg = SyncConfig {
            shared: Shared {
                server_url: "https://sync.example".into(),
                identity_seed: vec![1; 32],
                space_id: vec![2; 16],
                library_id: "../../escape".into(),
                library_name: "Joined".into(),
                keys: Default::default(),
                recovery_secret: vec![3; 28],
            },
            device_seed: vec![4; 32],
            box_seed: vec![5; 32],
            device_name: "Test".into(),
            platform: "test".into(),
            registered: false,
            invite: None,
            created_ms: 0,
        };
        let joined = finish_join(target.to_str().unwrap(), app_data.to_str().unwrap(), cfg);
        assert!(joined.is_err());
        assert!(
            !dir.path().join("escape").exists(),
            "nothing is written outside libraries/"
        );
    }

    /// A join whose library id a library on this device already has for another folder is
    /// refused before anything is written: it would take over that library's sync settings.
    #[test]
    fn a_join_into_an_id_in_use_here_is_refused() {
        let dir = tempfile::tempdir().unwrap();
        let app_data = dir.path().join("app");
        let mine = crate::Library::open_with(
            dir.path().join("Mine"),
            crate::OpenOptions {
                app_data_dir: Some(app_data.clone()),
                ..Default::default()
            },
        )
        .unwrap();
        let id = mine.id().to_owned();
        drop(mine);
        let cfg = SyncConfig {
            shared: Shared {
                server_url: "https://sync.example".into(),
                identity_seed: vec![1; 32],
                space_id: vec![2; 16],
                library_id: id.clone(),
                library_name: "Joined".into(),
                keys: Default::default(),
                recovery_secret: vec![3; 28],
            },
            device_seed: vec![4; 32],
            box_seed: vec![5; 32],
            device_name: "Test".into(),
            platform: "test".into(),
            registered: false,
            invite: None,
            created_ms: 0,
        };
        let target = dir.path().join("Joined");
        let joined = finish_join(target.to_str().unwrap(), app_data.to_str().unwrap(), cfg);
        assert!(joined.is_err());
        let data = app_data.join("libraries").join(&id);
        assert!(
            !SyncConfig::path(&data).exists(),
            "no sync settings were written"
        );
    }
}
