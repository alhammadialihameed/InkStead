// SPDX-License-Identifier: GPL-3.0-or-later

//! Per-file encryption (SYN-23). Format: `docs/formats/encryption.md`.
//!
//! The library has one age X25519 identity. Encrypted notes are age files
//! (`X.md.age`) encrypted to its recipient; their CRDT documents and
//! version history are sealed in the log with a record key derived from
//! the identity. The identity is kept only wrapped, with the password and
//! optionally a recovery code (age scrypt), in the synced setting
//! `encryption` and in `.inkstead/keys/`.
//!
//! [`Vault`] is shared by the log, the sync outbox and the library. It
//! holds the recipient, the keys while unlocked and the set of items whose
//! documents are sealed.

pub(crate) mod files;
mod library;
mod locked;
pub(crate) mod marks;
#[cfg(test)]
mod tests;

use std::collections::{HashMap, HashSet};
use std::io::{Read, Write};
use std::path::Path;
use std::sync::atomic::{AtomicU8, Ordering};
use std::sync::{Mutex, RwLock};
use std::time::{Duration, Instant};

use age::secrecy::{ExposeSecret, SecretString};
use serde::{Deserialize, Serialize};

pub use self::library::EncryptionStatus;
pub use self::locked::NotebookAccess;
use crate::error::{Error, Result};
use crate::sync::crypto;

/// The extension an encrypted note adds to `.md`.
pub const ENCRYPTED_EXT: &str = ".age";
/// Document ids on the wire for sealed records: `sealed:<document id>`.
pub const SEALED_PREFIX: &str = "sealed:";
/// The synced setting that holds the wrapped identity.
pub const SETTING: &str = "encryption";
/// Where the wrapped identity files are written, under `.inkstead/`.
pub const KEYS_DIR: &str = "keys";
pub const IDENTITY_FILE: &str = "identity.age";
pub const RECOVERY_FILE: &str = "recovery.age";
/// The lowest zxcvbn score a new password may have ("fair").
pub const MIN_STRENGTH: u8 = 2;
/// Auto-lock choices in minutes; 0 locks when the app goes to the
/// background.
pub const AUTO_LOCK_CHOICES: [u32; 5] = [0, 1, 5, 15, 60];
pub const DEFAULT_AUTO_LOCK: u32 = 5;

const RECORD_CONTEXT: &str = "inkstead 2026-10 sealed crdt record v1";
/// scrypt work factor for new wraps; `age`'s default.
const WORK_FACTOR: u8 = 18;
/// Highest work factor accepted when unwrapping: a slow tablet must still
/// open what a fast one wrapped.
const MAX_WORK_FACTOR: u8 = 22;
static WORK_FACTOR_OVERRIDE: AtomicU8 = AtomicU8::new(0);

/// Lowers the scrypt work factor so tests run quickly. 0 restores the
/// default.
#[doc(hidden)]
pub fn set_work_factor_for_test(log_n: u8) {
    WORK_FACTOR_OVERRIDE.store(log_n, Ordering::SeqCst);
}

fn work_factor() -> u8 {
    match WORK_FACTOR_OVERRIDE.load(Ordering::SeqCst) {
        0 if cfg!(test) => 10,
        0 => WORK_FACTOR,
        n => n,
    }
}

/// How strong a password is, from 0 (very weak) to 4 (strong), by zxcvbn.
pub fn password_strength(password: &str) -> u8 {
    if password.is_empty() {
        return 0;
    }
    u8::from(zxcvbn::zxcvbn(password, &[]).score())
}

/// The synced setting `encryption`.
#[derive(Clone, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
pub(crate) struct Setting {
    pub v: u32,
    pub recipient: String,
    /// The identity wrapped with the password, an armored age file.
    pub identity: String,
    /// The identity wrapped with the recovery code.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub recovery: Option<String>,
    #[serde(rename = "autoLockMinutes", default = "default_auto_lock")]
    pub auto_lock_minutes: u32,
    /// Item ids of encrypted folders.
    #[serde(default)]
    pub folders: Vec<String>,
    /// Ids (`b-…`) of encrypted notebooks.
    #[serde(default)]
    pub notebooks: Vec<String>,
    /// M9: ids of locked notebooks (PAG-25), all of them also in
    /// `notebooks`.
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub locked: Vec<String>,
    /// M9: the library, Recent, search, tabs and the graph show the titles
    /// of locked notebooks that may not open now. Off (the default, and
    /// left out of the JSON) shows "Locked notebook" instead.
    #[serde(
        rename = "showLockedTitles",
        default,
        skip_serializing_if = "std::ops::Not::not"
    )]
    pub show_locked_titles: bool,
}

fn default_auto_lock() -> u32 {
    DEFAULT_AUTO_LOCK
}

impl Setting {
    pub fn parse(json: &str) -> Option<Self> {
        serde_json::from_str::<Setting>(json)
            .ok()
            .filter(|s| s.v == 1 && !s.recipient.is_empty())
    }

    pub fn to_json(&self) -> String {
        serde_json::to_string(self).unwrap_or_default()
    }
}

/// The keys of an unlocked library.
struct Keys {
    identity: age::x25519::Identity,
    record: [u8; 32],
}

impl Drop for Keys {
    fn drop(&mut self) {
        // The identity zeroes itself (x25519-dalek); the record key here.
        self.record.iter_mut().for_each(|b| *b = 0);
    }
}

fn record_key(identity: &age::x25519::Identity) -> [u8; 32] {
    blake3::derive_key(
        RECORD_CONTEXT,
        identity.to_string().expose_secret().as_bytes(),
    )
}

#[derive(Default)]
struct State {
    // Classic age::x25519 keys are kept so existing encrypted vaults stay readable.
    #[allow(deprecated)]
    recipient: Option<age::x25519::Recipient>,
    keys: Option<Keys>,
    /// Item ids of encrypted notes, whose documents are sealed.
    sealed: HashSet<String>,
    /// Ids of encrypted notebooks and of their pages.
    sealed_books: HashSet<String>,
    /// Notebook documents that own pages seen in records, files or live notebooks.
    page_notebooks: HashMap<String, String>,
    /// Live paths from the manifest, with notebook paths also learned on open.
    file_owners: HashMap<std::path::PathBuf, String>,
    /// Ids of encrypted notebooks, from the synced setting.
    notebooks: HashSet<String>,
    /// Absolute paths of the folders whose descendants require encryption.
    encrypted_folders: HashSet<std::path::PathBuf>,
    /// Folders of encrypted notebooks (absolute).
    sealed_dirs: HashSet<std::path::PathBuf>,
    /// Where decrypted copies for the apps go (app-private storage).
    mirror_root: Option<std::path::PathBuf>,
    /// Sealed documents that changed while locked; their files are written
    /// at the next unlock.
    pending: HashSet<String>,
    /// M9: ids of locked notebooks, from the synced setting.
    locked_books: HashSet<String>,
    /// M9: `showLockedTitles` from the synced setting.
    show_locked_titles: bool,
    /// EN-1: the encrypted folders' ids from the last setting that could be read in this process; `None` before one.
    known_folders: Option<Vec<String>>,
    /// EN-1: the last read of the setting found it stored but unreadable.
    setting_unreadable: bool,
    /// M9: locked notebooks opened since the last lock, with when they
    /// were last opened. Memory only.
    grants: std::collections::HashMap<String, Instant>,
}

/// Keys and the sealed set; see the module notes.
pub struct Vault {
    state: RwLock<State>,
    last_used: Mutex<Instant>,
}

impl Default for Vault {
    fn default() -> Self {
        Vault {
            state: RwLock::default(),
            last_used: Mutex::new(Instant::now()),
        }
    }
}

/// The key a document is sealed under: the item id for a note's
/// `md:<id>`, `hist:<id>` and `hist:<id>:<version>`, the notebook id for
/// `book:<id>` and the page id for `page:<id>`.
pub(crate) fn item_of(doc_id: &str) -> Option<&str> {
    for prefix in ["md:", "book:", "page:"] {
        if let Some(id) = doc_id.strip_prefix(prefix) {
            return Some(id);
        }
    }
    let rest = doc_id.strip_prefix("hist:")?;
    Some(rest.split(':').next().unwrap_or(rest))
}

/// True for the item path of an encrypted note.
pub fn is_encrypted_path(path: &str) -> bool {
    plain_name_of_sealed(path, false).is_some_and(|plain| plain.to_lowercase().ends_with(".md"))
}

/// The plain file named by a sealed entry or its cloud stand-in.
pub(crate) fn plain_name_of_sealed(name: &str, cloud_folder: bool) -> Option<&str> {
    let name = if cloud_folder {
        crate::cloudfolder::placeholder_target(name).unwrap_or(name)
    } else {
        name
    };
    let suffix = name.len().checked_sub(ENCRYPTED_EXT.len())?;
    let (plain, extension) = name.split_at_checked(suffix)?;
    extension
        .eq_ignore_ascii_case(ENCRYPTED_EXT)
        .then_some(plain)
}

fn is_encrypted_file(path: &Path) -> bool {
    is_encrypted_path(&path.to_string_lossy())
}

/// True when the bytes start like an age file, binary or armored.
pub(crate) fn looks_like_age(bytes: &[u8]) -> bool {
    bytes.starts_with(b"age-encryption.org/v1") || bytes.starts_with(b"-----BEGIN AGE ENCRYPTED")
}

/// True for a readable sealed header, without opening the encrypted payload.
pub(crate) fn has_age_header(bytes: &[u8]) -> bool {
    looks_like_age(bytes) && age::Decryptor::new(age::armor::ArmoredReader::new(bytes)).is_ok()
}

/// Evidence of sealed framing even when the rest of the header is unavailable.
pub(crate) fn has_age_framing(bytes: &[u8]) -> bool {
    let mut lines = bytes.splitn(2, |&byte| byte == b'\n');
    let line = lines.next().unwrap_or_default();
    let rest = lines.next().unwrap_or_default();
    let line = line.strip_suffix(b"\r").unwrap_or(line);
    let prefixes: &[&[u8]] = match line {
        b"age-encryption.org/v1" => &[b"-> ", b"--- "],
        // Base64 of the binary version line, up to its newline.
        b"-----BEGIN AGE ENCRYPTED FILE-----" => &[b"YWdlLWVuY3J5cHRpb24ub3JnL3Yx"],
        _ if rest.is_empty() => {
            return (line.starts_with(b"age-encryption.org/")
                && b"age-encryption.org/v1".starts_with(line))
                || (line.starts_with(b"-----BEGIN AGE ENCRYPTED")
                    && b"-----BEGIN AGE ENCRYPTED FILE-----".starts_with(line));
        }
        _ => return false,
    };
    prefixes
        .iter()
        .any(|prefix| rest.starts_with(prefix) || prefix.starts_with(rest))
}

fn damaged(what: &str, path: &Path, e: impl std::fmt::Display) -> Error {
    Error::Format {
        path: path.to_owned(),
        message: format!("damaged {what}: {e}"),
    }
}

impl Vault {
    fn read(&self) -> std::sync::RwLockReadGuard<'_, State> {
        self.state.read().unwrap_or_else(|e| e.into_inner())
    }

    fn write(&self) -> std::sync::RwLockWriteGuard<'_, State> {
        self.state.write().unwrap_or_else(|e| e.into_inner())
    }

    fn touch(&self) {
        *self.last_used.lock().unwrap_or_else(|e| e.into_inner()) = Instant::now();
    }

    /// Time since an encrypted note was last read or written.
    pub(crate) fn idle(&self) -> Duration {
        self.last_used
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .elapsed()
    }

    pub fn is_set_up(&self) -> bool {
        self.read().recipient.is_some()
    }

    pub fn is_unlocked(&self) -> bool {
        self.read().keys.is_some()
    }

    #[allow(deprecated)]
    pub(crate) fn set_recipient(&self, recipient: Option<age::x25519::Recipient>) {
        self.write().recipient = recipient;
    }

    #[allow(deprecated)]
    pub(crate) fn recipient(&self) -> Option<age::x25519::Recipient> {
        self.read().recipient.clone()
    }

    /// Unlocks with an identity. Refused when it doesn't belong to the
    /// library's recipient.
    pub(crate) fn unlock(&self, identity: age::x25519::Identity) -> Result<()> {
        let mut state = self.write();
        if let Some(r) = &state.recipient
            && r.to_string() != identity.to_public().to_string()
        {
            return Err(Error::WrongPassword);
        }
        if state.recipient.is_none() {
            state.recipient = Some(identity.to_public());
        }
        let record = record_key(&identity);
        state.keys = Some(Keys { identity, record });
        drop(state);
        self.touch();
        Ok(())
    }

    pub(crate) fn lock(&self) {
        {
            let mut state = self.write();
            state.keys = None;
            state.grants.clear();
        }
        self.clear_mirror();
    }

    pub(crate) fn set_locked_books(&self, ids: HashSet<String>) {
        let mut state = self.write();
        state.grants.retain(|id, _| ids.contains(id));
        state.locked_books = ids;
    }

    pub(crate) fn set_show_locked_titles(&self, show: bool) {
        self.write().show_locked_titles = show;
    }

    pub(crate) fn shows_locked_titles(&self) -> bool {
        self.read().show_locked_titles
    }

    /// True when the title of the notebook with this id is hidden: a locked
    /// notebook that may not open now, while titles are not shown.
    pub(crate) fn hides_title(&self, id: &str) -> bool {
        !self.read().show_locked_titles && self.book_closed(id)
    }

    /// True for a locked notebook (PAG-25), whether or not it is open.
    pub(crate) fn is_locked_book(&self, id: &str) -> bool {
        self.read().locked_books.contains(id)
    }

    /// True for a locked notebook that may not open now: the library is
    /// locked, or the notebook was not opened with the face, finger or
    /// passcode since the last lock.
    pub(crate) fn book_closed(&self, id: &str) -> bool {
        let state = self.read();
        state.locked_books.contains(id) && (state.keys.is_none() || !state.grants.contains_key(id))
    }

    /// Lets a locked notebook open until it locks again. Only while
    /// unlocked.
    pub(crate) fn grant(&self, id: &str) -> Result<()> {
        let mut state = self.write();
        if state.keys.is_none() {
            return Err(Error::Locked);
        }
        state.grants.insert(id.to_owned(), Instant::now());
        Ok(())
    }

    /// Notes that a granted notebook was opened again.
    pub(crate) fn touch_grant(&self, id: &str) {
        if let Some(at) = self.write().grants.get_mut(id) {
            *at = Instant::now();
        }
    }

    /// The granted notebooks with the time since each was last opened.
    pub(crate) fn grants(&self) -> Vec<(String, Duration)> {
        self.read()
            .grants
            .iter()
            .map(|(id, at)| (id.clone(), at.elapsed()))
            .collect()
    }

    /// Makes every grant look `by` older, for tests of the auto-lock.
    #[cfg(test)]
    pub(crate) fn backdate_grants(&self, by: Duration) {
        for at in self.write().grants.values_mut() {
            *at = at.checked_sub(by).unwrap_or(*at);
        }
    }

    pub(crate) fn revoke(&self, id: &str) {
        self.write().grants.remove(id);
    }

    /// The identity as text, for the system keystore; only while unlocked.
    pub(crate) fn identity_text(&self) -> Result<SecretString> {
        let state = self.read();
        let keys = state.keys.as_ref().ok_or(Error::Locked)?;
        Ok(keys.identity.to_string())
    }

    pub(crate) fn set_sealed(&self, items: HashSet<String>) {
        self.write().sealed = items;
    }

    /// EN-1: the encrypted folders of the last setting that could be read.
    pub(crate) fn set_known_folders(&self, ids: Option<Vec<String>>) {
        let mut state = self.write();
        state.known_folders = ids;
        state.setting_unreadable = false;
    }

    pub(crate) fn known_folders(&self) -> Option<Vec<String>> {
        self.read().known_folders.clone()
    }

    pub(crate) fn mark_setting_unreadable(&self) {
        self.write().setting_unreadable = true;
    }

    pub(crate) fn is_setting_unreadable(&self) -> bool {
        self.read().setting_unreadable
    }

    /// EN-1: the setting is unreadable and none was read before in this process, so the encrypted folders aren't
    /// known. Cheap: no read of the setting.
    pub(crate) fn folders_unknown(&self) -> bool {
        let state = self.read();
        state.setting_unreadable && state.known_folders.is_none()
    }

    pub(crate) fn set_notebooks(&self, ids: HashSet<String>) {
        self.write().notebooks = ids;
    }

    /// Ids of the encrypted notebooks.
    pub(crate) fn notebooks(&self) -> HashSet<String> {
        self.read().notebooks.clone()
    }

    pub(crate) fn set_encrypted_folders(&self, dirs: HashSet<std::path::PathBuf>) {
        self.write().encrypted_folders = dirs;
    }

    pub(crate) fn in_encrypted_folder(&self, dir: &Path) -> bool {
        self.read()
            .encrypted_folders
            .iter()
            .any(|folder| dir.starts_with(folder))
    }

    pub(crate) fn set_sealed_dirs(&self, dirs: HashSet<std::path::PathBuf>) {
        self.write().sealed_dirs = dirs;
    }

    pub(crate) fn add_sealed_dir(&self, dir: &Path) {
        self.write().sealed_dirs.insert(dir.to_owned());
    }

    pub(crate) fn remove_sealed_dir(&self, dir: &Path) {
        self.write().sealed_dirs.remove(dir);
    }

    /// True for a path inside an encrypted notebook's folder.
    pub(crate) fn in_sealed_dir(&self, path: &Path) -> bool {
        self.read()
            .sealed_dirs
            .iter()
            .any(|d| path != d && path.starts_with(d))
    }

    pub(crate) fn set_file_owners(&self, owners: HashMap<std::path::PathBuf, String>) {
        self.write().file_owners = owners;
    }

    pub(crate) fn remember_file_owner(&self, path: &Path, doc: &str) {
        self.write()
            .file_owners
            .insert(path.to_owned(), doc.to_owned());
    }

    pub(crate) fn file_owner(&self, path: &Path) -> Option<String> {
        self.read().file_owners.get(path).cloned()
    }

    pub(crate) fn set_mirror_root(&self, root: Option<std::path::PathBuf>) {
        self.write().mirror_root = root;
    }

    pub(crate) fn mirror_root(&self) -> Option<std::path::PathBuf> {
        self.read().mirror_root.clone()
    }

    pub(crate) fn sealed_book_keys(&self) -> HashSet<String> {
        self.read().sealed_books.clone()
    }

    pub(crate) fn refresh_sealed_book_keys(&self, keys: HashSet<String>, opened: &HashSet<String>) {
        let mut state = self.write();
        state.sealed_books.retain(|key| !opened.contains(key));
        state.sealed_books.extend(keys);
    }

    pub(crate) fn add_sealed_book_key(&self, key: &str) {
        self.write().sealed_books.insert(key.to_owned());
    }

    pub(crate) fn remember_notebook_pages(&self, book_doc: &str, pages: &[crate::PageId]) {
        if pages.is_empty() {
            return;
        }
        let mut state = self.write();
        for page in pages {
            state
                .page_notebooks
                .insert(page.to_string(), book_doc.to_owned());
        }
    }

    pub(crate) fn known_notebook_pages(&self) -> HashMap<String, String> {
        self.read().page_notebooks.clone()
    }

    pub(crate) fn restore_notebook_pages(&self, pages: HashMap<String, String>) {
        let mut state = self.write();
        for (page, book) in pages {
            state.page_notebooks.entry(page).or_insert(book);
        }
    }

    pub(crate) fn notebook_of_page(&self, doc: &str) -> Option<String> {
        let page = item_of(doc)?;
        self.read().page_notebooks.get(page).cloned()
    }

    pub(crate) fn add_sealed(&self, item: &str) {
        self.write().sealed.insert(item.to_owned());
    }

    pub(crate) fn remove_sealed(&self, item: &str) {
        self.write().sealed.remove(item);
    }

    /// Whether any known item is protected.
    pub(crate) fn has_sealed(&self) -> bool {
        let state = self.read();
        !state.sealed.is_empty() || !state.sealed_books.is_empty() || !state.notebooks.is_empty()
    }

    /// True when `doc_id`'s records are sealed.
    pub fn is_sealed(&self, doc_id: &str) -> bool {
        item_of(doc_id).is_some_and(|key| {
            let state = self.read();
            state.sealed.contains(key)
                || state.sealed_books.contains(key)
                || state.notebooks.contains(key)
        })
    }

    /// Remembers an encrypted note that changed while locked.
    pub(crate) fn mark_pending(&self, doc_id: &str) {
        if ["md:", "book:", "page:"]
            .iter()
            .any(|p| doc_id.starts_with(p))
        {
            self.write().pending.insert(doc_id.to_owned());
        }
    }

    pub(crate) fn take_pending(&self) -> Vec<String> {
        self.write().pending.drain().collect()
    }

    /// Seals a log record: `nonce ‖ XChaCha20-Poly1305(kind ‖ data)` with
    /// the document id as associated data.
    pub(crate) fn seal(&self, doc_id: &str, kind: u8, data: &[u8]) -> Result<Vec<u8>> {
        let state = self.read();
        let keys = state.keys.as_ref().ok_or(Error::Locked)?;
        let mut plain = Vec::with_capacity(data.len() + 1);
        plain.push(kind);
        plain.extend_from_slice(data);
        let sealed = crypto::encrypt(&keys.record, &plain, doc_id.as_bytes());
        drop(state);
        self.touch();
        sealed
    }

    /// Opens a sealed record: its inner kind and data.
    pub(crate) fn open(&self, doc_id: &str, sealed: &[u8]) -> Result<(u8, Vec<u8>)> {
        let state = self.read();
        let keys = state.keys.as_ref().ok_or(Error::Locked)?;
        let mut plain = crypto::decrypt(&keys.record, sealed, doc_id.as_bytes())
            .map_err(|e| damaged("sealed record", Path::new(doc_id), e))?;
        drop(state);
        self.touch();
        if plain.is_empty() {
            return Err(damaged("sealed record", Path::new(doc_id), "empty"));
        }
        let kind = plain.remove(0);
        Ok((kind, plain))
    }

    /// Opens a sealed update from another device: the Yrs update inside.
    pub(crate) fn open_update(&self, doc_id: &str, sealed: &[u8]) -> Result<Vec<u8>> {
        let (kind, data) = self.open(doc_id, sealed)?;
        if kind == crate::crdt::log::RecordKind::Packed as u8 {
            return zstd::bulk::decompress(&data, 1 << 30)
                .map_err(|e| damaged("sealed record", Path::new(doc_id), e));
        }
        Ok(data)
    }

    /// Encrypts a file's bytes to the library's recipient. Needs no unlock.
    pub(crate) fn encrypt_file(&self, plain: &[u8]) -> Result<Vec<u8>> {
        let recipient = self
            .recipient()
            .ok_or_else(|| Error::InvalidArgument("encryption is not set up".into()))?;
        encrypt_to(&recipient, plain)
    }

    /// Decrypts an encrypted note's file.
    pub(crate) fn decrypt_file(&self, bytes: &[u8], path: &Path) -> Result<Vec<u8>> {
        let state = self.read();
        let keys = state.keys.as_ref().ok_or(Error::Locked)?;
        let out = decrypt_with(&keys.identity, bytes).map_err(|e| match e {
            Error::WrongPassword => damaged("encrypted file", path, "not for this library"),
            Error::Format { message, .. } => Error::Format {
                path: path.to_owned(),
                message,
            },
            other => other,
        })?;
        drop(state);
        self.touch();
        Ok(out)
    }

    /// Reads an encrypted note's file as text. A missing file reads as
    /// empty.
    pub(crate) fn read_note(&self, path: &Path) -> Result<String> {
        let bytes = match std::fs::read(path) {
            Ok(b) => b,
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => return Ok(String::new()),
            Err(e) => {
                return Err(Error::Io {
                    path: path.to_owned(),
                    source: e,
                });
            }
        };
        let plain = self.decrypt_file(&bytes, path)?;
        String::from_utf8(plain).map_err(|_| Error::Format {
            path: path.to_owned(),
            message: "not valid UTF-8".into(),
        })
    }
}

/// Reads a note's text from disk, decrypting an encrypted note.
pub(crate) fn read_note_file(vault: &Vault, path: &Path) -> Result<Option<String>> {
    if is_encrypted_file(path) {
        return vault.read_note(path).map(Some);
    }
    match std::fs::read(path) {
        Ok(bytes) => Ok(String::from_utf8(bytes).ok()),
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(None),
        Err(e) => Err(Error::Io {
            path: path.to_owned(),
            source: e,
        }),
    }
}

fn age_err(e: impl std::fmt::Display) -> Error {
    Error::Format {
        path: Default::default(),
        message: e.to_string(),
    }
}

fn encrypt_with(recipient: &dyn age::Recipient, plain: &[u8], armor: bool) -> Result<Vec<u8>> {
    let encryptor = age::Encryptor::with_recipients(std::iter::once(recipient)).map_err(age_err)?;
    let mut out = Vec::new();
    let format = if armor {
        age::armor::Format::AsciiArmor
    } else {
        age::armor::Format::Binary
    };
    let armored = age::armor::ArmoredWriter::wrap_output(&mut out, format).map_err(age_err)?;
    let mut writer = encryptor.wrap_output(armored).map_err(age_err)?;
    writer.write_all(plain).map_err(age_err)?;
    writer
        .finish()
        .and_then(|armored| armored.finish())
        .map_err(age_err)?;
    Ok(out)
}

#[allow(deprecated)]
fn encrypt_to(recipient: &age::x25519::Recipient, plain: &[u8]) -> Result<Vec<u8>> {
    encrypt_with(recipient, plain, false)
}

fn decrypt_with(identity: &dyn age::Identity, bytes: &[u8]) -> Result<Vec<u8>> {
    let reader = age::armor::ArmoredReader::new(bytes);
    let decryptor = age::Decryptor::new(reader).map_err(age_err)?;
    let mut out = Vec::new();
    let mut stream = decryptor
        .decrypt(std::iter::once(identity))
        .map_err(|e| match e {
            age::DecryptError::NoMatchingKeys | age::DecryptError::KeyDecryptionFailed => {
                Error::WrongPassword
            }
            other => age_err(other),
        })?;
    stream.read_to_end(&mut out).map_err(age_err)?;
    Ok(out)
}

pub(crate) fn passphrase_recipient(passphrase: &str) -> age::scrypt::Recipient {
    let mut recipient = age::scrypt::Recipient::new(SecretString::from(passphrase.to_owned()));
    recipient.set_work_factor(work_factor());
    recipient
}

pub(crate) fn passphrase_identity(passphrase: &str) -> age::scrypt::Identity {
    let mut identity = age::scrypt::Identity::new(SecretString::from(passphrase.to_owned()));
    identity.set_max_work_factor(MAX_WORK_FACTOR);
    identity
}

/// Wraps the identity with a passphrase (age scrypt), armored.
pub(crate) fn wrap(identity: &age::x25519::Identity, passphrase: &str) -> Result<String> {
    let recipient = passphrase_recipient(passphrase);
    let text = identity.to_string();
    let bytes = encrypt_with(&recipient, text.expose_secret().as_bytes(), true)?;
    String::from_utf8(bytes).map_err(age_err)
}

/// Unwraps an identity wrapped by [`wrap`]. A wrong passphrase gives
/// `WrongPassword`.
pub(crate) fn unwrap(wrapped: &str, passphrase: &str) -> Result<age::x25519::Identity> {
    let identity = passphrase_identity(passphrase);
    // A wrong passphrase fails to decrypt the file key.
    let plain = decrypt_with(&identity, wrapped.as_bytes()).map_err(|e| match e {
        Error::Format { message, .. }
            if message == age::DecryptError::DecryptionFailed.to_string() =>
        {
            Error::WrongPassword
        }
        other => other,
    })?;
    parse_identity(&plain)
}

pub(crate) fn parse_identity(text: &[u8]) -> Result<age::x25519::Identity> {
    let text = std::str::from_utf8(text).map_err(age_err)?;
    let line = text
        .lines()
        .map(str::trim)
        .find(|l| l.starts_with("AGE-SECRET-KEY-"))
        .ok_or_else(|| age_err("no age identity"))?;
    line.parse::<age::x25519::Identity>().map_err(age_err)
}

const CROCKFORD: &[u8; 32] = b"0123456789ABCDEFGHJKMNPQRSTVWXYZ";

/// A new recovery code: 120 random bits as 24 Crockford base32 characters
/// in groups of four.
pub(crate) fn new_recovery_code() -> String {
    let bytes: [u8; 15] = crypto::random();
    let mut bits: u128 = 0;
    for b in bytes {
        bits = (bits << 8) | u128::from(b);
    }
    let mut chars = Vec::with_capacity(24);
    for i in (0..24).rev() {
        chars.push(CROCKFORD[((bits >> (i * 5)) & 31) as usize] as char);
    }
    chars
        .chunks(4)
        .map(|c| c.iter().collect::<String>())
        .collect::<Vec<_>>()
        .join("-")
}

/// A recovery code as typed: case, spaces and dashes don't matter, and the
/// letters people confuse with digits read as those digits.
pub(crate) fn normalize_recovery_code(code: &str) -> String {
    code.chars()
        .filter(|c| c.is_ascii_alphanumeric())
        .map(|c| match c.to_ascii_uppercase() {
            'O' => '0',
            'I' | 'L' => '1',
            c => c,
        })
        .collect()
}
