// SPDX-License-Identifier: GPL-3.0-or-later
//! Where a device's secrets live (docs/adr/0002-device-secrets-in-the-system-keystore.md, spec 08 privacy point 6,
//! SYN-03): in the platform's keystore (Keychain, Android Keystore, HUKS), never in files, once the app registers a
//! [`SecretStore`]. Without one (the tests, a platform that has none yet) the core keeps them in its files, as before.
//!
//! The secrets of a library's sync (`sync.json`: the identity, device and box seeds, the library keys and the recovery
//! secret) are one item, `sync/<library id>`; a cloud folder's accounts (`cloud.json`: refresh tokens, WebDAV app
//! passwords) are another, `cloud/<library id>`. A move from the files is verified by reading the item back before
//! the file loses its secrets, and a failure anywhere leaves the file as it was, to try again at the next load.

use std::path::Path;
use std::sync::{Arc, RwLock};

/// What the keystore answered for an item.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum SecretRead {
    Found(Vec<u8>),
    /// There is no such item.
    NotFound,
    /// The keystore cannot be read now (Apple: before the first unlock, `errSecInteractionNotAllowed`). Not the same
    /// as missing: sync waits and tries again; it never takes this for lost keys.
    Unavailable,
}

/// The platform's keystore, from the app. Called on core threads, sometimes while the core holds a lock: each call
/// must be short, must never call into Inkstead, and must never wait on the main thread.
pub trait SecretStore: Send + Sync {
    /// The item `name`.
    fn get(&self, name: &str) -> SecretRead;
    /// Writes (or replaces) the item `name`; false when the keystore refused.
    fn set(&self, name: &str, value: &[u8]) -> bool;
    /// Removes the item `name`; nothing when there is none.
    fn remove(&self, name: &str);
}

static STORE: RwLock<Option<Arc<dyn SecretStore>>> = RwLock::new(None);

/// Registers the app's keystore, before any library opens. `None` goes back to files.
pub fn set_secret_store(store: Option<Arc<dyn SecretStore>>) {
    *STORE.write().unwrap_or_else(|e| e.into_inner()) = store;
}

/// The registered keystore, if any.
pub(crate) fn current() -> Option<Arc<dyn SecretStore>> {
    STORE.read().unwrap_or_else(|e| e.into_inner()).clone()
}

/// Writes `value` and reads it back: true only when the keystore now holds exactly `value`.
pub(crate) fn put_verified(store: &dyn SecretStore, name: &str, value: &[u8]) -> bool {
    store.set(name, value) && store.get(name) == SecretRead::Found(value.to_vec())
}

/// The item's name for a library's private data folder (`<app-data>/libraries/<id>`): `<kind>/<id>`.
pub(crate) fn name(kind: &str, data_dir: &Path) -> String {
    let id = data_dir
        .file_name()
        .map(|n| n.to_string_lossy().into_owned())
        .unwrap_or_default();
    format!("{kind}/{id}")
}

/// A keystore in memory, for the tests; `refuse` makes every `set` fail, `forget` every `get` find nothing, and
/// `locked` every `get` unavailable (before the first unlock).
#[cfg(test)]
#[derive(Default)]
pub(crate) struct MemoryStore {
    pub items: std::sync::Mutex<std::collections::HashMap<String, Vec<u8>>>,
    pub refuse: std::sync::atomic::AtomicBool,
    pub forget: std::sync::atomic::AtomicBool,
    pub locked: std::sync::atomic::AtomicBool,
}

#[cfg(test)]
impl SecretStore for MemoryStore {
    fn get(&self, name: &str) -> SecretRead {
        if self.locked.load(std::sync::atomic::Ordering::SeqCst) {
            return SecretRead::Unavailable;
        }
        if self.forget.load(std::sync::atomic::Ordering::SeqCst) {
            return SecretRead::NotFound;
        }
        match self.items.lock().unwrap().get(name) {
            Some(v) => SecretRead::Found(v.clone()),
            None => SecretRead::NotFound,
        }
    }

    fn set(&self, name: &str, value: &[u8]) -> bool {
        if self.refuse.load(std::sync::atomic::Ordering::SeqCst) {
            return false;
        }
        self.items
            .lock()
            .unwrap()
            .insert(name.to_owned(), value.to_vec());
        true
    }

    fn remove(&self, name: &str) {
        self.items.lock().unwrap().remove(name);
    }
}
