// SPDX-License-Identifier: GPL-3.0-or-later

//! The platform's keystore for the device's secrets (docs/adr/0002-device-secrets-in-the-system-keystore.md):
//! the Keychain on Apple, the Android Keystore, HUKS on HarmonyOS. Register it with `set_secret_store` before any
//! library opens; the core then keeps the sync keys and the cloud accounts there instead of in files, and moves the
//! ones an earlier version wrote.

use std::sync::Arc;

use inkstead_core as core;

/// What the keystore answered for an item.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum SecretRead {
    Found {
        value: Vec<u8>,
    },
    /// There is no such item.
    NotFound,
    /// The keystore cannot be read now (Apple: `errSecInteractionNotAllowed` before the first unlock). Never the same
    /// as `NotFound`: sync waits and tries again; lost keys would send the person to the recovery code.
    Unavailable,
}

/// The app's keystore. Called on core threads, sometimes while the core holds a lock: keep each call short, never
/// call into Inkstead from it, and never wait on the main thread. Items must stay on this device: not synchronized,
/// not restored to another device (Apple: `AfterFirstUnlockThisDeviceOnly`).
#[uniffi::export(callback_interface)]
pub trait SecretStore: Send + Sync {
    /// The item `name`.
    fn get(&self, name: String) -> SecretRead;
    /// Writes (or replaces) the item; false when the keystore refused.
    fn set(&self, name: String, value: Vec<u8>) -> bool;
    /// Removes the item; nothing when there is none.
    fn remove(&self, name: String);
}

struct Store(Box<dyn SecretStore>);

impl core::secrets::SecretStore for Store {
    fn get(&self, name: &str) -> core::secrets::SecretRead {
        match self.0.get(name.to_owned()) {
            SecretRead::Found { value } => core::secrets::SecretRead::Found(value),
            SecretRead::NotFound => core::secrets::SecretRead::NotFound,
            SecretRead::Unavailable => core::secrets::SecretRead::Unavailable,
        }
    }

    fn set(&self, name: &str, value: &[u8]) -> bool {
        self.0.set(name.to_owned(), value.to_vec())
    }

    fn remove(&self, name: &str) {
        self.0.remove(name.to_owned());
    }
}

/// Registers the app's keystore (or with `None`, goes back to files). Call once at launch, before a library opens.
#[uniffi::export]
pub fn set_secret_store(store: Option<Box<dyn SecretStore>>) {
    core::secrets::set_secret_store(
        store.map(|s| Arc::new(Store(s)) as Arc<dyn core::secrets::SecretStore>),
    );
}
