// SPDX-License-Identifier: GPL-3.0-or-later

//! Sync (M2b): status, pairing, devices, recovery, synced settings,
//! handoff and the change observer. All waiting happens on the core's own
//! threads, except `start_join`, `JoinPending::finish` and
//! `recover_library`, which wait for the network: call them off the main
//! thread.

use std::sync::Arc;

use inkstead_core as core;

use crate::{InkLibrary, InksteadError};

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum SyncState {
    Off,
    Connecting,
    Online,
    Offline,
    Error,
}

impl From<core::SyncState> for SyncState {
    fn from(s: core::SyncState) -> Self {
        match s {
            core::SyncState::Off => SyncState::Off,
            core::SyncState::Connecting => SyncState::Connecting,
            core::SyncState::Online => SyncState::Online,
            core::SyncState::Offline => SyncState::Offline,
            core::SyncState::Error => SyncState::Error,
        }
    }
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct SyncStatus {
    pub state: SyncState,
    pub server: Option<String>,
    /// Local changes the server has not confirmed yet.
    pub pending: u32,
    /// Unix milliseconds, 0 when never.
    pub last_synced_ms: i64,
    pub device_count: u32,
    /// What went wrong, in English.
    pub message: Option<String>,
    /// The transports connected right now.
    pub transports: Vec<crate::transport::Transport>,
    /// Devices connected over the local network.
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
            state: s.state.into(),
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

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct DeviceInfo {
    pub id: String,
    pub name: String,
    /// `ios`, `ipados`, `android` or `harmonyos`.
    pub platform: String,
    pub last_seen_ms: i64,
    pub this_device: bool,
    /// Deterministic cryptographic fingerprint of the device public key
    /// (SYN-07): 6 groups of 4 uppercase hex characters.
    pub fingerprint: String,
    /// Unix milliseconds when this device joined sync; 0 when unknown.
    pub joined_ms: i64,
}

impl From<core::DeviceInfo> for DeviceInfo {
    fn from(d: core::DeviceInfo) -> Self {
        DeviceInfo {
            id: d.id,
            name: d.name,
            platform: d.platform,
            last_seen_ms: d.last_seen_ms,
            this_device: d.this_device,
            fingerprint: d.fingerprint,
            joined_ms: d.joined_ms,
        }
    }
}

/// Detailed view of one paired device (SYN-07).
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct DeviceDetails {
    pub id: String,
    pub name: String,
    /// `ios`, `ipados`, `android` or `harmonyos`.
    pub platform: String,
    pub last_seen_ms: i64,
    pub this_device: bool,
    /// Deterministic cryptographic fingerprint of the device public key:
    /// 6 groups of 4 uppercase hex characters.
    pub fingerprint: String,
    /// Unix milliseconds when this device joined sync; 0 when unknown.
    pub joined_ms: i64,
    /// Transports this device syncs through.
    pub transports: Vec<crate::transport::Transport>,
    /// Local changes waiting to upload (for this device; 0 for remote peers).
    pub pending: u32,
    /// Whether this device is currently connected or recently seen.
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

/// Outcome of moving a synced library to another inkstead-sync server (SYN-27).
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct MoveServerResult {
    pub previous_server: Option<String>,
    pub new_server: String,
    /// Library-relative paths of files not present locally that could not be
    /// uploaded to the new server from this device.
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

/// Severity of a recent sync notice shown in Diagnostics.
#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum SyncNoticeLevel {
    Info,
    Warning,
    Error,
}

impl From<core::SyncNoticeLevel> for SyncNoticeLevel {
    fn from(l: core::SyncNoticeLevel) -> Self {
        match l {
            core::SyncNoticeLevel::Info => SyncNoticeLevel::Info,
            core::SyncNoticeLevel::Warning => SyncNoticeLevel::Warning,
            core::SyncNoticeLevel::Error => SyncNoticeLevel::Error,
        }
    }
}

/// One recent sync notice shown in Diagnostics › Recent notices.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct SyncNotice {
    pub id: u64,
    pub timestamp_ms: i64,
    pub level: SyncNoticeLevel,
    pub code: String,
    pub message: String,
    pub detail: Option<String>,
}

impl From<core::SyncNotice> for SyncNotice {
    fn from(n: core::SyncNotice) -> Self {
        SyncNotice {
            id: n.id,
            timestamp_ms: n.timestamp_ms,
            level: n.level.into(),
            code: n.code,
            message: n.message,
            detail: n.detail,
        }
    }
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct PairingOffer {
    /// Show as a QR code.
    pub qr_payload: String,
    /// The same offer to type on the other device.
    pub code: String,
    /// Six words for a device without a camera (SYN-06 step 10), in this
    /// order; empty for a library without a server.
    pub words: Vec<String>,
    pub expires_ms: i64,
}

impl From<core::PairingOffer> for PairingOffer {
    fn from(o: core::PairingOffer) -> Self {
        PairingOffer {
            qr_payload: o.qr_payload,
            code: o.code,
            words: o.words,
            expires_ms: o.expires_ms,
        }
    }
}

/// A new device waiting to be added; its screen shows the same code.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct PairingRequest {
    /// Names this request in `answer_pairing`; new for each request.
    pub id: String,
    pub device_name: String,
    pub platform: String,
    /// 6 digits.
    pub confirm_code: String,
}

impl From<core::PairingRequest> for PairingRequest {
    fn from(r: core::PairingRequest) -> Self {
        PairingRequest {
            id: r.id,
            device_name: r.device_name,
            platform: r.platform,
            confirm_code: r.confirm_code,
        }
    }
}

/// What became of a request to add a device.
#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum PairingState {
    Waiting,
    /// Yes or no.
    Answered,
    /// The other device left before an answer.
    Withdrawn,
    /// Its time ran out before an answer.
    Expired,
    /// Not known (any more).
    Unknown,
}

impl From<core::PairingState> for PairingState {
    fn from(s: core::PairingState) -> Self {
        match s {
            core::PairingState::Waiting => PairingState::Waiting,
            core::PairingState::Answered => PairingState::Answered,
            core::PairingState::Withdrawn => PairingState::Withdrawn,
            core::PairingState::Expired => PairingState::Expired,
            core::PairingState::Unknown => PairingState::Unknown,
        }
    }
}

/// Another device's latest position (continue where you left off).
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct Handoff {
    pub path: String,
    pub page_id: Option<String>,
    pub device_name: String,
    pub at_ms: i64,
}

impl From<core::Handoff> for Handoff {
    fn from(h: core::Handoff) -> Self {
        Handoff {
            path: h.path,
            page_id: h.page_id,
            device_name: h.device_name,
            at_ms: h.at_ms,
        }
    }
}

/// A text change from another device, in UTF-16 units. Apply the edits of
/// one batch in order, each against the text after the ones before it.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct TextEdit {
    pub start: u32,
    pub len: u32,
    pub text: String,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum ChangeKind {
    /// Folders or items changed: refresh lists.
    Tree,
    /// The content of the item at `path` changed. For an open note call
    /// `take_remote_edits`, for an open page `take_remote_change`.
    Document,
    /// The sync status changed: read `sync_status`.
    Status,
    /// Synced settings or pen presets changed.
    Settings,
    /// Another device has a newer position: read `handoff`.
    Handoff,
    /// Someone else's presence changed: read `peers`.
    Presence,
    /// People, invites or join requests of a shared library changed: read
    /// `members` and `join_requests`.
    Members,
}

impl From<core::ChangeKind> for ChangeKind {
    fn from(k: core::ChangeKind) -> Self {
        match k {
            core::ChangeKind::Tree => ChangeKind::Tree,
            core::ChangeKind::Document => ChangeKind::Document,
            core::ChangeKind::Status => ChangeKind::Status,
            core::ChangeKind::Settings => ChangeKind::Settings,
            core::ChangeKind::Handoff => ChangeKind::Handoff,
            core::ChangeKind::Presence => ChangeKind::Presence,
            core::ChangeKind::Members => ChangeKind::Members,
        }
    }
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct LibraryChange {
    pub kind: ChangeKind,
    pub path: Option<String>,
}

/// Receives changes, on a core thread: hop to the main thread before
/// touching the UI, and keep the work short.
#[uniffi::export(callback_interface)]
pub trait LibraryObserver: Send + Sync {
    fn on_change(&self, change: LibraryChange);
}

pub(crate) fn invalid(e: impl std::fmt::Display) -> InksteadError {
    InksteadError::InvalidArgument {
        detail: e.to_string(),
    }
}

/// Opens (and if needed creates) a library with the app's private data
/// folder, which holds the cache and the sync keys, and the device id the
/// app keeps (`d-` followed by a ULID; `None` keeps the one in the library).
/// Sync turned on earlier starts again.
#[uniffi::export]
pub fn open_library_with(
    path: String,
    app_data_dir: String,
    device_id: Option<String>,
) -> Result<Arc<InkLibrary>, InksteadError> {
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

/// A join waiting for the other device's user: show `confirm_code`, then
/// call `finish`.
#[derive(uniffi::Object)]
pub struct JoinPending {
    inner: core::JoinPending,
}

impl JoinPending {
    pub(crate) fn wrap(inner: core::JoinPending) -> Arc<Self> {
        Arc::new(JoinPending { inner })
    }
}

#[uniffi::export]
impl JoinPending {
    /// The 6 digits the other device shows too.
    pub fn confirm_code(&self) -> String {
        self.inner.confirm_code()
    }

    /// Waits until the other device added this one, then opens the library.
    /// Waits for the network and the other device's user: call it off the
    /// main thread.
    pub fn finish(&self) -> Result<Arc<InkLibrary>, InksteadError> {
        Ok(InkLibrary::wrap(self.inner.finish()?))
    }

    pub fn cancel(&self) {
        self.inner.cancel();
    }
}

/// Whether `word` is one of the six-word pairing words, to check a field
/// while it is typed.
#[uniffi::export]
pub fn is_pairing_word(word: String) -> bool {
    core::is_pairing_word(&word)
}

/// Deterministic cryptographic fingerprint of a device's base64url public key
/// (SYN-07): 6 groups of 4 uppercase hex characters.
#[uniffi::export]
pub fn device_fingerprint(device_id: String) -> Result<String, InksteadError> {
    Ok(core::device_fingerprint(&device_id)?)
}

/// Starts joining a library from another device with the QR payload, the
/// typed code or the six words (then `server_url` is needed), into the
/// empty folder `target_dir`. Wrong words fail with a message saying so.
/// Waits for the network: call it off the main thread.
#[uniffi::export]
pub fn start_join(
    offer: String,
    server_url: Option<String>,
    target_dir: String,
    app_data_dir: String,
    device_name: String,
    platform: String,
) -> Result<Arc<JoinPending>, InksteadError> {
    let inner = core::start_join(
        &offer,
        server_url.as_deref(),
        &target_dir,
        &app_data_dir,
        &device_name,
        &platform,
    )?;
    Ok(Arc::new(JoinPending { inner }))
}

/// Brings a library back on a new device with its recovery code. Waits
/// for the network: call it off the main thread.
#[uniffi::export]
pub fn recover_library(
    recovery_code: String,
    server_url: String,
    target_dir: String,
    app_data_dir: String,
    device_name: String,
    platform: String,
) -> Result<Arc<InkLibrary>, InksteadError> {
    let inner = core::recover_library(
        &recovery_code,
        &server_url,
        &target_dir,
        &app_data_dir,
        &device_name,
        &platform,
    )?;
    Ok(InkLibrary::wrap(inner))
}

#[uniffi::export]
impl InkLibrary {
    /// Installs (or with `None` removes) the change observer.
    pub fn set_observer(&self, observer: Option<Box<dyn LibraryObserver>>) {
        let observer: Option<core::Observer> = observer.map(|o| {
            let o: Arc<dyn LibraryObserver> = Arc::from(o);
            Arc::new(move |change: core::LibraryChange| {
                o.on_change(LibraryChange {
                    kind: change.kind.into(),
                    path: change.path,
                })
            }) as core::Observer
        });
        self.inner.set_observer(observer);
    }

    pub fn sync_status(&self) -> SyncStatus {
        self.inner.sync_status().into()
    }

    /// Set up to sync, but this device's keys are gone from the keystore: offer to rejoin with the recovery code.
    pub fn sync_secrets_missing(&self) -> bool {
        self.inner.sync_secrets_missing()
    }

    /// Set up to sync, but this device's keys cannot be read until it is unlocked: sync starts at the next `resume`.
    pub fn sync_secrets_unavailable(&self) -> bool {
        self.inner.sync_secrets_unavailable()
    }

    /// Turns sync on with this library as the first device. Needs
    /// `open_library_with`. `platform` is `ios`, `ipados`, `android` or
    /// `harmonyos`.
    pub fn enable_sync(
        &self,
        server_url: String,
        device_name: String,
        platform: String,
    ) -> Result<SyncStatus, InksteadError> {
        Ok(self
            .inner
            .enable_sync(&server_url, &device_name, &platform)?
            .into())
    }

    /// Stops syncing on this device and forgets its keys. The files stay.
    pub fn disable_sync(&self) -> Result<(), InksteadError> {
        Ok(self.inner.disable_sync()?)
    }

    /// Moves a synced library to another inkstead-sync server (SYN-27) without
    /// losing local notes, CRDT history or encryption keys. Waits for the
    /// network: call it off the main thread.
    pub fn move_sync_server(
        &self,
        server_url: String,
        invite_token: Option<String>,
        delete_from_old_server: bool,
    ) -> Result<MoveServerResult, InksteadError> {
        Ok(self
            .inner
            .move_sync_server(&server_url, invite_token.as_deref(), delete_from_old_server)?
            .into())
    }

    /// Deletes this library's data from a previous sync server after moving
    /// (SYN-27). Refuses to delete the current active server. Waits for the
    /// network: call it off the main thread.
    pub fn delete_old_sync_server(&self, old_server_url: String) -> Result<(), InksteadError> {
        Ok(self.inner.delete_old_sync_server(&old_server_url)?)
    }

    /// A one-time offer for adding a device, valid for a few minutes.
    pub fn pairing_offer(&self) -> Result<PairingOffer, InksteadError> {
        Ok(self.inner.pairing_offer()?.into())
    }

    /// The device waiting to be added after `pairing_offer`, if one
    /// answered. The observer hears `Status` when it comes and goes.
    pub fn pairing_request(&self) -> Option<PairingRequest> {
        self.inner.pairing_request().map(Into::into)
    }

    /// Adds the device of request `id`, or turns it away. `id` is the one
    /// of the request the person saw. When that request was answered or
    /// ended, also when another one took its place, this changes nothing
    /// and is an error; `pairing_state` says what became of it.
    pub fn answer_pairing(&self, id: String, accept: bool) -> Result<(), InksteadError> {
        Ok(self.inner.answer_pairing(&id, accept)?)
    }

    /// What became of request `id`, for example after an unlock.
    pub fn pairing_state(&self, id: String) -> PairingState {
        self.inner.pairing_state(&id).into()
    }

    pub fn devices(&self) -> Vec<DeviceInfo> {
        self.inner.devices().into_iter().map(Into::into).collect()
    }

    /// Detailed information for one paired device (SYN-07), including its
    /// fingerprint, join time, transports, pending count and online status.
    pub fn device_details(&self, id: String) -> Option<DeviceDetails> {
        self.inner.device_details(&id).map(Into::into)
    }

    /// Recent sync notices for Diagnostics › Recent notices (newest first).
    pub fn sync_notices(&self) -> Vec<SyncNotice> {
        self.inner
            .sync_notices()
            .into_iter()
            .map(Into::into)
            .collect()
    }

    /// Clears all stored recent sync notices for this library.
    pub fn clear_sync_notices(&self) -> Result<(), InksteadError> {
        Ok(self.inner.clear_sync_notices()?)
    }

    /// Removes a device; the library gets a new key the device never sees.
    pub fn revoke_device(&self, id: String) -> Result<(), InksteadError> {
        Ok(self.inner.revoke_device(&id)?)
    }

    /// The recovery code (12 groups), to show once and keep on paper.
    pub fn recovery_code(&self) -> Result<String, InksteadError> {
        Ok(self.inner.recovery_code()?)
    }

    /// The network came or went (from the platform's reachability).
    pub fn set_online(&self, online: bool) {
        self.inner.set_online(online);
    }

    /// The app goes to the background: writes pending files and compacts.
    pub fn pause(&self) -> Result<(), InksteadError> {
        Ok(self.inner.pause()?)
    }

    /// The app comes back: picks up outside changes and reconnects.
    pub fn resume(&self) -> Result<(), InksteadError> {
        self.inner.resume()?;
        // Keys that could not be read at the open (the device was still locked) may be readable now.
        Ok(self.inner.retry_sync_if_unavailable()?)
    }

    /// Reconnects at once instead of waiting for the next retry.
    pub fn sync_now(&self) {
        self.inner.sync_now();
    }

    /// A synced setting (a JSON string), or `None` when not set.
    pub fn setting(&self, key: String) -> Result<Option<String>, InksteadError> {
        Ok(self.inner.setting(&key)?)
    }

    /// Sets a synced setting; `value` is a JSON string.
    pub fn set_setting(&self, key: String, value: String) -> Result<(), InksteadError> {
        Ok(self.inner.set_setting(&key, &value)?)
    }

    /// Records the item (and notebook page) open on this device.
    pub fn set_position(&self, path: String, page_id: Option<String>) -> Result<(), InksteadError> {
        Ok(self.inner.set_position(&path, page_id.as_deref())?)
    }

    /// Another device's newer position, if any.
    pub fn handoff(&self) -> Result<Option<Handoff>, InksteadError> {
        Ok(self.inner.handoff()?.map(Into::into))
    }
}

pub(crate) fn text_edits(edits: Vec<core::merge::Edit>) -> Vec<TextEdit> {
    edits
        .into_iter()
        .map(|(start, len, text)| TextEdit { start, len, text })
        .collect()
}

#[cfg(test)]
mod tests {
    use std::sync::Mutex;

    use super::*;

    struct Recorder(Arc<Mutex<Vec<LibraryChange>>>);

    impl LibraryObserver for Recorder {
        fn on_change(&self, change: LibraryChange) {
            self.0.lock().unwrap().push(change);
        }
    }

    #[test]
    fn sync_api_without_server() {
        let dir = tempfile::tempdir().unwrap();
        let data = tempfile::tempdir().unwrap();
        let lib = open_library_with(
            dir.path().to_string_lossy().into_owned(),
            data.path().to_string_lossy().into_owned(),
            Some(crate::new_device_id()),
        )
        .unwrap();
        let seen = Arc::new(Mutex::new(Vec::new()));
        lib.set_observer(Some(Box::new(Recorder(Arc::clone(&seen)))));
        assert_eq!(lib.sync_status().state, SyncState::Off);
        assert!(lib.devices().is_empty());
        assert!(lib.pairing_offer().is_err());
        assert!(lib.pairing_request().is_none());
        assert!(lib.answer_pairing("no-request".into(), true).is_err());
        assert_eq!(
            lib.pairing_state("no-request".into()),
            PairingState::Unknown
        );

        lib.set_setting("theme".into(), "\"dark\"".into()).unwrap();
        assert_eq!(
            lib.setting("theme".into()).unwrap().as_deref(),
            Some("\"dark\"")
        );
        let note = lib.create_note("".into(), "Plan".into()).unwrap();
        assert!(
            seen.lock()
                .unwrap()
                .iter()
                .any(|c| c.kind == ChangeKind::Tree)
        );
        lib.set_position(note.path.clone(), None).unwrap();
        assert_eq!(lib.handoff().unwrap(), None);
        assert!(
            lib.open_note(note.path)
                .unwrap()
                .take_remote_edits()
                .is_empty()
        );
        lib.set_observer(None);
        lib.pause().unwrap();
        lib.resume().unwrap();
        assert!(matches!(
            open_library_with("/tmp".into(), "/tmp".into(), Some("bad".into())),
            Err(InksteadError::InvalidArgument { .. })
        ));
    }

    #[test]
    fn flow7_device_details_move_validation_and_notices() {
        let dir = tempfile::tempdir().unwrap();
        let data = tempfile::tempdir().unwrap();
        let lib = open_library_with(
            dir.path().to_string_lossy().into_owned(),
            data.path().to_string_lossy().into_owned(),
            Some(crate::new_device_id()),
        )
        .unwrap();

        // Sync off: move and delete fail closed, details/notices empty.
        assert!(matches!(
            lib.move_sync_server("https://sync.example.com".into(), None, false),
            Err(InksteadError::InvalidArgument { .. })
        ));
        assert!(matches!(
            lib.delete_old_sync_server("https://sync.example.com".into()),
            Err(InksteadError::InvalidArgument { .. })
        ));
        assert!(lib.device_details("anything".into()).is_none());
        assert!(lib.sync_notices().is_empty());
        assert!(matches!(
            device_fingerprint("not-a-key".into()),
            Err(InksteadError::InvalidArgument { .. })
        ));

        // Enable LAN-only sync and inspect this device's details and fingerprint.
        lib.enable_sync(String::new(), "Study iPad".into(), "ipados".into())
            .unwrap();
        let devices = lib.devices();
        assert_eq!(devices.len(), 1);
        let me = &devices[0];
        assert!(me.this_device);
        assert_eq!(me.name, "Study iPad");
        assert_eq!(me.platform, "ipados");
        assert!(me.joined_ms > 0);
        assert_eq!(me.fingerprint.split(' ').count(), 6);
        assert_eq!(device_fingerprint(me.id.clone()).unwrap(), me.fingerprint);

        let details = lib.device_details(me.id.clone()).unwrap();
        assert_eq!(details.id, me.id);
        assert_eq!(details.fingerprint, me.fingerprint);
        assert_eq!(details.joined_ms, me.joined_ms);
        assert!(details.this_device);
        assert!(lib.device_details("unknown".into()).is_none());

        // Invalid URL fails closed without recording a move or changing sync state.
        assert!(matches!(
            lib.move_sync_server("http://public.example.com".into(), None, false),
            Err(InksteadError::InvalidArgument { .. })
        ));
        assert_eq!(lib.sync_status().server, None);

        // Unreachable loopback server fails closed and records a SyncNotice.
        let port = std::net::TcpListener::bind("127.0.0.1:0")
            .unwrap()
            .local_addr()
            .unwrap()
            .port();
        let err = lib
            .move_sync_server(format!("http://127.0.0.1:{port}"), None, false)
            .unwrap_err();
        assert!(matches!(err, InksteadError::Sync { .. }));
        assert_eq!(lib.sync_status().server, None);

        let notices = lib.sync_notices();
        assert!(!notices.is_empty());
        assert_eq!(notices[0].code, "move_failed");
        assert_eq!(notices[0].level, SyncNoticeLevel::Error);

        let seen = Arc::new(Mutex::new(Vec::new()));
        lib.set_observer(Some(Box::new(Recorder(Arc::clone(&seen)))));
        lib.clear_sync_notices().unwrap();
        assert!(lib.sync_notices().is_empty());
        assert!(
            seen.lock()
                .unwrap()
                .iter()
                .any(|c| c.kind == ChangeKind::Status)
        );
        lib.set_observer(None);
        lib.disable_sync().unwrap();
    }
}
