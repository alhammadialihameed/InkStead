// SPDX-License-Identifier: GPL-3.0-or-later

//! The ways a library syncs (SYN-04, SYN-09, SYN-29) and what they share.
//!
//! Every transport carries the same signed, encrypted envelopes. Local
//! updates are sealed into envelopes once ([`super::mesh::seal`]); the
//! server, LAN peers and cloud folders all send those. Envelopes from any
//! transport go through one check and one apply step
//! ([`super::mesh::ingest`]), which skips a `(sender, client_msg_id)` that
//! already came in another way.

use std::collections::HashMap;
use std::sync::Arc;

use super::engine::Engine;
use super::{SyncState, SyncStatus};
use crate::error::{Error, Result};
use crate::library::Library;

/// A way to sync.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash, PartialOrd, Ord)]
pub enum Transport {
    /// An inkstead-sync server (Inkstead Sync or your own).
    Server,
    /// Devices on the same network (SYN-09).
    Lan,
    GoogleDrive,
    Dropbox,
    OneDrive,
    /// The app's iCloud container (M8), on Apple devices.
    ICloud,
    /// A folder on a WebDAV server or Nextcloud (SYN-19 folder sync).
    WebDav,
}

/// A cloud storage provider used as a mailbox (SYN-29).
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash, PartialOrd, Ord)]
pub enum CloudProvider {
    GoogleDrive,
    Dropbox,
    OneDrive,
    /// A folder in the app's iCloud container that iCloud syncs (M8). No
    /// sign-in: the app passes the folder to
    /// [`Library::enable_folder_sync`].
    ICloud,
    /// A WebDAV server or Nextcloud (SYN-19 folder sync): the `Inkstead
    /// Sync` folder in the person's files, reached with an app password.
    /// Turned on with [`Library::enable_webdav_sync`].
    WebDav,
}

impl CloudProvider {
    pub(crate) fn transport(self) -> Transport {
        match self {
            CloudProvider::GoogleDrive => Transport::GoogleDrive,
            CloudProvider::Dropbox => Transport::Dropbox,
            CloudProvider::OneDrive => Transport::OneDrive,
            CloudProvider::ICloud => Transport::ICloud,
            CloudProvider::WebDav => Transport::WebDav,
        }
    }

    /// True for a provider the core reaches as a folder on the device
    /// rather than through a web API.
    pub(crate) fn is_folder(self) -> bool {
        self == CloudProvider::ICloud
    }

    /// True for a provider reached with an OAuth sign-in.
    pub(crate) fn uses_oauth(self) -> bool {
        !matches!(self, CloudProvider::ICloud | CloudProvider::WebDav)
    }

    /// The name in `cloud.json` and in cache keys.
    pub(crate) fn key(self) -> &'static str {
        match self {
            CloudProvider::GoogleDrive => "google_drive",
            CloudProvider::Dropbox => "dropbox",
            CloudProvider::OneDrive => "onedrive",
            CloudProvider::ICloud => "icloud",
            CloudProvider::WebDav => "webdav",
        }
    }

    pub(crate) fn from_key(key: &str) -> Option<Self> {
        match key {
            "google_drive" => Some(CloudProvider::GoogleDrive),
            "dropbox" => Some(CloudProvider::Dropbox),
            "onedrive" => Some(CloudProvider::OneDrive),
            "icloud" => Some(CloudProvider::ICloud),
            "webdav" => Some(CloudProvider::WebDav),
            _ => None,
        }
    }

    /// The provider's name for messages.
    pub(crate) fn label(self) -> &'static str {
        match self {
            CloudProvider::GoogleDrive => "Google Drive",
            CloudProvider::Dropbox => "Dropbox",
            CloudProvider::OneDrive => "OneDrive",
            CloudProvider::ICloud => "iCloud",
            CloudProvider::WebDav => "WebDAV",
        }
    }
}

/// Where to send the person to sign in to a cloud provider.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct CloudAuthRequest {
    /// Open this in the system browser (or an auth session).
    pub url: String,
    /// The OAuth `state`; the redirect carries it back.
    pub state: String,
}

/// Another device of the library as seen on the local network.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct LanPeer {
    /// The device key, base64url (as in [`super::DeviceInfo::id`]).
    pub device_id: String,
    pub name: String,
    /// Connected over the local network right now.
    pub connected: bool,
}

/// What the app does for LAN discovery (SYN-09). The core never uses
/// multicast itself: iPadOS allows Bonjour only through Network.framework.
/// Called on core threads.
pub trait LanAdapter: Send + Sync {
    /// Advertise `service_name` of type `_inkstead._tcp` on `port` with
    /// these TXT entries. Called again with a new TXT record every hour;
    /// replace the old advertisement then.
    fn start_advertising(&self, service_name: &str, port: u16, txt: &HashMap<String, String>);
    fn stop_advertising(&self);
    /// Browse for `_inkstead._tcp` and report what is found and lost with
    /// `lan_service_found` and `lan_service_lost`.
    fn start_browsing(&self);
    fn stop_browsing(&self);
}

/// The DNS-SD service type.
pub const LAN_SERVICE_TYPE: &str = "_inkstead._tcp";

/// One transport of a running library.
pub(crate) trait Link: Send + Sync {
    fn transport(&self) -> Transport;
    /// Connected and exchanging updates right now.
    fn active(&self) -> bool;
    /// This device's own envelopes delivered so far through this link (the
    /// highest `client_msg_id`); 0 when unknown.
    fn delivered_through(&self) -> u64 {
        0
    }
    /// New envelopes to send.
    fn wake(&self);
    fn stop(&self);
}

impl Link for Engine {
    fn transport(&self) -> Transport {
        Transport::Server
    }

    fn active(&self) -> bool {
        self.has_server() && self.server_state() == SyncState::Online
    }

    fn wake(&self) {
        self.wake_server();
    }

    fn stop(&self) {
        Engine::stop(self);
    }
}

/// The platform name of this build, for a device that turns sync on
/// without saying (cloud sign-in on the first device).
pub(crate) fn default_platform() -> &'static str {
    if cfg!(target_env = "ohos") {
        "harmonyos"
    } else if cfg!(target_os = "ios") {
        "ipados"
    } else if cfg!(target_os = "android") {
        "android"
    } else {
        std::env::consts::OS
    }
}

pub(crate) fn default_device_name() -> &'static str {
    if cfg!(target_env = "ohos") {
        "HarmonyOS tablet"
    } else if cfg!(target_os = "ios") {
        "iPad"
    } else if cfg!(target_os = "android") {
        "Android tablet"
    } else {
        "Computer"
    }
}

impl Library {
    /// The engine, or an error saying sync is off.
    pub(crate) fn engine_for_transports(&self) -> Result<Arc<Engine>> {
        self.sync_engine()
            .ok_or_else(|| Error::InvalidArgument("sync is off for this library".into()))
    }

    /// Test hook: envelopes applied and envelopes skipped because they
    /// had come in another way already.
    #[doc(hidden)]
    pub fn sync_stats_for_test(&self) -> (u64, u64) {
        use std::sync::atomic::Ordering;
        match self.sync_engine() {
            Some(e) => (
                e.mesh.applied.load(Ordering::SeqCst),
                e.mesh.skipped.load(Ordering::SeqCst),
            ),
            None => (0, 0),
        }
    }

    /// The transports set up on this device, whether connected or not.
    pub fn configured_transports(&self) -> Vec<Transport> {
        match self.sync_engine() {
            Some(engine) => engine.mesh.configured(&engine),
            None => Vec::new(),
        }
    }
}

/// Status of a library with sync off.
pub(crate) fn status_off() -> SyncStatus {
    SyncStatus {
        state: SyncState::Off,
        server: None,
        pending: 0,
        last_synced_ms: 0,
        device_count: 1,
        message: None,
        transports: Vec::new(),
        lan_peers: 0,
        last_change_device: None,
        last_change_ms: 0,
    }
}
