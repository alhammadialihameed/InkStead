// SPDX-License-Identifier: GPL-3.0-or-later

//! Backups to WebDAV and Nextcloud or to a folder (SYN-19), restoring them
//! (SYN-22) and Nextcloud Login Flow v2, for ArkTS. The app keeps the app password in the Asset Store and passes
//! it to each call; the core never stores it. The calls that reach the
//! server return Promises and run on a worker thread.

// The free functions are called only from ArkTS.
#![cfg_attr(test, allow(dead_code))]

use std::sync::Arc;

use inkstead_core as core;
use napi_derive_ohos::napi;
use napi_ohos::bindgen_prelude::{AsyncTask, ToNapiValue, TypeName};
use napi_ohos::{Env, Error, Result, Task};

use crate::{InkLibrary, Js, to_js_error};

/// `'off' | 'daily' | 'weekly'`.
#[napi(string_enum = "lowercase")]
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

#[napi(object)]
pub struct BackupSettings {
    /// Empty when no server is set up.
    pub url: String,
    pub user: String,
    /// The backup folder's path; empty when backups go to a server.
    pub folder: String,
    pub folder_label: String,
    pub folder_direct: bool,
    pub schedule: BackupSchedule,
    /// Unix milliseconds; 0 for never.
    pub last_backup_ms: i64,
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

#[napi(object)]
pub struct BackupEntry {
    pub name: String,
    pub library: String,
    /// Bytes.
    pub size: f64,
    pub created_ms: i64,
    /// Restoring it needs the password for encrypted notes.
    pub encrypted: bool,
}

impl From<core::BackupEntry> for BackupEntry {
    fn from(e: core::BackupEntry) -> Self {
        BackupEntry {
            name: e.name,
            library: e.library,
            size: e.size as f64,
            created_ms: e.created_ms,
            encrypted: e.encrypted,
        }
    }
}

type Run<T> = Box<dyn FnOnce() -> core::Result<T> + Send>;

/// A backup call on a worker thread.
pub struct BackupTask<T: Send + 'static>(Option<Run<T>>);

impl<T> BackupTask<T>
where
    T: ToNapiValue + TypeName + Send + 'static,
{
    pub(crate) fn new(run: impl FnOnce() -> core::Result<T> + Send + 'static) -> AsyncTask<Self> {
        AsyncTask::new(BackupTask(Some(Box::new(run))))
    }
}

impl<T> Task for BackupTask<T>
where
    T: ToNapiValue + TypeName + Send + 'static,
{
    type Output = T;
    type JsValue = T;

    fn compute(&mut self) -> Result<Self::Output> {
        let run = self
            .0
            .take()
            .ok_or_else(|| Error::from_reason("already run"))?;
        run().map_err(to_js_error)
    }

    fn resolve(&mut self, _env: Env, output: Self::Output) -> Result<Self::JsValue> {
        Ok(output)
    }
}

fn entries(list: Vec<core::BackupEntry>) -> Vec<BackupEntry> {
    list.into_iter().map(Into::into).collect()
}

/// A started Nextcloud Login Flow v2: open `loginUrl`, then poll.
#[napi(object)]
pub struct NextcloudLogin {
    pub login_url: String,
    pub poll_endpoint: String,
    pub poll_token: String,
}

/// The app password the server handed over.
#[napi(object)]
pub struct NextcloudCredentials {
    pub server: String,
    pub login_name: String,
    pub app_password: String,
    /// The files folder over WebDAV.
    pub webdav_url: String,
}

#[napi(ts_return_type = "Promise<NextcloudLogin>")]
pub fn nextcloud_login_start(server: String) -> AsyncTask<BackupTask<NextcloudLogin>> {
    BackupTask::new(move || {
        core::nextcloud_login_start(&server).map(|l| NextcloudLogin {
            login_url: l.login_url,
            poll_endpoint: l.poll_endpoint,
            poll_token: l.poll_token,
        })
    })
}

/// Resolves to null while the person is still signing in.
#[napi(ts_return_type = "Promise<NextcloudCredentials | null>")]
pub fn nextcloud_login_poll(
    poll_endpoint: String,
    poll_token: String,
) -> AsyncTask<BackupTask<Option<NextcloudCredentials>>> {
    BackupTask::new(move || {
        core::nextcloud_login_poll(&poll_endpoint, &poll_token).map(|c| {
            c.map(|c| NextcloudCredentials {
                server: c.server,
                login_name: c.login_name,
                app_password: c.app_password,
                webdav_url: c.webdav_url,
            })
        })
    })
}

/// For the WorkScheduler extension, which runs in its own process: makes
/// the library's backup when one is due without opening the library.
/// Resolves to null when none was due.
#[napi(ts_return_type = "Promise<BackupEntry | null>")]
pub fn back_up_closed_library(
    root: String,
    app_data_dir: String,
    password: String,
) -> AsyncTask<BackupTask<Option<BackupEntry>>> {
    BackupTask::new(move || {
        core::back_up_closed_library(&root, &app_data_dir, &password).map(|e| e.map(Into::into))
    })
}

#[napi(ts_return_type = "Promise<BackupEntry[]>")]
pub fn list_folder_backups(folder: String) -> AsyncTask<BackupTask<Vec<BackupEntry>>> {
    BackupTask::new(move || core::list_folder_backups(&folder).map(entries))
}

/// Restores a backup from a folder as a new library; an empty
/// `backupPassword` for one that isn't encrypted.
#[napi(ts_return_type = "Promise<string>")]
pub fn restore_folder_backup(
    folder: String,
    name: String,
    backup_password: String,
    target_dir: String,
) -> AsyncTask<BackupTask<String>> {
    BackupTask::new(move || {
        core::restore_folder_backup(&folder, &name, &backup_password, &target_dir)
    })
}

#[napi(ts_return_type = "Promise<void>")]
pub fn check_folder_backup_password(
    folder: String,
    name: String,
    backup_password: String,
) -> AsyncTask<BackupTask<()>> {
    BackupTask::new(move || core::check_folder_backup_password(&folder, &name, &backup_password))
}

/// Checks the address and sign-in; resolves to the WebDAV folder that
/// answered.
#[napi(ts_return_type = "Promise<string>")]
pub fn webdav_check(url: String, user: String, password: String) -> AsyncTask<BackupTask<String>> {
    BackupTask::new(move || core::webdav_check(&url, &user, &password))
}

#[napi(ts_return_type = "Promise<BackupEntry[]>")]
pub fn list_webdav_backups(
    url: String,
    user: String,
    password: String,
) -> AsyncTask<BackupTask<Vec<BackupEntry>>> {
    BackupTask::new(move || core::list_webdav_backups(&url, &user, &password).map(entries))
}

/// Unpacks a backup into the empty folder `targetDir` as a new library;
/// resolves to its name.
#[napi(ts_return_type = "Promise<string>")]
pub fn restore_webdav_backup(
    url: String,
    user: String,
    password: String,
    name: String,
    target_dir: String,
) -> AsyncTask<BackupTask<String>> {
    BackupTask::new(move || core::restore_webdav_backup(&url, &user, &password, &name, &target_dir))
}

/// Checks the password (or recovery code) of an encrypted backup without
/// downloading it; rejects with `wrong password`. A backup that isn't
/// encrypted always passes.
#[napi(ts_return_type = "Promise<void>")]
pub fn check_webdav_backup_password(
    url: String,
    user: String,
    password: String,
    name: String,
    backup_password: String,
) -> AsyncTask<BackupTask<()>> {
    BackupTask::new(move || {
        core::check_webdav_backup_password(&url, &user, &password, &name, &backup_password)
    })
}

/// Restores a backup that may be encrypted: `backupPassword` is the
/// password for encrypted notes of the library it came from, or its
/// recovery code (ignored for a backup that isn't encrypted). Rejects with
/// `wrong password`, or the core's message when the backup is damaged.
#[napi(ts_return_type = "Promise<string>")]
pub fn restore_webdav_backup_with_password(
    url: String,
    user: String,
    password: String,
    name: String,
    backup_password: String,
    target_dir: String,
) -> AsyncTask<BackupTask<String>> {
    BackupTask::new(move || {
        core::restore_webdav_backup_with_password(
            &url,
            &user,
            &password,
            &name,
            &backup_password,
            &target_dir,
        )
    })
}

#[napi]
impl InkLibrary {
    #[napi]
    pub fn backup_settings(&self) -> BackupSettings {
        self.inner.backup_settings().into()
    }

    #[napi(ts_return_type = "Promise<BackupSettings>")]
    pub fn connect_webdav(
        &self,
        url: String,
        user: String,
        password: String,
    ) -> AsyncTask<BackupTask<BackupSettings>> {
        let lib = Arc::clone(&self.inner);
        BackupTask::new(move || lib.connect_webdav(&url, &user, &password).map(Into::into))
    }

    /// Makes the folder at `folder` (a path) the backup place instead of a
    /// server.
    #[napi]
    pub fn set_backup_folder(&self, folder: String, label: String) -> Result<BackupSettings> {
        self.inner
            .set_backup_folder(&folder, &label, true)
            .map(Into::into)
            .js()
    }

    /// Forgets the server or folder; the backups in it stay.
    #[napi]
    pub fn disconnect_webdav(&self) -> Result<()> {
        self.inner.disconnect_webdav().js()
    }

    /// "Encrypt backup"; on needs the password for encrypted notes to be
    /// set up.
    #[napi]
    pub fn set_backup_encryption(&self, on: bool) -> Result<()> {
        self.inner.set_backup_encryption(on).js()
    }

    #[napi]
    pub fn set_backup_schedule(&self, schedule: BackupSchedule) -> Result<()> {
        self.inner.set_backup_schedule(schedule.into()).js()
    }

    #[napi]
    pub fn backup_due(&self) -> bool {
        self.inner.backup_due()
    }

    #[napi(ts_return_type = "Promise<BackupEntry>")]
    pub fn back_up_now(&self, password: String) -> AsyncTask<BackupTask<BackupEntry>> {
        let lib = Arc::clone(&self.inner);
        BackupTask::new(move || lib.back_up_now(&password).map(Into::into))
    }

    #[napi(ts_return_type = "Promise<BackupEntry[]>")]
    pub fn list_backups(&self, password: String) -> AsyncTask<BackupTask<Vec<BackupEntry>>> {
        let lib = Arc::clone(&self.inner);
        BackupTask::new(move || lib.list_backups(&password).map(entries))
    }
}
