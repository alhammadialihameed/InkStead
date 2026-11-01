// SPDX-License-Identifier: GPL-3.0-or-later

//! The app lock and locked notebooks (M9), the same calls as the UniFFI
//! bindings. Locking and removing a lock encrypt or decrypt the notebook,
//! so they return Promises. `notebookAccess` answers `open`,
//! `authenticate` or `unlock`.

// The free functions are called only from ArkTS.
#![cfg_attr(test, allow(dead_code))]

use std::sync::Arc;

use inkstead_core as core;
use inkstead_core::applock;
use napi_derive_ohos::napi;
use napi_ohos::Result;
use napi_ohos::bindgen_prelude::AsyncTask;

use crate::backup::BackupTask;
use crate::library::LibraryItem;
use crate::{InkLibrary, to_js_error};

/// The app lock setting of this device. `afterMinutes`: 0, 1, 5 or 15.
#[napi(object)]
pub struct AppLock {
    pub on: bool,
    pub after_minutes: u32,
    pub quick_capture: bool,
}

fn core_lock(l: &AppLock) -> applock::AppLock {
    applock::AppLock {
        on: l.on,
        after_minutes: l.after_minutes,
        quick_capture: l.quick_capture,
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

fn access_name(a: core::NotebookAccess) -> String {
    match a {
        core::NotebookAccess::Open => "open",
        core::NotebookAccess::Authenticate => "authenticate",
        core::NotebookAccess::Unlock => "unlock",
    }
    .to_owned()
}

#[napi]
pub fn app_lock_key() -> String {
    applock::APP_LOCK_KEY.to_owned()
}

#[napi]
pub fn app_lock_after_choices() -> Vec<u32> {
    applock::APP_LOCK_AFTER.to_vec()
}

/// Missing or damaged JSON gives the default (off).
#[napi]
pub fn app_lock_parse(json: Option<String>) -> AppLock {
    applock::AppLock::parse(json.as_deref()).into()
}

#[napi]
pub fn app_lock_json(lock: AppLock) -> String {
    core_lock(&lock).to_json()
}

/// `leftAtMs`: when the app left the screen, `null` when it is starting.
#[napi]
pub fn app_lock_locks_on_return(lock: AppLock, left_at_ms: Option<i64>, now_ms: i64) -> bool {
    core_lock(&lock).locks_on_return(left_at_ms, now_ms)
}

#[napi]
pub fn app_lock_captures_while_locked(lock: AppLock) -> bool {
    core_lock(&lock).captures_while_locked()
}

#[napi]
pub fn app_lock_hides_in_app_switcher(lock: AppLock, locked_notebook_open: bool) -> bool {
    applock::hides_in_app_switcher(&core_lock(&lock), locked_notebook_open)
}

#[napi]
impl InkLibrary {
    #[napi(ts_return_type = "'open' | 'authenticate' | 'unlock'")]
    pub fn notebook_access(&self, path: String) -> Result<String> {
        self.inner
            .notebook_access(&path)
            .map(access_name)
            .map_err(to_js_error)
    }

    #[napi]
    pub fn grant_notebook(&self, path: String) -> Result<()> {
        self.inner.grant_notebook(&path).map_err(to_js_error)
    }

    #[napi(ts_return_type = "Promise<LibraryItem>")]
    pub fn lock_notebook(&self, path: String) -> AsyncTask<BackupTask<LibraryItem>> {
        let lib = Arc::clone(&self.inner);
        BackupTask::new(move || lib.lock_notebook(&path).map(Into::into))
    }

    #[napi(ts_return_type = "Promise<LibraryItem>")]
    pub fn remove_notebook_lock(&self, path: String) -> AsyncTask<BackupTask<LibraryItem>> {
        let lib = Arc::clone(&self.inner);
        BackupTask::new(move || lib.remove_notebook_lock(&path).map(Into::into))
    }

    #[napi]
    pub fn lock_notebooks(&self) -> Result<()> {
        self.inner.lock_notebooks().map_err(to_js_error)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn access_names_match_the_typings() {
        assert_eq!(access_name(core::NotebookAccess::Open), "open");
        assert_eq!(
            access_name(core::NotebookAccess::Authenticate),
            "authenticate"
        );
        assert_eq!(access_name(core::NotebookAccess::Unlock), "unlock");
        let lock = app_lock_parse(Some(r#"{"on":true,"after":1}"#.into()));
        assert!(lock.on && lock.after_minutes == 1 && lock.quick_capture);
        assert!(app_lock_locks_on_return(lock, Some(0), 60_000));
    }
}
