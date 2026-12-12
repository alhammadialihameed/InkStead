// SPDX-License-Identifier: GPL-3.0-or-later

//! The private cache of a library (SYN-03): `crdt-cache.sqlite` in the
//! app's data folder, never in the library. It records what the core last
//! wrote to each readable file (to tell its own writes from changes made
//! outside Inkstead, SYN-02), where each manifest item is on disk, the sync
//! outbox (SYN-05) and small values such as the server position.
//!
//! The outbox holds changes not sent yet and the file records hold merge
//! bases, so a cache is never removed. A cache that SQLite shows is damaged
//! is moved aside and kept (`<name>.unreadable-<time>`) and a new one is
//! started, which [`Cache::moved_aside`] reports. Any other open error
//! (busy, locked, no permission) fails and keeps every file. A library
//! opened without an app data folder keeps the cache in memory.

use std::collections::HashMap;
use std::path::{Path, PathBuf};
use std::sync::{Mutex, MutexGuard};

use rusqlite::{Connection, OptionalExtension, params};

use crate::error::{Error, IoContext, Result};

/// Version of the cache tables. A file with another version is kept and
/// refused, never rebuilt.
///
/// When this is raised, a cache of an older version must be migrated, or
/// moved aside and kept, and never refused: otherwise everyone who updates
/// can't open their library any more.
const SCHEMA: i64 = 1;

/// The file name inside `<app-data>/libraries/<library-id>/`.
pub const CACHE_FILE: &str = "crdt-cache.sqlite";

/// What the core last wrote to a file.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct FileRecord {
    pub size: u64,
    pub mtime: i64,
    pub hash: [u8; 32],
    /// The text as written, for Markdown notes (three-way merge base).
    pub base: Option<String>,
}

/// Where a manifest item is on disk.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ItemRecord {
    pub item: String,
    /// Item path for live items; the trash entry folder name for trashed
    /// ones.
    pub path: String,
    pub kind: String,
    pub trashed: bool,
}

/// A local update waiting to be sent.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct OutboxEntry {
    pub id: i64,
    pub doc: String,
    pub data: Vec<u8>,
    pub created: i64,
    /// The `client_msg_id` it was sent with; 0 while not sent yet.
    pub msg: u64,
}

pub struct Cache {
    conn: Mutex<Connection>,
    path: Option<PathBuf>,
    /// Where a damaged cache was moved when this one was started.
    moved_aside: Option<PathBuf>,
}

fn sql(e: rusqlite::Error) -> Error {
    Error::Index(format!("cache: {e}"))
}

/// Why opening a local SQLite file failed.
pub(crate) enum OpenFail {
    /// SQLite showed the file is damaged or isn't a database.
    Damaged(String),
    /// Busy or locked by another connection: it may work in a moment.
    Busy(String),
    /// Anything else, or a file this version refuses: returned as it is.
    Refused(Error),
}

/// How long one open attempt waits for a busy file, and how many attempts.
const BUSY_WAIT: std::time::Duration = std::time::Duration::from_millis(500);
const OPEN_ATTEMPTS: u32 = 3;

impl OpenFail {
    /// Sorts a SQLite error: damage and busy apart, the rest refused as
    /// "couldn't open this library's local data".
    pub(crate) fn from_sql(path: &Path, e: rusqlite::Error) -> OpenFail {
        use rusqlite::ErrorCode as C;
        match e.sqlite_error_code() {
            Some(C::NotADatabase | C::DatabaseCorrupt) => OpenFail::Damaged(e.to_string()),
            Some(C::DatabaseBusy | C::DatabaseLocked) => OpenFail::Busy(e.to_string()),
            _ => OpenFail::Refused(local_data_error(path, &e.to_string())),
        }
    }
}

fn local_data_error(path: &Path, why: &str) -> Error {
    Error::Io {
        path: path.to_path_buf(),
        source: std::io::Error::other(format!("couldn't open this library's local data: {why}")),
    }
}

/// Opens the SQLite file at `path` with `open`. Busy or locked: tried again
/// a few times, then "try again later", with every file kept. Damaged: the
/// file and its `-wal` and `-shm` are moved aside and kept as
/// `<name>.unreadable-<time>`, and a new file is opened; the second value
/// says where they went. Nothing is ever removed.
pub(crate) fn open_keeping<T>(
    path: &Path,
    open: impl Fn(&Path) -> std::result::Result<T, OpenFail>,
) -> Result<(T, Option<PathBuf>)> {
    let mut attempt = 0;
    loop {
        attempt += 1;
        match open(path) {
            Ok(c) => return Ok((c, None)),
            Err(OpenFail::Refused(e)) => return Err(e),
            Err(OpenFail::Busy(why)) => {
                if attempt >= OPEN_ATTEMPTS {
                    return Err(local_data_error(
                        path,
                        &format!("it's in use, try again in a moment ({why})"),
                    ));
                }
                std::thread::sleep(BUSY_WAIT);
            }
            Err(OpenFail::Damaged(why)) => {
                let aside =
                    move_aside(path).map_err(|e| local_data_error(path, &format!("{why}; {e}")))?;
                return match open(path) {
                    Ok(c) => Ok((c, Some(aside))),
                    Err(OpenFail::Refused(e)) => Err(e),
                    Err(OpenFail::Busy(why) | OpenFail::Damaged(why)) => {
                        Err(local_data_error(path, &why))
                    }
                };
            }
        }
    }
}

/// Moves a damaged SQLite file, with its `-wal` and `-shm` first, to
/// `<name>.unreadable-<time>`, all or nothing: when a rename fails, the
/// ones done are put back, so a file and its log are never split, and no
/// new file is started.
fn move_aside(path: &Path) -> std::io::Result<PathBuf> {
    let aside = PathBuf::from(format!(
        "{}.unreadable-{}",
        path.display(),
        crate::util::now_ms()
    ));
    let mut moved: Vec<(PathBuf, PathBuf)> = Vec::new();
    for suffix in ["-wal", "-shm", ""] {
        let from = PathBuf::from(format!("{}{suffix}", path.display()));
        if !from.exists() {
            continue;
        }
        let to = PathBuf::from(format!("{}{suffix}", aside.display()));
        if let Err(e) = rename_for_move(&from, &to) {
            for (from, to) in moved.iter().rev() {
                let _ = move_to_new_name(to, from);
            }
            return Err(e);
        }
        moved.push((from, to));
    }
    // Only that it happened, never where: the log holds no paths.
    crate::crash::log_event("local_data.moved_aside", None);
    Ok(aside)
}

/// Gives `from` the new name `to`, never over a file that has that name:
/// a hard link makes the new name (refused when it's taken), then the old
/// name goes. Where a folder takes no hard links, it's renamed only when
/// nothing has the new name.
fn move_to_new_name(from: &Path, to: &Path) -> std::io::Result<()> {
    match std::fs::hard_link(from, to) {
        Ok(()) => std::fs::remove_file(from).inspect_err(|_| {
            // The old name stays, so the new one goes again: one name, as before.
            let _ = std::fs::remove_file(to);
        }),
        Err(e) if e.kind() == std::io::ErrorKind::AlreadyExists => Err(e),
        Err(_) if std::fs::symlink_metadata(to).is_ok() => Err(std::io::Error::new(
            std::io::ErrorKind::AlreadyExists,
            "the name is taken",
        )),
        Err(_) => std::fs::rename(from, to),
    }
}

#[cfg(not(test))]
fn rename_for_move(from: &Path, to: &Path) -> std::io::Result<()> {
    move_to_new_name(from, to)
}

/// In tests, renaming the one path a test names fails.
#[cfg(test)]
fn rename_for_move(from: &Path, to: &Path) -> std::io::Result<()> {
    if tests::RENAME_FAILS.with(|f| f.borrow().as_deref() == Some(from)) {
        return Err(std::io::Error::other("this rename fails in the test"));
    }
    move_to_new_name(from, to)
}

impl Cache {
    /// Opens `<dir>/crdt-cache.sqlite`, creating it when there is none.
    /// Another version of Inkstead's cache is refused and kept. A damaged
    /// one is moved aside and kept, and a new one started
    /// ([`Cache::moved_aside`]). Any other error fails, with every file
    /// kept.
    pub fn open(dir: &Path) -> Result<Self> {
        std::fs::create_dir_all(dir).at(dir)?;
        let path = dir.join(CACHE_FILE);
        let (conn, moved_aside) = open_keeping(&path, Self::open_file)?;
        Ok(Cache {
            conn: Mutex::new(conn),
            path: Some(path),
            moved_aside,
        })
    }

    /// Where a damaged cache was moved and kept when this one was started;
    /// `None` when the cache opened as it was. The app says so: changes
    /// that weren't sent yet may be in it.
    pub fn moved_aside(&self) -> Option<&Path> {
        self.moved_aside.as_deref()
    }

    /// A cache that lives only as long as the library is open.
    pub fn in_memory() -> Result<Self> {
        let conn = Connection::open_in_memory().map_err(sql)?;
        Self::init(&conn)?;
        Ok(Cache {
            conn: Mutex::new(conn),
            path: None,
            moved_aside: None,
        })
    }

    fn open_file(path: &Path) -> std::result::Result<Connection, OpenFail> {
        let fail = |e| OpenFail::from_sql(path, e);
        let conn = Connection::open(path).map_err(fail)?;
        conn.busy_timeout(BUSY_WAIT).map_err(fail)?;
        // Nothing is written before the version is known, not even a
        // checkpoint when a refused cache is closed: it keeps every byte.
        conn.set_db_config(
            rusqlite::config::DbConfig::SQLITE_DBCONFIG_NO_CKPT_ON_CLOSE,
            true,
        )
        .map_err(fail)?;
        let version: i64 = conn
            .query_row("PRAGMA user_version", [], |r| r.get(0))
            .map_err(fail)?;
        if version > SCHEMA {
            return Err(OpenFail::Refused(Error::NewerVersion {
                path: path.to_path_buf(),
                version: version as u64,
            }));
        }
        if version != 0 && version != SCHEMA {
            return Err(OpenFail::Refused(Error::Format {
                path: path.to_path_buf(),
                message: "made by another version of Inkstead".into(),
            }));
        }
        conn.set_db_config(
            rusqlite::config::DbConfig::SQLITE_DBCONFIG_NO_CKPT_ON_CLOSE,
            false,
        )
        .map_err(fail)?;
        conn.pragma_update(None, "journal_mode", "WAL")
            .map_err(fail)?;
        conn.pragma_update(None, "synchronous", "NORMAL")
            .map_err(fail)?;
        // The base text of a note that gets encrypted must not stay behind
        // in freed pages (SYN-23).
        conn.pragma_update(None, "secure_delete", "ON")
            .map_err(fail)?;
        Self::init_sql(&conn).map_err(fail)?;
        conn.busy_timeout(std::time::Duration::from_secs(5))
            .map_err(fail)?;
        Ok(conn)
    }

    fn init(conn: &Connection) -> Result<()> {
        Self::init_sql(conn).map_err(sql)
    }

    fn init_sql(conn: &Connection) -> rusqlite::Result<()> {
        conn.execute_batch(
            "CREATE TABLE IF NOT EXISTS meta (key TEXT PRIMARY KEY, value BLOB NOT NULL);
             CREATE TABLE IF NOT EXISTS mat_items (
                 item TEXT PRIMARY KEY, path TEXT NOT NULL, kind TEXT NOT NULL,
                 trashed INTEGER NOT NULL DEFAULT 0);
             CREATE INDEX IF NOT EXISTS mat_items_path ON mat_items (path);
             CREATE TABLE IF NOT EXISTS mat_files (
                 path TEXT PRIMARY KEY, size INTEGER NOT NULL, mtime INTEGER NOT NULL,
                 hash BLOB NOT NULL, base BLOB);
             CREATE TABLE IF NOT EXISTS outbox (
                 id INTEGER PRIMARY KEY AUTOINCREMENT, doc TEXT NOT NULL, data BLOB NOT NULL,
                 created INTEGER NOT NULL, msg INTEGER NOT NULL DEFAULT 0);
             CREATE TABLE IF NOT EXISTS import_runs (id TEXT PRIMARY KEY, source TEXT NOT NULL,
                 started INTEGER NOT NULL, ended INTEGER, state TEXT NOT NULL, report TEXT NOT NULL);
             CREATE TABLE IF NOT EXISTS import_files (run TEXT NOT NULL, name_hash TEXT NOT NULL,
                 item TEXT, kind TEXT NOT NULL, version TEXT NOT NULL, doc TEXT,
                 result TEXT, sv TEXT, PRIMARY KEY(run,name_hash));
             CREATE INDEX IF NOT EXISTS import_staged ON import_files(name_hash) WHERE kind='staged';
             CREATE INDEX IF NOT EXISTS import_pending ON import_files(result) WHERE result='moving';
             CREATE TABLE IF NOT EXISTS authors (
                 client INTEGER PRIMARY KEY, device BLOB NOT NULL);",
        )?;
        conn.pragma_update(None, "user_version", SCHEMA)?;
        Ok(())
    }

    /// The cache file, when it is not in memory.
    pub fn path(&self) -> Option<&Path> {
        self.path.as_deref()
    }

    pub(crate) fn conn(&self) -> MutexGuard<'_, Connection> {
        self.conn.lock().unwrap_or_else(|e| e.into_inner())
    }

    // Small values.

    pub fn get(&self, key: &str) -> Option<Vec<u8>> {
        self.conn()
            .query_row("SELECT value FROM meta WHERE key = ?1", [key], |r| r.get(0))
            .optional()
            .ok()
            .flatten()
    }

    pub fn get_str(&self, key: &str) -> Option<String> {
        self.get(key).and_then(|v| String::from_utf8(v).ok())
    }

    pub fn set(&self, key: &str, value: &[u8]) -> Result<()> {
        self.conn()
            .execute(
                "INSERT INTO meta (key, value) VALUES (?1, ?2)
                 ON CONFLICT (key) DO UPDATE SET value = excluded.value",
                params![key, value],
            )
            .map_err(sql)?;
        Ok(())
    }

    pub fn remove(&self, key: &str) -> Result<()> {
        self.conn()
            .execute("DELETE FROM meta WHERE key = ?1", [key])
            .map_err(sql)?;
        Ok(())
    }

    pub fn get_i64(&self, key: &str) -> Option<i64> {
        self.get_str(key).and_then(|s| s.parse().ok())
    }

    pub fn set_i64(&self, key: &str, value: i64) -> Result<()> {
        self.set(key, value.to_string().as_bytes())
    }

    /// Reads and updates a `meta` entry while holding the cache lock, so
    /// concurrent threads never lose each other's updates. Returning `Some`
    /// writes the new bytes; `None` removes the key.
    pub(crate) fn update_meta<R>(
        &self,
        key: &str,
        f: impl FnOnce(Option<&[u8]>) -> Result<(Option<Vec<u8>>, R)>,
    ) -> Result<R> {
        let conn = self.conn();
        let current: Option<Vec<u8>> = conn
            .query_row("SELECT value FROM meta WHERE key = ?1", [key], |r| r.get(0))
            .optional()
            .map_err(sql)?;
        let (next, out) = f(current.as_deref())?;
        match next {
            Some(bytes) => {
                conn.execute(
                    "INSERT INTO meta (key, value) VALUES (?1, ?2)
                     ON CONFLICT (key) DO UPDATE SET value = excluded.value",
                    params![key, bytes],
                )
                .map_err(sql)?;
            }
            None => {
                conn.execute("DELETE FROM meta WHERE key = ?1", [key])
                    .map_err(sql)?;
            }
        }
        Ok(out)
    }

    // Authors: which device made the changes of a Yrs client id.

    /// Records that `device` made the changes of these client ids. The
    /// first device recorded for a client id stays.
    pub fn add_authors(&self, clients: &[u64], device: &[u8]) -> Result<()> {
        if clients.is_empty() {
            return Ok(());
        }
        let mut conn = self.conn();
        let tx = conn.transaction().map_err(sql)?;
        for client in clients {
            tx.execute(
                "INSERT OR IGNORE INTO authors (client, device) VALUES (?1, ?2)",
                params![*client as i64, device],
            )
            .map_err(sql)?;
        }
        tx.commit().map_err(sql)?;
        Ok(())
    }

    /// The device that made the changes of each client id it knows.
    pub fn authors(&self) -> Result<HashMap<u64, Vec<u8>>> {
        let conn = self.conn();
        let mut stmt = conn
            .prepare("SELECT client, device FROM authors")
            .map_err(sql)?;
        let rows = stmt
            .query_map([], |r| {
                Ok((r.get::<_, i64>(0)? as u64, r.get::<_, Vec<u8>>(1)?))
            })
            .map_err(sql)?;
        rows.collect::<std::result::Result<_, _>>().map_err(sql)
    }

    // Materialized files.

    pub fn file(&self, path: &str) -> Option<FileRecord> {
        self.conn()
            .query_row(
                "SELECT size, mtime, hash, base FROM mat_files WHERE path = ?1",
                [path],
                |r| {
                    let hash: Vec<u8> = r.get(2)?;
                    let base: Option<Vec<u8>> = r.get(3)?;
                    Ok((r.get::<_, i64>(0)?, r.get::<_, i64>(1)?, hash, base))
                },
            )
            .optional()
            .ok()
            .flatten()
            .map(|(size, mtime, hash, base)| FileRecord {
                size: size as u64,
                mtime,
                hash: hash.try_into().unwrap_or([0; 32]),
                base: base
                    .and_then(|b| zstd::bulk::decompress(&b, 1 << 30).ok())
                    .and_then(|b| String::from_utf8(b).ok()),
            })
    }

    /// The paths of the files recorded with this size.
    pub fn files_of_size(&self, size: u64) -> Result<Vec<String>> {
        let conn = self.conn();
        let mut stmt = conn
            .prepare("SELECT path FROM mat_files WHERE size = ?1")
            .map_err(sql)?;
        let rows = stmt.query_map([size as i64], |r| r.get(0)).map_err(sql)?;
        rows.collect::<Result<Vec<_>, _>>().map_err(sql)
    }

    pub fn set_file(&self, path: &str, record: &FileRecord) -> Result<()> {
        let base = match &record.base {
            Some(text) => Some(
                zstd::bulk::compress(text.as_bytes(), 3)
                    .map_err(|e| Error::Index(format!("cache: {e}")))?,
            ),
            None => None,
        };
        self.conn()
            .execute(
                "INSERT INTO mat_files (path, size, mtime, hash, base) VALUES (?1, ?2, ?3, ?4, ?5)
                 ON CONFLICT (path) DO UPDATE SET size = excluded.size, mtime = excluded.mtime,
                     hash = excluded.hash, base = excluded.base",
                params![
                    path,
                    record.size as i64,
                    record.mtime,
                    &record.hash[..],
                    base
                ],
            )
            .map_err(sql)?;
        Ok(())
    }

    /// Forgets the files at and below `path`.
    pub fn remove_files_within(&self, path: &str) -> Result<()> {
        self.conn()
            .execute(
                "DELETE FROM mat_files WHERE path = ?1 OR substr(path, 1, length(?1) + 1) = ?1 || '/'",
                [path],
            )
            .map_err(sql)?;
        Ok(())
    }

    /// Renames the records at and below `from` to `to`.
    pub fn move_files(&self, from: &str, to: &str) -> Result<()> {
        if from == to {
            return Ok(());
        }
        let conn = self.conn();
        conn.execute(
            "DELETE FROM mat_files WHERE path = ?1 OR substr(path, 1, length(?1) + 1) = ?1 || '/'",
            [to],
        )
        .map_err(sql)?;
        if crate::vault::is_encrypted_path(from) != crate::vault::is_encrypted_path(to) {
            // A note that was encrypted or decrypted (SYN-23): its record,
            // with the last plain text, doesn't fit the new file.
            conn.execute("DELETE FROM mat_files WHERE path = ?1", [from])
                .map_err(sql)?;
            return Ok(());
        }
        conn.execute(
            "UPDATE mat_files SET path = ?2 || substr(path, length(?1) + 1)
             WHERE path = ?1 OR substr(path, 1, length(?1) + 1) = ?1 || '/'",
            params![from, to],
        )
        .map_err(sql)?;
        Ok(())
    }

    // Items on disk.

    pub fn items(&self) -> Result<Vec<ItemRecord>> {
        let conn = self.conn();
        let mut stmt = conn
            .prepare("SELECT item, path, kind, trashed FROM mat_items")
            .map_err(sql)?;
        let rows = stmt
            .query_map([], |r| {
                Ok(ItemRecord {
                    item: r.get(0)?,
                    path: r.get(1)?,
                    kind: r.get(2)?,
                    trashed: r.get::<_, i64>(3)? != 0,
                })
            })
            .map_err(sql)?;
        rows.collect::<Result<Vec<_>, _>>().map_err(sql)
    }

    pub fn item(&self, item: &str) -> Option<ItemRecord> {
        self.conn()
            .query_row(
                "SELECT item, path, kind, trashed FROM mat_items WHERE item = ?1",
                [item],
                |r| {
                    Ok(ItemRecord {
                        item: r.get(0)?,
                        path: r.get(1)?,
                        kind: r.get(2)?,
                        trashed: r.get::<_, i64>(3)? != 0,
                    })
                },
            )
            .optional()
            .ok()
            .flatten()
    }

    pub fn set_item(&self, record: &ItemRecord) -> Result<()> {
        self.conn()
            .execute(
                "INSERT INTO mat_items (item, path, kind, trashed) VALUES (?1, ?2, ?3, ?4)
                 ON CONFLICT (item) DO UPDATE SET path = excluded.path, kind = excluded.kind,
                     trashed = excluded.trashed",
                params![
                    record.item,
                    record.path,
                    record.kind,
                    i64::from(record.trashed)
                ],
            )
            .map_err(sql)?;
        Ok(())
    }

    pub fn remove_item(&self, item: &str) -> Result<()> {
        self.conn()
            .execute("DELETE FROM mat_items WHERE item = ?1", [item])
            .map_err(sql)?;
        Ok(())
    }

    /// Rebases the live items at and below `from` to `to` (a folder moved).
    pub fn move_items(&self, from: &str, to: &str) -> Result<()> {
        if from == to {
            return Ok(());
        }
        self.conn()
            .execute(
                "UPDATE mat_items SET path = ?2 || substr(path, length(?1) + 1)
                 WHERE trashed = 0 AND (path = ?1 OR substr(path, 1, length(?1) + 1) = ?1 || '/')",
                params![from, to],
            )
            .map_err(sql)?;
        Ok(())
    }

    pub fn clear_items(&self) -> Result<()> {
        let conn = self.conn();
        conn.execute("DELETE FROM mat_items", []).map_err(sql)?;
        conn.execute("DELETE FROM mat_files", []).map_err(sql)?;
        Ok(())
    }

    // The outbox.

    pub fn push_outbox(&self, doc: &str, data: &[u8], created: i64) -> Result<i64> {
        let conn = self.conn();
        conn.execute(
            "INSERT INTO outbox (doc, data, created) VALUES (?1, ?2, ?3)",
            params![doc, data, created],
        )
        .map_err(sql)?;
        Ok(conn.last_insert_rowid())
    }

    /// Writes the log out and empties it, so text replaced since (the base
    /// of a note that was just encrypted, SYN-23) is gone from the files.
    /// Deleted rows are zeroed as they go (`secure_delete`).
    pub fn scrub(&self) -> Result<()> {
        self.conn()
            .query_row("PRAGMA wal_checkpoint(TRUNCATE)", [], |_| Ok(()))
            .map_err(sql)?;
        Ok(())
    }

    /// Drops the entries for `doc` not sent yet.
    pub fn remove_unsent_outbox(&self, doc: &str) -> Result<()> {
        self.conn()
            .execute(
                "DELETE FROM outbox WHERE doc = ?1 AND msg = 0",
                params![doc],
            )
            .map_err(sql)?;
        Ok(())
    }

    /// The oldest entries, at most `limit`.
    pub fn outbox(&self, limit: usize) -> Result<Vec<OutboxEntry>> {
        let conn = self.conn();
        let mut stmt = conn
            .prepare("SELECT id, doc, data, created, msg FROM outbox ORDER BY id LIMIT ?1")
            .map_err(sql)?;
        let rows = stmt
            .query_map([limit as i64], |r| {
                Ok(OutboxEntry {
                    id: r.get(0)?,
                    doc: r.get(1)?,
                    data: r.get(2)?,
                    created: r.get(3)?,
                    msg: r.get::<_, i64>(4)? as u64,
                })
            })
            .map_err(sql)?;
        rows.collect::<Result<Vec<_>, _>>().map_err(sql)
    }

    /// The oldest entries without a `client_msg_id` yet, at most `limit`.
    pub fn unsent_outbox(&self, limit: usize) -> Result<Vec<OutboxEntry>> {
        let conn = self.conn();
        let mut stmt = conn
            .prepare(
                "SELECT id, doc, data, created, msg FROM outbox WHERE msg = 0 ORDER BY id LIMIT ?1",
            )
            .map_err(sql)?;
        let rows = stmt
            .query_map([limit as i64], |r| {
                Ok(OutboxEntry {
                    id: r.get(0)?,
                    doc: r.get(1)?,
                    data: r.get(2)?,
                    created: r.get(3)?,
                    msg: r.get::<_, i64>(4)? as u64,
                })
            })
            .map_err(sql)?;
        rows.collect::<Result<Vec<_>, _>>().map_err(sql)
    }

    pub fn outbox_len(&self) -> u32 {
        self.conn()
            .query_row("SELECT COUNT(*) FROM outbox", [], |r| r.get::<_, i64>(0))
            .unwrap_or(0) as u32
    }

    /// Replaces entries `ids` by one entry per document (merged updates),
    /// keeping their place at the front of the queue.
    pub fn replace_outbox(&self, ids: &[i64], merged: &[(String, Vec<u8>, i64)]) -> Result<()> {
        let mut conn = self.conn();
        let tx = conn.transaction().map_err(sql)?;
        for id in ids {
            tx.execute("DELETE FROM outbox WHERE id = ?1", [id])
                .map_err(sql)?;
        }
        // Reuse the smallest ids so merged entries stay ahead of newer ones.
        let mut free: Vec<i64> = ids.to_vec();
        free.sort();
        for ((doc, data, created), id) in merged.iter().zip(free) {
            tx.execute(
                "INSERT INTO outbox (id, doc, data, created) VALUES (?1, ?2, ?3, ?4)",
                params![id, doc, data, created],
            )
            .map_err(sql)?;
        }
        tx.commit().map_err(sql)?;
        Ok(())
    }

    pub fn remove_outbox(&self, ids: &[i64]) -> Result<()> {
        let mut conn = self.conn();
        let tx = conn.transaction().map_err(sql)?;
        for id in ids {
            tx.execute("DELETE FROM outbox WHERE id = ?1", [id])
                .map_err(sql)?;
        }
        tx.commit().map_err(sql)?;
        Ok(())
    }

    /// Records the `client_msg_id` an entry is sent with.
    pub fn set_outbox_msg(&self, id: i64, msg: u64) -> Result<()> {
        self.conn()
            .execute(
                "UPDATE outbox SET msg = ?1 WHERE id = ?2",
                params![msg as i64, id],
            )
            .map_err(sql)?;
        Ok(())
    }

    /// Removes the entry sent with `client_msg_id` `msg` (acknowledged).
    pub fn remove_outbox_msg(&self, msg: u64) -> Result<()> {
        self.conn()
            .execute("DELETE FROM outbox WHERE msg = ?1", [msg as i64])
            .map_err(sql)?;
        Ok(())
    }

    pub fn clear_outbox(&self) -> Result<()> {
        self.conn().execute("DELETE FROM outbox", []).map_err(sql)?;
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    thread_local! {
        pub(super) static RENAME_FAILS: std::cell::RefCell<Option<PathBuf>> =
            const { std::cell::RefCell::new(None) };
    }

    #[test]
    fn files_items_and_outbox() {
        let dir = tempfile::tempdir().unwrap();
        let cache = Cache::open(dir.path()).unwrap();
        let rec = FileRecord {
            size: 3,
            mtime: 9,
            hash: [7; 32],
            base: Some("abc".into()),
        };
        cache.set_file("A/b.md", &rec).unwrap();
        cache.set_file("A/c/d.md", &rec).unwrap();
        cache.set_file("AB/x.md", &rec).unwrap();
        cache.move_files("A", "Z").unwrap();
        assert_eq!(cache.file("Z/b.md"), Some(rec.clone()));
        assert!(cache.file("Z/c/d.md").is_some());
        assert!(cache.file("AB/x.md").is_some());
        cache.remove_files_within("Z").unwrap();
        assert!(cache.file("Z/b.md").is_none());

        let item = ItemRecord {
            item: "i-1".into(),
            path: "A/b".into(),
            kind: "folder".into(),
            trashed: false,
        };
        cache.set_item(&item).unwrap();
        cache.move_items("A", "C").unwrap();
        assert_eq!(cache.item("i-1").unwrap().path, "C/b");

        let a = cache.push_outbox("md:1", b"one", 1).unwrap();
        let b = cache.push_outbox("md:1", b"two", 2).unwrap();
        let c = cache.push_outbox("md:2", b"three", 3).unwrap();
        cache
            .replace_outbox(&[a, b], &[("md:1".into(), b"merged".to_vec(), 1)])
            .unwrap();
        let out = cache.outbox(10).unwrap();
        assert_eq!(out.len(), 2);
        assert_eq!(out[0].data, b"merged");
        assert_eq!(out[1].id, c);
        cache.set_i64("last_seq", 42).unwrap();
        drop(cache);
        let cache = Cache::open(dir.path()).unwrap();
        assert_eq!(cache.get_i64("last_seq"), Some(42));
        assert_eq!(cache.outbox_len(), 2);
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
            let cache = Cache::open(dir.path()).unwrap();
            cache.push_outbox("md:1", b"unsent", 1).unwrap();
        }
        let path = dir.path().join(CACHE_FILE);
        let wal = dir.path().join(format!("{CACHE_FILE}-wal"));
        let shm = dir.path().join(format!("{CACHE_FILE}-shm"));
        std::fs::write(&wal, b"").unwrap();
        std::fs::write(&shm, b"").unwrap();
        let before = std::fs::read(&path).unwrap();
        if !make_unreadable(&path) {
            return;
        }
        assert!(Cache::open(dir.path()).is_err());
        assert!(unreadable_in(dir.path()).is_empty(), "nothing moved aside");
        std::fs::set_permissions(&path, std::fs::Permissions::from_mode(0o600)).unwrap();
        assert_eq!(std::fs::read(&path).unwrap(), before);
        assert_eq!(std::fs::read(&wal).unwrap(), b"");
        assert_eq!(std::fs::read(&shm).unwrap(), b"");
        let cache = Cache::open(dir.path()).unwrap();
        assert_eq!(cache.outbox_len(), 1);
    }

    #[test]
    fn other_version_is_refused_and_kept() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join(CACHE_FILE);
        {
            let conn = Connection::open(&path).unwrap();
            conn.execute_batch("CREATE TABLE marker (x INTEGER); PRAGMA user_version = 2;")
                .unwrap();
        }
        let before = std::fs::read(&path).unwrap();
        match Cache::open(dir.path()) {
            Err(Error::NewerVersion { version, .. }) => assert_eq!(version, 2),
            Err(e) => panic!("wrong error: {e}"),
            Ok(_) => panic!("a cache of another version was opened"),
        }
        assert_eq!(std::fs::read(&path).unwrap(), before);
        let conn = Connection::open(&path).unwrap();
        let marker: i64 = conn
            .query_row(
                "SELECT COUNT(*) FROM sqlite_master WHERE name = 'marker'",
                [],
                |r| r.get(0),
            )
            .unwrap();
        assert_eq!(marker, 1);
    }

    /// Files moved aside as `….unreadable-<time>` in `dir`.
    fn unreadable_in(dir: &Path) -> Vec<String> {
        let mut v: Vec<String> = std::fs::read_dir(dir)
            .unwrap()
            .flatten()
            .map(|e| e.file_name().to_string_lossy().into_owned())
            .filter(|n| n.contains(".unreadable-"))
            .collect();
        v.sort();
        v
    }

    #[test]
    fn a_damaged_cache_is_moved_aside_and_kept() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join(CACHE_FILE);
        let junk = vec![b'x'; 4096];
        std::fs::write(&path, &junk).unwrap();
        let cache = Cache::open(dir.path()).unwrap();
        let aside = cache.moved_aside().expect("moved aside").to_path_buf();
        assert_eq!(std::fs::read(&aside).unwrap(), junk);
        assert_eq!(unreadable_in(dir.path()).len(), 1);
        // The new cache works.
        cache.push_outbox("md:1", b"after", 1).unwrap();
        assert_eq!(cache.outbox_len(), 1);
    }

    #[test]
    fn a_busy_cache_is_never_moved_aside() {
        let dir = tempfile::tempdir().unwrap();
        {
            let cache = Cache::open(dir.path()).unwrap();
            cache.push_outbox("md:1", b"unsent", 1).unwrap();
        }
        let path = dir.path().join(CACHE_FILE);
        let holder = Connection::open(&path).unwrap();
        holder
            .execute_batch(
                "PRAGMA locking_mode = EXCLUSIVE; BEGIN EXCLUSIVE;
                 INSERT INTO meta (key, value) VALUES ('held', x'00');",
            )
            .unwrap();
        let err = match Cache::open(dir.path()) {
            Err(e) => e,
            Ok(_) => panic!("a busy cache was opened"),
        };
        assert!(err.to_string().contains("try again"), "{err}");
        assert!(unreadable_in(dir.path()).is_empty(), "nothing moved aside");
        drop(holder);
        let cache = Cache::open(dir.path()).unwrap();
        assert!(cache.moved_aside().is_none());
        assert_eq!(cache.outbox_len(), 1);
    }

    #[test]
    fn a_refused_cache_keeps_its_unsaved_log() {
        use rusqlite::config::DbConfig;
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join(CACHE_FILE);
        let wal = dir.path().join(format!("{CACHE_FILE}-wal"));
        {
            // A newer version's cache whose last changes are still only in its log.
            let w = Connection::open(&path).unwrap();
            w.pragma_update(None, "journal_mode", "WAL").unwrap();
            w.set_db_config(DbConfig::SQLITE_DBCONFIG_NO_CKPT_ON_CLOSE, true)
                .unwrap();
            w.execute_batch("CREATE TABLE marker (x INTEGER); PRAGMA user_version = 2;")
                .unwrap();
        }
        let before = std::fs::read(&path).unwrap();
        let before_wal = std::fs::read(&wal).unwrap();
        assert!(!before_wal.is_empty());
        match Cache::open(dir.path()) {
            Err(Error::NewerVersion { version, .. }) => assert_eq!(version, 2),
            Err(e) => panic!("wrong error: {e}"),
            Ok(_) => panic!("a cache of another version was opened"),
        }
        assert_eq!(std::fs::read(&path).unwrap(), before);
        assert_eq!(std::fs::read(&wal).unwrap(), before_wal);
    }

    #[test]
    fn a_move_aside_that_fails_half_way_puts_everything_back() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join(CACHE_FILE);
        let wal = dir.path().join(format!("{CACHE_FILE}-wal"));
        let shm = dir.path().join(format!("{CACHE_FILE}-shm"));
        std::fs::write(&path, vec![b'x'; 4096]).unwrap();
        std::fs::write(&wal, b"CANARY-TEXT only in the log").unwrap();
        std::fs::write(&shm, b"index").unwrap();
        // The cache itself can't be renamed, after its log and index were.
        RENAME_FAILS.with(|f| *f.borrow_mut() = Some(path.clone()));
        let result = Cache::open(dir.path());
        RENAME_FAILS.with(|f| *f.borrow_mut() = None);
        assert!(result.is_err());
        assert_eq!(std::fs::read(&path).unwrap(), vec![b'x'; 4096]);
        assert_eq!(std::fs::read(&wal).unwrap(), b"CANARY-TEXT only in the log");
        // SQLite rebuilds its shared-memory index while it tries the open: it's back under its name, not kept byte for byte.
        assert!(shm.exists());
        assert!(unreadable_in(dir.path()).is_empty(), "nothing left aside");
    }

    #[test]
    fn moving_aside_never_replaces_a_file() {
        let dir = tempfile::tempdir().unwrap();
        let from = dir.path().join("a");
        let to = dir.path().join("b");
        std::fs::write(&from, b"damaged").unwrap();
        std::fs::write(&to, b"CANARY-TEXT kept before").unwrap();
        assert!(move_to_new_name(&from, &to).is_err());
        assert_eq!(std::fs::read(&to).unwrap(), b"CANARY-TEXT kept before");
        assert_eq!(std::fs::read(&from).unwrap(), b"damaged");
        let free = dir.path().join("c");
        move_to_new_name(&from, &free).unwrap();
        assert!(!from.exists());
        assert_eq!(std::fs::read(&free).unwrap(), b"damaged");
    }
}
