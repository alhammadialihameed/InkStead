// SPDX-License-Identifier: GPL-3.0-or-later

//! Libraries in cloud folders (M8) for ArkTS: a folder picked with the
//! DocumentViewPicker is opened directly, in cloud folder mode. See
//! `docs/cloud-folders.md`.

#![cfg_attr(test, allow(dead_code))]

use inkstead_core as core;
use napi_derive_ohos::napi;
use napi_ohos::Result;

use crate::sync::invalid;
use crate::{InkLibrary, to_js_error};

/// Opens a library in a folder a cloud provider or another program syncs.
/// Other devices' changes come in with `rescan`.
#[napi]
pub fn open_library_in_cloud_folder(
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
            cloud_folder: true,
            ..Default::default()
        },
    )
}

/// A name for the other version of a file a provider kept two of.
#[napi]
pub fn conflict_copy_name(path: String, device_name: String, at_ms: f64) -> String {
    core::conflict_copy_name(&path, &device_name, at_ms as i64)
}

/// Items not on this device yet, and items that wait to settle.
#[napi(object)]
pub struct CloudFolderStatus {
    pub not_local: Vec<String>,
    pub waiting: Vec<String>,
}

impl From<core::CloudFolderStatus> for CloudFolderStatus {
    fn from(s: core::CloudFolderStatus) -> Self {
        CloudFolderStatus {
            not_local: s.not_local,
            waiting: s.waiting,
        }
    }
}

/// A device that writes to this library's cloud folder (#176).
/// `lastWriteMs` is 0 when it never wrote; `name` is empty until it said.
#[napi(object)]
pub struct CloudDevice {
    pub id: String,
    pub name: String,
    pub platform: String,
    pub last_write_ms: f64,
    pub this_device: bool,
}

impl From<core::CloudDevice> for CloudDevice {
    fn from(d: core::CloudDevice) -> Self {
        CloudDevice {
            id: d.id,
            name: d.name,
            platform: d.platform,
            last_write_ms: d.last_write_ms as f64,
            this_device: d.this_device,
        }
    }
}

#[napi]
impl InkLibrary {
    #[napi]
    pub fn is_cloud_folder(&self) -> bool {
        self.inner.is_cloud_folder()
    }

    /// Reads what the provider brought: other devices' log records, then
    /// the folder.
    #[napi]
    pub fn rescan(&self) -> Result<CloudFolderStatus> {
        self.inner.rescan().map(Into::into).map_err(to_js_error)
    }

    #[napi]
    pub fn cloud_folder_status(&self) -> CloudFolderStatus {
        self.inner.cloud_folder_status().into()
    }

    /// Tells the other devices on the cloud folder who this device is.
    #[napi]
    pub fn set_cloud_device_info(&self, name: String, platform: String) -> Result<()> {
        self.inner
            .set_cloud_device_info(&name, &platform)
            .map_err(to_js_error)
    }

    /// The devices that write to this library, this device first.
    #[napi]
    pub fn cloud_folder_devices(&self) -> Result<Vec<CloudDevice>> {
        self.inner
            .cloud_folder_devices()
            .map(|d| d.into_iter().map(Into::into).collect())
            .map_err(to_js_error)
    }
}
