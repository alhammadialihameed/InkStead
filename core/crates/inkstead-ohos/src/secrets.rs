// SPDX-License-Identifier: GPL-3.0-or-later

//! The device's secrets in HUKS (docs/adr/0002-device-secrets-in-the-system-keystore.md, spec 08 privacy point 6,
//! SYN-03). The core asks a `SecretStore` for its items (`sync/<library>`, `cloud/<library>`); on HarmonyOS each item
//! is sealed with AES-256-GCM under one HUKS key that never leaves the keystore, and the sealed bytes are kept in the
//! app's private keys folder (`filesDir/keys/secrets`, which the system backup never takes: check_harmony_backup).
//! A copy of the files on another device opens nothing, because the key stays in this device's HUKS.
//!
//! The key is stored at the credential level (CE): usable after the first unlock, so sync keeps working in the
//! background with the screen locked, as on Apple (`AfterFirstUnlockThisDeviceOnly`). Before the first unlock HUKS
//! and the folder cannot be read, and the store answers Unavailable, never NotFound: the core then waits instead of
//! sending the person to the recovery code.

use std::path::PathBuf;

use napi_derive_ohos::napi;

/// Registers this device's keystore with the core; call it before any library opens. `keys_dir` is the app-private
/// keys folder (`filesDir/keys`); the sealed items go in `secrets` under it. Only the first call registers. False
/// on a platform without HUKS, where the core keeps its files.
/// Only the napi glue calls it, which a build for the Mac's own tests (`cargo test`, clippy) leaves out.
#[napi]
#[cfg_attr(not(target_env = "ohos"), allow(dead_code))]
pub fn use_device_keystore(keys_dir: String) -> bool {
    imp::register(PathBuf::from(keys_dir))
}

#[cfg(not(target_env = "ohos"))]
mod imp {
    use std::path::PathBuf;

    #[allow(dead_code)]
    pub fn register(_: PathBuf) -> bool {
        false
    }
}

#[cfg(target_env = "ohos")]
mod imp {
    use std::fs::{self, File};
    use std::io::{self, Read, Write};
    use std::path::{Path, PathBuf};
    use std::ptr;
    use std::sync::{Arc, Mutex, Once};
    use std::time::{SystemTime, UNIX_EPOCH};

    use inkstead_core::secrets::{SecretRead, SecretStore, set_secret_store};

    use crate::key_guard::{KeyAnswer, KeyStep, key_step, orphaned_name};

    #[allow(non_camel_case_types, non_snake_case, dead_code)]
    mod ffi {
        use std::ffi::c_char;

        // native_huks_type.h
        pub const OH_HUKS_SUCCESS: i32 = 0;
        pub const OH_HUKS_ERR_CODE_CRYPTO_FAIL: i32 = 12000006;
        pub const OH_HUKS_ERR_CODE_ITEM_NOT_EXIST: i32 = 12000011;

        const TYPE_UINT: u32 = 2 << 28;
        const TYPE_BYTES: u32 = 5 << 28;
        pub const OH_HUKS_TAG_ALGORITHM: u32 = TYPE_UINT | 1;
        pub const OH_HUKS_TAG_PURPOSE: u32 = TYPE_UINT | 2;
        pub const OH_HUKS_TAG_KEY_SIZE: u32 = TYPE_UINT | 3;
        pub const OH_HUKS_TAG_PADDING: u32 = TYPE_UINT | 5;
        pub const OH_HUKS_TAG_BLOCK_MODE: u32 = TYPE_UINT | 6;
        pub const OH_HUKS_TAG_ASSOCIATED_DATA: u32 = TYPE_BYTES | 8;
        pub const OH_HUKS_TAG_NONCE: u32 = TYPE_BYTES | 9;
        pub const OH_HUKS_TAG_AUTH_STORAGE_LEVEL: u32 = TYPE_UINT | 316;
        pub const OH_HUKS_TAG_AE_TAG: u32 = TYPE_BYTES | 10009;

        pub const OH_HUKS_ALG_AES: u32 = 20;
        pub const OH_HUKS_AES_KEY_SIZE_256: u32 = 256;
        pub const OH_HUKS_KEY_PURPOSE_ENCRYPT: u32 = 1;
        pub const OH_HUKS_KEY_PURPOSE_DECRYPT: u32 = 2;
        pub const OH_HUKS_PADDING_NONE: u32 = 0;
        pub const OH_HUKS_MODE_GCM: u32 = 32;
        pub const OH_HUKS_AUTH_STORAGE_LEVEL_CE: u32 = 1;

        #[repr(C)]
        pub struct OH_Huks_Result {
            pub errorCode: i32,
            pub errorMsg: *const c_char,
            pub data: *mut u8,
        }

        #[repr(C)]
        #[derive(Clone, Copy)]
        pub struct OH_Huks_Blob {
            pub size: u32,
            pub data: *mut u8,
        }

        #[repr(C)]
        #[derive(Clone, Copy)]
        pub union OH_Huks_ParamValue {
            pub boolParam: bool,
            pub int32Param: i32,
            pub uint32Param: u32,
            pub uint64Param: u64,
            pub blob: OH_Huks_Blob,
        }

        #[repr(C)]
        #[derive(Clone, Copy)]
        pub struct OH_Huks_Param {
            pub tag: u32,
            pub value: OH_Huks_ParamValue,
        }

        /// Opaque here: built and freed by HUKS (`paramSetSize`, `paramsCnt`, then the params).
        #[repr(C)]
        pub struct OH_Huks_ParamSet {
            _private: [u8; 0],
        }

        #[link(name = "huks_ndk.z")]
        unsafe extern "C" {
            pub fn OH_Huks_InitParamSet(paramSet: *mut *mut OH_Huks_ParamSet) -> OH_Huks_Result;
            pub fn OH_Huks_AddParams(
                paramSet: *mut OH_Huks_ParamSet,
                params: *const OH_Huks_Param,
                paramCnt: u32,
            ) -> OH_Huks_Result;
            pub fn OH_Huks_BuildParamSet(paramSet: *mut *mut OH_Huks_ParamSet) -> OH_Huks_Result;
            pub fn OH_Huks_FreeParamSet(paramSet: *mut *mut OH_Huks_ParamSet);
            pub fn OH_Huks_GenerateKeyItem(
                keyAlias: *const OH_Huks_Blob,
                paramSetIn: *const OH_Huks_ParamSet,
                paramSetOut: *mut OH_Huks_ParamSet,
            ) -> OH_Huks_Result;
            pub fn OH_Huks_IsKeyItemExist(
                keyAlias: *const OH_Huks_Blob,
                paramSet: *const OH_Huks_ParamSet,
            ) -> OH_Huks_Result;
            pub fn OH_Huks_InitSession(
                keyAlias: *const OH_Huks_Blob,
                paramSet: *const OH_Huks_ParamSet,
                handle: *mut OH_Huks_Blob,
                token: *mut OH_Huks_Blob,
            ) -> OH_Huks_Result;
            pub fn OH_Huks_FinishSession(
                handle: *const OH_Huks_Blob,
                paramSet: *const OH_Huks_ParamSet,
                inData: *const OH_Huks_Blob,
                outData: *mut OH_Huks_Blob,
            ) -> OH_Huks_Result;
            pub fn OH_Huks_AbortSession(
                handle: *const OH_Huks_Blob,
                paramSet: *const OH_Huks_ParamSet,
            ) -> OH_Huks_Result;
        }
    }

    use ffi::*;

    /// The one HUKS key that seals every item; never exported.
    const ALIAS: &[u8] = b"org.inkstead.secrets.v1";
    /// A sealed item: `IKS1`, the 12-byte nonce, the ciphertext, the 16-byte GCM tag. The item's name is the
    /// associated data, so a file renamed to another item does not open.
    const MAGIC: &[u8; 4] = b"IKS1";
    const NONCE_LEN: usize = 12;
    const TAG_LEN: usize = 16;

    static REGISTERED: Once = Once::new();

    pub fn register(keys_dir: PathBuf) -> bool {
        REGISTERED.call_once(|| {
            set_secret_store(Some(Arc::new(HuksStore {
                dir: keys_dir.join("secrets"),
                keys_dir,
                lock: Mutex::new(()),
            })));
        });
        true
    }

    /// Why an item cannot be read: lost for good (the key or the item is gone, or the item is damaged), or not now.
    enum Fail {
        Gone,
        Later,
    }

    fn fail_of(code: i32) -> Fail {
        match code {
            // The key is gone (HUKS was reset) or the item was sealed by another key: it will never open.
            OH_HUKS_ERR_CODE_ITEM_NOT_EXIST | OH_HUKS_ERR_CODE_CRYPTO_FAIL => Fail::Gone,
            // Locked (before the first unlock), busy, the service unreachable: try again later.
            _ => Fail::Later,
        }
    }

    fn check(r: OH_Huks_Result) -> Result<(), i32> {
        if r.errorCode == OH_HUKS_SUCCESS {
            Ok(())
        } else {
            Err(r.errorCode)
        }
    }

    fn uint(tag: u32, value: u32) -> OH_Huks_Param {
        OH_Huks_Param {
            tag,
            value: OH_Huks_ParamValue { uint32Param: value },
        }
    }

    fn bytes(tag: u32, value: &[u8]) -> OH_Huks_Param {
        OH_Huks_Param {
            tag,
            value: OH_Huks_ParamValue { blob: blob(value) },
        }
    }

    /// A blob over `value`; HUKS only reads input blobs.
    fn blob(value: &[u8]) -> OH_Huks_Blob {
        OH_Huks_Blob {
            size: value.len() as u32,
            data: value.as_ptr().cast_mut(),
        }
    }

    /// A built parameter set, freed on drop. HUKS copies the blobs' bytes into it.
    struct ParamSet(*mut OH_Huks_ParamSet);

    impl ParamSet {
        fn new(params: &[OH_Huks_Param]) -> Result<Self, i32> {
            let mut set = ParamSet(ptr::null_mut());
            // SAFETY: HUKS allocates the set; `params` outlives the calls; Build may move the set, so it writes back.
            unsafe {
                check(OH_Huks_InitParamSet(&mut set.0))?;
                check(OH_Huks_AddParams(
                    set.0,
                    params.as_ptr(),
                    params.len() as u32,
                ))?;
                check(OH_Huks_BuildParamSet(&mut set.0))?;
            }
            Ok(set)
        }
    }

    impl Drop for ParamSet {
        fn drop(&mut self) {
            if !self.0.is_null() {
                // SAFETY: made by OH_Huks_InitParamSet; freed once.
                unsafe { OH_Huks_FreeParamSet(&mut self.0) };
            }
        }
    }

    fn key_params(purpose: u32) -> Vec<OH_Huks_Param> {
        vec![
            uint(OH_HUKS_TAG_ALGORITHM, OH_HUKS_ALG_AES),
            uint(OH_HUKS_TAG_KEY_SIZE, OH_HUKS_AES_KEY_SIZE_256),
            uint(OH_HUKS_TAG_PURPOSE, purpose),
            uint(OH_HUKS_TAG_PADDING, OH_HUKS_PADDING_NONE),
            uint(OH_HUKS_TAG_BLOCK_MODE, OH_HUKS_MODE_GCM),
            uint(
                OH_HUKS_TAG_AUTH_STORAGE_LEVEL,
                OH_HUKS_AUTH_STORAGE_LEVEL_CE,
            ),
        ]
    }

    /// Whether the key exists, as HUKS answers.
    fn key_answer() -> Result<KeyAnswer, i32> {
        let alias = blob(ALIAS);
        let query = ParamSet::new(&[uint(
            OH_HUKS_TAG_AUTH_STORAGE_LEVEL,
            OH_HUKS_AUTH_STORAGE_LEVEL_CE,
        )])?;
        // SAFETY: valid alias and set.
        Ok(
            match check(unsafe { OH_Huks_IsKeyItemExist(&alias, query.0) }) {
                Ok(()) => KeyAnswer::Exists,
                Err(OH_HUKS_ERR_CODE_ITEM_NOT_EXIST) => KeyAnswer::Missing,
                Err(_) => KeyAnswer::Failed,
            },
        )
    }

    fn generate_key() -> Result<(), i32> {
        let alias = blob(ALIAS);
        let set = ParamSet::new(&key_params(
            OH_HUKS_KEY_PURPOSE_ENCRYPT | OH_HUKS_KEY_PURPOSE_DECRYPT,
        ))?;
        // SAFETY: a symmetric key needs no output set.
        check(unsafe { OH_Huks_GenerateKeyItem(&alias, set.0, ptr::null_mut()) })
    }

    /// Flushes a folder's entries (a rename in it) to storage.
    fn sync_dir(dir: &Path) -> io::Result<()> {
        File::open(dir)?.sync_all()
    }

    /// One AES-GCM pass under the key. Encrypting returns the ciphertext with the tag after it; decrypting takes the
    /// ciphertext without the tag and `tag` apart.
    fn crypt(
        purpose: u32,
        nonce: &[u8],
        aad: &[u8],
        tag: Option<&[u8]>,
        input: &[u8],
    ) -> Result<Vec<u8>, i32> {
        let alias = blob(ALIAS);
        let mut params = key_params(purpose);
        params.push(bytes(OH_HUKS_TAG_NONCE, nonce));
        params.push(bytes(OH_HUKS_TAG_ASSOCIATED_DATA, aad));
        if let Some(tag) = tag {
            params.push(bytes(OH_HUKS_TAG_AE_TAG, tag));
        }
        let set = ParamSet::new(&params)?;
        let mut handle_bytes = [0u8; 8];
        let mut handle = OH_Huks_Blob {
            size: handle_bytes.len() as u32,
            data: handle_bytes.as_mut_ptr(),
        };
        // SAFETY: the handle buffer holds the session's u64.
        check(unsafe { OH_Huks_InitSession(&alias, set.0, &mut handle, ptr::null_mut()) })?;
        let mut out = vec![0u8; input.len() + TAG_LEN];
        let mut out_blob = OH_Huks_Blob {
            size: out.len() as u32,
            data: out.as_mut_ptr(),
        };
        let in_blob = blob(input);
        // SAFETY: `out` is large enough for the ciphertext and tag; HUKS writes the length it used.
        let done = check(unsafe { OH_Huks_FinishSession(&handle, set.0, &in_blob, &mut out_blob) });
        if let Err(e) = done {
            // SAFETY: the session is still open after a failed finish.
            let _ = unsafe { OH_Huks_AbortSession(&handle, set.0) };
            return Err(e);
        }
        out.truncate((out_blob.size as usize).min(out.len()));
        Ok(out)
    }

    fn random_nonce() -> io::Result<[u8; NONCE_LEN]> {
        let mut nonce = [0u8; NONCE_LEN];
        File::open("/dev/urandom")?.read_exact(&mut nonce)?;
        Ok(nonce)
    }

    /// The item's file: its name in hex, so `sync/<id>` needs no folders and no name can leave the folder.
    fn file_name(name: &str) -> String {
        let mut s: String = name.bytes().map(|b| format!("{b:02x}")).collect();
        s.push_str(".item");
        s
    }

    struct HuksStore {
        keys_dir: PathBuf,
        dir: PathBuf,
        /// One operation at a time, so two threads never both make the key.
        lock: Mutex<()>,
    }

    impl HuksStore {
        fn path(&self, name: &str) -> PathBuf {
            self.dir.join(file_name(name))
        }

        fn open(&self, name: &str, sealed: &[u8]) -> Result<Vec<u8>, Fail> {
            if sealed.len() < MAGIC.len() + NONCE_LEN + TAG_LEN || &sealed[..MAGIC.len()] != MAGIC {
                return Err(Fail::Gone);
            }
            let nonce = &sealed[MAGIC.len()..MAGIC.len() + NONCE_LEN];
            let rest = &sealed[MAGIC.len() + NONCE_LEN..];
            let (cipher, tag) = rest.split_at(rest.len() - TAG_LEN);
            crypt(
                OH_HUKS_KEY_PURPOSE_DECRYPT,
                nonce,
                name.as_bytes(),
                Some(tag),
                cipher,
            )
            .map_err(fail_of)
        }

        /// Whether sealed items are in the folder; `None` when it cannot be listed.
        fn items_present(&self) -> Option<bool> {
            match fs::read_dir(&self.dir) {
                Ok(entries) => Some(
                    entries
                        .flatten()
                        .any(|e| e.file_name().to_string_lossy().ends_with(".item")),
                ),
                Err(e) if e.kind() == io::ErrorKind::NotFound => Some(false),
                Err(_) => None,
            }
        }

        /// The key, made the first time an item is written (key_guard.rs decides when that is safe). A new key never
        /// replaces one silently: items sealed under an earlier key are moved to `secrets-orphaned-<ms>` first, kept.
        fn ensure_key(&self) -> bool {
            let Ok(answer) = key_answer() else {
                return false;
            };
            let step = if answer == KeyAnswer::Missing {
                key_step(
                    answer,
                    fs::read_dir(&self.keys_dir).is_ok(),
                    self.items_present(),
                )
            } else {
                key_step(answer, true, Some(false))
            };
            match step {
                KeyStep::Use => true,
                KeyStep::NotNow => false,
                KeyStep::Make => generate_key().is_ok(),
                KeyStep::SetAsideThenMake => self.set_aside() && generate_key().is_ok(),
            }
        }

        /// Moves the folder of items no key opens to `secrets-orphaned-<ms>` beside it.
        fn set_aside(&self) -> bool {
            let ms = SystemTime::now()
                .duration_since(UNIX_EPOCH)
                .map(|d| d.as_millis())
                .unwrap_or_default();
            fs::rename(&self.dir, self.keys_dir.join(orphaned_name(ms))).is_ok()
                && sync_dir(&self.keys_dir).is_ok()
        }

        fn seal(&self, name: &str, value: &[u8]) -> Option<Vec<u8>> {
            if !self.ensure_key() {
                return None;
            }
            let nonce = random_nonce().ok()?;
            let cipher = crypt(
                OH_HUKS_KEY_PURPOSE_ENCRYPT,
                &nonce,
                name.as_bytes(),
                None,
                value,
            )
            .ok()?;
            if cipher.len() != value.len() + TAG_LEN {
                return None;
            }
            let mut sealed = Vec::with_capacity(MAGIC.len() + NONCE_LEN + cipher.len());
            sealed.extend_from_slice(MAGIC);
            sealed.extend_from_slice(&nonce);
            sealed.extend_from_slice(&cipher);
            Some(sealed)
        }
    }

    /// Writes `bytes` whole or not at all: a `.part` file, flushed, renamed over the item, and the folder flushed.
    fn write_whole(path: &Path, bytes: &[u8]) -> io::Result<()> {
        let part = path.with_extension("part");
        let written = (|| {
            let mut f = File::create(&part)?;
            f.write_all(bytes)?;
            f.sync_all()
        })();
        if let Err(e) = written.and_then(|()| fs::rename(&part, path)) {
            let _ = fs::remove_file(&part);
            return Err(e);
        }
        // The rename itself reaches storage.
        match path.parent() {
            Some(dir) => sync_dir(dir),
            None => Ok(()),
        }
    }

    impl SecretStore for HuksStore {
        fn get(&self, name: &str) -> SecretRead {
            let _one = self.lock.lock().unwrap_or_else(|e| e.into_inner());
            match fs::read(self.path(name)) {
                Ok(sealed) => match self.open(name, &sealed) {
                    Ok(value) => SecretRead::Found(value),
                    Err(Fail::Gone) => SecretRead::NotFound,
                    Err(Fail::Later) => SecretRead::Unavailable,
                },
                // No item, as long as the keys folder itself can be read; before the first unlock it cannot.
                Err(e)
                    if e.kind() == io::ErrorKind::NotFound
                        && fs::read_dir(&self.keys_dir).is_ok() =>
                {
                    SecretRead::NotFound
                }
                Err(_) => SecretRead::Unavailable,
            }
        }

        fn set(&self, name: &str, value: &[u8]) -> bool {
            let _one = self.lock.lock().unwrap_or_else(|e| e.into_inner());
            let Some(sealed) = self.seal(name, value) else {
                return false;
            };
            fs::create_dir_all(&self.dir).is_ok() && write_whole(&self.path(name), &sealed).is_ok()
        }

        fn remove(&self, name: &str) {
            let _one = self.lock.lock().unwrap_or_else(|e| e.into_inner());
            let _ = fs::remove_file(self.path(name));
        }
    }
}
