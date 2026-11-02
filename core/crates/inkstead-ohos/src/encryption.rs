// SPDX-License-Identifier: GPL-3.0-or-later

//! Per-file encryption (M8, SYN-23) for ArkTS. The calls that run scrypt
//! or rewrite the log return Promises and run on a worker thread. Errors
//! start with `locked:` while locked, and read `wrong password` or `the
//! password is too weak`.

// The free function is called only from ArkTS.
#![cfg_attr(test, allow(dead_code))]

use std::sync::Arc;

use inkstead_core as core;
use napi_derive_ohos::napi;
use napi_ohos::Result;
use napi_ohos::bindgen_prelude::AsyncTask;

use crate::backup::BackupTask;
use crate::library::LibraryItem;
use crate::{InkLibrary, to_js_error};

#[napi(object)]
pub struct EncryptionStatus {
    pub set_up: bool,
    pub unlocked: bool,
    pub has_recovery_code: bool,
    /// 1, 5, 15 or 60, or 0 for "when you leave Inkstead".
    pub auto_lock_minutes: u32,
    pub encrypted_notes: Vec<String>,
    pub encrypted_folders: Vec<String>,
    pub encrypted_notebooks: Vec<String>,
    pub locked_notebooks: Vec<String>,
    /// M9: titles of locked notebooks show while they may not open.
    pub show_locked_titles: bool,
}

impl From<core::EncryptionStatus> for EncryptionStatus {
    fn from(s: core::EncryptionStatus) -> Self {
        EncryptionStatus {
            set_up: s.set_up,
            unlocked: s.unlocked,
            has_recovery_code: s.has_recovery_code,
            auto_lock_minutes: s.auto_lock_minutes,
            encrypted_notes: s.encrypted_notes,
            encrypted_folders: s.encrypted_folders,
            encrypted_notebooks: s.encrypted_notebooks,
            locked_notebooks: s.locked_notebooks,
            show_locked_titles: s.show_locked_titles,
        }
    }
}

/// How strong a password is, 0 to 4; new passwords need at least 2.
#[napi]
pub fn password_strength(password: String) -> u32 {
    u32::from(core::password_strength(&password))
}

#[napi]
impl InkLibrary {
    #[napi]
    pub fn encryption_status(&self) -> Result<EncryptionStatus> {
        self.inner
            .encryption_status()
            .map(Into::into)
            .map_err(to_js_error)
    }

    /// Resolves to the recovery code when `recoveryCode` is true.
    #[napi(ts_return_type = "Promise<string | null>")]
    pub fn set_up_encryption(
        &self,
        password: String,
        recovery_code: bool,
    ) -> AsyncTask<BackupTask<Option<String>>> {
        let lib = Arc::clone(&self.inner);
        BackupTask::new(move || lib.set_up_encryption(&password, recovery_code))
    }

    #[napi(ts_return_type = "Promise<void>")]
    pub fn unlock_encryption(&self, password: String) -> AsyncTask<BackupTask<()>> {
        let lib = Arc::clone(&self.inner);
        BackupTask::new(move || lib.unlock_encryption(&password))
    }

    #[napi(ts_return_type = "Promise<void>")]
    pub fn unlock_encryption_with_key(&self, key: String) -> AsyncTask<BackupTask<()>> {
        let lib = Arc::clone(&self.inner);
        BackupTask::new(move || lib.unlock_encryption_with_key(&key))
    }

    #[napi]
    pub fn encryption_key(&self) -> Result<String> {
        self.inner.encryption_key().map_err(to_js_error)
    }

    #[napi(ts_return_type = "Promise<void>")]
    pub fn recover_encryption(
        &self,
        code: String,
        new_password: String,
    ) -> AsyncTask<BackupTask<()>> {
        let lib = Arc::clone(&self.inner);
        BackupTask::new(move || lib.recover_encryption(&code, &new_password))
    }

    #[napi(ts_return_type = "Promise<void>")]
    pub fn change_encryption_password(
        &self,
        old_password: String,
        new_password: String,
    ) -> AsyncTask<BackupTask<()>> {
        let lib = Arc::clone(&self.inner);
        BackupTask::new(move || lib.change_encryption_password(&old_password, &new_password))
    }

    #[napi(ts_return_type = "Promise<string>")]
    pub fn new_encryption_recovery_code(&self) -> AsyncTask<BackupTask<String>> {
        let lib = Arc::clone(&self.inner);
        BackupTask::new(move || lib.new_encryption_recovery_code())
    }

    #[napi]
    pub fn remove_encryption_recovery_code(&self) -> Result<()> {
        self.inner
            .remove_encryption_recovery_code()
            .map_err(to_js_error)
    }

    #[napi]
    pub fn set_encryption_auto_lock(&self, minutes: u32) -> Result<()> {
        self.inner
            .set_encryption_auto_lock(minutes)
            .map_err(to_js_error)
    }

    #[napi]
    pub fn set_show_locked_titles(&self, show: bool) -> Result<()> {
        self.inner.set_show_locked_titles(show).map_err(to_js_error)
    }

    #[napi]
    pub fn lock_encryption(&self) -> Result<()> {
        self.inner.lock_encryption().map_err(to_js_error)
    }

    /// Call every 30 seconds and when the app comes back or leaves.
    #[napi]
    pub fn lock_encryption_if_idle(&self, in_background: bool) -> Result<bool> {
        self.inner
            .lock_encryption_if_idle(in_background)
            .map_err(to_js_error)
    }

    #[napi]
    pub fn is_encrypted(&self, path: String) -> Result<bool> {
        self.inner.is_encrypted(&path).map_err(to_js_error)
    }

    #[napi(ts_return_type = "Promise<LibraryItem>")]
    pub fn encrypt_item(&self, path: String) -> AsyncTask<BackupTask<LibraryItem>> {
        let lib = Arc::clone(&self.inner);
        BackupTask::new(move || lib.encrypt_item(&path).map(Into::into))
    }

    #[napi(ts_return_type = "Promise<LibraryItem>")]
    pub fn decrypt_item(&self, path: String) -> AsyncTask<BackupTask<LibraryItem>> {
        let lib = Arc::clone(&self.inner);
        BackupTask::new(move || lib.decrypt_item(&path).map(Into::into))
    }
}
