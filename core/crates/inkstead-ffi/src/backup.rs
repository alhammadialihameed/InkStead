// SPDX-License-Identifier: GPL-3.0-or-later

//! Backups to WebDAV and Nextcloud (SYN-19) and restoring them (SYN-22).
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

    /// Forgets the server; the backups on it stay.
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
