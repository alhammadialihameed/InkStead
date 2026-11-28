// SPDX-License-Identifier: GPL-3.0-or-later

//! The platform's keystore for the device's secrets (docs/adr/0002-device-secrets-in-the-system-keystore.md):
//! the Keychain on Apple, the Android Keystore, HUKS on HarmonyOS. Register it with `set_secret_store` before any
//! library opens; the core then keeps the sync keys and the cloud accounts there instead of in files, and moves the
//! ones an earlier version wrote.

use std::sync::Arc;

use inkstead_core as core;

/// The app's keystore. Called on core threads; keep each call short. Items must stay on this device: not
/// synchronized, not restored to another device (Apple: a `ThisDeviceOnly` accessibility).
#[uniffi::export(callback_interface)]
pub trait SecretStore: Send + Sync {
    /// The item `name`, or `None` when there is none.
    fn get(&self, name: String) -> Option<Vec<u8>>;
    /// Writes (or replaces) the item; false when the keystore refused.
    fn set(&self, name: String, value: Vec<u8>) -> bool;
    /// Removes the item; nothing when there is none.
    fn remove(&self, name: String);
}

struct Store(Box<dyn SecretStore>);

impl core::secrets::SecretStore for Store {
    fn get(&self, name: &str) -> Option<Vec<u8>> {
        self.0.get(name.to_owned())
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
    core::secrets::set_secret_store(store.map(|s| Arc::new(Store(s)) as Arc<dyn core::secrets::SecretStore>));
}
