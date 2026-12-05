// SPDX-License-Identifier: GPL-3.0-or-later

//! The envelope store: `<app-data>/libraries/<id>/mesh.sqlite`.
//!
//! It keeps every envelope this device sealed or received, by
//! `(sender, client_msg_id)`, so that LAN peers and cloud folders can be
//! brought up to date from it, and so the same envelope arriving a second
//! time (over the server and over the LAN, say) is not applied twice. It
//! also keeps the roster and the positions of the cloud transports.
//!
//! Like the cache it holds nothing that can't be had again: other devices
//! still have their envelopes, and the CRDT log has this device's changes.

use std::collections::BTreeMap;
use std::path::Path;
use std::sync::{Mutex, MutexGuard};

use rusqlite::{Connection, OptionalExtension, params};

use crate::error::{Error, IoContext, Result};

pub(crate) const STORE_FILE: &str = "mesh.sqlite";

pub(crate) struct Store {
    conn: Mutex<Connection>,
    /// Where a damaged store was moved when this one was started.
    moved_aside: Option<std::path::PathBuf>,
}

fn sql(e: rusqlite::Error) -> Error {
    Error::Index(format!("envelope store: {e}"))
}

/// Deletes the store of a library (sync turned off).
pub(crate) fn remove(dir: &Path) {
    for suffix in ["", "-wal", "-shm"] {
        let _ = std::fs::remove_file(dir.join(format!("{STORE_FILE}{suffix}")));
    }
}

impl Store {
    /// Opens `<dir>/mesh.sqlite`, creating it when there is none. The store
    /// may hold envelopes and positions found nowhere else on this device,
    /// so it is never removed: one that SQLite shows is damaged is moved
    /// aside and kept, and a new one started ([`Store::moved_aside`]); any
    /// other error fails, with every file kept.
    pub(crate) fn open(dir: &Path) -> Result<Self> {
        std::fs::create_dir_all(dir).at(dir)?;
        let path = dir.join(STORE_FILE);
        let (conn, moved_aside) = crate::cache::open_keeping(&path, Self::open_file)?;
        Ok(Store {
            conn: Mutex::new(conn),
            moved_aside,
        })
    }

    /// Where a damaged store was moved and kept when this one was started;
    /// `None` when it opened as it was.
    // Its callers in sync/ report it in a later change.
    #[cfg_attr(not(test), allow(dead_code))]
    pub(crate) fn moved_aside(&self) -> Option<&Path> {
        self.moved_aside.as_deref()
    }

    #[cfg(test)]
    pub(crate) fn in_memory() -> Result<Self> {
        let conn = Connection::open_in_memory().map_err(sql)?;
        Self::init(&conn)?;
        Ok(Store {
            conn: Mutex::new(conn),
            moved_aside: None,
        })
    }

    fn open_file(path: &Path) -> std::result::Result<Connection, crate::cache::OpenFail> {
        let fail = |e| crate::cache::OpenFail::from_sql(path, e);
        let conn = Connection::open(path).map_err(fail)?;
        conn.busy_timeout(std::time::Duration::from_millis(500))
            .map_err(fail)?;
        conn.pragma_update(None, "journal_mode", "WAL")
            .map_err(fail)?;
        conn.pragma_update(None, "synchronous", "NORMAL")
            .map_err(fail)?;
        Self::init_sql(&conn).map_err(fail)?;
        conn.busy_timeout(std::time::Duration::from_secs(5))
            .map_err(fail)?;
        Ok(conn)
    }

    #[cfg(test)]
    fn init(conn: &Connection) -> Result<()> {
        Self::init_sql(conn).map_err(sql)
    }

    fn init_sql(conn: &Connection) -> rusqlite::Result<()> {
        conn.execute_batch(
            "CREATE TABLE IF NOT EXISTS env (
                 sender BLOB NOT NULL, msg INTEGER NOT NULL, own INTEGER NOT NULL,
                 data BLOB NOT NULL, PRIMARY KEY (sender, msg)) WITHOUT ROWID;
             CREATE TABLE IF NOT EXISTS meta (key TEXT PRIMARY KEY, value BLOB NOT NULL);",
        )
    }

    fn conn(&self) -> MutexGuard<'_, Connection> {
        self.conn.lock().unwrap_or_else(|e| e.into_inner())
    }

    /// Stores an envelope (its protobuf encoding, `seq` 0). False when it
    /// was there already.
    pub(crate) fn insert(&self, sender: &[u8], msg: u64, own: bool, data: &[u8]) -> Result<bool> {
        let n = self
            .conn()
            .execute(
                "INSERT OR IGNORE INTO env (sender, msg, own, data) VALUES (?1, ?2, ?3, ?4)",
                params![sender, msg as i64, own as i64, data],
            )
            .map_err(sql)?;
        Ok(n > 0)
    }

    pub(crate) fn has(&self, sender: &[u8], msg: u64) -> bool {
        self.conn()
            .query_row(
                "SELECT 1 FROM env WHERE sender = ?1 AND msg = ?2",
                params![sender, msg as i64],
                |_| Ok(()),
            )
            .optional()
            .ok()
            .flatten()
            .is_some()
    }

    /// The version vector: the newest `client_msg_id` held per sender.
    pub(crate) fn version_vector(&self) -> BTreeMap<Vec<u8>, u64> {
        let conn = self.conn();
        let Ok(mut stmt) = conn.prepare("SELECT sender, MAX(msg) FROM env GROUP BY sender") else {
            return BTreeMap::new();
        };
        stmt.query_map([], |r| {
            Ok((r.get::<_, Vec<u8>>(0)?, r.get::<_, i64>(1)? as u64))
        })
        .map(|rows| rows.filter_map(|r| r.ok()).collect())
        .unwrap_or_default()
    }

    /// Envelopes of `sender` after `msg`, oldest first.
    pub(crate) fn after(
        &self,
        sender: &[u8],
        msg: u64,
        limit: usize,
    ) -> Result<Vec<(u64, Vec<u8>)>> {
        let conn = self.conn();
        let mut stmt = conn
            .prepare(
                "SELECT msg, data FROM env WHERE sender = ?1 AND msg > ?2 ORDER BY msg LIMIT ?3",
            )
            .map_err(sql)?;
        let rows = stmt
            .query_map(params![sender, msg as i64, limit as i64], |r| {
                Ok((r.get::<_, i64>(0)? as u64, r.get::<_, Vec<u8>>(1)?))
            })
            .map_err(sql)?;
        rows.collect::<std::result::Result<Vec<_>, _>>()
            .map_err(sql)
    }

    pub(crate) fn count_after(&self, sender: &[u8], msg: u64) -> u32 {
        self.conn()
            .query_row(
                "SELECT COUNT(*) FROM env WHERE sender = ?1 AND msg > ?2",
                params![sender, msg as i64],
                |r| r.get::<_, i64>(0),
            )
            .unwrap_or(0) as u32
    }

    #[cfg(test)]
    pub(crate) fn is_empty(&self) -> bool {
        self.conn()
            .query_row("SELECT COUNT(*) FROM env", [], |r| r.get::<_, i64>(0))
            .unwrap_or(0)
            == 0
    }

    /// A small value, `None` when it is missing. A failed read also gives
    /// `None` here; use [`Store::try_get`] where that difference matters.
    pub(crate) fn get(&self, key: &str) -> Option<Vec<u8>> {
        self.conn()
            .query_row("SELECT value FROM meta WHERE key = ?1", [key], |r| r.get(0))
            .optional()
            .ok()
            .flatten()
    }

    pub(crate) fn set(&self, key: &str, value: &[u8]) -> Result<()> {
        self.conn()
            .execute(
                "INSERT INTO meta (key, value) VALUES (?1, ?2)
                 ON CONFLICT(key) DO UPDATE SET value = excluded.value",
                params![key, value],
            )
            .map_err(sql)?;
        Ok(())
    }

    pub(crate) fn remove_prefix(&self, prefix: &str) -> Result<()> {
        self.conn()
            .execute(
                "DELETE FROM meta WHERE substr(key, 1, length(?1)) = ?1",
                [prefix],
            )
            .map_err(sql)?;
        Ok(())
    }

    /// A small value: `Ok(None)` when it is missing, an error when it
    /// can't be read.
    // Callers in sync/ move to this in a later change.
    #[cfg_attr(not(test), allow(dead_code))]
    pub(crate) fn try_get(&self, key: &str) -> Result<Option<Vec<u8>>> {
        self.conn()
            .query_row("SELECT value FROM meta WHERE key = ?1", [key], |r| r.get(0))
            .optional()
            .map_err(sql)
    }

    /// A position: `Ok(None)` when it is missing, an error when it can't be
    /// read or isn't 8 bytes long.
    // Callers in sync/ move to this in a later change.
    #[cfg_attr(not(test), allow(dead_code))]
    pub(crate) fn try_get_u64(&self, key: &str) -> Result<Option<u64>> {
        match self.try_get(key)? {
            None => Ok(None),
            Some(b) => <[u8; 8]>::try_from(b.as_slice())
                .map(|b| Some(u64::from_be_bytes(b)))
                .map_err(|_| Error::Index(format!("envelope store: {key} is not a position"))),
        }
    }

    /// A position, 0 when it is missing. A failed read or a malformed value
    /// also gives 0 here; use [`Store::try_get_u64`] where that difference
    /// matters.
    pub(crate) fn get_u64(&self, key: &str) -> u64 {
        self.get(key)
            .and_then(|b| <[u8; 8]>::try_from(b.as_slice()).ok())
            .map(u64::from_be_bytes)
            .unwrap_or(0)
    }

    pub(crate) fn set_u64(&self, key: &str, value: u64) -> Result<()> {
        self.set(key, &value.to_be_bytes())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn envelopes_and_positions() {
        let store = Store::in_memory().unwrap();
        assert!(store.is_empty());
        assert!(store.insert(b"a", 5, true, b"five").unwrap());
        assert!(!store.insert(b"a", 5, true, b"again").unwrap());
        assert!(store.insert(b"a", 7, true, b"seven").unwrap());
        assert!(store.insert(b"b", 1, false, b"one").unwrap());
        assert!(store.has(b"a", 7));
        assert!(!store.has(b"a", 6));
        let vv = store.version_vector();
        assert_eq!(vv.get(b"a".as_slice()), Some(&7));
        assert_eq!(vv.get(b"b".as_slice()), Some(&1));
        assert_eq!(
            store.after(b"a", 5, 10).unwrap(),
            vec![(7, b"seven".to_vec())]
        );
        assert_eq!(store.count_after(b"a", 0), 2);
        store.set_u64("cloud:x:seq", 42).unwrap();
        assert_eq!(store.get_u64("cloud:x:seq"), 42);
        store.remove_prefix("cloud:x:").unwrap();
        assert_eq!(store.get_u64("cloud:x:seq"), 0);
    }

    #[test]
    fn failed_read_is_an_error() {
        let store = Store::in_memory().unwrap();
        store.set_u64("cloud:x:seq", 42).unwrap();
        store.set("short", b"abc").unwrap();
        assert_eq!(store.try_get_u64("cloud:x:seq").unwrap(), Some(42));
        assert_eq!(store.try_get_u64("absent").unwrap(), None);
        assert_eq!(store.try_get("absent").unwrap(), None);
        assert!(store.try_get_u64("short").is_err());
        store.conn().execute_batch("DROP TABLE meta").unwrap();
        assert!(store.try_get("cloud:x:seq").is_err());
        assert!(store.try_get_u64("cloud:x:seq").is_err());
    }

    /// Makes `path` unreadable. False when it stays readable (as root, say),
    /// so the caller skips its test.
    #[cfg(unix)]
    fn make_unreadable(path: &Path) -> bool {
        use std::os::unix::fs::PermissionsExt;
        std::fs::set_permissions(path, std::fs::Permissions::from_mode(0o000)).unwrap();
        if std::fs::File::open(path).is_ok() {
            eprintln!("SKIPPED (doesn't count): the file is still readable");
            return false;
        }
        true
    }

    #[cfg(unix)]
    #[test]
    fn open_error_keeps_files() {
        use std::os::unix::fs::PermissionsExt;
        let dir = tempfile::tempdir().unwrap();
        {
            let store = Store::open(dir.path()).unwrap();
            assert!(store.insert(b"a", 1, true, b"one").unwrap());
        }
        let path = dir.path().join(STORE_FILE);
        let wal = dir.path().join(format!("{STORE_FILE}-wal"));
        let shm = dir.path().join(format!("{STORE_FILE}-shm"));
        std::fs::write(&wal, b"").unwrap();
        std::fs::write(&shm, b"").unwrap();
        let before = std::fs::read(&path).unwrap();
        if !make_unreadable(&path) {
            return;
        }
        assert!(Store::open(dir.path()).is_err());
        assert!(
            std::fs::read_dir(dir.path())
                .unwrap()
                .flatten()
                .all(|e| !e.file_name().to_string_lossy().contains(".unreadable-")),
            "nothing moved aside"
        );
        std::fs::set_permissions(&path, std::fs::Permissions::from_mode(0o600)).unwrap();
        assert_eq!(std::fs::read(&path).unwrap(), before);
        assert_eq!(std::fs::read(&wal).unwrap(), b"");
        assert_eq!(std::fs::read(&shm).unwrap(), b"");
        let store = Store::open(dir.path()).unwrap();
        assert!(store.has(b"a", 1));
    }

    #[test]
    fn a_damaged_store_is_moved_aside_and_kept() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join(STORE_FILE);
        let junk = vec![b'x'; 4096];
        std::fs::write(&path, &junk).unwrap();
        let store = Store::open(dir.path()).unwrap();
        let aside = store.moved_aside().expect("moved aside").to_path_buf();
        assert_eq!(std::fs::read(&aside).unwrap(), junk);
        assert!(store.insert(b"a", 1, true, b"one").unwrap());
    }
}
