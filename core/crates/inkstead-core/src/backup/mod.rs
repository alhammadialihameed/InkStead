// SPDX-License-Identifier: GPL-3.0-or-later

//! Backups to WebDAV and Nextcloud (SYN-19) and restoring them (SYN-22).
//!
//! A backup is a snapshot of the whole library as one zip,
//! `<folder>/Inkstead/Inkstead-<library>-<YYYY-MM-DDTHHMM>.zip` (UTC):
//! the readable files and `.inkstead/` with the CRDT logs, so a restore
//! keeps the full history. `.inkstead/local/` belongs to one copy of the
//! library and stays out. Old backups are pruned to the last 7 daily, 4
//! weekly and 12 monthly ones.
//!
//! The core keeps the server address, the user name, the schedule and the
//! last result in `<app-data>/libraries/<id>/backup.json`. The password is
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

mod webdav;

use std::collections::HashSet;
use std::fs;
use std::io::{BufReader, BufWriter, Read, Seek, Write};
use std::path::{Path, PathBuf};
use std::sync::{Mutex, OnceLock};

use chrono::{DateTime, Datelike, NaiveDateTime, Utc};
use serde::{Deserialize, Serialize};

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
    pub schedule: BackupSchedule,
    /// When the last backup finished, Unix milliseconds; 0 for never.
    pub last_backup_ms: i64,
    /// Why the last attempt failed; empty after a success.
    pub last_error: String,
    /// Backups are encrypted with the password for encrypted notes.
    pub encrypt: bool,
}

/// One backup on the server.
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
}

impl From<Stored> for BackupSettings {
    fn from(s: Stored) -> Self {
        BackupSettings {
            url: s.url,
            user: s.user,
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

struct RunGuard(String);

impl Drop for RunGuard {
    fn drop(&mut self) {
        running()
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .remove(&self.0);
    }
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
/// 12 months that have one.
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
/// `.inkstead/local/` and temporary files.
fn add_tree<W: Write + Seek>(zip: &mut zip::ZipWriter<W>, root: &Path) -> Result<()> {
    let local = Path::new(INKSTEAD_DIR).join(LOCAL_DIR);
    let mut stack = vec![PathBuf::new()];
    while let Some(rel) = stack.pop() {
        let dir = root.join(&rel);
        let mut entries: Vec<fs::DirEntry> = fs::read_dir(&dir)
            .at(&dir)?
            .filter_map(|e| e.ok())
            .collect();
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
                continue;
            };
            if kind.is_dir() {
                zip.add_directory(format!("{zip_name}/"), options(0))
                    .map_err(zip_err)?;
                stack.push(child);
            } else if kind.is_file() {
                let path = root.join(&child);
                let len = entry.metadata().map(|m| m.len()).unwrap_or(0);
                let mut src = match fs::File::open(&path) {
                    Ok(f) => f,
                    // Removed since the listing.
                    Err(e) if e.kind() == std::io::ErrorKind::NotFound => continue,
                    Err(e) => return Err(e).at(&path),
                };
                zip.start_file(zip_name, options(len)).map_err(zip_err)?;
                std::io::copy(&mut src, zip).at(&path)?;
            }
        }
    }
    Ok(())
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

async fn list_on(dav: &Dav) -> Result<Vec<BackupEntry>> {
    let mut out: Vec<BackupEntry> = dav
        .list(BACKUP_FOLDER)
        .await?
        .unwrap_or_default()
        .into_iter()
        .filter(|e| !e.is_folder)
        .filter_map(|e| {
            let (library, created_ms) = parse_backup_name(&e.name)?;
            Some(BackupEntry {
                encrypted: e.name.ends_with(ZIP_AGE),
                name: e.name,
                library,
                size: e.size,
                created_ms,
            })
        })
        .collect();
    out.sort_by_key(|b| std::cmp::Reverse(b.created_ms));
    Ok(out)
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
    runtime().block_on(list_on(&dav))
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
    restore(url, user, password, name, None, target_dir)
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
    restore(url, user, password, name, Some(backup_password), target_dir)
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
    if parse_backup_name(name).is_none() || name.contains('/') {
        return Err(Error::InvalidArgument(format!("not a backup: {name}")));
    }
    if !name.ends_with(ZIP_AGE) {
        return Ok(());
    }
    let dav = Dav::new(url, user, password)?;
    runtime().block_on(backup_identity(&dav, name, backup_password))?;
    Ok(())
}

fn restore(
    url: &str,
    user: &str,
    password: &str,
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
    let dav = Dav::new(url, user, password)?;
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
            Some(runtime().block_on(backup_identity(&dav, name, backup_password))?)
        } else {
            None
        };
        let found =
            runtime().block_on(dav.get_to_file(&format!("{BACKUP_FOLDER}/{name}"), &part))?;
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
    dav: &Dav,
    name: &str,
    backup_password: &str,
) -> Result<age::x25519::Identity> {
    let stem = backup_stem(name);
    let damaged = || Error::Sync("The backup's key file is missing or damaged.".into());
    let identity = dav
        .get(&format!("{BACKUP_FOLDER}/{stem}{IDENTITY_SUFFIX}"))
        .await?
        .ok_or_else(damaged)?;
    let identity = String::from_utf8(identity).map_err(|_| damaged())?;
    match crate::vault::unwrap(&identity, backup_password) {
        Ok(identity) => return Ok(identity),
        Err(Error::WrongPassword) => {}
        Err(_) => return Err(damaged()),
    }
    // Not the password: perhaps the recovery code.
    let Some(recovery) = dav
        .get(&format!("{BACKUP_FOLDER}/{stem}{RECOVERY_SUFFIX}"))
        .await?
    else {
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
        let path = self.backup_file().ok()?;
        let bytes = fs::read(path).ok()?;
        serde_json::from_slice(&bytes).ok()
    }

    fn save_backup(&self, s: &Stored) -> Result<()> {
        let path = self.backup_file()?;
        if let Some(parent) = path.parent() {
            fs::create_dir_all(parent).at(parent)?;
        }
        let json = serde_json::to_vec_pretty(s).unwrap_or_default();
        write_atomic(&path, &json)
    }

    /// The backup settings; an empty `url` when no server is set up.
    pub fn backup_settings(&self) -> BackupSettings {
        self.backup_stored().map(Into::into).unwrap_or_default()
    }

    /// Sets up the WebDAV server for this library's backups: checks the
    /// sign-in, makes the `Inkstead` folder and keeps the address and user
    /// name (not the password). Keeps the schedule and the last result
    /// when the server was set up before.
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
        self.save_backup(&s)?;
        Ok(s.into())
    }

    /// Forgets the server. The backups on it stay.
    pub fn disconnect_webdav(&self) -> Result<()> {
        let path = self.backup_file()?;
        match fs::remove_file(&path) {
            Ok(()) => Ok(()),
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(()),
            Err(e) => Err(e).at(&path),
        }
    }

    /// Turns "Encrypt backup" on or off for the next backups. On needs the
    /// password for encrypted notes to be set up (`set_up_encryption`);
    /// the library doesn't need to be unlocked. Backups already made stay
    /// as they are.
    pub fn set_backup_encryption(&self, on: bool) -> Result<()> {
        let mut s = self
            .backup_stored()
            .ok_or_else(|| Error::InvalidArgument("no backup server is set up".into()))?;
        if on && self.backup_keys()?.is_none() {
            return Err(Error::InvalidArgument(
                "choose a password for encrypted notes first".into(),
            ));
        }
        s.encrypt = on;
        self.save_backup(&s)
    }

    pub fn set_backup_schedule(&self, schedule: BackupSchedule) -> Result<()> {
        let mut s = self
            .backup_stored()
            .ok_or_else(|| Error::InvalidArgument("no backup server is set up".into()))?;
        s.schedule = schedule;
        self.save_backup(&s)
    }

    /// True when a scheduled backup is due: a server is set up, the
    /// schedule is on and the last backup is old enough. A failed attempt
    /// waits an hour before the next.
    pub fn backup_due(&self) -> bool {
        let Some(s) = self.backup_stored() else {
            return false;
        };
        let every = match s.schedule {
            BackupSchedule::Off => return false,
            BackupSchedule::Daily => DAY_MS,
            BackupSchedule::Weekly => 7 * DAY_MS,
        };
        // An hour of slack, so a daily backup does not drift later each
        // day.
        let due = now_ms() - s.last_backup_ms >= every - 3600 * 1000;
        let resting = !s.last_error.is_empty() && now_ms() - s.last_attempt_ms < 3600 * 1000;
        !s.url.is_empty() && due && !resting
    }

    /// Makes a backup now and prunes old ones. The result, success or not,
    /// is kept for [`Library::backup_settings`].
    pub fn back_up_now(&self, password: &str) -> Result<BackupEntry> {
        let mut s = self
            .backup_stored()
            .filter(|s| !s.url.is_empty())
            .ok_or_else(|| Error::InvalidArgument("no backup server is set up".into()))?;
        let id = self.id().to_owned();
        if !running()
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .insert(id.clone())
        {
            return Err(Error::Sync("A backup is running already.".into()));
        }
        let _guard = RunGuard(id);
        let result = self.back_up_to(&s, password);
        match &result {
            Ok(entry) => {
                s.last_backup_ms = entry.created_ms.max(now_ms());
                s.last_error.clear();
            }
            Err(e) => s.last_error = message(e),
        }
        s.last_attempt_ms = now_ms();
        // Settings changed in the meantime (the schedule) win.
        if let Some(now) = self.backup_stored() {
            s.schedule = now.schedule;
            s.encrypt = now.encrypt;
        }
        self.save_backup(&s)?;
        result
    }

    fn back_up_to(&self, s: &Stored, password: &str) -> Result<BackupEntry> {
        let data = self.backup_file()?;
        let tmp = data.with_file_name("backup-upload.zip");
        // Notes closed with changes from other devices are written first.
        self.write_dirty()?;
        let keys = if s.encrypt {
            Some(self.backup_keys()?.ok_or_else(|| {
                Error::Sync(
                    "Encrypted backups need the password for encrypted notes. Choose one first."
                        .into(),
                )
            })?)
        } else {
            None
        };
        let made = now_ms();
        let name = match keys {
            Some(_) => encrypted_backup_name(self.name(), made),
            None => backup_name(self.name(), made),
        };
        let stem = backup_stem(&name).to_owned();
        let dav = Dav::new(&s.url, &s.user, password)?;
        let result = (|| {
            snapshot(self.root(), &tmp, keys.as_ref().map(|k| &k.0))?;
            let size = fs::metadata(&tmp).at(&tmp)?.len();
            runtime().block_on(async {
                dav.mkcol(BACKUP_FOLDER).await?;
                // The key files go first: an encrypted backup on the
                // server can always be opened.
                if let Some((_, identity, recovery)) = &keys {
                    dav.put(
                        &format!("{BACKUP_FOLDER}/{stem}{IDENTITY_SUFFIX}"),
                        identity.clone().into_bytes(),
                    )
                    .await?;
                    if let Some(recovery) = recovery {
                        dav.put(
                            &format!("{BACKUP_FOLDER}/{stem}{RECOVERY_SUFFIX}"),
                            recovery.clone().into_bytes(),
                        )
                        .await?;
                    }
                }
                dav.put_file(&format!("{BACKUP_FOLDER}/{name}"), &tmp)
                    .await?;
                // Pruning is only for this library's backups.
                let mine = safe_file_stem(self.name());
                let ours: Vec<(String, i64)> = list_on(&dav)
                    .await?
                    .into_iter()
                    .filter(|b| b.library == mine)
                    .map(|b| (b.name, b.created_ms))
                    .collect();
                let keep = to_keep(&ours);
                for (old, _) in ours {
                    if !keep.contains(&old) && old != name {
                        dav.delete(&format!("{BACKUP_FOLDER}/{old}")).await?;
                        if old.ends_with(ZIP_AGE) {
                            let old_stem = backup_stem(&old);
                            for suffix in [IDENTITY_SUFFIX, RECOVERY_SUFFIX] {
                                dav.delete(&format!("{BACKUP_FOLDER}/{old_stem}{suffix}"))
                                    .await?;
                            }
                        }
                    }
                }
                Ok::<_, Error>(())
            })?;
            Ok(BackupEntry {
                encrypted: keys.is_some(),
                name: name.clone(),
                library: safe_file_stem(self.name()),
                size,
                created_ms: parse_backup_name(&name).map(|p| p.1).unwrap_or(made),
            })
        })();
        let _ = fs::remove_file(&tmp);
        result
    }

    /// The backups on this library's server, newest first.
    pub fn list_backups(&self, password: &str) -> Result<Vec<BackupEntry>> {
        let s = self
            .backup_stored()
            .filter(|s| !s.url.is_empty())
            .ok_or_else(|| Error::InvalidArgument("no backup server is set up".into()))?;
        list_webdav_backups(&s.url, &s.user, password)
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
        let identity = age::x25519::Identity::generate();
        let enc = out.path().join("b.zip.age");
        snapshot(root.path(), &enc, Some(&identity.to_public())).unwrap();
        let plain = out.path().join("b2.zip");
        decrypt_backup(&enc, &identity, &plain).unwrap();
        let name = unpack(&plain, &out.path().join("r2")).unwrap();
        assert_eq!(name, lib.name());
        assert!(out.path().join("r2/Biology/Cells.md").is_file());
        // Another identity doesn't fit.
        let other = age::x25519::Identity::generate();
        let err = decrypt_backup(&enc, &other, &out.path().join("b3.zip")).unwrap_err();
        assert!(err.to_string().contains("does not fit"), "{err}");
    }
}
