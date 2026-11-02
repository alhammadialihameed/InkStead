// SPDX-License-Identifier: GPL-3.0-or-later

//! Per-file encryption (M8, SYN-23): one password per library, encrypted
//! notes and folders, unlocking and locking. Unlocking with the password
//! runs scrypt (about a second): call it off the main thread.

use inkstead_core as core;

use crate::{InkLibrary, InksteadError, LibraryItem};

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct EncryptionStatus {
    /// A password has been chosen for this library.
    pub set_up: bool,
    pub unlocked: bool,
    pub has_recovery_code: bool,
    /// 1, 5, 15 or 60, or 0 for "when you leave Inkstead".
    pub auto_lock_minutes: u32,
    pub encrypted_notes: Vec<String>,
    pub encrypted_folders: Vec<String>,
    pub encrypted_notebooks: Vec<String>,
    /// M9: the locked notebooks, also in `encrypted_notebooks`.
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

/// How strong a password is, 0 (very weak) to 4 (strong). New passwords
/// need at least 2.
#[uniffi::export]
pub fn password_strength(password: String) -> u8 {
    core::password_strength(&password)
}

#[uniffi::export]
impl InkLibrary {
    pub fn encryption_status(&self) -> Result<EncryptionStatus, InksteadError> {
        Ok(self.inner.encryption_status()?.into())
    }

    /// Chooses the password and unlocks. Returns the recovery code when
    /// `recovery_code` is true; show it once.
    pub fn set_up_encryption(
        &self,
        password: String,
        recovery_code: bool,
    ) -> Result<Option<String>, InksteadError> {
        Ok(self.inner.set_up_encryption(&password, recovery_code)?)
    }

    pub fn unlock_encryption(&self, password: String) -> Result<(), InksteadError> {
        Ok(self.inner.unlock_encryption(&password)?)
    }

    /// Unlocks with the key kept behind biometrics.
    pub fn unlock_encryption_with_key(&self, key: String) -> Result<(), InksteadError> {
        Ok(self.inner.unlock_encryption_with_key(&key)?)
    }

    /// The key to keep behind biometrics; only while unlocked.
    pub fn encryption_key(&self) -> Result<String, InksteadError> {
        Ok(self.inner.encryption_key()?)
    }

    /// Unlocks with the recovery code and sets a new password.
    pub fn recover_encryption(
        &self,
        code: String,
        new_password: String,
    ) -> Result<(), InksteadError> {
        Ok(self.inner.recover_encryption(&code, &new_password)?)
    }

    pub fn change_encryption_password(
        &self,
        old_password: String,
        new_password: String,
    ) -> Result<(), InksteadError> {
        Ok(self
            .inner
            .change_encryption_password(&old_password, &new_password)?)
    }

    pub fn new_encryption_recovery_code(&self) -> Result<String, InksteadError> {
        Ok(self.inner.new_encryption_recovery_code()?)
    }

    pub fn remove_encryption_recovery_code(&self) -> Result<(), InksteadError> {
        Ok(self.inner.remove_encryption_recovery_code()?)
    }

    pub fn set_encryption_auto_lock(&self, minutes: u32) -> Result<(), InksteadError> {
        Ok(self.inner.set_encryption_auto_lock(minutes)?)
    }

    /// M9: whether titles of locked notebooks show while they may not open
    /// (synced; off by default).
    pub fn set_show_locked_titles(&self, show: bool) -> Result<(), InksteadError> {
        Ok(self.inner.set_show_locked_titles(show)?)
    }

    /// Saves and closes open encrypted notes, then drops the keys.
    pub fn lock_encryption(&self) -> Result<(), InksteadError> {
        Ok(self.inner.lock_encryption()?)
    }

    /// Call every 30 seconds and when the app comes back or leaves. True
    /// when it locked.
    pub fn lock_encryption_if_idle(&self, in_background: bool) -> Result<bool, InksteadError> {
        Ok(self.inner.lock_encryption_if_idle(in_background)?)
    }

    pub fn is_encrypted(&self, path: String) -> Result<bool, InksteadError> {
        Ok(self.inner.is_encrypted(&path)?)
    }

    /// Encrypts a Markdown note, or the notes in a folder and those made in
    /// it later. Needs the library unlocked.
    pub fn encrypt_item(&self, path: String) -> Result<LibraryItem, InksteadError> {
        Ok(self.inner.encrypt_item(&path)?.into())
    }

    /// Removes the encryption from a note, or from a folder and its notes.
    pub fn decrypt_item(&self, path: String) -> Result<LibraryItem, InksteadError> {
        Ok(self.inner.decrypt_item(&path)?.into())
    }
}
