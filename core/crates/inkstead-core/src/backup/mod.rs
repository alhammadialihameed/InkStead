// SPDX-License-Identifier: GPL-3.0-or-later

//! Backups to WebDAV and Nextcloud or to a folder (SYN-19), and restoring
//! them (SYN-22).
//!
//! A backup is a snapshot of the whole library as one zip,
//! `Inkstead-<library>-<YYYY-MM-DDTHHMM>.zip` (UTC), in the server's
//! `Inkstead` folder or right in the chosen backup folder:
//! the readable files and `.inkstead/` with the CRDT logs, so a restore
//! keeps the full history. `.inkstead/local/` belongs to one copy of the
//! library and stays out. Old backups are never removed automatically, and
//! a new backup never replaces a file that is already there.
//!
//! The core keeps the server address and user name, or the folder, the
//! schedule and the last result in `<app-data>/libraries/<id>/backup.json`.
//! A folder the core can't write itself (an Android document tree) is
//! filled by the app: [`Library::make_backup_in`] writes the files to a
//! folder of the app's, the app copies them and
//! [`Library::finish_backup`] records the result. The password is
//! never written by the core: the app keeps it in the Keychain or Keystore
//! and passes it to each call. The calls that reach the server block;
//! call them off the main thread.
//!
//! With "Encrypt backup" on, the zip is encrypted as a whole to the
//! library's age recipient (per-file encryption, `vault/`) and uploaded as
//! `….zip.age`, with the identity wrapped by the password (and by the
//! recovery code) next to it. Making one needs no password, so scheduled
//! backups run while the library is locked; restoring one needs the
//! password for encrypted notes or the recovery code. See
//! `docs/formats/backup-encryption.md`.

pub(crate) mod nextcloud;
mod place;
pub(crate) mod webdav;

use std::collections::HashSet;
use std::fs;
use std::io::{BufReader, BufWriter, Read, Seek, Write};
use std::path::{Path, PathBuf};
use std::sync::{Mutex, OnceLock};

use chrono::{DateTime, Datelike, NaiveDateTime, Utc};
use serde::{Deserialize, Serialize};

use self::place::Place;
use self::webdav::Dav;
pub use self::webdav::set_webdav_chunk_for_test;
use crate::error::{Error, IoContext, Result};
use crate::library::{CRDT_DIR, INKSTEAD_DIR, LIBRARY_FILE, LOCAL_DIR, Library, LibraryInfo};
use crate::sync::runtime;
use crate::util::{now_ms, safe_file_stem, write_atomic};

/// The folder on the server that holds the backups.
pub const BACKUP_FOLDER: &str = "Inkstead";
const SETTINGS_FILE: &str = "backup.json";
const PREFIX: &str = "Inkstead-";
const ZIP: &str = ".zip";
/// The end of an encrypted backup's name.
const ZIP_AGE: &str = ".zip.age";
/// Next to an encrypted backup `<stem>.zip.age`: the library's identity
/// wrapped with the password, and with the recovery code.
const IDENTITY_SUFFIX: &str = ".identity.age";
const RECOVERY_SUFFIX: &str = ".recovery.age";
const DAY_MS: i64 = 24 * 3600 * 1000;

/// How often the app makes a backup by itself.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum BackupSchedule {
    /// Only when the person taps "Back up now".
    Off,
    #[default]
    Daily,
    Weekly,
}

/// The backup settings of a library, as the app shows them.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct BackupSettings {
    /// The WebDAV folder; empty when no server is set up.
    pub url: String,
    pub user: String,
    /// The backup folder when backups go to a folder instead of a server:
    /// a path, or what the app uses to find it again (an Android tree
    /// URI); empty otherwise.
    pub folder: String,
    /// The folder's name as the app shows it ("iCloud Drive", "Backups").
    pub folder_label: String,
    /// The core writes into `folder` itself; false when the app copies
    /// the files ([`Library::make_backup_in`]).
    pub folder_direct: bool,
    pub schedule: BackupSchedule,
    /// When the last backup finished, Unix milliseconds; 0 for never.
    pub last_backup_ms: i64,
    /// Why the last attempt failed; empty after a success.
    pub last_error: String,
    /// Backups are encrypted with the password for encrypted notes.
    pub encrypt: bool,
}

/// A backup [`Library::make_backup_in`] wrote for the app to copy.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct BackupMade {
    pub entry: BackupEntry,
    /// The file names written, the backup's zip last.
    pub files: Vec<String>,
}

/// One backup on the server or in the folder.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct BackupEntry {
    /// The file name, `Inkstead-<library>-<time>.zip`, or `.zip.age` when
    /// encrypted.
    pub name: String,
    /// The library name in the file name.
    pub library: String,
    pub size: u64,
    /// When it was made, from the file name; Unix milliseconds.
    pub created_ms: i64,
    /// Restoring it needs the password for encrypted notes.
    pub encrypted: bool,
}

#[derive(Clone, Debug, Default, Serialize, Deserialize)]
struct Stored {
    v: u32,
    url: String,
    user: String,
    #[serde(default)]
    schedule: BackupSchedule,
    #[serde(default)]
    last_backup_ms: i64,
    #[serde(default)]
    last_error: String,
    /// When the last attempt ended, failed or not.
    #[serde(default)]
    last_attempt_ms: i64,
    #[serde(default)]
    encrypt: bool,
    #[serde(default, skip_serializing_if = "String::is_empty")]
    folder: String,
    #[serde(default, skip_serializing_if = "String::is_empty")]
    folder_label: String,
    #[serde(default)]
    folder_direct: bool,
    /// The library's age recipient for encrypted backups, kept so a
    /// background job in another process can encrypt without opening the
    /// library ([`back_up_closed_library`]).
    #[serde(default, skip_serializing_if = "String::is_empty")]
    recipient: String,
}

impl Stored {
    /// A server or a folder is set up.
    fn has_place(&self) -> bool {
        !self.url.is_empty() || !self.folder.is_empty()
    }

    /// Where the core writes backups itself.
    fn place(&self, password: &str) -> Result<Place> {
        if !self.url.is_empty() {
            return Dav::new(&self.url, &self.user, password).map(Place::Dav);
        }
        if self.folder.is_empty() {
            return Err(Error::InvalidArgument("no backup place is set up".into()));
        }
        if !self.folder_direct {
            return Err(Error::InvalidArgument(
                "the app copies the backups to this folder".into(),
            ));
        }
        Place::dir(&self.folder)
    }
}

impl From<Stored> for BackupSettings {
    fn from(s: Stored) -> Self {
        BackupSettings {
            url: s.url,
            user: s.user,
            folder: s.folder,
            folder_label: s.folder_label,
            folder_direct: s.folder_direct,
            schedule: s.schedule,
            last_backup_ms: s.last_backup_ms,
            last_error: s.last_error,
            encrypt: s.encrypt,
        }
    }
}

/// Libraries with a backup running now, by id.
fn running() -> &'static Mutex<HashSet<String>> {
    static R: OnceLock<Mutex<HashSet<String>>> = OnceLock::new();
    R.get_or_init(Default::default)
}

/// A running backup: the library id in [`running`], and the lock file that
/// keeps another process (HarmonyOS runs background work in its own) from
/// backing up the same library at the same time.
struct RunGuard {
    id: String,
    lock: Option<PathBuf>,
}

impl Drop for RunGuard {
    fn drop(&mut self) {
        running()
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .remove(&self.id);
        if let Some(lock) = &self.lock {
            let _ = fs::remove_file(lock);
        }
    }
}

/// A lock file older than this is from a backup that died.
const LOCK_STALE_MS: i64 = 2 * 3600 * 1000;

fn start_run(id: &str, data_dir: &Path) -> Result<RunGuard> {
    let busy = || Error::Sync("A backup is running already.".into());
    if !running()
        .lock()
        .unwrap_or_else(|e| e.into_inner())
        .insert(id.to_owned())
    {
        return Err(busy());
    }
    let mut guard = RunGuard {
        id: id.to_owned(),
        lock: None,
    };
    let lock = data_dir.join("backup.lock");
    let _ = fs::create_dir_all(data_dir);
    let take = || {
        fs::OpenOptions::new()
            .write(true)
            .create_new(true)
            .open(&lock)
    };
    match take() {
        Ok(_) => guard.lock = Some(lock),
        Err(e) if e.kind() == std::io::ErrorKind::AlreadyExists => {
            let age = fs::metadata(&lock)
                .ok()
                .map(|m| now_ms() - crate::util::mtime_ms(&m))
                .unwrap_or(0);
            if age < LOCK_STALE_MS {
                return Err(busy());
            }
            let _ = fs::remove_file(&lock);
            if take().is_ok() {
                guard.lock = Some(lock);
            }
        }
        // A folder that takes no lock file: run without one.
        Err(_) => {}
    }
    Ok(guard)
}

fn read_stored(path: &Path) -> Option<Stored> {
    serde_json::from_slice(&fs::read(path).ok()?).ok()
}

fn save_stored(path: &Path, s: &Stored) -> Result<()> {
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent).at(parent)?;
    }
    let json = serde_json::to_vec_pretty(s).unwrap_or_default();
    write_atomic(path, &json)
}

/// A scheduled backup is due: a place is set up, the schedule is on and
/// the last backup is old enough. A failed attempt waits an hour.
fn due(s: &Stored) -> bool {
    let every = match s.schedule {
        BackupSchedule::Off => return false,
        BackupSchedule::Daily => DAY_MS,
        BackupSchedule::Weekly => 7 * DAY_MS,
    };
    // An hour of slack, so a daily backup does not drift later each day.
    let due = now_ms() - s.last_backup_ms >= every - 3600 * 1000;
    let resting = !s.last_error.is_empty() && now_ms() - s.last_attempt_ms < 3600 * 1000;
    s.has_place() && due && !resting
}

/// The backup place a run was made for.
#[derive(Clone, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
struct PlaceKey {
    url: String,
    user: String,
    folder: String,
    folder_direct: bool,
}

impl Stored {
    fn place_key(&self) -> PlaceKey {
        PlaceKey {
            url: self.url.clone(),
            user: self.user.clone(),
            folder: self.folder.clone(),
            folder_direct: self.folder_direct,
        }
    }
}

/// Keeps the result of an attempt in `backup.json` at `path`, only for the
/// place the run started with (`run` holds its settings). The current
/// settings stay as they are; only the result is added. When the place
/// changed or was removed in the meantime, the result is dropped.
fn record_to(path: &Path, run: Stored, made_ms: Option<i64>, error: Option<String>) -> Result<()> {
    let Some(mut s) = read_stored(path).filter(|now| now.place_key() == run.place_key()) else {
        crate::crash::log_event("backup.result_dropped", None);
        return Ok(());
    };
    match error {
        None => {
            s.last_backup_ms = made_ms.unwrap_or(0).max(now_ms());
            s.last_error.clear();
        }
        Some(e) => s.last_error = e,
    }
    s.last_attempt_ms = now_ms();
    save_stored(path, &s)
}

/// What [`Library::make_backup_in`] made, kept until
/// [`Library::finish_backup`]: the backup's name and its place.
#[derive(Debug, Default, Serialize, Deserialize)]
struct Pending {
    name: String,
    place: PlaceKey,
}

/// `backup-pending.json`, next to `backup.json` in the app data folder.
const PENDING_FILE: &str = "backup-pending.json";

/// The recipient, the wrapped identity and the wrapped recovery identity.
// Classic age::x25519 keys are kept so existing encrypted backups stay readable.
#[allow(deprecated)]
type Keys = (age::x25519::Recipient, String, Option<String>);

/// Zips the library at `root` (through `tmp`) and puts it in `place` with
/// the key files first when `keys` encrypt it. Nothing already in the place
/// is replaced or removed: when a file by one of the new names is there (a
/// backup made in the same minute), nothing is written and it fails.
fn run_backup(
    root: &Path,
    tmp: &Path,
    library: &str,
    keys: Option<&Keys>,
    place: &Place,
    prune: bool,
) -> Result<BackupEntry> {
    run_backup_at(root, tmp, library, keys, place, prune, now_ms())
}

fn run_backup_at(
    root: &Path,
    tmp: &Path,
    library: &str,
    keys: Option<&Keys>,
    place: &Place,
    prune: bool,
    made: i64,
) -> Result<BackupEntry> {
    let name = match keys {
        Some(_) => encrypted_backup_name(library, made),
        None => backup_name(library, made),
    };
    let stem = backup_stem(&name).to_owned();
    let mut writes = vec![name.clone()];
    if let Some((_, _, recovery)) = keys {
        writes.push(format!("{stem}{IDENTITY_SUFFIX}"));
        if recovery.is_some() {
            writes.push(format!("{stem}{RECOVERY_SUFFIX}"));
        }
    }
    let result = (|| {
        let present: Vec<String> = runtime().block_on(async {
            place.prepare().await?;
            Ok::<_, Error>(place.list().await?.into_iter().map(|(n, _)| n).collect())
        })?;
        if writes.iter().any(|w| present.contains(w)) {
            return Err(webdav::already_there());
        }
        snapshot(root, tmp, keys.map(|k| &k.0))?;
        let size = fs::metadata(tmp).at(tmp)?.len();
        runtime().block_on(async {
            // The key files go first: an encrypted backup in the place can
            // always be opened.
            if let Some((_, identity, recovery)) = keys {
                place
                    .put(
                        &format!("{stem}{IDENTITY_SUFFIX}"),
                        identity.clone().into_bytes(),
                    )
                    .await?;
                if let Some(recovery) = recovery {
                    place
                        .put(
                            &format!("{stem}{RECOVERY_SUFFIX}"),
                            recovery.clone().into_bytes(),
                        )
                        .await?;
                }
            }
            place.put_file(&name, tmp).await?;
            if prune {
                // Cleanup is off: the list is always empty.
                for old in backups_to_remove(&present, library, &name) {
                    place.delete(&old).await?;
                }
            }
            Ok::<_, Error>(())
        })?;
        Ok(BackupEntry {
            encrypted: keys.is_some(),
            name: name.clone(),
            library: safe_file_stem(library),
            size,
            created_ms: parse_backup_name(&name).map(|p| p.1).unwrap_or(made),
        })
    })();
    let _ = fs::remove_file(tmp);
    result
}

/// For background work that runs in another process than the app
/// (HarmonyOS WorkScheduler): makes the library's backup when one is due,
/// without opening the library, so its sync and log stay with the app.
/// `root` is the library folder, `app_data_dir` the folder the app opens
/// libraries with. Returns `None` when no backup was due. Notes still
/// open in the app with unsaved changes are in the next backup. An
/// encrypted backup needs the library to have been backed up once in the
/// app since "Encrypt backup" was turned on.
pub fn back_up_closed_library(
    root: &str,
    app_data_dir: &str,
    password: &str,
) -> Result<Option<BackupEntry>> {
    let root = PathBuf::from(root);
    let info_path = root.join(INKSTEAD_DIR).join(LIBRARY_FILE);
    let info: LibraryInfo =
        serde_json::from_slice(&fs::read(&info_path).at(&info_path)?).map_err(|source| {
            Error::Json {
                path: info_path.clone(),
                source,
            }
        })?;
    // In a cloud folder anyone who can write to it writes this library.json.
    let data = crate::ids::library_data_dir(Path::new(app_data_dir), &info.id)?;
    let file = data.join(SETTINGS_FILE);
    let Some(s) = read_stored(&file) else {
        return Ok(None);
    };
    if !due(&s) {
        return Ok(None);
    }
    let place = s.place(password)?;
    let _guard = start_run(&info.id, &data)?;
    let keys = if s.encrypt {
        closed_keys(&root, &s).map(Some)
    } else {
        Ok(None)
    };
    let result = keys.and_then(|keys| {
        run_backup(
            &root,
            &data.join("backup-upload.zip"),
            &info.name,
            keys.as_ref(),
            &place,
            true,
        )
    });
    let error = result.as_ref().err().map(message);
    let made = result.as_ref().ok().map(|e| e.created_ms);
    record_to(&file, s, made, error)?;
    result.map(Some)
}

/// The keys for an encrypted backup of a closed library: the recipient the
/// app kept, the wrapped identities from `.inkstead/keys/`.
#[allow(deprecated)]
fn closed_keys(root: &Path, s: &Stored) -> Result<Keys> {
    let missing =
        || Error::Sync("Open Inkstead once to make encrypted backups in the background.".into());
    let recipient = s
        .recipient
        .parse::<age::x25519::Recipient>()
        .map_err(|_| missing())?;
    let dir = root.join(INKSTEAD_DIR).join(crate::vault::KEYS_DIR);
    let identity =
        fs::read_to_string(dir.join(crate::vault::IDENTITY_FILE)).map_err(|_| missing())?;
    let recovery = fs::read_to_string(dir.join(crate::vault::RECOVERY_FILE)).ok();
    Ok((recipient, identity, recovery))
}

/// The name of a backup made at `ms`.
pub(crate) fn backup_name(library: &str, ms: i64) -> String {
    let at = DateTime::<Utc>::from_timestamp_millis(ms).unwrap_or_default();
    format!(
        "{PREFIX}{}-{}{ZIP}",
        safe_file_stem(library),
        at.format("%Y-%m-%dT%H%M")
    )
}

/// The name of an encrypted backup made at `ms`.
pub(crate) fn encrypted_backup_name(library: &str, ms: i64) -> String {
    format!("{}{ZIP_AGE}", backup_stem(&backup_name(library, ms)))
}

/// A backup's name without `.zip` or `.zip.age`; its key files are named
/// after it.
fn backup_stem(name: &str) -> &str {
    name.strip_suffix(ZIP_AGE)
        .or_else(|| name.strip_suffix(ZIP))
        .unwrap_or(name)
}

/// Reads `Inkstead-<library>-<YYYY-MM-DDTHHMM>.zip` (or `.zip.age`): the
/// library name and the time.
pub(crate) fn parse_backup_name(name: &str) -> Option<(String, i64)> {
    if !name.ends_with(ZIP) && !name.ends_with(ZIP_AGE) {
        return None;
    }
    let rest = backup_stem(name).strip_prefix(PREFIX)?;
    // The time is the last 15 characters; the name before it may hold `-`.
    if rest.len() < 17 || !rest.is_char_boundary(rest.len() - 15) {
        return None;
    }
    let (library, time) = rest.split_at(rest.len() - 15);
    let library = library.strip_suffix('-')?;
    let at = NaiveDateTime::parse_from_str(time, "%Y-%m-%dT%H%M").ok()?;
    Some((library.to_owned(), at.and_utc().timestamp_millis()))
}

/// The backups to keep: the newest of each of the last 7 days, 4 weeks and
/// 12 months that have one. Used by nothing while cleanup is off.
#[cfg_attr(not(test), allow(dead_code))]
pub(crate) fn to_keep(backups: &[(String, i64)]) -> HashSet<String> {
    let mut sorted: Vec<&(String, i64)> = backups.iter().collect();
    sorted.sort_by_key(|b| std::cmp::Reverse(b.1));
    let mut keep = HashSet::new();
    let mut days = HashSet::new();
    let mut weeks = HashSet::new();
    let mut months = HashSet::new();
    for (name, ms) in sorted {
        let at = DateTime::<Utc>::from_timestamp_millis(*ms).unwrap_or_default();
        let day = at.date_naive();
        if days.len() < 7 && days.insert(day) {
            keep.insert(name.clone());
        }
        let week = (at.iso_week().year(), at.iso_week().week());
        if weeks.len() < 4 && weeks.insert(week) {
            keep.insert(name.clone());
        }
        let month = (at.year(), at.month());
        if months.len() < 12 && months.insert(month) {
            keep.insert(name.clone());
        }
    }
    keep
}

fn zip_err(e: zip::result::ZipError) -> Error {
    Error::Sync(format!("zip: {e}"))
}

/// Writes the library at `root` into a zip at `dest`, or with `to` into a
/// zip encrypted to that age recipient. The encrypted zip is written as a
/// stream, so nothing of it is ever on disk unencrypted.
#[allow(deprecated)]
fn snapshot(root: &Path, dest: &Path, to: Option<&age::x25519::Recipient>) -> Result<()> {
    let file = fs::File::create(dest).at(dest)?;
    let out = match to {
        None => {
            let mut zip = zip::ZipWriter::new(BufWriter::new(file));
            add_tree(&mut zip, root)?;
            zip.finish().map_err(zip_err)?
        }
        Some(recipient) => {
            let age_err = |e: &dyn std::fmt::Display| Error::Sync(format!("age: {e}"));
            let encryptor =
                age::Encryptor::with_recipients(std::iter::once(recipient as &dyn age::Recipient))
                    .map_err(|e| age_err(&e))?;
            let writer = encryptor.wrap_output(BufWriter::new(file)).at(dest)?;
            let mut zip = zip::ZipWriter::new_stream(writer);
            add_tree(&mut zip, root)?;
            // The age stream's last chunk is written by `finish`.
            zip.finish()
                .map_err(zip_err)?
                .into_inner()
                .finish()
                .at(dest)?
        }
    };
    let file = out.into_inner().map_err(|e| e.into_error()).at(dest)?;
    file.sync_all().at(dest)?;
    Ok(())
}

/// Adds the files and folders of the library at `root` to `zip`, without
/// `.inkstead/local/` and temporary files. Fails when anything couldn't be
/// read, so an incomplete backup is never counted as one.
fn add_tree<W: Write + Seek>(zip: &mut zip::ZipWriter<W>, root: &Path) -> Result<()> {
    let local = Path::new(INKSTEAD_DIR).join(LOCAL_DIR);
    let mut stack = vec![PathBuf::new()];
    let mut skipped = 0u64;
    while let Some(rel) = stack.pop() {
        let dir = root.join(&rel);
        let mut entries: Vec<fs::DirEntry> = Vec::new();
        for entry in fs::read_dir(&dir).at(&dir)? {
            match entry {
                Ok(entry) => entries.push(entry),
                Err(_) => skipped += 1,
            }
        }
        entries.sort_by_key(|e| e.file_name());
        for entry in entries {
            let name = entry.file_name();
            let child = rel.join(&name);
            if child == local || name.to_string_lossy().ends_with(".inkstead-tmp") {
                continue;
            }
            let zip_name = child
                .components()
                .map(|c| c.as_os_str().to_string_lossy().into_owned())
                .collect::<Vec<_>>()
                .join("/");
            let Ok(kind) = entry.file_type() else {
                skipped += 1;
                continue;
            };
            if kind.is_dir() {
                zip.add_directory(format!("{zip_name}/"), options(0))
                    .map_err(zip_err)?;
                stack.push(child);
            } else if kind.is_file() {
                let path = root.join(&child);
                let len = entry.metadata().map(|m| m.len()).unwrap_or(0);
                let mut src = match open_for_backup(&path) {
                    Ok(f) => f,
                    // Removed since the listing: this backup misses it.
                    Err(e) if e.kind() == std::io::ErrorKind::NotFound => {
                        skipped += 1;
                        continue;
                    }
                    Err(e) => return Err(e).at(&path),
                };
                zip.start_file(zip_name, options(len)).map_err(zip_err)?;
                std::io::copy(&mut src, zip).at(&path)?;
            }
        }
    }
    if skipped > 0 {
        return Err(Error::Sync(format!(
            "The backup is incomplete: {skipped} item(s) couldn't be read. It wasn't saved; the \
             next backup tries again."
        )));
    }
    Ok(())
}

/// Opens a file for the backup. In tests a file can be made to look as if
/// it disappeared after the folder was listed.
fn open_for_backup(path: &Path) -> std::io::Result<fs::File> {
    if vanished_for_test(path) {
        return Err(std::io::ErrorKind::NotFound.into());
    }
    fs::File::open(path)
}

#[cfg(not(test))]
fn vanished_for_test(_: &Path) -> bool {
    false
}

#[cfg(test)]
fn vanished_for_test(path: &Path) -> bool {
    VANISHED.with(|v| v.borrow().as_deref() == Some(path))
}

#[cfg(test)]
thread_local! {
    static VANISHED: std::cell::RefCell<Option<PathBuf>> = const { std::cell::RefCell::new(None) };
}

fn options(len: u64) -> zip::write::SimpleFileOptions {
    zip::write::SimpleFileOptions::default()
        .compression_method(zip::CompressionMethod::Deflated)
        .large_file(len >= u32::MAX as u64)
}

/// Unpacks a backup into the empty folder `target` and gives the library
/// a new id. Returns its name.
fn unpack(zip_path: &Path, target: &Path) -> Result<String> {
    let file = fs::File::open(zip_path).at(zip_path)?;
    let bad = |e: zip::result::ZipError| Error::Sync(format!("The backup is damaged ({e})."));
    let mut zip = zip::ZipArchive::new(file).map_err(bad)?;
    let info_name = format!("{INKSTEAD_DIR}/{LIBRARY_FILE}");
    if zip.index_for_name(&info_name).is_none() {
        return Err(Error::Sync("This file is not an Inkstead backup.".into()));
    }
    let local = format!("{INKSTEAD_DIR}/{LOCAL_DIR}/");
    for i in 0..zip.len() {
        let mut entry = zip.by_index(i).map_err(bad)?;
        // Paths that leave the folder are skipped.
        let Some(rel) = entry.enclosed_name() else {
            continue;
        };
        let rel_text = rel.to_string_lossy().replace('\\', "/");
        if rel_text.starts_with(&local) {
            continue;
        }
        let out = target.join(&rel);
        if entry.is_dir() {
            fs::create_dir_all(&out).at(&out)?;
            continue;
        }
        if let Some(parent) = out.parent() {
            fs::create_dir_all(parent).at(parent)?;
        }
        let mut f = fs::File::create(&out).at(&out)?;
        std::io::copy(&mut entry, &mut f).at(&out)?;
    }
    // A new id: the restored library lives next to the one it came from,
    // with its own cache and without its sync setup.
    let path = target.join(INKSTEAD_DIR).join(LIBRARY_FILE);
    let bytes = fs::read(&path).at(&path)?;
    let mut info: LibraryInfo = serde_json::from_slice(&bytes).map_err(|source| Error::Json {
        path: path.clone(),
        source,
    })?;
    info.id = crate::ids::new_library_id();
    let json = serde_json::to_vec_pretty(&info).unwrap_or_default();
    write_atomic(&path, &json)?;
    if !target.join(INKSTEAD_DIR).join(CRDT_DIR).is_dir() {
        fs::create_dir_all(target.join(INKSTEAD_DIR).join(CRDT_DIR))
            .at(target.join(INKSTEAD_DIR))?;
    }
    Ok(info.name)
}

async fn list_on(place: &Place) -> Result<Vec<BackupEntry>> {
    let mut out: Vec<BackupEntry> = entries(place.list().await?);
    out.sort_by_key(|b| std::cmp::Reverse(b.created_ms));
    Ok(out)
}

/// The backups among file names and sizes, in the order given.
fn entries(files: Vec<(String, u64)>) -> Vec<BackupEntry> {
    files
        .into_iter()
        .filter_map(|(name, size)| {
            let (library, created_ms) = parse_backup_name(&name)?;
            Some(BackupEntry {
                encrypted: name.ends_with(ZIP_AGE),
                name,
                library,
                size,
                created_ms,
            })
        })
        .collect()
}

/// Of the files `present` in a backup place, the ones to delete after a
/// backup of the library `library`: none. Automatic cleanup is off, so
/// every backup and key file stays, on every route.
pub fn backups_to_remove(present: &[String], library: &str, newest: &str) -> Vec<String> {
    let _ = (present, library, newest);
    Vec::new()
}

/// The earlier cleanup rule, kept for reference and reachable only from
/// tests: this library's backups beyond the 7 daily, 4 weekly and 12
/// monthly ones to keep, with their key files.
#[cfg(test)]
fn retention_by_name_for_test(present: &[String], library: &str, newest: &str) -> Vec<String> {
    let mine = safe_file_stem(library);
    let ours: Vec<(String, i64)> = present
        .iter()
        .filter_map(|n| {
            let (lib, ms) = parse_backup_name(n)?;
            (lib == mine).then(|| (n.clone(), ms))
        })
        .collect();
    let keep = to_keep(&ours);
    let mut out = Vec::new();
    for (old, _) in ours {
        if keep.contains(&old) || old == newest {
            continue;
        }
        if old.ends_with(ZIP_AGE) {
            let stem = backup_stem(&old).to_owned();
            for suffix in [IDENTITY_SUFFIX, RECOVERY_SUFFIX] {
                let key = format!("{stem}{suffix}");
                if present.contains(&key) {
                    out.push(key);
                }
            }
        }
        out.push(old);
    }
    out
}

/// Checks the address, user name and app password and returns the WebDAV
/// folder that answered (for Nextcloud the files folder of the user).
pub fn webdav_check(url: &str, user: &str, password: &str) -> Result<String> {
    runtime().block_on(async {
        let dav = webdav::resolve(url, user, password).await?;
        Ok(dav.base().to_owned())
    })
}

/// Every backup in the server's `Inkstead` folder, newest first.
pub fn list_webdav_backups(url: &str, user: &str, password: &str) -> Result<Vec<BackupEntry>> {
    let dav = Dav::new(url, user, password)?;
    runtime().block_on(list_on(&Place::Dav(dav)))
}

/// Every backup in a folder on the device, newest first.
pub fn list_folder_backups(folder: &str) -> Result<Vec<BackupEntry>> {
    runtime().block_on(list_on(&Place::dir(folder)?))
}

/// Unpacks the backup `name` from a folder on the device into
/// `target_dir`, like [`restore_webdav_backup_with_password`]. An
/// encrypted backup needs its key files next to it and `backup_password`
/// (pass an empty one for a backup that isn't encrypted).
pub fn restore_folder_backup(
    folder: &str,
    name: &str,
    backup_password: &str,
    target_dir: &str,
) -> Result<String> {
    let pw = (!backup_password.is_empty()).then_some(backup_password);
    restore(&Place::dir(folder)?, name, pw, target_dir)
}

/// [`check_webdav_backup_password`] for a backup in a folder.
pub fn check_folder_backup_password(folder: &str, name: &str, backup_password: &str) -> Result<()> {
    check_password(&Place::dir(folder)?, name, backup_password)
}

/// Downloads the backup `name` and unpacks it into `target_dir`, which must
/// be empty or not there yet, as a new library (a new id, sync off).
/// Returns the library's name. Open it with [`Library::open_with`].
///
/// An encrypted backup fails with `Locked`; restore it with
/// [`restore_webdav_backup_with_password`].
pub fn restore_webdav_backup(
    url: &str,
    user: &str,
    password: &str,
    name: &str,
    target_dir: &str,
) -> Result<String> {
    restore(
        &Place::Dav(Dav::new(url, user, password)?),
        name,
        None,
        target_dir,
    )
}

/// [`restore_webdav_backup`] for a backup that may be encrypted:
/// `backup_password` is the password for encrypted notes of the library
/// it came from, or its recovery code. It is not needed for a backup that
/// isn't encrypted. A wrong one fails with `WrongPassword`, a damaged or
/// changed backup with `Sync` ("The backup is damaged …"); either way the
/// folder is left empty.
pub fn restore_webdav_backup_with_password(
    url: &str,
    user: &str,
    password: &str,
    name: &str,
    backup_password: &str,
    target_dir: &str,
) -> Result<String> {
    restore(
        &Place::Dav(Dav::new(url, user, password)?),
        name,
        Some(backup_password),
        target_dir,
    )
}

/// Checks `backup_password` (the password for encrypted notes, or the
/// recovery code) against the encrypted backup `name` without downloading
/// it, so the app can ask again before it switches libraries. Fails with
/// `WrongPassword`; a backup that isn't encrypted always passes.
pub fn check_webdav_backup_password(
    url: &str,
    user: &str,
    password: &str,
    name: &str,
    backup_password: &str,
) -> Result<()> {
    check_password(
        &Place::Dav(Dav::new(url, user, password)?),
        name,
        backup_password,
    )
}

fn check_password(place: &Place, name: &str, backup_password: &str) -> Result<()> {
    if parse_backup_name(name).is_none() || name.contains('/') {
        return Err(Error::InvalidArgument(format!("not a backup: {name}")));
    }
    if !name.ends_with(ZIP_AGE) {
        return Ok(());
    }
    runtime().block_on(backup_identity(place, name, backup_password))?;
    Ok(())
}

fn restore(
    place: &Place,
    name: &str,
    backup_password: Option<&str>,
    target_dir: &str,
) -> Result<String> {
    if parse_backup_name(name).is_none() || name.contains('/') {
        return Err(Error::InvalidArgument(format!("not a backup: {name}")));
    }
    let target = PathBuf::from(target_dir);
    fs::create_dir_all(&target).at(&target)?;
    if fs::read_dir(&target).at(&target)?.next().is_some() {
        return Err(Error::InvalidArgument(
            "the folder to restore into is not empty".into(),
        ));
    }
    // The download sits next to the folder, never inside the library.
    let part = target.with_file_name(format!(
        ".{}.inkstead-restore",
        target
            .file_name()
            .map(|n| n.to_string_lossy().into_owned())
            .unwrap_or_default()
    ));
    let plain = part.with_extension("inkstead-restore-zip");
    let result = (|| {
        let encrypted = name.ends_with(ZIP_AGE);
        // The key first: a wrong password is known before the download.
        let identity = if encrypted {
            let Some(backup_password) = backup_password else {
                return Err(Error::Locked);
            };
            Some(runtime().block_on(backup_identity(place, name, backup_password))?)
        } else {
            None
        };
        let found = runtime().block_on(place.get_to_file(name, &part))?;
        if !found {
            return Err(Error::NotFound(name.to_owned()));
        }
        match identity {
            Some(identity) => {
                decrypt_backup(&part, &identity, &plain)?;
                let _ = fs::remove_file(&part);
                unpack(&plain, &target)
            }
            None => unpack(&part, &target),
        }
    })();
    let _ = fs::remove_file(&part);
    let _ = fs::remove_file(&plain);
    if result.is_err() {
        // No partial library.
        if let Ok(entries) = fs::read_dir(&target) {
            for e in entries.flatten() {
                let p = e.path();
                let _ = if p.is_dir() {
                    fs::remove_dir_all(&p)
                } else {
                    fs::remove_file(&p)
                };
            }
        }
    }
    result
}

/// Unwraps the identity stored next to the encrypted backup `name` with
/// the password, or else with the recovery code.
async fn backup_identity(
    place: &Place,
    name: &str,
    backup_password: &str,
) -> Result<age::x25519::Identity> {
    let stem = backup_stem(name);
    let damaged = || Error::Sync("The backup's key file is missing or damaged.".into());
    let identity = place
        .get(&format!("{stem}{IDENTITY_SUFFIX}"))
        .await?
        .ok_or_else(damaged)?;
    let identity = String::from_utf8(identity).map_err(|_| damaged())?;
    match crate::vault::unwrap(&identity, backup_password) {
        Ok(identity) => return Ok(identity),
        Err(Error::WrongPassword) => {}
        Err(_) => return Err(damaged()),
    }
    // Not the password: perhaps the recovery code.
    let Some(recovery) = place.get(&format!("{stem}{RECOVERY_SUFFIX}")).await? else {
        return Err(Error::WrongPassword);
    };
    let recovery = String::from_utf8(recovery).map_err(|_| damaged())?;
    let code = crate::vault::normalize_recovery_code(backup_password);
    if code.len() != 24 {
        return Err(Error::WrongPassword);
    }
    match crate::vault::unwrap(&recovery, &code) {
        Ok(identity) => Ok(identity),
        Err(Error::WrongPassword) => Err(Error::WrongPassword),
        Err(_) => Err(damaged()),
    }
}

/// Decrypts the encrypted backup at `src` into a zip at `dest`. age checks
/// every 64 KiB chunk and the end of the stream, so a changed, cut or
/// lengthened backup fails here.
fn decrypt_backup(src: &Path, identity: &age::x25519::Identity, dest: &Path) -> Result<()> {
    let damaged = |e: &dyn std::fmt::Display| Error::Sync(format!("The backup is damaged ({e})."));
    let file = fs::File::open(src).at(src)?;
    let decryptor = age::Decryptor::new(BufReader::new(file)).map_err(|e| damaged(&e))?;
    let mut reader = decryptor
        .decrypt(std::iter::once(identity as &dyn age::Identity))
        .map_err(|e| match e {
            // The key file belongs to another backup.
            age::DecryptError::NoMatchingKeys => {
                Error::Sync("The backup's key file does not fit the backup.".into())
            }
            other => damaged(&other),
        })?;
    let mut out = BufWriter::new(fs::File::create(dest).at(dest)?);
    let mut buf = vec![0u8; 64 * 1024];
    loop {
        let n = match reader.read(&mut buf) {
            Ok(0) => break,
            Ok(n) => n,
            Err(e) if e.kind() == std::io::ErrorKind::Interrupted => continue,
            Err(e) => return Err(damaged(&e)),
        };
        out.write_all(&buf[..n]).at(dest)?;
    }
    out.flush().at(dest)?;
    Ok(())
}

impl Library {
    fn backup_file(&self) -> Result<PathBuf> {
        self.data_dir()
            .map(|d| d.join(SETTINGS_FILE))
            .ok_or_else(|| Error::InvalidArgument("backups need an app data folder".into()))
    }

    fn backup_stored(&self) -> Option<Stored> {
        read_stored(&self.backup_file().ok()?)
    }

    fn save_backup(&self, s: &Stored) -> Result<()> {
        save_stored(&self.backup_file()?, s)
    }

    /// The backup settings; an empty `url` and `folder` when no place is
    /// set up.
    pub fn backup_settings(&self) -> BackupSettings {
        self.backup_stored().map(Into::into).unwrap_or_default()
    }

    /// Sets up the WebDAV server for this library's backups: checks the
    /// sign-in, makes the `Inkstead` folder and keeps the address and user
    /// name (not the password). Keeps the schedule and the last result
    /// when the server was set up before. A backup folder set up before is
    /// replaced.
    pub fn connect_webdav(&self, url: &str, user: &str, password: &str) -> Result<BackupSettings> {
        if user.trim().is_empty() {
            return Err(Error::InvalidArgument("the user name is empty".into()));
        }
        self.backup_file()?;
        let base = runtime().block_on(async {
            let dav = webdav::resolve(url, user, password).await?;
            dav.mkcol(BACKUP_FOLDER).await?;
            Ok::<_, Error>(dav.base().to_owned())
        })?;
        let mut s = self.backup_stored().unwrap_or_default();
        if s.url != base || s.user != user.trim() {
            s.last_backup_ms = 0;
            s.last_error.clear();
        }
        s.v = 1;
        s.url = base;
        s.user = user.trim().to_owned();
        s.folder.clear();
        s.folder_label.clear();
        s.folder_direct = false;
        self.save_backup(&s)?;
        Ok(s.into())
    }

    /// Makes `folder` this library's backup place instead of a server.
    /// With `direct` the core writes there itself: the folder is made when
    /// needed and must take a file. Without, `folder` is only kept for the
    /// app (an Android tree URI) and the app copies the backups
    /// ([`Library::make_backup_in`]). `label` is the folder's name as the
    /// app shows it. Keeps the schedule and the encryption switch.
    pub fn set_backup_folder(
        &self,
        folder: &str,
        label: &str,
        direct: bool,
    ) -> Result<BackupSettings> {
        let folder = folder.trim();
        if folder.is_empty() {
            return Err(Error::InvalidArgument("no backup folder is chosen".into()));
        }
        self.backup_file()?;
        if direct {
            let dir = PathBuf::from(folder);
            // Backups inside the library would end up in the next backup.
            let root = fs::canonicalize(self.root()).unwrap_or_else(|_| self.root().to_owned());
            let inside = |p: &Path| p.starts_with(&root) || p.starts_with(self.root());
            let probe_dir = dir
                .ancestors()
                .find_map(|a| fs::canonicalize(a).ok())
                .unwrap_or_else(|| dir.clone());
            if inside(&dir) || inside(&probe_dir) {
                return Err(Error::InvalidArgument(
                    "choose a folder outside the library for its backups".into(),
                ));
            }
            let probe = dir.join(".inkstead-probe");
            fs::create_dir_all(&dir)
                .and_then(|_| fs::write(&probe, b"ok"))
                .map_err(|e| {
                    Error::Sync(format!(
                        "Inkstead can't write to this folder ({e}). Choose another one."
                    ))
                })?;
            let _ = fs::remove_file(&probe);
        }
        let mut s = self.backup_stored().unwrap_or_default();
        if s.folder != folder || !s.url.is_empty() {
            s.last_backup_ms = 0;
            s.last_error.clear();
        }
        s.v = 1;
        s.url.clear();
        s.user.clear();
        s.folder = folder.to_owned();
        s.folder_label = label.trim().to_owned();
        s.folder_direct = direct;
        self.save_backup(&s)?;
        Ok(s.into())
    }

    /// Forgets the server or folder. The backups in it stay.
    pub fn disconnect_webdav(&self) -> Result<()> {
        let path = self.backup_file()?;
        match fs::remove_file(&path) {
            Ok(()) => Ok(()),
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(()),
            Err(e) => Err(e).at(&path),
        }
    }

    fn stored_with_place(&self) -> Result<Stored> {
        self.backup_stored()
            .filter(Stored::has_place)
            .ok_or_else(|| Error::InvalidArgument("no backup place is set up".into()))
    }

    /// Turns "Encrypt backup" on or off for the next backups. On needs the
    /// password for encrypted notes to be set up (`set_up_encryption`);
    /// the library doesn't need to be unlocked. Backups already made stay
    /// as they are.
    pub fn set_backup_encryption(&self, on: bool) -> Result<()> {
        let mut s = self.stored_with_place()?;
        if on && self.backup_keys()?.is_none() {
            return Err(Error::InvalidArgument(
                "choose a password for encrypted notes first".into(),
            ));
        }
        if on && let Some(keys) = self.backup_keys()? {
            s.recipient = keys.0.to_string();
        }
        s.encrypt = on;
        self.save_backup(&s)
    }

    pub fn set_backup_schedule(&self, schedule: BackupSchedule) -> Result<()> {
        let mut s = self.stored_with_place()?;
        s.schedule = schedule;
        self.save_backup(&s)
    }

    /// True when a scheduled backup is due: a server or folder is set up,
    /// the schedule is on and the last backup is old enough. A failed
    /// attempt waits an hour before the next.
    pub fn backup_due(&self) -> bool {
        self.backup_stored().is_some_and(|s| due(&s))
    }

    /// Marks this library's backup as running; fails when one runs here
    /// or in another process.
    fn start_run(&self) -> Result<RunGuard> {
        let file = self.backup_file()?;
        start_run(self.id(), file.parent().unwrap_or(Path::new(".")))
    }

    /// Keeps the result of an attempt for [`Library::backup_settings`].
    fn record(&self, s: Stored, made_ms: Option<i64>, error: Option<String>) -> Result<()> {
        record_to(&self.backup_file()?, s, made_ms, error)
    }

    /// Makes a backup now and prunes old ones. `password` is the server's
    /// app password; a folder needs none. The result, success or not, is
    /// kept for [`Library::backup_settings`].
    pub fn back_up_now(&self, password: &str) -> Result<BackupEntry> {
        let s = self.stored_with_place()?;
        let place = s.place(password)?;
        let _guard = self.start_run()?;
        let result = self.back_up_to(&s, &place, true);
        let error = result.as_ref().err().map(message);
        let made = result.as_ref().ok().map(|e| e.created_ms);
        self.record(s, made, error)?;
        result
    }

    /// For a backup folder the app fills itself: writes the next backup's
    /// files into `dir` (a folder of the app's, empty or not there yet) and
    /// returns the backup and every file written; the backup's zip comes
    /// last, so copy them in that order. Doesn't prune or keep a result:
    /// call [`Library::finish_backup`] once the files are copied (or the
    /// copy failed).
    pub fn make_backup_in(&self, dir: &str) -> Result<BackupMade> {
        let s = self.stored_with_place()?;
        let place = Place::dir(dir)?;
        let _guard = self.start_run()?;
        let result = runtime()
            .block_on(place.prepare())
            .and_then(|_| self.back_up_to(&s, &place, false));
        match result {
            Ok(entry) => {
                let mut files: Vec<String> = runtime()
                    .block_on(place.list())?
                    .into_iter()
                    .map(|(n, _)| n)
                    .filter(|n| n.starts_with(backup_stem(&entry.name)))
                    .filter(|n| *n != entry.name)
                    .collect();
                files.sort();
                files.push(entry.name.clone());
                let pending = Pending {
                    name: entry.name.clone(),
                    place: s.place_key(),
                };
                let path = self.backup_file()?.with_file_name(PENDING_FILE);
                let json = serde_json::to_vec_pretty(&pending).unwrap_or_default();
                write_atomic(&path, &json)?;
                Ok(BackupMade { entry, files })
            }
            Err(e) => {
                self.record(s, None, Some(message(&e)))?;
                Err(e)
            }
        }
    }

    /// Ends a backup the app copied to its folder: `error` is empty after
    /// a good copy, else what went wrong (kept for the Backup page). The
    /// result counts only for the backup [`Library::make_backup_in`] made
    /// last and for the place it was made for; otherwise it is dropped.
    /// Returns the files to delete in the folder: none, as cleanup is off.
    pub fn finish_backup(
        &self,
        newest: &str,
        error: &str,
        present: &[String],
    ) -> Result<Vec<String>> {
        let s = self.stored_with_place()?;
        let pending: Option<Pending> = fs::read(self.backup_file()?.with_file_name(PENDING_FILE))
            .ok()
            .and_then(|b| serde_json::from_slice(&b).ok());
        if !pending.is_some_and(|p| p.name == newest && p.place == s.place_key()) {
            crate::crash::log_event("backup.result_dropped", None);
            return Ok(Vec::new());
        }
        if !error.trim().is_empty() {
            self.record(s, None, Some(error.trim().to_owned()))?;
            return Ok(Vec::new());
        }
        let made = parse_backup_name(newest).map(|p| p.1);
        self.record(s, made, None)?;
        Ok(backups_to_remove(present, self.name(), newest))
    }

    fn back_up_to(&self, s: &Stored, place: &Place, prune: bool) -> Result<BackupEntry> {
        let tmp = self.backup_file()?.with_file_name("backup-upload.zip");
        // Notes closed with changes from other devices are written first.
        self.write_dirty()?;
        let keys = if s.encrypt {
            let keys = self.backup_keys()?.ok_or_else(|| {
                Error::Sync(
                    "Encrypted backups need the password for encrypted notes. Choose one first."
                        .into(),
                )
            })?;
            // Kept for backups made in the background without the library.
            let recipient = keys.0.to_string();
            if let Some(mut now) = self.backup_stored()
                && now.recipient != recipient
            {
                now.recipient = recipient;
                self.save_backup(&now)?;
            }
            Some(keys)
        } else {
            None
        };
        run_backup(self.root(), &tmp, self.name(), keys.as_ref(), place, prune)
    }

    /// The backups in this library's backup place, newest first.
    /// `password` is the server's app password; a folder needs none.
    pub fn list_backups(&self, password: &str) -> Result<Vec<BackupEntry>> {
        let s = self.stored_with_place()?;
        runtime().block_on(list_on(&s.place(password)?))
    }
}

/// The text to show for a failed backup.
fn message(e: &Error) -> String {
    match e {
        Error::Sync(m) => m.clone(),
        Error::Io { source, .. } => format!("The backup could not be written ({source})."),
        other => other.to_string(),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn ms(text: &str) -> i64 {
        NaiveDateTime::parse_from_str(text, "%Y-%m-%dT%H%M")
            .unwrap()
            .and_utc()
            .timestamp_millis()
    }

    /// The background backup of a closed library read its id from `library.json`, which in a
    /// cloud folder anyone with write access to the folder writes, and joined it into a path.
    #[test]
    fn a_closed_library_with_an_id_that_is_no_plain_name_is_not_backed_up() {
        let dir = tempfile::tempdir().unwrap();
        let root = dir.path().join("lib");
        std::fs::create_dir_all(root.join(INKSTEAD_DIR)).unwrap();
        std::fs::write(
            root.join(INKSTEAD_DIR).join(LIBRARY_FILE),
            r#"{"id":"../../elsewhere","name":"x","format":1,"created":"2026-11-24T00:00:00Z"}"#,
        )
        .unwrap();
        let app = dir.path().join("app");
        let result = back_up_closed_library(root.to_str().unwrap(), app.to_str().unwrap(), "");
        assert!(result.is_err(), "{result:?}");
    }

    #[test]
    fn names() {
        let at = ms("2026-10-25T0300");
        let name = backup_name("Study: Biology", at);
        assert_eq!(name, "Inkstead-Study\u{A789} Biology-2026-10-25T0300.zip");
        assert_eq!(
            parse_backup_name(&name),
            Some(("Study\u{A789} Biology".into(), at))
        );
        assert_eq!(
            parse_backup_name("Inkstead-a-b-2026-01-02T0405.zip"),
            Some(("a-b".into(), ms("2026-01-02T0405")))
        );
        assert_eq!(parse_backup_name("Inkstead-2026-01-02T0405.zip"), None);
        assert_eq!(parse_backup_name("notes.zip"), None);
        // Encrypted backups, and their key files that aren't backups.
        let enc = encrypted_backup_name("Lib", at);
        assert_eq!(enc, "Inkstead-Lib-2026-10-25T0300.zip.age");
        assert_eq!(parse_backup_name(&enc), Some(("Lib".into(), at)));
        assert_eq!(backup_stem(&enc), "Inkstead-Lib-2026-10-25T0300");
        assert_eq!(
            parse_backup_name("Inkstead-Lib-2026-10-25T0300.identity.age"),
            None
        );
        assert_eq!(parse_backup_name("Inkstead-Lib-2026-10-25T0300.age"), None);
    }

    #[test]
    fn retention_keeps_days_weeks_and_months() {
        // A backup every day at 03:00 for 400 days, and a second one on
        // the last day.
        let start = ms("2025-10-01T0300");
        let mut all: Vec<(String, i64)> = (0..400)
            .map(|d| {
                let t = start + d * DAY_MS;
                (backup_name("Lib", t), t)
            })
            .collect();
        let last = start + 399 * DAY_MS + 3600 * 1000;
        all.push((backup_name("Lib", last), last));
        let keep = to_keep(&all);
        // The newest wins its day; the earlier one that day goes.
        assert!(keep.contains(&backup_name("Lib", last)));
        assert!(!keep.contains(&backup_name("Lib", start + 399 * DAY_MS)));
        // 7 days, 4 weeks and 12 months overlap: never more than 23.
        assert!(keep.len() <= 23 && keep.len() >= 12, "{}", keep.len());
        for d in 393..399 {
            assert!(keep.contains(&backup_name("Lib", start + d * DAY_MS)));
        }
        // Nothing older than about a year.
        assert!(
            keep.iter()
                .all(|n| parse_backup_name(n).unwrap().1 > last - 366 * DAY_MS)
        );
        // Few backups: all kept.
        assert_eq!(to_keep(&all[..3]).len(), 3);
    }

    #[test]
    fn snapshot_and_unpack() {
        let root = tempfile::tempdir().unwrap();
        let lib = Library::open(root.path()).unwrap();
        lib.create_folder("", "Biology").unwrap();
        lib.create_note("Biology", "Cells").unwrap();
        let old_id = lib.id().to_owned();
        let out = tempfile::tempdir().unwrap();
        let zip = out.path().join("b.zip");
        snapshot(root.path(), &zip, None).unwrap();
        let target = out.path().join("restored");
        let name = unpack(&zip, &target).unwrap();
        assert_eq!(name, lib.name());
        assert!(target.join("Biology/Cells.md").is_file());
        assert!(!target.join(INKSTEAD_DIR).join(LOCAL_DIR).exists());
        let back = Library::open(&target).unwrap();
        assert_ne!(back.id(), old_id);
        // A zip without a library is refused.
        let other = out.path().join("o.zip");
        let mut w = zip::ZipWriter::new(fs::File::create(&other).unwrap());
        w.start_file("a.md", options(1)).unwrap();
        w.write_all(b"x").unwrap();
        w.finish().unwrap();
        let err = unpack(&other, &out.path().join("o")).unwrap_err();
        assert!(err.to_string().contains("not an Inkstead backup"), "{err}");

        // Encrypted as a stream to an age recipient, and back.
        #[allow(deprecated)]
        let identity = age::x25519::Identity::generate();
        let enc = out.path().join("b.zip.age");
        snapshot(root.path(), &enc, Some(&identity.to_public())).unwrap();
        let plain = out.path().join("b2.zip");
        decrypt_backup(&enc, &identity, &plain).unwrap();
        let name = unpack(&plain, &out.path().join("r2")).unwrap();
        assert_eq!(name, lib.name());
        assert!(out.path().join("r2/Biology/Cells.md").is_file());
        // Another identity doesn't fit.
        #[allow(deprecated)]
        let other = age::x25519::Identity::generate();
        let err = decrypt_backup(&enc, &other, &out.path().join("b3.zip")).unwrap_err();
        assert!(err.to_string().contains("does not fit"), "{err}");
    }

    fn names_in(dir: &Path) -> Vec<(String, Vec<u8>)> {
        let mut v: Vec<(String, Vec<u8>)> = fs::read_dir(dir)
            .unwrap()
            .flatten()
            .map(|e| {
                (
                    e.file_name().to_string_lossy().into_owned(),
                    fs::read(e.path()).unwrap(),
                )
            })
            .collect();
        v.sort();
        v
    }

    #[test]
    fn cleanup_lists_nothing_and_the_earlier_rule_is_only_kept() {
        let mut present: Vec<String> = (1..=30)
            .map(|d| format!("Inkstead-Notes-2025-03-{d:02}T0300.zip.age"))
            .collect();
        for d in 1..=30 {
            present.push(format!("Inkstead-Notes-2025-03-{d:02}T0300.identity.age"));
        }
        let newest = "Inkstead-Notes-2025-04-01T0300.zip.age";
        present.push(newest.into());
        assert!(backups_to_remove(&present, "Notes", newest).is_empty());
        assert!(!retention_by_name_for_test(&present, "Notes", newest).is_empty());
    }

    fn library_with_a_note() -> (tempfile::TempDir, PathBuf) {
        let root = tempfile::tempdir().unwrap();
        let lib = Library::open(root.path()).unwrap();
        lib.create_folder("", "Biology").unwrap();
        lib.create_note("Biology", "Cells").unwrap();
        let note = root.path().join("Biology/Cells.md");
        (root, note)
    }

    #[test]
    fn a_backup_in_the_same_minute_replaces_nothing() {
        let (root, _) = library_with_a_note();
        let out = tempfile::tempdir().unwrap();
        let folder = out.path().join("place");
        fs::create_dir_all(&folder).unwrap();
        let place = Place::dir(folder.to_str().unwrap()).unwrap();
        let at = ms("2026-12-03T0300");
        let tmp = out.path().join("upload.zip");

        // A plain backup of that minute is there.
        fs::write(folder.join(backup_name("Notes", at)), b"first").unwrap();
        let before = names_in(&folder);
        let err = run_backup_at(root.path(), &tmp, "Notes", None, &place, true, at).unwrap_err();
        assert!(err.to_string().contains("already there"), "{err}");
        assert_eq!(names_in(&folder), before);

        // Only the key file of an encrypted one is there: nothing is written.
        #[allow(deprecated)]
        let identity = age::x25519::Identity::generate();
        let keys: Keys = (
            identity.to_public(),
            "identity".into(),
            Some("recovery".into()),
        );
        let stem = backup_stem(&encrypted_backup_name("Notes", at)).to_owned();
        fs::write(folder.join(format!("{stem}{RECOVERY_SUFFIX}")), b"kept").unwrap();
        let before = names_in(&folder);
        let err =
            run_backup_at(root.path(), &tmp, "Notes", Some(&keys), &place, true, at).unwrap_err();
        assert!(err.to_string().contains("already there"), "{err}");
        assert_eq!(names_in(&folder), before);

        // The write itself refuses too, whatever was listed before it.
        let err = runtime()
            .block_on(place.put(&backup_name("Notes", at), b"second".to_vec()))
            .unwrap_err();
        assert!(err.to_string().contains("already there"), "{err}");
        fs::write(&tmp, b"second").unwrap();
        let err = runtime()
            .block_on(place.put_file(&backup_name("Notes", at), &tmp))
            .unwrap_err();
        assert!(err.to_string().contains("already there"), "{err}");
        assert_eq!(names_in(&folder), before);

        // Another minute is a new backup.
        let next = ms("2026-12-03T0301");
        run_backup_at(root.path(), &tmp, "Notes", None, &place, true, next).unwrap();
        assert_eq!(names_in(&folder).len(), before.len() + 1);
    }

    #[test]
    fn a_backup_that_misses_a_file_is_incomplete_and_not_saved() {
        let (root, note) = library_with_a_note();
        let out = tempfile::tempdir().unwrap();
        let folder = out.path().join("place");
        let place = Place::dir(folder.to_str().unwrap()).unwrap();
        let tmp = out.path().join("upload.zip");
        VANISHED.with(|v| *v.borrow_mut() = Some(note.clone()));
        let result = run_backup(root.path(), &tmp, "Notes", None, &place, true);
        VANISHED.with(|v| *v.borrow_mut() = None);
        let err = result.unwrap_err();
        assert!(err.to_string().contains("incomplete: 1 item"), "{err}");
        assert!(names_in(&folder).is_empty());
    }

    fn stored_for(folder: &str) -> Stored {
        Stored {
            v: 1,
            folder: folder.into(),
            folder_direct: true,
            schedule: BackupSchedule::Daily,
            ..Default::default()
        }
    }

    #[test]
    fn a_result_counts_only_for_the_place_it_was_made_for() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join(SETTINGS_FILE);

        // The place changed during the run: the result is dropped.
        save_stored(&path, &stored_for("/b")).unwrap();
        record_to(&path, stored_for("/a"), Some(now_ms()), None).unwrap();
        let now = read_stored(&path).unwrap();
        assert_eq!(now.folder, "/b");
        assert_eq!(now.last_backup_ms, 0);
        record_to(&path, stored_for("/a"), None, Some("failed".into())).unwrap();
        assert!(read_stored(&path).unwrap().last_error.is_empty());

        // The place was removed during the run: nothing comes back.
        let gone = dir.path().join("gone").join(SETTINGS_FILE);
        record_to(&gone, stored_for("/a"), Some(now_ms()), None).unwrap();
        assert!(!gone.exists());

        // Same place: only the result is added to the current settings.
        let mut current = stored_for("/b");
        current.schedule = BackupSchedule::Off;
        save_stored(&path, &current).unwrap();
        record_to(&path, stored_for("/b"), Some(now_ms()), None).unwrap();
        let now = read_stored(&path).unwrap();
        assert!(now.last_backup_ms > 0);
        assert_eq!(now.schedule, BackupSchedule::Off);
    }
}
