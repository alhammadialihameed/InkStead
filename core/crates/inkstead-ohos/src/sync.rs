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
}

#[napi(object)]
pub struct PairingOffer {
    pub qr_payload: String,
    pub code: String,
    pub expires_ms: i64,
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
            },
            path: c.path,
        }
    }
}

/// `(change) => void`, called on the JS thread. Weak: it does not keep the
/// app alive.
type ObserverFn = ThreadsafeFunction<LibraryChange, (), LibraryChange, Status, false, true>;

fn invalid(e: impl std::fmt::Display) -> Error {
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

/// Joins a library from another device (QR payload, or the typed code with
/// `serverUrl`). Resolves once the folder tree is in.
#[napi(ts_return_type = "Promise<InkLibrary>")]
pub fn join_library(
    offer: String,
    server_url: Option<String>,
    target_dir: String,
    app_data_dir: String,
    device_name: String,
    platform: String,
) -> AsyncTask<OpenTask> {
    AsyncTask::new(OpenTask(Some(Box::new(move || {
        core::join_library(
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

    #[napi]
    pub fn pairing_offer(&self) -> Result<PairingOffer> {
        self.inner
            .pairing_offer()
            .map(|o| PairingOffer {
                qr_payload: o.qr_payload,
                code: o.code,
                expires_ms: o.expires_ms,
            })
            .map_err(to_js_error)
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
            })
            .collect()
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
        self.inner.resume().map_err(to_js_error)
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
