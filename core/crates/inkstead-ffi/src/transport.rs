// SPDX-License-Identifier: GPL-3.0-or-later

//! Sync without a server (M2b part 2): devices on the same network
//! (SYN-09) and the person's own Google Drive, Dropbox or OneDrive
//! (SYN-29). `cloud_auth_finish` and `start_join_from_cloud` wait for the
//! network: call them off the main thread.

use std::collections::HashMap;
use std::sync::Arc;

use inkstead_core as core;

use crate::sync::JoinPending;
use crate::{InkLibrary, InksteadError};

/// A way a library syncs.
#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum Transport {
    Server,
    Lan,
    GoogleDrive,
    Dropbox,
    OneDrive,
    /// The app's iCloud container (Apple devices only).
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

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum CloudProvider {
    GoogleDrive,
    Dropbox,
    OneDrive,
    /// A folder in the app's iCloud container; turned on with
    /// `enable_folder_sync`, not by signing in.
    ICloud,
    /// A WebDAV server or Nextcloud; turned on with `enable_webdav_sync`.
    WebDav,
}

impl From<CloudProvider> for core::CloudProvider {
    fn from(p: CloudProvider) -> Self {
        match p {
            CloudProvider::GoogleDrive => core::CloudProvider::GoogleDrive,
            CloudProvider::Dropbox => core::CloudProvider::Dropbox,
            CloudProvider::OneDrive => core::CloudProvider::OneDrive,
            CloudProvider::ICloud => core::CloudProvider::ICloud,
            CloudProvider::WebDav => core::CloudProvider::WebDav,
        }
    }
}

/// Open `url` in the system browser or an auth session; the provider
/// sends the person back to the redirect URI with `state`.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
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

/// Another device of the library and whether it is connected over the
/// local network.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct LanPeer {
    pub device_id: String,
    pub name: String,
    pub connected: bool,
}

impl From<core::LanPeer> for LanPeer {
    fn from(p: core::LanPeer) -> Self {
        LanPeer {
            device_id: p.device_id,
            name: p.name,
            connected: p.connected,
        }
    }
}

/// LAN discovery, done by the app (Bonjour with Network.framework, NSD on
/// Android, mDNS on HarmonyOS) for the service type `_inkstead._tcp`.
/// Called on core threads. Report what browsing finds with
/// `lan_service_found` and `lan_service_lost`.
#[uniffi::export(callback_interface)]
pub trait LanAdapter: Send + Sync {
    /// Advertise `service_name` on `port` with these TXT entries; called
    /// again every hour with a new TXT record.
    fn start_advertising(&self, service_name: String, port: u16, txt: HashMap<String, String>);
    fn stop_advertising(&self);
    fn start_browsing(&self);
    fn stop_browsing(&self);
}

struct Adapter(Box<dyn LanAdapter>);

impl core::LanAdapter for Adapter {
    fn start_advertising(&self, service_name: &str, port: u16, txt: &HashMap<String, String>) {
        self.0
            .start_advertising(service_name.to_owned(), port, txt.clone());
    }

    fn stop_advertising(&self) {
        self.0.stop_advertising();
    }

    fn start_browsing(&self) {
        self.0.start_browsing();
    }

    fn stop_browsing(&self) {
        self.0.stop_browsing();
    }
}

/// Starts signing in on a new device that will join a library through
/// the cloud; then `start_join_from_cloud` with the redirect URL.
#[uniffi::export]
pub fn cloud_auth_start_for_join(
    provider: CloudProvider,
    client_id: String,
    redirect_uri: String,
) -> Result<CloudAuthRequest, InksteadError> {
    Ok(core::cloud_auth_start_for_join(provider.into(), &client_id, &redirect_uri)?.into())
}

/// Joins a library through a cloud folder after the sign-in: the other
/// device's user sees the request and compares `confirm_code`. Waits for
/// the network: call it off the main thread.
#[uniffi::export]
pub fn start_join_from_cloud(
    provider: CloudProvider,
    client_id: String,
    redirect_url: String,
    target_dir: String,
    app_data_dir: String,
    device_name: String,
    platform: String,
) -> Result<Arc<JoinPending>, InksteadError> {
    let inner = core::start_join_from_cloud(
        provider.into(),
        &client_id,
        &redirect_url,
        &target_dir,
        &app_data_dir,
        &device_name,
        &platform,
    )?;
    Ok(JoinPending::wrap(inner))
}

/// Joins a library through a folder provider (iCloud): the other device's
/// user sees the request and compares `confirm_code`.
#[uniffi::export]
pub fn start_join_from_folder(
    provider: CloudProvider,
    folder: String,
    target_dir: String,
    app_data_dir: String,
    device_name: String,
    platform: String,
) -> Result<Arc<JoinPending>, InksteadError> {
    let inner = core::start_join_from_folder(
        provider.into(),
        &folder,
        &target_dir,
        &app_data_dir,
        &device_name,
        &platform,
    )?;
    Ok(JoinPending::wrap(inner))
}

/// Joins a library through folder sync over WebDAV or Nextcloud (SYN-19)
/// with the same server and user name as its other devices. Waits for the
/// network: call it off the main thread.
#[uniffi::export]
pub fn start_join_from_webdav(
    url: String,
    user: String,
    password: String,
    target_dir: String,
    app_data_dir: String,
    device_name: String,
    platform: String,
) -> Result<Arc<JoinPending>, InksteadError> {
    let inner = core::start_join_from_webdav(
        &url,
        &user,
        &password,
        &target_dir,
        &app_data_dir,
        &device_name,
        &platform,
    )?;
    Ok(JoinPending::wrap(inner))
}

/// The WebDAV folder a library syncs through.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct WebDavAccount {
    pub url: String,
    pub user: String,
}

#[uniffi::export]
impl InkLibrary {
    /// Starts folder sync over WebDAV or Nextcloud (SYN-19); again with a
    /// new app password after "Sign in again". Turns sync on first when it
    /// was off. Waits for the network: call it off the main thread.
    pub fn enable_webdav_sync(
        &self,
        url: String,
        user: String,
        password: String,
        device_name: String,
        platform: String,
    ) -> Result<crate::sync::SyncStatus, InksteadError> {
        Ok(self
            .inner
            .enable_webdav_sync(&url, &user, &password, &device_name, &platform)?
            .into())
    }

    /// Whether WebDAV folder sync stopped on a plain-http address outside the
    /// person's own network (#877): show "Edit address" on this flag.
    pub fn webdav_needs_https(&self) -> bool {
        self.inner.webdav_needs_https()
    }

    /// The WebDAV folder this library syncs through, if any.
    pub fn webdav_sync_account(&self) -> Option<WebDavAccount> {
        self.inner
            .webdav_sync_account()
            .map(|(url, user)| WebDavAccount { url, user })
    }
}

#[uniffi::export]
impl InkLibrary {
    /// Installs (or with `None` removes) the app's LAN discovery.
    pub fn set_lan_adapter(&self, adapter: Option<Box<dyn LanAdapter>>) {
        self.inner
            .set_lan_adapter(adapter.map(|a| Arc::new(Adapter(a)) as Arc<dyn core::LanAdapter>));
    }

    /// Browsing found a `_inkstead._tcp` service.
    pub fn lan_service_found(
        &self,
        service_name: String,
        host: String,
        port: u16,
        txt: HashMap<String, String>,
    ) {
        self.inner
            .lan_service_found(&service_name, &host, port, &txt);
    }

    pub fn lan_service_lost(&self, service_name: String) {
        self.inner.lan_service_lost(&service_name);
    }

    /// LAN sync on this device (on by default).
    pub fn set_lan_enabled(&self, enabled: bool) -> Result<(), InksteadError> {
        Ok(self.inner.set_lan_enabled(enabled)?)
    }

    pub fn lan_enabled(&self) -> bool {
        self.inner.lan_enabled()
    }

    pub fn lan_peers(&self) -> Vec<LanPeer> {
        self.inner.lan_peers().into_iter().map(Into::into).collect()
    }

    /// The ways this device is set up to sync through, connected or not.
    /// `SyncStatus::transports` lists only the connected ones, which is
    /// empty with no other device on the Wi-Fi or before a cloud answers.
    pub fn configured_transports(&self) -> Vec<Transport> {
        self.inner
            .configured_transports()
            .into_iter()
            .map(Into::into)
            .collect()
    }

    /// Starts signing in to a cloud provider for this library.
    pub fn cloud_auth_start(
        &self,
        provider: CloudProvider,
        client_id: String,
        redirect_uri: String,
    ) -> Result<CloudAuthRequest, InksteadError> {
        Ok(self
            .inner
            .cloud_auth_start(provider.into(), &client_id, &redirect_uri)?
            .into())
    }

    /// Finishes the sign-in with the redirect URL and syncs through the
    /// provider, turning sync on first when it was off. Waits for the
    /// network: call it off the main thread.
    pub fn cloud_auth_finish(
        &self,
        redirect_url: String,
        device_name: String,
        platform: String,
    ) -> Result<crate::sync::SyncStatus, InksteadError> {
        Ok(self
            .inner
            .cloud_auth_finish(&redirect_url, &device_name, &platform)?
            .into())
    }

    /// Syncs through a folder provider (iCloud): `folder` is
    /// `<ubiquity container>/Sync` on this device. Turns sync on first when
    /// it was off; call it again on each launch with the current path.
    pub fn enable_folder_sync(
        &self,
        provider: CloudProvider,
        folder: String,
        device_name: String,
        platform: String,
    ) -> Result<crate::sync::SyncStatus, InksteadError> {
        Ok(self
            .inner
            .enable_folder_sync(provider.into(), &folder, &device_name, &platform)?
            .into())
    }

    /// Stops syncing through a provider here; the files there stay.
    pub fn disable_cloud_sync(&self, provider: CloudProvider) -> Result<(), InksteadError> {
        Ok(self.inner.disable_cloud_sync(provider.into())?)
    }
}
