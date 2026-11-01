// SPDX-License-Identifier: GPL-3.0-or-later

//! The app lock (UI-26, M9): Inkstead asks for the face, finger or device
//! passcode when it opens and when it comes back after a while.
//!
//! The setting belongs to one device (locking a tablet shouldn't lock the
//! phone), so the apps keep its JSON in their own storage under
//! [`APP_LOCK_KEY`]. The core reads, cleans and writes it, and decides when
//! the lock screen shows, so the three apps behave the same. The check
//! itself is the system's (`LAContext`, `BiometricPrompt`, User
//! Authentication Kit); Inkstead stores no secret for it.
//!
//! The lock covers the interface only; the files stay as they are. Locked
//! notebooks (PAG-25, see `vault::locked`) keep their content encrypted.

use serde_json::{Map, Value, json};

/// The key of the setting in the apps' local storage.
pub const APP_LOCK_KEY: &str = "privacy.appLock";

/// "Lock after" choices in minutes; 0 locks as soon as the app leaves the
/// screen.
pub const APP_LOCK_AFTER: [u32; 4] = [0, 1, 5, 15];

/// The app lock setting of this device.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct AppLock {
    pub on: bool,
    /// One of [`APP_LOCK_AFTER`].
    pub after_minutes: u32,
    /// Quick capture (widget, shortcut) opens a blank note without
    /// unlocking, and shows nothing else.
    pub quick_capture: bool,
}

impl Default for AppLock {
    fn default() -> Self {
        AppLock {
            on: false,
            after_minutes: 0,
            quick_capture: true,
        }
    }
}

impl AppLock {
    /// Reads the stored value. Missing or damaged JSON gives the default
    /// (off); a "lock after" that isn't offered becomes the next shorter
    /// choice, so a damaged value never locks later than asked.
    pub fn parse(json: Option<&str>) -> Self {
        let defaults = AppLock::default();
        let Some(Value::Object(map)) = json.and_then(|j| serde_json::from_str(j).ok()) else {
            return defaults;
        };
        let after = map
            .get("after")
            .and_then(Value::as_u64)
            .map_or(defaults.after_minutes, |m| {
                APP_LOCK_AFTER
                    .iter()
                    .rev()
                    .copied()
                    .find(|c| u64::from(*c) <= m)
                    .unwrap_or(0)
            });
        AppLock {
            on: map.get("on").and_then(Value::as_bool).unwrap_or(false),
            after_minutes: after,
            quick_capture: map
                .get("quickCapture")
                .and_then(Value::as_bool)
                .unwrap_or(defaults.quick_capture),
        }
    }

    pub fn to_json(&self) -> String {
        let after = if APP_LOCK_AFTER.contains(&self.after_minutes) {
            self.after_minutes
        } else {
            0
        };
        let mut map = Map::new();
        map.insert("on".into(), Value::Bool(self.on));
        map.insert("after".into(), json!(after));
        map.insert("quickCapture".into(), Value::Bool(self.quick_capture));
        Value::Object(map).to_string()
    }

    /// Whether the lock screen shows when the app comes back to the screen.
    /// `left_at_ms` is when it left the screen (`None` when it is starting,
    /// which always locks); `now_ms` the time now. A clock that went back
    /// locks too.
    pub fn locks_on_return(&self, left_at_ms: Option<i64>, now_ms: i64) -> bool {
        if !self.on {
            return false;
        }
        let Some(left) = left_at_ms else {
            return true;
        };
        if self.after_minutes == 0 || now_ms < left {
            return true;
        }
        now_ms - left >= i64::from(self.after_minutes) * 60_000
    }

    /// Whether a quick capture may open its blank note while locked.
    pub fn captures_while_locked(&self) -> bool {
        !self.on || self.quick_capture
    }
}

/// Whether the app switcher must show a blank screen instead of the app:
/// while the app lock is on, and while a locked notebook (PAG-25) is open.
pub fn hides_in_app_switcher(lock: &AppLock, locked_notebook_open: bool) -> bool {
    lock.on || locked_notebook_open
}

#[cfg(test)]
mod tests {
    use super::*;

    const MIN: i64 = 60_000;

    #[test]
    fn missing_or_damaged_json_is_off() {
        assert_eq!(AppLock::parse(None), AppLock::default());
        assert_eq!(AppLock::parse(Some("{not json")), AppLock::default());
        assert_eq!(AppLock::parse(Some("[1]")), AppLock::default());
        assert!(!AppLock::default().on);
        assert!(AppLock::default().quick_capture);
    }

    #[test]
    fn the_setting_reads_back() {
        let lock = AppLock {
            on: true,
            after_minutes: 5,
            quick_capture: false,
        };
        assert_eq!(AppLock::parse(Some(&lock.to_json())), lock);
        let value: serde_json::Value = serde_json::from_str(&lock.to_json()).unwrap();
        assert_eq!(
            value,
            json!({"on": true, "after": 5, "quickCapture": false})
        );
    }

    #[test]
    fn an_odd_lock_after_rounds_down() {
        let read = |after: &str| AppLock::parse(Some(&format!(r#"{{"on":true,"after":{after}}}"#)));
        assert_eq!(read("3").after_minutes, 1);
        assert_eq!(read("60").after_minutes, 15);
        assert_eq!(read("15").after_minutes, 15);
        assert_eq!(read("-2").after_minutes, 0);
        assert_eq!(read("\"5\"").after_minutes, 0);
        let odd = AppLock {
            on: true,
            after_minutes: 7,
            quick_capture: true,
        };
        assert!(odd.to_json().contains(r#""after":0"#));
    }

    #[test]
    fn off_never_locks() {
        let lock = AppLock::default();
        assert!(!lock.locks_on_return(None, 0));
        assert!(!lock.locks_on_return(Some(0), 100 * MIN));
    }

    #[test]
    fn it_locks_when_starting_and_after_the_time_away() {
        let mut lock = AppLock {
            on: true,
            after_minutes: 0,
            quick_capture: true,
        };
        assert!(lock.locks_on_return(None, 10 * MIN));
        assert!(lock.locks_on_return(Some(10 * MIN), 10 * MIN));
        lock.after_minutes = 5;
        assert!(lock.locks_on_return(None, 10 * MIN));
        assert!(!lock.locks_on_return(Some(10 * MIN), 14 * MIN));
        assert!(lock.locks_on_return(Some(10 * MIN), 15 * MIN));
        // A clock that went back doesn't keep the app open.
        assert!(lock.locks_on_return(Some(10 * MIN), 9 * MIN));
    }

    #[test]
    fn quick_capture_follows_its_switch() {
        let mut lock = AppLock {
            on: true,
            after_minutes: 1,
            quick_capture: true,
        };
        assert!(lock.captures_while_locked());
        lock.quick_capture = false;
        assert!(!lock.captures_while_locked());
        lock.on = false;
        assert!(lock.captures_while_locked());
    }

    #[test]
    fn the_app_switcher_is_blank_while_locked_or_with_a_locked_notebook() {
        let off = AppLock::default();
        assert!(!hides_in_app_switcher(&off, false));
        assert!(hides_in_app_switcher(&off, true));
        let on = AppLock {
            on: true,
            ..AppLock::default()
        };
        assert!(hides_in_app_switcher(&on, false));
    }
}
