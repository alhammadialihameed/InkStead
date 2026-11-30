// SPDX-License-Identifier: GPL-3.0-or-later

//! The private cache of a library (SYN-03): `crdt-cache.sqlite` in the
//! app's data folder, never in the library. It records what the core last
//! wrote to each readable file (to tell its own writes from changes made
//! outside Inkstead, SYN-02), where each manifest item is on disk, the sync
//! outbox (SYN-05) and small values such as the server position.
//!
//! Everything here can be rebuilt: deleting the file loses no notes. A
//! library opened without an app data folder keeps the cache in memory.

use std::collections::HashMap;
use std::path::{Path, PathBuf};
use std::sync::{Mutex, MutexGuard};

use rusqlite::{Connection, OptionalExtension, params};

use crate::error::{Error, IoContext, Result};

/// Version of the cache tables. A file with another version is rebuilt.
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
}

fn sql(e: rusqlite::Error) -> Error {
    Error::Index(format!("cache: {e}"))
}

impl Cache {
    /// Opens `<dir>/crdt-cache.sqlite`, creating or rebuilding it.
    pub fn open(dir: &Path) -> Result<Self> {
        std::fs::create_dir_all(dir).at(dir)?;
        let path = dir.join(CACHE_FILE);
        let conn = match Self::open_file(&path) {
            Ok(c) => c,
            Err(_) => {
                for suffix in ["", "-wal", "-shm"] {
                    let _ = std::fs::remove_file(format!("{}{suffix}", path.display()));
                }
                Self::open_file(&path)?
            }
        };
        Ok(Cache {
            conn: Mutex::new(conn),
            path: Some(path),
        })
    }

    /// A cache that lives only as long as the library is open.
    pub fn in_memory() -> Result<Self> {
        let conn = Connection::open_in_memory().map_err(sql)?;
        Self::init(&conn)?;
        Ok(Cache {
            conn: Mutex::new(conn),
            path: None,
        })
    }

    fn open_file(path: &Path) -> Result<Connection> {
        let conn = Connection::open(path).map_err(sql)?;
        conn.pragma_update(None, "journal_mode", "WAL")
            .map_err(sql)?;
        conn.pragma_update(None, "synchronous", "NORMAL")
            .map_err(sql)?;
        // The base text of a note that gets encrypted must not stay behind
        // in freed pages (SYN-23).
        conn.pragma_update(None, "secure_delete", "ON")
            .map_err(sql)?;
        let version: i64 = conn
            .query_row("PRAGMA user_version", [], |r| r.get(0))
            .map_err(sql)?;
        if version != 0 && version != SCHEMA {
            return Err(Error::Index("cache: other version".into()));
        }
        Self::init(&conn)?;
        Ok(conn)
    }

    fn init(conn: &Connection) -> Result<()> {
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
             CREATE TABLE IF NOT EXISTS authors (
                 client INTEGER PRIMARY KEY, device BLOB NOT NULL);",
        )
        .map_err(sql)?;
        conn.pragma_update(None, "user_version", SCHEMA)
            .map_err(sql)?;
        Ok(())
    }

    /// The cache file, when it is not in memory.
    pub fn path(&self) -> Option<&Path> {
        self.path.as_deref()
    }

    fn conn(&self) -> MutexGuard<'_, Connection> {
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
}
