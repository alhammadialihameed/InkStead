// SPDX-License-Identifier: GPL-3.0-or-later

//! Backups to WebDAV and Nextcloud or to a folder (SYN-19), restoring
//! them (SYN-22), and Nextcloud Login Flow v2.
//! The app keeps the app password in the Keychain or Keystore and passes
//! it to each call; the core never stores it. Every call that reaches the
//! server blocks: call it off the main thread.

use inkstead_core as core;

use crate::{InkLibrary, InksteadError};

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum BackupSchedule {
    Off,
    Daily,
    Weekly,
}

impl From<core::BackupSchedule> for BackupSchedule {
    fn from(s: core::BackupSchedule) -> Self {
        match s {
            core::BackupSchedule::Off => BackupSchedule::Off,
            core::BackupSchedule::Daily => BackupSchedule::Daily,
            core::BackupSchedule::Weekly => BackupSchedule::Weekly,
        }
    }
}

impl From<BackupSchedule> for core::BackupSchedule {
    fn from(s: BackupSchedule) -> Self {
        match s {
            BackupSchedule::Off => core::BackupSchedule::Off,
            BackupSchedule::Daily => core::BackupSchedule::Daily,
            BackupSchedule::Weekly => core::BackupSchedule::Weekly,
        }
    }
}

/// The backup settings; `url` is empty when no server is set up.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct BackupSettings {
    pub url: String,
    pub user: String,
    /// The backup folder (a path, or an Android tree URI); empty when
    /// backups go to a server or nowhere.
    pub folder: String,
    pub folder_label: String,
    /// The core writes into `folder` itself; false when the app copies.
    pub folder_direct: bool,
    pub schedule: BackupSchedule,
    /// Unix milliseconds; 0 for never.
    pub last_backup_ms: i64,
    /// Why the last attempt failed; empty after a success.
    pub last_error: String,
    /// Backups are encrypted with the password for encrypted notes.
    pub encrypt: bool,
}

impl From<core::BackupSettings> for BackupSettings {
    fn from(s: core::BackupSettings) -> Self {
        BackupSettings {
            url: s.url,
            user: s.user,
            folder: s.folder,
            folder_label: s.folder_label,
            folder_direct: s.folder_direct,
            schedule: s.schedule.into(),
            last_backup_ms: s.last_backup_ms,
            last_error: s.last_error,
            encrypt: s.encrypt,
        }
    }
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct BackupEntry {
    pub name: String,
    pub library: String,
    pub size: u64,
    pub created_ms: i64,
    /// Restoring it needs the password for encrypted notes.
    pub encrypted: bool,
}

impl From<core::BackupEntry> for BackupEntry {
    fn from(e: core::BackupEntry) -> Self {
        BackupEntry {
            name: e.name,
            library: e.library,
            size: e.size,
            created_ms: e.created_ms,
            encrypted: e.encrypted,
        }
    }
}

/// A backup `make_backup_in` wrote for the app to copy.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct BackupMade {
    pub entry: BackupEntry,
    /// The file names written, the backup's zip last.
    pub files: Vec<String>,
}

/// A started Nextcloud Login Flow v2: open `login_url`, then poll.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct NextcloudLogin {
    pub login_url: String,
    pub poll_endpoint: String,
    pub poll_token: String,
}

/// The app password the server handed over.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct NextcloudCredentials {
    pub server: String,
    pub login_name: String,
    pub app_password: String,
    /// The files folder over WebDAV, for `connect_webdav` and
    /// `enable_webdav_sync`.
    pub webdav_url: String,
}

/// Starts Nextcloud Login Flow v2 on the server at `server`. Blocks.
#[uniffi::export]
pub fn nextcloud_login_start(server: String) -> Result<NextcloudLogin, InksteadError> {
    let l = core::nextcloud_login_start(&server)?;
    Ok(NextcloudLogin {
        login_url: l.login_url,
        poll_endpoint: l.poll_endpoint,
        poll_token: l.poll_token,
    })
}

/// `None` while the person is still signing in; poll every few seconds
/// for up to 20 minutes. Blocks.
#[uniffi::export]
pub fn nextcloud_login_poll(
    poll_endpoint: String,
    poll_token: String,
) -> Result<Option<NextcloudCredentials>, InksteadError> {
    Ok(
        core::nextcloud_login_poll(&poll_endpoint, &poll_token)?.map(|c| NextcloudCredentials {
            server: c.server,
            login_name: c.login_name,
            app_password: c.app_password,
            webdav_url: c.webdav_url,
        }),
    )
}

/// The backups in a folder on the device, newest first.
#[uniffi::export]
pub fn list_folder_backups(folder: String) -> Result<Vec<BackupEntry>, InksteadError> {
    Ok(core::list_folder_backups(&folder)?
        .into_iter()
        .map(Into::into)
        .collect())
}

/// Restores a backup from a folder on the device as a new library; an
/// empty `backup_password` for one that isn't encrypted.
#[uniffi::export]
pub fn restore_folder_backup(
    folder: String,
    name: String,
    backup_password: String,
    target_dir: String,
) -> Result<String, InksteadError> {
    Ok(core::restore_folder_backup(
        &folder,
        &name,
        &backup_password,
        &target_dir,
    )?)
}

#[uniffi::export]
pub fn check_folder_backup_password(
    folder: String,
    name: String,
    backup_password: String,
) -> Result<(), InksteadError> {
    Ok(core::check_folder_backup_password(
        &folder,
        &name,
        &backup_password,
    )?)
}

/// Checks the address and sign-in; returns the WebDAV folder that answered.
#[uniffi::export]
pub fn webdav_check(url: String, user: String, password: String) -> Result<String, InksteadError> {
    Ok(core::webdav_check(&url, &user, &password)?)
}

/// Every backup on the server, newest first.
#[uniffi::export]
pub fn list_webdav_backups(
    url: String,
    user: String,
    password: String,
) -> Result<Vec<BackupEntry>, InksteadError> {
    Ok(core::list_webdav_backups(&url, &user, &password)?
        .into_iter()
        .map(Into::into)
        .collect())
}

/// Unpacks the backup `name` into the empty folder `target_dir` as a new
/// library (new id, sync off); returns its name.
#[uniffi::export]
pub fn restore_webdav_backup(
    url: String,
    user: String,
    password: String,
    name: String,
    target_dir: String,
) -> Result<String, InksteadError> {
    Ok(core::restore_webdav_backup(
        &url,
        &user,
        &password,
        &name,
        &target_dir,
    )?)
}

/// Checks the password (or recovery code) of an encrypted backup without
/// downloading it; fails with `WrongPassword`. A backup that isn't
/// encrypted always passes.
#[uniffi::export]
pub fn check_webdav_backup_password(
    url: String,
    user: String,
    password: String,
    name: String,
    backup_password: String,
) -> Result<(), InksteadError> {
    Ok(core::check_webdav_backup_password(
        &url,
        &user,
        &password,
        &name,
        &backup_password,
    )?)
}

/// Restores a backup that may be encrypted: `backup_password` is the
/// password for encrypted notes of the library it came from, or its
/// recovery code (ignored for a backup that isn't encrypted). Fails with
/// `WrongPassword`, or `Sync` when the backup is damaged.
#[uniffi::export]
pub fn restore_webdav_backup_with_password(
    url: String,
    user: String,
    password: String,
    name: String,
    backup_password: String,
    target_dir: String,
) -> Result<String, InksteadError> {
    Ok(core::restore_webdav_backup_with_password(
        &url,
        &user,
        &password,
        &name,
        &backup_password,
        &target_dir,
    )?)
}

#[uniffi::export]
impl InkLibrary {
    pub fn backup_settings(&self) -> BackupSettings {
        self.inner.backup_settings().into()
    }

    /// Checks the sign-in, makes the `Inkstead` folder and keeps the
    /// address and user name.
    pub fn connect_webdav(
        &self,
        url: String,
        user: String,
        password: String,
    ) -> Result<BackupSettings, InksteadError> {
        Ok(self.inner.connect_webdav(&url, &user, &password)?.into())
    }

    /// Makes `folder` the backup place instead of a server; `direct` when
    /// the core can write there itself.
    pub fn set_backup_folder(
        &self,
        folder: String,
        label: String,
        direct: bool,
    ) -> Result<BackupSettings, InksteadError> {
        Ok(self
            .inner
            .set_backup_folder(&folder, &label, direct)?
            .into())
    }

    /// For a folder the app fills: writes the next backup into `dir`.
    pub fn make_backup_in(&self, dir: String) -> Result<BackupMade, InksteadError> {
        let m = self.inner.make_backup_in(&dir)?;
        Ok(BackupMade {
            entry: m.entry.into(),
            files: m.files,
        })
    }

    /// Ends a backup the app copied; returns the old files to delete.
    pub fn finish_backup(
        &self,
        newest: String,
        error: String,
        present: Vec<String>,
    ) -> Result<Vec<String>, InksteadError> {
        Ok(self.inner.finish_backup(&newest, &error, &present)?)
    }

    /// Forgets the server or folder; the backups in it stay.
    pub fn disconnect_webdav(&self) -> Result<(), InksteadError> {
        Ok(self.inner.disconnect_webdav()?)
    }

    /// "Encrypt backup"; on needs the password for encrypted notes to be
    /// set up.
    pub fn set_backup_encryption(&self, on: bool) -> Result<(), InksteadError> {
        Ok(self.inner.set_backup_encryption(on)?)
    }

    pub fn set_backup_schedule(&self, schedule: BackupSchedule) -> Result<(), InksteadError> {
        Ok(self.inner.set_backup_schedule(schedule.into())?)
    }

    /// True when a scheduled backup should run now.
    pub fn backup_due(&self) -> bool {
        self.inner.backup_due()
    }

    pub fn back_up_now(&self, password: String) -> Result<BackupEntry, InksteadError> {
        Ok(self.inner.back_up_now(&password)?.into())
    }

    pub fn list_backups(&self, password: String) -> Result<Vec<BackupEntry>, InksteadError> {
        Ok(self
            .inner
            .list_backups(&password)?
            .into_iter()
            .map(Into::into)
            .collect())
    }
}
