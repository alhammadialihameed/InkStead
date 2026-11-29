// SPDX-License-Identifier: GPL-3.0-or-later

//! When the HUKS store (secrets.rs) may make its key. A new key can never open the items sealed under the old one, so
//! the store makes one only when HUKS says there is none, the device has shown it is unlocked, and no sealed item would
//! be lost by it: items left by an earlier key are moved aside first, kept, never deleted. Pure, so it is tested on any
//! host (tests/key_guard.rs).

/// What HUKS answered when asked whether the key exists.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum KeyAnswer {
    Exists,
    /// `OH_HUKS_ERR_CODE_ITEM_NOT_EXIST`.
    Missing,
    /// Any other error (busy, the service unreachable, storage not ready).
    Failed,
}

/// What the store does before it seals an item.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum KeyStep {
    /// The key is there.
    Use,
    /// No key and no item sealed under one: make it.
    Make,
    /// No key, but items sealed under an earlier one are here: move their folder aside (kept), then make a new key.
    SetAsideThenMake,
    /// Not now: HUKS failed, the keys folder cannot be read (the device has not been unlocked since it started, and
    /// HUKS may answer "missing" for a key it cannot reach yet), or the items cannot be listed. Nothing is made; the
    /// write fails, the core keeps the secrets in its file, and the next save tries again.
    NotNow,
}

/// `keys_dir_readable`: the app's keys folder (credential-encrypted storage) can be listed, which proves the unlock.
/// `items`: whether sealed items are in the secrets folder; `None` when it could not be listed.
pub fn key_step(answer: KeyAnswer, keys_dir_readable: bool, items: Option<bool>) -> KeyStep {
    match answer {
        KeyAnswer::Exists => KeyStep::Use,
        KeyAnswer::Failed => KeyStep::NotNow,
        KeyAnswer::Missing if !keys_dir_readable => KeyStep::NotNow,
        KeyAnswer::Missing => match items {
            None => KeyStep::NotNow,
            Some(true) => KeyStep::SetAsideThenMake,
            Some(false) => KeyStep::Make,
        },
    }
}

/// The name the old items' folder is moved to: `secrets-orphaned-<unix ms>`.
pub fn orphaned_name(unix_ms: u128) -> String {
    format!("secrets-orphaned-{unix_ms}")
}
