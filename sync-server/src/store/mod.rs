// SPDX-License-Identifier: AGPL-3.0-or-later

//! Storage behind a trait, so PostgreSQL can be added next to SQLite
//! (Q-SYN-5). Everything the server persists goes through [`Store`].

mod sqlite;

use std::future::Future;
use std::path::Path;
use std::pin::Pin;

use inkstead_sync_proto::v1::Envelope;

pub use sqlite::SqliteStore;

pub type BoxFut<'a, T> = Pin<Box<dyn Future<Output = T> + Send + 'a>>;
pub type StoreResult<T> = Result<T, StoreError>;
/// A keybox: epoch and sealed key.
pub type SealedBox = (u32, Vec<u8>);
/// A keybox listing entry: device key and epoch.
pub type KeyboxEntry = (Vec<u8>, u32);
/// Space id and blob id.
pub type BlobKey = (Vec<u8>, Vec<u8>);

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum StoreError {
    /// The request conflicts with stored state (wrong idx, existing id).
    Conflict(String),
    NotFound,
    Forbidden(String),
    /// A limit was reached (persons, quota).
    Full(String),
    /// The database failed.
    Db(String),
}

impl std::fmt::Display for StoreError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        match self {
            StoreError::Conflict(m) => write!(f, "conflict: {m}"),
            StoreError::NotFound => write!(f, "not found"),
            StoreError::Forbidden(m) => write!(f, "forbidden: {m}"),
            StoreError::Full(m) => write!(f, "full: {m}"),
            StoreError::Db(m) => write!(f, "database error: {m}"),
        }
    }
}

impl From<sqlx::Error> for StoreError {
    fn from(err: sqlx::Error) -> Self {
        StoreError::Db(err.to_string())
    }
}

/// A signed record: encoded protobuf bytes and the signature over them.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SignedRecord {
    pub entry: Vec<u8>,
    pub sig: Vec<u8>,
}

#[derive(Debug, Clone)]
pub struct DeviceRow {
    pub device_pk: Vec<u8>,
    pub person_id: Vec<u8>,
    pub box_pk: Vec<u8>,
    pub added_idx: u64,
    pub last_seen: i64,
    pub revoked_at: Option<i64>,
}

/// One device list entry to append, already verified by the caller.
#[derive(Debug, Clone)]
pub struct DeviceEntryWrite {
    pub idx: u64,
    pub record: SignedRecord,
    pub add: bool,
    pub device_pk: Vec<u8>,
    pub box_pk: Vec<u8>,
}

#[derive(Debug, Clone)]
pub struct NewPerson {
    pub person_id: Vec<u8>,
    pub entry0: SignedRecord,
    pub device_pk: Vec<u8>,
    pub box_pk: Vec<u8>,
    /// Hash of the invite token, when registration needs one.
    pub invite_hash: Option<Vec<u8>>,
    /// An open space invite, which also lets one new person register
    /// (collaboration, `docs/collaboration.md`).
    pub space_invite: Option<Vec<u8>>,
    pub require_invite: bool,
    pub max_persons: u64,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Created {
    New,
    Existing,
}

#[derive(Debug, Clone)]
pub struct SpaceRow {
    pub space_id: Vec<u8>,
    pub kind: String,
    pub owner: Vec<u8>,
    pub head_seq: u64,
    pub key_epoch: u32,
    pub bytes_used: u64,
}

/// One membership entry to append, already verified by the caller.
#[derive(Debug, Clone)]
pub struct MemberWrite {
    pub idx: u64,
    pub record: SignedRecord,
    /// 1 add, 2 remove, 3 set role (proto `MemberAction`).
    pub action: i32,
    pub person_id: Vec<u8>,
    pub role: i32,
}

/// A message to append to a space log.
#[derive(Debug, Clone)]
pub struct NewMessage {
    pub env: Envelope,
    /// Person of the sending device, for the write permission check.
    pub person_id: Vec<u8>,
    pub created_at: i64,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum AppendError {
    NotFound,
    Forbidden,
    StaleEpoch,
    Quota,
    Unavailable,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Appended {
    pub seq: u64,
    /// The message was stored before (same sender and client_msg_id).
    pub duplicate: bool,
    pub bytes_used: u64,
}

#[derive(Debug, Clone)]
pub struct LogPage {
    pub entries: Vec<Envelope>,
    /// More rows exist after the last entry.
    pub more: bool,
    pub head_seq: u64,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SnapshotError {
    NotFound,
    Forbidden,
    Stale,
    Unavailable,
}

#[derive(Debug, Clone)]
pub struct BlobRow {
    pub size: u64,
    pub offset: u64,
    pub complete: bool,
    pub updated_at: i64,
}

#[derive(Debug, Clone, Default, serde::Serialize)]
pub struct Usage {
    pub persons: u64,
    pub devices: u64,
    pub spaces: u64,
    pub log_messages: u64,
    pub log_bytes: u64,
    pub blobs: u64,
    pub blob_bytes: u64,
}

/// An invite to a space (`docs/collaboration.md`).
#[derive(Debug, Clone)]
pub struct SpaceInvite {
    pub invite_id: Vec<u8>,
    pub space_id: Vec<u8>,
    pub role: i32,
    pub created_by: Vec<u8>,
    pub expires_at: i64,
    pub max_uses: u32,
    pub uses: u32,
    pub confirm: bool,
}

/// A request to join a space through an invite.
#[derive(Debug, Clone)]
pub struct JoinRequestRow {
    pub request_id: Vec<u8>,
    pub invite_id: Vec<u8>,
    pub space_id: Vec<u8>,
    pub person_id: Vec<u8>,
    pub sealed: Vec<u8>,
    pub created_at: i64,
    /// `None` while waiting; then accepted or not.
    pub accepted: Option<bool>,
    pub answer: Option<Vec<u8>>,
}

/// Everything the server persists.
pub trait Store: Send + Sync + 'static {
    fn healthy(&self) -> BoxFut<'_, bool>;
    fn backup_to<'a>(&'a self, file: &'a Path) -> BoxFut<'a, StoreResult<()>>;
    fn usage(&self) -> BoxFut<'_, StoreResult<Usage>>;

    // Persons and devices.
    fn create_person(&self, person: NewPerson, now: i64) -> BoxFut<'_, StoreResult<Created>>;
    fn person_exists<'a>(&'a self, person_id: &'a [u8]) -> BoxFut<'a, StoreResult<bool>>;
    fn device<'a>(&'a self, device_pk: &'a [u8]) -> BoxFut<'a, StoreResult<Option<DeviceRow>>>;
    fn devices_of<'a>(&'a self, person_id: &'a [u8]) -> BoxFut<'a, StoreResult<Vec<DeviceRow>>>;
    fn device_entries<'a>(
        &'a self,
        person_id: &'a [u8],
    ) -> BoxFut<'a, StoreResult<Vec<SignedRecord>>>;
    /// Appends entries; returns the device keys revoked by them.
    fn append_device_entries<'a>(
        &'a self,
        person_id: &'a [u8],
        entries: Vec<DeviceEntryWrite>,
        now: i64,
    ) -> BoxFut<'a, StoreResult<Vec<Vec<u8>>>>;
    fn touch_device<'a>(&'a self, device_pk: &'a [u8], now: i64) -> BoxFut<'a, StoreResult<()>>;
    /// Marks a device revoked by the admin; returns its person.
    fn block_device<'a>(
        &'a self,
        device_pk: &'a [u8],
        now: i64,
    ) -> BoxFut<'a, StoreResult<Vec<u8>>>;
    fn create_invite(
        &self,
        hash: Vec<u8>,
        name: String,
        expires_at: i64,
        now: i64,
    ) -> BoxFut<'_, StoreResult<()>>;

    // Space invites and join requests (collaboration).
    fn create_space_invite(
        &self,
        invite: SpaceInvite,
        now: i64,
    ) -> BoxFut<'_, StoreResult<Created>>;
    /// The invite if it is open at `now`: not revoked, not expired, not
    /// used up.
    fn open_space_invite<'a>(
        &'a self,
        invite_id: &'a [u8],
        now: i64,
    ) -> BoxFut<'a, StoreResult<Option<SpaceInvite>>>;
    /// The invite, open or not (revoked ones excepted).
    fn space_invite<'a>(
        &'a self,
        invite_id: &'a [u8],
    ) -> BoxFut<'a, StoreResult<Option<SpaceInvite>>>;
    fn space_invites<'a>(
        &'a self,
        space_id: &'a [u8],
        now: i64,
    ) -> BoxFut<'a, StoreResult<Vec<SpaceInvite>>>;
    fn revoke_space_invite<'a>(
        &'a self,
        space_id: &'a [u8],
        invite_id: &'a [u8],
        now: i64,
    ) -> BoxFut<'a, StoreResult<()>>;
    /// Stores a request and counts one use of its invite. The same
    /// request again is `Existing`; a used-up invite is `Conflict`.
    fn add_join_request(&self, request: JoinRequestRow) -> BoxFut<'_, StoreResult<Created>>;
    fn join_request<'a>(
        &'a self,
        request_id: &'a [u8],
    ) -> BoxFut<'a, StoreResult<Option<JoinRequestRow>>>;
    /// Unanswered requests of a space.
    fn join_requests<'a>(
        &'a self,
        space_id: &'a [u8],
    ) -> BoxFut<'a, StoreResult<Vec<JoinRequestRow>>>;
    fn answer_join_request<'a>(
        &'a self,
        request_id: &'a [u8],
        accepted: bool,
        answer: Vec<u8>,
        now: i64,
    ) -> BoxFut<'a, StoreResult<()>>;
    /// Deletes invites expired or revoked before `cutoff`, and requests
    /// answered before it or whose invite is gone.
    fn cleanup_invites(&self, cutoff: i64) -> BoxFut<'_, StoreResult<u64>>;

    // Spaces and membership.
    fn create_space(
        &self,
        space_id: Vec<u8>,
        kind: String,
        owner: Vec<u8>,
        entry0: SignedRecord,
        now: i64,
    ) -> BoxFut<'_, StoreResult<Created>>;
    fn space<'a>(&'a self, space_id: &'a [u8]) -> BoxFut<'a, StoreResult<Option<SpaceRow>>>;
    /// Deletes a space and everything in it; the caller removes blob files.
    fn delete_space<'a>(&'a self, space_id: &'a [u8]) -> BoxFut<'a, StoreResult<()>>;
    fn member_role<'a>(
        &'a self,
        space_id: &'a [u8],
        person_id: &'a [u8],
    ) -> BoxFut<'a, StoreResult<Option<i32>>>;
    fn membership<'a>(&'a self, space_id: &'a [u8]) -> BoxFut<'a, StoreResult<Vec<SignedRecord>>>;
    fn append_membership<'a>(
        &'a self,
        space_id: &'a [u8],
        write: MemberWrite,
    ) -> BoxFut<'a, StoreResult<()>>;

    // Keyboxes.
    /// Stores keyboxes for one epoch; returns the space's key epoch after.
    fn put_keyboxes<'a>(
        &'a self,
        space_id: &'a [u8],
        epoch: u32,
        boxes: Vec<(Vec<u8>, Vec<u8>)>,
        now: i64,
    ) -> BoxFut<'a, StoreResult<u32>>;
    fn keyboxes_for<'a>(
        &'a self,
        space_id: &'a [u8],
        device_pk: &'a [u8],
    ) -> BoxFut<'a, StoreResult<Vec<SealedBox>>>;
    fn keybox_list<'a>(&'a self, space_id: &'a [u8]) -> BoxFut<'a, StoreResult<Vec<KeyboxEntry>>>;

    // Log and snapshots.
    /// Appends messages in one transaction, in order.
    fn append_batch(
        &self,
        messages: Vec<NewMessage>,
        max_space_bytes: u64,
    ) -> BoxFut<'_, Vec<Result<Appended, AppendError>>>;
    fn read_log<'a>(
        &'a self,
        space_id: &'a [u8],
        after_seq: u64,
        max_bytes: usize,
    ) -> BoxFut<'a, StoreResult<LogPage>>;
    fn put_snapshot<'a>(
        &'a self,
        person_id: &'a [u8],
        upto_seq: u64,
        env: Envelope,
        now: i64,
    ) -> BoxFut<'a, Result<(), SnapshotError>>;
    /// Snapshots of documents whose messages after `since_seq` were compacted away.
    fn snapshots_since<'a>(
        &'a self,
        space_id: &'a [u8],
        since_seq: u64,
    ) -> BoxFut<'a, StoreResult<Vec<Envelope>>>;
    /// Deletes messages covered by a snapshot and older than `older_than`.
    fn compact(&self, older_than: i64) -> BoxFut<'_, StoreResult<u64>>;

    // Blobs.
    fn blob<'a>(
        &'a self,
        space_id: &'a [u8],
        blob_id: &'a [u8],
    ) -> BoxFut<'a, StoreResult<Option<BlobRow>>>;
    fn blob_begin<'a>(
        &'a self,
        space_id: &'a [u8],
        blob_id: &'a [u8],
        size: u64,
        now: i64,
    ) -> BoxFut<'a, StoreResult<()>>;
    fn blob_progress<'a>(
        &'a self,
        space_id: &'a [u8],
        blob_id: &'a [u8],
        offset: u64,
        complete: bool,
        now: i64,
    ) -> BoxFut<'a, StoreResult<()>>;
    fn blob_mark_live<'a>(
        &'a self,
        space_id: &'a [u8],
        blob_ids: Vec<Vec<u8>>,
        now: i64,
    ) -> BoxFut<'a, StoreResult<()>>;
    /// Blobs neither uploaded nor marked live since `cutoff`.
    fn blobs_expired(&self, cutoff: i64) -> BoxFut<'_, StoreResult<Vec<BlobKey>>>;
    fn blob_delete<'a>(
        &'a self,
        space_id: &'a [u8],
        blob_id: &'a [u8],
    ) -> BoxFut<'a, StoreResult<()>>;

    // Recovery bundles.
    fn recovery_get<'a>(
        &'a self,
        recovery_id: &'a [u8],
    ) -> BoxFut<'a, StoreResult<Option<Vec<u8>>>>;
    fn recovery_put<'a>(
        &'a self,
        recovery_id: &'a [u8],
        person_id: &'a [u8],
        bundle: Vec<u8>,
        now: i64,
    ) -> BoxFut<'a, StoreResult<()>>;
    fn recovery_delete<'a>(
        &'a self,
        recovery_id: &'a [u8],
        person_id: &'a [u8],
    ) -> BoxFut<'a, StoreResult<()>>;
}

/// Roles that may write (owner, admin, editor).
pub fn role_can_write(role: i32) -> bool {
    (1..=3).contains(&role)
}
