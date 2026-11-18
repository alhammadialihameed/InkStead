// SPDX-License-Identifier: GPL-3.0-or-later

//! Libraries in cloud folders (M8): open a library in a folder a provider
//! syncs, rescan it, and on Android mirror a working copy to a folder the
//! app reaches only through the Storage Access Framework. See
//! `docs/cloud-folders.md`.

use std::sync::Arc;

use inkstead_core as core;

use crate::sync::invalid;
use crate::{InkLibrary, InksteadError};

/// Opens a library in a folder that a cloud provider or another program
/// syncs (iCloud Drive, a File Provider folder, a picked HarmonyOS folder,
/// or the Android working copy). Other devices' changes come in with
/// `rescan`.
#[uniffi::export]
pub fn open_library_in_cloud_folder(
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
            cloud_folder: true,
            ..Default::default()
        },
    )
}

/// A name for the other version of a file the provider kept two of, such
/// as `Notes/Diagram (conflict iPad 2026-10-31 1405).png`.
#[uniffi::export]
pub fn conflict_copy_name(path: String, device_name: String, at_ms: i64) -> String {
    core::conflict_copy_name(&path, &device_name, at_ms)
}

/// True for files the core rebuilds from the log (notes, pages,
/// `book.json`, `.inkstead/`): a provider's conflict in one needs no copy.
#[uniffi::export]
pub fn rebuilt_from_log(path: String) -> bool {
    core::cloudfolder::rebuilt_from_log(&path)
}

/// Items not on this device yet, and items that wait to settle.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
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

/// A file or folder in the picked folder, as the app listed it.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct RemoteFile {
    pub path: String,
    pub is_dir: bool,
    pub size: u64,
    pub modified_ms: i64,
}

impl From<RemoteFile> for core::RemoteFile {
    fn from(f: RemoteFile) -> Self {
        core::RemoteFile {
            path: f.path,
            is_dir: f.is_dir,
            size: f.size,
            modified_ms: f.modified_ms,
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum MirrorAction {
    Pull,
    Push,
    DeleteHere,
    DeleteThere,
    MakeFolderThere,
    MakeFolderHere,
    /// Copy the working copy's file to `copy` here and there, pull `path`,
    /// and report the copy as a `Push`.
    KeepBoth,
}

/// One step of a mirror run.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct MirrorStep {
    pub action: MirrorAction,
    pub path: String,
    pub copy: Option<String>,
}

impl From<core::MirrorStep> for MirrorStep {
    fn from(s: core::MirrorStep) -> Self {
        let action = match s.action {
            core::MirrorAction::Pull => MirrorAction::Pull,
            core::MirrorAction::Push => MirrorAction::Push,
            core::MirrorAction::DeleteHere => MirrorAction::DeleteHere,
            core::MirrorAction::DeleteThere => MirrorAction::DeleteThere,
            core::MirrorAction::MakeFolderThere => MirrorAction::MakeFolderThere,
            core::MirrorAction::MakeFolderHere => MirrorAction::MakeFolderHere,
            core::MirrorAction::KeepBoth => MirrorAction::KeepBoth,
        };
        MirrorStep {
            action,
            path: s.path,
            copy: s.copy,
        }
    }
}

impl From<MirrorStep> for core::MirrorStep {
    fn from(s: MirrorStep) -> Self {
        let action = match s.action {
            MirrorAction::Pull => core::MirrorAction::Pull,
            MirrorAction::Push => core::MirrorAction::Push,
            MirrorAction::DeleteHere => core::MirrorAction::DeleteHere,
            MirrorAction::DeleteThere => core::MirrorAction::DeleteThere,
            MirrorAction::MakeFolderThere => core::MirrorAction::MakeFolderThere,
            MirrorAction::MakeFolderHere => core::MirrorAction::MakeFolderHere,
            MirrorAction::KeepBoth => core::MirrorAction::KeepBoth,
        };
        core::MirrorStep {
            action,
            path: s.path,
            copy: s.copy,
        }
    }
}

/// A device that writes to this library's cloud folder (#176).
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct CloudDevice {
    pub id: String,
    /// Empty until the device wrote its name.
    pub name: String,
    /// `ipados`, `ios`, `android`, `harmonyos`; empty when unknown.
    pub platform: String,
    /// When it last wrote to the library, Unix ms; 0 when never.
    pub last_write_ms: i64,
    pub this_device: bool,
}

impl From<core::CloudDevice> for CloudDevice {
    fn from(d: core::CloudDevice) -> Self {
        CloudDevice {
            id: d.id,
            name: d.name,
            platform: d.platform,
            last_write_ms: d.last_write_ms,
            this_device: d.this_device,
        }
    }
}

#[uniffi::export]
impl InkLibrary {
    /// True when the library was opened in cloud folder mode.
    pub fn is_cloud_folder(&self) -> bool {
        self.inner.is_cloud_folder()
    }

    /// Reads what the provider brought: other devices' log records, then
    /// the folder. Call it off the main thread.
    pub fn rescan(&self) -> Result<CloudFolderStatus, InksteadError> {
        Ok(self.inner.rescan()?.into())
    }

    /// The status as of the last scan.
    pub fn cloud_folder_status(&self) -> CloudFolderStatus {
        self.inner.cloud_folder_status().into()
    }

    /// Tells the other devices on the cloud folder who this device is
    /// (name and platform); call it when the library opens.
    pub fn set_cloud_device_info(
        &self,
        name: String,
        platform: String,
    ) -> Result<(), InksteadError> {
        Ok(self.inner.set_cloud_device_info(&name, &platform)?)
    }

    /// The devices that write to this library, this device first, then the
    /// most recent (Settings › Sync and devices).
    pub fn cloud_folder_devices(&self) -> Result<Vec<CloudDevice>, InksteadError> {
        Ok(self
            .inner
            .cloud_folder_devices()?
            .into_iter()
            .map(Into::into)
            .collect())
    }

    /// Plans a mirror run from a listing of the picked folder.
    pub fn mirror_plan(
        &self,
        remote: Vec<RemoteFile>,
        device_name: String,
    ) -> Result<Vec<MirrorStep>, InksteadError> {
        let remote: Vec<core::RemoteFile> = remote.into_iter().map(Into::into).collect();
        Ok(self
            .inner
            .mirror_plan(&remote, &device_name)?
            .into_iter()
            .map(Into::into)
            .collect())
    }

    /// Records a step the app did; `remote` is the file in the picked
    /// folder as it is now, `None` when gone or a folder.
    pub fn mirror_done(
        &self,
        step: MirrorStep,
        remote: Option<RemoteFile>,
    ) -> Result<(), InksteadError> {
        let remote = remote.map(core::RemoteFile::from);
        Ok(self.inner.mirror_done(&step.into(), remote.as_ref())?)
    }
}
