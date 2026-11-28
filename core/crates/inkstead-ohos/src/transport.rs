// SPDX-License-Identifier: GPL-3.0-or-later

//! Sync without a server (M2b part 2) for ArkTS: devices on the same
//! network (SYN-09) and the person's own Google Drive, Dropbox or
//! OneDrive (SYN-29). `cloudAuthFinish` and `startJoinFromCloud` return
//! Promises (they wait for the network on a worker thread). The LAN
//! adapter's methods are called on the JS thread.

use std::collections::HashMap;
use std::sync::Arc;

use inkstead_core as core;
use napi_derive_ohos::napi;
use napi_ohos::bindgen_prelude::{AsyncTask, FnArgs, Function, JsObjectValue, Object};
use napi_ohos::threadsafe_function::{ThreadsafeFunction, ThreadsafeFunctionCallMode};
use napi_ohos::{Env, Error, Result, Status, Task};

use crate::sync::{StartJoinTask, SyncStatus};
use crate::{InkLibrary, to_js_error};

#[napi(string_enum = "lowercase")]
pub enum Transport {
    Server,
    Lan,
    GoogleDrive,
    Dropbox,
    OneDrive,
    /// iCloud: only Apple devices sync through it, but a library this
    /// device shares may use it.
    ICloud,
    /// Folder sync over WebDAV or Nextcloud (SYN-19).
    WebDav,
}

impl From<core::Transport> for Transport {
    fn from(t: core::Transport) -> Self {
        match t {
            core::Transport::Server => Transport::Server,
            core::Transport::Lan => Transport::Lan,
            core::Transport::GoogleDrive => Transport::GoogleDrive,
            core::Transport::Dropbox => Transport::Dropbox,
            core::Transport::OneDrive => Transport::OneDrive,
            core::Transport::ICloud => Transport::ICloud,
            core::Transport::WebDav => Transport::WebDav,
        }
    }
}

/// `'googledrive' | 'dropbox' | 'onedrive' | 'webdav'`. WebDAV is turned
/// on with `enableWebdavSync`, not by signing in.
#[napi(string_enum = "lowercase")]
pub enum CloudProvider {
    GoogleDrive,
    Dropbox,
    OneDrive,
    WebDav,
}

impl From<CloudProvider> for core::CloudProvider {
    fn from(p: CloudProvider) -> Self {
        match p {
            CloudProvider::GoogleDrive => core::CloudProvider::GoogleDrive,
            CloudProvider::Dropbox => core::CloudProvider::Dropbox,
            CloudProvider::OneDrive => core::CloudProvider::OneDrive,
            CloudProvider::WebDav => core::CloudProvider::WebDav,
        }
    }
}

#[napi(object)]
pub struct CloudAuthRequest {
    pub url: String,
    pub state: String,
}

impl From<core::CloudAuthRequest> for CloudAuthRequest {
    fn from(r: core::CloudAuthRequest) -> Self {
        CloudAuthRequest {
            url: r.url,
            state: r.state,
        }
    }
}

#[napi(object)]
pub struct LanPeer {
    pub device_id: String,
    pub name: String,
    pub connected: bool,
}

type AdvertiseArgs = FnArgs<(String, u32, HashMap<String, String>)>;
type AdvertiseFn = ThreadsafeFunction<AdvertiseArgs, (), AdvertiseArgs, Status, false, true>;
type PlainFn = ThreadsafeFunction<(), (), (), Status, false, true>;

/// The app's adapter, as thread-safe functions bound to its object.
struct Adapter {
    start_advertising: AdvertiseFn,
    stop_advertising: PlainFn,
    start_browsing: PlainFn,
    stop_browsing: PlainFn,
}

impl core::LanAdapter for Adapter {
    fn start_advertising(&self, service_name: &str, port: u16, txt: &HashMap<String, String>) {
        self.start_advertising.call(
            FnArgs::from((service_name.to_owned(), u32::from(port), txt.clone())),
            ThreadsafeFunctionCallMode::NonBlocking,
        );
    }

    fn stop_advertising(&self) {
        self.stop_advertising
            .call((), ThreadsafeFunctionCallMode::NonBlocking);
    }

    fn start_browsing(&self) {
        self.start_browsing
            .call((), ThreadsafeFunctionCallMode::NonBlocking);
    }

    fn stop_browsing(&self) {
        self.stop_browsing
            .call((), ThreadsafeFunctionCallMode::NonBlocking);
    }
}

fn plain(obj: &Object, name: &str) -> Result<PlainFn> {
    let f: Function<(), ()> = obj.get_named_property(name)?;
    f.bind(obj)?
        .build_threadsafe_function()
        .weak::<true>()
        .build()
}

fn adapter(obj: &Object) -> Result<Adapter> {
    let f: Function<AdvertiseArgs, ()> = obj.get_named_property("startAdvertising")?;
    Ok(Adapter {
        start_advertising: f
            .bind(obj)?
            .build_threadsafe_function()
            .weak::<true>()
            .build()?,
        stop_advertising: plain(obj, "stopAdvertising")?,
        start_browsing: plain(obj, "startBrowsing")?,
        stop_browsing: plain(obj, "stopBrowsing")?,
    })
}

/// Runs `cloud_auth_finish` on a worker thread.
pub struct CloudFinishTask(Option<Box<dyn FnOnce() -> core::Result<core::SyncStatus> + Send>>);

impl Task for CloudFinishTask {
    type Output = core::SyncStatus;
    type JsValue = SyncStatus;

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

/// Starts signing in on a new device that will join through the cloud.
#[napi]
pub fn cloud_auth_start_for_join(
    provider: CloudProvider,
    client_id: String,
    redirect_uri: String,
) -> Result<CloudAuthRequest> {
    core::cloud_auth_start_for_join(provider.into(), &client_id, &redirect_uri)
        .map(Into::into)
        .map_err(to_js_error)
}

/// Joins a library through a cloud folder after the sign-in; the other
/// device's user compares `confirmCode()`.
#[napi(ts_return_type = "Promise<JoinPending>")]
pub fn start_join_from_cloud(
    provider: CloudProvider,
    client_id: String,
    redirect_url: String,
    target_dir: String,
    app_data_dir: String,
    device_name: String,
    platform: String,
) -> AsyncTask<StartJoinTask> {
    let provider: core::CloudProvider = provider.into();
    AsyncTask::new(StartJoinTask::new(Box::new(move || {
        core::start_join_from_cloud(
            provider,
            &client_id,
            &redirect_url,
            &target_dir,
            &app_data_dir,
            &device_name,
            &platform,
        )
    })))
}

/// Joins a library through folder sync over WebDAV or Nextcloud (SYN-19)
/// with the same server and user name as its other devices.
#[napi(ts_return_type = "Promise<JoinPending>")]
pub fn start_join_from_webdav(
    url: String,
    user: String,
    password: String,
    target_dir: String,
    app_data_dir: String,
    device_name: String,
    platform: String,
) -> AsyncTask<StartJoinTask> {
    AsyncTask::new(StartJoinTask::new(Box::new(move || {
        core::start_join_from_webdav(
            &url,
            &user,
            &password,
            &target_dir,
            &app_data_dir,
            &device_name,
            &platform,
        )
    })))
}

/// The WebDAV folder a library syncs through.
#[napi(object)]
pub struct WebDavAccount {
    pub url: String,
    pub user: String,
}

#[napi]
impl InkLibrary {
    /// Starts folder sync over WebDAV or Nextcloud; again with a new app
    /// password after "Sign in again". Turns sync on first when it was off.
    #[napi(ts_return_type = "Promise<SyncStatus>")]
    pub fn enable_webdav_sync(
        &self,
        url: String,
        user: String,
        password: String,
        device_name: String,
        platform: String,
    ) -> AsyncTask<CloudFinishTask> {
        let inner = Arc::clone(&self.inner);
        AsyncTask::new(CloudFinishTask(Some(Box::new(move || {
            inner.enable_webdav_sync(&url, &user, &password, &device_name, &platform)
        }))))
    }

    /// Whether WebDAV folder sync stopped on a plain-http address outside the
    /// person's own network (#877): show "Edit address" on this flag.
    #[napi]
    pub fn webdav_needs_https(&self) -> bool {
        self.inner.webdav_needs_https()
    }

    /// The WebDAV folder this library syncs through, or null.
    #[napi]
    pub fn webdav_sync_account(&self) -> Option<WebDavAccount> {
        self.inner
            .webdav_sync_account()
            .map(|(url, user)| WebDavAccount { url, user })
    }
}

#[napi]
impl InkLibrary {
    /// Installs (or with `null` removes) the app's LAN discovery.
    #[napi(ts_args_type = "adapter: LanAdapter | null")]
    pub fn set_lan_adapter(&self, adapter_obj: Option<Object>) -> Result<()> {
        let adapter = adapter_obj
            .as_ref()
            .map(adapter)
            .transpose()?
            .map(|a| Arc::new(a) as Arc<dyn core::LanAdapter>);
        self.inner.set_lan_adapter(adapter);
        Ok(())
    }

    /// Browsing found an `_inkstead._tcp` service; `txt` is a plain object.
    #[napi]
    pub fn lan_service_found(
        &self,
        service_name: String,
        host: String,
        port: u32,
        txt: HashMap<String, String>,
    ) -> Result<()> {
        let port = u16::try_from(port).map_err(|_| Error::from_reason("port out of range"))?;
        self.inner
            .lan_service_found(&service_name, &host, port, &txt);
        Ok(())
    }

    #[napi]
    pub fn lan_service_lost(&self, service_name: String) {
        self.inner.lan_service_lost(&service_name);
    }

    #[napi]
    pub fn set_lan_enabled(&self, enabled: bool) -> Result<()> {
        self.inner.set_lan_enabled(enabled).map_err(to_js_error)
    }

    #[napi]
    pub fn lan_enabled(&self) -> bool {
        self.inner.lan_enabled()
    }

    #[napi]
    pub fn lan_peers(&self) -> Vec<LanPeer> {
        self.inner
            .lan_peers()
            .into_iter()
            .map(|p| LanPeer {
                device_id: p.device_id,
                name: p.name,
                connected: p.connected,
            })
            .collect()
    }

    #[napi]
    pub fn cloud_auth_start(
        &self,
        provider: CloudProvider,
        client_id: String,
        redirect_uri: String,
    ) -> Result<CloudAuthRequest> {
        self.inner
            .cloud_auth_start(provider.into(), &client_id, &redirect_uri)
            .map(Into::into)
            .map_err(to_js_error)
    }

    /// Finishes the sign-in and syncs through the provider, turning sync
    /// on first when it was off.
    #[napi(ts_return_type = "Promise<SyncStatus>")]
    pub fn cloud_auth_finish(
        &self,
        redirect_url: String,
        device_name: String,
        platform: String,
    ) -> AsyncTask<CloudFinishTask> {
        let inner = Arc::clone(&self.inner);
        AsyncTask::new(CloudFinishTask(Some(Box::new(move || {
            inner.cloud_auth_finish(&redirect_url, &device_name, &platform)
        }))))
    }

    #[napi]
    pub fn disable_cloud_sync(&self, provider: CloudProvider) -> Result<()> {
        self.inner
            .disable_cloud_sync(provider.into())
            .map_err(to_js_error)
    }
}
