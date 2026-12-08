// SPDX-License-Identifier: AGPL-3.0-or-later

//! SQLite storage (the self-hosting default). One writer connection, so
//! writes never fight over the lock, and a small pool of readers (WAL).

use std::collections::HashMap;
use std::path::{Path, PathBuf};
use std::str::FromStr as _;
use std::time::Duration;

use inkstead_sync_proto::v1::Envelope;
use sqlx::sqlite::{
    SqliteConnectOptions, SqliteJournalMode, SqlitePool, SqlitePoolOptions, SqliteSynchronous,
};
use sqlx::{Row as _, Sqlite, Transaction};

use super::*;

/// Schema migrations, applied in order. Never edit an applied one; add a new one.
const MIGRATIONS: &[&str] = &[
    r#"
CREATE TABLE persons (
    person_id BLOB PRIMARY KEY,
    created_at INTEGER NOT NULL,
    devlist_next INTEGER NOT NULL
);
CREATE TABLE device_entries (
    person_id BLOB NOT NULL,
    idx INTEGER NOT NULL,
    entry BLOB NOT NULL,
    sig BLOB NOT NULL,
    PRIMARY KEY (person_id, idx)
);
CREATE TABLE devices (
    device_pk BLOB PRIMARY KEY,
    person_id BLOB NOT NULL,
    box_pk BLOB NOT NULL,
    added_idx INTEGER NOT NULL,
    created_at INTEGER NOT NULL,
    last_seen INTEGER NOT NULL,
    revoked_at INTEGER
);
CREATE INDEX devices_person ON devices (person_id);
CREATE TABLE invites (
    token_hash BLOB PRIMARY KEY,
    name TEXT NOT NULL,
    created_at INTEGER NOT NULL,
    expires_at INTEGER NOT NULL,
    used_at INTEGER
);
CREATE TABLE spaces (
    space_id BLOB PRIMARY KEY,
    kind TEXT NOT NULL,
    owner_person BLOB NOT NULL,
    created_at INTEGER NOT NULL,
    head_seq INTEGER NOT NULL DEFAULT 0,
    key_epoch INTEGER NOT NULL DEFAULT 0,
    bytes_used INTEGER NOT NULL DEFAULT 0
);
CREATE TABLE membership (
    space_id BLOB NOT NULL,
    idx INTEGER NOT NULL,
    entry BLOB NOT NULL,
    sig BLOB NOT NULL,
    PRIMARY KEY (space_id, idx)
);
CREATE TABLE members (
    space_id BLOB NOT NULL,
    person_id BLOB NOT NULL,
    role INTEGER NOT NULL,
    since_idx INTEGER NOT NULL,
    PRIMARY KEY (space_id, person_id)
);
CREATE TABLE keyboxes (
    space_id BLOB NOT NULL,
    device_pk BLOB NOT NULL,
    epoch INTEGER NOT NULL,
    sealed BLOB NOT NULL,
    created_at INTEGER NOT NULL,
    PRIMARY KEY (space_id, device_pk, epoch)
);
CREATE TABLE log (
    space_id BLOB NOT NULL,
    seq INTEGER NOT NULL,
    doc_tag BLOB NOT NULL,
    sender BLOB NOT NULL,
    client_msg_id INTEGER NOT NULL,
    epoch INTEGER NOT NULL,
    kind INTEGER NOT NULL,
    nonce BLOB NOT NULL,
    ciphertext BLOB NOT NULL,
    sig BLOB NOT NULL,
    created_at INTEGER NOT NULL,
    PRIMARY KEY (space_id, seq)
) WITHOUT ROWID;
CREATE UNIQUE INDEX log_dedup ON log (space_id, sender, client_msg_id);
CREATE INDEX log_doc ON log (space_id, doc_tag, seq);
CREATE TABLE snapshots (
    space_id BLOB NOT NULL,
    doc_tag BLOB NOT NULL,
    upto_seq INTEGER NOT NULL,
    compacted_upto INTEGER NOT NULL DEFAULT 0,
    sender BLOB NOT NULL,
    client_msg_id INTEGER NOT NULL,
    epoch INTEGER NOT NULL,
    nonce BLOB NOT NULL,
    ciphertext BLOB NOT NULL,
    sig BLOB NOT NULL,
    created_at INTEGER NOT NULL,
    PRIMARY KEY (space_id, doc_tag)
);
CREATE TABLE blobs (
    space_id BLOB NOT NULL,
    blob_id BLOB NOT NULL,
    size INTEGER NOT NULL,
    upload_offset INTEGER NOT NULL,
    complete INTEGER NOT NULL,
    created_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL,
    last_live_at INTEGER NOT NULL,
    PRIMARY KEY (space_id, blob_id)
);
CREATE TABLE recovery (
    recovery_id BLOB PRIMARY KEY,
    person_id BLOB NOT NULL,
    bundle BLOB NOT NULL,
    updated_at INTEGER NOT NULL
);
"#,
    r#"
CREATE TABLE space_invites (
    invite_id BLOB PRIMARY KEY,
    space_id BLOB NOT NULL,
    role INTEGER NOT NULL,
    created_by BLOB NOT NULL,
    created_at INTEGER NOT NULL,
    expires_at INTEGER NOT NULL,
    max_uses INTEGER NOT NULL,
    uses INTEGER NOT NULL DEFAULT 0,
    confirm INTEGER NOT NULL,
    revoked_at INTEGER
);
CREATE INDEX space_invites_space ON space_invites (space_id);
CREATE TABLE join_requests (
    request_id BLOB PRIMARY KEY,
    invite_id BLOB NOT NULL,
    space_id BLOB NOT NULL,
    person_id BLOB NOT NULL,
    sealed BLOB NOT NULL,
    created_at INTEGER NOT NULL,
    answered_at INTEGER,
    accepted INTEGER,
    answer BLOB
);
CREATE INDEX join_requests_space ON join_requests (space_id);
"#,
];

macro_rules! invite_columns {
    () => {
        "invite_id, space_id, role, created_by, expires_at, max_uses, uses, confirm"
    };
}

fn invite_row(row: &sqlx::sqlite::SqliteRow) -> SpaceInvite {
    SpaceInvite {
        invite_id: row.get(0),
        space_id: row.get(1),
        role: row.get(2),
        created_by: row.get(3),
        expires_at: row.get(4),
        max_uses: row.get::<i64, _>(5) as u32,
        uses: row.get::<i64, _>(6) as u32,
        confirm: row.get(7),
    }
}

macro_rules! request_columns {
    () => {
        "request_id, invite_id, space_id, person_id, sealed, created_at, accepted, answer"
    };
}

fn request_row(row: &sqlx::sqlite::SqliteRow) -> JoinRequestRow {
    JoinRequestRow {
        request_id: row.get(0),
        invite_id: row.get(1),
        space_id: row.get(2),
        person_id: row.get(3),
        sealed: row.get(4),
        created_at: row.get(5),
        accepted: row.get(6),
        answer: row.get(7),
    }
}

pub struct SqliteStore {
    writer: SqlitePool,
    reader: SqlitePool,
}

fn options(path: &Path) -> Result<SqliteConnectOptions, sqlx::Error> {
    Ok(SqliteConnectOptions::from_str("sqlite://")?
        .filename(path)
        .create_if_missing(true)
        .journal_mode(SqliteJournalMode::Wal)
        // Acks promise durability, so commit with a full sync (group commit
        // keeps the number of syncs low).
        .synchronous(SqliteSynchronous::Full)
        .busy_timeout(Duration::from_secs(10))
        .foreign_keys(false))
}

impl SqliteStore {
    /// Opens (and creates or migrates) the database at `path`. Before
    /// migrating an existing database, a copy goes to `backup_dir`.
    pub async fn open(path: &Path, backup_dir: &Path) -> StoreResult<SqliteStore> {
        if let Some(parent) = path.parent()
            && !parent.as_os_str().is_empty()
        {
            std::fs::create_dir_all(parent)
                .map_err(|e| StoreError::Db(format!("{}: {e}", parent.display())))?;
        }
        let writer = SqlitePoolOptions::new()
            .max_connections(1)
            .min_connections(1)
            .connect_with(options(path)?)
            .await?;
        let reader = SqlitePoolOptions::new()
            .max_connections(4)
            .connect_with(options(path)?)
            .await?;
        let store = SqliteStore { writer, reader };
        store.migrate(backup_dir).await?;
        Ok(store)
    }

    async fn migrate(&self, backup_dir: &Path) -> StoreResult<()> {
        sqlx::query("CREATE TABLE IF NOT EXISTS meta (key TEXT PRIMARY KEY, value TEXT NOT NULL)")
            .execute(&self.writer)
            .await?;
        let version: i64 = sqlx::query("SELECT value FROM meta WHERE key = 'schema_version'")
            .fetch_optional(&self.reader)
            .await?
            .map(|row| row.get::<String, _>(0).parse().unwrap_or(0))
            .unwrap_or(0);
        let target = MIGRATIONS.len() as i64;
        if version > target {
            return Err(StoreError::Db(format!(
                "database schema {version} is newer than this server ({target}); update the server"
            )));
        }
        if version == target {
            return Ok(());
        }
        if version > 0 {
            std::fs::create_dir_all(backup_dir).map_err(|e| StoreError::Db(e.to_string()))?;
            let file = backup_dir.join(format!(
                "inkstead-schema{version}-{}.db",
                crate::util::now_ms()
            ));
            tracing::info!(
                "backing up the database to {} before migrating",
                file.display()
            );
            self.backup_to_path(&file).await?;
        }
        for (i, sql) in MIGRATIONS.iter().enumerate().skip(version as usize) {
            let mut tx = self.writer.begin().await?;
            sqlx::raw_sql(*sql).execute(&mut *tx).await?;
            sqlx::query("INSERT OR REPLACE INTO meta (key, value) VALUES ('schema_version', ?)")
                .bind((i + 1).to_string())
                .execute(&mut *tx)
                .await?;
            tx.commit().await?;
            tracing::info!("database migrated to schema {}", i + 1);
        }
        Ok(())
    }

    async fn backup_to_path(&self, file: &Path) -> StoreResult<()> {
        let path: PathBuf = file.to_path_buf();
        if path.exists() {
            return Err(StoreError::Conflict(format!("{} exists", path.display())));
        }
        sqlx::query("VACUUM INTO ?")
            .bind(path.to_string_lossy().to_string())
            .execute(&self.reader)
            .await?;
        Ok(())
    }
}

fn env_from_row(row: &sqlx::sqlite::SqliteRow, space_id: &[u8], seq: u64) -> Envelope {
    Envelope {
        seq,
        space_id: space_id.to_vec(),
        doc_tag: row.get("doc_tag"),
        sender_device: row.get("sender"),
        client_msg_id: row.get::<i64, _>("client_msg_id") as u64,
        key_epoch: row.get::<i64, _>("epoch") as u32,
        kind: row.get::<i64, _>("kind") as i32,
        nonce: row.get("nonce"),
        ciphertext: row.get("ciphertext"),
        signature: row.get("sig"),
    }
}

fn device_from_row(row: &sqlx::sqlite::SqliteRow) -> DeviceRow {
    DeviceRow {
        device_pk: row.get("device_pk"),
        person_id: row.get("person_id"),
        box_pk: row.get("box_pk"),
        added_idx: row.get::<i64, _>("added_idx") as u64,
        last_seen: row.get("last_seen"),
        revoked_at: row.get("revoked_at"),
    }
}

async fn role_in(
    tx: &mut Transaction<'_, Sqlite>,
    space_id: &[u8],
    person_id: &[u8],
) -> StoreResult<Option<i32>> {
    Ok(
        sqlx::query("SELECT role FROM members WHERE space_id = ? AND person_id = ?")
            .bind(space_id)
            .bind(person_id)
            .fetch_optional(&mut **tx)
            .await?
            .map(|row| row.get::<i64, _>(0) as i32),
    )
}

impl SqliteStore {
    async fn create_person_impl(&self, p: NewPerson, now: i64) -> StoreResult<Created> {
        let mut tx = self.writer.begin().await?;
        let existing =
            sqlx::query("SELECT entry FROM device_entries WHERE person_id = ? AND idx = 0")
                .bind(&p.person_id)
                .fetch_optional(&mut *tx)
                .await?;
        if let Some(row) = existing {
            let entry: Vec<u8> = row.get(0);
            return if entry == p.entry0.entry {
                Ok(Created::Existing)
            } else {
                Err(StoreError::Conflict("person already registered".into()))
            };
        }
        let device = sqlx::query("SELECT 1 FROM devices WHERE device_pk = ?")
            .bind(&p.device_pk)
            .fetch_optional(&mut *tx)
            .await?;
        if device.is_some() {
            return Err(StoreError::Conflict("device already registered".into()));
        }
        if p.max_persons > 0 {
            let count: i64 = sqlx::query("SELECT COUNT(*) FROM persons")
                .fetch_one(&mut *tx)
                .await?
                .get(0);
            if count as u64 >= p.max_persons {
                return Err(StoreError::Full(
                    "this server accepts no more persons".into(),
                ));
            }
        }
        let space_invite_ok = match &p.space_invite {
            Some(id) => sqlx::query(
                "SELECT 1 FROM space_invites WHERE invite_id = ? AND revoked_at IS NULL AND expires_at > ? AND uses < max_uses",
            )
            .bind(id)
            .bind(now)
            .fetch_optional(&mut *tx)
            .await?
            .is_some(),
            None => false,
        };
        if p.require_invite && !space_invite_ok {
            let Some(hash) = &p.invite_hash else {
                return Err(StoreError::Forbidden("an invite is required".into()));
            };
            let done = sqlx::query(
                "UPDATE invites SET used_at = ? WHERE token_hash = ? AND used_at IS NULL AND expires_at > ?",
            )
            .bind(now)
            .bind(hash)
            .bind(now)
            .execute(&mut *tx)
            .await?;
            if done.rows_affected() != 1 {
                return Err(StoreError::Forbidden(
                    "the invite is unknown, expired or used".into(),
                ));
            }
        }
        sqlx::query("INSERT INTO persons (person_id, created_at, devlist_next) VALUES (?, ?, 1)")
            .bind(&p.person_id)
            .bind(now)
            .execute(&mut *tx)
            .await?;
        sqlx::query("INSERT INTO device_entries (person_id, idx, entry, sig) VALUES (?, 0, ?, ?)")
            .bind(&p.person_id)
            .bind(&p.entry0.entry)
            .bind(&p.entry0.sig)
            .execute(&mut *tx)
            .await?;
        sqlx::query(
            "INSERT INTO devices (device_pk, person_id, box_pk, added_idx, created_at, last_seen)
             VALUES (?, ?, ?, 0, ?, ?)",
        )
        .bind(&p.device_pk)
        .bind(&p.person_id)
        .bind(&p.box_pk)
        .bind(now)
        .bind(now)
        .execute(&mut *tx)
        .await?;
        tx.commit().await?;
        Ok(Created::New)
    }

    async fn append_device_entries_impl(
        &self,
        person_id: &[u8],
        entries: Vec<DeviceEntryWrite>,
        now: i64,
    ) -> StoreResult<Vec<Vec<u8>>> {
        let mut tx = self.writer.begin().await?;
        let Some(row) = sqlx::query("SELECT devlist_next FROM persons WHERE person_id = ?")
            .bind(person_id)
            .fetch_optional(&mut *tx)
            .await?
        else {
            return Err(StoreError::NotFound);
        };
        let mut next = row.get::<i64, _>(0) as u64;
        let mut revoked = Vec::new();
        for e in entries {
            if e.idx != next {
                return Err(StoreError::Conflict(format!(
                    "expected entry {next}, got {}",
                    e.idx
                )));
            }
            sqlx::query(
                "INSERT INTO device_entries (person_id, idx, entry, sig) VALUES (?, ?, ?, ?)",
            )
            .bind(person_id)
            .bind(e.idx as i64)
            .bind(&e.record.entry)
            .bind(&e.record.sig)
            .execute(&mut *tx)
            .await?;
            let current =
                sqlx::query("SELECT person_id, revoked_at FROM devices WHERE device_pk = ?")
                    .bind(&e.device_pk)
                    .fetch_optional(&mut *tx)
                    .await?;
            if e.add {
                if current.is_some() {
                    return Err(StoreError::Conflict("device already registered".into()));
                }
                sqlx::query(
                    "INSERT INTO devices (device_pk, person_id, box_pk, added_idx, created_at, last_seen)
                     VALUES (?, ?, ?, ?, ?, 0)",
                )
                .bind(&e.device_pk)
                .bind(person_id)
                .bind(&e.box_pk)
                .bind(e.idx as i64)
                .bind(now)
                .execute(&mut *tx)
                .await?;
            } else {
                match current {
                    Some(row)
                        if row.get::<Vec<u8>, _>(0) == person_id
                            && row.get::<Option<i64>, _>(1).is_none() => {}
                    _ => return Err(StoreError::Conflict("no such active device".into())),
                }
                sqlx::query("UPDATE devices SET revoked_at = ? WHERE device_pk = ?")
                    .bind(now)
                    .bind(&e.device_pk)
                    .execute(&mut *tx)
                    .await?;
                revoked.push(e.device_pk.clone());
            }
            next += 1;
        }
        let active: i64 =
            sqlx::query("SELECT COUNT(*) FROM devices WHERE person_id = ? AND revoked_at IS NULL")
                .bind(person_id)
                .fetch_one(&mut *tx)
                .await?
                .get(0);
        if active == 0 {
            return Err(StoreError::Conflict(
                "the last active device can't be removed".into(),
            ));
        }
        sqlx::query("UPDATE persons SET devlist_next = ? WHERE person_id = ?")
            .bind(next as i64)
            .bind(person_id)
            .execute(&mut *tx)
            .await?;
        tx.commit().await?;
        Ok(revoked)
    }

    async fn create_space_impl(
        &self,
        space_id: Vec<u8>,
        kind: String,
        owner: Vec<u8>,
        entry0: SignedRecord,
        now: i64,
    ) -> StoreResult<Created> {
        let mut tx = self.writer.begin().await?;
        let existing = sqlx::query(
            "SELECT s.owner_person, m.entry FROM spaces s JOIN membership m
             ON m.space_id = s.space_id AND m.idx = 0 WHERE s.space_id = ?",
        )
        .bind(&space_id)
        .fetch_optional(&mut *tx)
        .await?;
        if let Some(row) = existing {
            let same =
                row.get::<Vec<u8>, _>(0) == owner && row.get::<Vec<u8>, _>(1) == entry0.entry;
            return if same {
                Ok(Created::Existing)
            } else {
                Err(StoreError::Conflict("space id in use".into()))
            };
        }
        sqlx::query(
            "INSERT INTO spaces (space_id, kind, owner_person, created_at) VALUES (?, ?, ?, ?)",
        )
        .bind(&space_id)
        .bind(&kind)
        .bind(&owner)
        .bind(now)
        .execute(&mut *tx)
        .await?;
        sqlx::query("INSERT INTO membership (space_id, idx, entry, sig) VALUES (?, 0, ?, ?)")
            .bind(&space_id)
            .bind(&entry0.entry)
            .bind(&entry0.sig)
            .execute(&mut *tx)
            .await?;
        sqlx::query(
            "INSERT INTO members (space_id, person_id, role, since_idx) VALUES (?, ?, 1, 0)",
        )
        .bind(&space_id)
        .bind(&owner)
        .execute(&mut *tx)
        .await?;
        tx.commit().await?;
        Ok(Created::New)
    }

    async fn delete_space_impl(&self, space_id: &[u8]) -> StoreResult<()> {
        let mut tx = self.writer.begin().await?;
        for stmt in [
            "DELETE FROM log WHERE space_id = ?",
            "DELETE FROM snapshots WHERE space_id = ?",
            "DELETE FROM keyboxes WHERE space_id = ?",
            "DELETE FROM membership WHERE space_id = ?",
            "DELETE FROM members WHERE space_id = ?",
            "DELETE FROM blobs WHERE space_id = ?",
            "DELETE FROM space_invites WHERE space_id = ?",
            "DELETE FROM join_requests WHERE space_id = ?",
            "DELETE FROM spaces WHERE space_id = ?",
        ] {
            sqlx::query(stmt).bind(space_id).execute(&mut *tx).await?;
        }
        tx.commit().await?;
        Ok(())
    }

    async fn append_membership_impl(&self, space_id: &[u8], w: MemberWrite) -> StoreResult<()> {
        let mut tx = self.writer.begin().await?;
        let next: i64 =
            sqlx::query("SELECT COALESCE(MAX(idx), -1) + 1 FROM membership WHERE space_id = ?")
                .bind(space_id)
                .fetch_one(&mut *tx)
                .await?
                .get(0);
        if next == 0 {
            return Err(StoreError::NotFound);
        }
        if w.idx != next as u64 {
            return Err(StoreError::Conflict(
                "membership changed in the meantime".into(),
            ));
        }
        sqlx::query("INSERT INTO membership (space_id, idx, entry, sig) VALUES (?, ?, ?, ?)")
            .bind(space_id)
            .bind(w.idx as i64)
            .bind(&w.record.entry)
            .bind(&w.record.sig)
            .execute(&mut *tx)
            .await?;
        match w.action {
            1 | 3 => {
                sqlx::query("INSERT OR REPLACE INTO members (space_id, person_id, role, since_idx) VALUES (?, ?, ?, ?)")
                    .bind(space_id)
                    .bind(&w.person_id)
                    .bind(w.role as i64)
                    .bind(w.idx as i64)
                    .execute(&mut *tx)
                    .await?;
            }
            _ => {
                sqlx::query("DELETE FROM members WHERE space_id = ? AND person_id = ?")
                    .bind(space_id)
                    .bind(&w.person_id)
                    .execute(&mut *tx)
                    .await?;
            }
        }
        tx.commit().await?;
        Ok(())
    }

    async fn put_keyboxes_impl(
        &self,
        space_id: &[u8],
        epoch: u32,
        boxes: Vec<(Vec<u8>, Vec<u8>)>,
        now: i64,
    ) -> StoreResult<u32> {
        let mut tx = self.writer.begin().await?;
        let Some(row) = sqlx::query("SELECT key_epoch FROM spaces WHERE space_id = ?")
            .bind(space_id)
            .fetch_optional(&mut *tx)
            .await?
        else {
            return Err(StoreError::NotFound);
        };
        let current = row.get::<i64, _>(0) as u32;
        for (device, sealed) in &boxes {
            sqlx::query(
                "INSERT OR REPLACE INTO keyboxes (space_id, device_pk, epoch, sealed, created_at) VALUES (?, ?, ?, ?, ?)",
            )
            .bind(space_id)
            .bind(device)
            .bind(epoch as i64)
            .bind(sealed)
            .bind(now)
            .execute(&mut *tx)
            .await?;
        }
        let new_epoch = current.max(epoch);
        if new_epoch != current {
            sqlx::query("UPDATE spaces SET key_epoch = ? WHERE space_id = ?")
                .bind(new_epoch as i64)
                .bind(space_id)
                .execute(&mut *tx)
                .await?;
        }
        tx.commit().await?;
        Ok(new_epoch)
    }

    async fn append_batch_impl(
        &self,
        messages: Vec<NewMessage>,
        max_space_bytes: u64,
    ) -> StoreResult<Vec<Result<Appended, AppendError>>> {
        struct SpaceState {
            head: u64,
            epoch: u32,
            bytes: u64,
            dirty: bool,
        }
        let mut tx = self.writer.begin().await?;
        let mut spaces: HashMap<Vec<u8>, Option<SpaceState>> = HashMap::new();
        let mut roles: HashMap<(Vec<u8>, Vec<u8>), Option<i32>> = HashMap::new();
        let mut results = Vec::with_capacity(messages.len());
        // Quota for messages: 110 percent of the space limit (SYN-16).
        let message_limit = max_space_bytes.saturating_add(max_space_bytes / 10);
        for msg in messages {
            let env = &msg.env;
            if !spaces.contains_key(&env.space_id) {
                let state = sqlx::query(
                    "SELECT head_seq, key_epoch, bytes_used FROM spaces WHERE space_id = ?",
                )
                .bind(&env.space_id)
                .fetch_optional(&mut *tx)
                .await?
                .map(|row| SpaceState {
                    head: row.get::<i64, _>(0) as u64,
                    epoch: row.get::<i64, _>(1) as u32,
                    bytes: row.get::<i64, _>(2) as u64,
                    dirty: false,
                });
                spaces.insert(env.space_id.clone(), state);
            }
            let role_key = (env.space_id.clone(), msg.person_id.clone());
            if !roles.contains_key(&role_key) {
                let role = role_in(&mut tx, &env.space_id, &msg.person_id).await?;
                roles.insert(role_key.clone(), role);
            }
            let Some(Some(space)) = spaces.get_mut(&env.space_id) else {
                results.push(Err(AppendError::NotFound));
                continue;
            };
            if !roles[&role_key].is_some_and(role_can_write) {
                results.push(Err(AppendError::Forbidden));
                continue;
            }
            let dup = sqlx::query(
                "SELECT seq FROM log WHERE space_id = ? AND sender = ? AND client_msg_id = ?",
            )
            .bind(&env.space_id)
            .bind(&env.sender_device)
            .bind(env.client_msg_id as i64)
            .fetch_optional(&mut *tx)
            .await?;
            if let Some(row) = dup {
                results.push(Ok(Appended {
                    seq: row.get::<i64, _>(0) as u64,
                    duplicate: true,
                    bytes_used: space.bytes,
                }));
                continue;
            }
            if space.epoch != 0 && env.key_epoch != space.epoch {
                results.push(Err(AppendError::StaleEpoch));
                continue;
            }
            let size = env.ciphertext.len() as u64;
            if max_space_bytes > 0 && space.bytes + size > message_limit {
                results.push(Err(AppendError::Quota));
                continue;
            }
            let seq = space.head + 1;
            sqlx::query(
                "INSERT INTO log (space_id, seq, doc_tag, sender, client_msg_id, epoch, kind, nonce, ciphertext, sig, created_at)
                 VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
            )
            .bind(&env.space_id)
            .bind(seq as i64)
            .bind(&env.doc_tag)
            .bind(&env.sender_device)
            .bind(env.client_msg_id as i64)
            .bind(env.key_epoch as i64)
            .bind(env.kind as i64)
            .bind(&env.nonce)
            .bind(&env.ciphertext)
            .bind(&env.signature)
            .bind(msg.created_at)
            .execute(&mut *tx)
            .await?;
            space.head = seq;
            space.bytes += size;
            space.dirty = true;
            results.push(Ok(Appended {
                seq,
                duplicate: false,
                bytes_used: space.bytes,
            }));
        }
        for (space_id, state) in &spaces {
            if let Some(state) = state
                && state.dirty
            {
                sqlx::query("UPDATE spaces SET head_seq = ?, bytes_used = ? WHERE space_id = ?")
                    .bind(state.head as i64)
                    .bind(state.bytes as i64)
                    .bind(space_id)
                    .execute(&mut *tx)
                    .await?;
            }
        }
        tx.commit().await?;
        Ok(results)
    }

    async fn read_log_impl(
        &self,
        space_id: &[u8],
        after_seq: u64,
        max_bytes: usize,
    ) -> StoreResult<LogPage> {
        let head: i64 = match sqlx::query("SELECT head_seq FROM spaces WHERE space_id = ?")
            .bind(space_id)
            .fetch_optional(&self.reader)
            .await?
        {
            Some(row) => row.get(0),
            None => return Err(StoreError::NotFound),
        };
        const PAGE: i64 = 512;
        let rows = sqlx::query(
            "SELECT seq, doc_tag, sender, client_msg_id, epoch, kind, nonce, ciphertext, sig
             FROM log WHERE space_id = ? AND seq > ? ORDER BY seq LIMIT ?",
        )
        .bind(space_id)
        .bind(after_seq as i64)
        .bind(PAGE)
        .fetch_all(&self.reader)
        .await?;
        let full_page = rows.len() as i64 == PAGE;
        let total = rows.len();
        let mut entries = Vec::new();
        let mut bytes = 0usize;
        for row in rows {
            let env = env_from_row(&row, space_id, row.get::<i64, _>("seq") as u64);
            bytes += env.ciphertext.len() + 160;
            entries.push(env);
            if bytes >= max_bytes {
                break;
            }
        }
        let more = full_page || entries.len() < total;
        Ok(LogPage {
            entries,
            more,
            head_seq: head as u64,
        })
    }

    async fn put_snapshot_impl(
        &self,
        person_id: &[u8],
        upto_seq: u64,
        env: Envelope,
        now: i64,
    ) -> Result<(), SnapshotError> {
        let db = |_e: sqlx::Error| SnapshotError::Unavailable;
        let mut tx = self.writer.begin().await.map_err(db)?;
        let Some(space) = sqlx::query("SELECT head_seq, bytes_used FROM spaces WHERE space_id = ?")
            .bind(&env.space_id)
            .fetch_optional(&mut *tx)
            .await
            .map_err(db)?
        else {
            return Err(SnapshotError::NotFound);
        };
        let role = role_in(&mut tx, &env.space_id, person_id)
            .await
            .map_err(|_| SnapshotError::Unavailable)?;
        if !role.is_some_and(role_can_write) {
            return Err(SnapshotError::Forbidden);
        }
        let head = space.get::<i64, _>(0) as u64;
        let mut bytes = space.get::<i64, _>(1);
        if upto_seq == 0 || upto_seq > head {
            return Err(SnapshotError::Stale);
        }
        let old = sqlx::query(
            "SELECT upto_seq, compacted_upto, length(ciphertext) FROM snapshots WHERE space_id = ? AND doc_tag = ?",
        )
        .bind(&env.space_id)
        .bind(&env.doc_tag)
        .fetch_optional(&mut *tx)
        .await
        .map_err(db)?;
        let mut compacted_upto = 0i64;
        if let Some(old) = old {
            if old.get::<i64, _>(0) as u64 >= upto_seq {
                return Err(SnapshotError::Stale);
            }
            compacted_upto = old.get(1);
            bytes -= old.get::<i64, _>(2);
        }
        bytes += env.ciphertext.len() as i64;
        sqlx::query(
            "INSERT OR REPLACE INTO snapshots (space_id, doc_tag, upto_seq, compacted_upto, sender, client_msg_id,
             epoch, nonce, ciphertext, sig, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
        )
        .bind(&env.space_id)
        .bind(&env.doc_tag)
        .bind(upto_seq as i64)
        .bind(compacted_upto)
        .bind(&env.sender_device)
        .bind(env.client_msg_id as i64)
        .bind(env.key_epoch as i64)
        .bind(&env.nonce)
        .bind(&env.ciphertext)
        .bind(&env.signature)
        .bind(now)
        .execute(&mut *tx)
        .await
        .map_err(db)?;
        sqlx::query("UPDATE spaces SET bytes_used = ? WHERE space_id = ?")
            .bind(bytes.max(0))
            .bind(&env.space_id)
            .execute(&mut *tx)
            .await
            .map_err(db)?;
        tx.commit().await.map_err(db)?;
        Ok(())
    }

    async fn compact_impl(&self, older_than: i64) -> StoreResult<u64> {
        let snaps = sqlx::query("SELECT space_id, doc_tag, upto_seq, compacted_upto FROM snapshots WHERE upto_seq > compacted_upto")
            .fetch_all(&self.reader)
            .await?;
        let mut deleted = 0u64;
        for snap in snaps {
            let space_id: Vec<u8> = snap.get(0);
            let doc_tag: Vec<u8> = snap.get(1);
            let upto: i64 = snap.get(2);
            let mut tx = self.writer.begin().await?;
            let stats = sqlx::query(
                "SELECT COUNT(*), MAX(seq), COALESCE(SUM(length(ciphertext)), 0) FROM log
                 WHERE space_id = ? AND doc_tag = ? AND seq <= ? AND created_at < ?",
            )
            .bind(&space_id)
            .bind(&doc_tag)
            .bind(upto)
            .bind(older_than)
            .fetch_one(&mut *tx)
            .await?;
            let count: i64 = stats.get(0);
            if count == 0 {
                continue;
            }
            let max_seq: i64 = stats.get(1);
            let bytes: i64 = stats.get(2);
            sqlx::query("DELETE FROM log WHERE space_id = ? AND doc_tag = ? AND seq <= ? AND created_at < ?")
                .bind(&space_id)
                .bind(&doc_tag)
                .bind(upto)
                .bind(older_than)
                .execute(&mut *tx)
                .await?;
            sqlx::query(
                "UPDATE snapshots SET compacted_upto = MAX(compacted_upto, ?) WHERE space_id = ? AND doc_tag = ?",
            )
            .bind(max_seq)
            .bind(&space_id)
            .bind(&doc_tag)
            .execute(&mut *tx)
            .await?;
            sqlx::query("UPDATE spaces SET bytes_used = MAX(bytes_used - ?, 0) WHERE space_id = ?")
                .bind(bytes)
                .bind(&space_id)
                .execute(&mut *tx)
                .await?;
            tx.commit().await?;
            deleted += count as u64;
        }
        Ok(deleted)
    }

    async fn blob_progress_impl(
        &self,
        space_id: &[u8],
        blob_id: &[u8],
        offset: u64,
        complete: bool,
        now: i64,
    ) -> StoreResult<()> {
        let mut tx = self.writer.begin().await?;
        let Some(row) =
            sqlx::query("SELECT size, complete FROM blobs WHERE space_id = ? AND blob_id = ?")
                .bind(space_id)
                .bind(blob_id)
                .fetch_optional(&mut *tx)
                .await?
        else {
            return Err(StoreError::NotFound);
        };
        let size: i64 = row.get(0);
        let was_complete = row.get::<i64, _>(1) != 0;
        sqlx::query(
            "UPDATE blobs SET upload_offset = ?, complete = ?, updated_at = ?, last_live_at = ?
             WHERE space_id = ? AND blob_id = ?",
        )
        .bind(offset as i64)
        .bind(complete as i64)
        .bind(now)
        .bind(now)
        .bind(space_id)
        .bind(blob_id)
        .execute(&mut *tx)
        .await?;
        if complete && !was_complete {
            sqlx::query("UPDATE spaces SET bytes_used = bytes_used + ? WHERE space_id = ?")
                .bind(size)
                .bind(space_id)
                .execute(&mut *tx)
                .await?;
        }
        tx.commit().await?;
        Ok(())
    }

    async fn blob_delete_impl(&self, space_id: &[u8], blob_id: &[u8]) -> StoreResult<()> {
        let mut tx = self.writer.begin().await?;
        let row =
            sqlx::query("SELECT size, complete FROM blobs WHERE space_id = ? AND blob_id = ?")
                .bind(space_id)
                .bind(blob_id)
                .fetch_optional(&mut *tx)
                .await?;
        if let Some(row) = row {
            if row.get::<i64, _>(1) != 0 {
                sqlx::query(
                    "UPDATE spaces SET bytes_used = MAX(bytes_used - ?, 0) WHERE space_id = ?",
                )
                .bind(row.get::<i64, _>(0))
                .bind(space_id)
                .execute(&mut *tx)
                .await?;
            }
            sqlx::query("DELETE FROM blobs WHERE space_id = ? AND blob_id = ?")
                .bind(space_id)
                .bind(blob_id)
                .execute(&mut *tx)
                .await?;
        }
        tx.commit().await?;
        Ok(())
    }

    async fn recovery_put_impl(
        &self,
        recovery_id: &[u8],
        person_id: &[u8],
        bundle: Vec<u8>,
        now: i64,
    ) -> StoreResult<()> {
        let mut tx = self.writer.begin().await?;
        let owner = sqlx::query("SELECT person_id FROM recovery WHERE recovery_id = ?")
            .bind(recovery_id)
            .fetch_optional(&mut *tx)
            .await?;
        if let Some(owner) = owner
            && owner.get::<Vec<u8>, _>(0) != person_id
        {
            return Err(StoreError::Forbidden(
                "recovery id belongs to another person".into(),
            ));
        }
        sqlx::query("INSERT OR REPLACE INTO recovery (recovery_id, person_id, bundle, updated_at) VALUES (?, ?, ?, ?)")
            .bind(recovery_id)
            .bind(person_id)
            .bind(bundle)
            .bind(now)
            .execute(&mut *tx)
            .await?;
        tx.commit().await?;
        Ok(())
    }
}

impl Store for SqliteStore {
    fn healthy(&self) -> BoxFut<'_, bool> {
        Box::pin(async move { sqlx::query("SELECT 1").execute(&self.reader).await.is_ok() })
    }

    fn backup_to<'a>(&'a self, file: &'a Path) -> BoxFut<'a, StoreResult<()>> {
        Box::pin(self.backup_to_path(file))
    }

    fn usage(&self) -> BoxFut<'_, StoreResult<Usage>> {
        Box::pin(async move {
            let row = sqlx::query(
                "SELECT (SELECT COUNT(*) FROM persons), (SELECT COUNT(*) FROM devices WHERE revoked_at IS NULL),
                        (SELECT COUNT(*) FROM spaces), (SELECT COUNT(*) FROM log),
                        (SELECT COALESCE(SUM(length(ciphertext)), 0) FROM log),
                        (SELECT COUNT(*) FROM blobs WHERE complete = 1),
                        (SELECT COALESCE(SUM(size), 0) FROM blobs WHERE complete = 1)",
            )
            .fetch_one(&self.reader)
            .await?;
            let n = |i: usize| row.get::<i64, _>(i) as u64;
            Ok(Usage {
                persons: n(0),
                devices: n(1),
                spaces: n(2),
                log_messages: n(3),
                log_bytes: n(4),
                blobs: n(5),
                blob_bytes: n(6),
            })
        })
    }

    fn create_person(&self, person: NewPerson, now: i64) -> BoxFut<'_, StoreResult<Created>> {
        Box::pin(self.create_person_impl(person, now))
    }

    fn person_exists<'a>(&'a self, person_id: &'a [u8]) -> BoxFut<'a, StoreResult<bool>> {
        Box::pin(async move {
            Ok(sqlx::query("SELECT 1 FROM persons WHERE person_id = ?")
                .bind(person_id)
                .fetch_optional(&self.reader)
                .await?
                .is_some())
        })
    }

    fn device<'a>(&'a self, device_pk: &'a [u8]) -> BoxFut<'a, StoreResult<Option<DeviceRow>>> {
        Box::pin(async move {
            Ok(sqlx::query("SELECT * FROM devices WHERE device_pk = ?")
                .bind(device_pk)
                .fetch_optional(&self.reader)
                .await?
                .map(|row| device_from_row(&row)))
        })
    }

    fn devices_of<'a>(&'a self, person_id: &'a [u8]) -> BoxFut<'a, StoreResult<Vec<DeviceRow>>> {
        Box::pin(async move {
            Ok(
                sqlx::query("SELECT * FROM devices WHERE person_id = ? ORDER BY added_idx")
                    .bind(person_id)
                    .fetch_all(&self.reader)
                    .await?
                    .iter()
                    .map(device_from_row)
                    .collect(),
            )
        })
    }

    fn device_entries<'a>(
        &'a self,
        person_id: &'a [u8],
    ) -> BoxFut<'a, StoreResult<Vec<SignedRecord>>> {
        Box::pin(async move {
            Ok(sqlx::query(
                "SELECT entry, sig FROM device_entries WHERE person_id = ? ORDER BY idx",
            )
            .bind(person_id)
            .fetch_all(&self.reader)
            .await?
            .into_iter()
            .map(|row| SignedRecord {
                entry: row.get(0),
                sig: row.get(1),
            })
            .collect())
        })
    }

    fn append_device_entries<'a>(
        &'a self,
        person_id: &'a [u8],
        entries: Vec<DeviceEntryWrite>,
        now: i64,
    ) -> BoxFut<'a, StoreResult<Vec<Vec<u8>>>> {
        Box::pin(self.append_device_entries_impl(person_id, entries, now))
    }

    fn touch_device<'a>(&'a self, device_pk: &'a [u8], now: i64) -> BoxFut<'a, StoreResult<()>> {
        Box::pin(async move {
            sqlx::query("UPDATE devices SET last_seen = ? WHERE device_pk = ?")
                .bind(now)
                .bind(device_pk)
                .execute(&self.writer)
                .await?;
            Ok(())
        })
    }

    fn block_device<'a>(
        &'a self,
        device_pk: &'a [u8],
        now: i64,
    ) -> BoxFut<'a, StoreResult<Vec<u8>>> {
        Box::pin(async move {
            let row = sqlx::query(
                "UPDATE devices SET revoked_at = COALESCE(revoked_at, ?) WHERE device_pk = ? RETURNING person_id",
            )
            .bind(now)
            .bind(device_pk)
            .fetch_optional(&self.writer)
            .await?;
            row.map(|r| r.get(0)).ok_or(StoreError::NotFound)
        })
    }

    fn create_invite(
        &self,
        hash: Vec<u8>,
        name: String,
        expires_at: i64,
        now: i64,
    ) -> BoxFut<'_, StoreResult<()>> {
        Box::pin(async move {
            sqlx::query("INSERT INTO invites (token_hash, name, created_at, expires_at) VALUES (?, ?, ?, ?)")
                .bind(hash)
                .bind(name)
                .bind(now)
                .bind(expires_at)
                .execute(&self.writer)
                .await?;
            Ok(())
        })
    }

    fn create_space_invite(
        &self,
        invite: SpaceInvite,
        now: i64,
    ) -> BoxFut<'_, StoreResult<Created>> {
        Box::pin(async move {
            let mut tx = self.writer.begin().await?;
            let existing = sqlx::query("SELECT space_id FROM space_invites WHERE invite_id = ?")
                .bind(&invite.invite_id)
                .fetch_optional(&mut *tx)
                .await?;
            if let Some(row) = existing {
                let space: Vec<u8> = row.get(0);
                return if space == invite.space_id {
                    Ok(Created::Existing)
                } else {
                    Err(StoreError::Conflict("invite id in use".into()))
                };
            }
            sqlx::query(
                "INSERT INTO space_invites (invite_id, space_id, role, created_by, created_at, expires_at, max_uses, confirm) VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
            )
            .bind(&invite.invite_id)
            .bind(&invite.space_id)
            .bind(invite.role)
            .bind(&invite.created_by)
            .bind(now)
            .bind(invite.expires_at)
            .bind(i64::from(invite.max_uses))
            .bind(invite.confirm)
            .execute(&mut *tx)
            .await?;
            tx.commit().await?;
            Ok(Created::New)
        })
    }

    fn open_space_invite<'a>(
        &'a self,
        invite_id: &'a [u8],
        now: i64,
    ) -> BoxFut<'a, StoreResult<Option<SpaceInvite>>> {
        Box::pin(async move {
            Ok(sqlx::query(concat!(
                "SELECT ",
                invite_columns!(),
                " FROM space_invites WHERE invite_id = ? AND revoked_at IS NULL AND expires_at > ? AND uses < max_uses"
            ))
            .bind(invite_id)
            .bind(now)
            .fetch_optional(&self.reader)
            .await?
            .map(|row| invite_row(&row)))
        })
    }

    fn space_invite<'a>(
        &'a self,
        invite_id: &'a [u8],
    ) -> BoxFut<'a, StoreResult<Option<SpaceInvite>>> {
        Box::pin(async move {
            Ok(sqlx::query(concat!(
                "SELECT ",
                invite_columns!(),
                " FROM space_invites WHERE invite_id = ? AND revoked_at IS NULL"
            ))
            .bind(invite_id)
            .fetch_optional(&self.reader)
            .await?
            .map(|row| invite_row(&row)))
        })
    }

    fn space_invites<'a>(
        &'a self,
        space_id: &'a [u8],
        now: i64,
    ) -> BoxFut<'a, StoreResult<Vec<SpaceInvite>>> {
        Box::pin(async move {
            Ok(sqlx::query(concat!(
                "SELECT ",
                invite_columns!(),
                " FROM space_invites WHERE space_id = ? AND revoked_at IS NULL AND expires_at > ? AND uses < max_uses ORDER BY created_at"
            ))
            .bind(space_id)
            .bind(now)
            .fetch_all(&self.reader)
            .await?
            .iter()
            .map(invite_row)
            .collect())
        })
    }

    fn revoke_space_invite<'a>(
        &'a self,
        space_id: &'a [u8],
        invite_id: &'a [u8],
        now: i64,
    ) -> BoxFut<'a, StoreResult<()>> {
        Box::pin(async move {
            let mut tx = self.writer.begin().await?;
            let done = sqlx::query(
                "UPDATE space_invites SET revoked_at = ? WHERE invite_id = ? AND space_id = ? AND revoked_at IS NULL",
            )
            .bind(now)
            .bind(invite_id)
            .bind(space_id)
            .execute(&mut *tx)
            .await?;
            if done.rows_affected() == 0 {
                return Err(StoreError::NotFound);
            }
            sqlx::query("DELETE FROM join_requests WHERE invite_id = ? AND answered_at IS NULL")
                .bind(invite_id)
                .execute(&mut *tx)
                .await?;
            tx.commit().await?;
            Ok(())
        })
    }

    fn add_join_request(&self, request: JoinRequestRow) -> BoxFut<'_, StoreResult<Created>> {
        Box::pin(async move {
            let mut tx = self.writer.begin().await?;
            let existing =
                sqlx::query("SELECT invite_id, person_id FROM join_requests WHERE request_id = ?")
                    .bind(&request.request_id)
                    .fetch_optional(&mut *tx)
                    .await?;
            if let Some(row) = existing {
                let invite: Vec<u8> = row.get(0);
                let person: Vec<u8> = row.get(1);
                return if invite == request.invite_id && person == request.person_id {
                    Ok(Created::Existing)
                } else {
                    Err(StoreError::Conflict("request id in use".into()))
                };
            }
            let used = sqlx::query(
                "UPDATE space_invites SET uses = uses + 1 WHERE invite_id = ? AND space_id = ? AND revoked_at IS NULL AND expires_at > ? AND uses < max_uses",
            )
            .bind(&request.invite_id)
            .bind(&request.space_id)
            .bind(request.created_at)
            .execute(&mut *tx)
            .await?;
            if used.rows_affected() != 1 {
                return Err(StoreError::Conflict(
                    "the invite is unknown, expired or used up".into(),
                ));
            }
            sqlx::query(
                "INSERT INTO join_requests (request_id, invite_id, space_id, person_id, sealed, created_at) VALUES (?, ?, ?, ?, ?, ?)",
            )
            .bind(&request.request_id)
            .bind(&request.invite_id)
            .bind(&request.space_id)
            .bind(&request.person_id)
            .bind(&request.sealed)
            .bind(request.created_at)
            .execute(&mut *tx)
            .await?;
            tx.commit().await?;
            Ok(Created::New)
        })
    }

    fn join_request<'a>(
        &'a self,
        request_id: &'a [u8],
    ) -> BoxFut<'a, StoreResult<Option<JoinRequestRow>>> {
        Box::pin(async move {
            Ok(sqlx::query(concat!(
                "SELECT ",
                request_columns!(),
                " FROM join_requests WHERE request_id = ?"
            ))
            .bind(request_id)
            .fetch_optional(&self.reader)
            .await?
            .map(|row| request_row(&row)))
        })
    }

    fn join_requests<'a>(
        &'a self,
        space_id: &'a [u8],
    ) -> BoxFut<'a, StoreResult<Vec<JoinRequestRow>>> {
        Box::pin(async move {
            Ok(sqlx::query(concat!(
                "SELECT ",
                request_columns!(),
                " FROM join_requests WHERE space_id = ? AND answered_at IS NULL ORDER BY created_at"
            ))
            .bind(space_id)
            .fetch_all(&self.reader)
            .await?
            .iter()
            .map(request_row)
            .collect())
        })
    }

    fn answer_join_request<'a>(
        &'a self,
        request_id: &'a [u8],
        accepted: bool,
        answer: Vec<u8>,
        now: i64,
    ) -> BoxFut<'a, StoreResult<()>> {
        Box::pin(async move {
            let done = sqlx::query(
                "UPDATE join_requests SET answered_at = ?, accepted = ?, answer = ? WHERE request_id = ? AND answered_at IS NULL",
            )
            .bind(now)
            .bind(accepted)
            .bind(answer)
            .bind(request_id)
            .execute(&self.writer)
            .await?;
            if done.rows_affected() != 1 {
                return Err(StoreError::Conflict(
                    "the request was answered already".into(),
                ));
            }
            Ok(())
        })
    }

    fn cleanup_invites(&self, cutoff: i64) -> BoxFut<'_, StoreResult<u64>> {
        Box::pin(async move {
            let mut tx = self.writer.begin().await?;
            let invites =
                sqlx::query("DELETE FROM space_invites WHERE expires_at < ? OR revoked_at < ?")
                    .bind(cutoff)
                    .bind(cutoff)
                    .execute(&mut *tx)
                    .await?
                    .rows_affected();
            let requests = sqlx::query(
                "DELETE FROM join_requests WHERE answered_at < ? OR invite_id NOT IN (SELECT invite_id FROM space_invites)",
            )
            .bind(cutoff)
            .execute(&mut *tx)
            .await?
            .rows_affected();
            tx.commit().await?;
            Ok(invites + requests)
        })
    }

    fn create_space(
        &self,
        space_id: Vec<u8>,
        kind: String,
        owner: Vec<u8>,
        entry0: SignedRecord,
        now: i64,
    ) -> BoxFut<'_, StoreResult<Created>> {
        Box::pin(self.create_space_impl(space_id, kind, owner, entry0, now))
    }

    fn space<'a>(&'a self, space_id: &'a [u8]) -> BoxFut<'a, StoreResult<Option<SpaceRow>>> {
        Box::pin(async move {
            Ok(sqlx::query("SELECT kind, owner_person, head_seq, key_epoch, bytes_used FROM spaces WHERE space_id = ?")
                .bind(space_id)
                .fetch_optional(&self.reader)
                .await?
                .map(|row| SpaceRow {
                    space_id: space_id.to_vec(),
                    kind: row.get(0),
                    owner: row.get(1),
                    head_seq: row.get::<i64, _>(2) as u64,
                    key_epoch: row.get::<i64, _>(3) as u32,
                    bytes_used: row.get::<i64, _>(4) as u64,
                }))
        })
    }

    fn delete_space<'a>(&'a self, space_id: &'a [u8]) -> BoxFut<'a, StoreResult<()>> {
        Box::pin(self.delete_space_impl(space_id))
    }

    fn member_role<'a>(
        &'a self,
        space_id: &'a [u8],
        person_id: &'a [u8],
    ) -> BoxFut<'a, StoreResult<Option<i32>>> {
        Box::pin(async move {
            Ok(
                sqlx::query("SELECT role FROM members WHERE space_id = ? AND person_id = ?")
                    .bind(space_id)
                    .bind(person_id)
                    .fetch_optional(&self.reader)
                    .await?
                    .map(|row| row.get::<i64, _>(0) as i32),
            )
        })
    }

    fn membership<'a>(&'a self, space_id: &'a [u8]) -> BoxFut<'a, StoreResult<Vec<SignedRecord>>> {
        Box::pin(async move {
            Ok(
                sqlx::query("SELECT entry, sig FROM membership WHERE space_id = ? ORDER BY idx")
                    .bind(space_id)
                    .fetch_all(&self.reader)
                    .await?
                    .into_iter()
                    .map(|row| SignedRecord {
                        entry: row.get(0),
                        sig: row.get(1),
                    })
                    .collect(),
            )
        })
    }

    fn append_membership<'a>(
        &'a self,
        space_id: &'a [u8],
        write: MemberWrite,
    ) -> BoxFut<'a, StoreResult<()>> {
        Box::pin(self.append_membership_impl(space_id, write))
    }

    fn put_keyboxes<'a>(
        &'a self,
        space_id: &'a [u8],
        epoch: u32,
        boxes: Vec<(Vec<u8>, Vec<u8>)>,
        now: i64,
    ) -> BoxFut<'a, StoreResult<u32>> {
        Box::pin(self.put_keyboxes_impl(space_id, epoch, boxes, now))
    }

    fn keyboxes_for<'a>(
        &'a self,
        space_id: &'a [u8],
        device_pk: &'a [u8],
    ) -> BoxFut<'a, StoreResult<Vec<SealedBox>>> {
        Box::pin(async move {
            Ok(sqlx::query("SELECT epoch, sealed FROM keyboxes WHERE space_id = ? AND device_pk = ? ORDER BY epoch")
                .bind(space_id)
                .bind(device_pk)
                .fetch_all(&self.reader)
                .await?
                .into_iter()
                .map(|row| (row.get::<i64, _>(0) as u32, row.get(1)))
                .collect())
        })
    }

    fn keybox_list<'a>(&'a self, space_id: &'a [u8]) -> BoxFut<'a, StoreResult<Vec<KeyboxEntry>>> {
        Box::pin(async move {
            Ok(sqlx::query("SELECT device_pk, epoch FROM keyboxes WHERE space_id = ? ORDER BY epoch, device_pk")
                .bind(space_id)
                .fetch_all(&self.reader)
                .await?
                .into_iter()
                .map(|row| (row.get(0), row.get::<i64, _>(1) as u32))
                .collect())
        })
    }

    fn append_batch(
        &self,
        messages: Vec<NewMessage>,
        max_space_bytes: u64,
    ) -> BoxFut<'_, Vec<Result<Appended, AppendError>>> {
        Box::pin(async move {
            let count = messages.len();
            match self.append_batch_impl(messages, max_space_bytes).await {
                Ok(results) => results,
                Err(err) => {
                    tracing::error!("append failed: {err}");
                    vec![Err(AppendError::Unavailable); count]
                }
            }
        })
    }

    fn read_log<'a>(
        &'a self,
        space_id: &'a [u8],
        after_seq: u64,
        max_bytes: usize,
    ) -> BoxFut<'a, StoreResult<LogPage>> {
        Box::pin(self.read_log_impl(space_id, after_seq, max_bytes))
    }

    fn put_snapshot<'a>(
        &'a self,
        person_id: &'a [u8],
        upto_seq: u64,
        env: Envelope,
        now: i64,
    ) -> BoxFut<'a, Result<(), SnapshotError>> {
        Box::pin(self.put_snapshot_impl(person_id, upto_seq, env, now))
    }

    fn snapshots_since<'a>(
        &'a self,
        space_id: &'a [u8],
        since_seq: u64,
    ) -> BoxFut<'a, StoreResult<Vec<Envelope>>> {
        Box::pin(async move {
            Ok(sqlx::query(
                "SELECT upto_seq, doc_tag, sender, client_msg_id, epoch, 3 AS kind, nonce, ciphertext, sig
                 FROM snapshots WHERE space_id = ? AND compacted_upto > ? ORDER BY upto_seq",
            )
            .bind(space_id)
            .bind(since_seq as i64)
            .fetch_all(&self.reader)
            .await?
            .iter()
            .map(|row| env_from_row(row, space_id, row.get::<i64, _>("upto_seq") as u64))
            .collect())
        })
    }

    fn compact(&self, older_than: i64) -> BoxFut<'_, StoreResult<u64>> {
        Box::pin(self.compact_impl(older_than))
    }

    fn blob<'a>(
        &'a self,
        space_id: &'a [u8],
        blob_id: &'a [u8],
    ) -> BoxFut<'a, StoreResult<Option<BlobRow>>> {
        Box::pin(async move {
            Ok(sqlx::query("SELECT size, upload_offset, complete, updated_at FROM blobs WHERE space_id = ? AND blob_id = ?")
                .bind(space_id)
                .bind(blob_id)
                .fetch_optional(&self.reader)
                .await?
                .map(|row| BlobRow {
                    size: row.get::<i64, _>(0) as u64,
                    offset: row.get::<i64, _>(1) as u64,
                    complete: row.get::<i64, _>(2) != 0,
                    updated_at: row.get(3),
                }))
        })
    }

    fn blob_begin<'a>(
        &'a self,
        space_id: &'a [u8],
        blob_id: &'a [u8],
        size: u64,
        now: i64,
    ) -> BoxFut<'a, StoreResult<()>> {
        Box::pin(async move {
            sqlx::query(
                "INSERT OR REPLACE INTO blobs (space_id, blob_id, size, upload_offset, complete, created_at, updated_at, last_live_at)
                 VALUES (?, ?, ?, 0, 0, ?, ?, ?)",
            )
            .bind(space_id)
            .bind(blob_id)
            .bind(size as i64)
            .bind(now)
            .bind(now)
            .bind(now)
            .execute(&self.writer)
            .await?;
            Ok(())
        })
    }

    fn blob_progress<'a>(
        &'a self,
        space_id: &'a [u8],
        blob_id: &'a [u8],
        offset: u64,
        complete: bool,
        now: i64,
    ) -> BoxFut<'a, StoreResult<()>> {
        Box::pin(self.blob_progress_impl(space_id, blob_id, offset, complete, now))
    }

    fn blob_mark_live<'a>(
        &'a self,
        space_id: &'a [u8],
        blob_ids: Vec<Vec<u8>>,
        now: i64,
    ) -> BoxFut<'a, StoreResult<()>> {
        Box::pin(async move {
            let mut tx = self.writer.begin().await?;
            for id in blob_ids {
                sqlx::query("UPDATE blobs SET last_live_at = ? WHERE space_id = ? AND blob_id = ?")
                    .bind(now)
                    .bind(space_id)
                    .bind(id)
                    .execute(&mut *tx)
                    .await?;
            }
            tx.commit().await?;
            Ok(())
        })
    }

    fn blobs_expired(&self, cutoff: i64) -> BoxFut<'_, StoreResult<Vec<BlobKey>>> {
        Box::pin(async move {
            Ok(sqlx::query(
                "SELECT space_id, blob_id FROM blobs WHERE last_live_at < ? AND updated_at < ?",
            )
            .bind(cutoff)
            .bind(cutoff)
            .fetch_all(&self.reader)
            .await?
            .into_iter()
            .map(|row| (row.get(0), row.get(1)))
            .collect())
        })
    }

    fn blob_delete<'a>(
        &'a self,
        space_id: &'a [u8],
        blob_id: &'a [u8],
    ) -> BoxFut<'a, StoreResult<()>> {
        Box::pin(self.blob_delete_impl(space_id, blob_id))
    }

    fn recovery_get<'a>(
        &'a self,
        recovery_id: &'a [u8],
    ) -> BoxFut<'a, StoreResult<Option<Vec<u8>>>> {
        Box::pin(async move {
            Ok(
                sqlx::query("SELECT bundle FROM recovery WHERE recovery_id = ?")
                    .bind(recovery_id)
                    .fetch_optional(&self.reader)
                    .await?
                    .map(|row| row.get(0)),
            )
        })
    }

    fn recovery_put<'a>(
        &'a self,
        recovery_id: &'a [u8],
        person_id: &'a [u8],
        bundle: Vec<u8>,
        now: i64,
    ) -> BoxFut<'a, StoreResult<()>> {
        Box::pin(self.recovery_put_impl(recovery_id, person_id, bundle, now))
    }

    fn recovery_delete<'a>(
        &'a self,
        recovery_id: &'a [u8],
        person_id: &'a [u8],
    ) -> BoxFut<'a, StoreResult<()>> {
        Box::pin(async move {
            let done = sqlx::query("DELETE FROM recovery WHERE recovery_id = ? AND person_id = ?")
                .bind(recovery_id)
                .bind(person_id)
                .execute(&self.writer)
                .await?;
            if done.rows_affected() == 0 {
                return Err(StoreError::NotFound);
            }
            Ok(())
        })
    }
}
