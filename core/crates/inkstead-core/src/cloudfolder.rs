// SPDX-License-Identifier: GPL-3.0-or-later

//! Libraries in cloud folders (M8): iCloud Drive, Google Drive, OneDrive,
//! Huawei Drive or any folder another program syncs. See
//! `docs/cloud-folders.md`.
//!
//! In cloud folder mode the provider brings other devices' files at its own
//! pace, so the core
//!
//! - reads the records other devices wrote to their log folders and
//!   applies them like updates that came through sync ([`Library::rescan`]);
//! - counts a provider's stand-in for a file that is not on this device yet
//!   (iCloud's `.Name.md.icloud`) as the item itself, without reading it;
//! - lets new, changed and missing files settle before it acts on them:
//!   the file must stay the same for [`SETTLE_MS`] while no log records
//!   come in and no other device's log file waits for download. Otherwise a
//!   note whose file arrived before its log record would be merged twice.

use std::collections::{BTreeSet, HashMap};
use std::sync::Mutex;
use std::sync::atomic::{AtomicI64, Ordering};

use crate::crdt::log::{FileCursor, RecordKind};
use crate::error::{Error, Result};
use crate::library::Library;
use crate::util::now_ms;

/// How long a file must stay unchanged before the core acts on it.
pub const SETTLE_MS: i64 = 20_000;

/// Cache key of the bytes read so far from other devices' log files.
const SEEN_KEY: &str = "cloud_folder_seen";

/// True for a provider's stand-in for a file that is not on the device
/// (`.Name.ext.icloud`).
pub fn is_placeholder_name(name: &str) -> bool {
    placeholder_target(name).is_some()
}

/// The name of the file a stand-in stands for: `.Plan.md.icloud` is
/// `Plan.md`.
pub fn placeholder_target(name: &str) -> Option<&str> {
    name.strip_prefix('.')?
        .strip_suffix(".icloud")
        .filter(|n| !n.is_empty() && !n.starts_with('.'))
}

/// The name of a provider's stand-in for `name`: `Plan.md` is `.Plan.md.icloud` (the reverse of
/// [`placeholder_target`]).
pub fn placeholder_name(name: &str) -> String {
    format!(".{name}.icloud")
}

/// A name for the other version of a file the provider kept two of:
/// `Notes/Plan.md` becomes `Notes/Plan (conflict iPad 2026-10-31 1405).md`.
/// `at_ms` is the time of that version, in UTC.
pub fn conflict_copy_name(path: &str, device: &str, at_ms: i64) -> String {
    let (dir, name) = match path.rfind('/') {
        Some(i) => (&path[..=i], &path[i + 1..]),
        None => ("", path),
    };
    let (stem, ext) = split_ext(name);
    let stamp = crate::util::rfc3339_utc(at_ms);
    // 2026-10-31T14:05:09Z → 2026-10-31 1405
    let stamp = format!("{} {}{}", &stamp[..10], &stamp[11..13], &stamp[14..16]);
    let device = if device.trim().is_empty() {
        String::new()
    } else {
        crate::util::safe_file_stem(device)
    };
    let tag = if device.is_empty() {
        format!("conflict {stamp}")
    } else {
        format!("conflict {device} {stamp}")
    };
    format!("{dir}{stem} ({tag}){ext}")
}

/// `Plan.md` → (`Plan`, `.md`); `Plan.md.age` → (`Plan`, `.md.age`).
fn split_ext(name: &str) -> (&str, &str) {
    if let Some(stem) = name.strip_suffix(".md.age") {
        return (stem, ".md.age");
    }
    match name.rfind('.') {
        Some(i) if i > 0 => (&name[..i], &name[i..]),
        _ => (name, ""),
    }
}

/// True for files the core rebuilds from the log: notes, pages,
/// `book.json` and everything in `.inkstead/`. A conflict in one of them
/// needs no copy.
pub fn rebuilt_from_log(path: &str) -> bool {
    let name = path.rsplit('/').next().unwrap_or(path);
    path.starts_with(".inkstead/")
        || path.contains("/.inkstead/")
        || name.ends_with(".md")
        || name.ends_with(".md.age")
        || name.ends_with(".inkj")
        || (name == crate::doc::notebook::BOOK_FILE && path.contains(".ink/"))
}

/// What the app shows and does for a library in a cloud folder.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct CloudFolderStatus {
    /// Items (library paths) whose files the provider has not brought to
    /// this device yet. The app can ask the provider to download them.
    pub not_local: Vec<String>,
    /// Items that changed, appeared or went away and wait to settle.
    pub waiting: Vec<String>,
}

/// The state of cloud folder mode, kept while the library is open.
pub(crate) struct CloudFolder {
    settle_ms: i64,
    /// What waits to settle: key → (first seen, size, mtime).
    pending: Mutex<HashMap<String, (i64, u64, i64)>>,
    not_local: Mutex<BTreeSet<String>>,
    seen: Mutex<Option<HashMap<String, FileCursor>>>,
    /// When the last log records came from another device.
    last_log_ms: AtomicI64,
}

impl CloudFolder {
    pub(crate) fn new(settle_ms: i64) -> Self {
        CloudFolder {
            settle_ms,
            pending: Mutex::default(),
            not_local: Mutex::default(),
            seen: Mutex::default(),
            last_log_ms: AtomicI64::new(0),
        }
    }

    /// True once the item under `key` has stayed at (`size`, `mtime`) for
    /// the settle time and the log is quiet. It stays known until
    /// [`CloudFolder::forget`].
    /// Whether `key` waits to settle, still as it was when first seen.
    pub(crate) fn waiting(&self, key: &str, size: u64, mtime: i64) -> bool {
        self.pending
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .get(key)
            .is_some_and(|&(_, s, m)| s == size && m == mtime)
    }

    pub(crate) fn settled(&self, key: &str, size: u64, mtime: i64, log_pending: bool) -> bool {
        if self.settle_ms <= 0 {
            return true;
        }
        let now = now_ms();
        let mut pending = self.pending.lock().unwrap_or_else(|e| e.into_inner());
        let first = match pending.get(key) {
            Some(&(first, s, m)) if s == size && m == mtime => first,
            _ => {
                pending.insert(key.to_owned(), (now, size, mtime));
                return false;
            }
        };
        let quiet = !log_pending && now - self.last_log_ms.load(Ordering::SeqCst) >= self.settle_ms;
        now - first >= self.settle_ms && quiet
    }

    /// Forgets the item under `key` once the core acted on it.
    pub(crate) fn forget(&self, key: &str) {
        self.pending
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .remove(key);
    }

    /// Forgets what waits under keys for which `keep` is false.
    pub(crate) fn retain_pending(&self, keep: impl Fn(&str) -> bool) {
        self.pending
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .retain(|k, _| keep(k));
    }

    pub(crate) fn set_not_local(&self, paths: BTreeSet<String>) {
        *self.not_local.lock().unwrap_or_else(|e| e.into_inner()) = paths;
    }

    fn status(&self) -> CloudFolderStatus {
        let not_local = self
            .not_local
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .iter()
            .cloned()
            .collect();
        let mut waiting: Vec<String> = self
            .pending
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .keys()
            .filter_map(|k| k.split_once(':').map(|(_, p)| p.to_owned()))
            .collect();
        waiting.sort();
        waiting.dedup();
        CloudFolderStatus { not_local, waiting }
    }
}

/// The file in a device's log folder that says which device it is, so
/// the others can list it by name (#176).
pub const DEVICE_FILE: &str = "device.json";

/// A device that writes to this library's cloud folder (iCloud Drive and
/// the other providers): Settings › Sync and devices lists them (#176).
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct CloudDevice {
    /// The device id (its log folder's name).
    pub id: String,
    /// The name the device gave itself; empty until it has written it.
    pub name: String,
    /// `ipados`, `ios`, `android`, `harmonyos`; empty when unknown.
    pub platform: String,
    /// When it last wrote to the library (its newest log file), Unix ms.
    pub last_write_ms: i64,
    pub this_device: bool,
}

#[derive(serde::Deserialize, serde::Serialize)]
struct DeviceFile {
    name: String,
    platform: String,
}

impl Library {
    /// Tells the other devices on this cloud folder who this device is:
    /// writes `device.json` (name and platform) into its own log folder.
    /// The app calls it when the library opens and when the name changes;
    /// an unchanged file is not written again.
    pub fn set_cloud_device_info(&self, name: &str, platform: &str) -> Result<()> {
        let dir = self.log().root().join(self.device_id().as_str());
        let path = dir.join(DEVICE_FILE);
        let doc = DeviceFile {
            name: name.trim().to_owned(),
            platform: platform.trim().to_owned(),
        };
        let bytes = serde_json::to_vec(&doc).unwrap_or_default();
        if std::fs::read(&path).is_ok_and(|old| old == bytes) {
            return Ok(());
        }
        std::fs::create_dir_all(&dir).map_err(|e| Error::Io {
            path: dir.clone(),
            source: e,
        })?;
        crate::util::write_atomic(&path, &bytes)
    }

    /// The devices that write to this library: one per log folder in
    /// `.inkstead/crdt/`, with the name it gave itself and when it last
    /// wrote, most recent first, this device first of all. In a cloud
    /// folder these are the devices the provider syncs it to.
    pub fn cloud_folder_devices(&self) -> Result<Vec<CloudDevice>> {
        let root = self.log().root().to_owned();
        let me = self.device_id().as_str().to_owned();
        let mut out = Vec::new();
        let Ok(entries) = std::fs::read_dir(&root) else {
            return Ok(out);
        };
        for entry in entries.flatten() {
            let path = entry.path();
            let Some(id) = path.file_name().and_then(|n| n.to_str()).map(str::to_owned) else {
                continue;
            };
            if !path.is_dir() || id.starts_with('.') {
                continue;
            }
            let info: Option<DeviceFile> = std::fs::read(path.join(DEVICE_FILE))
                .ok()
                .and_then(|b| serde_json::from_slice(&b).ok());
            let last_write_ms = std::fs::read_dir(&path)
                .into_iter()
                .flatten()
                .flatten()
                .filter(|e| e.file_name() != DEVICE_FILE)
                .filter_map(|e| e.metadata().ok())
                .map(|m| crate::util::mtime_ms(&m))
                .max()
                .unwrap_or(0);
            out.push(CloudDevice {
                this_device: id == me,
                name: info.as_ref().map(|i| i.name.clone()).unwrap_or_default(),
                platform: info.map(|i| i.platform).unwrap_or_default(),
                id,
                last_write_ms,
            });
        }
        out.sort_by(|a, b| {
            b.this_device
                .cmp(&a.this_device)
                .then(b.last_write_ms.cmp(&a.last_write_ms))
                .then(a.id.cmp(&b.id))
        });
        Ok(out)
    }

    /// True when the library was opened in cloud folder mode.
    pub fn is_cloud_folder(&self) -> bool {
        self.cloud().is_some()
    }

    /// Reads what the provider brought: other devices' log records first,
    /// then the folder. Call it when the provider reports a change, when the
    /// app comes to the foreground and now and then while the library is
    /// shown. Works for any library; only cloud folder mode reads the logs
    /// and lets files settle.
    pub fn rescan(&self) -> Result<CloudFolderStatus> {
        self.ingest_shared_log()?;
        {
            let _guard = self.lock_tree();
            self.write_dirty()?;
            self.reconcile_locked(true, &Default::default())?;
        }
        Ok(self.cloud_folder_status())
    }

    /// Items not on this device yet and items waiting to settle, as of the
    /// last scan.
    pub fn cloud_folder_status(&self) -> CloudFolderStatus {
        self.cloud().map(CloudFolder::status).unwrap_or_default()
    }

    /// Applies the records other devices added to their log folders since
    /// the last time.
    pub(crate) fn ingest_shared_log(&self) -> Result<()> {
        // A provider can deliver a sealed notebook after its manifest entry, without new records.
        if self.encryption_setting_unreadable() {
            self.forget_tree();
        }
        let Some(cf) = self.cloud() else {
            return Ok(());
        };
        let mut slot = cf.seen.lock().unwrap_or_else(|e| e.into_inner());
        let seen = slot.get_or_insert_with(|| {
            self.cache
                .get(SEEN_KEY)
                .and_then(|b| serde_json::from_slice(&b).ok())
                .unwrap_or_default()
        });
        // Publish the cursor only once the batch has been applied so a failed ingest can be retried.
        let mut next = seen.clone();
        let records = self.log().read_others(&mut next)?;
        let mut updates = Vec::with_capacity(records.len());
        for r in records {
            if r.kind == RecordKind::Sealed as u8 {
                updates.push((
                    format!("{}{}", crate::vault::SEALED_PREFIX, r.doc_id),
                    r.data,
                ));
            } else if let Ok(data) = self.log().open_shared(&r) {
                updates.push((r.doc_id, data));
            }
        }
        if !updates.is_empty() {
            cf.last_log_ms.store(now_ms(), Ordering::SeqCst);
        }
        self.apply_shared_batch(&updates, seen)?;
        if let Ok(bytes) = serde_json::to_vec(&next) {
            self.cache.set(SEEN_KEY, &bytes)?;
        }
        *seen = next;
        Ok(())
    }

    /// Takes what is in other devices' log folders now as read: the library
    /// just opened and loaded it.
    pub(crate) fn mark_shared_log_read(&self) -> Result<()> {
        let Some(cf) = self.cloud() else {
            return Ok(());
        };
        if self.cache.get(SEEN_KEY).is_some() {
            return Ok(());
        }
        let mut seen = HashMap::new();
        self.log().read_others(&mut seen)?;
        if let Ok(bytes) = serde_json::to_vec(&seen) {
            self.cache.set(SEEN_KEY, &bytes)?;
        }
        *cf.seen.lock().unwrap_or_else(|e| e.into_inner()) = Some(seen);
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn placeholders() {
        assert_eq!(placeholder_target(".Plan.md.icloud"), Some("Plan.md"));
        assert_eq!(
            placeholder_target(".seg-000001.log.icloud"),
            Some("seg-000001.log")
        );
        assert_eq!(placeholder_target("Plan.md.icloud"), None);
        assert_eq!(placeholder_target("..icloud"), None);
        assert_eq!(placeholder_target(".icloud"), None);
        assert!(!is_placeholder_name(".Plan.md.inkstead-tmp"));
        assert_eq!(
            placeholder_target(&placeholder_name("todo.txt")),
            Some("todo.txt")
        );
    }

    #[test]
    fn conflict_names() {
        // 2026-10-31 14:05:09 UTC
        let at = 1_793_455_509_000;
        assert_eq!(
            conflict_copy_name("Notes/Diagram.png", "My iPad", at),
            "Notes/Diagram (conflict My iPad 2026-10-31 1405).png"
        );
        assert_eq!(
            conflict_copy_name("Secret.md.age", "", at),
            "Secret (conflict 2026-10-31 1405).md.age"
        );
        assert_eq!(
            conflict_copy_name("README", "Pixel", at),
            "README (conflict Pixel 2026-10-31 1405)"
        );
    }

    #[test]
    fn what_the_log_rebuilds() {
        assert!(rebuilt_from_log("Plan.md"));
        assert!(rebuilt_from_log("Biology.ink/book.json"));
        assert!(rebuilt_from_log("Biology.ink/p-01.inkj"));
        assert!(rebuilt_from_log(".inkstead/library.json"));
        assert!(!rebuilt_from_log("Diagram.png"));
        assert!(!rebuilt_from_log("book.json"));
    }

    #[test]
    fn settling() {
        let cf = CloudFolder::new(0);
        assert!(cf.settled("add:a", 1, 1, true));
        let cf = CloudFolder::new(60_000);
        assert!(!cf.settled("add:a", 1, 1, false));
        assert!(!cf.settled("add:a", 1, 1, false));
        assert_eq!(cf.status().waiting, vec!["a".to_owned()]);
    }

    #[test]
    fn every_device_on_the_folder_is_listed_with_its_name_and_last_write() {
        // #176: Sync and devices lists the devices that use this library
        // through iCloud Drive (or another cloud folder).
        let dir = tempfile::tempdir().unwrap();
        let lib = Library::open(dir.path()).unwrap();
        lib.create_notebook("Biology").unwrap();
        lib.set_cloud_device_info("My iPad", "ipados").unwrap();
        // Another device's folder, as iCloud brings it.
        let other = lib.log().root().join("d-01OTHERDEVICE");
        std::fs::create_dir_all(&other).unwrap();
        std::fs::write(other.join("seg-000001.log"), b"x").unwrap();
        std::fs::write(
            other.join(DEVICE_FILE),
            br#"{"name":"My iPhone","platform":"ios"}"#,
        )
        .unwrap();
        // One that never said who it is.
        std::fs::create_dir_all(lib.log().root().join("d-01SILENT")).unwrap();

        let devices = lib.cloud_folder_devices().unwrap();
        assert_eq!(devices.len(), 3, "{devices:?}");
        assert!(devices[0].this_device);
        assert_eq!(
            (devices[0].name.as_str(), devices[0].platform.as_str()),
            ("My iPad", "ipados")
        );
        assert!(
            devices[0].last_write_ms > 0,
            "this device wrote the notebook"
        );
        let phone = devices.iter().find(|d| d.id == "d-01OTHERDEVICE").unwrap();
        assert_eq!(
            (phone.name.as_str(), phone.platform.as_str()),
            ("My iPhone", "ios")
        );
        assert!(!phone.this_device && phone.last_write_ms > 0);
        let silent = devices.iter().find(|d| d.id == "d-01SILENT").unwrap();
        assert_eq!((silent.name.as_str(), silent.last_write_ms), ("", 0));

        // The same name again leaves the file alone.
        let file = lib
            .log()
            .root()
            .join(lib.device_id().as_str())
            .join(DEVICE_FILE);
        let before = std::fs::metadata(&file).unwrap().modified().unwrap();
        lib.set_cloud_device_info("My iPad ", "ipados").unwrap();
        assert_eq!(
            std::fs::metadata(&file).unwrap().modified().unwrap(),
            before
        );
    }
}
