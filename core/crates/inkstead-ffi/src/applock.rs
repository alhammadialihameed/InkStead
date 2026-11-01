// SPDX-License-Identifier: GPL-3.0-or-later

//! The app lock and locked notebooks (M9, UI-26 and PAG-25). The app lock
//! setting is stored by the app on its own device; the core decides when
//! the lock screen shows. A locked notebook is an encrypted notebook that
//! asks for the face, finger or passcode each time it opens.

use inkstead_core as core;
use inkstead_core::applock;

use crate::{InkLibrary, InksteadError, LibraryItem};

/// The app lock setting of this device.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct AppLock {
    pub on: bool,
    /// 0, 1, 5 or 15; 0 locks as soon as the app leaves the screen.
    pub after_minutes: u32,
    /// Quick capture opens a blank note without unlocking.
    pub quick_capture: bool,
}

impl AppLock {
    fn core(&self) -> applock::AppLock {
        applock::AppLock {
            on: self.on,
            after_minutes: self.after_minutes,
            quick_capture: self.quick_capture,
        }
    }
}

impl From<applock::AppLock> for AppLock {
    fn from(l: applock::AppLock) -> Self {
        AppLock {
            on: l.on,
            after_minutes: l.after_minutes,
            quick_capture: l.quick_capture,
        }
    }
}

/// What has to happen before a notebook (or encrypted note) opens.
#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum NotebookAccess {
    /// It opens now.
    Open,
    /// A locked notebook: ask the system for the face, finger or passcode,
    /// then call `grant_notebook`.
    Authenticate,
    /// The library is locked: show the lock screen for encrypted notes; for
    /// a locked notebook call `grant_notebook` after it unlocked.
    Unlock,
}

impl From<core::NotebookAccess> for NotebookAccess {
    fn from(a: core::NotebookAccess) -> Self {
        match a {
            core::NotebookAccess::Open => NotebookAccess::Open,
            core::NotebookAccess::Authenticate => NotebookAccess::Authenticate,
            core::NotebookAccess::Unlock => NotebookAccess::Unlock,
        }
    }
}

/// The key of the setting in the app's own storage, `privacy.appLock`.
#[uniffi::export]
pub fn app_lock_key() -> String {
    applock::APP_LOCK_KEY.to_owned()
}

/// The "Lock after" choices in minutes.
#[uniffi::export]
pub fn app_lock_after_choices() -> Vec<u32> {
    applock::APP_LOCK_AFTER.to_vec()
}

/// Reads the stored value; missing or damaged JSON gives the default (off).
#[uniffi::export]
pub fn app_lock_parse(json: Option<String>) -> AppLock {
    applock::AppLock::parse(json.as_deref()).into()
}

/// The JSON to store on this device.
#[uniffi::export]
pub fn app_lock_json(lock: AppLock) -> String {
    lock.core().to_json()
}

/// Whether the lock screen shows when the app comes back. `left_at_ms` is
/// when it left the screen, `None` when it is starting.
#[uniffi::export]
pub fn app_lock_locks_on_return(lock: AppLock, left_at_ms: Option<i64>, now_ms: i64) -> bool {
    lock.core().locks_on_return(left_at_ms, now_ms)
}

/// Whether a quick capture may open its blank note while locked.
#[uniffi::export]
pub fn app_lock_captures_while_locked(lock: AppLock) -> bool {
    lock.core().captures_while_locked()
}

/// Whether the app switcher must show a blank screen.
#[uniffi::export]
pub fn app_lock_hides_in_app_switcher(lock: AppLock, locked_notebook_open: bool) -> bool {
    applock::hides_in_app_switcher(&lock.core(), locked_notebook_open)
}

#[uniffi::export]
impl InkLibrary {
    /// What has to happen before the item at `path` opens.
    pub fn notebook_access(&self, path: String) -> Result<NotebookAccess, InksteadError> {
        Ok(self.inner.notebook_access(&path)?.into())
    }

    /// Lets a locked notebook open until it locks again; after the system
    /// checked the person, or after the lock screen unlocked the library.
    pub fn grant_notebook(&self, path: String) -> Result<(), InksteadError> {
        Ok(self.inner.grant_notebook(&path)?)
    }

    /// Locks a notebook (encrypting it first). Needs the library unlocked.
    pub fn lock_notebook(&self, path: String) -> Result<LibraryItem, InksteadError> {
        Ok(self.inner.lock_notebook(&path)?.into())
    }

    /// Removes the lock and the encryption. The notebook must be open
    /// (granted) first.
    pub fn remove_notebook_lock(&self, path: String) -> Result<LibraryItem, InksteadError> {
        Ok(self.inner.remove_notebook_lock(&path)?.into())
    }

    /// "Lock now": closes every open locked notebook.
    pub fn lock_notebooks(&self) -> Result<(), InksteadError> {
        Ok(self.inner.lock_notebooks()?)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_app_lock_round_trips_and_locks() {
        let lock = AppLock {
            on: true,
            after_minutes: 5,
            quick_capture: false,
        };
        assert_eq!(app_lock_parse(Some(app_lock_json(lock.clone()))), lock);
        assert!(!app_lock_parse(None).on);
        assert_eq!(app_lock_key(), "privacy.appLock");
        assert_eq!(app_lock_after_choices(), [0, 1, 5, 15]);
        assert!(app_lock_locks_on_return(lock.clone(), None, 0));
        assert!(!app_lock_locks_on_return(lock.clone(), Some(0), 60_000));
        assert!(app_lock_locks_on_return(lock.clone(), Some(0), 300_000));
        assert!(!app_lock_captures_while_locked(lock.clone()));
        assert!(app_lock_hides_in_app_switcher(lock, false));
    }
}
