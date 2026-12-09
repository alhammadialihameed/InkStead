// SPDX-License-Identifier: GPL-3.0-or-later

//! Sync (M2b) for ArkTS: the same API as the UniFFI bindings. `joinLibrary`
//! and `recoverLibrary` return Promises (they wait for the network on a
//! worker thread); the observer is a thread-safe function, called on the
//! JS thread.

use std::sync::Arc;

use inkstead_core as core;
use napi_derive_ohos::napi;
use napi_ohos::threadsafe_function::{ThreadsafeFunction, ThreadsafeFunctionCallMode};
use napi_ohos::{Env, Error, Result, Status, Task, bindgen_prelude::AsyncTask};

use crate::{InkLibrary, to_js_error};

#[napi(string_enum = "lowercase")]
pub enum SyncState {
    Off,
    Connecting,
    Online,
    Offline,
    Error,
}

#[napi(object)]
pub struct SyncStatus {
    pub state: SyncState,
    pub server: Option<String>,
    pub pending: u32,
    pub last_synced_ms: i64,
    pub device_count: u32,
    pub message: Option<String>,
    pub transports: Vec<crate::transport::Transport>,
    pub lan_peers: u32,
    /// The device whose change arrived last ("Last change from …"): its
    /// key, as in `DeviceInfo.id`; `None` until one arrived.
    pub last_change_device: Option<String>,
    /// When that change arrived, Unix ms; 0 when never.
    pub last_change_ms: i64,
}

impl From<core::SyncStatus> for SyncStatus {
    fn from(s: core::SyncStatus) -> Self {
        SyncStatus {
            state: match s.state {
                core::SyncState::Off => SyncState::Off,
                core::SyncState::Connecting => SyncState::Connecting,
                core::SyncState::Online => SyncState::Online,
                core::SyncState::Offline => SyncState::Offline,
                core::SyncState::Error => SyncState::Error,
            },
            server: s.server,
            pending: s.pending,
            last_synced_ms: s.last_synced_ms,
            device_count: s.device_count,
            message: s.message,
            transports: s.transports.into_iter().map(Into::into).collect(),
            lan_peers: s.lan_peers,
            last_change_device: s.last_change_device,
            last_change_ms: s.last_change_ms,
        }
    }
}

#[napi(object)]
pub struct DeviceInfo {
    pub id: String,
    pub name: String,
    pub platform: String,
    pub last_seen_ms: i64,
    pub this_device: bool,
    pub fingerprint: String,
    pub joined_ms: i64,
}

#[napi(object)]
pub struct DeviceDetails {
    pub id: String,
    pub name: String,
    pub platform: String,
    pub last_seen_ms: i64,
    pub this_device: bool,
    pub fingerprint: String,
    pub joined_ms: i64,
    pub transports: Vec<crate::transport::Transport>,
    pub pending: u32,
    pub online: bool,
}

impl From<core::DeviceDetails> for DeviceDetails {
    fn from(d: core::DeviceDetails) -> Self {
        DeviceDetails {
            id: d.id,
            name: d.name,
            platform: d.platform,
            last_seen_ms: d.last_seen_ms,
            this_device: d.this_device,
            fingerprint: d.fingerprint,
            joined_ms: d.joined_ms,
            transports: d.transports.into_iter().map(Into::into).collect(),
            pending: d.pending,
            online: d.online,
        }
    }
}

#[napi(object)]
pub struct MoveServerResult {
    pub previous_server: Option<String>,
    pub new_server: String,
    pub unmovable_files: Vec<String>,
    pub old_server_deleted: bool,
    pub old_server_delete_error: Option<String>,
    pub status: SyncStatus,
}

impl From<core::MoveServerResult> for MoveServerResult {
    fn from(r: core::MoveServerResult) -> Self {
        MoveServerResult {
            previous_server: r.previous_server,
            new_server: r.new_server,
            unmovable_files: r.unmovable_files,
            old_server_deleted: r.old_server_deleted,
            old_server_delete_error: r.old_server_delete_error,
            status: r.status.into(),
        }
    }
}

#[napi(string_enum = "lowercase")]
pub enum SyncNoticeLevel {
    Info,
    Warning,
    Error,
}

#[napi(object)]
pub struct SyncNotice {
    pub id: i64,
    pub timestamp_ms: i64,
    pub level: SyncNoticeLevel,
    pub code: String,
    pub message: String,
    pub detail: Option<String>,
}

impl From<core::SyncNotice> for SyncNotice {
    fn from(n: core::SyncNotice) -> Self {
        SyncNotice {
            id: n.id as i64,
            timestamp_ms: n.timestamp_ms,
            level: match n.level {
                core::SyncNoticeLevel::Info => SyncNoticeLevel::Info,
                core::SyncNoticeLevel::Warning => SyncNoticeLevel::Warning,
                core::SyncNoticeLevel::Error => SyncNoticeLevel::Error,
            },
            code: n.code,
            message: n.message,
            detail: n.detail,
        }
    }
}

#[napi(object)]
pub struct PairingOffer {
    pub qr_payload: String,
    pub code: String,
    pub words: Vec<String>,
    pub expires_ms: i64,
}

/// A new device waiting to be added; its screen shows the same code.
#[napi(object)]
pub struct PairingRequest {
    /// Names this request in answerPairing; new for each request.
    pub id: String,
    pub device_name: String,
    pub platform: String,
    pub confirm_code: String,
}

#[napi(object)]
pub struct Handoff {
    pub path: String,
    pub page_id: Option<String>,
    pub device_name: String,
    pub at_ms: i64,
}

/// A text change from another device, in UTF-16 units.
#[napi(object)]
pub struct TextEdit {
    pub start: u32,
    pub len: u32,
    pub text: String,
}

#[napi(string_enum = "lowercase")]
pub enum ChangeKind {
    Tree,
    Document,
    Status,
    Settings,
    Handoff,
    Presence,
    Members,
}

#[napi(object)]
pub struct LibraryChange {
    pub kind: ChangeKind,
    pub path: Option<String>,
}

impl From<core::LibraryChange> for LibraryChange {
    fn from(c: core::LibraryChange) -> Self {
        LibraryChange {
            kind: match c.kind {
                core::ChangeKind::Tree => ChangeKind::Tree,
                core::ChangeKind::Document => ChangeKind::Document,
                core::ChangeKind::Status => ChangeKind::Status,
                core::ChangeKind::Settings => ChangeKind::Settings,
                core::ChangeKind::Handoff => ChangeKind::Handoff,
                core::ChangeKind::Presence => ChangeKind::Presence,
                core::ChangeKind::Members => ChangeKind::Members,
            },
            path: c.path,
        }
    }
}

/// `(change) => void`, called on the JS thread. Weak: it does not keep the
/// app alive.
type ObserverFn = ThreadsafeFunction<LibraryChange, (), LibraryChange, Status, false, true>;

pub(crate) fn invalid(e: impl std::fmt::Display) -> Error {
    Error::from_reason(e.to_string())
}

/// Opens a library with the app's private data folder (cache and sync
/// keys) and the app's device id (`null` keeps the one in the library).
#[napi]
pub fn open_library_with(
    path: String,
    app_data_dir: String,
    device_id: Option<String>,
) -> Result<InkLibrary> {
    let device_id = device_id
        .map(|id| core::DeviceId::parse(&id).map_err(invalid))
        .transpose()?;
    InkLibrary::open(
        path,
        core::OpenOptions {
            device_id,
            app_data_dir: Some(app_data_dir.into()),
            ..Default::default()
        },
    )
}

/// Runs a join or recovery on a worker thread.
pub struct OpenTask(Option<Box<dyn FnOnce() -> core::Result<Arc<core::Library>> + Send>>);

impl Task for OpenTask {
    type Output = Arc<core::Library>;
    type JsValue = InkLibrary;

    fn compute(&mut self) -> Result<Self::Output> {
        let run = self
            .0
            .take()
            .ok_or_else(|| Error::from_reason("already run"))?;
        run().map_err(to_js_error)
    }

    fn resolve(&mut self, _env: Env, output: Self::Output) -> Result<Self::JsValue> {
        Ok(InkLibrary::wrap(output))
    }
}

/// A join waiting for the other device's user: show `confirmCode()`, then
/// call `finish()`.
#[napi]
pub struct JoinPending {
    inner: Arc<core::JoinPending>,
}

#[napi]
impl JoinPending {
    #[napi]
    pub fn confirm_code(&self) -> String {
        self.inner.confirm_code()
    }

    /// Resolves once the other device added this one and the folder tree
    /// is in.
    #[napi(ts_return_type = "Promise<InkLibrary>")]
    pub fn finish(&self) -> AsyncTask<OpenTask> {
        let inner = Arc::clone(&self.inner);
        AsyncTask::new(OpenTask(Some(Box::new(move || inner.finish()))))
    }

    #[napi]
    pub fn cancel(&self) {
        self.inner.cancel();
    }
}

/// Runs `start_join` on a worker thread.
pub struct StartJoinTask(Option<Box<dyn FnOnce() -> core::Result<core::JoinPending> + Send>>);

impl StartJoinTask {
    pub(crate) fn new(run: Box<dyn FnOnce() -> core::Result<core::JoinPending> + Send>) -> Self {
        StartJoinTask(Some(run))
    }
}

impl Task for StartJoinTask {
    type Output = core::JoinPending;
    type JsValue = JoinPending;

    fn compute(&mut self) -> Result<Self::Output> {
        let run = self
            .0
            .take()
            .ok_or_else(|| Error::from_reason("already run"))?;
        run().map_err(to_js_error)
    }

    fn resolve(&mut self, _env: Env, output: Self::Output) -> Result<Self::JsValue> {
        Ok(JoinPending {
            inner: Arc::new(output),
        })
    }
}

/// Runs `move_sync_server` on a worker thread.
pub struct MoveServerTask(Option<Box<dyn FnOnce() -> core::Result<core::MoveServerResult> + Send>>);

impl Task for MoveServerTask {
    type Output = core::MoveServerResult;
    type JsValue = MoveServerResult;

    fn compute(&mut self) -> Result<Self::Output> {
        let run = self
            .0
            .take()
            .ok_or_else(|| Error::from_reason("already run"))?;
        run().map_err(to_js_error)
    }

    fn resolve(&mut self, _env: Env, output: Self::Output) -> Result<Self::JsValue> {
        Ok(output.into())
    }
}

/// Runs a network sync action returning `()` on a worker thread.
pub struct SyncUnitTask(Option<Box<dyn FnOnce() -> core::Result<()> + Send>>);

impl Task for SyncUnitTask {
    type Output = ();
    type JsValue = ();

    fn compute(&mut self) -> Result<Self::Output> {
        let run = self
            .0
            .take()
            .ok_or_else(|| Error::from_reason("already run"))?;
        run().map_err(to_js_error)
    }

    fn resolve(&mut self, _env: Env, _output: Self::Output) -> Result<Self::JsValue> {
        Ok(())
    }
}

/// Whether `word` is one of the six-word pairing words.
#[napi]
pub fn is_pairing_word(word: String) -> bool {
    core::is_pairing_word(&word)
}

/// Deterministic cryptographic fingerprint of a device's base64url public key
/// (SYN-07): 6 groups of 4 uppercase hex characters.
#[napi]
pub fn device_fingerprint(device_id: String) -> Result<String> {
    core::device_fingerprint(&device_id).map_err(to_js_error)
}

/// Starts joining a library from another device (QR payload, or the typed
/// code or six words with `serverUrl`). Resolves once this device's keys
/// are sent.
#[napi(ts_return_type = "Promise<JoinPending>")]
pub fn start_join(
    offer: String,
    server_url: Option<String>,
    target_dir: String,
    app_data_dir: String,
    device_name: String,
    platform: String,
) -> AsyncTask<StartJoinTask> {
    AsyncTask::new(StartJoinTask(Some(Box::new(move || {
        core::start_join(
            &offer,
            server_url.as_deref(),
            &target_dir,
            &app_data_dir,
            &device_name,
            &platform,
        )
    }))))
}

/// Brings a library back on a new device with its recovery code.
#[napi(ts_return_type = "Promise<InkLibrary>")]
pub fn recover_library(
    recovery_code: String,
    server_url: String,
    target_dir: String,
    app_data_dir: String,
    device_name: String,
    platform: String,
) -> AsyncTask<OpenTask> {
    AsyncTask::new(OpenTask(Some(Box::new(move || {
        core::recover_library(
            &recovery_code,
            &server_url,
            &target_dir,
            &app_data_dir,
            &device_name,
            &platform,
        )
    }))))
}

#[napi]
impl InkLibrary {
    /// Installs (or with `null` removes) the change observer.
    #[napi(ts_args_type = "observer: ((change: LibraryChange) => void) | null")]
    pub fn set_observer(&self, observer: Option<ObserverFn>) {
        let observer: Option<core::Observer> = observer.map(|f| {
            let f = Arc::new(f);
            Arc::new(move |change: core::LibraryChange| {
                f.call(change.into(), ThreadsafeFunctionCallMode::NonBlocking);
            }) as core::Observer
        });
        self.inner.set_observer(observer);
    }

    #[napi]
    pub fn sync_status(&self) -> SyncStatus {
        self.inner.sync_status().into()
    }

    #[napi]
    pub fn enable_sync(
        &self,
        server_url: String,
        device_name: String,
        platform: String,
    ) -> Result<SyncStatus> {
        self.inner
            .enable_sync(&server_url, &device_name, &platform)
            .map(Into::into)
            .map_err(to_js_error)
    }

    #[napi]
    pub fn disable_sync(&self) -> Result<()> {
        self.inner.disable_sync().map_err(to_js_error)
    }

    /// Moves a synced library to another inkstead-sync server (SYN-27) without
    /// losing local notes, CRDT history or encryption keys.
    #[napi(ts_return_type = "Promise<MoveServerResult>")]
    pub fn move_sync_server(
        &self,
        server_url: String,
        invite_token: Option<String>,
        delete_from_old_server: bool,
    ) -> AsyncTask<MoveServerTask> {
        let lib = Arc::clone(&self.inner);
        AsyncTask::new(MoveServerTask(Some(Box::new(move || {
            lib.move_sync_server(&server_url, invite_token.as_deref(), delete_from_old_server)
        }))))
    }

    /// Deletes this library's data from a previous sync server after moving
    /// (SYN-27). Refuses to delete the current active server.
    #[napi(ts_return_type = "Promise<void>")]
    pub fn delete_old_sync_server(&self, old_server_url: String) -> AsyncTask<SyncUnitTask> {
        let lib = Arc::clone(&self.inner);
        AsyncTask::new(SyncUnitTask(Some(Box::new(move || {
            lib.delete_old_sync_server(&old_server_url)
        }))))
    }

    #[napi]
    pub fn pairing_offer(&self) -> Result<PairingOffer> {
        self.inner
            .pairing_offer()
            .map(|o| PairingOffer {
                qr_payload: o.qr_payload,
                code: o.code,
                words: o.words,
                expires_ms: o.expires_ms,
            })
            .map_err(to_js_error)
    }

    /// The device waiting to be added after `pairingOffer()`, if one
    /// answered.
    #[napi]
    pub fn pairing_request(&self) -> Option<PairingRequest> {
        self.inner.pairing_request().map(|r| PairingRequest {
            id: r.id,
            device_name: r.device_name,
            platform: r.platform,
            confirm_code: r.confirm_code,
        })
    }

    /// Adds the device of request `id` (the one the person saw), or turns
    /// it away. An error that changes nothing when that request was
    /// answered or ended, also when another one took its place.
    #[napi]
    pub fn answer_pairing(&self, id: String, accept: bool) -> Result<()> {
        self.inner.answer_pairing(&id, accept).map_err(to_js_error)
    }

    /// What became of request `id`: `waiting`, `answered`, `withdrawn`,
    /// `expired` or `unknown`.
    #[napi]
    pub fn pairing_state(&self, id: String) -> String {
        match self.inner.pairing_state(&id) {
            core::PairingState::Waiting => "waiting",
            core::PairingState::Answered => "answered",
            core::PairingState::Withdrawn => "withdrawn",
            core::PairingState::Expired => "expired",
            core::PairingState::Unknown => "unknown",
        }
        .into()
    }

    #[napi]
    pub fn devices(&self) -> Vec<DeviceInfo> {
        self.inner
            .devices()
            .into_iter()
            .map(|d| DeviceInfo {
                id: d.id,
                name: d.name,
                platform: d.platform,
                last_seen_ms: d.last_seen_ms,
                this_device: d.this_device,
                fingerprint: d.fingerprint,
                joined_ms: d.joined_ms,
            })
            .collect()
    }

    #[napi]
    pub fn device_details(&self, id: String) -> Option<DeviceDetails> {
        self.inner.device_details(&id).map(Into::into)
    }

    #[napi]
    pub fn sync_notices(&self) -> Vec<SyncNotice> {
        self.inner
            .sync_notices()
            .into_iter()
            .map(Into::into)
            .collect()
    }

    #[napi]
    pub fn clear_sync_notices(&self) -> Result<()> {
        self.inner.clear_sync_notices().map_err(to_js_error)
    }

    #[napi]
    pub fn revoke_device(&self, id: String) -> Result<()> {
        self.inner.revoke_device(&id).map_err(to_js_error)
    }

    #[napi]
    pub fn recovery_code(&self) -> Result<String> {
        self.inner.recovery_code().map_err(to_js_error)
    }

    #[napi]
    pub fn set_online(&self, online: bool) {
        self.inner.set_online(online);
    }

    #[napi]
    pub fn pause(&self) -> Result<()> {
        self.inner.pause().map_err(to_js_error)
    }

    #[napi]
    pub fn resume(&self) -> Result<()> {
        self.inner.resume().map_err(to_js_error)?;
        // Keys that could not be read at the open (the device was still locked) may be readable now.
        self.inner.retry_sync_if_unavailable().map_err(to_js_error)
    }

    /// Set up to sync, but this device's keys are gone from the keystore (it was reset): Sync settings offers the
    /// recovery code (ADR 0002). New keys are never made.
    #[napi]
    pub fn sync_secrets_missing(&self) -> bool {
        self.inner.sync_secrets_missing()
    }

    /// Set up to sync, but the keys cannot be read until the device is unlocked: sync starts at the next `resume`.
    #[napi]
    pub fn sync_secrets_unavailable(&self) -> bool {
        self.inner.sync_secrets_unavailable()
    }

    #[napi]
    pub fn sync_now(&self) {
        self.inner.sync_now();
    }

    #[napi]
    pub fn setting(&self, key: String) -> Result<Option<String>> {
        self.inner.setting(&key).map_err(to_js_error)
    }

    #[napi]
    pub fn set_setting(&self, key: String, value: String) -> Result<()> {
        self.inner.set_setting(&key, &value).map_err(to_js_error)
    }

    #[napi]
    pub fn set_position(&self, path: String, page_id: Option<String>) -> Result<()> {
        self.inner
            .set_position(&path, page_id.as_deref())
            .map_err(to_js_error)
    }

    #[napi]
    pub fn handoff(&self) -> Result<Option<Handoff>> {
        self.inner
            .handoff()
            .map(|h| {
                h.map(|h| Handoff {
                    path: h.path,
                    page_id: h.page_id,
                    device_name: h.device_name,
                    at_ms: h.at_ms,
                })
            })
            .map_err(to_js_error)
    }
}
